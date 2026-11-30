import DeltaCore
import SwiftUI

struct ActivityView: View {
    @EnvironmentObject private var model: DeltaAppModel
    @State private var section: ActivitySection = .jobs
    @State private var jobFilter: ActivityJobFilter = .all
    @State private var selectedJobID: UUID?

    var body: some View {
        GeometryReader { geometry in
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Activity")
                            .font(.system(size: 28, weight: .semibold, design: .rounded))
                        Text("Run history, issues, and diagnostic output")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 16)
                    Picker("View", selection: $section) {
                        ForEach(ActivitySection.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 210)
                    Button {
                        model.reload()
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                }

                Group {
                    switch section {
                    case .jobs:
                        activityWorkspace
                    case .events:
                        ActivityEventList(events: model.events)
                    }
                }
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                .background(DeltaTheme.panel)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(DeltaTheme.border, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 22)
            .frame(
                width: geometry.size.width,
                height: geometry.size.height,
                alignment: .topLeading
            )
            .clipped()
        }
        .background(DeltaTheme.background)
        .task {
            reconcileSelection()
        }
        .onChange(of: model.jobs) { _, _ in
            reconcileSelection()
        }
        .onChange(of: jobFilter) { _, _ in
            reconcileSelection()
        }
    }

    private var activityWorkspace: some View {
        Group {
            if visibleJobs.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    activityListHeader
                    Divider()
                    ContentUnavailableView(
                        jobFilter == .attention ? "No Runs Need Attention" : "No Runs Yet",
                        systemImage: jobFilter == .attention ? "checkmark.circle" : "clock.arrow.circlepath",
                        description: Text(jobFilter == .attention ? "Warning and failed runs appear here." : "Backup and maintenance history will appear here.")
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        activityListHeader
                        Divider()
                        List(selection: $selectedJobID) {
                            ForEach(visibleJobs) { job in
                                ActivityJobListRow(
                                    job: job,
                                    profileName: profileName(for: job),
                                    outcome: model.outcomePresentation(for: job)
                                )
                                .tag(job.id)
                            }
                        }
                        .listStyle(.plain)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 0, maxHeight: .infinity)
                    }
                    .frame(width: 300)
                    .frame(minHeight: 0, maxHeight: .infinity)
                    .clipped()

                    Divider()

                    if let selectedJob {
                        ActivityJobDetailView(
                            job: selectedJob,
                            profileName: profileName(for: selectedJob),
                            repositoryName: repositoryName(for: selectedJob)
                        )
                        .id(selectedJob.id)
                        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                        .clipped()
                    } else {
                        ContentUnavailableView(
                            "Select a Run",
                            systemImage: "waveform.path.ecg",
                            description: Text("Choose a run to inspect its result and output.")
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .clipped()
    }

    private var activityListHeader: some View {
        HStack {
            Text("Runs")
                .font(.headline)
            Spacer()
            Picker("Filter", selection: $jobFilter) {
                ForEach(ActivityJobFilter.allCases) { filter in
                    Text(filter.title).tag(filter)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(width: 150)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private var visibleJobs: [JobRun] {
        switch jobFilter {
        case .all:
            model.jobs
        case .attention:
            model.jobs.filter { model.outcomePresentation(for: $0).needsAttention }
        }
    }

    private var selectedJob: JobRun? {
        guard let selectedJobID else { return nil }
        return visibleJobs.first { $0.id == selectedJobID }
    }

    private func profileName(for job: JobRun) -> String? {
        job.profileID.flatMap { profileID in
            model.profiles.first { $0.id == profileID }?.name
        }
    }

    private func repositoryName(for job: JobRun) -> String? {
        model.repositories.first { $0.id == job.repositoryID }?.name
    }

    private func reconcileSelection() {
        guard selectedJob == nil else { return }
        selectedJobID = visibleJobs.first?.id
    }
}

private enum ActivitySection: String, CaseIterable, Identifiable {
    case jobs
    case events

    var id: String { rawValue }

    var title: String {
        switch self {
        case .jobs: "Runs"
        case .events: "Events"
        }
    }
}

private enum ActivityJobFilter: String, CaseIterable, Identifiable {
    case all
    case attention

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: "All Runs"
        case .attention: "Needs Attention"
        }
    }
}

private enum ActivityLogFilter: String, CaseIterable, Identifiable {
    case issues
    case all

    var id: String { rawValue }

    var title: String {
        switch self {
        case .issues: "Issues"
        case .all: "All Output"
        }
    }
}

private struct ActivityJobListRow: View {
    var job: JobRun
    var profileName: String?
    var outcome: JobOutcomePresentation

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: outcome.activitySymbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(outcome.activityColor)
                .frame(width: 18, height: 18)
            VStack(alignment: .leading, spacing: 4) {
                Text(profileName ?? job.kind.displayName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                HStack(spacing: 5) {
                    Text(outcome.displayName)
                        .foregroundStyle(outcome.activityColor)
                    Text("·")
                    Text(job.startedAt.formatted(date: .abbreviated, time: .shortened))
                        .foregroundStyle(.secondary)
                }
                .font(.caption)
                .lineLimit(1)
                if let detailText = outcome.detailText {
                    Text(detailText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if job.kind != .backup || profileName != nil {
                    Text(job.kind.displayName)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 5)
    }
}

private struct ActivityJobDetailView: View {
    private static let logBottomAnchor = "activity-log-bottom"

    @EnvironmentObject private var model: DeltaAppModel
    var job: JobRun
    var profileName: String?
    var repositoryName: String?

    @State private var logFilter: ActivityLogFilter
    @State private var entries: [JobLogEntry] = []
    @State private var totalCount = 0
    @State private var issueCount = 0
    @State private var nextCursor: JobLogCursor?
    @State private var hasMore = false
    @State private var isLoading = false
    @State private var loadError: String?

    init(job: JobRun, profileName: String?, repositoryName: String?) {
        self.job = job
        self.profileName = profileName
        self.repositoryName = repositoryName
        _logFilter = State(initialValue: job.status == .warning || job.status == .failed ? .issues : .all)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                StatusIcon(symbol: outcome.activitySymbol, color: outcome.activityColor)
                VStack(alignment: .leading, spacing: 4) {
                    Text(profileName ?? job.kind.displayName)
                        .font(.title3.weight(.semibold))
                    Text(jobMetadata)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                StatusPill(outcome: outcome)
            }

            if let message = job.message, !message.isEmpty,
               job.status == .warning || job.status == .failed || job.status == .cancelled {
                ActivityResultNotice(outcome: outcome, message: message)
            }

            if let summary = job.backupSummary {
                BackupSummaryMetricRow(summary: summary)
            }

            Divider()

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(logSectionTitle)
                        .font(.headline)
                    Text(logCountSummary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if issueCount > 0 || job.status == .warning || job.status == .failed {
                    Picker("Output", selection: $logFilter) {
                        ForEach(ActivityLogFilter.allCases) { filter in
                            Text(filter == .issues && outcome.hasKnownOmissions ? "Omissions" : filter.title)
                                .tag(filter)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 190)
                }
                if hasMore {
                    Button {
                        Task { await loadMore() }
                    } label: {
                        Label("Earlier", systemImage: "arrow.up")
                    }
                    .buttonStyle(.bordered)
                    .disabled(isLoading)
                }
            }

            Group {
                if isLoading && entries.isEmpty {
                    ProgressView("Loading output...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let loadError {
                    ContentUnavailableView(
                        "Output Unavailable",
                        systemImage: "exclamationmark.triangle",
                        description: Text(loadError)
                    )
                } else if entries.isEmpty {
                    ContentUnavailableView(
                        logFilter == .issues ? "No Issue Details" : "No Output Saved",
                        systemImage: logFilter == .issues ? "checkmark.circle" : "doc.text",
                        description: Text(logFilter == .issues ? "This run did not save any issue lines." : "This run did not save diagnostic output.")
                    )
                } else if logFilter == .issues, !structuredIssues.isEmpty {
                    BackupIssueReviewList(
                        issues: structuredIssues,
                        profileID: job.profileID
                    )
                } else {
                    ScrollViewReader { proxy in
                        ScrollView(.vertical) {
                            LazyVStack(alignment: .leading, spacing: 0) {
                                ForEach(entries) { entry in
                                    ActivityLogRow(entry: entry)
                                        .padding(.horizontal, 8)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    Divider()
                                }
                                Color.clear
                                    .frame(height: 1)
                                    .id(Self.logBottomAnchor)
                            }
                        }
                        .defaultScrollAnchor(.bottom)
                        .onChange(of: entries.last?.id) { previousID, latestID in
                            guard latestID != nil, latestID != previousID else { return }
                            Task { @MainActor in
                                await Task.yield()
                                withAnimation(.easeOut(duration: 0.18)) {
                                    proxy.scrollTo(Self.logBottomAnchor, anchor: .bottom)
                                }
                            }
                        }
                        .frame(minHeight: 0, maxHeight: .infinity)
                    }
                }
            }
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        }
        .padding(18)
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
        .clipped()
        .task(id: loadIdentity) {
            await loadInitialPage()
        }
    }

    private var loadIdentity: String {
        // The live list is bounded, so its count stops changing once it is full. The newest
        // entry ID keeps Activity refreshing for every persisted line throughout long runs.
        let liveRevision = job.status == .running ? model.jobLogs.last?.id.uuidString ?? "empty" : "complete"
        return "\(job.id.uuidString)-\(logFilter.rawValue)-\(liveRevision)"
    }

    private var outcome: JobOutcomePresentation {
        model.outcomePresentation(for: job)
    }

    private var structuredIssues: [BackupIssue] {
        entries.compactMap(\.backupIssue)
    }

    private var jobMetadata: String {
        var parts = [
            job.kind.displayName,
            job.startedAt.formatted(date: .abbreviated, time: .shortened)
        ]
        if let repositoryName {
            parts.append(repositoryName)
        }
        return parts.joined(separator: " · ")
    }

    private var logCountSummary: String {
        if logFilter == .issues {
            if outcome.hasKnownOmissions {
                return "\(issueCount) known \(issueCount == 1 ? "omission" : "omissions") · \(totalCount) total lines"
            }
            return "\(issueCount) \(issueCount == 1 ? "issue" : "issues") · \(totalCount) total lines"
        }
        return "\(totalCount) total \(totalCount == 1 ? "line" : "lines")"
    }

    private var logSectionTitle: String {
        if logFilter == .issues, outcome.hasKnownOmissions {
            return "Known Omissions"
        }
        return logFilter == .issues ? "Issues" : "Output"
    }

    private func loadInitialPage() async {
        let requestedFilter = logFilter
        isLoading = true
        loadError = nil
        do {
            let page = try await model.activityLogPage(
                for: job.id,
                issuesOnly: requestedFilter == .issues
            )
            guard !Task.isCancelled, logFilter == requestedFilter else { return }
            entries = page.entries
            totalCount = page.totalCount
            issueCount = page.issueCount
            nextCursor = page.nextCursor
            hasMore = page.hasMore
        } catch {
            guard !Task.isCancelled, logFilter == requestedFilter else { return }
            entries = []
            nextCursor = nil
            hasMore = false
            loadError = error.localizedDescription
        }
        if logFilter == requestedFilter {
            isLoading = false
        }
    }

    private func loadMore() async {
        guard hasMore, let nextCursor, !isLoading else { return }
        let requestedFilter = logFilter
        isLoading = true
        loadError = nil
        do {
            let page = try await model.activityLogPage(
                for: job.id,
                before: nextCursor,
                issuesOnly: requestedFilter == .issues
            )
            guard !Task.isCancelled, logFilter == requestedFilter else { return }
            entries = page.entries + entries
            totalCount = page.totalCount
            issueCount = page.issueCount
            self.nextCursor = page.nextCursor
            hasMore = page.hasMore
        } catch {
            guard !Task.isCancelled, logFilter == requestedFilter else { return }
            loadError = error.localizedDescription
        }
        if logFilter == requestedFilter {
            isLoading = false
        }
    }
}

private struct PendingBackupIssueExclusion: Identifiable {
    var id = UUID()
    var patterns: [String]
    var title: String
    var message: String
}

private struct BackupIssueReviewList: View {
    @EnvironmentObject private var model: DeltaAppModel
    var issues: [BackupIssue]
    var profileID: UUID?

    @State private var pendingExclusion: PendingBackupIssueExclusion?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                reviewHeader
                    .padding(.bottom, 14)

                ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
                    BackupIssueGroupView(
                        group: group,
                        profileID: profileID,
                        excludedPatterns: excludedPatterns,
                        requestExactExclusion: requestExactExclusion,
                        setAcknowledged: setAcknowledged
                    )
                    if index < groups.count - 1 {
                        Divider()
                            .padding(.vertical, 14)
                    }
                }
            }
            .padding(.horizontal, 2)
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .alert(item: $pendingExclusion) { request in
            Alert(
                title: Text(request.title),
                message: Text(request.message),
                primaryButton: .destructive(Text("Exclude")) {
                    guard let profileID else { return }
                    _ = model.addBackupIssueExclusions(request.patterns, profileID: profileID)
                },
                secondaryButton: .cancel()
            )
        }
    }

    private var reviewHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(issues.count) omitted \(issues.count == 1 ? "item" : "items")")
                        .font(.subheadline.weight(.semibold))
                    Text("The restore point exists, but these items were not included.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            if let profile {
                HStack(spacing: 8) {
                    Button {
                        model.runNow(profile: profile)
                    } label: {
                        Label("Back Up Again", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(model.isWorking)
                    if !availableRecommendedExclusions.isEmpty {
                        Button {
                            requestRecommendedExclusions()
                        } label: {
                            Label("Apply Recommended", systemImage: "checkmark.shield")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }
            Text(reviewGuidance)
                .font(.caption)
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var allIssuesAcknowledged: Bool {
        guard let profileID, !issues.isEmpty else { return false }
        return issues.allSatisfy { model.isBackupIssueAcknowledged($0, profileID: profileID) }
    }

    private var reviewGuidance: String {
        if allIssuesAcknowledged {
            return "These known omissions remain visible for audit, but no longer require attention. Excluding an item changes future backups."
        }
        return "Acknowledging a reviewed omission removes repeat attention while preserving it for audit. Excluding an item changes future backups."
    }

    private var excludedPatterns: Set<String> {
        Set(profile?.excludePatterns ?? [])
    }

    private var profile: BackupProfile? {
        guard let profileID else { return nil }
        return model.profiles.first(where: { $0.id == profileID })
    }

    private var recommendedExclusions: [BackupIssueExclusionRecommendation] {
        let recommendations = issues.compactMap(\.recommendedExclusion)
        return Dictionary(grouping: recommendations, by: \.pattern)
            .values
            .compactMap(\.first)
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    private var availableRecommendedExclusions: [BackupIssueExclusionRecommendation] {
        recommendedExclusions.filter { !excludedPatterns.contains($0.pattern) }
    }

    private var groups: [BackupIssueGroup] {
        BackupIssueGroup.grouped(issues)
    }

    private func requestExactExclusion(_ issue: BackupIssue) {
        pendingExclusion = PendingBackupIssueExclusion(
            patterns: [issue.exactExclusionPattern],
            title: "Exclude this item?",
            message: "Future restore points will omit \(issue.path). Existing restore points are unchanged."
        )
    }

    private func requestRecommendedExclusions() {
        let recommendations = availableRecommendedExclusions
        guard !recommendations.isEmpty else { return }
        pendingExclusion = PendingBackupIssueExclusion(
            patterns: recommendations.map(\.pattern),
            title: "Apply recommended exclusions?",
            message: "Delta will omit \(recommendations.count) reviewed generated-data \(recommendations.count == 1 ? "location" : "locations") from future restore points. Existing restore points are unchanged."
        )
    }

    private func setAcknowledged(_ acknowledged: Bool, issues: [BackupIssue]) {
        guard let profileID else { return }
        model.setBackupIssuesAcknowledged(acknowledged, issues: issues, profileID: profileID)
    }
}

private struct BackupIssueGroupView: View {
    @EnvironmentObject private var model: DeltaAppModel
    var group: BackupIssueGroup
    var profileID: UUID?
    var excludedPatterns: Set<String>
    var requestExactExclusion: (BackupIssue) -> Void
    var setAcknowledged: (Bool, [BackupIssue]) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: group.category.symbol)
                    .foregroundStyle(group.category.color)
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(group.category.title)
                            .font(.subheadline.weight(.semibold))
                        Text("\(group.issues.count)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    Text(group.category.guidance)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                if profileID != nil {
                    Button(allAcknowledged ? "Restore Alerts" : "Acknowledge Group") {
                        setAcknowledged(!allAcknowledged, group.issues)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            ForEach(Array(group.issues.enumerated()), id: \.offset) { index, issue in
                if index > 0 {
                    Divider()
                        .padding(.leading, 26)
                }
                BackupIssueRow(
                    issue: issue,
                    profileID: profileID,
                    isExcluded: excludedPatterns.contains(issue.exactExclusionPattern)
                        || issue.recommendedExclusion.map { excludedPatterns.contains($0.pattern) } == true,
                    requestExclusion: { requestExactExclusion(issue) },
                    setAcknowledged: { setAcknowledged($0, [issue]) }
                )
                .padding(.leading, 26)
            }
        }
    }

    private var allAcknowledged: Bool {
        guard let profileID else { return false }
        return group.issues.allSatisfy { model.isBackupIssueAcknowledged($0, profileID: profileID) }
    }
}

private struct BackupIssueRow: View {
    @EnvironmentObject private var model: DeltaAppModel
    var issue: BackupIssue
    var profileID: UUID?
    var isExcluded: Bool
    var requestExclusion: () -> Void
    var setAcknowledged: (Bool) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(issue.path)
                    .font(.system(.caption, design: .monospaced).weight(.medium))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Text(issue.reason)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let operation = issue.operation {
                    Text(operation.capitalized)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if profileID != nil {
                VStack(alignment: .trailing, spacing: 6) {
                    HStack(spacing: 6) {
                        if isExcluded {
                            Label("Excluded", systemImage: "checkmark")
                                .foregroundStyle(.green)
                        }
                        if isAcknowledged {
                            Label("Alerts off", systemImage: "bell.slash")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .font(.caption)

                    Menu {
                        Button {
                            model.revealBackupIssue(issue)
                        } label: {
                            Label("Reveal in Finder", systemImage: "folder")
                        }
                        if !isExcluded {
                            Button(action: requestExclusion) {
                                Label("Exclude from Future Backups", systemImage: "minus.circle")
                            }
                        }
                        Button {
                            setAcknowledged(!isAcknowledged)
                        } label: {
                            Label(
                                isAcknowledged ? "Restore Repeat Alerts" : "Acknowledge Repeat Alerts",
                                systemImage: isAcknowledged ? "bell" : "bell.slash"
                            )
                        }
                    } label: {
                        Label("Actions", systemImage: "ellipsis.circle")
                    }
                    .menuStyle(.borderlessButton)
                    .controlSize(.small)
                    .fixedSize()
                }
            }
        }
        .padding(.vertical, 2)
    }

    private var isAcknowledged: Bool {
        guard let profileID else { return false }
        return model.isBackupIssueAcknowledged(issue, profileID: profileID)
    }
}

private extension BackupIssueCategory {
    var symbol: String {
        switch self {
        case .permissionDenied: "lock.fill"
        case .changedDuringRead: "arrow.triangle.2.circlepath"
        case .unavailable: "questionmark.folder"
        case .inputOutput: "externaldrive.badge.exclamationmark"
        case .resourceBusy: "clock.badge.exclamationmark"
        case .unsupported: "nosign"
        case .other: "exclamationmark.triangle.fill"
        }
    }

    var color: Color {
        switch self {
        case .permissionDenied, .inputOutput: .orange
        case .changedDuringRead: .blue
        case .unavailable, .resourceBusy: .secondary
        case .unsupported, .other: .secondary
        }
    }
}

private struct ActivityResultNotice: View {
    var outcome: JobOutcomePresentation
    var message: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: outcome.activitySymbol)
                .foregroundStyle(outcome.activityColor)
            VStack(alignment: .leading, spacing: 3) {
                Text(outcome.displayName)
                    .font(.subheadline.weight(.semibold))
                Text(noticeMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(outcome.activityColor.opacity(0.10))
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private var noticeMessage: String {
        if outcome.hasKnownOmissions {
            return "Backup completed with \(outcome.detailText ?? "known omissions"). No new issues need attention."
        }
        return message
    }
}

private struct ActivityLogRow: View {
    var entry: JobLogEntry

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text(entry.date.formatted(date: .omitted, time: .standard))
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.tertiary)
                .frame(width: 74, alignment: .leading)
            Text(entry.stream == .standardError ? "ISSUE" : "INFO")
                .font(.system(.caption2, design: .monospaced).weight(.semibold))
                .foregroundStyle(entry.stream == .standardError ? .orange : .secondary)
                .frame(width: 42, alignment: .leading)
            Text(entry.message)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(entry.stream == .standardError ? .primary : .secondary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
    }

    private var accessibilitySummary: String {
        let level = entry.stream == .standardError ? "Issue" : "Information"
        return "\(entry.date.formatted(date: .omitted, time: .standard)), \(level), \(entry.message)"
    }
}

private struct ActivityEventList: View {
    var events: [EventLog]

    var body: some View {
        if events.isEmpty {
            ContentUnavailableView(
                "No Events",
                systemImage: "list.bullet.rectangle",
                description: Text("System and scheduling events will appear here.")
            )
        } else {
            List(events) { event in
                EventRow(event: event)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .frame(minHeight: 0, maxHeight: .infinity)
        }
    }
}

private extension JobStatus {
    var activityColor: Color {
        switch self {
        case .succeeded: .green
        case .warning: .orange
        case .failed: .red
        case .running: .blue
        case .queued: .secondary
        case .cancelled: .gray
        }
    }

    var activitySymbol: String {
        switch self {
        case .succeeded: "checkmark.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .failed: "xmark.circle.fill"
        case .running: "arrow.trianglehead.2.clockwise.rotate.90"
        case .queued: "clock.fill"
        case .cancelled: "stop.circle.fill"
        }
    }
}

private extension JobOutcomePresentation {
    var activityColor: Color { visualStatus.activityColor }
    var activitySymbol: String { visualStatus.activitySymbol }
}
