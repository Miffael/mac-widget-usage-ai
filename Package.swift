// swift-tools-version: 6.0
import PackageDescription

// "An app inside an app": the shell (drop + panel) knows nothing about Claude or
// Antigravity. It hosts a list of modules that follow the ModuleKit contract.
//
//   SoftKit            shared design system: palette, soft (neumorphic) surfaces, ring
//   ModuleKit          contract between the shell and modules + the refresh host
//   UsageLimitsCore    data layer of the usage-limits modules (CLI runners, parsers)
//   UsageLimitsModule  the usage-limits module: one instance per provider
//   LocalModelsModule  work handed to local Ollama models (from the bridges' journal)
//   DropShell          the shell UI: the drop, the panel, the window, edge snapping
//   MacWidget          the app: wires the shell to the list of registered modules
//
// A new module = a new target that depends on ModuleKit, plus one line in the app's
// module list. The shell does not change.
let package = Package(
    name: "MacWidget",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "MacWidget", targets: ["MacWidget"]),
    ],
    targets: [
        .target(name: "SoftKit"),
        .target(name: "ModuleKit"),
        .target(name: "UsageLimitsCore"),
        .target(name: "UsageLimitsModule", dependencies: ["ModuleKit", "SoftKit", "UsageLimitsCore"]),
        .target(name: "LocalModelsModule", dependencies: ["ModuleKit", "SoftKit"]),
        .target(name: "DropShell", dependencies: ["ModuleKit", "SoftKit"]),
        .executableTarget(name: "MacWidget", dependencies: ["ModuleKit", "DropShell", "UsageLimitsCore", "UsageLimitsModule", "LocalModelsModule"]),
        .testTarget(name: "UsageLimitsCoreTests", dependencies: ["UsageLimitsCore"]),
        .testTarget(name: "DropShellTests", dependencies: ["DropShell"]),
        .testTarget(name: "LocalModelsModuleTests", dependencies: ["LocalModelsModule", "ModuleKit"]),
        .testTarget(name: "UsageLimitsModuleTests", dependencies: ["UsageLimitsModule", "ModuleKit", "UsageLimitsCore"]),
    ]
)
