import AppKit
import DeltaCore
import Foundation
import SwiftUI
import UniformTypeIdentifiers

private struct DeltaDatabaseSnapshot: Sendable {
    var repositories: [BackupRepository]
    var profiles: [BackupProfile]
    var jobs: [JobRun]
    var jobLogs: [JobLogEntry]
    var snapshots: [ResticSnapshot]
    var snapshotsByRepository: [UUID: [ResticSnapshot]]
    var timeMachineStatesByRepository: [UUID: TimeMachineDestinationState]
    var events: [EventLog]
    var sourceHealthWarnings: [DashboardHealthWarning]
    var acknowledgedWarningIssueCounts: [UUID: Int]

    init(database: DeltaDatabase) throws {
        repositories = try database.fetchRepositories()
        profiles = try database.fetchProfiles()
        jobs = try database.fetchJobRuns(limit: 100)
        if let runningJob = jobs.first(where: { $0.status == .running }) {
            jobLogs = try database.fetchJobLogs(jobID: runningJob.id, limit: 200)
        } else {
            jobLogs = []
        }
        snapshots = try database.fetchSnapshots()
        snapshotsByRepository = try database.fetchSnapshotsByRepository()
        timeMachineStatesByRepository = Dictionary(
            uniqueKeysWithValues: try database.fetchTimeMachineDestinationStates().map { ($0.repositoryID, $0) }
        )
        events = try database.fetchEvents(limit: 200)
        sourceHealthWarnings = DashboardHealthEvaluator().sourceWarnings(profiles: profiles)
        let warningJobs = jobs.filter {
            $0.kind == .backup && $0.status == .warning && $0.profileID != nil
        }
        let issuesByJobID = try database.fetchBackupIssues(jobIDs: warningJobs.map(\.id))
        let acknowledgmentStore = BackupIssueAcknowledgmentStore()
        acknowledgedWarningIssueCounts = Dictionary(uniqueKeysWithValues: warningJobs.compactMap { job in
            guard
                let profileID = job.profileID,
                let issues = issuesByJobID[job.id],
                acknowledgmentStore.allAcknowledged(issues, profileID: profileID)
            else {
                return nil
            }
            return (job.id, issues.count)
        })
    }
}

private struct DeltaSystemStateSnapshot: Sendable {
    var fullDiskAccessStatus: FullDiskAccessStatus
    var launchAgentStatus: LaunchAgentRegistrationStatus
    var appLoginItemStatus: LaunchAgentRegistrationStatus
    var timeMachineFileSystemStatus: TimeMachineFileSystemExtensionStatus
    var timeMachineServiceStatus: LaunchAgentRegistrationStatus
    var timeMachineSetupHelperStatus: LaunchAgentRegistrationStatus
    var timeMachineSystemFingerprint: String?

    static func current() async -> DeltaSystemStateSnapshot {
        let fileSystemStatus = await TimeMachineFileSystemExtensionProbe().check()
        return DeltaSystemStateSnapshot(
            fullDiskAccessStatus: FullDiskAccessProbe().check(),
            launchAgentStatus: LaunchAgentController.status(),
            appLoginItemStatus: AppLoginItemController.status(),
            timeMachineFileSystemStatus: fileSystemStatus,
            timeMachineServiceStatus: TimeMachineServiceController.status(),
            timeMachineSetupHelperStatus: TimeMachineSetupHelperController.status(),
            timeMachineSystemFingerprint: TimeMachineSystemRegistrationFingerprint
                .current()
        )
    }
}

struct ActiveOperation: Identifiable, Equatable {
    var id = UUID()
    var kind: JobKind
    var profileID: UUID?
    var repositoryID: UUID?
    var title: String
    var detail: String
    var startedAt = Date()
}

struct ForceRemovalRequest: Identifiable, Equatable {
    var id: UUID { repository.id }
    var repository: BackupRepository
    var reason: String
}

@MainActor
final class DeltaAppModel: ObservableObject {
    enum Section: String, CaseIterable, Identifiable {
        case dashboard = "Dashboard"
        case backups = "Backups"
        case destinations = "Destinations"
        case restore = "Restore"
        case activity = "Activity"
        case settings = "Settings"

        var id: String { rawValue }

        var symbol: String {
            switch self {
            case .dashboard: "rectangle.grid.2x2"
            case .backups: "externaldrive.badge.plus"
            case .destinations: "externaldrive.connected.to.line.below"
            case .restore: "arrow.uturn.backward.circle"
            case .activity: "waveform.path.ecg"
            case .settings: "gearshape"
            }
        }
    }

    enum SettingsCategory: String, CaseIterable, Identifiable {
        case general
        case permissions
        case defaults
        case updates
        case support

        var id: String { rawValue }

        var title: String {
            switch self {
            case .general:
                return SettingsSurfaceContract.categoryGeneral
            case .permissions:
                return SettingsSurfaceContract.categoryPermissions
            case .defaults:
                return SettingsSurfaceContract.categoryDefaults
            case .updates:
                return SettingsSurfaceContract.categoryUpdates
            case .support:
                return SettingsSurfaceContract.categoryAdvanced
            }
        }

        var symbol: String {
            switch self {
            case .general:
                return "gearshape"
            case .permissions:
                return "lock.shield"
            case .defaults:
                return "slider.horizontal.3"
            case .updates:
                return "arrow.down.circle"
            case .support:
                return "stethoscope"
            }
        }

        var subtitle: String {
            switch self {
            case .general:
                return "Choose how Delta runs scheduled work and behaves on this Mac."
            case .permissions:
                return "Review the macOS access used for unattended and protected backups."
            case .defaults:
                return "Set sensible defaults for new backups and restores."
            case .updates:
                return "Keep Delta current through signed, verified updates."
            case .support:
                return "Inspect diagnostics and local support files."
            }
        }
    }

    @Published var selectedSection: Section = .dashboard
    @Published var selectedSettingsCategory: SettingsCategory = .general
    @Published var repositories: [BackupRepository] = []
    @Published var profiles: [BackupProfile] = []
    @Published var jobs: [JobRun] = []
    @Published var jobLogs: [JobLogEntry] = []
    @Published var snapshots: [ResticSnapshot] = []
    @Published var snapshotsByRepository: [UUID: [ResticSnapshot]] = [:]
    @Published private(set) var timeMachineStatesByRepository: [UUID: TimeMachineDestinationState] = [:]
    @Published private(set) var hasLoadedSoftwareUpdateSafetyState = false
    @Published var snapshotEntryCache: [String: [ResticSnapshotEntry]] = [:]
    @Published var snapshotEntryLoadingKeys: Set<String> = []
    @Published var events: [EventLog] = []
    @Published var sourceHealthWarnings: [DashboardHealthWarning] = []
    @Published var backgroundSecretAccessReports: [RepositorySecretAccessReport] = []
    @Published var fullDiskAccessStatus = FullDiskAccessProbe().check()
    @Published var isWorking = false
    @Published var alertMessage: String?
    @Published var pendingForceRemovalDestination: ForceRemovalRequest?
    @Published var liveLogLines: [ResticOutputEvent] = []
    @Published var activeOperation: ActiveOperation?
    @Published var activeJobID: UUID?
    @Published var activeProgress: ResticProgressSnapshot?
    @Published var activeDisplayedProgressFraction: Double?
    @Published var activeStopRequest: ResticRunStopReason?
    @Published var persistentStoreErrorMessage: String?
    @Published var launchAgentStatus = LaunchAgentController.status()
    @Published var appLoginItemStatus = AppLoginItemController.status()
    @Published var timeMachineFileSystemStatus: TimeMachineFileSystemExtensionStatus = .notInstalled
    @Published var timeMachineServiceStatus = TimeMachineServiceController.status()
    @Published var timeMachineSetupHelperStatus = TimeMachineSetupHelperController.status()
    @Published var timeMachineSystemSupportIsCurrent = false
    @Published var timeMachineSystemRegistrationError: String?
    @Published var scheduledBackupServiceError: String?
    @Published var backupIssueAcknowledgmentRevision = 0
    @Published var acknowledgedWarningIssueCounts: [UUID: Int] = [:]

    var isPersistentStoreAvailable: Bool {
        persistentStoreErrorMessage == nil
    }

    var softwareUpdateReadiness: DeltaSoftwareUpdateReadiness {
        guard hasLoadedSoftwareUpdateSafetyState else {
            return .applicationStateUnavailable
        }
        if isWorking || activeOperation != nil || jobs.contains(where: { $0.status == .running }) {
            return .operationInProgress
        }
        return TimeMachineSoftwareUpdatePolicy().readiness(
            states: timeMachineStatesByRepository,
            stateIsAuthoritative: true
        )
    }

    var scheduledBackupsNeedAgentSetup: Bool {
        profiles.contains { $0.schedule.isEnabled }
            && (launchAgentStatus.blocksScheduledBackups || scheduledBackupServiceError != nil)
    }

    var database: DeltaDatabase?
    let secretStore = KeychainSecretStore()
    let credentialResolver = RepositoryCredentialResolver()
    let bookmarkStore = SecurityScopedBookmarkStore()
    let volumeSourceFactory = BackupVolumeSourceFactory()
    let repositoryValidator = BackupRepositoryValidator()
    let localRepositoryStateInspector = LocalResticRepositoryStateInspector()
    let profileValidator = BackupProfileValidator()
    let backupIssueAcknowledgmentStore = BackupIssueAcknowledgmentStore()
    let runController = ResticRunController()
    let runControlStore = ResticRunControlStore()
    var localOperationIsRunning = false
    var databaseRefreshTask: Task<Void, Never>?
    var reloadTask: Task<Void, Never>?
    var systemStateRefreshTask: Task<Void, Never>?
    var backgroundSecretAccessTask: Task<Void, Never>?
    var backgroundRegistrationTask: Task<Void, Never>?
    var timeMachineRegistrationTask: Task<Void, Never>?
    var activeOperationTask: Task<Void, Never>?
    var snapshotEntryTasks: [String: Task<Void, Never>] = [:]
    var hasPendingTimeMachineSystemAccessRequest = false
    var pendingTimeMachineSystemAccessRequestShowsResultAlert = false
    var lastTimeMachineRegistrationAttemptFingerprint: String?
    var currentTimeMachineSystemFingerprint: String?
    var hasReconciledTimeMachineSystemState = false
    var reloadWasRequested = false
    var lastSystemStateRefreshAt: Date?
    var lastLiveLogWasStatus = false
    var lastOperationalHistoryPruneAt: Date?
    var lastBackgroundSecretAccessCheckAt: Date?
    var lastBackgroundSecretAccessSignature = ""

    init() {
        let result = Self.openDatabase()
        database = result.database
        persistentStoreErrorMessage = result.errorMessage
        alertMessage = result.errorMessage
        if result.errorMessage == nil {
            if let database {
                _ = try? makeCoordinator(database: database).recoverAbandonedRunningJobs()
                pruneOperationalHistoryIfNeeded()
            }
            reload()
            refreshSystemState(force: true)
            startDatabaseRefreshLoop()
        }
    }

    deinit {
        databaseRefreshTask?.cancel()
        reloadTask?.cancel()
        systemStateRefreshTask?.cancel()
        backgroundSecretAccessTask?.cancel()
        backgroundRegistrationTask?.cancel()
        timeMachineRegistrationTask?.cancel()
        activeOperationTask?.cancel()
        for task in snapshotEntryTasks.values {
            task.cancel()
        }
    }

    func reload() {
        guard reopenPersistentStoreIfNeeded(), let database else {
            hasLoadedSoftwareUpdateSafetyState = false
            publishIfChanged(&sourceHealthWarnings, [])
            publishIfChanged(&backgroundSecretAccessReports, [])
            refreshSystemState(force: true)
            return
        }

        guard reloadTask == nil else {
            reloadWasRequested = true
            return
        }

        let shouldReconcileMountedState = !hasReconciledTimeMachineSystemState
        reloadTask = Task { [weak self] in
            let result = await Task.detached(priority: .utility) {
                Result {
                    let manager = TimeMachineDestinationManager(database: database)
                    _ = try manager.recoverInterruptedSystemOperations()
                    if shouldReconcileMountedState {
                        _ = try manager.reconcileMountedSystemStates()
                    }
                    return try DeltaDatabaseSnapshot(database: database)
                }
            }.value
            guard let self, !Task.isCancelled else { return }
            self.reloadTask = nil
            switch result {
            case let .success(snapshot):
                if shouldReconcileMountedState {
                    self.hasReconciledTimeMachineSystemState = true
                }
                self.apply(snapshot)
            case let .failure(error):
                self.alertMessage = error.localizedDescription
            }
            if self.reloadWasRequested {
                self.reloadWasRequested = false
                self.reload()
            }
        }
    }

    private func startDatabaseRefreshLoop() {
        databaseRefreshTask?.cancel()
        databaseRefreshTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let intervalSeconds: Int
                if self.localOperationIsRunning {
                    intervalSeconds = 5
                } else if self.isWorking {
                    intervalSeconds = 2
                } else {
                    intervalSeconds = 8
                }
                try? await Task.sleep(for: .seconds(intervalSeconds))
                guard !Task.isCancelled else { return }
                self.reload()
                self.refreshSystemState()
            }
        }
    }

    private func apply(_ snapshot: DeltaDatabaseSnapshot) {
        let jobsChanged = jobs != snapshot.jobs
        let logsChanged = jobLogs != snapshot.jobLogs

        publishIfChanged(&repositories, snapshot.repositories)
        publishIfChanged(&profiles, snapshot.profiles)
        publishIfChanged(&jobs, snapshot.jobs)
        publishIfChanged(&jobLogs, snapshot.jobLogs)
        publishIfChanged(&snapshots, snapshot.snapshots)
        publishIfChanged(&snapshotsByRepository, snapshot.snapshotsByRepository)
        publishIfChanged(&timeMachineStatesByRepository, snapshot.timeMachineStatesByRepository)
        hasLoadedSoftwareUpdateSafetyState = true
        publishIfChanged(&events, snapshot.events)
        publishIfChanged(&sourceHealthWarnings, snapshot.sourceHealthWarnings)
        publishIfChanged(&acknowledgedWarningIssueCounts, snapshot.acknowledgedWarningIssueCounts)

        refreshBackgroundSecretAccessStatusIfNeeded(repositories: snapshot.repositories)
        synchronizeScheduledBackupsRegistration()
        synchronizeTimeMachineSystemRegistration()
        if jobsChanged || logsChanged {
            reconcileObservedActiveJob(
                jobs: snapshot.jobs,
                jobLogs: snapshot.jobLogs,
                profiles: snapshot.profiles,
                repositories: snapshot.repositories
            )
        }
    }

    func publishIfChanged<Value: Equatable>(_ value: inout Value, _ replacement: Value) {
        if value != replacement {
            value = replacement
        }
    }

    func refreshSystemState(force: Bool = false) {
        let now = Date()
        if !force,
           let lastSystemStateRefreshAt,
           now.timeIntervalSince(lastSystemStateRefreshAt) < 60 {
            return
        }
        guard systemStateRefreshTask == nil else { return }
        lastSystemStateRefreshAt = now

        let database = database
        let shouldReconcileMountedState = hasReconciledTimeMachineSystemState
        systemStateRefreshTask = Task { [weak self] in
            let result = await Task.detached(priority: .utility) {
                let snapshot = await DeltaSystemStateSnapshot.current()
                guard shouldReconcileMountedState, let database else {
                    return (snapshot, false, nil as String?)
                }
                do {
                    let changed = try !TimeMachineDestinationManager(
                        database: database
                    ).reconcileMountedSystemStates().isEmpty
                    return (snapshot, changed, nil as String?)
                } catch {
                    return (
                        snapshot,
                        false,
                        SensitiveLogRedactor.redact(error.localizedDescription)
                    )
                }
            }.value
            guard let self, !Task.isCancelled else { return }
            self.systemStateRefreshTask = nil
            let snapshot = result.0
            self.publishIfChanged(&self.fullDiskAccessStatus, snapshot.fullDiskAccessStatus)
            self.publishIfChanged(&self.launchAgentStatus, snapshot.launchAgentStatus)
            self.publishIfChanged(&self.appLoginItemStatus, snapshot.appLoginItemStatus)
            self.publishIfChanged(&self.timeMachineFileSystemStatus, snapshot.timeMachineFileSystemStatus)
            self.publishIfChanged(&self.timeMachineServiceStatus, snapshot.timeMachineServiceStatus)
            self.publishIfChanged(&self.timeMachineSetupHelperStatus, snapshot.timeMachineSetupHelperStatus)
            self.currentTimeMachineSystemFingerprint = snapshot.timeMachineSystemFingerprint
            self.refreshTimeMachineSystemSupportCurrency()
            self.synchronizeScheduledBackupsRegistration()
            self.synchronizeTimeMachineSystemRegistration()
            if result.1 {
                self.reload()
            }
            if let reconciliationError = result.2 {
                let message = "Delta could not reconcile Time Machine system state: \(reconciliationError)"
                self.alertMessage = message
                try? self.database?.appendEvent(
                    EventLog(level: .error, message: message)
                )
            }
        }
    }

    private func reconcileObservedActiveJob(
        jobs: [JobRun],
        jobLogs: [JobLogEntry],
        profiles: [BackupProfile],
        repositories: [BackupRepository]
    ) {
        guard !localOperationIsRunning else {
            return
        }

        guard let runningJob = jobs
            .filter({ $0.status == .running })
            .max(by: { $0.startedAt < $1.startedAt })
        else {
            isWorking = false
            activeOperation = nil
            activeJobID = nil
            activeProgress = nil
            activeDisplayedProgressFraction = nil
            activeStopRequest = nil
            liveLogLines.removeAll()
            lastLiveLogWasStatus = false
            return
        }

        isWorking = true
        activeJobID = runningJob.id
        activeOperation = observedOperation(
            for: runningJob,
            profiles: profiles,
            repositories: repositories
        )
        activeStopRequest = runControlStore.stopReason(for: runningJob.id)
        activeProgress = runningJob.progressSnapshot
        activeDisplayedProgressFraction = runningJob.progressSnapshot.flatMap {
            BackupProgressEstimator.displayedFraction(for: $0, previous: nil)
        }
        liveLogLines = jobLogs
            .filter { $0.jobID == runningJob.id }
            .sorted { $0.date < $1.date }
            .suffix(200)
            .map { ResticOutputEvent(id: $0.id, date: $0.date, stream: $0.stream, message: $0.message) }
        lastLiveLogWasStatus = false
    }

    private func observedOperation(
        for job: JobRun,
        profiles: [BackupProfile],
        repositories: [BackupRepository]
    ) -> ActiveOperation {
        let profile = job.profileID.flatMap { profileID in profiles.first { $0.id == profileID } }
        let repository = repositories.first { $0.id == job.repositoryID }
        let profileName = profile?.name ?? "scheduled backup"
        let repositoryName = repository?.name ?? "destination"

        let title: String
        let detail: String
        switch job.kind {
        case .initializeRepository:
            title = "Preparing \(repositoryName)"
            detail = "Creating encrypted destination metadata"
        case .backup:
            title = profile.map { "Backing up \($0.name)" } ?? "Running scheduled backups"
            detail = "Saving to \(repositoryName)"
        case .restore:
            title = "Restoring files"
            detail = "Reading from \(repositoryName)"
        case .check:
            title = "Checking \(repositoryName)"
            detail = "Verifying destination integrity"
        case .prune:
            title = "Cleaning up \(profileName)"
            detail = "Applying retention rules to \(repositoryName)"
        }

        return ActiveOperation(
            id: job.id,
            kind: job.kind,
            profileID: job.profileID,
            repositoryID: job.repositoryID,
            title: title,
            detail: detail,
            startedAt: job.startedAt
        )
    }

    func activityLogPage(
        for jobID: UUID,
        before cursor: JobLogCursor? = nil,
        limit: Int = 200,
        issuesOnly: Bool = false
    ) async throws -> JobLogPage {
        guard let database else {
            throw DeltaUIError.message(
                persistentStoreErrorMessage
                    ?? "Delta cannot access its local app data. Reopen Delta and try again."
            )
        }
        return try await Task.detached(priority: .userInitiated) {
            try database.fetchJobLogPage(
                jobID: jobID,
                before: cursor,
                limit: limit,
                issuesOnly: issuesOnly
            )
        }.value
    }

    func showSettings(_ category: SettingsCategory) {
        selectedSettingsCategory = category
        selectedSection = .settings
    }


    func makeCoordinator(database: DeltaDatabase) -> BackupCoordinator {
        BackupCoordinator(
            database: database,
            commandBuilder: ResticCommandBuilder(
                resticExecutableURL: ResticExecutableLocator().locate(),
                secretBridgeURL: Self.secretBridgeURL(),
                secretBridgeArguments: ["--secret-bridge"]
            ),
            runner: ResticRunner(runController: runController),
            runControlStore: runControlStore,
            outputHandler: { [weak self] jobID, event in
                Task { @MainActor [weak self] in
                    self?.activeJobID = jobID
                    self?.appendLiveLog(event)
                }
            }
        )
    }

    func makeRepositoryPasswordManager() -> RepositoryPasswordManager {
        let secretStore = secretStore
        return RepositoryPasswordManager(
            commandBuilder: ResticCommandBuilder(
                resticExecutableURL: ResticExecutableLocator().locate(),
                secretBridgeURL: Self.secretBridgeURL(),
                secretBridgeArguments: ["--secret-bridge"]
            ),
            runner: ResticRunner(),
            loadSavedPassword: { account in
                try secretStore.load(account: account, authenticationPolicy: .failIfInteractionNeeded)
            },
            savePassword: { password, account in
                try secretStore.save(
                    secret: password,
                    account: account,
                    authenticationPolicy: .failIfInteractionNeeded
                )
            }
        )
    }

    func knownRepositoryIDs() throws -> Set<UUID> {
        guard let database else {
            return []
        }
        return Set(try database.fetchRepositories().filter { $0.format == .delta }.map(\.id))
    }

    func requirePersistentDatabase() -> DeltaDatabase? {
        if let persistentStoreErrorMessage {
            alertMessage = persistentStoreErrorMessage
            return nil
        }
        guard let database else {
            let message = "Delta could not open its local database. Backup, destination, and restore actions are disabled until app data opens successfully."
            persistentStoreErrorMessage = message
            alertMessage = message
            return nil
        }
        return database
    }

    func reopenPersistentStoreIfNeeded() -> Bool {
        guard persistentStoreErrorMessage != nil else {
            return true
        }
        do {
            database = try DeltaDatabase.live()
            persistentStoreErrorMessage = nil
            alertMessage = nil
            startDatabaseRefreshLoop()
            return true
        } catch {
            persistentStoreErrorMessage = Self.persistentStoreUnavailableMessage(for: error)
            alertMessage = persistentStoreErrorMessage
            return false
        }
    }


    static func secretBridgeURL() -> URL {
        if let executable = CurrentProcessExecutable.url(),
           FileManager.default.isExecutableFile(atPath: executable.path) {
            return executable
        }
        let executable = URL(fileURLWithPath: CommandLine.arguments.first ?? "")
        return FileManager.default.isExecutableFile(atPath: executable.path)
            ? executable
            : URL(fileURLWithPath: "/usr/bin/false")
    }

    static func openDatabase() -> (database: DeltaDatabase?, errorMessage: String?) {
        do {
            return (try DeltaDatabase.live(), nil)
        } catch {
            return (nil, persistentStoreUnavailableMessage(for: error))
        }
    }

    static func persistentStoreUnavailableMessage(for error: Error) -> String {
        "Delta could not open its Application Support database. Backup, destination, and restore actions are disabled to avoid using temporary state. \(error.localizedDescription)"
    }
}

enum DeltaUIError: Error, LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case let .message(message): message
        }
    }
}
