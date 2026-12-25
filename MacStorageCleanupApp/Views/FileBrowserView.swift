import SwiftUI

struct FileBrowserView: View {
    @StateObject private var viewModel: FileBrowserViewModel
    @State private var showingDeleteConfirmation = false
    
    init(startPath: URL? = nil) {
        _viewModel = StateObject(wrappedValue: FileBrowserViewModel(startPath: startPath))
    }
    
    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: "Files") { toolbar }

            navigationBar

            Theme.line.frame(height: 1)

            if viewModel.isLoading {
                loadingView
            } else if viewModel.items.isEmpty {
                EmptyScreen(
                    headline: "Look through your folders",
                    detail: "Browse by size and remove what you no longer need.",
                    buttonTitle: "Browse Files",
                    action: { viewModel.loadItems() }
                )
            } else if viewModel.filteredItems.isEmpty {
                emptyView
            } else {
                fileListView
            }

            footer
        }
        .screenStyle()
    }

    // MARK: - Navigation Bar
    
    private var navigationBar: some View {
        HStack(spacing: 8) {
            // Back button
            Button(action: { viewModel.navigateBack() }) {
                Image(systemName: "chevron.left")
            }
            .disabled(viewModel.navigationStack.count <= 1)
            
            // Up button
            Button(action: { viewModel.navigateToParent() }) {
                Image(systemName: "chevron.up")
            }
            
            // Home button
            Button(action: { viewModel.navigateToHome() }) {
                Image(systemName: "house")
            }
            
            Divider()
                .frame(height: 20)
            
            // Current path
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(viewModel.currentPath.pathComponents.indices, id: \.self) { index in
                        if index > 0 {
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundColor(Theme.mute)
                        }
                        
                        Text(viewModel.currentPath.pathComponents[index])
                            .font(.body)
                            .lineLimit(1)
                    }
                }
            }
            
            Spacer()
            
            // Reveal in Finder
            Button(action: {
                NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: viewModel.currentPath.path)
            }) {
                Image(systemName: "arrow.up.forward.app")
            }
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, Theme.Spacing.page)
        .padding(.top, 14)
        .padding(.bottom, 8)
    }
    
    // MARK: - Toolbar
    
    private var toolbar: some View {
        HStack(spacing: 8) {
            TextField("Search", text: $viewModel.searchText)
                .textFieldStyle(.roundedBorder)
                .frame(minWidth: 100, maxWidth: 190)

            // Show hidden files toggle
            Toggle("Hidden", isOn: $viewModel.showHiddenFiles)
                .toggleStyle(.checkbox)
            
            // Size filter
            Menu {
                Button("Any size") { viewModel.minSize = 0 }
                Button("1 MB+") { viewModel.minSize = 1_000_000 }
                Button("10 MB+") { viewModel.minSize = 10_000_000 }
                Button("100 MB+") { viewModel.minSize = 100_000_000 }
                Button("1 GB+") { viewModel.minSize = 1_000_000_000 }
            } label: {
                Text("Size")
            }
            .fixedSize()
            
            // Sort menu
            Menu {
                Picker("Sort By", selection: $viewModel.sortBy) {
                    ForEach(FileBrowserViewModel.SortOption.allCases, id: \.self) { option in
                        Text(option.displayName).tag(option)
                    }
                }
                
                Divider()
                
                Toggle("Ascending", isOn: $viewModel.sortAscending)
            } label: {
                Text("Sort")
            }
            .fixedSize()
        }
    }

    // MARK: - File List
    
    private var fileListView: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                // Select all sits above the checkboxes it controls.
                HStack(spacing: 12) {
                    SelectionBox(
                        state: viewModel.selectedCount == 0 ? .off
                            : viewModel.filteredItems.allSatisfy(\.isSelected) ? .on : .mixed,
                        label: viewModel.selectedCount > 0 ? "Deselect all" : "Select all",
                        action: {
                            if viewModel.selectedCount > 0 {
                                viewModel.deselectAll()
                            } else {
                                viewModel.selectAll()
                            }
                        }
                    )
                    .frame(width: 20)
                    Text("Name").frame(maxWidth: .infinity, alignment: .leading)
                    Text("Type").frame(width: 80, alignment: .leading)
                    Text("Size").frame(width: 90, alignment: .trailing)
                    Text("Modified").frame(width: 130, alignment: .trailing)
                    Color.clear.frame(width: 24, height: 1)
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(Theme.mute)
                .listRow()

                ForEach(viewModel.filteredItems) { item in
                    FileBrowserRowView(
                        item: item,
                        onToggle: { viewModel.toggleSelection(for: item) },
                        onNavigate: { viewModel.navigateInto(item) },
                        onReveal: { viewModel.revealInFinder(item) }
                    )
                    .listRow()
                }
            }
        }
    }
    
    // MARK: - Loading View
    
    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.5)
            Text("Loading...")
                .font(.headline)
                .foregroundColor(Theme.mute)
            
            Button("Cancel") {
                viewModel.cancelLoad()
            }
            .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    // MARK: - Empty View
    
    private var emptyView: some View {
        VStack(spacing: 16) {
            Image(systemName: "folder")
                .font(.system(size: 48))
                .foregroundColor(Theme.mute)
            Text("No items found")
                .font(.headline)
                .foregroundColor(Theme.mute)
            
            if !viewModel.searchText.isEmpty || viewModel.minSize > 0 {
                Button("Clear Filters") {
                    viewModel.searchText = ""
                    viewModel.minSize = 0
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    // MARK: - Footer
    
    private var footer: some View {
        HStack(spacing: 16) {
            Text(viewModel.selectedCount > 0
                 ? "\(viewModel.selectedCount) items selected, \(viewModel.formattedSelectedSize)"
                 : "\(viewModel.filteredItems.count) items")
                .foregroundColor(Theme.mute)
                .monospacedDigit()

            Spacer()

            Button(action: {
                showingDeleteConfirmation = true
            }) {
                HStack {
                    Image(systemName: "trash")
                    Text("Delete Selected")
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(viewModel.selectedCount == 0)
            .alert("Delete \(viewModel.selectedCount) items?", isPresented: $showingDeleteConfirmation) {
                Button("Cancel", role: .cancel) {}
                Button("Delete", role: .destructive) {
                    Task {
                        try? await viewModel.deleteSelectedItems()
                    }
                }
            } message: {
                Text("This will permanently delete \(viewModel.selectedCount) items (\(viewModel.formattedSelectedSize)). This action cannot be undone.")
            }
        }
        .padding(.horizontal, Theme.Spacing.page)
        .padding(.vertical, 14)
        .overlay(alignment: .top) { Theme.line.frame(height: 1) }
    }
}

// MARK: - File Browser Row View

struct FileBrowserRowView: View {
    let item: FileItem
    let onToggle: () -> Void
    let onNavigate: () -> Void
    let onReveal: () -> Void
    
    var body: some View {
        HStack(spacing: 12) {
            SelectionBox(
                state: item.isSelected ? .on : .off,
                label: "Select \(item.name)",
                action: onToggle
            )
            .frame(width: 20)

            // Icon
            Image(systemName: item.icon)
                .font(.title3)
                .foregroundColor(Theme.mute)
                .frame(width: 24)
            
            // Name
            Button(action: {
                if item.isDirectory {
                    onNavigate()
                }
            }) {
                Text(item.name)
                    .font(.body)
                    .fontWeight(item.isDirectory ? .semibold : .regular)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            
            // Type
            Text(item.fileType.displayName)
                .font(.caption)
                .foregroundColor(Theme.mute)
                .frame(width: 80, alignment: .leading)
            
            // Size
            Text(item.formattedSize)
                .font(.body)
                .fontWeight(.medium)
                .monospacedDigit()
                .frame(width: 90, alignment: .trailing)
            
            // Modified date
            Text(item.formattedModifiedDate)
                .font(.caption)
                .foregroundColor(Theme.mute)
                .frame(width: 130, alignment: .trailing)
            
            // Actions
            Menu {
                if item.isDirectory {
                    Button(action: onNavigate) {
                        Label("Open", systemImage: "arrow.right")
                    }
                }
                
                Button(action: onReveal) {
                    Label("Reveal in Finder", systemImage: "arrow.up.forward.app")
                }
                
                Divider()
                
                Button(role: .destructive, action: {
                    onToggle()
                }) {
                    Label(item.isSelected ? "Deselect" : "Select for Deletion", systemImage: item.isSelected ? "xmark" : "checkmark")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .foregroundColor(Theme.mute)
            }
            .menuStyle(.borderlessButton)
            .frame(width: 24)
        }
        .contentShape(Rectangle())
    }
}

// MARK: - Preview

#Preview {
    FileBrowserView()
        .frame(width: 900, height: 600)
}
