import AppKit
import DeltaCore
import Foundation
import UniformTypeIdentifiers

extension DeltaAppModel {
    func connectTimeMachineDestination(_ repository: BackupRepository) {
        guard let database = requirePersistentDatabase() else { return }
        guard repository.format == .timeMachine else { return }
        guard preflightCanonicalTimeMachineInstallation() else { return }
        let destinationPresentation = TimeMachineDestinationPresentation.make(
            state: timeMachineStatesByRepository[repository.id]
        )
        guard destinationPresentation.primaryAction == .connect else {
            switch destinationPresentation.primaryAction {
            case .repair:
                alertMessage = "Repair this Time Machine disk's remote setup before connecting it."
            case .checkRemoteStorage:
                alertMessage = "Restore or reconnect this Time Machine disk's remote data, then check it again before connecting."
            case .backUpNow:
                alertMessage = "This Time Machine disk is already connected."
            case .none:
                alertMessage = "Wait for this Time Machine disk to finish its current connection operation."
            case .connect:
                break
            }
            return
        }
        guard timeMachineFileSystemStatus == .enabled else {
            alertMessage = "Turn on Delta's Time Machine File System Extension in macOS Settings, then try again."
            showSettings(.permissions)
            return
        }
        guard preflightTimeMachineFullDiskAccess() else { return }
        guard timeMachineServiceStatus == .enabled, timeMachineSetupHelperStatus == .enabled else {
            requestTimeMachineSystemAccess()
            showSettings(.permissions)
            return
        }
        let registeredFingerprint = DeltaAppPreferences.string(
            for: DeltaAppPreferenceKeys.timeMachineSystemFingerprint,
            default: ""
        )
        guard
            let currentFingerprint = currentTimeMachineSystemFingerprint,
            registeredFingerprint == currentFingerprint
        else {
            synchronizeTimeMachineSystemRegistration()
            alertMessage = timeMachineSystemRegistrationError
                ?? "Delta is refreshing Time Machine system support for this app version. Try connecting again in a moment."
            showSettings(.permissions)
            return
        }
        let manager = TimeMachineDestinationManager(database: database)
        performBackgroundJobWork(
            activeOperation: ActiveOperation(
                kind: .initializeRepository,
                profileID: nil,
                repositoryID: repository.id,
                title: "Connecting \(repository.name)",
                detail: "Attaching the native encrypted Time Machine disk"
            )
        ) {
            guard
                TimeMachineSystemRegistrationFingerprint.current()
                    == registeredFingerprint
            else {
                throw TimeMachineSystemRegistrationRefreshError
                    .installedComponentsChanged
            }
            try Self.verifyTimeMachineSetupHelperReadinessSynchronously()
            return [try manager.connectSystemDisk(repository)]
        }
    }


    func disconnectTimeMachineDestination(_ repository: BackupRepository) {
        guard let database = requirePersistentDatabase() else { return }
        guard timeMachineStatesByRepository[repository.id]?.lifecycle == .mounted else {
            alertMessage = "This Time Machine disk is not currently connected."
            return
        }
        let manager = TimeMachineDestinationManager(database: database)
        performBackgroundJobWork(
            activeOperation: ActiveOperation(
                kind: .initializeRepository,
                profileID: nil,
                repositoryID: repository.id,
                title: "Disconnecting \(repository.name)",
                detail: "Finishing pending writes and detaching the Time Machine disk"
            )
        ) {
            [try manager.disconnectSystemDisk(repository)]
        }
    }

    func preflightTimeMachineFullDiskAccess() -> Bool {
        guard fullDiskAccessStatus.hasLikelyFullDiskAccess else {
            alertMessage = "Full Disk Access is required before macOS can add or remove this Time Machine disk. Delta has opened Settings > Permissions; allow Delta in macOS Full Disk Access, then try again."
            showSettings(.permissions)
            return false
        }
        return true
    }

    func startTimeMachineBackup(_ repository: BackupRepository) {
        guard let database = requirePersistentDatabase() else { return }
        guard repository.format == .timeMachine else { return }
        guard
            let state = timeMachineStatesByRepository[repository.id],
            state.isReadyForBackup,
            let destinationID = state.timeMachineDestinationID
        else {
            let presentation = TimeMachineDestinationPresentation.make(
                state: timeMachineStatesByRepository[repository.id]
            )
            alertMessage = presentation.warningMessage
                ?? "Connect this Time Machine disk before starting a backup."
            return
        }
        let controller = TimeMachineSystemController()
        performBackgroundWork(
            activeOperation: ActiveOperation(
                kind: .backup,
                profileID: nil,
                repositoryID: repository.id,
                title: "Starting Time Machine",
                detail: "Requesting a backup to \(repository.name)"
            )
        ) {
            try controller.startBackup(destinationIdentifier: destinationID)
            try database.appendEvent(
                EventLog(
                    level: .info,
                    message: "macOS accepted a Back Up Now request for Time Machine destination '\(repository.name)'."
                )
            )
        }
    }

    func openTimeMachine() {
        let applicationURL = URL(
            fileURLWithPath: "/System/Applications/Time Machine.app",
            isDirectory: true
        )
        guard FileManager.default.fileExists(atPath: applicationURL.path) else {
            alertMessage = "macOS Time Machine could not be found."
            return
        }
        NSWorkspace.shared.openApplication(
            at: applicationURL,
            configuration: NSWorkspace.OpenConfiguration()
        ) { [weak self] _, error in
            guard let error else { return }
            Task { @MainActor in
                self?.alertMessage = "Time Machine could not be opened: \(error.localizedDescription)"
            }
        }
    }

    func openTimeMachineSettings() {
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.Time-Machine-Settings.extension"
        ) else { return }
        NSWorkspace.shared.open(url)
    }


    func synchronizeTimeMachineSystemRegistration() {
        guard timeMachineRegistrationTask == nil else { return }
        guard repositories.contains(where: { $0.format == .timeMachine }) else {
            return
        }
        guard TimeMachineInstalledApplicationPolicy.isCanonicalInstallation(
            bundleURL: Bundle.main.bundleURL
        ) else {
            timeMachineSystemRegistrationError =
                TimeMachineInstalledApplicationPolicy.recoveryMessage
            refreshTimeMachineSystemSupportCurrency()
            return
        }
        let currentFingerprint = currentTimeMachineSystemFingerprint
        let storedFingerprint = DeltaAppPreferences.string(
            for: DeltaAppPreferenceKeys.timeMachineSystemFingerprint,
            default: ""
        )
        let action = TimeMachineSystemRegistrationMaintenancePolicy.action(
            hasTimeMachineDestinations: repositories.contains {
                $0.format == .timeMachine
            },
            updateReadiness: softwareUpdateReadiness,
            serviceStatus: timeMachineServiceStatus,
            helperStatus: timeMachineSetupHelperStatus,
            registeredFingerprint: storedFingerprint.isEmpty
                ? nil
                : storedFingerprint,
            currentFingerprint: currentFingerprint
        )
        guard
            action == .reregister,
            let currentFingerprint,
            TimeMachineSystemRegistrationRetryPolicy.shouldAttempt(
                currentFingerprint: currentFingerprint,
                lastAttemptFingerprint: lastTimeMachineRegistrationAttemptFingerprint
            )
        else {
            return
        }
        lastTimeMachineRegistrationAttemptFingerprint = currentFingerprint
        let previousRegistrationError = timeMachineSystemRegistrationError
        timeMachineSystemRegistrationError = nil
        timeMachineRegistrationTask = Task { [weak self] in
            guard let self else { return }
            defer { self.finishTimeMachineSystemRegistrationTask() }
            do {
                // Apple's Service Management contract requires changed agent
                // and daemon executables or plists to be re-registered. The
                // readiness policy above proves there is no mounted Delta disk
                // or active operation before either registered process is
                // stopped. The shared re-registration path then waits for
                // unregister completion and tolerates only the documented
                // transient Background Items settling state.
                try await TimeMachineSetupHelperController.reregister()
                let helperStatus = TimeMachineSetupHelperController.status()
                if helperStatus == .enabled {
                    try await self.verifyTimeMachineSetupHelperReadiness()
                }
                try await TimeMachineServiceController.reregister()
                let serviceStatus = TimeMachineServiceController.status()
                let finalHelperStatus = TimeMachineSetupHelperController.status()
                self.publishIfChanged(&self.timeMachineServiceStatus, serviceStatus)
                self.publishIfChanged(
                    &self.timeMachineSetupHelperStatus,
                    finalHelperStatus
                )
                guard
                    TimeMachineSystemAccessRegistrationPolicy.accepted(
                        status: serviceStatus
                    ),
                    TimeMachineSystemAccessRegistrationPolicy.accepted(
                        status: finalHelperStatus
                    )
                else {
                    throw TimeMachineSystemAccessRepairError
                        .registrationIncomplete
                }
                if serviceStatus == .enabled, finalHelperStatus == .enabled
                {
                    DeltaAppPreferences.sharedStore().set(
                        currentFingerprint,
                        forKey: DeltaAppPreferenceKeys.timeMachineSystemFingerprint
                    )
                }
                self.timeMachineSystemRegistrationError = nil
                self.refreshTimeMachineSystemSupportCurrency()
                try? self.database?.appendEvent(
                    EventLog(
                        level: .info,
                        message: serviceStatus == .enabled
                            && finalHelperStatus == .enabled
                            ? "Time Machine system support was refreshed and verified for the installed Delta version."
                            : "Time Machine system support was updated and is waiting for Login Items approval."
                    )
                )
            } catch {
                let serviceStatus = TimeMachineServiceController.status()
                let helperStatus = TimeMachineSetupHelperController.status()
                self.publishIfChanged(&self.timeMachineServiceStatus, serviceStatus)
                self.publishIfChanged(&self.timeMachineSetupHelperStatus, helperStatus)
                if error is TimeMachineSetupHelperReadinessError {
                    self.invalidateTimeMachineSetupHelperReadiness(
                        for: error,
                        showsPermissions: false
                    )
                    return
                }
                let message = "Time Machine system support could not be refreshed: \(SensitiveLogRedactor.redact(error.localizedDescription))"
                self.timeMachineSystemRegistrationError = message
                self.refreshTimeMachineSystemSupportCurrency()
                if TimeMachineSystemRegistrationEventPolicy.shouldRecordFailure(
                    previousMessage: previousRegistrationError,
                    currentMessage: message
                ) {
                    try? self.database?.appendEvent(
                        EventLog(
                            level: .error,
                            message: message
                        )
                    )
                }
            }
        }
    }


    func requestTimeMachineSystemAccess(showsResultAlert: Bool = true) {
        guard preflightCanonicalTimeMachineInstallation(
            showsResultAlert: showsResultAlert
        ) else {
            return
        }
        if timeMachineRegistrationTask != nil {
            hasPendingTimeMachineSystemAccessRequest = true
            pendingTimeMachineSystemAccessRequestShowsResultAlert =
                pendingTimeMachineSystemAccessRequestShowsResultAlert
                    || showsResultAlert
            if showsResultAlert {
                alertMessage = "Delta is finishing its current Time Machine support check. Set Up will continue automatically."
            }
            return
        }
        let registeredFingerprint = DeltaAppPreferences.string(
            for: DeltaAppPreferenceKeys.timeMachineSystemFingerprint,
            default: ""
        )
        let initialAction = TimeMachineSystemAccessRequestPolicy.action(
            serviceStatus: TimeMachineServiceController.status(),
            helperStatus: TimeMachineSetupHelperController.status(),
            registeredFingerprint: registeredFingerprint.isEmpty
                ? nil
                : registeredFingerprint,
            currentFingerprint: currentTimeMachineSystemFingerprint
        )
        if initialAction == .reregister,
           let currentFingerprint = currentTimeMachineSystemFingerprint {
            repairTimeMachineSystemAccess(
                currentFingerprint: currentFingerprint,
                scope: .all,
                showsResultAlert: showsResultAlert
            )
            return
        }
        var failures: [String] = []
        var serviceRegistrationFailure: String?
        var helperRegistrationFailure: String?
        let priorServiceStatus = TimeMachineServiceController.status()
        let priorHelperStatus = TimeMachineSetupHelperController.status()
        do {
            try TimeMachineServiceController.register()
        } catch {
            serviceRegistrationFailure = error.localizedDescription
        }
        do {
            try TimeMachineSetupHelperController.register()
        } catch {
            helperRegistrationFailure = error.localizedDescription
        }
        timeMachineServiceStatus = TimeMachineServiceController.status()
        timeMachineSetupHelperStatus = TimeMachineSetupHelperController.status()
        let serviceAccepted = TimeMachineSystemAccessRegistrationPolicy.accepted(
            status: timeMachineServiceStatus
        )
        let helperAccepted = TimeMachineSystemAccessRegistrationPolicy.accepted(
            status: timeMachineSetupHelperStatus
        )
        if let serviceRegistrationFailure, !serviceAccepted {
            failures.append("background service: \(serviceRegistrationFailure)")
        }
        if let helperRegistrationFailure, !helperAccepted {
            failures.append("setup helper: \(helperRegistrationFailure)")
        }
        timeMachineSystemRegistrationError = failures.isEmpty
            ? nil
            : "Delta could not request all Time Machine system access: \(failures.joined(separator: "; "))"
        if failures.isEmpty,
           (timeMachineServiceStatus == .enabled
                || timeMachineServiceStatus == .requiresApproval),
           (timeMachineSetupHelperStatus == .enabled
                || timeMachineSetupHelperStatus == .requiresApproval),
           let fingerprint = currentTimeMachineSystemFingerprint
        {
            switch TimeMachineSystemAccessPostRegistrationPolicy.action(
                priorServiceStatus: priorServiceStatus,
                priorHelperStatus: priorHelperStatus,
                serviceStatus: timeMachineServiceStatus,
                helperStatus: timeMachineSetupHelperStatus,
                registeredFingerprint: registeredFingerprint.isEmpty
                    ? nil
                    : registeredFingerprint,
                currentFingerprint: fingerprint
            ) {
            case .recordCurrentFingerprint:
                repairTimeMachineSystemAccess(
                    currentFingerprint: fingerprint,
                    scope: [],
                    showsResultAlert: showsResultAlert
                )
                return
            case let .repair(scope):
                repairTimeMachineSystemAccess(
                    currentFingerprint: fingerprint,
                    scope: scope,
                    showsResultAlert: showsResultAlert
                )
                return
            case .none:
                break
            }
        }
        refreshTimeMachineSystemSupportCurrency()
        refreshSystemState(force: true)
        guard showsResultAlert else { return }
        if failures.isEmpty {
            alertMessage = "Time Machine support was added to Login Items. Approve Delta's File System Extension and background items in macOS Settings if requested."
        } else {
            alertMessage = "Delta could not request all Time Machine system access: \(failures.joined(separator: "; "))"
        }
    }

    private func repairTimeMachineSystemAccess(
        currentFingerprint: String,
        scope: TimeMachineSystemAccessRepairScope,
        showsResultAlert: Bool
    ) {
        guard softwareUpdateReadiness == .ready else {
            let message = "Wait for the current Delta operation to finish and disconnect every Delta Time Machine disk before setting up system support."
            timeMachineSystemRegistrationError = message
            if showsResultAlert {
                alertMessage = message
            }
            return
        }
        lastTimeMachineRegistrationAttemptFingerprint = currentFingerprint
        timeMachineSystemRegistrationError = nil
        timeMachineRegistrationTask = Task { [weak self] in
            guard let self else { return }
            defer { self.finishTimeMachineSystemRegistrationTask() }
            do {
                // This is an explicit user-requested repair. Re-registering
                // through Service Management replaces a stale helper or agent
                // path without private launchd state changes. macOS remains
                // authoritative and may require renewed Login Items approval.
                if scope.contains(.setupHelper) {
                    try await TimeMachineSetupHelperController.reregister()
                }
                if scope.contains(.backgroundService) {
                    try await TimeMachineServiceController.reregister()
                }

                let serviceStatus = TimeMachineServiceController.status()
                let helperStatus = TimeMachineSetupHelperController.status()
                self.publishIfChanged(&self.timeMachineServiceStatus, serviceStatus)
                self.publishIfChanged(&self.timeMachineSetupHelperStatus, helperStatus)
                guard
                    TimeMachineSystemAccessRegistrationPolicy.accepted(
                        status: serviceStatus
                    ),
                    TimeMachineSystemAccessRegistrationPolicy.accepted(
                        status: helperStatus
                    )
                else {
                    throw TimeMachineSystemAccessRepairError.registrationIncomplete
                }
                if helperStatus == .enabled {
                    try await self.verifyTimeMachineSetupHelperReadiness()
                }
                if serviceStatus == .enabled, helperStatus == .enabled {
                    DeltaAppPreferences.sharedStore().set(
                        currentFingerprint,
                        forKey: DeltaAppPreferenceKeys.timeMachineSystemFingerprint
                    )
                }
                // A successful explicit request may still be waiting for the
                // user to approve one component. Let the first enabled-state
                // refresh perform the single automatic readiness proof; a
                // verified enabled pair is already suppressed by its stored
                // fingerprint.
                self.lastTimeMachineRegistrationAttemptFingerprint = nil
                self.timeMachineSystemRegistrationError = nil
                self.refreshTimeMachineSystemSupportCurrency()
                try? self.database?.appendEvent(
                    EventLog(
                        level: .info,
                        message: serviceStatus == .enabled && helperStatus == .enabled
                            ? "Time Machine system support was repaired and verified for the installed Delta version."
                            : "Time Machine system support was updated and is waiting for Login Items approval."
                    )
                )
                self.refreshSystemState(force: true)
                if showsResultAlert {
                    self.alertMessage = serviceStatus == .enabled
                        && helperStatus == .enabled
                        ? "Time Machine system support is ready."
                        : "Time Machine support was updated. Approve Delta's background items in Login Items, then return to Delta."
                }
            } catch {
                let serviceStatus = TimeMachineServiceController.status()
                let helperStatus = TimeMachineSetupHelperController.status()
                self.publishIfChanged(&self.timeMachineServiceStatus, serviceStatus)
                self.publishIfChanged(&self.timeMachineSetupHelperStatus, helperStatus)
                if error is TimeMachineSetupHelperReadinessError {
                    self.invalidateTimeMachineSetupHelperReadiness(
                        for: error,
                        showsPermissions: false
                    )
                    if showsResultAlert {
                        self.alertMessage = self.timeMachineSystemRegistrationError
                    }
                    return
                }
                let message = "Time Machine system support could not be set up: \(SensitiveLogRedactor.redact(error.localizedDescription))"
                self.timeMachineSystemRegistrationError = message
                self.refreshTimeMachineSystemSupportCurrency()
                try? self.database?.appendEvent(
                    EventLog(level: .error, message: message)
                )
                if showsResultAlert {
                    self.alertMessage = message
                }
            }
        }
    }

    private func finishTimeMachineSystemRegistrationTask() {
        timeMachineRegistrationTask = nil
        guard hasPendingTimeMachineSystemAccessRequest else { return }
        let showsResultAlert = pendingTimeMachineSystemAccessRequestShowsResultAlert
        hasPendingTimeMachineSystemAccessRequest = false
        pendingTimeMachineSystemAccessRequestShowsResultAlert = false
        requestTimeMachineSystemAccess(showsResultAlert: showsResultAlert)
    }

    nonisolated static func verifyTimeMachineSetupHelperReadinessSynchronously()
        throws
    {
        try TimeMachineSetupHelperRuntimeVerifier.verify()
    }

    private func verifyTimeMachineSetupHelperReadiness() async throws {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(
                    with: Result {
                        try Self
                            .verifyTimeMachineSetupHelperReadinessSynchronously()
                    }
                )
            }
        }
    }

    func invalidateTimeMachineSetupHelperReadiness(
        for error: Error,
        showsPermissions: Bool
    ) {
        guard error is TimeMachineSetupHelperReadinessError else { return }
        DeltaAppPreferences.sharedStore().removeObject(
            forKey: DeltaAppPreferenceKeys.timeMachineSystemFingerprint
        )
        lastTimeMachineRegistrationAttemptFingerprint =
            currentTimeMachineSystemFingerprint
        let message = "Delta could not verify Time Machine system support for this installed app: \(SensitiveLogRedactor.redact(error.localizedDescription))"
        timeMachineSystemRegistrationError = message
        refreshTimeMachineSystemSupportCurrency()
        try? database?.appendEvent(EventLog(level: .error, message: message))
        if showsPermissions {
            selectedSettingsCategory = .permissions
            selectedSection = .settings
        }
    }

    func refreshTimeMachineSystemSupportCurrency() {
        let registeredFingerprint = DeltaAppPreferences.string(
            for: DeltaAppPreferenceKeys.timeMachineSystemFingerprint,
            default: ""
        )
        let isCurrent = TimeMachineInstalledApplicationPolicy
            .isCanonicalInstallation(bundleURL: Bundle.main.bundleURL)
            && TimeMachineSystemRegistrationMaintenancePolicy.isCurrent(
                serviceStatus: timeMachineServiceStatus,
                helperStatus: timeMachineSetupHelperStatus,
                registeredFingerprint: registeredFingerprint.isEmpty
                    ? nil
                    : registeredFingerprint,
                currentFingerprint: currentTimeMachineSystemFingerprint
            )
        publishIfChanged(&timeMachineSystemSupportIsCurrent, isCurrent)
    }

    @discardableResult
    func preflightCanonicalTimeMachineInstallation(
        showsResultAlert: Bool = true
    ) -> Bool {
        guard TimeMachineInstalledApplicationPolicy.isCanonicalInstallation(
            bundleURL: Bundle.main.bundleURL
        ) else {
            let message = TimeMachineInstalledApplicationPolicy.recoveryMessage
            timeMachineSystemRegistrationError = message
            refreshTimeMachineSystemSupportCurrency()
            if showsResultAlert {
                alertMessage = message
                showSettings(.permissions)
            }
            return false
        }
        return true
    }

    func notifyTimeMachineServiceToReload() {
        DistributedNotificationCenter.default().postNotificationName(
            TimeMachineServiceController.reloadNotificationName,
            object: nil,
            userInfo: nil,
            deliverImmediately: true
        )
    }
}
