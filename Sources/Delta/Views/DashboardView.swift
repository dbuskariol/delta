import DeltaCore
import SwiftUI

struct DashboardView: View {
    @EnvironmentObject private var model: DeltaAppModel
    var onAddDestination: () -> Void
    @AppStorage(
        DeltaAppPreferenceKeys.backupFreshnessWarningHours,
        store: DeltaAppPreferences.sharedStore()
    ) private var backupFreshnessWarningHours = BackupFreshnessWarningThreshold.threeDays.rawValue
    @AppStorage(
        DeltaAppPreferenceKeys.destinationVerificationWarningHours,
        store: DeltaAppPreferences.sharedStore()
    ) private var destinationVerificationWarningHours = DestinationVerificationWarningThreshold.thirtyDays.rawValue
    @AppStorage(
        DeltaAppPreferenceKeys.destinationFreeSpaceWarningGiB,
        store: DeltaAppPreferences.sharedStore()
    ) private var destinationFreeSpaceWarningGiB = DestinationFreeSpaceWarningThreshold.fiftyGiB.rawValue
    @AppStorage(
        DeltaAppPreferenceKeys.pausesScheduledBackups,
        store: DeltaAppPreferences.sharedStore()
    ) private var pausesScheduledBackups = false

    var body: some View {
        PageScaffold(
            title: "Dashboard",
            subtitle: "Backup health, recent results, and what runs next",
            actions: {
                Button {
                    model.runDueBackups()
                } label: {
                    Label(dashboardRunDueTitle, systemImage: model.isWorking ? "arrow.triangle.2.circlepath" : "play.fill")
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.profiles.isEmpty || model.isWorking || pausesScheduledBackups || !model.isPersistentStoreAvailable)
                .help(dashboardRunDueTooltip)
            }
        ) {
            LazyVGrid(columns: DeltaTheme.statColumns, spacing: 12) {
                StatPanel(title: "Profiles", value: "\(model.profiles.count)", symbol: "externaldrive.badge.plus")
                StatPanel(title: "Destinations", value: "\(model.repositories.count)", symbol: "externaldrive.connected.to.line.below")
                StatPanel(title: "Restore Points", value: "\(model.snapshots.count)", symbol: "clock.arrow.circlepath")
                StatPanel(title: "Recent Jobs", value: "\(model.jobs.count)", symbol: "waveform.path.ecg")
            }

            if let persistentStoreErrorMessage = model.persistentStoreErrorMessage {
                Card {
                    HStack(alignment: .top, spacing: 14) {
                        StatusIcon(symbol: "externaldrive.badge.exclamationmark", color: .red)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Storage Unavailable")
                                .font(.headline)
                            Text(persistentStoreErrorMessage)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                        StateBadge(text: "Blocked", color: .red)
                    }
                }
            }

            if model.scheduledBackupsNeedAgentSetup && !pausesScheduledBackups {
                Card {
                    HStack(alignment: .top, spacing: 14) {
                        StatusIcon(symbol: "clock.badge.exclamationmark", color: .orange)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Scheduled Backups Need Approval")
                                .font(.headline)
                            Text(model.scheduledBackupServiceError ?? model.launchAgentStatus.detail)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            model.showSettings(.permissions)
                        } label: {
                            Label("Review", systemImage: "arrow.right")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }

            if backgroundSecretAccessSummary.needsRepair && scheduledProfileCount > 0 {
                Card {
                    HStack(alignment: .top, spacing: 14) {
                        StatusIcon(symbol: "key.horizontal", color: .orange)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Password Access Needs Repair")
                                .font(.headline)
                            Text(backgroundSecretAccessSummary.detail)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            model.showSettings(.permissions)
                        } label: {
                            Label("Repair", systemImage: "arrow.right")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }

            if pausesScheduledBackups && scheduledProfileCount > 0 {
                Card {
                    HStack(alignment: .top, spacing: 14) {
                        StatusIcon(symbol: "pause.circle", color: .orange)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Scheduled Backups Paused")
                                .font(.headline)
                            Text("Automatic due runs are paused. Manual Back Up Now actions still work for individual profiles.")
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            pausesScheduledBackups = false
                        } label: {
                            Label("Resume", systemImage: "play.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }
            }

            if let operation = model.activeOperation {
                ActiveOperationBanner(
                    operation: operation,
                    progress: model.activeProgress,
                    progressFraction: model.activeDisplayedProgressFraction,
                    latestMessage: model.liveLogLines.last?.message,
                    stopRequest: model.activeStopRequest,
                    onPause: operation.kind == .backup ? { model.pauseActiveBackup() } : nil,
                    onCancel: { model.cancelActiveJob() }
                )
            }

            let sourceWarnings = sourceHealthWarnings
            if !sourceWarnings.isEmpty {
                DashboardHealthCard(
                    title: "Source Attention",
                    symbol: "folder.badge.questionmark",
                    warnings: sourceWarnings
                ) {
                    model.selectedSection = .backups
                }
            }

            let backupWarnings = backupHealthWarnings
            if !backupWarnings.isEmpty {
                DashboardHealthCard(
                    title: "Backup Attention",
                    symbol: "exclamationmark.arrow.triangle.2.circlepath",
                    warnings: backupWarnings
                ) {
                    model.selectedSection = .backups
                }
            }

            let destinationWarnings = destinationHealthWarnings
            if !destinationWarnings.isEmpty {
                DashboardHealthCard(
                    title: "Destination Attention",
                    symbol: "externaldrive.badge.exclamationmark",
                    warnings: destinationWarnings
                ) {
                    model.selectedSection = .destinations
                }
            }

            if !model.fullDiskAccessStatus.hasLikelyFullDiskAccess {
                Card {
                    HStack(alignment: .top, spacing: 14) {
                        StatusIcon(symbol: "lock.shield", color: .orange)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Readiness")
                                .font(.headline)
                            Text("Full Disk Access has not been confirmed. Full-volume backups may miss protected data, and Time Machine disks cannot be added or removed.")
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 8) {
                            StateBadge(text: "Needs Access", color: .orange)
                            Button {
                                model.showSettings(.permissions)
                            } label: {
                                Label("Review", systemImage: "arrow.right")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .help("Review Full Disk Access and Delta's other macOS permissions.")
                        }
                    }
                }
            }

            SectionHeader(title: "Backup Overview")
            DashboardBackupOverview(
                profiles: model.profiles,
                destinationCount: model.repositories.count,
                deltaDestinationCount: model.repositories.filter { $0.format == .delta }.count,
                jobs: model.jobs,
                acknowledgedWarningIssueCounts: model.acknowledgedWarningIssueCounts,
                onOpenBackups: { model.selectedSection = .backups },
                onOpenDestinations: onAddDestination
            )
        }
    }

    private var backupHealthWarnings: [DashboardHealthWarning] {
        let threshold = BackupFreshnessWarningThreshold.normalized(backupFreshnessWarningHours)
        return DashboardHealthEvaluator().backupWarnings(
            profiles: model.profiles,
            jobs: model.jobs,
            threshold: threshold
        )
    }

    private var destinationHealthWarnings: [DashboardHealthWarning] {
        let threshold = DestinationVerificationWarningThreshold.normalized(destinationVerificationWarningHours)
        let freeSpaceThreshold = DestinationFreeSpaceWarningThreshold.normalized(destinationFreeSpaceWarningGiB)
        return DashboardHealthEvaluator().destinationWarnings(
            repositories: model.repositories,
            timeMachineStatesByRepository: model.timeMachineStatesByRepository,
            threshold: threshold,
            freeSpaceThreshold: freeSpaceThreshold
        )
    }

    private var sourceHealthWarnings: [DashboardHealthWarning] {
        model.sourceHealthWarnings
    }

    private var scheduledProfileCount: Int {
        model.profiles.filter { $0.schedule.isEnabled }.count
    }

    private var backgroundSecretAccessSummary: BackgroundSecretAccessSummary {
        BackgroundSecretAccessSummary(
            reports: model.backgroundSecretAccessReports,
            destinationCount: model.repositories.count
        )
    }

    private var dashboardRunDueTitle: String {
        if model.isWorking {
            return "Running"
        }
        if pausesScheduledBackups {
            return "Paused"
        }
        return "Run due"
    }

    private var dashboardRunDueTooltip: String {
        if model.isWorking {
            return "A Delta job is already running."
        }
        if pausesScheduledBackups {
            return "Scheduled backups are paused in Settings. Manual profile backups are still available."
        }
        return "Run every backup profile that is currently due."
    }
}

private struct DashboardBackupOverview: View {
    var profiles: [BackupProfile]
    var destinationCount: Int
    var deltaDestinationCount: Int
    var jobs: [JobRun]
    var acknowledgedWarningIssueCounts: [UUID: Int]
    var onOpenBackups: () -> Void
    var onOpenDestinations: () -> Void

    var body: some View {
        Card {
            if profiles.isEmpty {
                HStack(spacing: 12) {
                    StatusIcon(symbol: "externaldrive.badge.plus", color: .secondary)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("No backup profiles")
                            .font(.headline)
                        Text(emptyStateMessage)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(emptyStateActionTitle, action: emptyStateAction)
                        .buttonStyle(.bordered)
                }
            } else {
                HStack(alignment: .top, spacing: 0) {
                    DashboardBackupFact(
                        symbol: "clock.badge.checkmark",
                        title: "Next automatic backup",
                        value: nextBackupTitle,
                        detail: nextBackupDetail,
                        color: nextBackupIsDue ? .orange : .blue
                    )
                    Divider()
                        .padding(.horizontal, 20)
                    DashboardBackupFact(
                        symbol: lastBackupSymbol,
                        title: "Last backup",
                        value: lastBackupTitle,
                        detail: lastBackupDetail,
                        color: lastBackupColor
                    )
                    Divider()
                        .padding(.horizontal, 20)
                    VStack(alignment: .trailing, spacing: 8) {
                        Text("\(profiles.count) \(profiles.count == 1 ? "profile" : "profiles")")
                            .font(.subheadline.weight(.semibold))
                        Text("Schedules and retention are managed on Backups.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.trailing)
                        Button("Manage Backups", action: onOpenBackups)
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        }
    }

    private var emptyStateMessage: String {
        if destinationCount == 0 {
            return "Add a destination for encrypted restore points, then choose the folders or volume to protect."
        }
        if deltaDestinationCount == 0 {
            return "Delta backup profiles require a Delta encrypted backup destination. macOS manages Time Machine sources and schedules."
        }
        return "Create a profile for the folders or volume you want to protect."
    }

    private var emptyStateActionTitle: String {
        if destinationCount == 0 { return "Add Destination" }
        if deltaDestinationCount == 0 { return "Add Delta Destination" }
        return "Open Backups"
    }

    private var emptyStateAction: () -> Void {
        deltaDestinationCount == 0 ? onOpenDestinations : onOpenBackups
    }

    private var latestBackup: JobRun? {
        jobs
            .filter { $0.kind == .backup && $0.status != .queued && $0.status != .running }
            .max { $0.startedAt < $1.startedAt }
    }

    private var scheduledCandidates: [(profile: BackupProfile, decision: ScheduleDecision)] {
        profiles.compactMap { profile in
            guard profile.schedule.isEnabled else { return nil }
            let lastAttempt = jobs
                .filter { $0.profileID == profile.id && $0.kind == .backup && $0.status != .queued }
                .compactMap { $0.finishedAt ?? $0.startedAt }
                .max()
            return (profile, ScheduleEvaluator().decision(for: profile.schedule, lastRun: lastAttempt))
        }
    }

    private var nextCandidate: (profile: BackupProfile, decision: ScheduleDecision)? {
        if let due = scheduledCandidates.first(where: { $0.decision.isDue }) {
            return due
        }
        return scheduledCandidates
            .filter { $0.decision.nextRun != nil }
            .min { lhs, rhs in
                (lhs.decision.nextRun ?? .distantFuture) < (rhs.decision.nextRun ?? .distantFuture)
            }
    }

    private var nextBackupIsDue: Bool { nextCandidate?.decision.isDue == true }

    private var nextBackupTitle: String {
        guard let nextCandidate else { return "No active schedules" }
        if nextCandidate.decision.isDue { return "Due now" }
        return nextCandidate.decision.nextRun?.formatted(date: .abbreviated, time: .shortened) ?? "Not scheduled"
    }

    private var nextBackupDetail: String {
        nextCandidate?.profile.name ?? "Enable a profile schedule to run backups automatically."
    }

    private var lastBackupTitle: String {
        guard let latestBackup else { return "No completed backups" }
        return (latestBackup.finishedAt ?? latestBackup.startedAt).formatted(date: .abbreviated, time: .shortened)
    }

    private var lastBackupDetail: String {
        guard let latestBackup else { return "Run a profile to create the first restore point." }
        let profileName = latestBackup.profileID.flatMap { id in profiles.first { $0.id == id }?.name }
        let outcome = outcome(for: latestBackup)
        return [profileName, outcome.displayName, outcome.detailText].compactMap { $0 }.joined(separator: " · ")
    }

    private var lastBackupSymbol: String {
        switch latestBackup.map(outcome(for:))?.visualStatus {
        case .failed: "xmark.circle"
        case .warning: "exclamationmark.triangle"
        case .cancelled: "pause.circle"
        default: "checkmark.circle"
        }
    }

    private var lastBackupColor: Color {
        switch latestBackup.map(outcome(for:))?.visualStatus {
        case .failed: .red
        case .warning, .cancelled: .orange
        case .succeeded: .green
        default: .secondary
        }
    }

    private func outcome(for job: JobRun) -> JobOutcomePresentation {
        JobOutcomePresentation(
            status: job.status,
            acknowledgedOmissionCount: acknowledgedWarningIssueCounts[job.id]
        )
    }
}

private struct DashboardBackupFact: View {
    var symbol: String
    var title: String
    var value: String
    var detail: String
    var color: Color

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            StatusIcon(symbol: symbol, color: color)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.headline)
                    .lineLimit(1)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}


private struct DashboardHealthCard: View {
    var title: String
    var symbol: String
    var warnings: [DashboardHealthWarning]
    var action: () -> Void

    var body: some View {
        Card {
            HStack(alignment: .top, spacing: 14) {
                StatusIcon(symbol: symbol, color: primaryColor)
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Text(title)
                            .font(.headline)
                        StateBadge(text: "\(warnings.count)", color: primaryColor)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(warnings) { warning in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(warning.title)
                                    .font(.subheadline.weight(.semibold))
                                Text(warning.detail)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                        }
                    }
                }
                Spacer(minLength: 12)
                Button {
                    action()
                } label: {
                    Label("Review", systemImage: "arrow.right")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Open the relevant page to review these health warnings.")
            }
        }
    }

    private var primaryColor: Color {
        warnings.contains(where: \.isCritical) ? .red : .orange
    }
}
