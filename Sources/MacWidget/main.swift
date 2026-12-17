import AppKit
import DropShell
import LocalModelsModule
import Foundation
import ModuleKit
import UsageLimitsCore
import UsageLimitsModule

// The list of modules the shell hosts. A new module is one more line here.
@MainActor
func registeredModules() -> [any WidgetModule] {
    [
        UsageLimitsModule.claude(),
        UsageLimitsModule.antigravity(),
        LocalModelsModule(),
    ]
}

// Console mode, for checking the data without the UI.
//
//   MacWidget --dump          JSON with every usage module's limits (or its error)
//   MacWidget --dump --text   the same as short human-readable lines

@MainActor
func dump(asText: Bool) async throws -> Bool {
    // Same path the shell will use: the host refreshes the registered modules.
    let host = ModuleHost(modules: registeredModules())
    await host.refreshAll()

    let outcomes = host.modules.compactMap { $0 as? UsageLimitsModule }.map { module in
        ProviderOutcome(providerID: module.id, displayName: module.title, report: module.report, error: module.lastError)
    }

    if asText {
        let reset = DateFormatter()
        reset.dateFormat = "EEE d MMM HH:mm"
        for outcome in outcomes {
            guard let report = outcome.report else {
                print("\(outcome.displayName): error: \(outcome.error ?? "unknown")")
                continue
            }
            for group in report.groups {
                let title = report.groups.count > 1 ? "\(report.displayName) / \(group.name)" : report.displayName
                for window in group.windows {
                    let name = window.kind == .fiveHour ? "5h" : "week"
                    let label = window.label.map { " (\($0))" } ?? ""
                    let percent = Int((window.usedFraction * 100).rounded())
                    let resets = window.resetsAt.map { " · resets \(reset.string(from: $0))" } ?? ""
                    print("\(title) · \(name)\(label): \(percent)% used\(resets)")
                }
            }
        }
        print("Drop level: \(host.level)")
    } else {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        print(String(decoding: try encoder.encode(outcomes), as: UTF8.self))
    }
    return outcomes.allSatisfy { $0.report != nil }
}

let argumentList = Array(CommandLine.arguments.dropFirst())
// `--snapshot <folder>` takes a value; everything else is a flag.
let snapshotFolder = argumentList.firstIndex(of: "--snapshot").flatMap { argumentList.indices.contains($0 + 1) ? argumentList[$0 + 1] : nil }
let arguments = Set(argumentList).subtracting(snapshotFolder.map { [$0] } ?? [])
let known: Set = ["--dump", "--text", "--expanded", "--snapshot"]

guard arguments.isSubset(of: known), arguments.contains("--snapshot") == (snapshotFolder != nil) else {
    print("""
    Usage:
      MacWidget                 run the widget (drop on the screen edge)
      MacWidget --expanded      run it with the panel open (to check the layout)
      MacWidget --dump          print subscription limits as JSON
      MacWidget --dump --text   print them as text
      MacWidget --snapshot DIR  render the drop and the panel to PNG files in DIR
    """)
    exit(64)
}

if arguments.contains("--dump") {
    let allRead = try await dump(asText: arguments.contains("--text"))
    exit(allRead ? 0 : 1)
}

if let snapshotFolder {
    let host = ModuleHost(modules: registeredModules())
    await host.refreshAll()
    for url in try ShellSnapshot.write(host: host, to: URL(fileURLWithPath: snapshotFolder)) {
        print(url.path)
    }
    exit(0)
}

// The widget: no Dock icon, no menu bar; quit from the drop's right-click menu.
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let shell = ShellController(host: ModuleHost(modules: registeredModules()))
shell.show(expanded: arguments.contains("--expanded"))
app.run()
