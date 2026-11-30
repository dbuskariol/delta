import DeltaCore
import SwiftUI

struct RowFact: View {
    var symbol: String
    var title: String
    var value: String

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 18, height: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.caption.weight(.semibold))
                    .lineLimit(2)
                    .truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}


struct PageScaffold<Actions: View, Content: View>: View {
    var title: String
    var subtitle: String
    @ViewBuilder var actions: Actions
    @ViewBuilder var content: Content

    init(
        title: String,
        subtitle: String,
        @ViewBuilder actions: () -> Actions = { EmptyView() },
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.actions = actions()
        self.content = content()
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(title)
                            .font(.system(size: 28, weight: .semibold, design: .rounded))
                        Text(subtitle)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    actions
                }
                content
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 22)
            .frame(maxWidth: 1080, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(DeltaTheme.background)
    }
}

struct SheetScaffold<Content: View>: View {
    var title: String
    var subtitle: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.title2.weight(.semibold))
                Text(subtitle)
                    .foregroundStyle(.secondary)
            }
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    content
                }
                .padding(.vertical, 2)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(22)
        .frame(width: ModalMetrics.sheetWidth, alignment: .topLeading)
    }
}

struct SheetFormSection<Content: View>: View {
    var title: String
    var subtitle: String
    var symbol: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .background(DeltaTheme.badge)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.headline)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Divider()
            VStack(alignment: .leading, spacing: 12) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DeltaTheme.badge.opacity(0.35))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(DeltaTheme.border, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

enum ModalMetrics {
    static let sheetWidth: CGFloat = 760
    static let sheetHeight: CGFloat = 720
    static let compactDestinationSheetHeight: CGFloat = 500
    static let labelWidth: CGFloat = 154
    static let contentWidth: CGFloat = 520
    static let primaryControlWidth: CGFloat = 500
}

let rowFactColumns = [
    GridItem(.adaptive(minimum: 180), spacing: 16, alignment: .leading)
]

let modalOptionColumns = [
    GridItem(.flexible(minimum: 190), spacing: 16, alignment: .leading),
    GridItem(.flexible(minimum: 190), spacing: 16, alignment: .leading)
]

let modalRetentionColumns = [
    GridItem(.adaptive(minimum: 145), spacing: 12, alignment: .leading)
]

struct Card<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(DeltaTheme.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(DeltaTheme.border, lineWidth: 1)
            )
    }
}


struct FieldRow<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Text(title)
                .foregroundStyle(.secondary)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: ModalMetrics.labelWidth, alignment: .leading)
                .padding(.top, 5)
            content
                .frame(width: ModalMetrics.contentWidth, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ExclusionPatternEditor: View {
    @Binding var text: String

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 6)
                .fill(Color(nsColor: .textBackgroundColor).opacity(0.18))
            TextEditor(text: $text)
                .font(.system(.caption, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .frame(height: 84)
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("One path or pattern per line")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.top, 9)
                    .padding(.leading, 10)
                    .allowsHitTesting(false)
            }
        }
        .frame(height: 84)
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(DeltaTheme.border, lineWidth: 1)
        )
    }
}

struct SheetActions<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        HStack {
            Spacer()
            content
        }
        .padding(.top, 4)
    }
}

struct SectionHeader: View {
    var title: String

    var body: some View {
        Text(title)
            .font(.headline)
            .padding(.top, 4)
    }
}

struct StatPanel: View {
    var title: String
    var value: String
    var symbol: String

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 9) {
                Image(systemName: symbol)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.system(size: 28, weight: .semibold, design: .rounded))
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct ActiveOperationBanner: View {
    var operation: ActiveOperation
    var progress: ResticProgressSnapshot?
    var progressFraction: Double?
    var latestMessage: String?
    var stopRequest: ResticRunStopReason?
    var onPause: (() -> Void)?
    var onCancel: () -> Void

    var body: some View {
        Card {
            HStack(alignment: .top, spacing: 14) {
                StatusIcon(symbol: operation.kind.statusSymbol, color: .blue)
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(operation.title)
                            .font(.headline)
                        StateBadge(text: operation.kind == .backup ? "Backup Running" : "Running", color: .blue)
                    }
                    Text(operation.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    InlineBackupProgress(
                        progress: progress,
                        progressFraction: progressFraction,
                        latestMessage: latestMessage,
                        stopRequest: stopRequest
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                ActiveOperationControls(
                    stopRequest: stopRequest,
                    onPause: onPause,
                    onCancel: onCancel
                )
            }
        }
    }
}

struct InlineBackupProgress: View {
    var progress: ResticProgressSnapshot?
    var progressFraction: Double?
    var latestMessage: String?
    var stopRequest: ResticRunStopReason?
    var onPause: (() -> Void)?
    var onCancel: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let progressFraction {
                ProgressView(value: progressFraction, total: 1)
                    .progressViewStyle(.linear)
                    .controlSize(.small)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("Estimated backup progress")
                    .accessibilityValue("\(Int(progressFraction * 100)) percent")
            } else {
                ProgressView()
                    .progressViewStyle(.linear)
                    .controlSize(.small)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("Backup progress")
                    .accessibilityValue("Scanning")
            }
            Text(statusText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            if onPause != nil || onCancel != nil {
                ActiveOperationControls(
                    stopRequest: stopRequest,
                    onPause: onPause,
                    onCancel: onCancel
                )
            }
        }
        .padding(10)
        .background(DeltaTheme.badge.opacity(0.65))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .help("Estimated progress is stabilized while Delta discovers source files. The processed-file counter shows the current backup work.")
    }

    private var statusText: String {
        if let displayMessage = progress?.displayMessage, !displayMessage.isEmpty {
            return displayMessage
        }
        if let latestMessage, !latestMessage.isEmpty {
            return latestMessage
        }
        return "Scanning sources and preparing backup data..."
    }
}

struct PausedBackupNotice: View {
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "pause.circle")
                .foregroundStyle(.orange)
            Text("Backup paused. Resume continues from data already saved in the destination.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.10))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

struct ActiveOperationControls: View {
    var stopRequest: ResticRunStopReason?
    var onPause: (() -> Void)?
    var onCancel: (() -> Void)?

    var body: some View {
        HStack(spacing: 8) {
            if let stopRequest {
                Label(stopRequest == .pause ? "Pausing" : "Cancelling", systemImage: "hourglass")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .fixedSize()
            } else {
                if let onPause {
                    Button {
                        onPause()
                    } label: {
                        Label("Pause", systemImage: "pause.fill")
                    }
                    .controlSize(.small)
                    .buttonStyle(.bordered)
                    .fixedSize()
                    .help("Pause this backup. Run it again to continue from saved backup data.")
                }
                if let onCancel {
                    Button(role: .destructive) {
                        onCancel()
                    } label: {
                        Label("Cancel", systemImage: "xmark")
                    }
                    .controlSize(.small)
                    .buttonStyle(.bordered)
                    .fixedSize()
                    .help("Stop the current job safely.")
                }
            }
        }
    }
}

struct EmptyStateView: View {
    var symbol: String
    var title: String
    var message: String
    var actionTitle: String?
    var action: (() -> Void)?

    init(
        symbol: String,
        title: String,
        message: String,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.symbol = symbol
        self.title = title
        self.message = message
        self.actionTitle = actionTitle
        self.action = action
    }

    var body: some View {
        Card {
            VStack(spacing: 13) {
                Image(systemName: symbol)
                    .font(.system(size: 28, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 58, height: 58)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                Text(title)
                    .font(.title2.weight(.semibold))
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 420)
                if let actionTitle, let action {
                    Button(actionTitle, action: action)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                }
            }
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 220)
        }
    }
}

struct StatusIcon: View {
    var symbol: String
    var color: Color

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 16, weight: .semibold))
            .frame(width: 34, height: 34)
            .background(color.opacity(0.14))
            .foregroundStyle(color)
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

struct StatusPill: View {
    var outcome: JobOutcomePresentation

    init(status: JobStatus) {
        outcome = JobOutcomePresentation(status: status)
    }

    init(outcome: JobOutcomePresentation) {
        self.outcome = outcome
    }

    var body: some View {
        StateBadge(text: outcome.displayName, color: color)
    }

    private var color: Color {
        switch outcome.visualStatus {
        case .succeeded: .green
        case .warning: .orange
        case .failed: .red
        case .running: .blue
        case .queued: .secondary
        case .cancelled: .gray
        }
    }
}

struct StateBadge: View {
    var text: String
    var color: Color

    var body: some View {
        Text(text)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(color.opacity(0.16))
            .foregroundStyle(color)
            .clipShape(Capsule())
    }
}

struct InlineWarning: View {
    var symbol: String
    var title: String
    var message: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .background(.orange.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

struct BackupRunSummaryLine: View {
    var job: JobRun
    var outcome: JobOutcomePresentation?

    init(job: JobRun, outcome: JobOutcomePresentation? = nil) {
        self.job = job
        self.outcome = outcome
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if let summary {
                BackupSummaryMetricRow(summary: summary)
            } else if let summaryText {
                Text(summaryText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            if let detailText = effectiveOutcome.detailText {
                Label(detailText, systemImage: "checkmark.shield")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var effectiveOutcome: JobOutcomePresentation {
        outcome ?? JobOutcomePresentation(status: job.status)
    }

    private var summary: ResticBackupSummary? {
        guard job.kind == .backup else {
            return nil
        }
        return job.backupSummary ?? ResticLogFormatter.backupSummary(from: job.message)
    }

    private var summaryText: String? {
        guard job.kind == .backup else {
            return nil
        }
        guard let message = job.message, !message.isEmpty else {
            return nil
        }
        if message.localizedCaseInsensitiveContains("paused") {
            return message
        }
        if message.localizedCaseInsensitiveContains("backup summary") || message.localizedCaseInsensitiveContains("no changes detected") {
            return message
                .replacingOccurrences(of: "Backup summary · ", with: "")
                .replacingOccurrences(of: "No changes detected · ", with: "")
        }
        return nil
    }
}

struct BackupSummaryMetricRow: View {
    var summary: ResticBackupSummary

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                ForEach(metrics) { metric in
                    BackupSummaryMetricPill(metric: metric)
                }
            }
            Text(summary.conciseText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .help(summary.detailedText)
    }

    private var metrics: [BackupSummaryMetric] {
        var items = [
            BackupSummaryMetric(title: "New", value: summary.filesNew.formatted()),
            BackupSummaryMetric(title: "Changed", value: summary.filesChanged.formatted())
        ]
        if summary.hasChanges, let dataAdded = summary.dataAdded, dataAdded > 0 {
            items.append(
                BackupSummaryMetric(
                    title: "Added",
                    value: ByteCountFormatter.string(fromByteCount: dataAdded, countStyle: .file)
                )
            )
        } else if summary.totalBytesProcessed > 0 {
            items.append(
                BackupSummaryMetric(
                    title: "Checked",
                    value: ByteCountFormatter.string(fromByteCount: summary.totalBytesProcessed, countStyle: .file)
                )
            )
        } else {
            let fileCount = summary.totalFilesProcessed > 0 ? summary.totalFilesProcessed : summary.filesUnmodified
            if fileCount > 0 {
                items.append(BackupSummaryMetric(title: "Checked", value: fileCount.formatted()))
            }
        }
        return items
    }
}

struct BackupSummaryMetric: Identifiable {
    var id: String { title }
    var title: String
    var value: String
}

struct BackupSummaryMetricPill: View {
    var metric: BackupSummaryMetric

    var body: some View {
        HStack(spacing: 4) {
            Text(metric.value)
                .fontWeight(.semibold)
                .foregroundStyle(.primary)
                .monospacedDigit()
            Text(metric.title.lowercased())
                .foregroundStyle(.secondary)
        }
        .font(.caption)
        .lineLimit(1)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(DeltaTheme.badge.opacity(0.85))
        .clipShape(Capsule())
    }
}

struct EventRow: View {
    var event: EventLog

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: event.level == .error ? "exclamationmark.triangle" : "info.circle")
                .foregroundStyle(event.level == .error ? .red : .secondary)
            Text(event.message)
            Spacer()
            Text(event.createdAt.formatted(date: .omitted, time: .shortened))
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
    }
}

struct CompactEmptyRow: View {
    var text: String

    var body: some View {
        Text(text)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)
    }
}

enum DeltaTheme {
    static let background = Color(nsColor: .windowBackgroundColor)
    static let panel = Color(nsColor: .controlBackgroundColor)
    static let border = Color(nsColor: .separatorColor).opacity(0.45)
    static let badge = Color(nsColor: .tertiarySystemFill)
    static let logPaneBackground = Color(nsColor: .textBackgroundColor).opacity(0.16)
    static let statColumns = [
        GridItem(.adaptive(minimum: 190), spacing: 12)
    ]
}

private extension JobKind {
    var statusSymbol: String {
        switch self {
        case .initializeRepository:
            return "shippingbox.and.arrow.backward"
        case .backup:
            return "arrow.triangle.2.circlepath"
        case .restore:
            return "arrow.uturn.backward.circle"
        case .check:
            return "checkmark.shield"
        case .prune:
            return "scissors"
        }
    }
}
