import DeltaCore
import SwiftUI

struct DestinationEditorView: View {
    private enum TimeMachineCreationMode: String, CaseIterable, Identifiable {
        case newDisk
        case reconnect

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .newDisk: "New Disk"
            case .reconnect: "Existing Disk"
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var model: DeltaAppModel
    private let existingDestination: BackupRepository?
    @State private var name = "Primary Destination"
    @State private var format: BackupFormat = .delta
    @State private var kind: RepositoryBackendKind = .local
    @State private var primary = ""
    @State private var secondary = ""
    @State private var tertiary = ""
    @State private var quaternary = ""
    @State private var sftpIdentityFilePath = ""
    @State private var storageMode: SecretStorageMode = .appManagedKeychain
    @State private var passphrase = ""
    @State private var passphraseConfirmation = ""
    @State private var credentialValues: [String: String] = [:]
    @State private var timeMachineVolumeName = "Delta Time Machine"
    @State private var timeMachineCapacityGiB = "1024"
    @State private var timeMachineCacheMiB = "1024"
    @State private var timeMachineCreationMode: TimeMachineCreationMode = .newDisk
    @State private var timeMachineRecoveryPassword = ""
    @State private var isSubmitting = false
    @State private var submissionError: String?

    init(destination: BackupRepository? = nil) {
        existingDestination = destination
        let backendState = Self.editorState(for: destination?.backend ?? .local(path: ""))
        _name = State(initialValue: destination?.name ?? "Primary Destination")
        _format = State(initialValue: destination?.format ?? .delta)
        _kind = State(initialValue: backendState.kind)
        _primary = State(initialValue: backendState.primary)
        _secondary = State(initialValue: backendState.secondary)
        _tertiary = State(initialValue: backendState.tertiary)
        _quaternary = State(initialValue: backendState.quaternary)
        _sftpIdentityFilePath = State(initialValue: backendState.sftpIdentityFilePath)
        _storageMode = State(initialValue: destination?.secretStorageMode ?? .appManagedKeychain)
        let timeMachineSettings = destination?.timeMachineSettings
        _timeMachineVolumeName = State(initialValue: timeMachineSettings?.volumeName ?? "Delta Time Machine")
        _timeMachineCapacityGiB = State(
            initialValue: String((timeMachineSettings?.imageCapacityBytes ?? TimeMachineRepositorySettings.defaultImageCapacityBytes) / 1_073_741_824)
        )
        _timeMachineCacheMiB = State(
            initialValue: String((timeMachineSettings?.cacheLimitBytes ?? TimeMachineRepositorySettings.defaultCacheLimitBytes) / 1_048_576)
        )
        _credentialValues = State(initialValue: Dictionary(uniqueKeysWithValues: ResticBackendCredentialTemplates.fields(for: backendState.kind).map { ($0.environmentKey, "") }))
    }

    var body: some View {
        SheetScaffold(title: sheetTitle, subtitle: sheetSubtitle) {
            SheetFormSection(
                title: "Location",
                subtitle: "Choose the drive, server, or cloud location that stores encrypted backup data.",
                symbol: "externaldrive"
            ) {
                FieldRow(title: "Name") {
                    TextField("Destination name", text: $name)
                        .textFieldStyle(.roundedBorder)
                }

                FieldRow(title: "Format") {
                    Picker("Format", selection: $format) {
                        ForEach(BackupFormat.allCases, id: \.self) { format in
                            Text(format.displayName).tag(format)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: ModalMetrics.primaryControlWidth, alignment: .leading)
                    .disabled(existingDestination != nil)
                }

                FieldRow(title: "") {
                    Text(format.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: ModalMetrics.primaryControlWidth, alignment: .leading)
                }

                if format == .timeMachine, existingDestination == nil {
                    FieldRow(title: "Set up") {
                        Picker("Set up", selection: $timeMachineCreationMode) {
                            ForEach(TimeMachineCreationMode.allCases) { mode in
                                Text(mode.displayName).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: ModalMetrics.primaryControlWidth, alignment: .leading)
                    }
                }

                FieldRow(title: "Type") {
                    Picker("Type", selection: $kind) {
                        ForEach(availableBackendKinds, id: \.self) { kind in
                            Text(kind.displayName).tag(kind)
                        }
                    }
                    .labelsHidden()
                    .frame(width: ModalMetrics.primaryControlWidth, alignment: .leading)
                }

                backendFields
                credentialFields
            }

            if format == .timeMachine {
                SheetFormSection(
                    title: "Time Machine Disk",
                    subtitle: isReconnectingTimeMachine
                        ? "Reconnect an existing Delta-managed Time Machine disk without replacing or reinitializing its remote data."
                        : "Delta presents this remote storage to macOS as a native encrypted Time Machine disk. Only a bounded working cache stays on this Mac.",
                    symbol: "clock.arrow.circlepath"
                ) {
                    if !isReconnectingTimeMachine {
                        FieldRow(title: "Disk name") {
                            TextField("Delta Time Machine", text: $timeMachineVolumeName)
                                .textFieldStyle(.roundedBorder)
                                .disabled(existingDestination != nil)
                        }
                        FieldRow(title: "Capacity") {
                            HStack(spacing: 8) {
                                TextField("1024", text: $timeMachineCapacityGiB)
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 110)
                                    .disabled(existingDestination != nil)
                                Text("GiB logical capacity")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        if existingDestination != nil {
                            FieldRow(title: "") {
                                Text("Disk name and logical capacity are fixed after creation.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .frame(width: ModalMetrics.primaryControlWidth, alignment: .leading)
                            }
                        }
                    }
                    FieldRow(title: "Local cache") {
                        HStack(spacing: 8) {
                            TextField("1024", text: $timeMachineCacheMiB)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 110)
                            Text("MiB maximum")
                                .foregroundStyle(.secondary)
                        }
                    }
                    FieldRow(title: "") {
                        Text("A performance window, not a backup-size limit. Delta streams verified bands as needed; backups of any supported size use this bounded cache plus at most one 64 MiB transfer-verification batch.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(width: ModalMetrics.primaryControlWidth, alignment: .leading)
                    }
                    FieldRow(title: "") {
                        SettingsNotice(
                            symbol: isReconnectingTimeMachine ? "arrow.triangle.2.circlepath" : "externaldrive.badge.icloud",
                            title: isReconnectingTimeMachine ? "Authenticated recovery" : "Remote-first storage",
                            text: isReconnectingTimeMachine
                                ? "Delta reads the remote recovery record, authenticates it with the disk password, and verifies the latest signed generation before saving any local configuration. The disk name and capacity come from that authenticated record."
                                : "Delta never stages the complete sparsebundle locally. Writes enter the bounded cache; a Time Machine sync succeeds only after the authenticated remote generation is durable.",
                            color: .blue
                        )
                    }
                }
            }

            SheetFormSection(
                title: "Encryption",
                subtitle: encryptionSubtitle,
                symbol: "lock.shield"
            ) {
                if isReconnectingTimeMachine {
                    FieldRow(title: "Recovery key") {
                        SecureField("Original password or recovery key", text: $timeMachineRecoveryPassword)
                            .textFieldStyle(.roundedBorder)
                    }
                    FieldRow(title: "") {
                        Text("Leave this blank to use an app-managed recovery key already saved on this Mac.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(width: ModalMetrics.primaryControlWidth, alignment: .leading)
                    }
                } else if existingDestination == nil {
                    FieldRow(title: "Password") {
                        Picker("Password", selection: $storageMode) {
                            ForEach(SecretStorageMode.allCases, id: \.self) { mode in
                                Text(mode.displayName).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: ModalMetrics.primaryControlWidth, alignment: .leading)
                    }

                    if storageMode == .userManagedPassphrase {
                        FieldRow(title: "Passphrase") {
                            SecureField("Encryption passphrase", text: $passphrase)
                                .textFieldStyle(.roundedBorder)
                        }
                        FieldRow(title: "Confirm") {
                            SecureField("Confirm encryption passphrase", text: $passphraseConfirmation)
                                .textFieldStyle(.roundedBorder)
                        }
                        if !passphraseConfirmation.isEmpty && passphrase != passphraseConfirmation {
                            FieldRow(title: "") {
                                InlineWarning(
                                    symbol: "exclamationmark.triangle",
                                    title: "Passphrases do not match.",
                                    message: "This password is required to restore encrypted backup data."
                                )
                                .frame(width: ModalMetrics.primaryControlWidth, alignment: .leading)
                            }
                        }
                    }
                } else if let existingDestination {
                    FieldRow(title: "Password") {
                        Text(existingDestination.secretStorageMode.displayName)
                            .foregroundStyle(.secondary)
                    }
                    FieldRow(title: "") {
                        Text(existingEncryptionDetail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            SheetActions {
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(actionTitle) {
                    if isReconnectingTimeMachine {
                        isSubmitting = true
                        Task {
                            let success = await model.reconnectTimeMachineRepository(
                                name: name,
                                backend: backend,
                                cacheLimitBytes: parsedTimeMachineCacheBytes ?? 0,
                                recoveryPassword: timeMachineRecoveryPassword,
                                backendCredentials: sanitizedCredentialValues
                            )
                            isSubmitting = false
                            if success {
                                dismiss()
                            } else {
                                captureSubmissionError()
                            }
                        }
                    } else {
                        if saveDestination() {
                            dismiss()
                        } else {
                            captureSubmissionError()
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(
                    !canCreate
                        || !model.isPersistentStoreAvailable
                        || isSubmitting
                        || model.isWorking
                )
                .keyboardShortcut(.defaultAction)
            }
        }
        .frame(width: ModalMetrics.sheetWidth, height: preferredSheetHeight)
        .animation(.easeInOut(duration: 0.18), value: preferredSheetHeight)
        .onChange(of: kind) { _, newKind in
            let fields = ResticBackendCredentialTemplates.fields(for: newKind)
            credentialValues = Dictionary(uniqueKeysWithValues: fields.map { ($0.environmentKey, credentialValues[$0.environmentKey] ?? "") })
        }
        .onChange(of: format) { _, newFormat in
            if newFormat == .timeMachine, !kind.supportsTimeMachineObjectStorage {
                kind = .local
            }
            if newFormat != .timeMachine {
                timeMachineCreationMode = .newDisk
            }
        }
        .alert(submissionErrorTitle, isPresented: submissionErrorBinding) {
            Button("OK") {
                submissionError = nil
            }
        } message: {
            Text(submissionError ?? "The destination could not be saved.")
        }
    }

    private var sheetTitle: String {
        existingDestination == nil ? "New Destination" : "Edit Destination"
    }

    private var sheetSubtitle: String {
        if format == .timeMachine {
            return existingDestination == nil
                ? "Choose where the encrypted Time Machine disk is stored."
                : "Update this Time Machine disk's remote connection and bounded local cache."
        }
        return existingDestination == nil
            ? "Choose where encrypted restore points are stored."
            : "Update where encrypted restore points are stored."
    }

    private var encryptionSubtitle: String {
        if isReconnectingTimeMachine {
            return "Use the original disk password or an exported recovery key."
        }
        if format == .timeMachine, existingDestination != nil {
            return "This encrypted disk keeps its original password and recovery method."
        }
        if format == .timeMachine {
            return "Choose who manages the password for the encrypted Time Machine disk."
        }
        return "Every Delta destination is encrypted. Choose who manages the password needed for restore."
    }

    private var existingEncryptionDetail: String {
        if format == .timeMachine {
            return "The disk password cannot be changed from this editor. To reconnect its remote data, create a destination using Time Machine › Existing Disk and the original password or recovery key."
        }
        return "Use the destination actions menu to reconnect or change the encryption password."
    }

    private var preferredSheetHeight: CGFloat {
        let fieldHeight: CGFloat = 36
        let backendRows: Int
        switch kind {
        case .local, .rest, .custom:
            backendRows = 1
        case .backblazeB2, .azureBlob, .googleCloudStorage, .swiftObjectStorage, .rclone:
            backendRows = 2
        case .s3:
            backendRows = 4
        case .sftp:
            backendRows = 7
        }

        let credentialRows = ResticBackendCredentialTemplates.fields(for: kind).count
        let passphraseRows = existingDestination == nil && storageMode == .userManagedPassphrase ? 2 : 0
        let timeMachineRows = format == .timeMachine
            ? (isReconnectingTimeMachine ? 5 : 6)
            : 0
        let contentHeight = ModalMetrics.compactDestinationSheetHeight
            + CGFloat(max(backendRows - 1, 0) + credentialRows + passphraseRows + timeMachineRows) * fieldHeight
        return min(contentHeight, ModalMetrics.sheetHeight)
    }

    @ViewBuilder
    private var backendFields: some View {
        switch kind {
        case .local:
            FieldRow(title: "Folder") {
                HStack {
                    TextField("Destination folder", text: $primary)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 460)
                    Button {
                        if let path = model.chooseFolder().first {
                            primary = path
                        }
                    } label: {
                        Image(systemName: "folder")
                    }
                    .accessibilityLabel("Choose destination folder")
                    .help("Choose the folder that will store this destination.")
                }
            }
        case .sftp:
            FieldRow(title: "Host") { TextField("nas.local", text: $primary).textFieldStyle(.roundedBorder) }
            FieldRow(title: "Path") { TextField("/absolute/destination/path", text: $secondary).textFieldStyle(.roundedBorder) }
            FieldRow(title: "Username") { TextField("Optional", text: $tertiary).textFieldStyle(.roundedBorder) }
            FieldRow(title: "Port") { TextField("Optional", text: $quaternary).textFieldStyle(.roundedBorder) }
            FieldRow(title: "SSH key") {
                HStack(spacing: 8) {
                    TextField("Optional private key file", text: $sftpIdentityFilePath)
                        .textFieldStyle(.roundedBorder)
                    Button {
                        if let path = model.chooseFile().first {
                            sftpIdentityFilePath = path
                        }
                    } label: {
                        Image(systemName: "key")
                    }
                    .accessibilityLabel("Choose SSH private key")
                    .help("Choose an SSH private key file for non-interactive SFTP backups.")
                }
            }
            FieldRow(title: "") {
                SettingsNotice(
                    symbol: "key.horizontal",
                    title: "Scheduled SFTP requires non-interactive SSH",
                    text: "Delta runs SFTP with SSH batch mode so scheduled backups fail clearly instead of waiting for a password prompt. Use a key file, ssh-agent, or your SSH config.",
                    color: .blue
                )
            }
        case .rest:
            FieldRow(title: "URL") { TextField("https://backup.example.com/delta", text: $primary).textFieldStyle(.roundedBorder) }
        case .s3:
            FieldRow(title: "Bucket") { TextField("bucket", text: $primary).textFieldStyle(.roundedBorder) }
            FieldRow(title: "Path") { TextField("Optional", text: $secondary).textFieldStyle(.roundedBorder) }
            FieldRow(title: "Endpoint") { TextField("s3.us-east-1.amazonaws.com or https://server:port", text: $tertiary).textFieldStyle(.roundedBorder) }
            FieldRow(title: "Region") { TextField("Optional", text: $quaternary).textFieldStyle(.roundedBorder) }
        case .backblazeB2:
            FieldRow(title: "Bucket") { TextField("bucket", text: $primary).textFieldStyle(.roundedBorder) }
            FieldRow(title: "Path") { TextField("Optional", text: $secondary).textFieldStyle(.roundedBorder) }
        case .azureBlob:
            FieldRow(title: "Container") { TextField("container", text: $primary).textFieldStyle(.roundedBorder) }
            FieldRow(title: "Path") { TextField("Optional", text: $secondary).textFieldStyle(.roundedBorder) }
        case .googleCloudStorage:
            FieldRow(title: "Bucket") { TextField("bucket", text: $primary).textFieldStyle(.roundedBorder) }
            FieldRow(title: "Path") { TextField("Optional", text: $secondary).textFieldStyle(.roundedBorder) }
        case .swiftObjectStorage:
            FieldRow(title: "Container") { TextField("container", text: $primary).textFieldStyle(.roundedBorder) }
            FieldRow(title: "Path") { TextField("Optional", text: $secondary).textFieldStyle(.roundedBorder) }
        case .rclone:
            FieldRow(title: "Remote") { TextField("remote", text: $primary).textFieldStyle(.roundedBorder) }
            FieldRow(title: "Path") { TextField("path", text: $secondary).textFieldStyle(.roundedBorder) }
        case .custom:
            FieldRow(title: "Destination URL") { TextField("Backup destination URL", text: $primary).textFieldStyle(.roundedBorder) }
        }
    }

    @ViewBuilder
    private var credentialFields: some View {
        let fields = ResticBackendCredentialTemplates.fields(for: kind)
        if !fields.isEmpty {
            Divider()
            ForEach(fields) { field in
                FieldRow(title: field.title) {
                    if field.isSecret {
                        SecureField(field.placeholder.isEmpty ? field.title : field.placeholder, text: credentialBinding(for: field.environmentKey))
                            .textFieldStyle(.roundedBorder)
                    } else {
                        TextField(field.placeholder.isEmpty ? field.title : field.placeholder, text: credentialBinding(for: field.environmentKey))
                            .textFieldStyle(.roundedBorder)
                    }
                }
            }
        }
    }

    private var backend: RepositoryBackend {
        switch kind {
        case .local: .local(path: primary)
        case .sftp: .sftp(
            host: primary,
            path: secondary,
            username: tertiary.isEmpty ? nil : tertiary,
            port: parsedPort,
            identityFilePath: sftpIdentityFilePath.isEmpty ? nil : sftpIdentityFilePath
        )
        case .rest: .rest(url: primary)
        case .s3: .s3(endpoint: tertiary.isEmpty ? nil : tertiary, bucket: primary, path: secondary.isEmpty ? nil : secondary, region: quaternary.isEmpty ? nil : quaternary)
        case .backblazeB2: .backblazeB2(bucket: primary, path: secondary.isEmpty ? nil : secondary)
        case .azureBlob: .azureBlob(container: primary, path: secondary.isEmpty ? nil : secondary)
        case .googleCloudStorage: .googleCloudStorage(bucket: primary, path: secondary.isEmpty ? nil : secondary)
        case .swiftObjectStorage: .swiftObjectStorage(container: primary, path: secondary.isEmpty ? nil : secondary)
        case .rclone: .rclone(remote: primary, path: secondary)
        case .custom: .custom(repository: primary)
        }
    }

    private var sanitizedCredentialValues: [String: String] {
        credentialValues.filter { !$0.key.isEmpty && !$0.value.isEmpty }
    }

    private var availableBackendKinds: [RepositoryBackendKind] {
        RepositoryBackendKind.allCases.filter {
            format == .delta || $0.supportsTimeMachineObjectStorage
        }
    }

    private var timeMachineSettings: TimeMachineRepositorySettings? {
        guard format == .timeMachine, !isReconnectingTimeMachine else { return nil }
        let gib: Int64 = 1_073_741_824
        let mib: Int64 = 1_048_576
        guard
            let capacity = Int64(timeMachineCapacityGiB),
            let cache = Int64(timeMachineCacheMiB),
            capacity > 0,
            cache > 0,
            capacity <= Int64.max / gib,
            cache <= Int64.max / mib
        else {
            return nil
        }
        let existing = existingDestination?.timeMachineSettings
        return TimeMachineRepositorySettings(
            storeID: existing?.storeID ?? UUID(),
            volumeName: timeMachineVolumeName,
            imageCapacityBytes: capacity * gib,
            cacheLimitBytes: cache * mib,
            manifestKeychainAccount: existing?.manifestKeychainAccount
        )
    }

    private var canCreate: Bool {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        guard !primary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        if format == .timeMachine {
            guard kind.supportsTimeMachineObjectStorage else { return false }
            if isReconnectingTimeMachine {
                guard parsedTimeMachineCacheBytes != nil else { return false }
            } else {
                guard timeMachineSettings != nil else { return false }
            }
        }
        if kind == .sftp && secondary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return false
        }
        if kind == .s3 && tertiary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return false
        }
        if kind == .sftp && !quaternary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            guard let parsedPort, (1...65_535).contains(parsedPort) else { return false }
        }
        if existingDestination == nil && storageMode == .userManagedPassphrase {
            guard !passphrase.isEmpty, passphrase == passphraseConfirmation else { return false }
        }
        return true
    }

    private var parsedPort: Int? {
        let value = quaternary.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        return Int(value)
    }

    private var isReconnectingTimeMachine: Bool {
        existingDestination == nil
            && format == .timeMachine
            && timeMachineCreationMode == .reconnect
    }

    private var parsedTimeMachineCacheBytes: Int64? {
        let mib: Int64 = 1_048_576
        guard
            let cache = Int64(timeMachineCacheMiB),
            cache > 0,
            cache <= Int64.max / mib
        else {
            return nil
        }
        return cache * mib
    }

    private var actionTitle: String {
        if isSubmitting { return "Reconnecting…" }
        if isReconnectingTimeMachine { return "Reconnect" }
        return existingDestination == nil ? "Create" : "Save"
    }

    private var submissionErrorTitle: String {
        if isReconnectingTimeMachine {
            return "Couldn’t Reconnect Time Machine Disk"
        }
        return existingDestination == nil
            ? "Couldn’t Create Destination"
            : "Couldn’t Save Destination"
    }

    private var submissionErrorBinding: Binding<Bool> {
        Binding(
            get: { submissionError != nil },
            set: { isPresented in
                if !isPresented {
                    submissionError = nil
                }
            }
        )
    }

    private func captureSubmissionError() {
        submissionError = model.alertMessage ?? "The destination could not be saved."
        model.alertMessage = nil
    }

    private func saveDestination() -> Bool {
        if let existingDestination {
            return model.saveRepository(
                existingDestination,
                name: name,
                backend: backend,
                timeMachineSettings: timeMachineSettings,
                backendCredentials: sanitizedCredentialValues
            )
        } else {
            return model.createRepository(
                name: name,
                backend: backend,
                format: format,
                timeMachineSettings: timeMachineSettings,
                storageMode: storageMode,
                passphrase: passphrase,
                backendCredentials: sanitizedCredentialValues
            )
        }
    }

    private func credentialBinding(for key: String) -> Binding<String> {
        Binding(
            get: { credentialValues[key, default: ""] },
            set: { credentialValues[key] = $0 }
        )
    }

    private static func editorState(for backend: RepositoryBackend) -> DestinationEditorState {
        switch backend {
        case let .local(path):
            DestinationEditorState(kind: .local, primary: path)
        case let .sftp(host, path, username, port, identityFilePath):
            DestinationEditorState(
                kind: .sftp,
                primary: host,
                secondary: path,
                tertiary: username ?? "",
                quaternary: port.map(String.init) ?? "",
                sftpIdentityFilePath: identityFilePath ?? ""
            )
        case let .rest(url):
            DestinationEditorState(kind: .rest, primary: url)
        case let .s3(endpoint, bucket, path, region):
            DestinationEditorState(kind: .s3, primary: bucket, secondary: path ?? "", tertiary: endpoint ?? "", quaternary: region ?? "")
        case let .backblazeB2(bucket, path):
            DestinationEditorState(kind: .backblazeB2, primary: bucket, secondary: path ?? "")
        case let .azureBlob(container, path):
            DestinationEditorState(kind: .azureBlob, primary: container, secondary: path ?? "")
        case let .googleCloudStorage(bucket, path):
            DestinationEditorState(kind: .googleCloudStorage, primary: bucket, secondary: path ?? "")
        case let .swiftObjectStorage(container, path):
            DestinationEditorState(kind: .swiftObjectStorage, primary: container, secondary: path ?? "")
        case let .rclone(remote, path):
            DestinationEditorState(kind: .rclone, primary: remote, secondary: path)
        case let .custom(repository):
            DestinationEditorState(kind: .custom, primary: repository)
        }
    }

    private struct DestinationEditorState {
        var kind: RepositoryBackendKind
        var primary = ""
        var secondary = ""
        var tertiary = ""
        var quaternary = ""
        var sftpIdentityFilePath = ""
    }
}
