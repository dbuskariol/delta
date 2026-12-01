import DeltaCore
import SwiftUI

struct DestinationsView: View {
    @EnvironmentObject private var model: DeltaAppModel
    @Binding var isPresentingDestinationSheet: Bool

    var body: some View {
        PageScaffold(
            title: "Destinations",
            subtitle: "Where encrypted backups are stored",
            actions: {
                if !model.repositories.isEmpty {
                    Button {
                        isPresentingDestinationSheet = true
                    } label: {
                        Label("New destination", systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!model.isPersistentStoreAvailable)
                }
            }
        ) {
            if model.repositories.isEmpty {
                EmptyStateView(
                    symbol: "shippingbox",
                    title: "No destinations",
                    message: "Add a drive, NAS path, or cloud location to store encrypted restore points.",
                    actionTitle: "New Destination",
                    action: { isPresentingDestinationSheet = true }
                )
            } else {
                VStack(spacing: 10) {
                    ForEach(model.repositories) { destination in
                        DestinationRow(destination: destination)
                    }
                }
            }
        }
        .sheet(isPresented: $isPresentingDestinationSheet) {
            DestinationEditorView()
                .environmentObject(model)
        }
        .confirmationDialog(
            "Could Not Remove Automatically",
            isPresented: Binding(
                get: { model.pendingForceRemovalDestination != nil },
                set: { isPresented in
                    if !isPresented {
                        model.pendingForceRemovalDestination = nil
                    }
                }
            ),
            presenting: model.pendingForceRemovalDestination
        ) { request in
            Button("Remove from Delta Anyway", role: .destructive) {
                model.pendingForceRemovalDestination = nil
                model.deleteRepository(request.repository, forceLocalRemoval: true)
            }
            Button("Open Time Machine Settings") {
                model.pendingForceRemovalDestination = nil
                model.openTimeMachineSettings()
            }
            Button("Cancel", role: .cancel) {
                model.pendingForceRemovalDestination = nil
            }
        } message: { request in
            Text(
                "\(request.reason)\n\nYou can still remove \"\(request.repository.name)\" from Delta. Remote backup data is not deleted. If this disk still appears in Finder or macOS Time Machine Settings, eject or remove it there."
            )
        }
    }
}


struct DestinationRow: View {
    @EnvironmentObject private var model: DeltaAppModel
    @EnvironmentObject private var softwareUpdateController: SoftwareUpdateController
    var destination: BackupRepository
    @State private var isPresentingEditor = false
    @State private var passwordSheetMode: DestinationPasswordSheetMode?
    @State private var isConfirmingDelete = false
    @State private var isPresentingRecoveryKey = false

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 14) {
                    StatusIcon(
                        symbol: destination.format == .timeMachine
                            ? "clock.arrow.circlepath"
                            : (destination.backend.kind == .local ? "externaldrive" : "network"),
                        color: destination.format == .timeMachine
                            ? timeMachineStatusColor
                            : (destination.lastVerifiedAt == nil ? .secondary : .teal)
                    )
                    VStack(alignment: .leading, spacing: 5) {
                        Text(destination.name)
                            .font(.headline)
                            .lineLimit(1)
                        Text(backendSummary)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .truncationMode(.middle)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 8) {
                        if destination.format == .timeMachine {
                            switch timeMachinePresentation.primaryAction {
                            case .backUpNow:
                                Button {
                                    model.startTimeMachineBackup(destination)
                                } label: {
                                    Label("Back Up Now", systemImage: "arrow.clockwise")
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                                .disabled(
                                    model.isWorking
                                        || !model.isPersistentStoreAvailable
                                )
                                .help("Ask macOS Time Machine to start an automatic-style backup to this destination.")
                            case .connect:
                                Button {
                                    if let message = softwareUpdateController.timeMachineConnectionBlockMessage {
                                        model.alertMessage = message
                                        return
                                    }
                                    softwareUpdateController.reserveTimeMachineSystemTransition()
                                    model.connectTimeMachineDestination(destination)
                                } label: {
                                    Label(timeMachineConnectionActionTitle, systemImage: "externaldrive.connected.to.line.below")
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                                .disabled(model.isWorking || !model.isPersistentStoreAvailable)
                                .help("Present this encrypted remote disk to macOS Time Machine.")
                            case .repair:
                                Button {
                                    model.initializeRepository(destination)
                                } label: {
                                    Label("Repair Setup", systemImage: "wrench.and.screwdriver")
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                                .disabled(model.isWorking || !model.isPersistentStoreAvailable)
                                .help("Authenticate and repair this destination's remote Time Machine setup.")
                            case .checkRemoteStorage:
                                Button {
                                    model.checkRepository(destination)
                                } label: {
                                    Label("Check Again", systemImage: "checkmark.shield")
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                                .disabled(model.isWorking || !model.isPersistentStoreAvailable)
                                .help("Recheck the authenticated remote Time Machine history after restoring or reconnecting its storage.")
                            case .none:
                                if let lifecycle = model.timeMachineStatesByRepository[destination.id]?.lifecycle,
                                   lifecycle == .preparing || lifecycle == .disconnecting {
                                    ProgressView()
                                        .controlSize(.small)
                                        .accessibilityLabel(
                                            lifecycle == .disconnecting
                                                ? "Disconnecting \(destination.name)"
                                                : "Connecting \(destination.name)"
                                        )
                                }
                            }
                            if timeMachineIsMounted {
                                Button {
                                    softwareUpdateController.reserveTimeMachineSystemTransition()
                                    model.disconnectTimeMachineDestination(destination)
                                } label: {
                                    Image(systemName: "eject")
                                        .frame(width: 18, height: 18)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .disabled(model.isWorking || !model.isPersistentStoreAvailable)
                                .accessibilityLabel("Disconnect \(destination.name)")
                                .help("Finish pending writes and safely disconnect this Time Machine disk.")
                            }
                        } else {
                            Button {
                                model.checkRepository(destination)
                            } label: {
                                Label("Check", systemImage: "checkmark.shield")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(model.isWorking || !model.isPersistentStoreAvailable)
                            .help("Verify this destination and a sample of stored backup data.")
                        }

                        Menu {
                            Button {
                                isPresentingEditor = true
                            } label: {
                                Label("Edit Destination", systemImage: "pencil")
                            }
                            .disabled(timeMachineBlocksConfigurationChanges)
                            if destination.format == .delta {
                                Button {
                                    passwordSheetMode = .rotate
                                } label: {
                                    Label("Change Encryption Password", systemImage: "key.horizontal")
                                }
                                Button {
                                    passwordSheetMode = .reconnect
                                } label: {
                                    Label("Reconnect with Original Password", systemImage: "link.badge.plus")
                                }
                                Button {
                                    model.refreshSnapshots(repository: destination)
                                } label: {
                                    Label("Refresh Restore Points", systemImage: "arrow.clockwise")
                                }
                            } else {
                                Button {
                                    model.openTimeMachine()
                                } label: {
                                    Label("Browse Time Machine Backups", systemImage: "clock.arrow.circlepath")
                                }
                                .disabled(!timeMachineIsMounted)
                                Button {
                                    model.openTimeMachineSettings()
                                } label: {
                                    Label("Time Machine Settings", systemImage: "gear")
                                }
                                Button {
                                    model.checkRepository(destination)
                                } label: {
                                    Label("Check Remote Storage", systemImage: "checkmark.shield")
                                }
                                .disabled(timeMachineBlocksConfigurationChanges)
                                if destination.secretStorageMode == .appManagedKeychain {
                                    Button {
                                        isPresentingRecoveryKey = true
                                    } label: {
                                        Label("Show Recovery Key", systemImage: "key.viewfinder")
                                    }
                                }
                            }
                            Button {
                                model.initializeRepository(destination)
                            } label: {
                                Label("Repair Destination Setup", systemImage: "wrench.and.screwdriver")
                            }
                            .disabled(timeMachineBlocksConfigurationChanges)
                            if destination.format == .timeMachine, timeMachineBlocksConfigurationChanges {
                                Text(timeMachineIsMounted
                                    ? "Disconnect to edit, repair, or verify remote storage."
                                    : "Wait for the current connection operation to finish.")
                            }
                            Divider()
                            Button(role: .destructive) {
                                isConfirmingDelete = true
                            } label: {
                                Label("Remove Destination", systemImage: "trash")
                            }
                            .disabled(timeMachineRemovalIsUnavailable)
                        } label: {
                            Image(systemName: "ellipsis")
                                .frame(width: 18, height: 18)
                        }
                        .menuStyle(.button)
                        .controlSize(.small)
                        .disabled(model.isWorking || !model.isPersistentStoreAvailable)
                        .accessibilityLabel("More actions for \(destination.name)")
                        .help("More destination actions")
                    }
                }

                Divider()

                LazyVGrid(columns: rowFactColumns, alignment: .leading, spacing: 12) {
                    RowFact(symbol: "shippingbox", title: "Format", value: destination.format.displayName)
                    RowFact(
                        symbol: destination.format == .timeMachine ? "externaldrive.connected.to.line.below" : "clock.arrow.circlepath",
                        title: destination.format == .timeMachine ? "Time Machine" : "Restore Points",
                        value: destination.format == .timeMachine ? timeMachineStatus : "\(restorePointCount)"
                    )
                    if destination.format == .timeMachine {
                        RowFact(symbol: "calendar", title: "Schedule", value: "Managed by macOS")
                    }
                    RowFact(symbol: "checkmark.seal", title: "Last Verified", value: verificationSummary)
                }
                if let timeMachineError {
                    InlineWarning(
                        symbol: timeMachinePresentation.warningSymbol ?? "exclamationmark.triangle",
                        title: timeMachineWarningTitle,
                        message: timeMachineError
                    )
                }
            }
        }
        .sheet(isPresented: $isPresentingEditor) {
            DestinationEditorView(destination: destination)
                .environmentObject(model)
        }
        .sheet(item: $passwordSheetMode) { mode in
            DestinationPasswordView(destination: destination, mode: mode)
                .environmentObject(model)
        }
        .sheet(isPresented: $isPresentingRecoveryKey) {
            TimeMachineRecoveryKeyView(destination: destination)
                .environmentObject(model)
        }
        .confirmationDialog("Remove Destination?", isPresented: $isConfirmingDelete) {
            Button("Remove", role: .destructive) {
                model.deleteRepository(destination)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(destinationRemovalMessage)
        }
    }

    private var verificationSummary: String {
        guard let lastVerifiedAt = destination.lastVerifiedAt else {
            return "Never"
        }
        return lastVerifiedAt.formatted(date: .abbreviated, time: .shortened)
    }

    private var restorePointCount: Int {
        model.snapshotsByRepository[destination.id]?.count ?? 0
    }

    private var timeMachineStatus: String {
        timeMachinePresentation.status
    }

    private var timeMachineIsMounted: Bool {
        timeMachinePresentation.isMounted
    }

    private var timeMachineBlocksConfigurationChanges: Bool {
        destination.format == .timeMachine
            && model.timeMachineStatesByRepository[destination.id]?.blocksConfigurationChanges == true
    }

    private var timeMachineRemovalMode: TimeMachineDestinationDeletionMode {
        guard destination.format == .timeMachine else { return .removeLocalOnly }
        return TimeMachineDestinationDeletionPolicy.mode(
            for: model.timeMachineStatesByRepository[destination.id]
        )
    }

    private var timeMachineRemovalIsUnavailable: Bool {
        timeMachineRemovalMode == .busyTransition
    }

    private var timeMachineError: String? {
        guard destination.format == .timeMachine else { return nil }
        return timeMachinePresentation.warningMessage
    }

    private var timeMachinePresentation: TimeMachineDestinationPresentation {
        TimeMachineDestinationPresentation.make(
            state: model.timeMachineStatesByRepository[destination.id]
        )
    }

    private var timeMachineWarningTitle: String {
        timeMachinePresentation.warningTitle ?? "Time Machine disk is unavailable"
    }

    private var timeMachineConnectionActionTitle: String {
        switch model.timeMachineStatesByRepository[destination.id]?.lastFailureContext {
        case .systemConnection, .storageService:
            "Try Again"
        default:
            "Connect"
        }
    }

    private var timeMachineStatusColor: Color {
        guard let state = model.timeMachineStatesByRepository[destination.id] else {
            return .orange
        }
        if timeMachinePresentation.warningMessage != nil {
            return .orange
        }
        switch state.lifecycle {
        case .mounted, .ready:
            return .teal
        case .preparing, .disconnecting:
            return .blue
        case .waitingForPermissions, .needsRepair, .failed:
            return .orange
        case .disconnected:
            return .secondary
        }
    }

    private var destinationRemovalMessage: String {
        guard destination.format == .timeMachine else {
            return "This removes the destination from Delta, deletes cached restore point metadata, and removes Delta's saved password. Backup data at the destination is not deleted; keep the original encryption password if you may reconnect it later."
        }
        let systemRemoval: String
        switch timeMachineRemovalMode {
        case .removeVerifiedSystemAndLocal:
            systemRemoval = "Delta will remove this verified disk from macOS Time Machine and safely detach it. "
        case .removeLocalWithUnverifiedSystemDestination:
            systemRemoval = "This Time Machine disk is not currently connected, so Delta cannot automatically remove its saved entry from macOS Time Machine; remove it in macOS Time Machine Settings if it still appears there. "
        case .removeLocalOnly, .busyTransition:
            systemRemoval = ""
        }
        if destination.secretStorageMode == .appManagedKeychain {
            return "\(systemRemoval)Removing this destination deletes Delta's local configuration and bounded cache, but not remote backup data. The encrypted-disk recovery key remains in this Mac's Keychain so the remote disk can be reconnected later; provider credentials must be entered again."
        }
        return "\(systemRemoval)Removing this destination deletes Delta's local configuration, bounded cache, and saved credentials, but not remote backup data. Keep the original encryption password to reconnect the remote disk later."
    }

    private var backendSummary: String {
        switch destination.backend {
        case let .local(path):
            return path
        case let .sftp(host, path, username, port, identityFilePath):
            let user = username.map { "\($0)@" } ?? ""
            let portPart = port.map { ":\($0)" } ?? ""
            let keyPart = identityFilePath == nil ? "" : " - key"
            return "\(user)\(host)\(portPart):\(path)\(keyPart)"
        case let .rest(url):
            return url
        case let .s3(endpoint, bucket, path, _):
            return [endpoint, bucket, path].compactMap { $0 }.joined(separator: " / ")
        case let .backblazeB2(bucket, path),
             let .azureBlob(bucket, path),
             let .googleCloudStorage(bucket, path),
             let .swiftObjectStorage(bucket, path):
            return [bucket, path].compactMap { $0 }.joined(separator: " / ")
        case let .rclone(remote, path):
            return "\(remote):\(path)"
        case let .custom(repository):
            return repository
        }
    }
}

struct TimeMachineRecoveryKeyView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var model: DeltaAppModel
    let destination: BackupRepository
    @State private var recoveryKey: String?
    @State private var errorMessage: String?
    @State private var isLoading = false
    @State private var copied = false
    @State private var clipboardCleanupTask: Task<Void, Never>?
    @State private var clipboardChangeCount: Int?

    var body: some View {
        SheetScaffold(
            title: "Time Machine Recovery Key",
            subtitle: "Save this key somewhere secure if you need to reconnect the encrypted disk on another Mac."
        ) {
            SheetFormSection(
                title: destination.name,
                subtitle: "Anyone with this key and access to the remote destination can unlock its Time Machine disk.",
                symbol: "key.viewfinder"
            ) {
                FieldRow(title: "Recovery key") {
                    Group {
                        if let recoveryKey {
                            Text(recoveryKey)
                                .textSelection(.enabled)
                                .font(.system(.body, design: .monospaced))
                        } else if isLoading {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Text("Hidden")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: ModalMetrics.primaryControlWidth, alignment: .leading)
                    .accessibilityLabel("Time Machine recovery key")
                    .accessibilityValue(recoveryKey == nil ? "Hidden" : "Revealed")
                }
                if let errorMessage {
                    FieldRow(title: "") {
                        InlineWarning(
                            symbol: "exclamationmark.triangle",
                            title: "Recovery key unavailable",
                            message: errorMessage
                        )
                    }
                }
                FieldRow(title: "") {
                    Text("When copied, Delta clears the clipboard after one minute unless you copy something else first.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: ModalMetrics.primaryControlWidth, alignment: .leading)
                }
            }

            SheetActions {
                Button("Done") { dismiss() }
                if let recoveryKey {
                    Button(copied ? "Copied" : "Copy Recovery Key") {
                        copy(recoveryKey)
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Button("Reveal Recovery Key") {
                        reveal()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isLoading)
                }
            }
        }
        .frame(width: ModalMetrics.sheetWidth, height: ModalMetrics.compactDestinationSheetHeight)
        .onDisappear {
            clipboardCleanupTask?.cancel()
            if let clipboardChangeCount,
               NSPasteboard.general.changeCount == clipboardChangeCount {
                NSPasteboard.general.clearContents()
            }
        }
    }

    private func reveal() {
        isLoading = true
        errorMessage = nil
        Task {
            do {
                recoveryKey = try await model.timeMachineRecoveryKey(for: destination)
            } catch {
                errorMessage = SensitiveLogRedactor.redact(error.localizedDescription)
            }
            isLoading = false
        }
    }

    private func copy(_ value: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        guard pasteboard.setString(value, forType: .string) else { return }
        copied = true
        let protectedChangeCount = pasteboard.changeCount
        clipboardChangeCount = protectedChangeCount
        clipboardCleanupTask?.cancel()
        clipboardCleanupTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(60))
            guard !Task.isCancelled else { return }
            if NSPasteboard.general.changeCount == protectedChangeCount {
                NSPasteboard.general.clearContents()
            }
            clipboardChangeCount = nil
            copied = false
        }
    }
}

enum DestinationPasswordSheetMode: String, Identifiable {
    case reconnect
    case rotate

    var id: String { rawValue }
}

struct DestinationPasswordView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var model: DeltaAppModel
    let destination: BackupRepository
    let mode: DestinationPasswordSheetMode
    @State private var password = ""
    @State private var confirmation = ""
    @State private var isSubmitting = false
    @State private var operationError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.title2.weight(.semibold))
                Text(subtitle)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 22)
            .padding(.top, 22)
            .padding(.bottom, 16)

            Divider()

            VStack(alignment: .leading, spacing: 16) {
                SheetFormSection(title: sectionTitle, subtitle: sectionSubtitle, symbol: symbol) {
                    FieldRow(title: fieldTitle) {
                        SecureField(fieldPlaceholder, text: $password)
                            .textFieldStyle(.roundedBorder)
                            .disabled(isSubmitting)
                    }
                    if mode == .rotate {
                        FieldRow(title: "Confirm") {
                            SecureField("Confirm new password", text: $confirmation)
                                .textFieldStyle(.roundedBorder)
                                .disabled(isSubmitting)
                        }
                        FieldRow(title: "") {
                            Text("Use at least 12 characters. Delta never puts passwords in process arguments, environment variables, logs, or temporary files.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                SettingsNotice(
                    symbol: mode == .rotate ? "checkmark.shield" : "lock.open",
                    title: noticeTitle,
                    text: noticeText,
                    color: .blue
                )

                if let operationError {
                    InlineWarning(
                        symbol: "exclamationmark.triangle.fill",
                        title: errorTitle,
                        message: operationError
                    )
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 18)

            Divider()

            HStack(spacing: 8) {
                Spacer()
                Button("Cancel") { dismiss() }
                    .disabled(isSubmitting)
                Button { submit() } label: {
                    HStack(spacing: 7) {
                        if isSubmitting {
                            ProgressView()
                                .controlSize(.small)
                        }
                        Text(isSubmitting ? progressActionTitle : actionTitle)
                    }
                    .frame(minWidth: 124)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canSubmit || isSubmitting || model.isWorking)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 16)
        }
        .frame(width: ModalMetrics.sheetWidth, height: sheetHeight)
        .background(DeltaTheme.background)
        .interactiveDismissDisabled(isSubmitting)
        .onChange(of: password) { _, _ in operationError = nil }
        .onChange(of: confirmation) { _, _ in operationError = nil }
    }

    private var title: String {
        mode == .rotate ? "Change Encryption Password" : "Reconnect Destination"
    }

    private var subtitle: String {
        mode == .rotate
            ? "Replace the password used to unlock \(destination.name)."
            : "Restore access without changing encrypted backup data."
    }

    private var sectionTitle: String {
        mode == .rotate ? "New Password" : "Original Password"
    }

    private var sectionSubtitle: String {
        mode == .rotate
            ? "Delta adds and verifies a new key before retiring the old key."
            : "Enter the password that currently unlocks the existing backup."
    }

    private var symbol: String {
        mode == .rotate ? "key.horizontal" : "link"
    }

    private var fieldTitle: String {
        mode == .rotate ? "New Password" : "Password"
    }

    private var fieldPlaceholder: String {
        mode == .rotate ? "New encryption password" : "Original encryption password"
    }

    private var noticeTitle: String {
        mode == .rotate ? "Transactional key rotation" : "Validation before saving"
    }

    private var noticeText: String {
        mode == .rotate
            ? "The current key remains valid until the new key works and Keychain has been updated. A failure cannot silently lock you out."
            : "Delta tests this password against the destination first. An incorrect value never replaces the saved password."
    }

    private var actionTitle: String {
        mode == .rotate ? "Change Password" : "Reconnect"
    }

    private var progressActionTitle: String {
        mode == .rotate ? "Changing..." : "Checking..."
    }

    private var errorTitle: String {
        mode == .rotate ? "Password could not be changed" : "Destination could not be reconnected"
    }

    private var sheetHeight: CGFloat {
        switch (mode, operationError == nil) {
        case (.reconnect, true): 390
        case (.reconnect, false): 480
        case (.rotate, true): 490
        case (.rotate, false): 580
        }
    }

    private var canSubmit: Bool {
        switch mode {
        case .reconnect:
            return !password.isEmpty
        case .rotate:
            return password.count >= 12 && password == confirmation
        }
    }

    private func submit() {
        guard canSubmit, !isSubmitting else { return }
        operationError = nil
        isSubmitting = true
        Task {
            do {
                let warning: String?
                switch mode {
                case .reconnect:
                    warning = try await model.reconnectRepositoryPassword(destination, originalPassword: password)
                case .rotate:
                    warning = try await model.rotateRepositoryPassword(destination, newPassword: password)
                }
                password = ""
                confirmation = ""
                isSubmitting = false
                dismiss()
                if let warning {
                    model.alertMessage = warning
                }
            } catch {
                isSubmitting = false
                operationError = error.localizedDescription
            }
        }
    }
}
