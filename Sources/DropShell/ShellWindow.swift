import AppKit
import SwiftUI

/// A borderless, transparent panel that floats above all windows, on every Space
/// and over full-screen apps, and never takes focus from the app the user works in.
final class ShellPanel: NSPanel {
    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        // isFloatingPanel resets `level` to .floating, so it must come first.
        isFloatingPanel = true
        // Above the menu bar, so the drop can sit on the top edge too.
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isMovable = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isReleasedWhenClosed = false
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// The panel's content view. It hosts the SwiftUI views and passes hover, drag and
/// right-click to the controller. AppKit handles these here because SwiftUI's own
/// hover and drag do not work reliably in a window that moves under the pointer
/// and never becomes key.
final class ShellHostingView: NSHostingView<ShellRootView> {
    weak var controller: ShellController?
    private var trackingArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseEntered(with event: NSEvent) { controller?.pointerEntered() }
    override func mouseExited(with event: NSEvent) { controller?.pointerExited() }
    override func mouseMoved(with event: NSEvent) { controller?.pointerMoved() }

    override func mouseDown(with event: NSEvent) {
        if controller?.pointerDown() != true { super.mouseDown(with: event) }
    }

    override func mouseDragged(with event: NSEvent) {
        if controller?.pointerDragged() != true { super.mouseDragged(with: event) }
    }

    override func mouseUp(with event: NSEvent) {
        if controller?.pointerUp() != true { super.mouseUp(with: event) }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        controller?.contextMenu()
    }
}

extension NSScreen {
    /// The display's `NSScreenNumber`, stable while the display stays connected.
    var displayID: UInt32? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}
