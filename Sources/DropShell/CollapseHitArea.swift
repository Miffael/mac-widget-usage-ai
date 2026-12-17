import CoreGraphics
import SwiftUI

/// While the panel flows back into the drop, the pointer can bring it back. If that
/// worked over the whole panel until the very end, a pointer passing by the big
/// panel would reopen it by accident. So the area that reopens it shrinks in three
/// steps with the animation:
/// 1. during the first third of the animation: the whole panel;
/// 2. during the second third: the frame the shrinking panel had at one third;
/// 3. during the last third: the frame it had at two thirds.
enum CollapseHitArea {
    /// The collapse spring and its start delay (the cards fade out first).
    static let spring = Spring(duration: 0.5, bounce: 0.12)
    static let delay: TimeInterval = 0.08
    /// How long the collapse looks to take; the thirds are counted from this.
    static var duration: TimeInterval { delay + spring.duration }

    /// The collapse animation, shared by the controller so both use the same curve.
    static var animation: Animation { .spring(spring).delay(delay) }

    /// The area (view coordinates) that reopens the panel `elapsed` seconds after
    /// the collapse started from `startProgress` (1 = fully open).
    static func rect(elapsed: TimeInterval, startProgress: CGFloat, drop: CGRect, panel: CGRect) -> CGRect {
        let third = duration / 3
        let snapshot: TimeInterval
        switch elapsed {
        case ..<third: return frame(progress: startProgress, drop: drop, panel: panel)
        case ..<(2 * third): snapshot = third
        default: snapshot = 2 * third
        }
        return frame(progress: progress(at: snapshot, from: startProgress), drop: drop, panel: panel)
    }

    /// Progress of the collapse spring `time` seconds after it was started.
    static func progress(at time: TimeInterval, from startProgress: CGFloat) -> CGFloat {
        let t = max(0, time - delay)
        return CGFloat(spring.value(fromValue: Double(startProgress), toValue: 0, initialVelocity: 0, time: t))
    }

    /// The frame the growing drop occupies at `progress` (same rule as `LiquidSilhouette`).
    static func frame(progress p: CGFloat, drop: CGRect, panel: CGRect) -> CGRect {
        CGRect(x: drop.minX + (panel.minX - drop.minX) * p,
               y: drop.minY + (panel.minY - drop.minY) * p,
               width: max(1, drop.width + (panel.width - drop.width) * p),
               height: max(1, drop.height + (panel.height - drop.height) * p))
    }
}
