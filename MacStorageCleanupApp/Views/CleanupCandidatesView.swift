import SwiftUI

/// One traffic-light dot. Size is the only thing that varies between a row and a heading.
struct RiskDot: View {
    let level: CleanupCandidateData.RiskLevel
    var diameter: CGFloat = 8

    var body: some View {
        Circle()
            .fill(level.color)
            .frame(width: diameter, height: diameter)
            // A ring keeps yellow and green apart for a red-green colour-blind viewer,
            // and keeps any dot visible against both light and dark backgrounds.
            .overlay(Circle().strokeBorder(Color.primary.opacity(0.25), lineWidth: 0.5))
            .help("\(level.label) — \(level.explanation)")
            .accessibilityLabel(level.label)
    }
}

/// Widths shared by the column headings and every row, so they stay lined up.
private enum Column {
    static let checkbox: CGFloat = 28
    static let risk: CGFloat = 140
    static let selected: CGFloat = 90
    static let size: CGFloat = 90
    static let drillDown: CGFloat = 24
}

private func formatBytes(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}

/// A square checkbox with the mixed state that the system checkbox lacks on macOS 13.
struct SelectionBox: View {
    enum State { case off, mixed, on }

    let state: State
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: 4)
                    .fill(state == .off ? Color.clear : Theme.accent)
                RoundedRectangle(cornerRadius: 4)
                    .strokeBorder(state == .off ? Theme.mute : Theme.accent, lineWidth: 1.5)
                if state != .off {
                    Image(systemName: state == .on ? "checkmark" : "minus")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.white)
                }
            }
            .frame(width: 16, height: 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
        .accessibilityValue(state == .on ? "checked" : state == .mixed ? "mixed" : "unchecked")
    }
}

struct CleanupCandidatesView: View {
    @StateObject private var viewModel: CleanupCandidatesViewModel
    @ObservedObject var storageViewModel: StorageViewModel
    @State private var showingFilters = false
    @State private var showingPreview = false
    @State private var expandedGroups: Set<String> = []
    @State private var hasInitializedGroupExpansion = false
    @State private var showingProjectFoldersPrompt = false
    /// Mirrors the stored folders so the shortcut's label updates as soon as they change.
    @State private var projectFolders: [String] = PreferencesService.shared.projectFolders

    init(category: CleanupCandidateData.CleanupCategoryType, storageViewModel: StorageViewModel) {
        _viewModel = StateObject(wrappedValue: CleanupCandidatesViewModel(category: category))
        self.storageViewModel = storageViewModel
    }

    private var isLeftovers: Bool { viewModel.selectedCategory == .leftovers }
    private var hasResults: Bool { !viewModel.isLoading && !viewModel.candidates.isEmpty }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                headerView

                if viewModel.isLoading {
                    loadingView
                } else if viewModel.candidates.isEmpty {
                    firstScanView
                } else {
                    resultsView
                    footerView
                }
            }
            .font(Theme.Typeface.body)
            .foregroundColor(Theme.ink)
            .background(Theme.background)
            .sheet(isPresented: $showingPreview) {
                CleanupPreviewView(selectedFiles: viewModel.selectedFiles) { cleanedPaths in
                    // Remove cleaned files from list instantly
                    viewModel.removeCleanedFiles(cleanedPaths)
                    // Refresh disk space
                    Task {
                        await storageViewModel.refreshDiskSpace()
                    }
                }
            }
        }
        .sheet(isPresented: $showingProjectFoldersPrompt) {
            ProjectFoldersPrompt(initialFolders: projectFolders) { chosen in
                let preferences = PreferencesService.shared
                // Recorded even when declined: that is an answer, and re-asking on every
                // scan would be worse than guessing.
                preferences.hasPromptedForProjectFolders = true

                if let chosen {
                    preferences.projectFolders = chosen
                    projectFolders = chosen
                }

                // Pins decide which rows are pre-ticked, so a change has to re-scan —
                // except on a first run that was declined, where there is nothing yet.
                if chosen != nil || viewModel.candidates.isEmpty {
                    Task { await viewModel.loadCandidates() }
                }
            }
        }
        .task { await storageViewModel.refreshDiskSpace() }
    }

    // MARK: - Header

    private var headerView: some View {
        HStack(spacing: 8) {
            Text(isLeftovers ? "Leftovers" : "Cleanup")
                .font(Theme.Typeface.screenTitle)

            Spacer()

            if hasResults {
                TextField("Search", text: $viewModel.searchText)
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 100, maxWidth: 190)
                    .accessibilityLabel("Search items")

                Menu("Sort") {
                    Picker("Sort By", selection: $viewModel.sortBy) {
                        ForEach(CleanupCandidatesViewModel.SortOption.allCases, id: \.self) { option in
                            Text(option.displayName).tag(option)
                        }
                    }

                    Divider()

                    Toggle("Ascending", isOn: $viewModel.sortAscending)
                }
                .fixedSize()

                Button("Filter") { showingFilters.toggle() }
                    .popover(isPresented: $showingFilters) {
                        FilterPopoverView(viewModel: viewModel)
                    }

                // Re-run the scan. Sizes and pins go stale as soon as a build runs or a
                // cleanup completes.
                Button("Rescan") { startScan() }
                    .keyboardShortcut("r", modifiers: .command)
                    .help("Scan again (⌘R)")
            }
        }
        .padding(.horizontal, Theme.Spacing.page)
        .padding(.top, Theme.Spacing.headerTop)
        .frame(minHeight: 36)
    }

    // MARK: - Disk

    private var volumeName: String {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        return (try? home.resourceValues(forKeys: [.volumeNameKey]))?.volumeName ?? "Macintosh HD"
    }

    private var diskCaption: some View {
        HStack {
            Text("\(volumeName), \(storageViewModel.formattedTotalCapacity)")
            Spacer()
            freeSpaceText
        }
        .font(Theme.Typeface.caption)
        .foregroundColor(Theme.mute)
        .monospacedDigit()
    }

    private var freeSpaceText: Text {
        let now = Text(storageViewModel.formattedAvailableSpace).fontWeight(.semibold).foregroundColor(Theme.ink)
            + Text(" free now")
        let selected = selectedTotal
        guard hasResults, selected > 0 else { return now }

        // Items moved to the Trash keep their space until it is emptied.
        let suffix = PreferencesService.shared.moveToTrashByDefault
            ? " after cleanup and emptying the Trash"
            : " after cleanup"
        return now
            + Text(", ")
            + Text(formatBytes(storageViewModel.availableSpace + selected))
                .fontWeight(.semibold).foregroundColor(Theme.accentText)
            + Text(suffix)
    }

    // MARK: - Results

    /// Everything ticked, including rows a search or filter is hiding: this is what the
    /// review sheet will list.
    private var selectedTotal: Int64 {
        viewModel.selectedFiles.reduce(0) { $0 + $1.size }
    }

    private var foundTotal: Int64 {
        viewModel.candidates.reduce(0) { $0 + $1.size }
    }

    /// One block per group heading, largest first.
    private var blocks: [DiskBlock] {
        viewModel.groupedCandidates
            .filter { !$0.label.isEmpty }
            .map { group in
                DiskBlock(
                    id: group.label,
                    size: group.items.reduce(0) { $0 + $1.size },
                    selected: viewModel.selectedSize(inGroup: group.label)
                )
            }
            .sorted { $0.size > $1.size }
    }

    private var heroView: some View {
        let selected = selectedTotal
        let tickedCount = viewModel.selectedFiles.count

        return VStack(alignment: .leading, spacing: 0) {
            Text(selected > 0
                 ? "\(formatBytes(selected)) ready to remove"
                 : "\(formatBytes(foundTotal)) can be removed")
                .font(Theme.Typeface.headline)
                .monospacedDigit()

            Text(tickedCount == 0
                 ? "Tick what you want to clear, or click a block below."
                 : "\(tickedCount) of \(viewModel.candidates.count) items are ticked, out of \(formatBytes(foundTotal)) found."
                    + (isLeftovers ? "" : " Anything your projects still use stays unticked."))
                .font(Theme.Typeface.subheadline)
                .foregroundColor(Theme.mute)
                .padding(.top, 6)

            diskCaption
                .padding(.top, 24)

            DiskBar(
                total: storageViewModel.totalCapacity,
                used: storageViewModel.usedSpace,
                found: foundTotal,
                selected: selected,
                blocks: blocks,
                onToggle: { viewModel.toggleGroupSelection($0.id) }
            )
            .padding(.top, 8)
        }
        .padding(.horizontal, Theme.Spacing.page)
        .padding(.top, Theme.Spacing.heroTop)
        .padding(.bottom, Theme.Spacing.heroBottom)
    }

    private var resultsView: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                heroView

                if viewModel.filteredCandidates.isEmpty {
                    noMatchesView
                } else {
                    columnHeadings

                    ForEach(viewModel.groupedCandidates, id: \.label) { group in
                        if group.label.isEmpty {
                            candidateRows(for: group.items)
                        } else {
                            Section {
                                if expandedGroups.contains(group.label) {
                                    candidateRows(for: group.items)
                                }
                            } header: {
                                groupHeader(label: group.label, items: group.items)
                            }
                        }
                    }
                }
            }
        }
        .onAppear { initializeGroupExpansionIfNeeded() }
        .onChange(of: viewModel.groupedCandidates.map(\.label)) { _ in
            initializeGroupExpansionIfNeeded()
        }
    }

    private var columnHeadings: some View {
        HStack(spacing: 0) {
            SelectionBox(
                state: viewModel.allSelected ? .on : viewModel.selectedCount > 0 ? .mixed : .off,
                label: viewModel.allSelected ? "Deselect all items" : "Select all items",
                action: { viewModel.toggleSelectAll() }
            )
            .frame(width: Column.checkbox, alignment: .leading)

            Text("Item").frame(maxWidth: .infinity, alignment: .leading)
            Text("If you remove it").frame(width: Column.risk, alignment: .leading)
            Text("Selected").frame(width: Column.selected, alignment: .trailing)
            Text("Size").frame(width: Column.size, alignment: .trailing)
            Color.clear.frame(width: Column.drillDown, height: 1)
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundColor(Theme.mute)
        .padding(.vertical, 7)
        .overlay(alignment: .bottom) { Theme.line.frame(height: 1) }
        .padding(.horizontal, Theme.Spacing.page)
    }

    /// Defaults the first group to expanded and all others to collapsed, but only the
    /// first time groups become available for this scan (so user toggles aren't reset
    /// on every unrelated view update).
    private func initializeGroupExpansionIfNeeded() {
        guard !hasInitializedGroupExpansion else { return }
        let labels = viewModel.groupedCandidates.map(\.label).filter { !$0.isEmpty }
        guard !labels.isEmpty else { return }

        if let firstLabel = labels.first {
            expandedGroups = [firstLabel]
        }
        hasInitializedGroupExpansion = true
    }

    private func candidateRows(for items: [CleanupCandidateData]) -> some View {
        ForEach(items) { candidate in
            HStack(spacing: 0) {
                CleanupCandidateRowView(
                    candidate: candidate,
                    onToggle: { viewModel.toggleSelection(for: candidate) }
                )

                // Drill-down button
                NavigationLink(destination: CandidateDetailView(candidate: candidate, viewModel: viewModel)) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10))
                        .foregroundColor(Theme.mute)
                        .frame(width: Column.drillDown, height: 30, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Details for \(candidate.name)")
            }
            .overlay(alignment: .bottom) { Theme.line.frame(height: 1) }
            .padding(.horizontal, Theme.Spacing.page)
        }
    }

    private func groupHeader(label: String, items: [CleanupCandidateData]) -> some View {
        let totalSize = items.reduce(Int64(0)) { $0 + $1.size }
        let isExpanded = expandedGroups.contains(label)
        let isFullySelected = viewModel.isGroupFullySelected(label)
        let isPartiallySelected = viewModel.isGroupPartiallySelected(label)
        let selectedSize = viewModel.selectedSize(inGroup: label)

        return HStack(spacing: 0) {
            // Select the whole group. Its own button, so ticking a group never
            // collapses it and expanding never changes the selection.
            SelectionBox(
                state: isFullySelected ? .on : isPartiallySelected ? .mixed : .off,
                label: isFullySelected ? "Deselect everything in \(label)" : "Select everything in \(label)",
                action: { viewModel.toggleGroupSelection(label) }
            )
            .frame(width: Column.checkbox, alignment: .leading)

            Button(action: { toggleGroupExpansion(label) }) {
                HStack(spacing: 0) {
                    HStack(spacing: 8) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(Theme.mute)
                            .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        Text(label)
                            .font(Theme.Typeface.group)
                            .lineLimit(1)
                        Text("\(items.count)")
                            .foregroundColor(Theme.mute)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    RiskMarker(level: viewModel.riskLevel(inGroup: label))
                        .frame(width: Column.risk, alignment: .leading)

                    // Once something in the group is ticked, show what that adds up to —
                    // that is the number the user is deciding about.
                    Text(selectedSize > 0 ? formatBytes(selectedSize) : "")
                        .fontWeight(.semibold)
                        .foregroundColor(Theme.accentText)
                        .frame(width: Column.selected, alignment: .trailing)

                    Text(formatBytes(totalSize))
                        .frame(width: Column.size, alignment: .trailing)

                    Color.clear.frame(width: Column.drillDown, height: 1)
                }
                .monospacedDigit()
                .frame(minHeight: 38)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isExpanded ? "expanded" : "collapsed")
        }
        .overlay(alignment: .bottom) { Theme.line.frame(height: 1) }
        .padding(.horizontal, Theme.Spacing.page)
        .background(Theme.background)
    }

    private func toggleGroupExpansion(_ label: String) {
        if expandedGroups.contains(label) {
            expandedGroups.remove(label)
        } else {
            expandedGroups.insert(label)
        }
    }

    private var noMatchesView: some View {
        VStack(spacing: 10) {
            Text("No items found")
                .font(Theme.Typeface.group)
            Text("No cleanup candidates matched the current search or filters.")
                .foregroundColor(Theme.mute)
            Button("Clear Filters") {
                viewModel.clearFilters()
            }
        }
        .frame(maxWidth: .infinity)
        .padding(Theme.Spacing.page)
    }

    // MARK: - Before the first scan

    private var firstScanView: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(isLeftovers ? "Find what removed apps left behind" : "Find what’s safe to clear")
                        .font(.system(size: 40, weight: .semibold))
                        .fixedSize(horizontal: false, vertical: true)

                    Text((isLeftovers
                          ? "The scan looks under your Library for data belonging to apps that are no longer installed. "
                          : "The scan looks through app caches, old developer tools and simulators. ")
                         + "It only reads. Nothing is removed until you choose it.")
                        .font(.system(size: 15))
                        .foregroundColor(Theme.mute)
                        .frame(maxWidth: 560, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 10)

                    Button("Scan this Mac") { startScan() }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .keyboardShortcut(.defaultAction)
                        .padding(.top, 26)

                    diskCaption
                        .padding(.top, 52)
                    DiskBar(total: storageViewModel.totalCapacity, used: storageViewModel.usedSpace)
                        .padding(.top, 8)

                    Text("Every item tells you what removing it costs")
                        .font(Theme.Typeface.group)
                        .padding(.top, 44)
                        .padding(.bottom, 14)

                    HStack(alignment: .top, spacing: 28) {
                        riskExplanation(.safe, "Scratch data. Ticked for you.")
                        riskExplanation(.moderate, "Your tools download or rebuild it. Costs time, not work.")
                        riskExplanation(.risky, "Could remove a device, an install or your settings. Never ticked for you.")
                    }

                    if !isLeftovers {
                        projectFoldersShortcut
                            .padding(.top, 24)
                    }
                }
                .frame(maxWidth: 760, alignment: .leading)
                .padding(Theme.Spacing.page)
                .frame(maxWidth: .infinity)
                .frame(minHeight: geometry.size.height)
            }
        }
    }

    private func riskExplanation(_ level: CleanupCandidateData.RiskLevel, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            RiskMarker(level: level, showsText: false)
                .padding(.top, 3)
            VStack(alignment: .leading, spacing: 2) {
                Text(level.label)
                    .font(Theme.Typeface.group)
                Text(detail)
                    .foregroundColor(Theme.mute)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Project folders

    /// Opens the project folders picker from the page whose results depend on it.
    ///
    /// The label doubles as status: whether the app is reading real folders or falling
    /// back to guessing is exactly what decides if a pinned version is protected, so it
    /// belongs next to the rows rather than buried in Preferences.
    private var projectFoldersShortcut: some View {
        Button {
            showingProjectFoldersPrompt = true
        } label: {
            HStack(spacing: 4) {
                Image(systemName: projectFolders.isEmpty ? "folder.badge.questionmark" : "folder.fill")
                Text(projectFolders.isEmpty
                     ? "Guessing project folders"
                     : "\(projectFolders.count) project folder\(projectFolders.count == 1 ? "" : "s")")
            }
            .font(Theme.Typeface.caption)
        }
        .buttonStyle(.borderless)
        .foregroundColor(projectFolders.isEmpty ? Theme.regenerates : Theme.mute)
        .help(projectFolders.isEmpty
              ? "No folders set — the app guesses where your code lives, so a version pinned by a project it cannot find may be offered for deletion. Click to choose."
              : projectFolders.map { ($0 as NSString).abbreviatingWithTildeInPath }.joined(separator: "\n"))
    }

    // MARK: - Scanning

    private var loadingView: some View {
        VStack(spacing: 16) {
            RotatingMagnifierView()

            ProgressView(value: viewModel.loadingProgress, total: 1.0)
                .progressViewStyle(.linear)
                .frame(width: 300)

            Text(viewModel.loadingMessage.isEmpty ? "Scanning for caches..." : viewModel.loadingMessage)
                .font(Theme.Typeface.group)
                .foregroundColor(Theme.mute)

            Text("\(Int(viewModel.loadingProgress * 100))%")
                .font(Theme.Typeface.caption)
                .foregroundColor(Theme.mute)
                .monospacedDigit()

            Button("Cancel") {
                viewModel.cancelScan()
            }
            .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}

struct RotatingMagnifierView: View {
    @State private var isOrbiting = false
    private let orbitRadius: CGFloat = 20
    private let orbitSize: CGFloat = 24
    
    var body: some View {
        ZStack {
            Color.clear
                .frame(width: orbitRadius * 2 + orbitSize, height: orbitRadius * 2 + orbitSize)
            
            Image(systemName: "magnifyingglass")
                .font(.system(size: orbitSize))
                .foregroundColor(Theme.accent)
                // Counter-rotate so the glyph itself never spins, only its position orbits
                .rotationEffect(.degrees(isOrbiting ? -360 : 0))
                .offset(y: -orbitRadius)
        }
        .rotationEffect(.degrees(isOrbiting ? 360 : 0))
        .onAppear {
            withAnimation(.linear(duration: 1.6).repeatForever(autoreverses: false)) {
                isOrbiting = true
            }
        }
    }
}

private extension CleanupCandidatesView {
    /// Ask where the user's code lives before the first developer cache scan, since that
    /// scan's safety decisions depend on the answer. Only ever asked once.
    func startScan() {
        let preferences = PreferencesService.shared
        let shouldAsk = viewModel.selectedCategory == .caches
            && preferences.scanIncludeDeveloperCaches
            && !preferences.hasPromptedForProjectFolders

        if shouldAsk {
            showingProjectFoldersPrompt = true
            return
        }

        Task { await viewModel.loadCandidates() }
    }

    var footerView: some View {
        HStack(spacing: 16) {
            Text("You’ll review the full list before anything is removed.")
                .foregroundColor(Theme.mute)

            Spacer()

            if viewModel.selectedCategory == .caches {
                projectFoldersShortcut
            }

            Button(viewModel.selectedCount == 0
                   ? "Nothing selected"
                   : "Review and clean up \(formatBytes(selectedTotal))") {
                showingPreview = true
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(viewModel.selectedCount == 0)
        }
        .padding(.horizontal, Theme.Spacing.page)
        .padding(.vertical, 14)
        .background(Theme.background)
        .overlay(alignment: .top) { Theme.line.frame(height: 1) }
    }
}

struct CleanupCandidateRowView: View {
    let candidate: CleanupCandidateData
    let onToggle: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            SelectionBox(
                state: candidate.isSelected ? .on : .off,
                label: "Select \(candidate.name)",
                action: onToggle
            )
            .frame(width: Column.checkbox, alignment: .leading)

            VStack(alignment: .leading, spacing: 1) {
                Text(candidate.name)
                    .lineLimit(1)
                    .truncationMode(.middle)

                // Why this row is or is not checked — a superseded version, a pinned
                // one, or a path we could not read without Full Disk Access.
                HStack(spacing: 4) {
                    if let icon = noteIcon {
                        Image(systemName: icon)
                    }
                    Text(candidate.safetyNote ?? (candidate.path as NSString).abbreviatingWithTildeInPath)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .font(Theme.Typeface.caption)
                .foregroundColor(noteColor)
            }
            .padding(.leading, 18)
            .padding(.trailing, 16)
            .frame(maxWidth: .infinity, alignment: .leading)

            RiskMarker(level: candidate.riskLevel)
                .frame(width: Column.risk, alignment: .leading)

            Text(candidate.isSelected ? size : "")
                .fontWeight(.semibold)
                .foregroundColor(Theme.accentText)
                .frame(width: Column.selected, alignment: .trailing)

            Text(size)
                .frame(width: Column.size, alignment: .trailing)
                .help(candidate.isPartialSize ? "Measurement hit its time budget — the real size is larger" : "")
        }
        .monospacedDigit()
        .padding(.vertical, 7)
        .contentShape(Rectangle())
        .help("""
        \(candidate.name)
        Path: \(candidate.path)
        Size: \(candidate.formattedSize)
        Type: \(candidate.fileType.displayName)
        Last accessed: \(candidate.relativeAccessedDate)
        """)
        .contextMenu {
            Button(action: { showInFinder(path: candidate.path) }) {
                Label("Show in Finder", systemImage: "folder")
            }
        }
    }

    private var size: String {
        if candidate.needsFullDiskAccess { return "—" }
        return (candidate.isPartialSize ? "≥ " : "") + candidate.formattedSize
    }

    private var noteIcon: String? {
        if candidate.needsFullDiskAccess { return "lock.fill" }
        if !candidate.referencedBy.isEmpty { return "pin.fill" }
        if candidate.requiresAdmin { return "key.fill" }
        return nil
    }

    private var noteColor: Color {
        if candidate.needsFullDiskAccess || !candidate.referencedBy.isEmpty { return Theme.regenerates }
        return Theme.mute
    }

    private func showInFinder(path: String) {
        NSWorkspace.shared.selectFile(path, inFileViewerRootedAtPath: "")
    }
}

struct FilterPopoverView: View {
    @ObservedObject var viewModel: CleanupCandidatesViewModel
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Filters")
                .font(.headline)
            
            Divider()
            
            // File type filter
            VStack(alignment: .leading, spacing: 8) {
                Text("File Types")
                    .font(.subheadline)
                    .fontWeight(.medium)
                
                let fileTypes = Array(Set(viewModel.candidates.map { $0.fileType })).sorted { $0.displayName < $1.displayName }
                
                ForEach(fileTypes, id: \.self) { fileType in
                    Toggle(fileType.displayName, isOn: Binding(
                        get: { viewModel.selectedFileTypes.contains(fileType) },
                        set: { isOn in
                            if isOn {
                                viewModel.selectedFileTypes.insert(fileType)
                            } else {
                                viewModel.selectedFileTypes.remove(fileType)
                            }
                        }
                    ))
                    .toggleStyle(.checkbox)
                }
            }
            
            Divider()
            
            // Size filter
            VStack(alignment: .leading, spacing: 8) {
                Text("Minimum Size")
                    .font(.subheadline)
                    .fontWeight(.medium)
                
                Picker("", selection: $viewModel.minSize) {
                    Text("Any").tag(Int64(0))
                    Text("1 MB").tag(Int64(1_000_000))
                    Text("10 MB").tag(Int64(10_000_000))
                    Text("100 MB").tag(Int64(100_000_000))
                    Text("1 GB").tag(Int64(1_000_000_000))
                }
                .labelsHidden()
            }
            
            Divider()
            
            // Age filter (for old files)
            if viewModel.selectedCategory == .oldFiles {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Maximum Age")
                        .font(.subheadline)
                        .fontWeight(.medium)
                    
                    Picker("", selection: Binding(
                        get: { viewModel.maxAge ?? 0 },
                        set: { viewModel.maxAge = $0 > 0 ? $0 : nil }
                    )) {
                        Text("Any").tag(0)
                        Text("30 days").tag(30)
                        Text("90 days").tag(90)
                        Text("180 days").tag(180)
                        Text("1 year").tag(365)
                        Text("2 years").tag(730)
                    }
                    .labelsHidden()
                }
                
                Divider()
            }
            
            // Clear filters button
            Button("Clear All Filters") {
                viewModel.clearFilters()
            }
            .frame(maxWidth: .infinity)
        }
        .padding()
        .frame(width: 250)
    }
}

#Preview {
    CleanupCandidatesView(category: .caches, storageViewModel: StorageViewModel())
        .frame(width: 800, height: 600)
}
