import SwiftUI

/// How much attention a module needs. The shell tints the collapsed drop by the
/// highest level among all modules.
public enum ModuleLevel: Int, Comparable, Sendable, CaseIterable {
    /// No data yet, or the data could not be read.
    case unknown
    case normal
    case warning
    case critical

    public static func < (lhs: ModuleLevel, rhs: ModuleLevel) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// The contract every module of the widget follows.
///
/// The shell (the drop and its panel) owns layout, animation, the card frame with the
/// module's icon and title, and the refresh schedule. A module owns its data and draws
/// its icon and the body of its card. Everything is vector: no bitmaps. Modules are
/// `@Observable` classes, so the shell redraws when `level` or the card's data change.
@MainActor
public protocol WidgetModule: AnyObject, Sendable {
    /// Stable identifier, used to save order and visibility settings.
    var id: String { get }
    var title: String { get }
    /// How often the shell asks for fresh data.
    var refreshInterval: Duration { get }
    /// Shown on the collapsed drop.
    var level: ModuleLevel { get }
    /// Fetch fresh data. Must not throw: a module keeps its own error state.
    func refresh() async
    /// The module's icon, drawn with vector shapes or SF Symbols. The shell puts it
    /// on a small raised disc, about 18 pt.
    func makeIcon() -> AnyView
    /// The body of the module's card in the expanded panel (below the icon and title).
    func makeCard() -> AnyView
}
