import DeltaCore
import SwiftUI

struct RestoreView: View {
    @EnvironmentObject private var model: DeltaAppModel
    var onAddDestination: () -> Void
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
    @State private var repositoryID: UUID?
    @State private var snapshotID = ""
    @State private var selectedRestorePaths: Set<String> = []
    @State private var browserPathStack: [String] = []
    @State private var expandedBrowserPaths: Set<String> = []
    @State private var destinationPath = ""
    @State private var restoreOriginalPaths = false
    @State private var conflictPolicy: RestoreConflictPolicy = .ifChanged
    @State private var dryRun = true
    @State private var verify = true
    @State private var preRestoreProfileID: UUID?
    @State private var acknowledgedInPlaceRestore = false
    @State private var appliedRestoreDefaults: RestoreDefaults?

    var body: some View {
        PageScaffold(
            title: "Restore",
            subtitle: "Browse an earlier backup and recover exactly what you need",
            actions: {
                if !timeMachineRepositories.isEmpty, !deltaRepositories.isEmpty {
                    Button {
                        model.openTimeMachine()
                    } label: {
                        Label("Open Time Machine", systemImage: "clock.arrow.circlepath")
                    }
                    .help("Browse and restore from connected Time Machine backups using macOS.")
                }
                if !deltaRepositories.isEmpty {
                    Button {
                        if let repository = selectedRepository {
                            model.refreshSnapshots(repository: repository)
                        }
                    } label: {
                        Label("Refresh Points", systemImage: "arrow.clockwise")
                    }
                    .disabled(selectedRepository == nil || model.isWorking)
                }
            }
        ) {
            if model.repositories.isEmpty {
                EmptyStateView(
                    symbol: "arrow.uturn.backward.circle",
                    title: "No destinations to restore from",
                    message: "Add a destination and create a restore point before recovering files.",
                    actionTitle: "Add Destination",
                    action: onAddDestination
                )
            } else if deltaRepositories.isEmpty {
                EmptyStateView(
                    symbol: "clock.arrow.circlepath",
                    title: "Restore with Time Machine",
                    message: "Time Machine owns browsing and recovery for these destinations. Connect the disk, then use the native Time Machine restore experience.",
                    actionTitle: "Open Time Machine",
                    action: { model.openTimeMachine() }
                )
            } else {
                restoreWorkflow
            }
        }
        .onAppear {
            applyRestoreDefaultsIfNeeded()
            repositoryID = repositoryID ?? model.repositories.first(where: { $0.format == .delta })?.id
            reconcileSelectedRestorePoint()
            refreshRestorePointsIfNeeded()
        }
        .onChange(of: repositoryID) { _, _ in
            snapshotID = ""
            resetBrowser()
            reconcileSelectedRestorePoint()
            refreshRestorePointsIfNeeded()
        }
        .onChange(of: restorePointIDs) { _, _ in
            reconcileSelectedRestorePoint()
        }
        .onChange(of: snapshotID) { _, _ in
            resetBrowser()
        }
        .onChange(of: restoreDefaults) { _, _ in
            applyRestoreDefaultsIfNeeded()
        }
    }

    private var deltaRepositories: [BackupRepository] {
        model.repositories.filter { $0.format == .delta }
    }

    private var timeMachineRepositories: [BackupRepository] {
        model.repositories.filter { $0.format == .timeMachine }
    }

    @ViewBuilder
    private var restoreWorkflow: some View {
        RestoreStepCard(number: 1, title: "Restore Point", subtitle: "Choose where the backup is stored and the point in time.") {
            RestoreForm {
                RestoreFormRow(title: "Destination") {
                    Picker("Destination", selection: $repositoryID) {
                        Text("Choose").tag(UUID?.none)
                        ForEach(model.repositories.filter { $0.format == .delta }) { repository in
                            Text(repository.name).tag(Optional(repository.id))
                        }
                    }
                    .labelsHidden()
                    .frame(width: 300, alignment: .leading)
                }

                RestoreFormRow(title: "Restore Point") {
                    Picker("Restore Point", selection: $snapshotID) {
                        Text("Choose").tag("")
                        ForEach(repositorySnapshots) { snapshot in
                            Text(restorePointLabel(for: snapshot)).tag(snapshot.id)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 420, alignment: .leading)
                }

                if let selectedRestorePointSummary {
                    RestoreFormRow(title: "") {
                        Text(selectedRestorePointSummary)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
            }
        }

        RestoreStepCard(number: 2, title: "Scope", subtitle: "Restore everything from that point, or limit recovery to selected paths.") {
            SnapshotBrowserPanel(
                entries: browserEntries,
                selectedPaths: $selectedRestorePaths,
                expandedPaths: $expandedBrowserPaths,
                repository: selectedRepository,
                snapshotID: snapshotID,
                currentPath: currentBrowserDirectory,
                selectedCount: normalizedSelectedRestorePaths.count,
                isLoading: isLoadingBrowserEntries,
                canBrowse: canBrowseSnapshot,
                emptyMessage: browserEmptyMessage,
                onOpen: openBrowserDirectory,
                onBack: navigateBrowserBack,
                onRoot: navigateBrowserRoot,
                onRefresh: refreshCurrentBrowserDirectory,
                onClearSelection: clearRestoreSelection,
                onLoadChildren: loadBrowserDirectoryChildren
            )
        }

        RestoreStepCard(number: 3, title: "Destination", subtitle: "Preview by default, then restore to a chosen folder or original paths.") {
            VStack(alignment: .leading, spacing: 14) {
                RestoreFormRow(title: "") {
                    Toggle("Restore to original paths", isOn: $restoreOriginalPaths)
                        .toggleStyle(.checkbox)
                }

                if restoreOriginalPaths && !dryRun {
                    InlineWarning(
                        symbol: "exclamationmark.triangle",
                        title: "In-place restore can overwrite current files.",
                        message: "Create a pre-restore backup and confirm this operation before continuing."
                    )
                    RestoreFormRow(title: "") {
                        Toggle("I understand this in-place restore can overwrite current files.", isOn: $acknowledgedInPlaceRestore)
                            .toggleStyle(.checkbox)
                    }
                }

                RestoreFormRow(title: "Destination") {
                    HStack(spacing: 8) {
                        TextField("Destination folder", text: $destinationPath)
                            .textFieldStyle(.roundedBorder)
                            .disabled(restoreOriginalPaths)
                        Button {
                            if let path = model.chooseFolder().first {
                                destinationPath = path
                            }
                        } label: {
                            Image(systemName: "folder")
                        }
                        .disabled(restoreOriginalPaths)
                        .help("Choose destination folder")
                    }
                }

                RestoreFormRow(title: "Existing files") {
                    Picker("Conflicts", selection: $conflictPolicy) {
                        ForEach(RestoreConflictPolicy.allCases, id: \.self) { policy in
                            Text(policy.displayName).tag(policy)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 220, alignment: .leading)
                }

                RestoreFormRow(title: "Options") {
                    Toggle("Preview only", isOn: $dryRun)
                        .toggleStyle(.checkbox)
                    Toggle("Verify files", isOn: $verify)
                        .toggleStyle(.checkbox)
                        .disabled(dryRun)
                        .help(dryRun ? "Verification runs after a real restore writes files." : "Verify restored file contents after writing.")
                }

                RestoreFormRow(title: "Safety backup") {
                    Picker("Pre-restore backup", selection: $preRestoreProfileID) {
                        Text("None").tag(UUID?.none)
                        ForEach(model.profiles) { profile in
                            Text(profile.name).tag(Optional(profile.id))
                        }
                    }
                    .labelsHidden()
                    .frame(width: 300, alignment: .leading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }

        HStack {
            Spacer()
            Button {
                runRestore()
            } label: {
                Label(dryRun ? "Preview Restore" : "Start Restore", systemImage: dryRun ? "doc.text.magnifyingglass" : "arrow.uturn.backward.circle")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!canRestore || model.isWorking || !model.isPersistentStoreAvailable)
        }
    }

    private var selectedRepository: BackupRepository? {
        guard let repositoryID else { return nil }
        return model.repositories.first(where: { $0.id == repositoryID })
    }

    private var repositorySnapshots: [ResticSnapshot] {
        guard let repositoryID else { return [] }
        return model.snapshotsByRepository[repositoryID] ?? []
    }

    private var restorePointIDs: [String] {
        repositorySnapshots.map(\.id)
    }

    private var selectedSnapshot: ResticSnapshot? {
        repositorySnapshots.first { $0.id == snapshotID }
    }

    private var backupSummariesByRestorePoint: [String: ResticBackupSummary] {
        var summaries: [String: ResticBackupSummary] = [:]
        for job in model.jobs.sorted(by: { $0.startedAt > $1.startedAt }) where job.kind == .backup {
            guard
                let summary = job.backupSummary ?? ResticLogFormatter.backupSummary(from: job.message),
                let snapshotID = summary.snapshotID,
                summaries[RestorePointSelection.scopedSummaryKey(destinationID: job.repositoryID, restorePointID: snapshotID)] == nil
            else {
                continue
            }
            summaries[RestorePointSelection.scopedSummaryKey(destinationID: job.repositoryID, restorePointID: snapshotID)] = summary
        }
        return summaries
    }

    private var selectedRestorePointSummary: String? {
        guard
            let repositoryID,
            let selectedSnapshot,
            let summary = backupSummariesByRestorePoint[RestorePointSelection.scopedSummaryKey(destinationID: repositoryID, restorePointID: selectedSnapshot.id)]
        else {
            return nil
        }
        return "Backup changes: \(summary.detailedText)"
    }

    private var currentBrowserDirectory: String? {
        browserPathStack.last
    }

    private var canBrowseSnapshot: Bool {
        selectedRepository != nil && selectedSnapshot != nil && !model.isWorking
    }

    private var isLoadingBrowserEntries: Bool {
        guard let repositoryID, !snapshotID.isEmpty, let currentBrowserDirectory else {
            return false
        }
        return model.isLoadingSnapshotEntries(
            repositoryID: repositoryID,
            snapshotID: snapshotID,
            directoryPath: currentBrowserDirectory
        )
    }

    private var browserEntries: [ResticSnapshotEntry] {
        guard let selectedSnapshot else {
            return []
        }
        guard let currentBrowserDirectory else {
            return selectedSnapshot.paths
                .map { path in
                    ResticSnapshotEntry(
                        name: SnapshotBrowserPaths.displayName(for: path),
                        path: path,
                        type: .directory
                    )
                }
                .sortedForBrowser()
        }
        guard let repositoryID else {
            return []
        }
        return (model.snapshotEntries(
            repositoryID: repositoryID,
            snapshotID: snapshotID,
            directoryPath: currentBrowserDirectory
        ) ?? [])
        .filter { SnapshotBrowserPaths.normalized($0.path) != SnapshotBrowserPaths.normalized(currentBrowserDirectory) }
        .sortedForBrowser()
    }

    private var browserEmptyMessage: String {
        if selectedRepository == nil {
            return "Choose a destination first."
        }
        if snapshotID.isEmpty {
            return "Choose a restore point to browse its contents."
        }
        if currentBrowserDirectory == nil {
            return "This restore point does not list any backed-up source roots."
        }
        if isLoadingBrowserEntries {
            return "Loading folder contents..."
        }
        return "No files or folders were found here."
    }

    private var normalizedSelectedRestorePaths: [String] {
        Self.normalizedRestorePaths(Array(selectedRestorePaths))
    }

    private var canRestore: Bool {
        let destinationIsValid = restoreOriginalPaths || !destinationPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let inPlaceIsAcknowledged = !restoreOriginalPaths || dryRun || acknowledgedInPlaceRestore
        return selectedRepository != nil && !snapshotID.isEmpty && destinationIsValid && inPlaceIsAcknowledged
    }

    private var restoreDefaults: RestoreDefaults {
        RestoreDefaults.normalized(
            previewFirst: previewsRestoresByDefault,
            verifyRestoredFiles: verifiesRestoresByDefault,
            conflictPolicyRawValue: defaultRestoreConflictPolicyRawValue
        )
    }

    private var hasRestoreDraft: Bool {
        !selectedRestorePaths.isEmpty
            || !destinationPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || restoreOriginalPaths
            || preRestoreProfileID != nil
            || acknowledgedInPlaceRestore
            || restoreControlsDifferFromAppliedDefaults
    }

    private var restoreControlsDifferFromAppliedDefaults: Bool {
        guard let appliedRestoreDefaults else {
            return false
        }
        return dryRun != appliedRestoreDefaults.previewFirst
            || verify != appliedRestoreDefaults.verifyRestoredFiles
            || conflictPolicy != appliedRestoreDefaults.conflictPolicy
    }

    private func runRestore() {
        guard let repository = selectedRepository else { return }
        let paths = normalizedSelectedRestorePaths
        let request = RestoreRequest(
            repositoryID: repository.id,
            snapshotID: snapshotID,
            scope: paths.isEmpty ? .fullSnapshot : .selectedPaths(paths),
            destination: restoreOriginalPaths ? .originalPaths : .chosenFolder(destinationPath.trimmingCharacters(in: .whitespacesAndNewlines)),
            conflictPolicy: conflictPolicy,
            verifyRestoredFiles: verify,
            dryRun: dryRun,
            confirmedOriginalPathRestore: restoreOriginalPaths && !dryRun && acknowledgedInPlaceRestore,
            preRestoreBackupProfileID: preRestoreProfileID
        )
        model.runRestore(repository: repository, request: request)
    }

    private func applyRestoreDefaultsIfNeeded() {
        let defaults = restoreDefaults
        guard appliedRestoreDefaults != defaults else {
            return
        }
        guard appliedRestoreDefaults == nil || !hasRestoreDraft else {
            return
        }
        dryRun = defaults.previewFirst
        verify = defaults.verifyRestoredFiles
        conflictPolicy = defaults.conflictPolicy
        appliedRestoreDefaults = defaults
    }

    private func restorePointLabel(for snapshot: ResticSnapshot) -> String {
        let base = "\(snapshot.time.formatted(date: .abbreviated, time: .shortened)) · \(snapshot.id.prefix(8))"
        guard
            let repositoryID,
            let summary = backupSummariesByRestorePoint[RestorePointSelection.scopedSummaryKey(destinationID: repositoryID, restorePointID: snapshot.id)]
        else {
            return base
        }
        return "\(base) · \(summary.conciseText)"
    }

    private func reconcileSelectedRestorePoint() {
        let nextSnapshotID = RestorePointSelection.reconciledSelection(currentID: snapshotID, availableIDs: restorePointIDs)
        guard snapshotID != nextSnapshotID else {
            return
        }
        snapshotID = nextSnapshotID
        resetBrowser()
    }

    private func refreshRestorePointsForSelectedRepository() {
        guard let repository = selectedRepository, !model.isWorking else {
            return
        }
        model.refreshSnapshots(repository: repository)
    }

    private func refreshRestorePointsIfNeeded() {
        guard repositorySnapshots.isEmpty else { return }
        refreshRestorePointsForSelectedRepository()
    }

    private func openBrowserDirectory(_ path: String) {
        guard let repository = selectedRepository, !snapshotID.isEmpty else {
            return
        }
        guard currentBrowserDirectory != path else {
            return
        }
        expandedBrowserPaths.insert(path)
        browserPathStack.append(path)
        model.loadSnapshotEntries(repository: repository, snapshotID: snapshotID, directoryPath: path)
    }

    private func navigateBrowserBack() {
        guard !browserPathStack.isEmpty else {
            return
        }
        browserPathStack.removeLast()
    }

    private func navigateBrowserRoot() {
        browserPathStack.removeAll()
    }

    private func refreshCurrentBrowserDirectory() {
        guard let repository = selectedRepository, !snapshotID.isEmpty, let currentBrowserDirectory else {
            return
        }
        model.loadSnapshotEntries(
            repository: repository,
            snapshotID: snapshotID,
            directoryPath: currentBrowserDirectory,
            force: true
        )
    }

    private func loadBrowserDirectoryChildren(_ path: String, force: Bool) {
        guard let repository = selectedRepository, !snapshotID.isEmpty else {
            return
        }
        model.loadSnapshotEntries(repository: repository, snapshotID: snapshotID, directoryPath: path, force: force)
    }

    private func clearRestoreSelection() {
        selectedRestorePaths.removeAll()
    }

    private func resetBrowser() {
        selectedRestorePaths.removeAll()
        browserPathStack.removeAll()
        expandedBrowserPaths.removeAll()
    }

    private static func normalizedRestorePaths(_ paths: [String]) -> [String] {
        let normalized = Set(paths.map(SnapshotBrowserPaths.normalized).filter { !$0.isEmpty })
        return normalized
            .filter { path in
                !normalized.contains { candidate in
                    candidate != path && path.hasPrefix(candidate == "/" ? "/" : "\(candidate)/")
                }
            }
            .sorted()
    }
}

struct SnapshotBrowserPanel: View {
    var entries: [ResticSnapshotEntry]
    @Binding var selectedPaths: Set<String>
    @Binding var expandedPaths: Set<String>
    var repository: BackupRepository?
    var snapshotID: String
    var currentPath: String?
    var selectedCount: Int
    var isLoading: Bool
    var canBrowse: Bool
    var emptyMessage: String
    var onOpen: (String) -> Void
    var onBack: () -> Void
    var onRoot: () -> Void
    var onRefresh: () -> Void
    var onClearSelection: () -> Void
    var onLoadChildren: (String, Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Label(currentTitle, systemImage: currentPath == nil ? "externaldrive" : "folder")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                if selectedCount > 0 {
                    Text("\(selectedCount) selected")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.blue.opacity(0.16))
                        .foregroundStyle(.blue)
                        .clipShape(Capsule())
                }
                Button {
                    onClearSelection()
                } label: {
                    Image(systemName: "xmark.circle")
                }
                .disabled(selectedPaths.isEmpty)
                .help("Clear selected files and folders")

                Button {
                    onRefresh()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .disabled(!canBrowse || currentPath == nil || isLoading)
                .help("Reload this folder")
            }

            if let currentPath {
                SnapshotBrowserPathBar(
                    path: currentPath,
                    isLoading: isLoading,
                    onBack: onBack,
                    onRoot: onRoot
                )
            }

            browserBody
                .frame(height: 330)

            Text(selectedCount == 0 ? "No files or folders selected. Delta will restore everything from this restore point." : "Delta will restore only the selected files and folders.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var browserBody: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(DeltaTheme.logPaneBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(DeltaTheme.border, lineWidth: 1)
                )

            if isLoading && entries.isEmpty {
                VStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Loading folder contents...")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else if entries.isEmpty {
                CompactEmptyRow(text: emptyMessage)
                    .padding()
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(entries) { entry in
                            SnapshotBrowserTreeNode(
                                entry: entry,
                                selectedPaths: $selectedPaths,
                                expandedPaths: $expandedPaths,
                                repository: repository,
                                snapshotID: snapshotID,
                                canBrowse: canBrowse,
                                depth: 0,
                                onOpen: onOpen,
                                onLoadChildren: onLoadChildren
                            )
                        }
                    }
                    .padding(8)
                }
            }
        }
    }

    private var currentTitle: String {
        currentPath == nil ? "Backed-up sources" : "Folder contents"
    }
}

struct SnapshotBrowserPathBar: View {
    var path: String
    var isLoading: Bool
    var onBack: () -> Void
    var onRoot: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button {
                onBack()
            } label: {
                Label("Back", systemImage: "chevron.left")
            }
            .buttonStyle(.borderless)
            .disabled(isLoading)

            Button {
                onRoot()
            } label: {
                Label("Sources", systemImage: "externaldrive")
            }
            .buttonStyle(.borderless)
            .disabled(isLoading)

            Text(path)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 2)
    }
}

struct SnapshotBrowserTreeNode: View {
    @EnvironmentObject private var model: DeltaAppModel

    var entry: ResticSnapshotEntry
    @Binding var selectedPaths: Set<String>
    @Binding var expandedPaths: Set<String>
    var repository: BackupRepository?
    var snapshotID: String
    var canBrowse: Bool
    var depth: Int
    var onOpen: (String) -> Void
    var onLoadChildren: (String, Bool) -> Void
    @State private var isHovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            row

            if entry.type.isDirectory && isExpanded {
                if isLoadingChildren && childEntries.isEmpty {
                    SnapshotBrowserIndentedText(text: "Loading...", depth: depth + 1)
                } else if childEntries.isEmpty {
                    SnapshotBrowserIndentedText(text: "Empty folder", depth: depth + 1)
                } else {
                    ForEach(childEntries) { child in
                        SnapshotBrowserTreeNode(
                            entry: child,
                            selectedPaths: $selectedPaths,
                            expandedPaths: $expandedPaths,
                            repository: repository,
                            snapshotID: snapshotID,
                            canBrowse: canBrowse,
                            depth: depth + 1,
                            onOpen: onOpen,
                            onLoadChildren: onLoadChildren
                        )
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var row: some View {
        HStack(spacing: 8) {
            disclosureButton

            Toggle("", isOn: selectionBinding)
                .toggleStyle(.checkbox)
                .labelsHidden()
                .frame(width: 18)

            Image(systemName: iconName)
                .foregroundStyle(iconColor)
                .frame(width: 18)

            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Text(entry.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 10)

            if isLoadingChildren {
                ProgressView()
                    .controlSize(.small)
                    .frame(width: 16, height: 16)
            } else if let detailText {
                Text(detailText)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            if entry.type.isDirectory {
                Button {
                    onOpen(entry.path)
                } label: {
                    Image(systemName: "arrow.right.circle")
                        .frame(width: 18, height: 18)
                }
                .buttonStyle(.borderless)
                .disabled(!canBrowse)
                .accessibilityLabel("Open \(entry.name)")
                .help("Open folder")
            } else {
                Color.clear
                    .frame(width: 18, height: 18)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .padding(.leading, CGFloat(depth) * 18)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(rowBackground)
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovering = hovering
        }
        .onTapGesture(count: 2) {
            if entry.type.isDirectory {
                onOpen(entry.path)
            } else {
                toggleSelection()
            }
        }
    }

    @ViewBuilder
    private var disclosureButton: some View {
        if entry.type.isDirectory {
            Button {
                toggleExpanded()
            } label: {
                Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 16, height: 16)
            }
            .buttonStyle(.plain)
            .disabled(!canExpand)
            .accessibilityLabel(isExpanded ? "Collapse \(entry.name)" : "Expand \(entry.name)")
        } else {
            Color.clear
                .frame(width: 16, height: 16)
        }
    }

    private var iconName: String {
        switch entry.type {
        case .directory:
            return "folder.fill"
        case .file:
            return "doc"
        case .symlink:
            return "arrowshape.turn.up.right"
        case .other:
            return "questionmark.square"
        }
    }

    private var iconColor: Color {
        switch entry.type {
        case .directory:
            return .blue
        case .symlink:
            return .purple
        case .file, .other:
            return .secondary
        }
    }

    private var detailText: String? {
        if entry.type.isDirectory, let repository, !snapshotID.isEmpty {
            let count = model.snapshotEntries(repositoryID: repository.id, snapshotID: snapshotID, directoryPath: entry.path)?
                .filter { SnapshotBrowserPaths.normalized($0.path) != SnapshotBrowserPaths.normalized(entry.path) }
                .count
            return count.map { "\($0) items" }
        }
        guard let size = entry.size, !entry.type.isDirectory else {
            return nil
        }
        return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }

    private var childEntries: [ResticSnapshotEntry] {
        guard let repository, !snapshotID.isEmpty else {
            return []
        }
        return (model.snapshotEntries(repositoryID: repository.id, snapshotID: snapshotID, directoryPath: entry.path) ?? [])
            .filter { SnapshotBrowserPaths.normalized($0.path) != SnapshotBrowserPaths.normalized(entry.path) }
            .sortedForBrowser()
    }

    private var isLoadingChildren: Bool {
        guard let repository, !snapshotID.isEmpty else {
            return false
        }
        return model.isLoadingSnapshotEntries(repositoryID: repository.id, snapshotID: snapshotID, directoryPath: entry.path)
    }

    private var canExpand: Bool {
        canBrowse && entry.type.isDirectory
    }

    private var isExpanded: Bool {
        expandedPaths.contains(entry.path)
    }

    private var isSelected: Bool {
        selectedPaths.contains(entry.path)
    }

    private var rowBackground: Color {
        if isSelected {
            return DeltaTheme.badge.opacity(0.95)
        }
        if isHovering {
            return DeltaTheme.badge.opacity(0.45)
        }
        return .clear
    }

    private var selectionBinding: Binding<Bool> {
        Binding(
            get: { selectedPaths.contains(entry.path) },
            set: { selected in
                if selected {
                    selectedPaths.insert(entry.path)
                } else {
                    selectedPaths.remove(entry.path)
                }
            }
        )
    }

    private func toggleExpanded() {
        guard canExpand else {
            return
        }
        withAnimation(.easeOut(duration: 0.12)) {
            if isExpanded {
                expandedPaths.remove(entry.path)
            } else {
                expandedPaths.insert(entry.path)
                onLoadChildren(entry.path, false)
            }
        }
    }

    private func toggleSelection() {
        if isSelected {
            selectedPaths.remove(entry.path)
        } else {
            selectedPaths.insert(entry.path)
        }
    }
}

struct SnapshotBrowserIndentedText: View {
    var text: String
    var depth: Int

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.vertical, 6)
            .padding(.leading, 70 + CGFloat(depth) * 18)
    }
}

private enum SnapshotBrowserPaths {
    static func normalized(_ path: String) -> String {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return ""
        }
        if trimmed == "/" {
            return "/"
        }
        return trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
    }

    static func displayName(for path: String) -> String {
        if path == "/" {
            return "System volume (/)"
        }
        let name = URL(fileURLWithPath: path).lastPathComponent
        return name.isEmpty ? path : name
    }
}

private extension Array where Element == ResticSnapshotEntry {
    func sortedForBrowser() -> [ResticSnapshotEntry] {
        sorted {
            if $0.type.isDirectory != $1.type.isDirectory {
                return $0.type.isDirectory
            }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }
}


struct RestoreStepCard<Content: View>: View {
    var number: Int
    var title: String
    var subtitle: String
    @ViewBuilder var content: Content

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 14) {
                    Text("\(number)")
                        .font(.caption.weight(.bold))
                        .frame(width: 24, height: 24)
                        .background(.blue.opacity(0.18))
                        .foregroundStyle(.blue)
                        .clipShape(Circle())
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title)
                            .font(.headline)
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                content
                    .padding(.leading, 38)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct RestoreForm<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct RestoreFormRow<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(title)
                .foregroundStyle(.secondary)
                .font(.subheadline.weight(.medium))
                .frame(width: 130, alignment: .trailing)
                .padding(.top, 5)
            HStack(spacing: 14) {
                content
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
