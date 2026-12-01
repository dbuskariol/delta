import Foundation
import CryptoKit
import MachO

#if canImport(ServiceManagement)
@preconcurrency import ServiceManagement
#endif

public enum CurrentProcessExecutable {
    /// Returns the kernel-authoritative path of the running executable via
    /// `_NSGetExecutablePath`. Unlike `CommandLine.arguments.first`, this
    /// remains accurate when `launchd`/`xpcproxy` spawns an `SMAppService`
    /// `BundleProgram` agent with a relative `argv[0]` and `cwd = /`.
    public static func url() -> URL? {
        var size: UInt32 = 0
        _ = _NSGetExecutablePath(nil, &size)
        guard size > 0 else {
            return Bundle.main.executableURL?.resolvingSymlinksInPath()
        }
        var buffer = [CChar](repeating: 0, count: Int(size))
        guard _NSGetExecutablePath(&buffer, &size) == 0 else {
            return Bundle.main.executableURL?.resolvingSymlinksInPath()
        }
        let rawPath = buffer.withUnsafeBufferPointer { pointer -> String in
            guard let baseAddress = pointer.baseAddress else { return "" }
            return String(cString: baseAddress)
        }
        guard !rawPath.isEmpty else {
            return Bundle.main.executableURL?.resolvingSymlinksInPath()
        }
        return URL(fileURLWithPath: rawPath).standardizedFileURL.resolvingSymlinksInPath()
    }
}

public enum LaunchAgentRegistrationStatus: Equatable, Sendable {
    case enabled
    case requiresApproval
    case notRegistered
    case notFound
    case unavailable
    case unknown(String)

    public var displayName: String {
        switch self {
        case .enabled: "Ready"
        case .requiresApproval: "Needs Approval"
        case .notRegistered: "Off"
        case .notFound: "Needs Reinstall"
        case .unavailable: "Unavailable"
        case .unknown: "Unknown"
        }
    }

    public var detail: String {
        switch self {
        case .enabled:
            return "Scheduled backups can run while Delta is closed."
        case .requiresApproval:
            return "Approve Delta in Login Items to allow scheduled backups."
        case .notRegistered:
            return "Turn on Scheduled Backups to run scheduled profiles while Delta is closed."
        case .notFound:
            return "Delta's scheduled-backup service could not be found in the app bundle."
        case .unavailable:
            return "Scheduled Backups are unavailable on this macOS version."
        case .unknown:
            return "macOS returned an unknown schedule status."
        }
    }

    public var blocksScheduledBackups: Bool {
        self != .enabled
    }

    public var stableValue: String {
        switch self {
        case .enabled: "enabled"
        case .requiresApproval: "requiresApproval"
        case .notRegistered: "notRegistered"
        case .notFound: "notFound"
        case .unavailable: "unavailable"
        case let .unknown(value): "unknown:\(value)"
        }
    }

    static func parse(_ rawValue: String) -> LaunchAgentRegistrationStatus {
        let normalized = rawValue
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        switch normalized {
        case "enabled":
            return .enabled
        case "requiresapproval", "requires_approval", "requires approval":
            return .requiresApproval
        case "notregistered", "not_registered", "not registered":
            return .notRegistered
        case "notfound", "not_found", "not found":
            return .notFound
        case "unavailable":
            return .unavailable
        default:
            if normalized.contains("rawvalue: 0") || normalized == "0" {
                return .notRegistered
            }
            if normalized.contains("rawvalue: 1") || normalized == "1" {
                return .enabled
            }
            if normalized.contains("rawvalue: 2") || normalized == "2" {
                return .requiresApproval
            }
            if normalized.contains("rawvalue: 3") || normalized == "3" {
                return .notFound
            }
            return .unknown(rawValue)
        }
    }
}

public enum LaunchAgentRegistrationAction: Equatable, Sendable {
    case none
    case register
    case reregister
}

public enum ServiceManagementReregistrationPolicy {
    private static let retryDelays: [Duration] = [
        .milliseconds(250),
        .milliseconds(500),
        .seconds(1)
    ]

    public static func accepts(_ status: LaunchAgentRegistrationStatus) -> Bool {
        status == .enabled || status == .requiresApproval
    }

    /// Service Management's asynchronous unregister completion can precede
    /// Background Task Management fully retiring the old record. Retry only
    /// while macOS still reports no registration; approval, denial, missing
    /// artifacts, and unknown states remain authoritative and fail closed.
    public static func retryDelay(
        afterFailedAttempt attempt: Int,
        status: LaunchAgentRegistrationStatus
    ) -> Duration? {
        guard status == .notRegistered, retryDelays.indices.contains(attempt) else {
            return nil
        }
        return retryDelays[attempt]
    }
}

public enum LaunchAgentRegistrationPolicy {
    public static func action(
        status: LaunchAgentRegistrationStatus,
        hasEnabledSchedules: Bool,
        registeredFingerprint: String?,
        currentFingerprint: String?
    ) -> LaunchAgentRegistrationAction {
        guard hasEnabledSchedules else {
            return .none
        }

        switch status {
        case .notRegistered:
            return .register
        case .notFound:
            // A previous app version may have left Service Management unable to
            // resolve the registration even though the current signed bundle now
            // contains both required artifacts. Registering again refreshes that
            // stale entry without touching profiles, credentials, or backup data.
            return currentFingerprint == nil ? .none : .register
        case .enabled:
            guard let currentFingerprint else {
                return .none
            }
            return registeredFingerprint == currentFingerprint ? .none : .reregister
        case .requiresApproval, .unavailable, .unknown:
            return .none
        }
    }
}

public enum LaunchAgentRegistrationFingerprint {
    public static func current(
        bundle: Bundle = .main,
        plistName: String = LaunchAgentController.defaultPlistName
    ) -> String? {
        let plistURL = LaunchAgentBundleLayout.plistURL(in: bundle, plistName: plistName)
        let executableURL = LaunchAgentBundleLayout.agentExecutableURL(in: bundle)
        guard
            let executableData = try? Data(contentsOf: executableURL),
            let plistData = try? Data(contentsOf: plistURL)
        else {
            return nil
        }
        return fingerprint(executableData: executableData, plistData: plistData)
    }

    public static func fingerprint(executableData: Data, plistData: Data) -> String {
        var hasher = SHA256()
        hasher.update(data: executableData)
        hasher.update(data: plistData)
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

}

public enum LaunchAgentBundleLayout {
    public static let agentExecutableRelativePath = "Contents/Resources/DeltaAgent"
    public static let launchAgentsRelativePath = "Contents/Library/LaunchAgents"

    public static func agentExecutableURL(in bundle: Bundle) -> URL {
        bundle.bundleURL.appendingPathComponent(agentExecutableRelativePath)
    }

    public static func plistURL(in bundle: Bundle, plistName: String) -> URL {
        bundle.bundleURL
            .appendingPathComponent(launchAgentsRelativePath, isDirectory: true)
            .appendingPathComponent(plistName)
    }

    public static func mainAppExecutableURL(forAgentExecutableURL executableURL: URL) -> URL {
        executableURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("MacOS/Delta")
    }
}

#if canImport(ServiceManagement)
enum ServiceManagementRegistration {
    static func status(of service: SMAppService) -> LaunchAgentRegistrationStatus {
        switch service.status {
        case .enabled:
            return .enabled
        case .requiresApproval:
            return .requiresApproval
        case .notRegistered:
            return .notRegistered
        case .notFound:
            return .notFound
        @unknown default:
            return LaunchAgentRegistrationStatus.parse("\(service.status)")
        }
    }

    static func reregister(_ service: SMAppService) async throws {
        try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<Void, Error>) in
            service.unregister { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }

        var failedAttempt = 0
        while true {
            do {
                try service.register()
                return
            } catch {
                let currentStatus = status(of: service)
                if ServiceManagementReregistrationPolicy.accepts(currentStatus) {
                    return
                }
                guard let delay = ServiceManagementReregistrationPolicy.retryDelay(
                    afterFailedAttempt: failedAttempt,
                    status: currentStatus
                ) else {
                    throw error
                }
                try await Task.sleep(for: delay)
                failedAttempt += 1
            }
        }
    }
}
#endif

public enum LaunchAgentController {
    public static let defaultPlistName = "com.delta.backup.agent.plist"

    public static func register(plistName: String = defaultPlistName) throws {
        #if canImport(ServiceManagement)
        try SMAppService.agent(plistName: plistName).register()
        #endif
    }

    public static func unregister(plistName: String = defaultPlistName) throws {
        #if canImport(ServiceManagement)
        try SMAppService.agent(plistName: plistName).unregister()
        #endif
    }

    public static func reregister(plistName: String = defaultPlistName) async throws {
        #if canImport(ServiceManagement)
        let service = SMAppService.agent(plistName: plistName)
        try await ServiceManagementRegistration.reregister(service)
        #endif
    }

    public static func status(plistName: String = defaultPlistName) -> LaunchAgentRegistrationStatus {
        #if canImport(ServiceManagement)
        return ServiceManagementRegistration.status(
            of: SMAppService.agent(plistName: plistName)
        )
        #else
        return .unavailable
        #endif
    }
}

public enum AppLoginItemController {
    public static func register() throws {
        #if canImport(ServiceManagement)
        try SMAppService.mainApp.register()
        #endif
    }

    public static func unregister() throws {
        #if canImport(ServiceManagement)
        try SMAppService.mainApp.unregister()
        #endif
    }

    public static func status() -> LaunchAgentRegistrationStatus {
        #if canImport(ServiceManagement)
        return ServiceManagementRegistration.status(of: SMAppService.mainApp)
        #else
        return .unavailable
        #endif
    }
}

public enum FullDiskAccessGuide {
    public static let settingsURL = URL(
        string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_AllFiles"
    )!
}

public enum LoginItemsGuide {
    public static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension")!
}

public enum NotificationSettingsGuide {
    public static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!
}
