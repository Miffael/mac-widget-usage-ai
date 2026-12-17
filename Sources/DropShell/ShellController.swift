import AppKit
import ModuleKit
import SoftKit
import SwiftUI

/// Runs the shell: the floating window, the drop on the screen edge, dragging it to
/// another edge, the liquid open/close of the panel on hover, the theme, and the
/// right-click menu.
///
/// It knows nothing about what modules show: it asks `ModuleHost` for the modules,
/// their cards and the overall level.
@MainActor
public final class ShellController {
    public let host: ModuleHost

    private let model: ShellModel
    private let panel = ShellPanel()
    private let hostingView: ShellHostingView
    private let container: ShellContainerView
    private let settings = ShellSettings()
    private var placement: EdgePlacement

    private var expandTask: Task<Void, Never>?
    private var collapseTask: Task<Void, Never>?
    /// Where the pointer went down on the drop; nil when no press is in progress.
    private var pressStart: CGPoint?
    private var screenObserver: NSObjectProtocol?
    /// When the current collapse started, and from how open the panel was.
    private var closingStart: ContinuousClock.Instant?
    private var closingStartProgress: CGFloat = 1

    /// How long the pointer rests on the drop before the panel opens.
    static let expandDelay: Duration = .milliseconds(300)
    /// How long the pointer may be outside the panel before it closes.
    static let collapseDelay: Duration = .milliseconds(450)
    /// Data older than this is refreshed when the panel opens.
    static let staleAfter: Duration = .seconds(60)

    public init(host: ModuleHost) {
        self.host = host
        let placement = settings.placement ?? .default
        self.placement = placement
        model = ShellModel(host: host, edge: placement.edge, theme: settings.theme ?? .light)
        hostingView = ShellHostingView(rootView: ShellRootView(model: model))
        container = ShellContainerView(hosting: hostingView)
        hostingView.controller = self
        panel.contentView = container

        host.configure(order: settings.moduleOrder, hidden: settings.hiddenModules.map(Set.init),
                       interval: settings.intervalMinutes.map { .seconds($0 * 60) })
        model.loginItem = LoginItem.state()
        model.actions = ShellActions(
            toggleTheme: { [weak self] in self?.toggleTheme() },
            showPage: { [weak self] in self?.show(page: $0) },
            setIntervalMinutes: { [weak self] in self?.setInterval(minutes: $0) },
            moveModule: { [weak self] in self?.moveModule(id: $0, by: $1) },
            setModuleHidden: { [weak self] in self?.setModule(id: $0, hidden: $1) },
            setLaunchAtLogin: { [weak self] in self?.setLaunchAtLogin($0) }
        )
    }

    /// Put the drop on screen and start refreshing modules.
    /// `expanded: true` opens the panel right away (used to check the layout).
    public func show(expanded: Bool = false) {
        applyCollapsedLayout(animated: false)
        panel.orderFrontRegardless()
        host.start()
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.screensChanged() }
        }
        if expanded { expand() }
    }

    // MARK: - Pointer events from ShellHostingView

    func pointerEntered() {
        if model.mode == .open || model.mode == .closing {
            pointerMoved()  // caught it while it was flowing back: open again
            return
        }
        guard model.mode == .collapsed, pressStart == nil, NSEvent.pressedMouseButtons == 0 else { return }
        expandTask?.cancel()
        expandTask = Task { [weak self] in
            try? await Task.sleep(for: Self.expandDelay)
            guard !Task.isCancelled else { return }
            self?.expand()
        }
    }

    func pointerExited() {
        expandTask?.cancel()
        scheduleCollapse()
    }

    /// The open window also holds transparent room around the panel, so leaving the
    /// window is not enough: the pointer counts as "out" once it leaves the panel shape.
    func pointerMoved() {
        guard model.mode == .open || model.mode == .closing else { return }
        if isPointerOverPanel {
            collapseTask?.cancel()
            collapseTask = nil
            if model.mode == .closing { expand() }
        } else {
            scheduleCollapse()
        }
    }

    /// Over the open panel; while it closes, over the part that may still reopen it.
    private var isPointerOverPanel: Bool {
        var area = model.panelRect
        if model.mode == .closing, let start = closingStart {
            let elapsed = ContinuousClock.now - start
            let seconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
            area = CollapseHitArea.rect(elapsed: seconds, startProgress: closingStartProgress,
                                        drop: model.dropRect, panel: model.panelRect)
        }
        return area.insetBy(dx: -6, dy: -6).contains(pointerInView)
    }

    private func scheduleCollapse() {
        guard model.mode == .open, collapseTask == nil else { return }
        collapseTask = Task { [weak self] in
            try? await Task.sleep(for: Self.collapseDelay)
            guard !Task.isCancelled, let self else { return }
            self.collapseTask = nil
            self.collapse()
        }
    }

    /// Returns true when the shell handled the event, false to pass it to SwiftUI.
    /// On the collapsed drop the shell takes every press (click opens, drag moves).
    /// On the open panel it takes only presses on the free part of the header, so
    /// the panel can be pulled away; everything else goes to the buttons and cards.
    func pointerDown() -> Bool {
        switch model.mode {
        case .collapsed:
            expandTask?.cancel()
            pressStart = NSEvent.mouseLocation
            return true
        case .open where headerGrabRect.contains(pointerInView):
            pressStart = NSEvent.mouseLocation
            return true
        default:
            return false
        }
    }

    /// The free part of the open panel's header: left of the settings and theme
    /// buttons, from the panel's top down to the bottom of the buttons.
    private var headerGrabRect: CGRect {
        let insets = PanelContent.insets(for: model.edge)
        let rect = model.panelRect
        let buttons = ShellMetrics.headerButtonsWidth + 8
        return CGRect(x: rect.minX + insets.leading, y: rect.minY,
                      width: max(0, rect.width - insets.leading - insets.trailing - buttons),
                      height: insets.top + ShellMetrics.headerHeight + 4)
    }

    private var pointerInView: CGPoint {
        let mouse = NSEvent.mouseLocation
        let frame = panel.frame
        return CGPoint(x: mouse.x - frame.minX, y: frame.maxY - mouse.y)
    }

    func pointerDragged() -> Bool {
        guard let start = pressStart else { return false }
        let mouse = NSEvent.mouseLocation
        if model.mode != .dragging {
            // A few points of slack, so a click with a shaky hand is still a click.
            guard hypot(mouse.x - start.x, mouse.y - start.y) > 4 else { return true }
            beginDrag()
        }
        let side = ShellMetrics.dragDiameter + 2 * ShellMetrics.margin
        panel.setFrame(CGRect(x: mouse.x - side / 2, y: mouse.y - side / 2, width: side, height: side), display: true)
        return true
    }

    func pointerUp() -> Bool {
        guard pressStart != nil else { return false }
        pressStart = nil
        switch model.mode {
        case .dragging:
            snapToNearestEdge(of: NSEvent.mouseLocation)
        case .collapsed:
            expand()  // a plain click on the drop opens the panel at once
        default:
            break  // a click on the panel's header does nothing
        }
        return true
    }

    /// The drop (or the open panel, pulled by its header) becomes a round drop that
    /// follows the pointer until it is let go.
    private func beginDrag() {
        expandTask?.cancel()
        collapseTask?.cancel()
        collapseTask = nil
        model.contentVisible = false
        model.progress = 0
        model.page = .modules
        container.dropLayer.setVisible(false)
        // The round drop pops in a little larger and settles, like the panel
        // pulling itself together under the pointer.
        withAnimation(.spring(duration: 0.35, bounce: 0.3)) { model.mode = .dragging }
    }

    func contextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(ActionMenuItem(title: "Обновить сейчас") { [weak self] in
            guard let self else { return }
            Task { await self.host.refreshAll() }
        })
        menu.addItem(ActionMenuItem(title: model.theme == .dark ? "Светлая тема" : "Тёмная тема") { [weak self] in
            self?.toggleTheme()
        })
        menu.addItem(ActionMenuItem(title: "Вернуть каплю на место по умолчанию") { [weak self] in
            self?.move(to: .default)
        })
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem(title: "Выйти") {
            NSApp.terminate(nil)
        })
        return menu
    }

    // MARK: - States

    private func expand() {
        expandTask?.cancel()
        switch model.mode {
        case .collapsed:
            // Grow the window first (it is transparent), then let the liquid fill it.
            model.page = .modules
            model.loginItem = LoginItem.state()
            let layout = openLayout(page: .modules)
            model.dropRect = layout.drop
            model.panelRect = layout.shape
            model.progress = 0
            model.contentVisible = false
            model.mode = .open
            // Grow the window and redraw the drop in it in one go, so no frame shows
            // the drop at its old place in the bigger window.
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            panel.setFrame(layout.window, display: false)
            hostingView.layoutSubtreeIfNeeded()
            container.displayIfNeeded()
            container.dropLayer.setVisible(false)
            CATransaction.commit()
        case .closing:
            collapseTask?.cancel()
            collapseTask = nil
            model.mode = .open
        case .open, .dragging:
            return
        }
        withAnimation(.spring(duration: 0.6, bounce: 0.22)) { model.progress = 1 }
        withAnimation(.easeOut(duration: 0.28).delay(0.3)) { model.contentVisible = true }
        Task { await host.refreshStale(maxAge: Self.staleAfter) }
    }

    private func collapse() {
        guard model.mode == .open else { return }
        collapseTask = nil
        model.mode = .closing
        withAnimation(.easeIn(duration: 0.14)) { model.contentVisible = false }
        closingStart = ContinuousClock.now
        closingStartProgress = model.progress
        withAnimation(CollapseHitArea.animation) {
            model.progress = 0
        } completion: { [weak self] in
            MainActor.assumeIsolated { self?.finishCollapse() }
        }
    }

    private func finishCollapse() {
        // The pointer may have come back while the liquid was flowing.
        guard model.mode == .closing else { return }
        model.mode = .collapsed
        model.page = .modules
        applyCollapsedLayout(animated: false)
    }

    // MARK: - Settings page

    /// Switch the open panel between the module cards and the settings. The panel
    /// grows or shrinks to the new page's height as liquid, and the pages cross-fade.
    private func show(page: ShellModel.Page) {
        guard model.mode == .open, model.page != page else { return }
        if page == .settings { model.loginItem = LoginItem.state() }
        let layout = openLayout(page: page)
        adoptWindow(layout.window)
        withAnimation(.spring(duration: 0.5, bounce: 0.18)) {
            model.page = page
            model.panelRect = layout.shape
            model.dropRect = layout.drop
        }
    }

    private func setInterval(minutes: Int) {
        host.setInterval(.seconds(minutes * 60))
        settings.intervalMinutes = minutes
    }

    private func moveModule(id: String, by offset: Int) {
        host.move(id: id, by: offset)
        settings.moduleOrder = host.orderedModules.map(\.id)
    }

    private func setModule(id: String, hidden: Bool) {
        withAnimation(.spring(duration: 0.35, bounce: 0.2)) { host.setHidden(hidden, id: id) }
        settings.hiddenModules = Array(host.hidden).sorted()
        if !hidden { Task { await host.refreshStale(maxAge: Self.staleAfter) } }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try LoginItem.setEnabled(enabled)
        } catch {
            NSLog("MacWidget: launch at login: \(error.localizedDescription)")
        }
        model.loginItem = LoginItem.state()
    }

    /// Move the open window to `window` without moving anything on screen: the
    /// panel and drop rects are re-expressed in the new window's coordinates.
    private func adoptWindow(_ window: CGRect) {
        let old = panel.frame
        guard window != old else { return }
        model.panelRect = EdgeGeometry.convert(model.panelRect, from: old, to: window)
        model.dropRect = EdgeGeometry.convert(model.dropRect, from: old, to: window)
        panel.setFrame(window, display: true)
    }

    private func toggleTheme() {
        let theme = model.theme.toggled
        withAnimation(.easeInOut(duration: 0.35)) { model.theme = theme }
        let palette = SoftPalette(theme.colorScheme)
        container.dropLayer.setColors(fill: NSColor(palette.base), glow: NSColor(palette.dropGlow), glowRadius: palette.dropGlowRadius)
        settings.theme = theme
    }

    private func snapToNearestEdge(of point: CGPoint) {
        let screen = NSScreen.screens.first { $0.frame.contains(point) } ?? currentScreen
        move(to: EdgeGeometry.nearestPlacement(to: point, screen: screen.frame, screenID: screen.displayID))
    }

    private func move(to newPlacement: EdgePlacement) {
        placement = newPlacement
        settings.placement = newPlacement
        model.edge = newPlacement.edge
        model.mode = .collapsed
        model.progress = 0
        model.contentVisible = false
        applyCollapsedLayout(animated: true)
    }

    private func screensChanged() {
        switch model.mode {
        case .collapsed:
            applyCollapsedLayout(animated: false)
        case .open, .closing:
            let layout = openLayout(page: model.page)
            model.dropRect = layout.drop
            model.panelRect = layout.shape
            panel.setFrame(layout.window, display: true)
        case .dragging:
            break
        }
    }

    // MARK: - Geometry

    private var currentScreen: NSScreen {
        NSScreen.screens.first { $0.displayID == placement.screenID && placement.screenID != nil }
            ?? NSScreen.screens.first  // the display with the menu bar; stable, unlike NSScreen.main
            ?? NSScreen.main!
    }

    private func applyCollapsedLayout(animated: Bool) {
        let layout = makeLayout(open: false)
        model.dropRect = layout.drop
        model.panelRect = layout.drop
        panel.setFrame(layout.window, display: true, animate: animated)
        let palette = SoftPalette(model.theme.colorScheme)
        container.dropLayer.configure(dropRect: layout.drop, edge: placement.edge, fill: NSColor(palette.base),
                                      glow: NSColor(palette.dropGlow), glowRadius: palette.dropGlowRadius)
        container.dropLayer.setVisible(true)
    }

    private func makeLayout(open: Bool) -> ShellLayout {
        open ? openLayout(page: model.page) : layout(shapeSize: dropSize)
    }

    private var dropSize: CGSize {
        EdgeGeometry.size(along: ShellMetrics.dropAlong, depth: ShellMetrics.dropDepth, edge: placement.edge)
    }

    private func layout(shapeSize: CGSize, shapeTop: CGFloat? = nil) -> ShellLayout {
        EdgeGeometry.layout(screen: currentScreen.frame, placement: placement, dropSize: dropSize,
                            shapeSize: shapeSize, margin: ShellMetrics.margin, shapeTop: shapeTop)
    }

    /// The open window is big enough for both pages, so switching pages never moves
    /// the window (which could flash a frame); `shape` is the given page's panel.
    private func openLayout(page: ShellModel.Page) -> ShellLayout {
        let maxHeight = currentScreen.visibleFrame.height * 0.85
        let pages: [ShellModel.Page] = [.modules, .settings]
        let sizes = pages.map { panelSize(page: $0, maxHeight: maxHeight) }
        // On the left and right edges the panel hangs down from the top of the drop.
        let dropTop = EdgeGeometry.frame(size: dropSize, placement: placement, screen: currentScreen.frame).maxY
        let top = EdgeGeometry.panelTop(dropTop: dropTop, tallest: sizes.map(\.height).max() ?? 0,
                                        bounds: currentScreen.visibleFrame)
        let layouts = sizes.map { layout(shapeSize: $0, shapeTop: top) }
        let window = layouts.map(\.window).reduce(layouts[0].window) { $0.union($1) }
        let chosen = layouts[pages.firstIndex(of: page) ?? 0]
        return ShellLayout(window: window,
                           drop: EdgeGeometry.convert(chosen.drop, from: chosen.window, to: window),
                           shape: EdgeGeometry.convert(chosen.shape, from: chosen.window, to: window))
    }

    /// The panel is `panelWidth` wide; its height follows the page's content.
    private func panelSize(page: ShellModel.Page, maxHeight: CGFloat) -> CGSize {
        Self.panelSize(host: host, theme: model.theme, edge: placement.edge, page: page,
                       loginItem: model.loginItem, maxHeight: maxHeight)
    }

    static func panelSize(host: ModuleHost, theme: ShellTheme, edge: ScreenEdge, page: ShellModel.Page = .modules,
                          loginItem: LoginItemState = .unavailable, maxHeight: CGFloat) -> CGSize {
        let insets = PanelContent.insets(for: edge)
        let contentWidth = ShellMetrics.panelWidth - insets.leading - insets.trailing
        let content = PanelContent(host: host, theme: theme, page: page, loginItem: loginItem, actions: ShellActions())
            .frame(width: contentWidth)
            .environment(\.colorScheme, theme.colorScheme)
        let height = NSHostingView(rootView: content).fittingSize.height + insets.top + insets.bottom
        return CGSize(width: ShellMetrics.panelWidth, height: ceil(min(height, maxHeight)))
    }
}

/// Saves the shell's state between launches.
struct ShellSettings {
    private let defaults = UserDefaults(suiteName: "app.macwidget.shell") ?? .standard

    var placement: EdgePlacement? {
        get { decode("placement") }
        nonmutating set { encode(newValue, "placement") }
    }

    var theme: ShellTheme? {
        get { decode("theme") }
        nonmutating set { encode(newValue, "theme") }
    }

    /// Module ids in the user's order.
    var moduleOrder: [String]? {
        get { decode("moduleOrder") }
        nonmutating set { encode(newValue, "moduleOrder") }
    }

    /// Ids of modules the user switched off.
    var hiddenModules: [String]? {
        get { decode("hiddenModules") }
        nonmutating set { encode(newValue, "hiddenModules") }
    }

    /// Refresh interval for every module, in minutes; nil = the modules' own.
    var intervalMinutes: Int? {
        get { decode("intervalMinutes") }
        nonmutating set { encode(newValue, "intervalMinutes") }
    }

    private func decode<T: Decodable>(_ key: String) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    private func encode<T: Encodable>(_ value: T?, _ key: String) {
        guard let value, let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: key)
    }
}

/// An NSMenuItem that runs a closure.
@MainActor
private final class ActionMenuItem: NSMenuItem {
    private let handler: @MainActor () -> Void

    init(title: String, handler: @escaping @MainActor () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("not used") }

    @objc private func run() { handler() }
}
