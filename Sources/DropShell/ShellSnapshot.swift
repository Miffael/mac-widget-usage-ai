import AppKit
import ModuleKit
import SoftKit
import SwiftUI

/// Renders the shell's views to PNG files without putting a window on screen.
/// Used to check the look of the drop, the panel and the liquid morph
/// (`MacWidget --snapshot <folder>`); it needs no screen-recording permission.
/// The PNGs are only a developer check: the app itself draws everything as vectors.
public enum ShellSnapshot {
    @MainActor
    public static func write(host: ModuleHost, to folder: URL) throws -> [URL] {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var written: [URL] = []
        let screen = CGRect(x: 0, y: 0, width: 900, height: 1000)

        func render(_ name: String, edge: ScreenEdge, theme: ShellTheme, open: Bool,
                    progress: CGFloat, contentVisible: Bool, mode: ShellModel.Mode,
                    page: ShellModel.Page = .modules) throws {
            let placement = EdgePlacement(edge: edge, fraction: 0.5)
            let dropSize = EdgeGeometry.size(along: ShellMetrics.dropAlong, depth: ShellMetrics.dropDepth, edge: edge)
            let shapeSize = open ? ShellController.panelSize(host: host, theme: theme, edge: edge, page: page, maxHeight: 900) : dropSize
            // Same rule as the app: on side edges every page hangs from the top of the drop.
            let tallest = [ShellModel.Page.modules, .settings].map {
                ShellController.panelSize(host: host, theme: theme, edge: edge, page: $0, maxHeight: 900).height
            }.max() ?? 0
            let dropTop = EdgeGeometry.frame(size: dropSize, placement: placement, screen: screen).maxY
            let layout = EdgeGeometry.layout(screen: screen, placement: placement, dropSize: dropSize,
                                             shapeSize: shapeSize, margin: ShellMetrics.margin,
                                             shapeTop: open ? EdgeGeometry.panelTop(dropTop: dropTop, tallest: tallest, bounds: screen) : nil)
            let model = ShellModel(host: host, edge: edge, theme: theme)
            model.contentScrolls = false
            model.mode = mode
            model.dropRect = layout.drop
            model.panelRect = open ? layout.shape : layout.drop
            model.progress = progress
            model.contentVisible = contentVisible
            model.page = page

            // A desktop-like backdrop with the screen edge on the right side.
            let backdrop = theme == .dark ? Color(white: 0.32) : Color(red: 0.62, green: 0.70, blue: 0.80)
            let view = ZStack(alignment: alignment(for: edge)) {
                backdrop
                ShellRootView(model: model, drawsRestingBody: true)
                    .frame(width: layout.window.width, height: layout.window.height)
            }
            .frame(width: layout.window.width + 60, height: layout.window.height + 60)

            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            guard let image = renderer.cgImage else { throw CocoaError(.fileWriteUnknown) }
            let url = folder.appendingPathComponent("\(name).png")
            try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: url)
            written.append(url)
        }

        for edge in ScreenEdge.allCases {
            try render("drop-\(edge.rawValue)", edge: edge, theme: .light, open: false,
                       progress: 0, contentVisible: false, mode: .collapsed)
        }
        try render("drop-right-dark", edge: .right, theme: .dark, open: false,
                   progress: 0, contentVisible: false, mode: .collapsed)
        for step in [0.08, 0.2, 0.45, 0.75] {
            try render("morph-\(Int(step * 100))", edge: .right, theme: .light, open: true,
                       progress: step, contentVisible: false, mode: .open)
        }
        try render("panel-right-light", edge: .right, theme: .light, open: true,
                   progress: 1, contentVisible: true, mode: .open)
        try render("panel-right-dark", edge: .right, theme: .dark, open: true,
                   progress: 1, contentVisible: true, mode: .open)
        try render("panel-top-light", edge: .top, theme: .light, open: true,
                   progress: 1, contentVisible: true, mode: .open)
        try render("settings-right-light", edge: .right, theme: .light, open: true,
                   progress: 1, contentVisible: true, mode: .open, page: .settings)
        try render("settings-right-dark", edge: .right, theme: .dark, open: true,
                   progress: 1, contentVisible: true, mode: .open, page: .settings)
        // The Core Animation drop that the app shows at rest (relaxed and swollen poses).
        for edge in [ScreenEdge.right, .top] {
            let placement = EdgePlacement(edge: edge, fraction: 0.5)
            let dropSize = EdgeGeometry.size(along: ShellMetrics.dropAlong, depth: ShellMetrics.dropDepth, edge: edge)
            let layout = EdgeGeometry.layout(screen: screen, placement: placement, dropSize: dropSize,
                                             shapeSize: dropSize, margin: ShellMetrics.margin)
            for swell in [CGFloat(-1), 1] {
                let path = DropLayerView.bellPath(dropRect: layout.drop, edge: edge, swell: swell)
                let scale: CGFloat = 4
                let width = Int(layout.window.width * scale), height = Int(layout.window.height * scale)
                guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { continue }
                context.setFillColor(CGColor(red: 0.62, green: 0.70, blue: 0.80, alpha: 1))
                context.fill(CGRect(x: 0, y: 0, width: width, height: height))
                // Flip to the view's top-left origin, like DropLayerView.isFlipped.
                context.translateBy(x: 0, y: CGFloat(height))
                context.scaleBy(x: scale, y: -scale)
                context.addPath(path)
                context.setFillColor(NSColor(SoftPalette(.light).base).cgColor)
                context.fillPath()
                guard let image = context.makeImage() else { continue }
                let url = folder.appendingPathComponent("layer-\(edge.rawValue)-\(swell > 0 ? "swollen" : "relaxed").png")
                try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: url)
                written.append(url)
            }
        }
        return written
    }

    private static func alignment(for edge: ScreenEdge) -> Alignment {
        switch edge {
        case .top: .top
        case .bottom: .bottom
        case .left: .leading
        case .right: .trailing
        }
    }
}
