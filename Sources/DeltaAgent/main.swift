import DeltaCore
import Foundation
import OSLog

enum DeltaAgentMain {
    private static let logger = Logger(subsystem: "com.delta.backup", category: "DeltaAgent")

    static func run() -> Int32 {
        do {
            switch try DeltaAgentInvocation.command(arguments: Array(CommandLine.arguments.dropFirst())) {
            case .status:
                print("DeltaAgent ready")
                return 0
            case .dryRun:
                print("DeltaAgent ready; dry run did not start scheduled backups.")
                return 0
            case .runDueBackups:
                return execMainAppForDueBackups()
            }
        } catch let error as DeltaAgentArgumentError {
            fputs("DeltaAgent error: \(error.localizedDescription)\n", stderr)
            return 64
        } catch {
            fputs("DeltaAgent error: \(error.localizedDescription)\n", stderr)
            return 1
        }
    }

    private static func execMainAppForDueBackups() -> Int32 {
        guard let deltaURL = mainAppURL() else {
            let message = "DeltaAgent could not locate the main Delta executable."
            logger.error("\(message, privacy: .public)")
            fputs("\(message)\n", stderr)
            return 1
        }
        var arguments: [UnsafeMutablePointer<CChar>?] = [
            strdup(deltaURL.path),
            strdup("--run-due-backups"),
            nil
        ]
        defer {
            for argument in arguments where argument != nil {
                free(argument)
            }
        }

        execv(deltaURL.path, &arguments)
        let execErrno = errno
        logger.error("DeltaAgent execv failed for \(deltaURL.path, privacy: .public): errno=\(execErrno, privacy: .public)")
        perror("DeltaAgent exec")
        return 1
    }

    private static func mainAppURL() -> URL? {
        if let executable = CurrentProcessExecutable.url() {
            let bundledMainApp = LaunchAgentBundleLayout.mainAppExecutableURL(forAgentExecutableURL: executable)
            if FileManager.default.isExecutableFile(atPath: bundledMainApp.path) {
                return bundledMainApp
            }
            let sibling = executable.deletingLastPathComponent().appendingPathComponent("Delta")
            if FileManager.default.isExecutableFile(atPath: sibling.path) {
                return sibling
            }
        }
        if let bundled = Bundle.main.url(forAuxiliaryExecutable: "Delta"),
           FileManager.default.isExecutableFile(atPath: bundled.path) {
            return bundled
        }
        return nil
    }
}

exit(DeltaAgentMain.run())
