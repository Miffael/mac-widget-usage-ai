import CoreGraphics
import Foundation
import Testing
@testable import DropShell

@Suite struct EdgeGeometryTests {
    // A second display to the right of the main one, so origins are not zero.
    let screen = CGRect(x: 1000, y: 100, width: 1600, height: 900)

    @Test func sizeSwapsForVerticalEdges() {
        #expect(EdgeGeometry.size(along: 64, depth: 20, edge: .top) == CGSize(width: 64, height: 20))
        #expect(EdgeGeometry.size(along: 64, depth: 20, edge: .right) == CGSize(width: 20, height: 64))
    }

    @Test(arguments: [
        (ScreenEdge.top, CGPoint(x: 1768, y: 980)),
        (ScreenEdge.bottom, CGPoint(x: 1768, y: 100)),
        (ScreenEdge.left, CGPoint(x: 1000, y: 518)),
        (ScreenEdge.right, CGPoint(x: 2580, y: 518)),
    ])
    func frameTouchesItsEdgeAndIsCentred(edge: ScreenEdge, origin: CGPoint) {
        let size = EdgeGeometry.size(along: 64, depth: 20, edge: edge)
        let frame = EdgeGeometry.frame(size: size, placement: EdgePlacement(edge: edge, fraction: 0.5), screen: screen)
        #expect(frame.origin == origin)
        #expect(frame.size == size)
    }

    @Test func frameStaysOnScreenAtTheEnds() {
        let size = CGSize(width: 320, height: 200)
        let start = EdgeGeometry.frame(size: size, placement: EdgePlacement(edge: .top, fraction: 0), screen: screen)
        let end = EdgeGeometry.frame(size: size, placement: EdgePlacement(edge: .top, fraction: 1), screen: screen)
        #expect(start.minX == screen.minX)
        #expect(end.maxX == screen.maxX)

        let low = EdgeGeometry.frame(size: size, placement: EdgePlacement(edge: .left, fraction: 0), screen: screen)
        #expect(low.minY == screen.minY)
    }

    @Test(arguments: [
        (CGPoint(x: 1800, y: 990), ScreenEdge.top, 0.5),
        (CGPoint(x: 1400, y: 110), ScreenEdge.bottom, 0.25),
        (CGPoint(x: 1010, y: 550), ScreenEdge.left, 0.5),
        (CGPoint(x: 2590, y: 325), ScreenEdge.right, 0.25),
    ])
    func nearestEdgeWins(point: CGPoint, edge: ScreenEdge, fraction: Double) {
        let placement = EdgeGeometry.nearestPlacement(to: point, screen: screen, screenID: 7)
        #expect(placement.edge == edge)
        #expect(abs(placement.fraction - fraction) < 1e-9)
        #expect(placement.screenID == 7)
    }

    @Test func pointOutsideScreenIsClamped() {
        let placement = EdgeGeometry.nearestPlacement(to: CGPoint(x: 900, y: 50), screen: screen)
        #expect(placement.fraction == 0)
    }

    @Test func placementRoundTripsThroughJSON() throws {
        let placement = EdgePlacement(edge: .bottom, fraction: 0.3, screenID: 42)
        let data = try JSONEncoder().encode(placement)
        #expect(try JSONDecoder().decode(EdgePlacement.self, from: data) == placement)
    }
}

@Suite struct ShellLayoutTests {
    let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)

    @Test func windowAddsMarginAwayFromTheEdgeOnly() {
        let rect = CGRect(x: 900, y: 300, width: 100, height: 200)
        let frame = EdgeGeometry.windowFrame(around: rect, edge: .right, margin: 10)
        #expect(frame == CGRect(x: 890, y: 290, width: 110, height: 220))

        let top = EdgeGeometry.windowFrame(around: CGRect(x: 100, y: 780, width: 50, height: 20), edge: .top, margin: 10)
        #expect(top.maxY == 800)
        #expect(top.minY == 770)
    }

    @Test func viewRectFlipsToTopLeftOrigin() {
        let window = CGRect(x: 100, y: 100, width: 200, height: 300)
        let rect = CGRect(x: 120, y: 350, width: 40, height: 30)
        #expect(EdgeGeometry.viewRect(rect, in: window) == CGRect(x: 20, y: 20, width: 40, height: 30))
    }

    @Test func sidePanelHangsFromTheTopOfTheDrop() {
        let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let placement = EdgePlacement(edge: .right, fraction: 0.6)
        let dropSize = CGSize(width: 24, height: 76)
        let dropTop = EdgeGeometry.frame(size: dropSize, placement: placement, screen: screen).maxY
        let top = EdgeGeometry.panelTop(dropTop: dropTop, tallest: 400, bounds: screen)
        #expect(top == dropTop)
        let small = EdgeGeometry.layout(screen: screen, placement: placement, dropSize: dropSize,
                                        shapeSize: CGSize(width: 340, height: 300), margin: 18, shapeTop: top)
        let tall = EdgeGeometry.layout(screen: screen, placement: placement, dropSize: dropSize,
                                       shapeSize: CGSize(width: 340, height: 400), margin: 18, shapeTop: top)
        // Both pages start at the drop's top, wherever their windows are.
        #expect(small.window.maxY - small.shape.minY == dropTop)
        #expect(tall.window.maxY - tall.shape.minY == dropTop)
    }

    /// Not enough room below the drop: the missing height goes up, above the drop.
    @Test func lowDropLiftsThePanelJustEnoughToFit() {
        let bounds = CGRect(x: 0, y: 60, width: 1000, height: 740)
        #expect(EdgeGeometry.panelTop(dropTop: 200, tallest: 400, bounds: bounds) == 460)
        #expect(EdgeGeometry.panelTop(dropTop: 900, tallest: 400, bounds: bounds) == 800)
    }

    @Test func convertKeepsTheSameScreenPlace() {
        let a = CGRect(x: 100, y: 200, width: 50, height: 80)
        let b = CGRect(x: 90, y: 150, width: 80, height: 200)
        let rect = CGRect(x: 10, y: 20, width: 5, height: 6)
        let moved = EdgeGeometry.convert(rect, from: a, to: b)
        // Same rect on screen, worked out through screen coordinates.
        let screenX = a.minX + rect.minX, screenTop = a.maxY - rect.minY
        #expect(moved.minX == screenX - b.minX)
        #expect(moved.minY == b.maxY - screenTop)
        #expect(EdgeGeometry.convert(moved, from: b, to: a) == rect)
    }

    @Test func openLayoutContainsTheDropAndTouchesTheEdge() {
        let placement = EdgePlacement(edge: .right, fraction: 0.5)
        let layout = EdgeGeometry.layout(screen: screen, placement: placement,
                                         dropSize: CGSize(width: 24, height: 76),
                                         shapeSize: CGSize(width: 340, height: 500), margin: 18)
        #expect(layout.window.maxX == screen.maxX)
        #expect(layout.shape.contains(layout.drop))
        #expect(layout.shape.maxX == layout.window.width, "the panel touches the window's edge side")
        #expect(layout.shape.minX == 18, "the margin is on the far side")
    }
}

@Suite struct LiquidOutlineTests {
    @Test func bellStartsAndEndsOnTheEdge() {
        let bell = LiquidOutline.bell(along: 76, depth: 24)
        #expect(bell.first!.y == 0)
        #expect(abs(bell.last!.y) < 1e-9)
        #expect(abs((bell.map(\.y).max() ?? 0) - 24) < 1e-9)
    }

    @Test func raysReachTheFeetAndTheFarSide() {
        let along: CGFloat = 300, depth: CGFloat = 200
        let angles = LiquidOutline.rayAngles
        #expect(angles.first == .pi)
        #expect(abs(angles.last!) < 1e-9)
        for outline in [LiquidOutline.bell(along: along, depth: depth),
                        LiquidOutline.panel(along: along, depth: depth, shoulder: 12, cornerRadius: 28)] {
            let radii = LiquidOutline.radii(outline, along: along, angles: angles)
            #expect(radii.count == angles.count)
            // Both feet are half the base away from the middle; straight up is the full depth.
            #expect(abs(radii.first! - along / 2) < 1)
            #expect(abs(radii.last! - along / 2) < 1)
            let up = angles.indices.min { abs(angles[$0] - .pi / 2) < abs(angles[$1] - .pi / 2) }!
            #expect(abs(radii[up] - depth) < 2)
        }
    }

    @Test func resampleKeepsEndsAndCount() {
        let panel = LiquidOutline.panel(along: 340, depth: 500, shoulder: 12, cornerRadius: 28)
        let samples = LiquidOutline.resample(panel, count: 220)
        #expect(samples.count == 220)
        #expect(samples.first == panel.first)
        #expect(abs(samples.last!.x - panel.last!.x) < 1e-6)
    }

    @Test func placeMapsCanonicalPointsOntoEachEdge() {
        let rect = CGRect(x: 10, y: 20, width: 100, height: 50)
        let point = CGPoint(x: 5, y: 3)  // 5 along the edge, 3 away from it
        #expect(LiquidOutline.place(point, in: rect, edge: .top) == CGPoint(x: 15, y: 23))
        #expect(LiquidOutline.place(point, in: rect, edge: .bottom) == CGPoint(x: 15, y: 67))
        #expect(LiquidOutline.place(point, in: rect, edge: .left) == CGPoint(x: 13, y: 25))
        #expect(LiquidOutline.place(point, in: rect, edge: .right) == CGPoint(x: 107, y: 25))
    }
}

@Suite struct CollapseHitAreaTests {
    let drop = CGRect(x: 316, y: 300, width: 24, height: 76)
    let panel = CGRect(x: 0, y: 300, width: 340, height: 600)

    @Test func shrinksInThreeSteps() {
        let third = CollapseHitArea.duration / 3
        let first = CollapseHitArea.rect(elapsed: 0.01, startProgress: 1, drop: drop, panel: panel)
        let second = CollapseHitArea.rect(elapsed: third + 0.01, startProgress: 1, drop: drop, panel: panel)
        let secondLate = CollapseHitArea.rect(elapsed: 2 * third - 0.01, startProgress: 1, drop: drop, panel: panel)
        let last = CollapseHitArea.rect(elapsed: 2 * third + 0.01, startProgress: 1, drop: drop, panel: panel)
        #expect(first == panel)
        // Within a step the area stays put; each step is smaller than the one before.
        #expect(second == secondLate)
        #expect(second.height < first.height && second.width < first.width)
        #expect(last.height < second.height && last.width < second.width)
        // Every step still covers the drop the panel collapses into.
        for area in [first, second, last] { #expect(area.insetBy(dx: -0.001, dy: -0.001).contains(drop)) }
    }

    @Test func partlyOpenPanelStartsFromItsCurrentSize() {
        let area = CollapseHitArea.rect(elapsed: 0, startProgress: 0.5, drop: drop, panel: panel)
        #expect(area == CollapseHitArea.frame(progress: 0.5, drop: drop, panel: panel))
    }
}
