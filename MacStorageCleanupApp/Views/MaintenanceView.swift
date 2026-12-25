import SwiftUI

/// The maintenance catalog: look first, then act, one job at a time.
///
/// There is deliberately no "run everything" button. Each job costs the user something
/// different, and a single click that does all six hides which of those costs was paid.
struct MaintenanceView: View {
    @StateObject private var service = MaintenanceService.shared
    @State private var expandedTasks: Set<MaintenanceTaskID> = []
    @State private var confirmingTask: MaintenanceTaskID?
    @State private var isChoosingLanguages = false

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    summary

                    ForEach(MaintenanceService.catalog) { task in
                        MaintenanceTaskRow(
                            task: task,
                            report: service.reports[task.id],
                            result: service.results[task.id],
                            isRunning: service.runningTask == task.id,
                            isExpanded: expandedTasks.contains(task.id),
                            onInspect: { Task { await service.inspect(task.id) } },
                            onToggleDetail: { toggleDetail(task.id) },
                            onRun: { confirmingTask = task.id },
                            onChooseLanguages: task.id == .languageFiles ? { isChoosingLanguages = true } : nil
                        )
                        .overlay(alignment: .top) { Theme.line.frame(height: 1) }
                        .padding(.horizontal, Theme.Spacing.page)
                    }
                }
                .padding(.bottom, Theme.Spacing.page)
            }
        }
        .font(Theme.Typeface.body)
        .foregroundColor(Theme.ink)
        .background(Theme.background)
        .confirmationDialog(
            confirmationTitle,
            isPresented: Binding(
                get: { confirmingTask != nil },
                set: { if !$0 { confirmingTask = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let id = confirmingTask {
                Button("Run", role: .destructive) {
                    confirmingTask = nil
                    Task { await service.run(id) }
                }
            }
            Button("Cancel", role: .cancel) { confirmingTask = nil }
        } message: {
            if let id = confirmingTask {
                if id == .languageFiles {
                    Text("Keeping: \(LanguagePicker.names(service.keptLanguages)). \(MaintenanceService.task(id).cost)")
                } else {
                    Text(MaintenanceService.task(id).cost)
                }
            }
        }
        .sheet(isPresented: $isChoosingLanguages) {
            LanguagePicker(service: service)
        }
        .task {
            // Inspection only reads, so it can run on arrival without asking.
            if service.reports.isEmpty {
                await service.inspectAll()
            }
        }
    }

    private var confirmationTitle: String {
        guard let id = confirmingTask else { return "" }
        let task = MaintenanceService.task(id)
        let report = service.reports[id]
        let count = report?.itemCount ?? 0
        return "\(task.title): \(count) item\(count == 1 ? "" : "s")"
    }

    private func toggleDetail(_ id: MaintenanceTaskID) {
        if expandedTasks.contains(id) {
            expandedTasks.remove(id)
        } else {
            expandedTasks.insert(id)
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("Maintenance")
                .font(Theme.Typeface.screenTitle)

            Spacer()

            if service.isInspecting {
                ProgressView()
                    .controlSize(.small)
            }

            Button("Check again") {
                Task { await service.inspectAll() }
            }
            .disabled(service.isInspecting || service.runningTask != nil)
        }
        .padding(.horizontal, Theme.Spacing.page)
        .padding(.top, Theme.Spacing.headerTop)
        .frame(minHeight: 36)
    }

    /// Jobs with something for the user to act on. A DNS flush is always available, so it
    /// is not a finding, and audit-only jobs cannot be acted on here.
    private var actionableCount: Int {
        service.reports.values.filter {
            !$0.isEmpty && $0.taskID != .dnsCache && !MaintenanceService.task($0.taskID).isAuditOnly
        }.count
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(headline)
                .font(Theme.Typeface.headline)
            Text("Most jobs stay inside your own Library. Unused Languages edits installed apps, and only the DNS flush asks for administrator rights.")
                .font(Theme.Typeface.subheadline)
                .foregroundColor(Theme.mute)
                .fixedSize(horizontal: false, vertical: true)

            if service.isDryRun {
                Label(
                    "Debug mode is on — these jobs report what they would do and change nothing.",
                    systemImage: "ladybug"
                )
                .font(Theme.Typeface.caption)
                .foregroundColor(Theme.regenerates)
            }
        }
        .padding(.horizontal, Theme.Spacing.page)
        .padding(.top, Theme.Spacing.heroTop)
        .padding(.bottom, 24)
    }

    private var headline: String {
        if service.isInspecting { return "Checking your Mac…" }
        switch actionableCount {
        case 0: return "Nothing needs tidying"
        case 1: return "1 job found something to tidy"
        default: return "\(actionableCount) jobs found something to tidy"
        }
    }
}

/// One job, with whatever is currently known about it.
private struct MaintenanceTaskRow: View {
    let task: MaintenanceTask
    let report: MaintenanceReport?
    let result: MaintenanceResult?
    let isRunning: Bool
    let isExpanded: Bool
    let onInspect: () -> Void
    let onToggleDetail: () -> Void
    let onRun: () -> Void
    let onChooseLanguages: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(task.title)
                        .font(Theme.Typeface.group)
                    Text(task.summary)
                        .foregroundColor(Theme.mute)
                        .fixedSize(horizontal: false, vertical: true)
                    RiskMarker(level: task.risk)
                        .font(Theme.Typeface.caption)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                statusLine
                    .frame(width: 180, alignment: .leading)

                actionArea
                    .frame(width: 92, alignment: .trailing)
            }

            if onChooseLanguages != nil || report?.findings.isEmpty == false {
                HStack(spacing: 16) {
                    if let report, !report.findings.isEmpty {
                        Button(isExpanded ? "Hide the list" : "Show what was found", action: onToggleDetail)
                    }
                    if let onChooseLanguages {
                        Button("Choose languages to keep…", action: onChooseLanguages)
                            .disabled(isRunning)
                    }
                }
                .buttonStyle(.link)
                .font(Theme.Typeface.caption)
            }

            if let result, !result.failures.isEmpty {
                ForEach(result.failures, id: \.self) { failure in
                    Text(failure)
                        .font(Theme.Typeface.caption)
                        .foregroundColor(Theme.mute)
                        .textSelection(.enabled)
                }
            }

            if isExpanded, let report, !report.findings.isEmpty {
                detailList(report)
            }
        }
        .padding(.vertical, 16)
    }

    @ViewBuilder
    private var actionArea: some View {
        if isRunning {
            ProgressView()
                .controlSize(.small)
        } else if task.isAuditOnly && report != nil {
            Text("Report only")
                .foregroundColor(Theme.mute)
        } else if let report, !report.isEmpty {
            Button("Run", action: onRun)
                .buttonStyle(.borderedProminent)
                .accessibilityLabel("Run \(task.title)")
        } else {
            Button("Check", action: onInspect)
                .accessibilityLabel("Check \(task.title)")
        }
    }

    @ViewBuilder
    private var statusLine: some View {
        if let result {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: result.failures.isEmpty ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundColor(result.failures.isEmpty ? Theme.safe : Theme.regenerates)
                Text(resultSummary(result))
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else if let report {
            Text(reportSummary(report))
                .foregroundColor(report.isEmpty ? Theme.mute : Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text(task.isExpensive ? "Not checked yet. This one takes a while." : "Not checked yet.")
                .foregroundColor(Theme.mute)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func detailList(_ report: MaintenanceReport) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            // A card is not a file browser: the first twenty answer "is this what I think
            // it is", and the count carries the rest.
            ForEach(report.findings.prefix(20)) { finding in
                HStack {
                    Text(finding.label)
                        .font(Theme.Typeface.caption)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    if finding.bytes > 0 {
                        Text(ByteCountFormatter.string(fromByteCount: finding.bytes, countStyle: .file))
                            .font(Theme.Typeface.caption)
                            .foregroundColor(Theme.mute)
                    }
                }
            }
            if report.findings.count > 20 {
                Text("and \(report.findings.count - 20) more")
                    .font(.caption2)
                    .foregroundColor(Theme.mute)
            }
        }
        .padding(.leading, 12)
    }

    private func reportSummary(_ report: MaintenanceReport) -> String {
        if report.isEmpty {
            return report.note ?? "Nothing to do."
        }
        // A job with nothing to list, like a flush, has no count worth stating.
        if report.findings.isEmpty && report.databaseURL == nil, let note = report.note {
            return note
        }
        var line = "\(report.itemCount) item\(report.itemCount == 1 ? "" : "s")"
        if report.reclaimableBytes > 0 {
            line += " · \(ByteCountFormatter.string(fromByteCount: report.reclaimableBytes, countStyle: .file))"
        }
        if let note = report.note {
            line += " · \(note)"
        }
        return line
    }

    private func resultSummary(_ result: MaintenanceResult) -> String {
        if result.taskID == .dnsCache {
            if result.wasDryRun { return "Debug mode: would have flushed the DNS cache." }
            return result.failures.isEmpty ? "DNS cache flushed." : "Could not flush the DNS cache:"
        }
        if result.wasDryRun {
            return "Debug mode: would have handled \(result.itemsHandled) item\(result.itemsHandled == 1 ? "" : "s")."
        }
        let freed = ByteCountFormatter.string(fromByteCount: result.bytesFreed, countStyle: .file)
        let base = "Handled \(result.itemsHandled) item\(result.itemsHandled == 1 ? "" : "s"), freed \(freed)."
        return result.failures.isEmpty ? base : base + " Some items could not be removed:"
    }
}

/// Which languages the language cleanup keeps.
private struct LanguagePicker: View {
    @ObservedObject var service: MaintenanceService
    @Environment(\.dismiss) private var dismiss
    @State private var available: [String] = []
    @State private var kept: Set<String> = []

    static func name(_ code: String) -> String {
        Locale.current.localizedString(forLanguageCode: code) ?? code
    }

    static func names(_ codes: Set<String>) -> String {
        codes.map(name).sorted().joined(separator: ", ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Languages to keep")
                .font(.headline)
            Text("Everything unchecked is removed. Regional variants go with their language.")
                .font(.caption)
                .foregroundColor(.secondary)

            List(available, id: \.self) { code in
                Toggle(Self.name(code), isOn: Binding(
                    get: { kept.contains(code) },
                    set: { if $0 { kept.insert(code) } else { kept.remove(code) } }
                ))
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
                    service.setKeptLanguages(kept)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(kept.isEmpty)
            }
        }
        .padding()
        .frame(width: 360, height: 460)
        .task {
            kept = service.keptLanguages
            let found = await service.availableLanguages().union(kept)
            available = found.sorted { Self.name($0).localizedCompare(Self.name($1)) == .orderedAscending }
        }
    }
}

#Preview {
    MaintenanceView()
        .frame(width: 720, height: 600)
}
