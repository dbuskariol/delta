import DeltaCore
import SwiftUI

struct ProfileEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var model: DeltaAppModel
    private let existingProfile: BackupProfile?
    @State private var name = "Mac Backup"
    @State private var mode: BackupSourceMode = .customFolders
    @State private var sources: [BackupSource] = []
    @State private var repositoryID: UUID?
    @State private var customExcludePatternsText = ""
    @State private var scheduleKind: ScheduleEditorKind = .daily
    @State private var hour = 20
    @State private var minute = 0
    @State private var weekday = 2
    @State private var day = 1
    @State private var intervalMinutes = 120
    @State private var scheduleEnabled = true
    @State private var catchUpMissedRuns = true
    @State private var runOnBattery = true
    @State private var runInLowPowerMode = false
    @State private var uploadLimit = ""
    @State private var downloadLimit = ""
    @State private var keepHourly = 24
    @State private var keepDaily = 30
    @State private var keepWeekly = 12
    @State private var keepMonthly = 12
    @State private var keepYearly = 0
    @State private var pruneAfterForget = true
    @State private var checkAfterPrune = true
    @State private var maintenanceEnabled = true
    @State private var maintenanceIntervalDays = 7
    @State private var maintenanceHour = 2
    @State private var maintenanceMinute = 0

    init(profile: BackupProfile? = nil) {
        existingProfile = profile
        let schedule = profile?.schedule ?? BackupProfileDefaults.schedule()
        let scheduleState = Self.scheduleEditorState(for: schedule.kind)
        let retention = profile?.retention ?? BackupProfileDefaults.retention()

        _name = State(initialValue: profile?.name ?? "Mac Backup")
        _mode = State(initialValue: profile?.sourceMode ?? .customFolders)
        _sources = State(initialValue: profile?.sources ?? [])
        _repositoryID = State(initialValue: profile?.repositoryID)
        _customExcludePatternsText = State(initialValue: BackupExcludePatternParser.displayText(for: profile?.excludePatterns ?? BackupExcludePolicy.defaultMacOSExcludes))
        _scheduleKind = State(initialValue: scheduleState.kind)
        _hour = State(initialValue: scheduleState.hour)
        _minute = State(initialValue: scheduleState.minute)
        _weekday = State(initialValue: scheduleState.weekday)
        _day = State(initialValue: scheduleState.day)
        _intervalMinutes = State(initialValue: scheduleState.intervalMinutes)
        _scheduleEnabled = State(initialValue: schedule.isEnabled)
        _catchUpMissedRuns = State(initialValue: schedule.catchUpMissedRuns)
        _runOnBattery = State(initialValue: schedule.runOnBattery)
        _runInLowPowerMode = State(initialValue: schedule.runInLowPowerMode)
        _uploadLimit = State(initialValue: schedule.uploadLimitKiB.map(String.init) ?? "")
        _downloadLimit = State(initialValue: schedule.downloadLimitKiB.map(String.init) ?? "")
        _keepHourly = State(initialValue: retention.keepHourly)
        _keepDaily = State(initialValue: retention.keepDaily)
        _keepWeekly = State(initialValue: retention.keepWeekly)
        _keepMonthly = State(initialValue: retention.keepMonthly)
        _keepYearly = State(initialValue: retention.keepYearly)
        _pruneAfterForget = State(initialValue: retention.pruneAfterForget)
        _checkAfterPrune = State(initialValue: retention.checkAfterPrune)
        _maintenanceEnabled = State(initialValue: retention.maintenanceSchedule.isEnabled)
        _maintenanceIntervalDays = State(initialValue: retention.maintenanceSchedule.intervalDays)
        _maintenanceHour = State(initialValue: retention.maintenanceSchedule.hour)
        _maintenanceMinute = State(initialValue: retention.maintenanceSchedule.minute)
    }

    var body: some View {
        SheetScaffold(title: sheetTitle, subtitle: sheetSubtitle) {
            SheetFormSection(
                title: "Backup Content",
                subtitle: "Choose what Delta protects and where encrypted backup data is stored.",
                symbol: "folder"
            ) {
                FieldRow(title: "Name") {
                    TextField("Profile name", text: $name)
                        .textFieldStyle(.roundedBorder)
                }

                FieldRow(title: "Source type") {
                    Picker("Source", selection: $mode) {
                        ForEach(BackupSourceMode.allCases, id: \.self) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 260, alignment: .leading)
                }

                FieldRow(title: "Sources") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            if mode == .fullVolume {
                                Button {
                                    sources = [model.startupVolumeSource()]
                                } label: {
                                    Label("Startup Volume", systemImage: "internaldrive")
                                }
                                Button {
                                    let selectedSources = model.chooseBackupVolumeSources(allowsMultipleSelection: true)
                                    if !selectedSources.isEmpty {
                                        sources = selectedSources
                                    }
                                } label: {
                                    Label("Choose Volume", systemImage: "externaldrive.badge.plus")
                                }
                            }
                            if mode == .customFolders {
                                Button {
                                    let selectedSources = model.chooseBackupSources(allowsMultipleSelection: true, includeSubvolumes: true)
                                    if !selectedSources.isEmpty {
                                        sources = selectedSources
                                    }
                                } label: {
                                    Label("Choose Folders", systemImage: "folder.badge.plus")
                                }
                            }
                        }
                        Text(sourceSummaryText)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .truncationMode(.middle)
                            .frame(maxWidth: ModalMetrics.primaryControlWidth, alignment: .leading)
                    }
                }

                FieldRow(title: "Destination") {
                    Picker("Destination", selection: $repositoryID) {
                        Text("Choose").tag(UUID?.none)
                        ForEach(model.repositories.filter { $0.format == .delta }) { repository in
                            Text(repository.name).tag(Optional(repository.id))
                        }
                    }
                    .labelsHidden()
                    .frame(width: 300, alignment: .leading)
                }

                FieldRow(title: "Extra excludes") {
                    ExclusionPatternEditor(text: $customExcludePatternsText)
                        .frame(width: ModalMetrics.primaryControlWidth)
                }
            }

            SheetFormSection(
                title: "Automatic Schedule",
                subtitle: "Set when this profile runs and which power or network limits apply.",
                symbol: "calendar"
            ) {
                FieldRow(title: "Frequency") {
                    VStack(alignment: .leading, spacing: 10) {
                        Picker("Schedule", selection: $scheduleKind) {
                            ForEach(ScheduleEditorKind.allCases) { kind in
                                Text(kind.displayName).tag(kind)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: ModalMetrics.primaryControlWidth, alignment: .leading)

                        scheduleControls
                    }
                }

                FieldRow(title: "Run policy") {
                    LazyVGrid(columns: modalOptionColumns, alignment: .leading, spacing: 10) {
                        Toggle("Enabled", isOn: $scheduleEnabled)
                            .toggleStyle(.checkbox)
                        Toggle("Catch up missed runs", isOn: $catchUpMissedRuns)
                            .toggleStyle(.checkbox)
                        Toggle("Run on battery", isOn: $runOnBattery)
                            .toggleStyle(.checkbox)
                        Toggle("Run in Low Power Mode", isOn: $runInLowPowerMode)
                            .toggleStyle(.checkbox)
                    }
                    .frame(width: ModalMetrics.primaryControlWidth, alignment: .leading)
                }

                FieldRow(title: "Speed limits") {
                    HStack(spacing: 10) {
                        TextField("Upload KiB/s", text: $uploadLimit)
                            .textFieldStyle(.roundedBorder)
                        TextField("Download KiB/s", text: $downloadLimit)
                            .textFieldStyle(.roundedBorder)
                    }
                    .frame(width: ModalMetrics.primaryControlWidth)
                }
            }

            SheetFormSection(
                title: "Retention & Cleanup",
                subtitle: "Keep useful history while reclaiming destination space on a predictable schedule.",
                symbol: "clock.arrow.circlepath"
            ) {
                FieldRow(title: "Restore points") {
                    LazyVGrid(columns: modalRetentionColumns, alignment: .leading, spacing: 10) {
                        Stepper("Hourly \(keepHourly)", value: $keepHourly, in: 0...168)
                        Stepper("Daily \(keepDaily)", value: $keepDaily, in: 0...365)
                        Stepper("Weekly \(keepWeekly)", value: $keepWeekly, in: 0...260)
                        Stepper("Monthly \(keepMonthly)", value: $keepMonthly, in: 0...120)
                        Stepper("Yearly \(keepYearly)", value: $keepYearly, in: 0...50)
                    }
                    .frame(width: ModalMetrics.primaryControlWidth, alignment: .leading)
                }

                FieldRow(title: "Cleanup") {
                    VStack(alignment: .leading, spacing: 12) {
                    LazyVGrid(columns: modalOptionColumns, alignment: .leading, spacing: 10) {
                            Toggle("Free space after cleanup", isOn: $pruneAfterForget)
                                .toggleStyle(.checkbox)
                            Toggle("Verify after cleanup", isOn: $checkAfterPrune)
                                .toggleStyle(.checkbox)
                            Toggle("Automatic cleanup", isOn: $maintenanceEnabled)
                                .toggleStyle(.checkbox)
                        }
                        Divider()
                        HStack(spacing: 16) {
                            Stepper("Every \(maintenanceIntervalDays) days", value: $maintenanceIntervalDays, in: 1...90)
                            TimeControls(hour: $maintenanceHour, minute: $maintenanceMinute)
                        }
                        .disabled(!maintenanceEnabled)
                    }
                    .frame(width: ModalMetrics.primaryControlWidth, alignment: .leading)
                }
            }

            SheetActions {
                Button("Cancel") { dismiss() }
                Button(existingProfile == nil ? "Create" : "Save") {
                    if let repositoryID {
                        saveProfile(repositoryID: repositoryID)
                        dismiss()
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(name.isEmpty || repositoryID == nil || sources.isEmpty || !model.isPersistentStoreAvailable)
            }
        }
        .onAppear {
            repositoryID = repositoryID ?? model.repositories.first(where: { $0.format == .delta })?.id
        }
        .onChange(of: mode) { oldMode, newMode in
            guard oldMode != newMode else { return }
            switch newMode {
            case .fullVolume:
                sources = [model.startupVolumeSource()]
            case .customFolders:
                sources.removeAll()
            }
        }
    }

    private var sheetTitle: String {
        existingProfile == nil ? "New Backup Profile" : "Edit Backup Profile"
    }

    private var sheetSubtitle: String {
        existingProfile == nil ? "Define what to protect and when to run." : "Update what to protect and when to run."
    }

    private var sourceSummaryText: String {
        guard !sources.isEmpty else {
            return mode == .fullVolume ? "No volume selected" : "No folders selected"
        }

        let paths = sources.map { source in
            if mode == .fullVolume, source.path == "/" {
                return "Startup volume (/)"
            }
            return source.path
        }
        return paths.joined(separator: ", ")
    }

    @ViewBuilder
    private var scheduleControls: some View {
        switch scheduleKind {
        case .hourly:
            Stepper("Minute \(minute)", value: $minute, in: 0...59)
                .frame(width: 120, alignment: .leading)
        case .daily:
            TimeControls(hour: $hour, minute: $minute)
        case .weekly:
            HStack(spacing: 12) {
                Picker("Weekday", selection: $weekday) {
                    ForEach(1...7, id: \.self) { value in
                        Text(Calendar.current.weekdaySymbols[value - 1]).tag(value)
                    }
                }
                .frame(width: 170)
                TimeControls(hour: $hour, minute: $minute)
            }
        case .monthly:
            HStack(spacing: 12) {
                Stepper("Day \(day)", value: $day, in: 1...31)
                    .frame(width: 100, alignment: .leading)
                TimeControls(hour: $hour, minute: $minute)
            }
        case .custom:
            Stepper(
                ScheduleIntervalPresentation.title(minutes: intervalMinutes),
                value: $intervalMinutes,
                in: 1...10_080,
                step: 15
            )
                .frame(width: 190, alignment: .leading)
        }
    }

    private var selectedSchedule: BackupSchedule {
        BackupSchedule(
            kind: selectedScheduleKind,
            isEnabled: scheduleEnabled,
            catchUpMissedRuns: catchUpMissedRuns,
            runOnBattery: runOnBattery,
            runInLowPowerMode: runInLowPowerMode,
            uploadLimitKiB: positiveInteger(uploadLimit),
            downloadLimitKiB: positiveInteger(downloadLimit)
        )
    }

    private var selectedScheduleKind: ScheduleKind {
        switch scheduleKind {
        case .hourly:
            return .hourly(minute: minute)
        case .daily:
            return .daily(hour: hour, minute: minute)
        case .weekly:
            return .weekly(weekday: weekday, hour: hour, minute: minute)
        case .monthly:
            return .monthly(day: day, hour: hour, minute: minute)
        case .custom:
            return .customInterval(seconds: TimeInterval(intervalMinutes * 60))
        }
    }

    private var selectedRetention: RetentionPolicy {
        RetentionPolicy(
            keepHourly: keepHourly,
            keepDaily: keepDaily,
            keepWeekly: keepWeekly,
            keepMonthly: keepMonthly,
            keepYearly: keepYearly,
            pruneAfterForget: pruneAfterForget,
            checkAfterPrune: checkAfterPrune,
            maintenanceSchedule: RetentionMaintenanceSchedule(
                isEnabled: maintenanceEnabled,
                intervalDays: maintenanceIntervalDays,
                hour: maintenanceHour,
                minute: maintenanceMinute
            )
        )
    }

    private var selectedExcludePatterns: [String] {
        BackupExcludePatternParser.mergingDefaults(
            with: BackupExcludePatternParser.parse(customExcludePatternsText)
        )
    }

    private func saveProfile(repositoryID: UUID) {
        if var profile = existingProfile {
            profile.name = name
            profile.sourceMode = mode
            profile.sources = sources
            profile.repositoryID = repositoryID
            profile.schedule = selectedSchedule
            profile.retention = selectedRetention
            profile.excludePatterns = selectedExcludePatterns
            profile.updatedAt = Date()
            model.saveProfile(profile)
        } else {
            model.createProfile(
                name: name,
                mode: mode,
                sources: sources,
                repositoryID: repositoryID,
                schedule: selectedSchedule,
                retention: selectedRetention,
                excludePatterns: selectedExcludePatterns
            )
        }
    }

    private func positiveInteger(_ value: String) -> Int? {
        guard let integer = Int(value.trimmingCharacters(in: .whitespacesAndNewlines)), integer > 0 else {
            return nil
        }
        return integer
    }

    private static func scheduleEditorState(for kind: ScheduleKind) -> ScheduleEditorState {
        switch kind {
        case let .hourly(minute):
            return ScheduleEditorState(kind: .hourly, minute: minute)
        case let .daily(hour, minute):
            return ScheduleEditorState(kind: .daily, hour: hour, minute: minute)
        case let .weekly(weekday, hour, minute):
            return ScheduleEditorState(kind: .weekly, hour: hour, minute: minute, weekday: weekday)
        case let .monthly(day, hour, minute):
            return ScheduleEditorState(kind: .monthly, hour: hour, minute: minute, day: day)
        case let .customInterval(seconds):
            return ScheduleEditorState(kind: .custom, intervalMinutes: max(1, Int(seconds / 60)))
        }
    }

    private struct ScheduleEditorState {
        var kind: ScheduleEditorKind
        var hour = 20
        var minute = 0
        var weekday = 2
        var day = 1
        var intervalMinutes = 120
    }
}

enum ScheduleEditorKind: String, CaseIterable, Identifiable {
    case hourly
    case daily
    case weekly
    case monthly
    case custom

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .hourly: "Hourly"
        case .daily: "Daily"
        case .weekly: "Weekly"
        case .monthly: "Monthly"
        case .custom: "Custom"
        }
    }
}

struct TimeControls: View {
    @Binding var hour: Int
    @Binding var minute: Int

    var body: some View {
        HStack(spacing: 10) {
            Stepper("Hour \(hour)", value: $hour, in: 0...23)
                .frame(width: 92, alignment: .leading)
            Stepper("Minute \(minute)", value: $minute, in: 0...59)
                .frame(width: 112, alignment: .leading)
        }
    }
}
