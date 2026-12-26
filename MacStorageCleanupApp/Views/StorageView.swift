import SwiftUI

/// Colours for the storage categories: blue for what can be cleared, grey for what is in
/// use, darkest for the largest.
private enum Shades {
    static let inUse: [Color] = [
        Theme.adaptive(0x2F3949, 0xC3C9D5), Theme.adaptive(0x56627A, 0xA6AFBF),
        Theme.adaptive(0x7F8BA1, 0x7F8BA1), Theme.adaptive(0xA6AFBF, 0x646F85),
        Theme.adaptive(0xC3C9D5, 0x4D576B)
    ]
    static let clearable: [Color] = [Theme.accent, Theme.adaptive(0x7F9FF6, 0x9DB8FF)]

    /// `categories` must already be sorted largest first.
    static func assign(to categories: [StorageCategoryData]) -> [UUID: Color] {
        var colors: [UUID: Color] = [:]
        var grey = 0
        var blue = 0
        for category in categories {
            if category.isDeletable {
                colors[category.id] = clearable[min(blue, clearable.count - 1)]
                blue += 1
            } else {
                colors[category.id] = inUse[min(grey, inUse.count - 1)]
                grey += 1
            }
        }
        return colors
    }
}

private func description(of category: String) -> String {
    switch category {
    case "Applications": return "Everything in your Applications folders"
    case "App Data": return "Containers, support files and developer data"
    case "System": return "macOS and its own files"
    case "Caches": return "Files apps rebuild when they need them"
    case "Logs": return "Records apps write as they run"
    case "Trash": return "Waiting to be emptied"
    default: return "Your \(category) folder"
    }
}

/// What fills the disk: one bar, a table of categories and a look inside the chosen one.
struct StorageView: View {
    @ObservedObject var viewModel: StorageViewModel
    let onCleanUp: () -> Void
    let onBrowseFiles: () -> Void

    private var colors: [UUID: Color] { Shades.assign(to: viewModel.categoryData) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            if viewModel.isLoading {
                loading
            } else if viewModel.categoryData.isEmpty {
                empty
            } else {
                hero
                HStack(alignment: .top, spacing: 24) {
                    ScrollView { table }
                    detailPanel
                        .frame(width: 290)
                }
                .padding(.horizontal, Theme.Spacing.page)
                .padding(.bottom, Theme.Spacing.page)
            }
        }
        .font(Theme.Typeface.body)
        .foregroundColor(Theme.ink)
        .background(Theme.background)
        .task { await viewModel.refreshDiskSpace() }
        // Opens the largest browsable category, so the panel starts with something in it.
        .onChange(of: viewModel.categoryData.map(\.id)) { _ in selectLargest() }
    }

    private func selectLargest() {
        guard viewModel.selectedCategory == nil,
              let largest = viewModel.categoryData.first(where: { $0.path != nil }) else { return }
        viewModel.selectCategory(largest)
    }

    private var header: some View {
        HStack {
            Text("Storage")
                .font(Theme.Typeface.screenTitle)
            Spacer()
            if !viewModel.categoryData.isEmpty {
                Button("Rescan") {
                    Task { await viewModel.loadStorageData() }
                }
                .disabled(viewModel.isLoading)
            }
        }
        .padding(.horizontal, Theme.Spacing.page)
        .padding(.top, Theme.Spacing.headerTop)
        .frame(minHeight: 36)
    }

    private var loading: some View {
        VStack(spacing: 16) {
            ProgressView("Analyzing storage...")
            Button("Cancel") { viewModel.cancelStorageAnalysis() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("See what fills your disk")
                .font(Theme.Typeface.headline)
            Text("Measures your folders by category. It only reads.")
                .font(Theme.Typeface.subheadline)
                .foregroundColor(Theme.mute)
                .padding(.top, 6)
            Button("Scan Storage") {
                Task { await viewModel.loadStorageData() }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.top, 22)
            DiskBar(total: viewModel.totalCapacity, used: viewModel.usedSpace)
                .padding(.top, 32)
        }
        .padding(Theme.Spacing.page)
        .frame(maxWidth: 760, alignment: .leading)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(viewModel.formattedAvailableSpace) free of \(viewModel.formattedTotalCapacity)")
                .font(Theme.Typeface.headline)
                .monospacedDigit()
            Text("Blue is space you can clean up. Grey is in use.")
                .font(Theme.Typeface.subheadline)
                .foregroundColor(Theme.mute)
                .padding(.top, 6)
            bar
                .padding(.top, 24)
        }
        .padding(.horizontal, Theme.Spacing.page)
        .padding(.top, Theme.Spacing.heroTop)
        .padding(.bottom, 24)
    }

    private var bar: some View {
        let total = Double(max(viewModel.totalCapacity, 1))
        let measured = Double(viewModel.categoryData.reduce(0) { $0 + $1.size })
        // Folder sizes can add up to a little more than the volume reports as used.
        let scale = measured > 0 ? min(1, Double(viewModel.usedSpace) / measured) : 1
        let shares = viewModel.categoryData.map { Double($0.size) * scale / total }

        return VStack(spacing: 8) {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Theme.free
                    Theme.used.opacity(0.35)
                        .frame(width: geometry.size.width * CGFloat(Double(viewModel.usedSpace) / total))
                    HStack(spacing: 0) {
                        ForEach(Array(zip(viewModel.categoryData, shares)), id: \.0.id) { category, share in
                            colors[category.id]
                                .frame(width: geometry.size.width * CGFloat(share))
                                .overlay(alignment: .trailing) { Theme.background.frame(width: 1.5) }
                                .help("\(category.name), \(category.formattedSize)")
                        }
                    }
                }
            }
            .frame(height: 44)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .accessibilityElement()
            .accessibilityLabel(
                "Disk use by category: "
                + viewModel.categoryData.map { "\($0.name) \($0.formattedSize)" }.joined(separator: ", ")
                + ", free \(viewModel.formattedAvailableSpace)"
            )

            GeometryReader { geometry in
                HStack(spacing: 0) {
                    ForEach(Array(zip(viewModel.categoryData, shares)), id: \.0.id) { category, share in
                        let width = geometry.size.width * CGFloat(share)
                        // Only segments with room for their name are labelled.
                        Text(width >= 80 ? category.name : "")
                            .lineLimit(1)
                            .frame(width: width, alignment: .leading)
                    }
                    Spacer(minLength: 0)
                    Text("Free")
                }
            }
            .frame(height: 16)
            .font(Theme.Typeface.caption)
            .foregroundColor(Theme.mute)
            .accessibilityHidden(true)
        }
    }

    private var table: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text("Category").frame(maxWidth: .infinity, alignment: .leading)
                Text("Share").frame(width: 60, alignment: .trailing)
                Text("Size").frame(width: 90, alignment: .trailing)
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(Theme.mute)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .overlay(alignment: .bottom) { Theme.line.frame(height: 1) }

            ForEach(viewModel.categoryData) { category in
                row(category)
                    .overlay(alignment: .bottom) { Theme.line.frame(height: 1) }
            }
        }
    }

    private func row(_ category: StorageCategoryData) -> some View {
        let isSelected = viewModel.navigationPath.first?.id == category.id

        return HStack(spacing: 0) {
            Button {
                viewModel.navigateToRoot()
                viewModel.selectCategory(category)
            } label: {
                HStack(alignment: .top, spacing: 10) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(colors[category.id] ?? Theme.used)
                        .frame(width: 12, height: 12)
                        .padding(.top, 4)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(category.name)
                            .font(Theme.Typeface.group)
                        Text(description(of: category.name))
                            .font(Theme.Typeface.caption)
                            .foregroundColor(Theme.mute)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Cleanup lists caches, so that is the only category it can act on.
            if category.name == "Caches" {
                Button("Clean up", action: onCleanUp)
                    .buttonStyle(.link)
                    .padding(.trailing, 8)
            }

            Text(String(format: "%.1f%%", category.percentage))
                .foregroundColor(Theme.mute)
                .frame(width: 60, alignment: .trailing)
            Text(category.formattedSize)
                .fontWeight(.semibold)
                .frame(width: 90, alignment: .trailing)
        }
        .monospacedDigit()
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(isSelected ? Theme.soft : Color.clear)
    }

    private var detailPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let category = viewModel.selectedCategory {
                CategoryDetailView(
                    viewModel: viewModel,
                    category: category,
                    barColor: viewModel.navigationPath.first.flatMap { colors[$0.id] } ?? Theme.used
                )
            } else {
                Text("Choose a category to see what is inside it.")
                    .foregroundColor(Theme.mute)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Button("Browse in Files", action: onBrowseFiles)
                .buttonStyle(.link)
                .padding(.top, 10)
        }
        .padding(18)
        .background(Theme.panel)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}
