import AppKit
import DeltaCore
import Foundation
import UniformTypeIdentifiers

extension DeltaAppModel {
    func runNow(profile: BackupProfile) {
        startBackup(profile: profile, isResume: false)
    }

    func resumeBackup(profile: BackupProfile) {
        startBackup(profile: profile, isResume: true)
    }

    private func startBackup(profile: BackupProfile, isResume: Bool) {
        guard let database = requirePersistentDatabase() else { return }
        guard let repository = repositories.first(where: { $0.id == profile.repositoryID }) else {
            alertMessage = "Destination for this profile no longer exists."
            return
        }
        guard repository.format == .delta else {
            alertMessage = "This profile points to a Time Machine destination. Use Back Up Now from that destination instead."
            return
        }
        let coordinator = makeCoordinator(database: database)
        performBackgroundJobWork(
            activeOperation: ActiveOperation(
                kind: .backup,
                profileID: profile.id,
                repositoryID: repository.id,
                title: "\(isResume ? "Resuming" : "Backing up") \(profile.name)",
                detail: "\(isResume ? "Continuing backup to" : "Saving to") \(repository.name)"
            )
        ) {
            [try coordinator.runBackup(profile: profile, repository: repository)]
        }
    }

    func pauseActiveBackup() {
        guard requirePersistentDatabase() != nil else { return }
        guard isWorking, activeOperation?.kind == .backup, activeStopRequest == nil else {
            return
        }
        requestActiveStop(.pause)
    }

    func cancelActiveJob() {
        guard requirePersistentDatabase() != nil else { return }
        guard isWorking, activeOperation != nil, activeStopRequest == nil else {
            return
        }
        requestActiveStop(.cancel)
    }

    func initializeRepository(_ repository: BackupRepository) {
        guard let database = requirePersistentDatabase() else { return }
        if repository.format == .timeMachine {
            if timeMachineStatesByRepository[repository.id]?.blocksConfigurationChanges == true {
                alertMessage = "Disconnect this Time Machine disk before repairing its remote storage."
                return
            }
            let manager = TimeMachineDestinationManager(database: database)
            performBackgroundJobWork(
                activeOperation: ActiveOperation(
                    kind: .initializeRepository,
                    profileID: nil,
                    repositoryID: repository.id,
                    title: "Preparing \(repository.name)",
                    detail: "Verifying remote Time Machine storage"
                )
            ) {
                [try manager.prepareRemoteStore(repository)]
            }
            return
        }
        let coordinator = makeCoordinator(database: database)
        performBackgroundJobWork(
            activeOperation: ActiveOperation(
                kind: .initializeRepository,
                profileID: nil,
                repositoryID: repository.id,
                title: "Preparing \(repository.name)",
                detail: "Creating encrypted destination metadata"
            )
        ) {
            [try coordinator.initializeRepository(repository)]
        }
    }


    func checkRepository(_ repository: BackupRepository) {
        guard let database = requirePersistentDatabase() else { return }
        if repository.format == .timeMachine {
            if timeMachineStatesByRepository[repository.id]?.blocksConfigurationChanges == true {
                alertMessage = "Disconnect this Time Machine disk before verifying its remote storage."
                return
            }
            let manager = TimeMachineDestinationManager(database: database)
            performBackgroundJobWork(
                activeOperation: ActiveOperation(
                    kind: .check,
                    profileID: nil,
                    repositoryID: repository.id,
                    title: "Checking \(repository.name)",
                    detail: "Authenticating the latest remote Time Machine generation"
                )
            ) {
                [try manager.checkRemoteStore(repository)]
            }
            return
        }
        let coordinator = makeCoordinator(database: database)
        performBackgroundJobWork(
            activeOperation: ActiveOperation(
                kind: .check,
                profileID: nil,
                repositoryID: repository.id,
                title: "Checking \(repository.name)",
                detail: "Verifying destination integrity"
            )
        ) {
            [try coordinator.check(repository: repository, readDataSubset: "1/100")]
        }
    }

    func prune(profile: BackupProfile) {
        guard let database = requirePersistentDatabase() else { return }
        guard let repository = repositories.first(where: { $0.id == profile.repositoryID }) else {
            alertMessage = "Destination for this profile no longer exists."
            return
        }
        guard repository.format == .delta else {
            alertMessage = "This profile points to a Time Machine destination. Use that destination's Time Machine controls instead."
            return
        }
        let coordinator = makeCoordinator(database: database)
        performBackgroundJobWork(
            activeOperation: ActiveOperation(
                kind: .prune,
                profileID: profile.id,
                repositoryID: repository.id,
                title: "Cleaning up \(profile.name)",
                detail: "Applying retention rules to \(repository.name)"
            )
        ) {
            [try coordinator.forgetAndPrune(profile: profile, repository: repository)]
        }
    }

    func runDueBackups() {
        guard let database = requirePersistentDatabase() else { return }
        guard !DeltaAppPreferences.bool(for: DeltaAppPreferenceKeys.pausesScheduledBackups, default: false) else {
            alertMessage = "Scheduled backups are paused. Resume scheduled backups in Settings or run a manual backup from a profile."
            return
        }
        let coordinator = makeCoordinator(database: database)
        performBackgroundJobWork(
            activeOperation: ActiveOperation(
                kind: .backup,
                profileID: nil,
                repositoryID: nil,
                title: "Running scheduled backups",
                detail: "Checking due profiles and available destinations"
            )
        ) {
            try coordinator.runDueBackups()
        }
    }

    func refreshSnapshots(repository: BackupRepository) {
        guard let database = requirePersistentDatabase() else { return }
        guard repository.format == .delta else {
            alertMessage = "Time Machine backup history is managed by macOS. Open Time Machine to browse it."
            return
        }
        let coordinator = makeCoordinator(database: database)
        performBackgroundWork(
            activeOperation: ActiveOperation(
                kind: .check,
                profileID: nil,
                repositoryID: repository.id,
                title: "Refreshing restore points",
                detail: "Reading snapshots from \(repository.name)"
            )
        ) {
            _ = try coordinator.refreshSnapshots(repository: repository)
        }
    }

    func snapshotEntryCacheKey(repositoryID: UUID, snapshotID: String, directoryPath: String?) -> String {
        "\(repositoryID.uuidString)|\(snapshotID)|\(directoryPath ?? "")"
    }

    func snapshotEntries(repositoryID: UUID, snapshotID: String, directoryPath: String?) -> [ResticSnapshotEntry]? {
        snapshotEntryCache[snapshotEntryCacheKey(repositoryID: repositoryID, snapshotID: snapshotID, directoryPath: directoryPath)]
    }

    func isLoadingSnapshotEntries(repositoryID: UUID, snapshotID: String, directoryPath: String?) -> Bool {
        snapshotEntryLoadingKeys.contains(snapshotEntryCacheKey(repositoryID: repositoryID, snapshotID: snapshotID, directoryPath: directoryPath))
    }

    func loadSnapshotEntries(repository: BackupRepository, snapshotID: String, directoryPath: String?, force: Bool = false) {
        guard let database = requirePersistentDatabase() else { return }
        guard repository.format == .delta else {
            alertMessage = "Time Machine backup history is managed by macOS. Open Time Machine to browse it."
            return
        }
        guard !snapshotID.isEmpty else {
            return
        }
        guard !isWorking else {
            alertMessage = "Wait for the current Delta job to finish before browsing restore point contents."
            return
        }
        let key = snapshotEntryCacheKey(repositoryID: repository.id, snapshotID: snapshotID, directoryPath: directoryPath)
        if !force, snapshotEntryCache[key] != nil {
            return
        }
        guard !snapshotEntryLoadingKeys.contains(key) else {
            return
        }
        snapshotEntryLoadingKeys.insert(key)
        let coordinator = makeCoordinator(database: database)
        snapshotEntryTasks[key]?.cancel()
        snapshotEntryTasks[key] = Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                Result {
                    try coordinator.listSnapshotEntries(
                        repository: repository,
                        snapshotID: snapshotID,
                        directoryPath: directoryPath
                    )
                }
            }.value
            guard let self, !Task.isCancelled else { return }
            self.snapshotEntryTasks.removeValue(forKey: key)
            self.snapshotEntryLoadingKeys.remove(key)
            switch result {
            case let .success(entries):
                self.snapshotEntryCache[key] = entries
            case let .failure(error):
                self.alertMessage = error.localizedDescription
            }
        }
    }

    func runRestore(repository: BackupRepository, request: RestoreRequest) {
        guard let database = requirePersistentDatabase() else { return }
        guard repository.format == .delta else {
            alertMessage = "Restore this destination through macOS Time Machine."
            return
        }
        let coordinator = makeCoordinator(database: database)
        performBackgroundJobWork(
            activeOperation: ActiveOperation(
                kind: .restore,
                profileID: request.preRestoreBackupProfileID,
                repositoryID: repository.id,
                title: request.dryRun ? "Previewing restore" : "Restoring files",
                detail: "Reading from \(repository.name)"
            )
        ) {
            [try coordinator.restore(request: request, repository: repository)]
        }
    }


    func performBackgroundWork(activeOperation: ActiveOperation, _ operation: @escaping @Sendable () throws -> Void) {
        performBackgroundJobWork(activeOperation: activeOperation) {
            try operation()
            return []
        }
    }

    func performBackgroundJobWork(activeOperation: ActiveOperation, _ operation: @escaping @Sendable () throws -> [JobRun]) {
        guard let database = requirePersistentDatabase() else { return }
        guard !isWorking else {
            alertMessage = "Wait for the current Delta job to finish before starting another operation."
            return
        }
        let operationStartedAt = Date()
        runController.reset()
        localOperationIsRunning = true
        isWorking = true
        self.activeOperation = activeOperation
        activeJobID = nil
        activeStopRequest = nil
        activeProgress = nil
        activeDisplayedProgressFraction = nil
        liveLogLines.removeAll()
        lastLiveLogWasStatus = false
        activeOperationTask = Task { [weak self] in
            let outcome = await Task.detached(priority: .userInitiated) {
                do {
                    return Result<[JobRun], Error>.success(try operation())
                } catch {
                    return .failure(error)
                }
            }.value
            guard let self else { return }
            self.activeOperationTask = nil
            switch outcome {
            case let .success(completedJobs):
                self.resetActiveOperationState()
                self.reload()
                self.notifyCompletedJobs(completedJobs)
            case let .failure(error):
                let hasPersistedTimeMachineFailure = await Task.detached(priority: .utility) {
                    guard let repositoryID = activeOperation.repositoryID,
                          let state = try? database.fetchTimeMachineDestinationState(repositoryID: repositoryID),
                          state.lastError != nil,
                          state.updatedAt >= operationStartedAt else {
                        return false
                    }
                    return true
                }.value
                self.resetActiveOperationState()
                self.invalidateTimeMachineSetupHelperReadiness(
                    for: error,
                    showsPermissions: true
                )
                if !hasPersistedTimeMachineFailure {
                    self.alertMessage = error.localizedDescription
                }
                self.reload()
            }
        }
    }

    private func resetActiveOperationState() {
        localOperationIsRunning = false
        isWorking = false
        activeOperation = nil
        activeJobID = nil
        activeStopRequest = nil
        activeProgress = nil
        activeDisplayedProgressFraction = nil
        runController.reset()
    }

    private func notifyCompletedJobs(_ completedJobs: [JobRun]) {
        let settings = JobNotificationSettings(
            isEnabled: DeltaAppPreferences.bool(
                for: DeltaAppPreferenceKeys.sendsJobNotifications,
                default: false
            ),
            includesSuccessfulBackups: DeltaAppPreferences.bool(
                for: DeltaAppPreferenceKeys.sendsSuccessfulBackupNotifications,
                default: false
            )
        )
        guard settings.isEnabled else {
            return
        }

        let profilesByID = Dictionary(uniqueKeysWithValues: profiles.map { ($0.id, $0.name) })
        let repositoriesByID = Dictionary(uniqueKeysWithValues: repositories.map { ($0.id, $0.name) })
        for job in completedJobs {
            let issues = database.flatMap { try? $0.fetchBackupIssues(jobID: job.id) } ?? []
            let warningIssuesAreAcknowledged = job.profileID.map {
                backupIssueAcknowledgmentStore.allAcknowledged(issues, profileID: $0)
            } ?? false
            guard let content = JobNotificationPolicy.content(
                for: job,
                settings: settings,
                profileName: job.profileID.flatMap { profilesByID[$0] },
                repositoryName: repositoriesByID[job.repositoryID],
                warningIssuesAreAcknowledged: warningIssuesAreAcknowledged
            ) else {
                continue
            }
            DeltaUserNotifier.deliver(content)
        }
    }


    private func requestActiveStop(_ reason: ResticRunStopReason) {
        activeStopRequest = reason
        if let activeJobID {
            do {
                try runControlStore.requestStop(jobID: activeJobID, reason: reason)
            } catch {
                alertMessage = error.localizedDescription
            }
        }
        let event = ResticOutputEvent(stream: .standardOutput, message: reason.requestMessage)
        appendLiveLog(event)
        runController.requestStop(reason)
    }

    func appendLiveLog(_ event: ResticOutputEvent) {
        let trimmed = event.message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return
        }
        let progress = ResticLogFormatter.progressSnapshot(for: trimmed)
        let isStatusMessage = progress != nil
        let displayMessage = progress?.displayMessage ?? ResticLogFormatter.displayMessage(for: trimmed)
        let liveEvent = ResticOutputEvent(date: event.date, stream: event.stream, message: String(displayMessage.prefix(2_000)))
        if isStatusMessage, lastLiveLogWasStatus, !liveLogLines.isEmpty {
            liveLogLines[liveLogLines.count - 1] = liveEvent
        } else {
            liveLogLines.append(liveEvent)
        }
        lastLiveLogWasStatus = isStatusMessage
        if let progress {
            activeProgress = progress
            activeDisplayedProgressFraction = BackupProgressEstimator.displayedFraction(
                for: progress,
                previous: activeDisplayedProgressFraction
            )
        }
        if liveLogLines.count > 500 {
            liveLogLines.removeFirst(liveLogLines.count - 500)
        }
    }
}
