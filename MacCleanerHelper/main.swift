import Foundation

/// Root daemon behind `SMAppService`. It exposes exactly two actions — purging memory and
/// flushing the DNS cache — and accepts connections only from the signed app.
final class HelperDelegate: NSObject, NSXPCListenerDelegate, PrivilegedHelperProtocol {
    static let version = PrivilegedHelperConstants.dnsHelperVersion

    private let purgeToolPath = "/usr/sbin/purge"

    // MARK: - NSXPCListenerDelegate

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        // A root service must not talk to anyone but our own app.
        connection.setCodeSigningRequirement(PrivilegedHelperConstants.clientCodeSigningRequirement)
        connection.exportedInterface = NSXPCInterface(with: PrivilegedHelperProtocol.self)
        connection.exportedObject = self
        connection.resume()
        return true
    }

    // MARK: - PrivilegedHelperProtocol

    func purgeMemory(reply: @escaping (Bool, String?) -> Void) {
        let (success, message) = run(purgeToolPath, [])
        reply(success, message)
    }

    func flushDNSCache(reply: @escaping (Bool, String?) -> Void) {
        var outcome = run("/usr/bin/dscacheutil", ["-flushcache"])
        if outcome.0 {
            outcome = run("/usr/bin/killall", ["-HUP", "mDNSResponder"])
        }
        reply(outcome.0, outcome.1)
    }

    /// Fixed paths and arguments only: nothing the caller sends reaches a process.
    private func run(_ path: String, _ arguments: [String]) -> (Bool, String?) {
        guard FileManager.default.isExecutableFile(atPath: path) else {
            return (false, "\(path) is not available on this Mac.")
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments

        let errorPipe = Pipe()
        process.standardOutput = Pipe()
        process.standardError = errorPipe

        do {
            try process.run()
        } catch {
            return (false, error.localizedDescription)
        }

        let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        if process.terminationStatus == 0 {
            return (true, nil)
        }
        let message = String(data: errorData, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return (false, message.isEmpty ? "\(path) exited with status \(process.terminationStatus)." : message)
    }

    func helperVersion(reply: @escaping (String) -> Void) {
        reply(HelperDelegate.version)
    }
}

let delegate = HelperDelegate()
let listener = NSXPCListener(machServiceName: PrivilegedHelperConstants.machServiceName)
listener.delegate = delegate
listener.resume()
RunLoop.main.run()
