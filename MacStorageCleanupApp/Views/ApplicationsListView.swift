import SwiftUI
import MacStorageCleanupCore

/// View for displaying all discovered applications with sorting capabilities
struct ApplicationsListView: View {
    @StateObject private var viewModel = ApplicationsViewModel()
    
    var body: some View {
        VStack(spacing: 0) {
            headerView

            if viewModel.isLoading {
                loadingView
            } else if let errorMessage = viewModel.errorMessage {
                errorView(message: errorMessage)
            } else if viewModel.applications.isEmpty {
                emptyStateView
            } else {
                ScreenHero(
                    headline: "\(viewModel.applications.count) applications, \(totalSize)",
                    detail: "Click one to see what uninstalling it would remove."
                )
                applicationsList
            }
        }
        .screenStyle()
        .sheet(isPresented: $viewModel.showUninstallView) {
            if let application = viewModel.selectedApplication {
                ApplicationUninstallView(
                    application: application,
                    onDismiss: {
                        viewModel.dismissUninstallView()
                    },
                    onUninstallComplete: {
                        viewModel.refreshAfterUninstall()
                    }
                )
            }
        }
    }
    
    // MARK: - Header View
    
    private var totalSize: String {
        ByteCountFormatter.string(
            fromByteCount: viewModel.applications.reduce(0) { $0 + $1.size },
            countStyle: .file
        )
    }

    private var headerView: some View {
        ScreenHeader(title: "Applications") {
            Menu("Sort by: \(sortOrderLabel)") {
                Picker("Sort by", selection: $viewModel.sortOrder) {
                    Text("Name (A–Z)").tag(ApplicationsViewModel.SortOrder.name)
                    Text("Size").tag(ApplicationsViewModel.SortOrder.size)
                    Text("Last Used").tag(ApplicationsViewModel.SortOrder.lastUsed)
                }
                .pickerStyle(.inline)
            }
            .fixedSize()

            Button("Refresh") {
                Task { await viewModel.loadApplications() }
            }
            .help("Refresh applications list")
        }
    }

    private var sortOrderLabel: String {
        switch viewModel.sortOrder {
        case .name: return "Name (A–Z)"
        case .size: return "Size"
        case .lastUsed: return "Last Used"
        }
    }
    
    // MARK: - Applications List
    
    private var applicationsList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(viewModel.sortedApplications, id: \.bundleIdentifier) { application in
                    Button {
                        viewModel.selectApplication(application)
                    } label: {
                        ApplicationRow(application: application)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRow()
                }
            }
        }
    }
    
    // MARK: - Loading View
    
    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.2)
            Text("Discovering applications...")
                .font(.body)
                .foregroundColor(Theme.mute)
            
            Button("Cancel") {
                viewModel.cancelLoad()
            }
            .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    // MARK: - Error View
    
    private func errorView(message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 48))
                .foregroundColor(Theme.regenerates)
            
            Text("Error Loading Applications")
                .font(.title3)
                .fontWeight(.semibold)
            
            Text(message)
                .font(.body)
                .foregroundColor(Theme.mute)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            
            Button(action: {
                Task {
                    await viewModel.loadApplications()
                }
            }) {
                Text("Try Again")
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    // MARK: - Empty State View
    
    private var emptyStateView: some View {
        EmptyScreen(
            headline: "See what your apps take up",
            detail: "Lists installed applications with their size and when you last used them.",
            buttonTitle: "Scan Applications",
            action: { Task { await viewModel.loadApplications() } }
        )
    }
}

// MARK: - Application Row

struct ApplicationRow: View {
    let application: Application

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "app")
                .font(.system(size: 22))
                .foregroundColor(Theme.mute)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 1) {
                Text(application.name)
                    .font(Theme.Typeface.group)

                Text(details)
                    .font(Theme.Typeface.caption)
                    .foregroundColor(Theme.mute)
                    .lineLimit(1)
            }

            Spacer()

            if application.isRunning {
                Label("Running", systemImage: "play.circle")
                    .font(Theme.Typeface.caption)
                    .foregroundColor(Theme.safe)
            }

            Text(ByteCountFormatter.string(fromByteCount: application.size, countStyle: .file))
                .fontWeight(.semibold)
                .monospacedDigit()
                .frame(width: 90, alignment: .trailing)
        }
    }

    private var details: String {
        var line = "Version \(application.version)"
        if let lastUsed = application.lastUsedDate {
            line += " · Last used \(formatRelativeDate(lastUsed))"
        }
        return line
    }

    private func formatRelativeDate(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

// MARK: - Preview

#Preview {
    ApplicationsListView()
        .frame(width: 800, height: 600)
}

#Preview("With Data") {
    let view = ApplicationsListView()
    return view
        .frame(width: 800, height: 600)
}
