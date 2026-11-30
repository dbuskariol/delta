import AppKit
import DeltaCore
import Foundation
import UniformTypeIdentifiers

extension DeltaAppModel {
    func registerAgent() {
        launchAgentStatus = LaunchAgentController.status()
        synchronizeScheduledBackupsRegistration(hasEnabledSchedules: true, showsResultAlert: true)
    }

    func unregisterAgent() {
        do {
            try LaunchAgentController.unregister()
            launchAgentStatus = LaunchAgentController.status()
            scheduledBackupServiceError = nil
            DeltaAppPreferences.sharedStore().removeObject(
                forKey: DeltaAppPreferenceKeys.scheduledBackupServiceFingerprint
            )
            alertMessage = "Scheduled Backups were turned off."
        } catch {
            launchAgentStatus = LaunchAgentController.status()
            alertMessage = error.localizedDescription
        }
    }

    func registerAppLoginItem() {
        do {
            try AppLoginItemController.register()
            appLoginItemStatus = AppLoginItemController.status()
            alertMessage = appLoginItemRegistrationMessage(for: appLoginItemStatus)
        } catch {
            appLoginItemStatus = AppLoginItemController.status()
            alertMessage = error.localizedDescription
        }
    }

    func unregisterAppLoginItem() {
        do {
            try AppLoginItemController.unregister()
            appLoginItemStatus = AppLoginItemController.status()
            alertMessage = "Delta will no longer open automatically when you sign in."
        } catch {
            appLoginItemStatus = AppLoginItemController.status()
            alertMessage = error.localizedDescription
        }
    }

    func repairBackgroundSecretAccess() {
        guard let database = requirePersistentDatabase() else { return }
        guard !isWorking else {
            alertMessage = "Wait for the current Delta job to finish before repairing password access."
            return
        }
        guard !repositories.isEmpty else {
            alertMessage = "There are no saved destinations to repair."
            return
        }

        let repairer = RepositorySecretAccessRepairer(secretStore: secretStore)
        let reports = repositories.map { repairer.repair(repository: $0) }
        let checkedAccounts = reports.reduce(0) { $0 + $1.checkedAccounts }
        let repairedAccounts = reports.reduce(0) { $0 + $1.repairedAccounts }
        let failures = reports.flatMap(\.failures)
        let failedRepositories = reports.filter { !$0.isFullyAccessible }.map(\.repositoryName)

        do {
            if failures.isEmpty {
                let message = "Password access was repaired for \(repairedAccounts) saved \(repairedAccounts == 1 ? "secret" : "secrets") across \(reports.count) \(reports.count == 1 ? "destination" : "destinations")."
                try database.appendEvent(EventLog(level: .info, message: message))
                alertMessage = "\(message) Scheduled backups can read these secrets without interactive Keychain prompts."
            } else {
                let message = "Password access repaired \(repairedAccounts) of \(checkedAccounts) saved secrets. Review \(failedRepositories.joined(separator: ", "))."
                try database.appendEvent(EventLog(level: .warning, message: message))
                alertMessage = "\(message) The first failure was \(failures[0].purpose): \(failures[0].message)"
            }
            lastBackgroundSecretAccessCheckAt = nil
            reload()
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func requestBackgroundBackupsIfNeeded(for profile: BackupProfile) {
        guard profile.schedule.isEnabled else {
            return
        }

        launchAgentStatus = LaunchAgentController.status()
        synchronizeScheduledBackupsRegistration(hasEnabledSchedules: true)
        try? database?.appendEvent(EventLog(level: .info, message: "Scheduled Backups registration was checked for scheduled profile '\(profile.name)'."))
    }

    func synchronizeScheduledBackupsRegistration(
        hasEnabledSchedules: Bool? = nil,
        showsResultAlert: Bool = false
    ) {
        guard backgroundRegistrationTask == nil else { return }
        let hasEnabledSchedules = hasEnabledSchedules ?? profiles.contains { $0.schedule.isEnabled }
        guard hasEnabledSchedules else { return }

        let currentFingerprint = LaunchAgentRegistrationFingerprint.current()
        let registeredFingerprint = DeltaAppPreferences.string(
            for: DeltaAppPreferenceKeys.scheduledBackupServiceFingerprint,
            default: ""
        )
        let action = LaunchAgentRegistrationPolicy.action(
            status: launchAgentStatus,
            hasEnabledSchedules: hasEnabledSchedules,
            registeredFingerprint: registeredFingerprint.isEmpty ? nil : registeredFingerprint,
            currentFingerprint: currentFingerprint
        )

        guard let currentFingerprint else {
            scheduledBackupServiceError = "Delta could not verify its scheduled-backup service. Reinstall the app before relying on automatic backups."
            if showsResultAlert {
                alertMessage = scheduledBackupServiceError
            }
            return
        }

        guard action != .none else {
            scheduledBackupServiceError = nil
            if showsResultAlert {
                alertMessage = backgroundBackupsRegistrationMessage(for: launchAgentStatus)
            }
            return
        }

        backgroundRegistrationTask = Task { [weak self] in
            guard let self else { return }
            defer { self.backgroundRegistrationTask = nil }
            do {
                switch action {
                case .none:
                    break
                case .register:
                    try LaunchAgentController.register()
                case .reregister:
                    try await LaunchAgentController.reregister()
                }

                let status = LaunchAgentController.status()
                self.publishIfChanged(&self.launchAgentStatus, status)
                if status == .enabled || status == .requiresApproval {
                    DeltaAppPreferences.sharedStore().set(
                        currentFingerprint,
                        forKey: DeltaAppPreferenceKeys.scheduledBackupServiceFingerprint
                    )
                }
                self.scheduledBackupServiceError = nil
                try? self.database?.appendEvent(
                    EventLog(
                        level: .info,
                        message: action == .reregister
                            ? "Scheduled Backups registration was refreshed for the installed Delta version."
                            : "Scheduled Backups registration was enabled."
                    )
                )
                if showsResultAlert {
                    self.alertMessage = self.backgroundBackupsRegistrationMessage(for: status)
                }
            } catch {
                let status = LaunchAgentController.status()
                self.publishIfChanged(&self.launchAgentStatus, status)
                let message = "Scheduled backups could not be enabled: \(error.localizedDescription)"
                self.scheduledBackupServiceError = message
                try? self.database?.appendEvent(EventLog(level: .error, message: message))
                if showsResultAlert {
                    self.alertMessage = message
                }
            }
        }
    }

    /// A Sparkle replacement cannot terminate an idle KeepAlive launch agent.
    /// Refresh the registered service/helper only after every Time Machine disk
    /// is authoritatively disconnected, so the next connection cannot reuse an
    /// old process from the app version that was just replaced.

    private func backgroundBackupsRegistrationMessage(for status: LaunchAgentRegistrationStatus) -> String {
        switch status {
        case .enabled:
            return "Scheduled Backups are on."
        case .requiresApproval:
            return "Scheduled Backups were added. Approve Delta in Login Items so scheduled backups can run while the main window is closed."
        case .notRegistered:
            return "Scheduled Backups are not on yet. Turn them on again or approve Delta in Login Items if macOS is waiting for approval."
        case .notFound:
            return "Scheduled Backups could not start because the scheduler is missing from the app bundle."
        case .unavailable:
            return "Scheduled Backups are unavailable on this macOS version."
        case .unknown:
            return "Scheduled Backups returned an unknown macOS status. Refresh status or review Login Items if scheduled backups do not run."
        }
    }

    private func appLoginItemRegistrationMessage(for status: LaunchAgentRegistrationStatus) -> String {
        switch status {
        case .enabled:
            return "Delta will open automatically when you sign in."
        case .requiresApproval:
            return "Delta was added to Login Items. Approve it in macOS Settings if macOS asks."
        case .notRegistered:
            return "Delta is not set to open at login yet. Turn it on again or approve it in Login Items if macOS is waiting for approval."
        case .notFound:
            return "Delta could not be added to Login Items because macOS could not find the app bundle."
        case .unavailable:
            return "Start at login is unavailable on this macOS version."
        case .unknown:
            return "Start at login returned an unknown macOS status. Refresh status or review Login Items if Delta does not open at sign-in."
        }
    }

    func openFullDiskAccessSettings() {
        NSWorkspace.shared.open(FullDiskAccessGuide.settingsURL)
    }

    func openLoginItemsSettings() {
        NSWorkspace.shared.open(LoginItemsGuide.settingsURL)
    }

    func openFileSystemExtensionsSettings() {
        NSWorkspace.shared.open(FileSystemExtensionsGuide.settingsURL)
    }

    func openNotificationSettings() {
        NSWorkspace.shared.open(NotificationSettingsGuide.settingsURL)
    }


    func revealInstalledAppInFinder() {
        let installedApp = URL(fileURLWithPath: "/Applications/Delta.app")
        NSWorkspace.shared.activateFileViewerSelecting([installedApp])
    }

    func revealApplicationSupportFolder() {
        revealDirectory {
            try AppDirectories.applicationSupportDirectory()
        }
    }

    func revealLogFolder() {
        revealDirectory {
            try AppDirectories.logDirectory()
        }
    }

    func revealBackupToolsFolder() {
        let resticURL = ResticExecutableLocator().locate(in: Bundle.main)
        let toolsURL = resticURL.deletingLastPathComponent()
        NSWorkspace.shared.activateFileViewerSelecting([toolsURL])
    }

    func copyDiagnosticReport() {
        let report = makeDiagnosticReport()
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(report, forType: .string)
        alertMessage = "Diagnostic report copied."
    }

    func exportDiagnosticReport() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = diagnosticReportFilename()
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            try makeDiagnosticReport().write(to: url, atomically: true, encoding: .utf8)
            alertMessage = "Diagnostic report exported."
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func pruneOperationalHistoryNow() {
        guard let database = requirePersistentDatabase() else { return }
        guard !isWorking else {
            alertMessage = "Wait for the current Delta job to finish before cleaning up activity history."
            return
        }

        do {
            let result = try OperationalHistoryMaintenance.prune(database: database)
            if result.totalDeleted > 0 {
                try? database.appendEvent(EventLog(level: .info, message: operationalHistoryPruneMessage(result)))
                alertMessage = "Cleaned up \(result.totalDeleted) old activity \(result.totalDeleted == 1 ? "item" : "items")."
            } else {
                alertMessage = "No old activity history needed cleanup."
            }
            lastOperationalHistoryPruneAt = Date()
            reload()
        } catch {
            alertMessage = error.localizedDescription
        }
    }


    private func revealDirectory(_ resolve: () throws -> URL) {
        do {
            let url = try resolve()
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func pruneOperationalHistoryIfNeeded(now: Date = Date()) {
        guard let database else {
            return
        }
        if let lastOperationalHistoryPruneAt, now.timeIntervalSince(lastOperationalHistoryPruneAt) < 3_600 {
            return
        }
        lastOperationalHistoryPruneAt = now
        do {
            let result = try OperationalHistoryMaintenance.prune(database: database, now: now)
            if result.totalDeleted > 0 {
                try? database.appendEvent(EventLog(level: .info, message: operationalHistoryPruneMessage(result)))
            }
        } catch {
            try? database.appendEvent(EventLog(level: .warning, message: "Could not clean up old activity history: \(error.localizedDescription)"))
        }
    }

    func refreshBackgroundSecretAccessStatusIfNeeded(
        repositories: [BackupRepository],
        now: Date = Date()
    ) {
        guard !repositories.isEmpty else {
            backgroundSecretAccessTask?.cancel()
            backgroundSecretAccessTask = nil
            publishIfChanged(&backgroundSecretAccessReports, [])
            lastBackgroundSecretAccessCheckAt = nil
            lastBackgroundSecretAccessSignature = ""
            return
        }

        let signature: String = repositories
            .sorted { $0.id.uuidString < $1.id.uuidString }
            .map { repository in
                let credentialSignature: String = repository.credentialReferences
                    .map { "\($0.environmentKey):\($0.keychainAccount)" }
                    .sorted()
                    .joined(separator: String(","))
                return "\(repository.id.uuidString):\(repository.keychainAccount):\(credentialSignature)"
            }
            .joined(separator: String("|"))

        if let lastBackgroundSecretAccessCheckAt,
           signature == lastBackgroundSecretAccessSignature,
           now.timeIntervalSince(lastBackgroundSecretAccessCheckAt) < 60 {
            return
        }

        let repairer = RepositorySecretAccessRepairer(secretStore: secretStore)
        lastBackgroundSecretAccessCheckAt = now
        lastBackgroundSecretAccessSignature = signature
        backgroundSecretAccessTask?.cancel()
        backgroundSecretAccessTask = Task { [weak self] in
            let reports = await Task.detached(priority: .utility) {
                repositories.map { repairer.verify(repository: $0) }
            }.value
            guard let self, !Task.isCancelled else { return }
            self.backgroundSecretAccessTask = nil
            guard self.lastBackgroundSecretAccessSignature == signature else { return }
            self.publishIfChanged(&self.backgroundSecretAccessReports, reports)
        }
    }

    private func operationalHistoryPruneMessage(_ result: OperationalHistoryPruneResult) -> String {
        "Activity history cleanup removed \(result.totalDeleted) old \(result.totalDeleted == 1 ? "item" : "items") from Delta's local database."
    }

    private func makeDiagnosticReport() -> String {
        DiagnosticReportBuilder().makeReport(snapshot: diagnosticSnapshot())
    }

    private func diagnosticSnapshot() -> DiagnosticReportSnapshot {
        guard let database else {
            return unavailableDiagnosticSnapshot()
        }
        return DiagnosticSnapshotCollector(database: database, bundle: .main)
            .snapshot(activeOperation: activeOperation.map { "\($0.kind.displayName): \($0.title)" })
    }

    private func unavailableDiagnosticSnapshot() -> DiagnosticReportSnapshot {
        let bundle = Bundle.main
        let info = bundle.infoDictionary ?? [:]
        let resticURL = ResticExecutableLocator().locate(in: bundle)
        let rcloneURL = resticURL.deletingLastPathComponent().appendingPathComponent("rclone")
        let fullDiskAccess = FullDiskAccessProbe().check()
        return DiagnosticReportSnapshot(
            generatedAt: Date(),
            appVersion: info["CFBundleShortVersionString"] as? String ?? "Unknown",
            buildVersion: info["CFBundleVersion"] as? String ?? "Unknown",
            bundleIdentifier: bundle.bundleIdentifier ?? "Unknown",
            bundlePath: bundle.bundleURL.path,
            executablePath: bundle.executableURL?.path ?? "Unknown",
            applicationSupportPath: (try? AppDirectories.applicationSupportDirectory().path) ?? "Unavailable",
            databasePath: (try? AppDirectories.databaseURL().path) ?? "Unavailable",
            logPath: (try? AppDirectories.logDirectory().path) ?? "Unavailable",
            fullDiskAccessStatus: fullDiskAccess.hasLikelyFullDiskAccess ? "Ready" : "Needs Access",
            backgroundBackupsStatus: LaunchAgentController.status().displayName,
            scheduledAutomationStatus: DeltaAppPreferences.bool(for: DeltaAppPreferenceKeys.pausesScheduledBackups, default: false) ? "Paused" : "Running",
            backgroundPasswordAccessStatus: "Unavailable",
            appLoginItemStatus: AppLoginItemController.status().displayName,
            notificationStatus: DeltaAppPreferences.bool(for: DeltaAppPreferenceKeys.sendsJobNotifications, default: false) ? "Enabled" : "Disabled",
            menuBarStatus: DeltaAppPreferences.bool(for: DeltaAppPreferenceKeys.showsMenuBarExtra, default: true) ? "Shown" : "Hidden",
            idleSleepProtectionStatus: DeltaAppPreferences.bool(for: DeltaAppPreferenceKeys.preventsIdleSleepDuringJobs, default: true) ? "Enabled" : "Disabled",
            operationalHistoryRetentionStatus: OperationalHistoryRetention.current().summaryText,
            backupFreshnessStatus: BackupFreshnessWarningThreshold
                .normalized(DeltaAppPreferences.integer(for: DeltaAppPreferenceKeys.backupFreshnessWarningHours, default: BackupFreshnessWarningThreshold.threeDays.rawValue))
                .summaryText,
            destinationVerificationStatus: DestinationVerificationWarningThreshold
                .normalized(DeltaAppPreferences.integer(for: DeltaAppPreferenceKeys.destinationVerificationWarningHours, default: DestinationVerificationWarningThreshold.thirtyDays.rawValue))
                .summaryText,
            destinationFreeSpaceStatus: DestinationFreeSpaceWarningThreshold
                .normalized(DeltaAppPreferences.integer(for: DeltaAppPreferenceKeys.destinationFreeSpaceWarningGiB, default: DestinationFreeSpaceWarningThreshold.fiftyGiB.rawValue))
                .summaryText,
            restoreDefaultsStatus: RestoreDefaults.current().summaryText,
            activeOperation: activeOperation.map { "\($0.kind.displayName): \($0.title)" } ?? persistentStoreErrorMessage ?? "Local app data unavailable",
            profileCount: 0,
            destinationCount: 0,
            restorePointCount: 0,
            recentJobCount: 0,
            tools: [
                DiagnosticToolSummary(
                    name: "restic",
                    path: resticURL.path,
                    isExecutable: FileManager.default.isExecutableFile(atPath: resticURL.path)
                ),
                DiagnosticToolSummary(
                    name: "rclone",
                    path: rcloneURL.path,
                    isExecutable: FileManager.default.isExecutableFile(atPath: rcloneURL.path)
                )
            ],
            destinations: [],
            profiles: [],
            recentJobs: []
        )
    }

    private func diagnosticReportFilename() -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withFullDate, .withTime, .withDashSeparatorInDate]
        let timestamp = formatter.string(from: Date())
            .replacingOccurrences(of: ":", with: "")
        return "Delta-Diagnostics-\(timestamp).md"
    }
}
