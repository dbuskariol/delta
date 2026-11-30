import AppKit
import DeltaCore
import Foundation
import UniformTypeIdentifiers

extension DeltaAppModel {
    func createProfile(
        name: String,
        mode: BackupSourceMode,
        sources: [BackupSource],
        repositoryID: UUID,
        schedule: BackupSchedule,
        retention: RetentionPolicy = RetentionPolicy(),
        excludePatterns: [String] = BackupExcludePolicy.defaultMacOSExcludes
    ) {
        guard let database = requirePersistentDatabase() else { return }
        do {
            let profile = BackupProfile(
                name: name,
                sourceMode: mode,
                sources: sources,
                repositoryID: repositoryID,
                schedule: schedule,
                retention: retention,
                excludePatterns: excludePatterns
            )
            let validatedProfile = try profileValidator.validate(
                profile,
                knownRepositoryIDs: knownRepositoryIDs()
            ).profile
            try database.saveProfile(validatedProfile)
            try database.appendEvent(EventLog(level: .info, message: "Backup profile '\(validatedProfile.name)' was created."))
            requestBackgroundBackupsIfNeeded(for: validatedProfile)
            reload()
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func saveProfile(_ profile: BackupProfile) {
        guard let database = requirePersistentDatabase() else { return }
        do {
            var profile = profile
            profile.updatedAt = Date()
            let validatedProfile = try profileValidator.validate(
                profile,
                knownRepositoryIDs: knownRepositoryIDs()
            ).profile
            try database.saveProfile(validatedProfile)
            try database.appendEvent(EventLog(level: .info, message: "Backup profile '\(validatedProfile.name)' was updated."))
            requestBackgroundBackupsIfNeeded(for: validatedProfile)
            reload()
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    @discardableResult
    func addBackupIssueExclusions(_ patterns: [String], profileID: UUID) -> Bool {
        guard let database = requirePersistentDatabase() else { return false }
        guard var profile = profiles.first(where: { $0.id == profileID }) else {
            alertMessage = "The backup profile for this issue no longer exists."
            return false
        }
        let requestedPatterns = Set(patterns.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) })
            .filter { !$0.isEmpty }
        let newPatterns = requestedPatterns.subtracting(profile.excludePatterns)
        guard !newPatterns.isEmpty else { return true }

        do {
            profile.excludePatterns.append(contentsOf: newPatterns.sorted())
            profile.updatedAt = Date()
            let validatedProfile = try profileValidator.validate(
                profile,
                knownRepositoryIDs: knownRepositoryIDs()
            ).profile
            try database.saveProfile(validatedProfile)
            try database.appendEvent(
                EventLog(
                    level: .info,
                    message: "Added \(newPatterns.count) reviewed backup \(newPatterns.count == 1 ? "exclusion" : "exclusions") to '\(validatedProfile.name)'."
                )
            )
            requestBackgroundBackupsIfNeeded(for: validatedProfile)
            reload()
            return true
        } catch {
            alertMessage = error.localizedDescription
            return false
        }
    }

    func isBackupIssueAcknowledged(_ issue: BackupIssue, profileID: UUID) -> Bool {
        _ = backupIssueAcknowledgmentRevision
        return backupIssueAcknowledgmentStore.isAcknowledged(issue, profileID: profileID)
    }

    func outcomePresentation(for job: JobRun) -> JobOutcomePresentation {
        JobOutcomePresentation(
            status: job.status,
            acknowledgedOmissionCount: acknowledgedWarningIssueCounts[job.id]
        )
    }

    func setBackupIssuesAcknowledged(_ acknowledged: Bool, issues: [BackupIssue], profileID: UUID) {
        guard !issues.isEmpty else { return }
        backupIssueAcknowledgmentStore.setAcknowledged(acknowledged, issues: issues, profileID: profileID)
        backupIssueAcknowledgmentRevision &+= 1
        if let database {
            let action = acknowledged ? "Acknowledged" : "Restored alerts for"
            let profileName = profiles.first(where: { $0.id == profileID })?.name ?? "backup profile"
            try? database.appendEvent(
                EventLog(
                    level: .info,
                    message: "\(action) \(issues.count) recurring backup \(issues.count == 1 ? "issue" : "issues") for '\(profileName)'."
                )
            )
        }
        reload()
    }

    func revealBackupIssue(_ issue: BackupIssue) {
        var url = URL(fileURLWithPath: issue.path)
        while !FileManager.default.fileExists(atPath: url.path), url.path != "/" {
            url.deleteLastPathComponent()
        }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func deleteProfile(_ profile: BackupProfile) {
        guard let database = requirePersistentDatabase() else { return }
        do {
            try database.deleteProfile(id: profile.id)
            try database.appendEvent(EventLog(level: .info, message: "Backup profile '\(profile.name)' was removed."))
            reload()
        } catch {
            alertMessage = error.localizedDescription
        }
    }


    func chooseFolder(allowsMultipleSelection: Bool = false) -> [String] {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = allowsMultipleSelection
        panel.prompt = "Choose"
        guard panel.runModal() == .OK else { return [] }
        return panel.urls.map(\.path)
    }

    func chooseFile(allowsMultipleSelection: Bool = false) -> [String] {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = allowsMultipleSelection
        panel.prompt = "Choose"
        guard panel.runModal() == .OK else { return [] }
        return panel.urls.map(\.path)
    }


    func chooseBackupSources(allowsMultipleSelection: Bool = false, includeSubvolumes: Bool = false) -> [BackupSource] {
        guard requirePersistentDatabase() != nil else { return [] }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = allowsMultipleSelection
        panel.prompt = "Choose"
        guard panel.runModal() == .OK else { return [] }
        do {
            return try panel.urls.map {
                try bookmarkStore.makeSource(from: $0, includeSubvolumes: includeSubvolumes)
            }
        } catch {
            alertMessage = error.localizedDescription
            return []
        }
    }

    func startupVolumeSource() -> BackupSource {
        volumeSourceFactory.startupVolumeSource()
    }

    func chooseBackupVolumeSources(allowsMultipleSelection: Bool = true) -> [BackupSource] {
        guard requirePersistentDatabase() != nil else { return [] }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = false
        panel.allowsMultipleSelection = allowsMultipleSelection
        panel.prompt = "Choose Volume"
        panel.message = "Choose any folder on the volume you want Delta to protect. Delta will back up that volume root without crossing into other volumes."
        panel.directoryURL = URL(fileURLWithPath: "/Volumes", isDirectory: true)
        guard panel.runModal() == .OK else { return [] }
        return uniqueBackupSources(
            panel.urls.map { volumeSourceFactory.selectedVolumeSource(from: $0) }
        )
    }

    private func uniqueBackupSources(_ sources: [BackupSource]) -> [BackupSource] {
        var seenPaths = Set<String>()
        return sources.filter { source in
            seenPaths.insert(source.path).inserted
        }
    }
}
