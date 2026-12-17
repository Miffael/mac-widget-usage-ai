import Foundation

public struct CommandResult: Sendable {
    public var exitCode: Int32
    public var stdout: Data
    public var stderr: Data

    public init(exitCode: Int32, stdout: Data, stderr: Data) {
        self.exitCode = exitCode
        self.stdout = stdout
        self.stderr = stderr
    }

    public var stderrText: String {
        String(decoding: stderr, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Runs a command-line program. A protocol, so tests can feed recorded output.
public protocol CommandRunning: Sendable {
    func run(executable: String, arguments: [String], timeout: TimeInterval) async throws -> CommandResult
}

/// Runs a real process.
///
/// A GUI app does not inherit the shell's PATH, so the CLI is started by absolute path
/// and gets a PATH with the usual user locations added. It runs in the temporary
/// folder so it does not pick up settings of whatever folder the app was started from.
public struct ProcessRunner: CommandRunning {
    public init() {}

    public func run(executable: String, arguments: [String], timeout: TimeInterval) async throws -> CommandResult {
        guard FileManager.default.isExecutableFile(atPath: executable) else {
            throw ProviderError.cliNotFound(path: executable)
        }
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(with: Result {
                    try Self.runBlocking(executable: executable, arguments: arguments, timeout: timeout)
                })
            }
        }
    }

    private static func runBlocking(executable: String, arguments: [String], timeout: TimeInterval) throws -> CommandResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.currentDirectoryURL = FileManager.default.temporaryDirectory
        process.environment = environment()
        process.standardInput = FileHandle.nullDevice

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        do {
            try process.run()
        } catch {
            throw ProviderError.commandFailed(exitCode: -1, message: error.localizedDescription)
        }

        // Read both pipes at the same time: if one fills up while we wait on the
        // other, the child blocks and never exits.
        let output = OutputBuffers()
        let readers = DispatchGroup()
        for (pipe, isStdout) in [(outPipe, true), (errPipe, false)] {
            readers.enter()
            DispatchQueue.global(qos: .utility).async {
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                output.store(data, isStdout: isStdout)
                readers.leave()
            }
        }

        if readers.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            throw ProviderError.timedOut(seconds: timeout)
        }
        process.waitUntilExit()
        let (stdout, stderr) = output.values()
        return CommandResult(exitCode: process.terminationStatus, stdout: stdout, stderr: stderr)
    }

    static func environment() -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let extra = ["\(home)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]
        let current = (env["PATH"] ?? "").split(separator: ":").map(String.init)
        env["PATH"] = (extra + current.filter { !extra.contains($0) }).joined(separator: ":")
        env["NO_COLOR"] = "1"
        return env
    }
}

private final class OutputBuffers: @unchecked Sendable {
    private let lock = NSLock()
    private var stdout = Data()
    private var stderr = Data()

    func store(_ data: Data, isStdout: Bool) {
        lock.lock()
        defer { lock.unlock() }
        if isStdout { stdout = data } else { stderr = data }
    }

    func values() -> (Data, Data) {
        lock.lock()
        defer { lock.unlock() }
        return (stdout, stderr)
    }
}

/// Home-relative default path of a CLI installed into ~/.local/bin.
public func defaultCLIPath(_ name: String) -> String {
    FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin/\(name)").path
}
