import DeltaCore
import SwiftUI

struct BackupsView: View {
    @EnvironmentObject private var model: DeltaAppModel
    var onAddDestination: () -> Void
    @State private var isPresentingProfileSheet = false

    var body: some View {
        PageScaffold(
            title: "Backups",
            subtitle: "Sources, schedules, and retention",
            actions: {
                if !deltaRepositories.isEmpty && !model.profiles.isEmpty {
                    Button {
                        isPresentingProfileSheet = true
                    } label: {
                        Label("New profile", systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!model.isPersistentStoreAvailable)
                }
            }
        ) {
            if model.repositories.isEmpty {
                EmptyStateView(
                    symbol: "shippingbox",
                    title: "Create a destination first",
                    message: "Backups need a local drive, mounted network drive, or cloud destination.",
                    actionTitle: "Add Destination",
                    action: onAddDestination
                )
            } else if deltaRepositories.isEmpty {
                EmptyStateView(
                    symbol: "clock.arrow.circlepath",
                    title: "Time Machine is managed by macOS",
                    message: "Delta presents the remote disk, while macOS manages Time Machine sources and schedules. Add a Delta encrypted backup destination to create Delta profiles.",
                    actionTitle: "Add Delta Destination",
                    action: onAddDestination
                )
            } else if model.profiles.isEmpty {
                EmptyStateView(
                    symbol: "externaldrive.badge.plus",
                    title: "No profiles yet",
                    message: "Create a profile for a full volume or selected folders.",
                    actionTitle: "New Profile",
                    action: { isPresentingProfileSheet = true }
                )
            } else {
                VStack(spacing: 10) {
                    ForEach(model.profiles) { profile in
                        ProfileRow(profile: profile)
                    }
                }
            }
        }
        .sheet(isPresented: $isPresentingProfileSheet) {
            ProfileEditorView()
                .environmentObject(model)
                .frame(width: ModalMetrics.sheetWidth, height: ModalMetrics.sheetHeight)
        }
    }

    private var deltaRepositories: [BackupRepository] {
        model.repositories.filter { $0.format == .delta }
    }
}


struct ProfileRow: View {
    @EnvironmentObject private var model: DeltaAppModel
    var profile: BackupProfile
    @State private var isPresentingEditor = false
    @State private var isConfirmingCleanup = false
    @State private var isConfirmingDelete = false

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 14) {
                    StatusIcon(symbol: profile.sourceMode == .fullVolume ? "internaldrive" : "folder", color: statusColor)
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 8) {
                            Text(profile.name)
                                .font(.headline)
                                .lineLimit(1)
                            if isActiveBackup {
                                StateBadge(text: "Running", color: .blue)
                            } else if isPausedBackup {
                                StateBadge(text: "Paused", color: .orange)
                            }
                        }
                        Text(sourceSummary)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .truncationMode(.middle)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 8) {
                        Button {
                            if isPausedBackup {
                                model.resumeBackup(profile: profile)
                            } else {
                                model.runNow(profile: profile)
                            }
                        } label: {
                            Label(primaryActionTitle, systemImage: primaryActionSymbol)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .disabled(model.isWorking || !model.isPersistentStoreAvailable)
                        .fixedSize()
                        .help(primaryActionTooltip)

                        Menu {
                            Button {
                                isPresentingEditor = true
                            } label: {
                                Label("Edit Profile", systemImage: "pencil")
                            }
                            Button {
                                isConfirmingCleanup = true
                            } label: {
                                Label("Clean Up Old Backups", systemImage: "scissors")
                            }
                            .disabled(model.isWorking || !model.isPersistentStoreAvailable)
                            Divider()
                            Button(role: .destructive) {
                                isConfirmingDelete = true
                            } label: {
                                Label("Delete Profile", systemImage: "trash")
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .frame(width: 18, height: 18)
                        }
                        .menuStyle(.button)
                        .controlSize(.small)
                        .disabled(model.isWorking || !model.isPersistentStoreAvailable)
                        .accessibilityLabel("More actions for \(profile.name)")
                        .help("More profile actions")
                    }
                }

                Divider()

                LazyVGrid(columns: rowFactColumns, alignment: .leading, spacing: 12) {
                    RowFact(symbol: "externaldrive", title: "Destination", value: repositoryName)
                    RowFact(symbol: "calendar", title: "Schedule", value: scheduleStatusSummary)
                    RowFact(symbol: "clock.arrow.circlepath", title: "Retention", value: retentionSummary)
                }

                if let latestBackupRun, !isActiveBackup {
                    BackupRunSummaryLine(
                        job: latestBackupRun,
                        outcome: model.outcomePresentation(for: latestBackupRun)
                    )
                }

                if isActiveBackup {
                    InlineBackupProgress(
                        progress: model.activeProgress,
                        progressFraction: model.activeDisplayedProgressFraction,
                        latestMessage: model.liveLogLines.last?.message,
                        stopRequest: model.activeStopRequest,
                        onPause: model.pauseActiveBackup,
                        onCancel: model.cancelActiveJob
                    )
                } else if isPausedBackup {
                    PausedBackupNotice()
                }
            }
        }
        .sheet(isPresented: $isPresentingEditor) {
            ProfileEditorView(profile: profile)
                .environmentObject(model)
                .frame(width: ModalMetrics.sheetWidth, height: ModalMetrics.sheetHeight)
        }
        .confirmationDialog("Clean Up Old Restore Points?", isPresented: $isConfirmingCleanup) {
            Button("Clean Up", role: .destructive) {
                model.prune(profile: profile)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Delta will permanently forget restore points outside this profile's retention rules and reclaim unreferenced data from \(repositoryName). A destination check runs afterward when enabled.")
        }
        .confirmationDialog("Delete Backup Profile?", isPresented: $isConfirmingDelete) {
            Button("Delete", role: .destructive) {
                model.deleteProfile(profile)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the profile from Delta. Existing restore points in the destination are not deleted.")
        }
    }

    private var sourceSummary: String {
        profile.sources.map(\.path).joined(separator: ", ")
    }

    private var isActiveBackup: Bool {
        model.activeOperation?.kind == .backup && model.activeOperation?.profileID == profile.id
    }

    private var isPausedBackup: Bool {
        guard !isActiveBackup, let latestBackupRun else {
            return false
        }
        return latestBackupRun.isPausedBackup
    }

    private var latestBackupRun: JobRun? {
        model.jobs
            .filter { $0.profileID == profile.id && $0.kind == .backup }
            .max { $0.startedAt < $1.startedAt }
    }

    private var statusColor: Color {
        if isActiveBackup {
            return .blue
        }
        if isPausedBackup {
            return .orange
        }
        switch latestBackupRun.map(model.outcomePresentation(for:))?.visualStatus {
        case .succeeded: return .green
        case .warning: return .orange
        case .failed: return .red
        default: return .secondary
        }
    }

    private var primaryActionTitle: String {
        if isActiveBackup {
            return "Running"
        }
        if isPausedBackup {
            return "Resume"
        }
        return "Back Up Now"
    }

    private var primaryActionSymbol: String {
        if isActiveBackup {
            return "arrow.triangle.2.circlepath"
        }
        if isPausedBackup {
            return "play.circle.fill"
        }
        return "play.fill"
    }

    private var primaryActionTooltip: String {
        if isActiveBackup {
            return "This backup is running. Progress is shown below."
        }
        if isPausedBackup {
            return "Resume this backup. Delta continues from already saved backup data."
        }
        return "Start this backup profile immediately."
    }

    private var repositoryName: String {
        model.repositories.first(where: { $0.id == profile.repositoryID })?.name ?? "Missing destination"
    }

    private var scheduleSummary: String {
        guard profile.schedule.isEnabled else { return "Paused" }
        switch profile.schedule.kind {
        case let .hourly(minute):
            return "Hourly :\(String(format: "%02d", minute))"
        case let .daily(hour, minute):
            return "Daily \(String(format: "%02d:%02d", hour, minute))"
        case let .weekly(weekday, hour, minute):
            return "\(weekdayName(weekday)) \(String(format: "%02d:%02d", hour, minute))"
        case let .monthly(day, hour, minute):
            return "Monthly \(day) \(String(format: "%02d:%02d", hour, minute))"
        case let .customInterval(seconds):
            return "Every \(Int(seconds / 60))m"
        }
    }

    private var retentionSummary: String {
        "\(profile.retention.keepDaily)d · \(profile.retention.keepWeekly)w · \(profile.retention.keepMonthly)m"
    }

    private var scheduleStatusSummary: String {
        guard profile.schedule.isEnabled else { return "Off" }
        let lastAttempt = latestBackupRun.flatMap { $0.finishedAt ?? $0.startedAt }
        let decision = ScheduleEvaluator().decision(for: profile.schedule, lastRun: lastAttempt)
        if decision.isDue { return "Due now" }
        guard let nextRun = decision.nextRun else { return scheduleSummary }
        return nextRun.formatted(date: .abbreviated, time: .shortened)
    }

    private func weekdayName(_ weekday: Int) -> String {
        let symbols = Calendar.current.shortWeekdaySymbols
        let index = min(max(weekday - 1, 0), symbols.count - 1)
        return symbols[index]
    }
}
