import SwiftUI

/// The panel beside the storage table: what is inside the chosen category, largest first.
struct CategoryDetailView: View {
    @ObservedObject var viewModel: StorageViewModel
    let category: StorageCategoryData
    let barColor: Color

    private var largest: Int64 {
        max(category.subcategories.map(\.size).max() ?? 0, category.items.map(\.size).max() ?? 0, 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if viewModel.navigationPath.count > 1 {
                HStack {
                    Button("Back") { viewModel.navigateBack() }
                        .buttonStyle(.link)
                    BreadcrumbView(viewModel: viewModel)
                }
                .padding(.bottom, 8)
            }

            Text("Inside \(category.name)")
                .font(Theme.Typeface.screenTitle)
                .lineLimit(1)
                .truncationMode(.middle)
            Text("\(category.path.map { ($0 as NSString).abbreviatingWithTildeInPath } ?? category.formattedSize), largest first")
                .font(Theme.Typeface.caption)
                .foregroundColor(Theme.mute)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(category.path ?? category.name)
                .padding(.bottom, 8)

            if viewModel.isLoadingDetails {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Measuring folder contents…")
                        .foregroundColor(Theme.mute)
                    Spacer()
                    Button("Cancel") { viewModel.cancelDetailLoad() }
                        .buttonStyle(.link)
                }
                .padding(.vertical, 6)
            }

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(category.subcategories) { subcategory in
                        SizeRow(
                            name: subcategory.name,
                            size: subcategory.formattedSize,
                            share: Double(subcategory.size) / Double(largest),
                            color: barColor,
                            path: subcategory.path,
                            onSelect: { viewModel.selectCategory(subcategory) }
                        )
                    }

                    ForEach(category.items) { item in
                        SizeRow(
                            name: item.name,
                            size: item.formattedSize,
                            share: Double(item.size) / Double(largest),
                            color: barColor,
                            path: item.path,
                            onSelect: item.type == .file ? nil : { viewModel.selectItem(item, in: category) }
                        )
                    }

                    if !category.hasDetails && !viewModel.isLoadingDetails {
                        Text(category.name == "System"
                             ? "System files are managed by macOS and cannot be modified."
                             : "No details available.")
                            .foregroundColor(Theme.mute)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 12)
                    }
                }
            }
        }
    }
}

/// One folder or file with a bar showing its size against the largest beside it.
private struct SizeRow: View {
    let name: String
    let size: String
    let share: Double
    let color: Color
    let path: String?
    let onSelect: (() -> Void)?

    var body: some View {
        Group {
            if let onSelect {
                Button(action: onSelect) { content }
                    .buttonStyle(.plain)
            } else {
                content
            }
        }
        .help(path ?? name)
        .contextMenu {
            if let path {
                Button("Reveal in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                }
            }
        }
    }

    private var content: some View {
        VStack(spacing: 6) {
            HStack(spacing: 12) {
                Text(name)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Text(size)
                    .fontWeight(.semibold)
                    .monospacedDigit()
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.free)
                    Capsule().fill(color)
                        .frame(width: geometry.size.width * CGFloat(min(1, share)))
                }
            }
            .frame(height: 4)
        }
        .padding(.vertical, 9)
        .contentShape(Rectangle())
    }
}

// MARK: - Breadcrumb

struct BreadcrumbView: View {
    @ObservedObject var viewModel: StorageViewModel

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                Button("All") {
                    viewModel.navigateToRoot()
                }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundColor(Theme.accentText)

                ForEach(Array(viewModel.navigationPath.enumerated()), id: \.element.id) { index, crumb in
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8))
                        .foregroundColor(.secondary)

                    Button(crumb.name) {
                        viewModel.navigate(toDepth: index)
                    }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundColor(index == viewModel.navigationPath.count - 1 ? .primary : Theme.accentText)
                    .lineLimit(1)
                }
            }
        }
    }
}
