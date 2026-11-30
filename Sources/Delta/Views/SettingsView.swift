import DeltaCore
import SwiftUI

struct SettingsView: View {
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var model: DeltaAppModel
    @EnvironmentObject private var softwareUpdateController: SoftwareUpdateController
    @State private var showsScheduledBackupsDetails = false
    @AppStorage(
        DeltaAppPreferenceKeys.updateCheckIntervalSeconds,
        store: DeltaAppPreferences.sharedStore()
    ) private var updateCheckIntervalSeconds = AppUpdateCheckInterval.daily.rawValue
    @AppStorage(
        DeltaAppPreferenceKeys.operationalHistoryRetentionDays,
        store: DeltaAppPreferences.sharedStore()
    ) private var operationalHistoryRetentionDays = OperationalHistoryRetention.ninetyDays.rawValue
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
        DeltaAppPreferenceKeys.previewsRestoresByDefault,
        store: DeltaAppPreferences.sharedStore()
    ) private var previewsRestoresByDefault = true
    @AppStorage(
        DeltaAppPreferenceKeys.verifiesRestoresByDefault,
        store: DeltaAppPreferences.sharedStore()
    ) private var verifiesRestoresByDefault = true
    @AppStorage(
        DeltaAppPreferenceKeys.defaultRestoreConflictPolicy,
        store: DeltaAppPreferences.sharedStore()
    ) private var defaultRestoreConflictPolicyRawValue = RestoreConflictPolicy.ifChanged.rawValue
    @AppStorage(
        DeltaAppPreferenceKeys.pausesScheduledBackups,
        store: DeltaAppPreferences.sharedStore()
    ) private var pausesScheduledBackups = false
    @AppStorage(
        DeltaAppPreferenceKeys.defaultProfileScheduleEnabled,
        store: DeltaAppPreferences.sharedStore()
    ) private var defaultProfileScheduleEnabled = true
    @AppStorage(
        DeltaAppPreferenceKeys.defaultProfileScheduleKind,
        store: DeltaAppPreferences.sharedStore()
    ) private var defaultProfileScheduleKindRawValue = DefaultBackupScheduleKind.daily.rawValue
    @AppStorage(
        DeltaAppPreferenceKeys.defaultProfileScheduleHour,
        store: DeltaAppPreferences.sharedStore()
    ) private var defaultProfileScheduleHour = 20
    @AppStorage(
        DeltaAppPreferenceKeys.defaultProfileScheduleMinute,
        store: DeltaAppPreferences.sharedStore()
    ) private var defaultProfileScheduleMinute = 0
    @AppStorage(
        DeltaAppPreferenceKeys.defaultProfileScheduleWeekday,
        store: DeltaAppPreferences.sharedStore()
    ) private var defaultProfileScheduleWeekday = 2
    @AppStorage(
        DeltaAppPreferenceKeys.defaultProfileScheduleDay,
        store: DeltaAppPreferences.sharedStore()
    ) private var defaultProfileScheduleDay = 1
    @AppStorage(
        DeltaAppPreferenceKeys.defaultProfileScheduleIntervalMinutes,
        store: DeltaAppPreferences.sharedStore()
    ) private var defaultProfileScheduleIntervalMinutes = 120
    @AppStorage(
        DeltaAppPreferenceKeys.defaultProfileCatchUpMissedRuns,
        store: DeltaAppPreferences.sharedStore()
    ) private var defaultProfileCatchUpMissedRuns = true
    @AppStorage(
        DeltaAppPreferenceKeys.defaultProfileRunOnBattery,
        store: DeltaAppPreferences.sharedStore()
    ) private var defaultProfileRunOnBattery = true
    @AppStorage(
        DeltaAppPreferenceKeys.defaultProfileRunInLowPowerMode,
        store: DeltaAppPreferences.sharedStore()
    ) private var defaultProfileRunInLowPowerMode = false
    @AppStorage(
        DeltaAppPreferenceKeys.defaultProfilePruneAfterForget,
        store: DeltaAppPreferences.sharedStore()
    ) private var defaultProfilePruneAfterForget = true
    @AppStorage(
        DeltaAppPreferenceKeys.defaultProfileCheckAfterPrune,
        store: DeltaAppPreferences.sharedStore()
    ) private var defaultProfileCheckAfterPrune = true
    @AppStorage(
        DeltaAppPreferenceKeys.defaultProfileUploadLimitKiB,
        store: DeltaAppPreferences.sharedStore()
    ) private var defaultProfileUploadLimitKiB = 0
    @AppStorage(
        DeltaAppPreferenceKeys.defaultProfileDownloadLimitKiB,
        store: DeltaAppPreferences.sharedStore()
    ) private var defaultProfileDownloadLimitKiB = 0
    @AppStorage(
        DeltaAppPreferenceKeys.defaultProfileKeepHourly,
        store: DeltaAppPreferences.sharedStore()
    ) private var defaultProfileKeepHourly = 24
    @AppStorage(
        DeltaAppPreferenceKeys.defaultProfileKeepDaily,
        store: DeltaAppPreferences.sharedStore()
    ) private var defaultProfileKeepDaily = 30
    @AppStorage(
        DeltaAppPreferenceKeys.defaultProfileKeepWeekly,
        store: DeltaAppPreferences.sharedStore()
    ) private var defaultProfileKeepWeekly = 12
    @AppStorage(
        DeltaAppPreferenceKeys.defaultProfileKeepMonthly,
        store: DeltaAppPreferences.sharedStore()
    ) private var defaultProfileKeepMonthly = 12
    @AppStorage(
        DeltaAppPreferenceKeys.defaultProfileKeepYearly,
        store: DeltaAppPreferences.sharedStore()
    ) private var defaultProfileKeepYearly = 0
    @AppStorage(
        DeltaAppPreferenceKeys.defaultProfileMaintenanceEnabled,
        store: DeltaAppPreferences.sharedStore()
    ) private var defaultProfileMaintenanceEnabled = true
    @AppStorage(
        DeltaAppPreferenceKeys.defaultProfileMaintenanceIntervalDays,
        store: DeltaAppPreferences.sharedStore()
    ) private var defaultProfileMaintenanceIntervalDays = 7
    @AppStorage(
        DeltaAppPreferenceKeys.defaultProfileMaintenanceHour,
        store: DeltaAppPreferences.sharedStore()
    ) private var defaultProfileMaintenanceHour = 2
    @AppStorage(
        DeltaAppPreferenceKeys.defaultProfileMaintenanceMinute,
        store: DeltaAppPreferences.sharedStore()
    ) private var defaultProfileMaintenanceMinute = 0
    @AppStorage(
        DeltaAppPreferenceKeys.sendsJobNotifications,
        store: DeltaAppPreferences.sharedStore()
    ) private var sendsJobNotifications = false
    @AppStorage(
        DeltaAppPreferenceKeys.sendsSuccessfulBackupNotifications,
        store: DeltaAppPreferences.sharedStore()
    ) private var sendsSuccessfulBackupNotifications = false
    @AppStorage(
        DeltaAppPreferenceKeys.preventsIdleSleepDuringJobs,
        store: DeltaAppPreferences.sharedStore()
    ) private var preventsIdleSleepDuringJobs = true
    @AppStorage(
        DeltaAppPreferenceKeys.showsMenuBarExtra,
        store: DeltaAppPreferences.sharedStore()
    ) private var showsMenuBarExtra = true
    @State private var automaticallyChecksForUpdates = true
    @State private var automaticallyDownloadsUpdates = false
    @State private var notificationAuthorizationState: DeltaNotificationAuthorizationState = .notDetermined

    var body: some View {
        VStack(spacing: 0) {
            settingsNavigation
            Divider()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    settingsPageHeader

                    if let persistentStoreErrorMessage = model.persistentStoreErrorMessage {
                        SettingsCard(title: "Local App Data") {
                            Text(persistentStoreErrorMessage)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Button {
                                model.reload()
                            } label: {
                                Label("Retry", systemImage: "arrow.clockwise")
                            }
                        }
                    }

                    if settingsCategory == .general {
                        SettingsCard(title: "Scheduled Backups") {
                            SettingsControlRow(
                                title: "Allow scheduled backups",
                                detail: backgroundBackupsPresentation.controlDetail
                            ) {
                                Toggle("", isOn: backgroundBackupsBinding)
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                            }

                            SettingsDivider()

                            SettingsControlRow(
                                title: "Pause automatic runs",
                                detail:
                                    "Temporarily stop hourly, daily, weekly, monthly, and custom due runs without editing profiles or removing macOS approval."
                            ) {
                                Toggle("", isOn: $pausesScheduledBackups)
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                            }

                            if let scheduledBackupServiceError = model.scheduledBackupServiceError {
                                SettingsNotice(
                                    symbol: "exclamationmark.triangle",
                                    title: "Automatic backup service needs repair",
                                    text: scheduledBackupServiceError,
                                    color: .red
                                )
                            } else if backgroundBackupsPresentation.needsAttention {
                                SettingsNotice(
                                    symbol: "person.crop.circle.badge.exclamationmark",
                                    title: backgroundBackupsPresentation.attentionTitle ?? "Scheduled backups need attention",
                                    text: backgroundBackupsPresentation.attentionText ?? "Review Scheduled Backups before relying on scheduled runs.",
                                    color: .orange
                                )
                            }

                            if backgroundSecretAccessSummary.needsRepair {
                                SettingsNotice(
                                    symbol: "key.horizontal",
                                    title: "Password access needs repair",
                                    text:
                                        "\(backgroundSecretAccessSummary.detail) Repair access so scheduled backups can read saved destination passwords without Keychain prompts.",
                                    color: .orange
                                )
                            }

                            if scheduledProfileCount == 0 && !backgroundBackupsPresentation.needsAttention && !backgroundSecretAccessSummary.needsRepair {
                                SettingsNotice(
                                    symbol: "calendar.badge.plus",
                                    title: "No scheduled profiles",
                                    text:
                                        "Create an hourly, daily, weekly, monthly, or custom scheduled backup profile before automatic scheduled backups are needed.",
                                    color: .secondary
                                )
                            }

                            SettingsDivider()

                            SettingsDisclosure(
                                title: "How Scheduled Backups Work",
                                symbol: "questionmark.circle",
                                isExpanded: $showsScheduledBackupsDetails
                            ) {
                                SettingsDescription(text: BackgroundBackupServicePresentation.purposeText)
                                SettingsCapabilityList(items: [
                                    SettingsCapability(
                                        symbol: "checkmark.seal", title: "Approved by macOS",
                                        detail: "macOS approves Delta's scheduled-backup service in Login Items before unattended runs are allowed."),
                                    SettingsCapability(
                                        symbol: "moon.zzz", title: "Runs while Delta is closed",
                                        detail: "Scheduled profiles can run after sign-in without keeping the main window open."),
                                    SettingsCapability(
                                        symbol: "person.crop.circle", title: "No admin privileges",
                                        detail: "The service runs as your user account with the same file permissions granted to Delta."),
                                    SettingsCapability(
                                        symbol: "bolt.badge.checkmark", title: "Checks policy first",
                                        detail: "Battery, Low Power Mode, speed limits, destination availability, and locking are checked before work starts.")
                                ])
                            }

                            SettingsDivider()

                            SettingsActionRow(
                                title: "Run due backups",
                                detail: "Start every profile that is currently due using the same rules as scheduled runs.",
                                systemImage: "play.fill"
                            ) {
                                Button("Run Due Now") {
                                    model.runDueBackups()
                                }
                                .disabled(model.profiles.isEmpty || model.isWorking || pausesScheduledBackups || !model.isPersistentStoreAvailable)
                                .help(
                                    pausesScheduledBackups
                                        ? "Automatic scheduled runs are paused. Resume them here or run a manual profile backup."
                                        : "Run every backup profile that is currently due using the same rules as automatic scheduled runs.")
                            }

                            SettingsDivider()

                            SettingsActionRow(
                                title: "Scheduled backup access",
                                detail: "Review Login Items approval and saved-password access for unattended runs.",
                                systemImage: "lock.shield"
                            ) {
                                Button("Review Permissions") {
                                    settingsCategory = .permissions
                                }
                                .help("Review every macOS permission and unattended-access check in one place.")
                            }
                        }

                        SettingsCard(title: "Power & Reliability") {
                            SettingsControlRow(
                                title: "Keep Mac awake during backup work",
                                detail: "Prevent idle sleep while Delta is actively preparing, backing up, restoring, checking, or cleaning up a destination."
                            ) {
                                Toggle("", isOn: $preventsIdleSleepDuringJobs)
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                            }
                        }

                        SettingsCard(title: "Menu Bar & Login") {
                            SettingsControlRow(
                                title: "Status menu",
                                detail:
                                    "Keep Back Up Now, Run Due Backups, Pause, Stop, last backup status, activity, and update checks available outside the main window."
                            ) {
                                Toggle("", isOn: $showsMenuBarExtra)
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                            }

                            SettingsDivider()

                            SettingsControlRow(
                                title: "Start Delta at login",
                                detail: "Open the Delta app after you sign in so the menu bar controls and dashboard are immediately available."
                            ) {
                                Toggle("", isOn: appLoginItemBinding)
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                            }

                            if model.appLoginItemStatus == .requiresApproval {
                                SettingsNotice(
                                    symbol: "person.crop.circle.badge.exclamationmark",
                                    title: "Login Items approval required",
                                    text: "macOS may ask you to approve Delta before it can open automatically at sign-in.",
                                    color: .orange
                                )
                            }

                            SettingsDivider()

                            SettingsActionRow(
                                title: "Login Items",
                                detail: "Review Delta's sign-in approval in macOS System Settings.",
                                systemImage: "gearshape"
                            ) {
                                HStack(spacing: 8) {
                                    Button("System Settings") {
                                        model.openLoginItemsSettings()
                                    }
                                    .help("Open macOS Login Items to approve or inspect Delta startup.")
                                    Button("Refresh") {
                                        model.reload()
                                    }
                                    .help("Recheck Delta's menu bar and login status.")
                                }
                            }
                        }

                        SettingsCard(title: "Notifications") {
                            SettingsControlRow(
                                title: "Job alerts",
                                detail: "Notify when a backup, restore, destination check, or cleanup fails or finishes with warnings."
                            ) {
                                Toggle("", isOn: $sendsJobNotifications)
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                                    .onChange(of: sendsJobNotifications) { _, enabled in
                                        if enabled {
                                            requestNotificationPermission()
                                        } else {
                                            sendsSuccessfulBackupNotifications = false
                                        }
                                    }
                            }

                            SettingsDivider()

                            SettingsControlRow(
                                title: "Success summaries",
                                detail: "Also notify when a backup finishes successfully with its new, changed, and checked file summary."
                            ) {
                                Toggle("", isOn: $sendsSuccessfulBackupNotifications)
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                                    .disabled(!sendsJobNotifications)
                            }

                            SettingsDivider()

                            SettingsActionRow(
                                title: "Notification access",
                                detail: "macOS permission: \(notificationAuthorizationState.displayName).",
                                systemImage: "bell.and.waves.left.and.right"
                            ) {
                                HStack(spacing: 8) {
                                    Button("Send Test") {
                                        sendTestNotification()
                                    }
                                    .disabled(!canSendTestNotification)
                                    .help(notificationTestAlertTooltip)

                                    Button("Review Permissions") {
                                        settingsCategory = .permissions
                                    }
                                    .help("Review notification access alongside Delta's other macOS permissions.")
                                }
                            }
                        }
                    }

                    if settingsCategory == .permissions {
                        SettingsCard(title: "System Access") {
                            SettingsPermissionRow(
                                title: "Full Disk Access",
                                detail: fullDiskAccessDescription,
                                systemImage: "externaldrive.badge.person.crop",
                                status: fullDiskAccessPermissionPresentation
                            ) {
                                fullDiskAccessPermissionActions
                            }

                            SettingsDivider()

                            SettingsPermissionRow(
                                title: "Time Machine File System",
                                detail: timeMachineFileSystemPermissionDescription,
                                systemImage: "externaldrive.badge.timemachine",
                                status: timeMachineFileSystemPermissionPresentation
                            ) {
                                timeMachineFileSystemPermissionActions
                            }

                            SettingsDivider()

                            SettingsPermissionRow(
                                title: "Time Machine System Support",
                                detail: timeMachineSystemSupportDescription,
                                systemImage: "lock.shield",
                                status: timeMachineSystemSupportPermissionPresentation
                            ) {
                                timeMachineSystemSupportPermissionActions
                            }

                            SettingsDivider()

                            SettingsPermissionRow(
                                title: "Notifications",
                                detail:
                                    "Only required when job alerts are enabled. Delta uses notifications for backup results and warnings, never advertising.",
                                systemImage: "bell.badge",
                                status: notificationPermissionPresentation
                            ) {
                                notificationPermissionActions
                            }

                            SettingsDivider()

                            SettingsPermissionRow(
                                title: "Scheduled Backups",
                                detail: "macOS approves Delta in Login Items before scheduled profiles can run while the main window is closed.",
                                systemImage: "clock.badge.checkmark",
                                status: scheduledBackupsPermissionPresentation
                            ) {
                                scheduledBackupsPermissionActions
                            }

                            SettingsDivider()

                            SettingsPermissionRow(
                                title: "Saved Passwords",
                                detail: backgroundSecretAccessSummary.detail,
                                systemImage: "key.horizontal",
                                status: passwordAccessPermissionPresentation
                            ) {
                                passwordAccessPermissionActions
                            }
                        }

                        SettingsPermissionNote(
                            title: "Access stays under your control",
                            detail:
                                "Delta requests only the access needed by features you enable. Full Disk Access is granted in macOS System Settings, notifications can be allowed on demand, and saved passwords remain in your Keychain.",
                            systemImage: "hand.raised"
                        )
                    }

                    if settingsCategory == .defaults {
                        SettingsCard(title: "Health Monitoring") {
                            SettingsControlRow(
                                title: "Backup freshness",
                                detail:
                                    "Show dashboard attention when a scheduled profile has no completed backup or its last completed backup is older than this."
                            ) {
                                Picker("", selection: $backupFreshnessWarningHours) {
                                    ForEach(BackupFreshnessWarningThreshold.allCases) { threshold in
                                        Text(threshold.title).tag(threshold.rawValue)
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.menu)
                                .frame(width: 120)
                                .onChange(of: backupFreshnessWarningHours) { _, _ in
                                    normalizeHealthMonitoring()
                                }
                            }

                            SettingsDivider()

                            SettingsControlRow(
                                title: "Destination checks",
                                detail:
                                    "Show dashboard attention when a destination has never been successfully verified, is unavailable locally, or its last successful verification is older than this."
                            ) {
                                Picker("", selection: $destinationVerificationWarningHours) {
                                    ForEach(DestinationVerificationWarningThreshold.allCases) { threshold in
                                        Text(threshold.title).tag(threshold.rawValue)
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.menu)
                                .frame(width: 120)
                                .onChange(of: destinationVerificationWarningHours) { _, _ in
                                    normalizeHealthMonitoring()
                                }
                            }

                            SettingsDivider()

                            SettingsControlRow(
                                title: "Destination free space",
                                detail:
                                    "Show dashboard attention when a local or mounted destination has less available space than this. Remote cloud destinations are skipped."
                            ) {
                                Picker("", selection: $destinationFreeSpaceWarningGiB) {
                                    ForEach(DestinationFreeSpaceWarningThreshold.allCases) { threshold in
                                        Text(threshold.title).tag(threshold.rawValue)
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.menu)
                                .frame(width: 120)
                                .onChange(of: destinationFreeSpaceWarningGiB) { _, _ in
                                    normalizeHealthMonitoring()
                                }
                            }

                            SettingsDivider()

                            SettingsActionRow(
                                title: "Monitoring defaults",
                                detail: "Restore Delta's recommended thresholds or review current backup health.",
                                systemImage: "arrow.counterclockwise"
                            ) {
                                HStack(spacing: 8) {
                                    Button("Restore") {
                                        resetHealthMonitoringDefaults()
                                    }
                                    Button("Open Dashboard") {
                                        model.selectedSection = .dashboard
                                    }
                                }
                            }
                        }

                        SettingsCard(title: "New Backup Defaults") {
                            SettingsControlRow(
                                title: "Schedule new profiles",
                                detail: "Create new backup profiles with scheduled runs enabled by default."
                            ) {
                                Toggle("", isOn: $defaultProfileScheduleEnabled)
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                            }

                            SettingsDivider()

                            SettingsControlRow(
                                title: "Default schedule",
                                detail: "Initial cadence for newly-created profiles. Each profile can still be changed before saving."
                            ) {
                                VStack(alignment: .trailing, spacing: 10) {
                                    Picker("", selection: $defaultProfileScheduleKindRawValue) {
                                        ForEach(ScheduleEditorKind.allCases) { kind in
                                            Text(kind.displayName).tag(kind.rawValue)
                                        }
                                    }
                                    .labelsHidden()
                                    .pickerStyle(.menu)
                                    .frame(width: 120)
                                    .onChange(of: defaultProfileScheduleKindRawValue) { _, _ in
                                        normalizeBackupDefaults()
                                    }

                                    defaultScheduleControls
                                }
                                .disabled(!defaultProfileScheduleEnabled)
                            }

                            SettingsDivider()

                            SettingsControlRow(
                                title: "Catch up missed runs",
                                detail:
                                    "Run one backup after a scheduled time was missed because the Mac was asleep, offline, or the destination was unavailable."
                            ) {
                                Toggle("", isOn: $defaultProfileCatchUpMissedRuns)
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                            }

                            SettingsDivider()

                            SettingsControlRow(
                                title: "Run on battery",
                                detail: "Allow scheduled backups when the Mac is not connected to power."
                            ) {
                                Toggle("", isOn: $defaultProfileRunOnBattery)
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                            }

                            SettingsDivider()

                            SettingsControlRow(
                                title: "Run in Low Power Mode",
                                detail: "Allow scheduled backups even when macOS is conserving power."
                            ) {
                                Toggle("", isOn: $defaultProfileRunInLowPowerMode)
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                            }
                        }

                        SettingsCard(title: "Retention & Cleanup Defaults") {

                            SettingsControlRow(
                                title: "Free space after cleanup",
                                detail: "After old restore points are forgotten, remove unreferenced backup data from the destination."
                            ) {
                                Toggle("", isOn: $defaultProfilePruneAfterForget)
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                            }

                            SettingsDivider()

                            SettingsControlRow(
                                title: "Verify after cleanup",
                                detail: "Run a destination check after cleanup to confirm backup data is still readable."
                            ) {
                                Toggle("", isOn: $defaultProfileCheckAfterPrune)
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                            }

                            SettingsDivider()

                            SettingsControlRow(
                                title: "Default speed limits",
                                detail: "Optional upload and download caps for new profiles. Leave blank for unlimited."
                            ) {
                                HStack(spacing: 8) {
                                    TextField("Upload KiB/s", text: defaultUploadLimitBinding)
                                        .textFieldStyle(.roundedBorder)
                                        .frame(maxWidth: .infinity)
                                    TextField("Download KiB/s", text: defaultDownloadLimitBinding)
                                        .textFieldStyle(.roundedBorder)
                                        .frame(maxWidth: .infinity)
                                }
                                .frame(width: settingsControlRowControlWidth, alignment: .trailing)
                            }

                            SettingsDivider()

                            SettingsControlRow(
                                title: "Default retention",
                                detail: "How many restore points new profiles keep before scheduled cleanup removes older ones."
                            ) {
                                LazyVGrid(columns: settingsCounterColumns, alignment: .leading, spacing: 10) {
                                    Stepper("Hourly \(defaultProfileKeepHourly)", value: $defaultProfileKeepHourly, in: 0...168)
                                    Stepper("Daily \(defaultProfileKeepDaily)", value: $defaultProfileKeepDaily, in: 0...365)
                                    Stepper("Weekly \(defaultProfileKeepWeekly)", value: $defaultProfileKeepWeekly, in: 0...260)
                                    Stepper("Monthly \(defaultProfileKeepMonthly)", value: $defaultProfileKeepMonthly, in: 0...120)
                                    Stepper("Yearly \(defaultProfileKeepYearly)", value: $defaultProfileKeepYearly, in: 0...50)
                                }
                                .frame(width: settingsControlRowControlWidth, alignment: .trailing)
                            }

                            SettingsDivider()

                            SettingsControlRow(
                                title: "Automatic cleanup",
                                detail: "Create new profiles with scheduled cleanup for old restore points."
                            ) {
                                Toggle("", isOn: $defaultProfileMaintenanceEnabled)
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                            }

                            SettingsDivider()

                            SettingsControlRow(
                                title: "Cleanup cadence",
                                detail: "How often new profiles should free unneeded data and run post-cleanup checks."
                            ) {
                                LazyVGrid(columns: settingsCounterColumns, alignment: .leading, spacing: 10) {
                                    Stepper("Every \(defaultProfileMaintenanceIntervalDays)d", value: $defaultProfileMaintenanceIntervalDays, in: 1...90)
                                    Stepper("Hour \(defaultProfileMaintenanceHour)", value: $defaultProfileMaintenanceHour, in: 0...23)
                                    Stepper("Minute \(defaultProfileMaintenanceMinute)", value: $defaultProfileMaintenanceMinute, in: 0...59)
                                }
                                .frame(width: settingsControlRowControlWidth, alignment: .trailing)
                                .disabled(!defaultProfileMaintenanceEnabled)
                            }

                            SettingsDivider()

                            SettingsActionRow(
                                title: "Backup defaults",
                                detail: "Restore recommended values or manage the profiles and destinations that use them.",
                                systemImage: "arrow.counterclockwise"
                            ) {
                                HStack(spacing: 8) {
                                    Button("Restore") {
                                        resetBackupDefaults()
                                    }
                                    Button("Profiles") {
                                        model.selectedSection = .backups
                                    }
                                    Button("Destinations") {
                                        model.selectedSection = .destinations
                                    }
                                }
                            }
                        }

                        SettingsCard(title: "Restore Defaults") {
                            SettingsControlRow(
                                title: "Preview first",
                                detail: "Open restores as a preview so Delta shows what would happen before writing files."
                            ) {
                                Toggle("", isOn: $previewsRestoresByDefault)
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                            }

                            SettingsDivider()

                            SettingsControlRow(
                                title: "Verify files",
                                detail: "Ask the backup engine to verify restored file content after writes complete."
                            ) {
                                Toggle("", isOn: $verifiesRestoresByDefault)
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                            }

                            SettingsDivider()

                            SettingsControlRow(
                                title: "Existing files",
                                detail: "Default overwrite policy for files that already exist at the restore destination."
                            ) {
                                Picker("", selection: $defaultRestoreConflictPolicyRawValue) {
                                    ForEach(RestoreConflictPolicy.allCases, id: \.self) { policy in
                                        Text(policy.displayName).tag(policy.rawValue)
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.menu)
                                .frame(width: 180)
                                .onChange(of: defaultRestoreConflictPolicyRawValue) { _, _ in
                                    normalizeRestorePreferences()
                                }
                            }

                            SettingsDivider()

                            SettingsActionRow(
                                title: "Restore defaults",
                                detail: "Restore Delta's conservative recommended values.",
                                systemImage: "arrow.counterclockwise"
                            ) {
                                Button("Restore") {
                                    resetRestoreDefaults()
                                }
                            }
                        }
                    }

                    if settingsCategory == .updates {
                        SettingsCard(title: "Automatic Updates") {
                            SettingsControlRow(
                                title: "Automatically check for updates",
                                detail: "Securely check the signed Delta release feed in the background."
                            ) {
                                Toggle("", isOn: $automaticallyChecksForUpdates)
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                                    .onChange(of: automaticallyChecksForUpdates) { _, _ in
                                        applyUpdatePreferences()
                                    }
                            }

                            if automaticallyChecksForUpdates {
                                SettingsDivider()

                                SettingsValueRow(
                                    title: "Check frequency",
                                    detail: "How often Delta checks the signed update feed.",
                                    systemImage: "calendar.badge.clock"
                                ) {
                                    Picker("Frequency", selection: $updateCheckIntervalSeconds) {
                                        ForEach(AppUpdateCheckInterval.allCases) { interval in
                                            Text(interval.title).tag(interval.rawValue)
                                        }
                                    }
                                    .labelsHidden()
                                    .pickerStyle(.menu)
                                    .frame(width: 110)
                                    .onChange(of: updateCheckIntervalSeconds) { _, _ in
                                        applyUpdatePreferences()
                                    }
                                }

                                if softwareUpdateController.allowsAutomaticUpdates {
                                    SettingsDivider()

                                    SettingsControlRow(
                                        title: "Download updates automatically",
                                        detail: "Prepare verified updates so they are ready when you quit Delta."
                                    ) {
                                        Toggle("", isOn: $automaticallyDownloadsUpdates)
                                            .labelsHidden()
                                            .toggleStyle(.switch)
                                            .onChange(of: automaticallyDownloadsUpdates) { _, _ in
                                                applyUpdatePreferences()
                                            }
                                    }
                                }
                            }
                        }

                        SettingsCard(title: "Delta") {
                            SettingsActionRow(
                                title: "Delta \(appVersion) (\(buildVersion))",
                                detail: softwareUpdateController.updateSafetyDetail
                                    ?? "Updates are signed and verified by Sparkle before installation.",
                                systemImage: "app.badge.checkmark"
                            ) {
                                Button("Check Now") {
                                    softwareUpdateController.checkForUpdates()
                                }
                                .disabled(!softwareUpdateController.canCheckForUpdates)
                            }
                        }
                    }

                    if settingsCategory == .support {
                        SettingsCard(title: "Delta") {
                            SettingsValueRow(
                                title: "Delta \(appVersion) (\(buildVersion))",
                                detail: "Install and update the signed app in Applications to keep macOS privacy approvals stable.",
                                systemImage: "app.badge.checkmark"
                            ) {
                                Text(bundleIdentifier)
                                    .font(.callout.monospaced())
                                    .foregroundStyle(.secondary)
                            }

                            SettingsDivider()

                            SettingsValueRow(
                                title: "Local library",
                                detail: "\(model.profiles.count) profiles, \(model.repositories.count) destinations, and \(model.snapshots.count) restore points.",
                                systemImage: "externaldrive.badge.icloud"
                            ) {
                                EmptyView()
                            }
                        }

                        SettingsCard(title: "Backup Tools") {
                            SettingsValueRow(
                                title: "Backup engine",
                                detail: "restic creates, checks, and restores Delta's encrypted backup data.",
                                systemImage: "externaldrive.badge.checkmark"
                            ) {
                                SettingsStatusLabel(isReady: isResticExecutableAvailable)
                            }

                            SettingsDivider()

                            SettingsValueRow(
                                title: "Remote destinations",
                                detail: "rclone connects Delta to supported remote storage providers.",
                                systemImage: "network"
                            ) {
                                SettingsStatusLabel(isReady: isRcloneExecutableAvailable)
                            }

                            SettingsDivider()

                            SettingsActionRow(
                                title: "Bundled tools",
                                detail: "Delta ships the tested binaries used by manual and scheduled jobs.",
                                systemImage: "shippingbox"
                            ) {
                                Button("Show Tools") {
                                    model.revealBackupToolsFolder()
                                }
                                .help("Show Delta's bundled backup engine and remote-destination tool in Finder.")
                            }
                        }

                        SettingsCard(title: "Support Files") {
                            SettingsActionRow(
                                title: "Application data",
                                detail: "Database, locks, background control state, and support files.",
                                systemImage: "folder"
                            ) {
                                Button("Show App Data", action: model.revealApplicationSupportFolder)
                            }

                            SettingsDivider()

                            SettingsActionRow(
                                title: "Job logs",
                                detail: "Saved backup, restore, check, and cleanup output.",
                                systemImage: "doc.text.magnifyingglass"
                            ) {
                                Button("Show Logs", action: model.revealLogFolder)
                            }
                        }

                        SettingsCard(title: "Diagnostics") {
                            SettingsControlRow(
                                title: "History retention",
                                detail:
                                    "Automatically remove old job summaries, saved output, restore requests, and events. Backup data and restore points are not affected."
                            ) {
                                Picker("", selection: $operationalHistoryRetentionDays) {
                                    ForEach(OperationalHistoryRetention.allCases) { retention in
                                        Text(retention.title).tag(retention.rawValue)
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.menu)
                                .frame(width: 180)
                                .onChange(of: operationalHistoryRetentionDays) { _, _ in
                                    normalizeOperationalHistoryRetention()
                                }
                            }

                            SettingsDivider()

                            SettingsActionRow(
                                title: "Copy diagnostic report",
                                detail: "Copy sanitized app, scheduled-backup, destination, profile, and recent job state.",
                                systemImage: "doc.on.doc"
                            ) {
                                Button("Copy Report", action: model.copyDiagnosticReport)
                            }

                            SettingsDivider()

                            SettingsActionRow(
                                title: "Export diagnostic report",
                                detail: "Save the same sanitized report as a Markdown file.",
                                systemImage: "square.and.arrow.down"
                            ) {
                                Button("Export Report", action: model.exportDiagnosticReport)
                            }

                            SettingsDivider()

                            SettingsActionRow(
                                title: "Clean up saved history",
                                detail: "Apply the selected retention policy now. Backup data and restore points are unaffected.",
                                systemImage: "trash"
                            ) {
                                Button("Clean Up Now") {
                                    normalizeOperationalHistoryRetention()
                                    model.pruneOperationalHistoryNow()
                                }
                                .disabled(model.isWorking || !model.isPersistentStoreAvailable)
                                .help("Apply the selected activity history retention policy now.")
                            }
                        }
                    }
                }
                .padding(28)
                .frame(maxWidth: 820, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .top)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .navigationTitle("Settings")
        .onAppear {
            refreshSettingsStatus()
            automaticallyChecksForUpdates = softwareUpdateController.automaticallyChecksForUpdates
            automaticallyDownloadsUpdates = softwareUpdateController.automaticallyDownloadsUpdates
            normalizeOperationalHistoryRetention()
            normalizeHealthMonitoring()
            normalizeBackupDefaults()
            normalizeRestorePreferences()
            applyUpdatePreferences()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            refreshSettingsStatus()
        }
    }

    private var scheduledProfileCount: Int {
        model.profiles.filter { $0.schedule.isEnabled }.count
    }

    private var settingsCategory: DeltaAppModel.SettingsCategory {
        get { model.selectedSettingsCategory }
        nonmutating set { model.selectedSettingsCategory = newValue }
    }

    private var settingsNavigation: some View {
        HStack(spacing: 6) {
            ForEach(DeltaAppModel.SettingsCategory.allCases) { category in
                Button {
                    settingsCategory = category
                } label: {
                    Label(category.title, systemImage: category.symbol)
                        .font(.callout.weight(.medium))
                        .padding(.horizontal, 11)
                        .frame(height: 32)
                        .background(
                            settingsCategory == category
                                ? Color.accentColor.opacity(0.16)
                                : Color.clear,
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                        )
                }
                .buttonStyle(.plain)
                .foregroundStyle(settingsCategory == category ? .primary : .secondary)
                .help(category.title)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 22)
        .frame(height: 52)
        .background(.bar)
    }

    private var settingsPageHeader: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(settingsCategory.title)
                .font(.largeTitle.weight(.bold))
            Text(settingsCategory.subtitle)
                .font(.title3)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 2)
    }

    private var backgroundSecretAccessSummary: BackgroundSecretAccessSummary {
        BackgroundSecretAccessSummary(
            reports: model.backgroundSecretAccessReports,
            destinationCount: model.repositories.count
        )
    }

    private var backgroundBackupsPresentation: BackgroundBackupServicePresentation {
        BackgroundBackupServicePresentation.make(
            status: model.launchAgentStatus,
            scheduledProfileCount: scheduledProfileCount,
            pausesScheduledBackups: pausesScheduledBackups
        )
    }

    private var fullDiskAccessPermissionPresentation: SettingsPermissionPresentation {
        model.fullDiskAccessStatus.hasLikelyFullDiskAccess ? .ready : .notAllowed
    }

    private var hasTimeMachineDestinations: Bool {
        model.repositories.contains { $0.format == .timeMachine }
    }

    private var timeMachineFileSystemPermissionPresentation: SettingsPermissionPresentation {
        guard hasTimeMachineDestinations else { return .notNeeded }
        switch model.timeMachineFileSystemStatus {
        case .enabled: return .ready
        case .disabled: return .needsAttention
        case .notInstalled, .unavailable: return .notAllowed
        }
    }

    private var timeMachineSystemSupportPermissionPresentation: SettingsPermissionPresentation {
        guard hasTimeMachineDestinations else { return .notNeeded }
        return model.timeMachineSystemSupportIsCurrent ? .ready : .needsAttention
    }

    private var notificationPermissionPresentation: SettingsPermissionPresentation {
        switch notificationAuthorizationState {
        case .authorized:
            return .ready
        case .provisional:
            return .quiet
        case .ephemeral:
            return .temporary
        case .notDetermined:
            return .notRequested
        case .denied:
            return .notAllowed
        case .unknown:
            return .checkAgain
        }
    }

    private var scheduledBackupsPermissionPresentation: SettingsPermissionPresentation {
        if model.scheduledBackupServiceError != nil {
            return .needsAttention
        }
        switch backgroundBackupsPresentation.severity {
        case .ready:
            return .ready
        case .inactive:
            return .notNeeded
        case .attention, .blocked:
            return .needsAttention
        }
    }

    private var loginItemsActionPlacement: SettingsLoginItemsActionPlacement {
        .resolve(
            timeMachineSystemSupportNeedsAttention:
                hasTimeMachineDestinations && !model.timeMachineSystemSupportIsCurrent,
            scheduledBackupsNeedAttention:
                scheduledBackupsPermissionPresentation == .needsAttention
        )
    }

    private var passwordAccessPermissionPresentation: SettingsPermissionPresentation {
        switch backgroundSecretAccessSummary.state {
        case .ready:
            return .ready
        case .needsRepair:
            return .needsAttention
        case .unchecked:
            return .checkAgain
        case .noDestinations:
            return .notNeeded
        }
    }

    @ViewBuilder
    private var fullDiskAccessPermissionActions: some View {
        if !model.fullDiskAccessStatus.hasLikelyFullDiskAccess {
            Button("Show Delta") {
                model.revealInstalledAppInFinder()
            }
            Button("System Settings") {
                model.openFullDiskAccessSettings()
            }
            .buttonStyle(.borderedProminent)
        }
    }

    @ViewBuilder
    private var timeMachineFileSystemPermissionActions: some View {
        if hasTimeMachineDestinations, model.timeMachineFileSystemStatus != .enabled {
            Button("Open Login Items & Extensions") {
                model.openFileSystemExtensionsSettings()
            }
            .buttonStyle(.borderedProminent)
        }
    }

    @ViewBuilder
    private var timeMachineSystemSupportPermissionActions: some View {
        if hasTimeMachineDestinations, !model.timeMachineSystemSupportIsCurrent {
            Button("Set Up") {
                model.requestTimeMachineSystemAccess()
            }
            .buttonStyle(.borderedProminent)
            if loginItemsActionPlacement == .timeMachineSystemSupport {
                reviewLoginItemsPermissionAction
            }
        }
    }

    @ViewBuilder
    private var notificationPermissionActions: some View {
        switch notificationAuthorizationState {
        case .notDetermined:
            Button("Allow Notifications") {
                requestNotificationPermission()
            }
            .buttonStyle(.borderedProminent)
        case .denied:
            Button("System Settings") {
                model.openNotificationSettings()
            }
        case .unknown:
            Button("Check Again") {
                refreshNotificationAuthorization()
            }
        case .authorized, .provisional, .ephemeral:
            EmptyView()
        }
    }

    @ViewBuilder
    private var scheduledBackupsPermissionActions: some View {
        if loginItemsActionPlacement == .scheduledBackups {
            reviewLoginItemsPermissionAction
        }
    }

    private var reviewLoginItemsPermissionAction: some View {
        Button("Review Login Items") {
            model.openLoginItemsSettings()
        }
    }

    @ViewBuilder
    private var passwordAccessPermissionActions: some View {
        switch backgroundSecretAccessSummary.state {
        case .needsRepair:
            Button("Repair Password Access") {
                model.repairBackgroundSecretAccess()
            }
            .buttonStyle(.borderedProminent)
            .disabled(model.isWorking || !model.isPersistentStoreAvailable)
        case .unchecked:
            Button("Check Again") {
                model.reload()
            }
        case .ready, .noDestinations:
            EmptyView()
        }
    }

    private var operationalHistoryRetention: OperationalHistoryRetention {
        OperationalHistoryRetention.normalized(operationalHistoryRetentionDays)
    }

    private var fullDiskAccessDescription: String {
        model.fullDiskAccessStatus.hasLikelyFullDiskAccess
            ? "Protected locations look readable for full-volume backups and macOS Time Machine destination changes."
            : "Required for protected backup sources and to add or remove Time Machine disks. Open Privacy & Security, add Delta with the + button if needed, then recheck access."
    }

    private var timeMachineFileSystemPermissionDescription: String {
        model.timeMachineFileSystemStatus.permissionDescription(
            hasTimeMachineDestinations: hasTimeMachineDestinations
        )
    }

    private var timeMachineSystemSupportDescription: String {
        guard hasTimeMachineDestinations else {
            return "Only required when a destination uses Time Machine format."
        }
        if model.timeMachineSystemSupportIsCurrent {
            return "The user service can reach saved remote credentials, and the narrowly scoped system helper can safely add or remove the verified disk in Time Machine."
        }
        if let error = model.timeMachineSystemRegistrationError {
            return error
        }
        if model.timeMachineServiceStatus == .enabled,
           model.timeMachineSetupHelperStatus == .enabled {
            return "Delta needs to refresh Time Machine system support for this installed app version before connecting a disk."
        }
        return "Set up Delta's background service and narrowly scoped disk helper, then approve them in Login Items if macOS asks."
    }

    private var canSendTestNotification: Bool {
        sendsJobNotifications && notificationAuthorizationState.canDeliver
    }

    private var notificationTestAlertTooltip: String {
        if !sendsJobNotifications {
            return "Enable job alerts before sending a test notification."
        }
        if !notificationAuthorizationState.canDeliver {
            return "Allow Delta in macOS Notifications settings before sending a test alert."
        }
        return "Send a macOS notification now to confirm Delta alerts are working."
    }

    @ViewBuilder
    private var defaultScheduleControls: some View {
        switch defaultProfileScheduleKind {
        case .hourly:
            Stepper("Minute \(defaultProfileScheduleMinute)", value: $defaultProfileScheduleMinute, in: 0...59)
                .frame(width: 126, alignment: .leading)
        case .daily:
            TimeControls(hour: $defaultProfileScheduleHour, minute: $defaultProfileScheduleMinute)
        case .weekly:
            HStack(spacing: 12) {
                Picker("Weekday", selection: $defaultProfileScheduleWeekday) {
                    ForEach(1...7, id: \.self) { value in
                        Text(Calendar.current.weekdaySymbols[value - 1]).tag(value)
                    }
                }
                .frame(width: 170)
                TimeControls(hour: $defaultProfileScheduleHour, minute: $defaultProfileScheduleMinute)
            }
        case .monthly:
            HStack(spacing: 12) {
                Stepper("Day \(defaultProfileScheduleDay)", value: $defaultProfileScheduleDay, in: 1...31)
                    .frame(width: 100, alignment: .leading)
                TimeControls(hour: $defaultProfileScheduleHour, minute: $defaultProfileScheduleMinute)
            }
        case .custom:
            Stepper(
                ScheduleIntervalPresentation.title(minutes: defaultProfileScheduleIntervalMinutes),
                value: $defaultProfileScheduleIntervalMinutes,
                in: 1...10_080,
                step: 15
            )
                .frame(width: 196, alignment: .leading)
        }
    }

    private var defaultProfileScheduleKind: ScheduleEditorKind {
        ScheduleEditorKind(rawValue: defaultProfileScheduleKindRawValue) ?? .daily
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown"
    }

    private var buildVersion: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown"
    }

    private var bundleIdentifier: String {
        Bundle.main.bundleIdentifier ?? "Unknown"
    }

    private var resticToolURL: URL {
        ResticExecutableLocator().locate(in: Bundle.main)
    }

    private var rcloneToolURL: URL {
        resticToolURL.deletingLastPathComponent().appendingPathComponent("rclone")
    }

    private var isResticExecutableAvailable: Bool {
        FileManager.default.isExecutableFile(atPath: resticToolURL.path)
    }

    private var isRcloneExecutableAvailable: Bool {
        FileManager.default.isExecutableFile(atPath: rcloneToolURL.path)
    }

    private var defaultUploadLimitBinding: Binding<String> {
        Binding(
            get: { defaultProfileUploadLimitKiB > 0 ? String(defaultProfileUploadLimitKiB) : "" },
            set: { defaultProfileUploadLimitKiB = normalizedOptionalPositiveInteger(from: $0, maximum: 1_048_576) }
        )
    }

    private var defaultDownloadLimitBinding: Binding<String> {
        Binding(
            get: { defaultProfileDownloadLimitKiB > 0 ? String(defaultProfileDownloadLimitKiB) : "" },
            set: { defaultProfileDownloadLimitKiB = normalizedOptionalPositiveInteger(from: $0, maximum: 1_048_576) }
        )
    }

    private var backupFreshnessThreshold: BackupFreshnessWarningThreshold {
        BackupFreshnessWarningThreshold.normalized(backupFreshnessWarningHours)
    }

    private var destinationVerificationThreshold: DestinationVerificationWarningThreshold {
        DestinationVerificationWarningThreshold.normalized(destinationVerificationWarningHours)
    }

    private var destinationFreeSpaceThreshold: DestinationFreeSpaceWarningThreshold {
        DestinationFreeSpaceWarningThreshold.normalized(destinationFreeSpaceWarningGiB)
    }

    private func applyUpdatePreferences() {
        let interval = AppUpdateCheckInterval.normalized(updateCheckIntervalSeconds)
        if updateCheckIntervalSeconds != interval.rawValue {
            updateCheckIntervalSeconds = interval.rawValue
        }
        softwareUpdateController.automaticallyChecksForUpdates = automaticallyChecksForUpdates
        softwareUpdateController.updateCheckInterval = TimeInterval(interval.rawValue)
        softwareUpdateController.automaticallyDownloadsUpdates = automaticallyChecksForUpdates && automaticallyDownloadsUpdates
    }

    private func normalizeRestorePreferences() {
        if RestoreConflictPolicy(rawValue: defaultRestoreConflictPolicyRawValue) == nil {
            defaultRestoreConflictPolicyRawValue = RestoreConflictPolicy.ifChanged.rawValue
        }
    }

    private func normalizeOperationalHistoryRetention() {
        let normalized = operationalHistoryRetention.rawValue
        if operationalHistoryRetentionDays != normalized {
            operationalHistoryRetentionDays = normalized
        }
    }

    private func normalizeHealthMonitoring() {
        let normalizedBackupFreshness = backupFreshnessThreshold.rawValue
        if backupFreshnessWarningHours != normalizedBackupFreshness {
            backupFreshnessWarningHours = normalizedBackupFreshness
        }
        let normalizedDestinationFreeSpace = destinationFreeSpaceThreshold.rawValue
        if destinationFreeSpaceWarningGiB != normalizedDestinationFreeSpace {
            destinationFreeSpaceWarningGiB = normalizedDestinationFreeSpace
        }
        let normalizedDestinationVerification = destinationVerificationThreshold.rawValue
        if destinationVerificationWarningHours != normalizedDestinationVerification {
            destinationVerificationWarningHours = normalizedDestinationVerification
        }
    }

    private func normalizeBackupDefaults() {
        let normalizedScheduleKind = DefaultBackupScheduleKind.normalized(defaultProfileScheduleKindRawValue).rawValue
        if defaultProfileScheduleKindRawValue != normalizedScheduleKind {
            defaultProfileScheduleKindRawValue = normalizedScheduleKind
        }
        defaultProfileScheduleHour = clamped(defaultProfileScheduleHour, to: 0...23)
        defaultProfileScheduleMinute = clamped(defaultProfileScheduleMinute, to: 0...59)
        defaultProfileScheduleWeekday = clamped(defaultProfileScheduleWeekday, to: 1...7)
        defaultProfileScheduleDay = clamped(defaultProfileScheduleDay, to: 1...31)
        defaultProfileScheduleIntervalMinutes = clamped(defaultProfileScheduleIntervalMinutes, to: 1...10_080)
        defaultProfileUploadLimitKiB = clamped(defaultProfileUploadLimitKiB, to: 0...1_048_576)
        defaultProfileDownloadLimitKiB = clamped(defaultProfileDownloadLimitKiB, to: 0...1_048_576)
        defaultProfileKeepHourly = clamped(defaultProfileKeepHourly, to: 0...168)
        defaultProfileKeepDaily = clamped(defaultProfileKeepDaily, to: 0...365)
        defaultProfileKeepWeekly = clamped(defaultProfileKeepWeekly, to: 0...260)
        defaultProfileKeepMonthly = clamped(defaultProfileKeepMonthly, to: 0...120)
        defaultProfileKeepYearly = clamped(defaultProfileKeepYearly, to: 0...50)
        defaultProfileMaintenanceIntervalDays = clamped(defaultProfileMaintenanceIntervalDays, to: 1...90)
        defaultProfileMaintenanceHour = clamped(defaultProfileMaintenanceHour, to: 0...23)
        defaultProfileMaintenanceMinute = clamped(defaultProfileMaintenanceMinute, to: 0...59)
    }

    private func resetHealthMonitoringDefaults() {
        backupFreshnessWarningHours = BackupFreshnessWarningThreshold.threeDays.rawValue
        destinationFreeSpaceWarningGiB = DestinationFreeSpaceWarningThreshold.fiftyGiB.rawValue
        destinationVerificationWarningHours = DestinationVerificationWarningThreshold.thirtyDays.rawValue
    }

    private func resetBackupDefaults() {
        defaultProfileScheduleEnabled = true
        defaultProfileScheduleKindRawValue = DefaultBackupScheduleKind.daily.rawValue
        defaultProfileScheduleHour = 20
        defaultProfileScheduleMinute = 0
        defaultProfileScheduleWeekday = 2
        defaultProfileScheduleDay = 1
        defaultProfileScheduleIntervalMinutes = 120
        defaultProfileCatchUpMissedRuns = true
        defaultProfileRunOnBattery = true
        defaultProfileRunInLowPowerMode = false
        defaultProfilePruneAfterForget = true
        defaultProfileCheckAfterPrune = true
        defaultProfileUploadLimitKiB = 0
        defaultProfileDownloadLimitKiB = 0
        defaultProfileKeepHourly = 24
        defaultProfileKeepDaily = 30
        defaultProfileKeepWeekly = 12
        defaultProfileKeepMonthly = 12
        defaultProfileKeepYearly = 0
        defaultProfileMaintenanceEnabled = true
        defaultProfileMaintenanceIntervalDays = 7
        defaultProfileMaintenanceHour = 2
        defaultProfileMaintenanceMinute = 0
    }

    private func resetRestoreDefaults() {
        previewsRestoresByDefault = true
        verifiesRestoresByDefault = true
        defaultRestoreConflictPolicyRawValue = RestoreConflictPolicy.ifChanged.rawValue
    }

    private func refreshNotificationAuthorization() {
        Task {
            notificationAuthorizationState = await DeltaUserNotifier.authorizationState()
        }
    }

    private func refreshSettingsStatus() {
        model.refreshSystemState(force: true)
        refreshNotificationAuthorization()
    }

    private func requestNotificationPermission() {
        Task {
            let state = await DeltaUserNotifier.requestAuthorization()
            notificationAuthorizationState = state
            if !state.canDeliver {
                sendsJobNotifications = false
                sendsSuccessfulBackupNotifications = false
                model.alertMessage = "Delta cannot send notifications until they are allowed in macOS Notifications settings."
            }
        }
    }

    private func sendTestNotification() {
        let settings = JobNotificationSettings(
            isEnabled: sendsJobNotifications,
            includesSuccessfulBackups: sendsSuccessfulBackupNotifications
        )
        guard let content = JobNotificationPolicy.testAlertContent(
            settings: settings,
            authorizationState: notificationAuthorizationState,
            identifier: UUID().uuidString
        ) else {
            if !sendsJobNotifications {
                model.alertMessage = "Turn on job alerts before sending a test notification."
            } else if !notificationAuthorizationState.canDeliver {
                model.alertMessage = "Delta cannot send notifications until they are allowed in macOS Notifications settings."
            }
            return
        }
        DeltaUserNotifier.deliver(content)
    }

    private func normalizedOptionalPositiveInteger(from text: String, maximum: Int) -> Int {
        let digits = text.filter(\.isNumber)
        guard let value = Int(digits), value > 0 else {
            return 0
        }
        return min(value, maximum)
    }

    private func clamped(_ value: Int, to range: ClosedRange<Int>) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }

    private func twoDigit(_ value: Int) -> String {
        String(format: "%02d", value)
    }

    private var backgroundBackupsBinding: Binding<Bool> {
        Binding(
            get: { model.launchAgentStatus == .enabled || model.launchAgentStatus == .requiresApproval },
            set: { enabled in
                if enabled {
                    model.registerAgent()
                } else {
                    model.unregisterAgent()
                }
            }
        )
    }

    private var appLoginItemBinding: Binding<Bool> {
        Binding(
            get: { model.appLoginItemStatus == .enabled || model.appLoginItemStatus == .requiresApproval },
            set: { enabled in
                if enabled {
                    model.registerAppLoginItem()
                } else {
                    model.unregisterAppLoginItem()
                }
            }
        )
    }
}

struct SettingsCard<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content

    init(
        title: String,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.headline)
            content
        }
        .padding(20)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color(nsColor: .separatorColor).opacity(0.45), lineWidth: 0.5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SettingsCapability: Identifiable {
    var id: String { title }
    var symbol: String
    var title: String
    var detail: String
}

struct SettingsCapabilityList: View {
    var items: [SettingsCapability]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(items) { item in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: item.symbol)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 18, height: 18)
                        .padding(.top, 1)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .font(.caption.weight(.semibold))
                        Text(item.detail)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DeltaTheme.badge.opacity(0.45))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

private let settingsControlRowControlWidth: CGFloat = 340
private let settingsCounterColumns = [
    GridItem(.flexible(), spacing: 12, alignment: .leading),
    GridItem(.flexible(), spacing: 12, alignment: .leading),
    GridItem(.flexible(), spacing: 12, alignment: .leading)
]

struct SettingsControlRow<Control: View>: View {
    var title: String
    var detail: String
    @ViewBuilder var control: Control

    var body: some View {
        SettingsValueRow(
            title: title,
            detail: detail,
            systemImage: SettingsControlSymbol.symbol(for: title)
        ) {
            control
        }
    }
}

private struct SettingsRowDescription: View {
    var title: String
    var detail: String
    var systemImage: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 28)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .layoutPriority(1)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct SettingsValueRow<Control: View>: View {
    var title: String
    var detail: String
    var systemImage: String
    @ViewBuilder var control: Control

    var body: some View {
        HStack(spacing: 14) {
            SettingsRowDescription(title: title, detail: detail, systemImage: systemImage)
            control
                .fixedSize(horizontal: true, vertical: false)
        }
    }
}

private struct SettingsActionRow<Control: View>: View {
    var title: String
    var detail: String
    var systemImage: String
    @ViewBuilder var control: Control

    var body: some View {
        SettingsValueRow(title: title, detail: detail, systemImage: systemImage) {
            control
        }
    }
}

private struct SettingsStatusLabel: View {
    var isReady: Bool

    var body: some View {
        Label(isReady ? "Ready" : "Missing", systemImage: isReady ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
            .font(.callout.weight(.medium))
            .foregroundStyle(isReady ? .green : .orange)
            .fixedSize()
    }
}

private enum SettingsControlSymbol {
    static func symbol(for title: String) -> String {
        switch title {
        case "Allow scheduled backups": "clock.badge.checkmark"
        case "Pause automatic runs": "pause.circle"
        case "Keep Mac awake during backup work": "powerplug"
        case "Status menu": "menubar.rectangle"
        case "Start Delta at login": "power"
        case "Job alerts": "exclamationmark.bubble"
        case "Success summaries": "checkmark.bubble"
        case "Backup freshness": "clock.badge.exclamationmark"
        case "Destination checks": "externaldrive.badge.checkmark"
        case "Destination free space": "internaldrive"
        case "Schedule new profiles": "calendar.badge.plus"
        case "Default schedule": "calendar"
        case "Catch up missed runs": "arrow.clockwise"
        case "Run on battery": "battery.100percent"
        case "Run in Low Power Mode": "leaf"
        case "Free space after cleanup": "externaldrive.badge.minus"
        case "Verify after cleanup": "checkmark.shield"
        case "Default speed limits": "speedometer"
        case "Default retention": "archivebox"
        case "Automatic cleanup": "trash.slash"
        case "Cleanup cadence": "calendar.badge.clock"
        case "Preview first": "eye"
        case "Verify files": "checkmark.shield"
        case "Existing files": "doc.on.doc"
        case "Automatic checks", "Automatically check for updates": "arrow.triangle.2.circlepath"
        case "Check interval", "Check frequency": "calendar.badge.clock"
        case "Download in background", "Download updates automatically": "arrow.down.circle"
        case "History retention": "clock.arrow.circlepath"
        default: "slider.horizontal.3"
        }
    }
}

enum SettingsPermissionPresentation: Equatable {
    case ready
    case notRequested
    case notAllowed
    case needsAttention
    case notNeeded
    case checkAgain
    case quiet
    case temporary

    var title: String {
        switch self {
        case .ready: "Allowed"
        case .notRequested: "Not Requested"
        case .notAllowed: "Not Allowed"
        case .needsAttention: "Needs Attention"
        case .notNeeded: "Not Needed"
        case .checkAgain: "Check Again"
        case .quiet: "Quietly Allowed"
        case .temporary: "Temporarily Allowed"
        }
    }

    var systemImage: String {
        switch self {
        case .ready, .quiet, .temporary: "checkmark.circle.fill"
        case .notNeeded: "minus.circle.fill"
        case .notRequested, .checkAgain: "questionmark.circle.fill"
        case .notAllowed, .needsAttention: "exclamationmark.triangle.fill"
        }
    }

    var color: Color {
        switch self {
        case .ready: .green
        case .quiet, .temporary: .blue
        case .notNeeded, .notRequested, .checkAgain: .secondary
        case .notAllowed, .needsAttention: .orange
        }
    }
}

struct SettingsPermissionRow<Actions: View>: View {
    var title: String
    var detail: String
    var systemImage: String
    var status: SettingsPermissionPresentation
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(spacing: 14) {
            HStack(spacing: 12) {
                SettingsRowDescription(title: title, detail: detail, systemImage: systemImage)
                statusLabel
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(title), \(status.title)")
            .accessibilityHint(detail)
            actionGroup
        }
    }

    private var statusLabel: some View {
        Label(status.title, systemImage: status.systemImage)
            .font(.callout.weight(.medium))
            .foregroundStyle(status.color)
            .fixedSize()
    }

    private var actionGroup: some View {
        HStack(spacing: 8) {
            actions
        }
        .fixedSize(horizontal: true, vertical: false)
    }
}

struct SettingsPermissionNote: View {
    var title: String
    var detail: String
    var systemImage: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct SettingsDivider: View {
    var body: some View {
        Divider()
            .padding(.leading, 42)
    }
}

struct SettingsDescription: View {
    var text: String

    var body: some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SettingsNotice: View {
    var symbol: String
    var title: String
    var text: String
    var color: Color

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 22, height: 22)
                .foregroundStyle(color)
                .background(color.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 6))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.caption.weight(.semibold))
                Text(text)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DeltaTheme.badge.opacity(0.55))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

struct SettingsDisclosure<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var title: String
    var symbol: String
    @Binding var isExpanded: Bool
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                if reduceMotion {
                    isExpanded.toggle()
                } else {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        isExpanded.toggle()
                    }
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: symbol)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .background(DeltaTheme.badge.opacity(0.75))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .accessibilityHidden(true)

                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)

                    Spacer(minLength: 12)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: isExpanded)
                        .accessibilityHidden(true)
                }
                .padding(.vertical, 9)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DeltaTheme.badge.opacity(0.55))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")

            if isExpanded {
                VStack(alignment: .leading, spacing: 10) {
                    content
                }
                .padding(.leading, 2)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
