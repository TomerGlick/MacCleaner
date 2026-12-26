import SwiftUI
import MacStorageCleanupCore

/// View for managing backups - list, restore, and delete
struct BackupManagementView: View {
    @StateObject private var viewModel = BackupManagementViewModel()
    
    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: "Backups") {
                Button("Refresh") { viewModel.loadBackups() }
                    .help("Refresh backups list")
            }

            if viewModel.isLoading {
                loadingView
            } else if viewModel.backups.isEmpty {
                emptyStateView
            } else {
                ScreenHero(
                    headline: "\(viewModel.backups.count) backup\(viewModel.backups.count == 1 ? "" : "s"), \(totalSize) on disk",
                    detail: "Copies made before cleanups. Restore one to get its files back."
                )
                backupsList
            }

            if viewModel.hasOldBackups {
                NoticeBar(icon: "clock", color: Theme.regenerates, text: viewModel.oldBackupsPrompt) {
                    Button("Delete Old Backups") { viewModel.deleteOldBackups() }
                        .disabled(viewModel.isDeleting)
                }
            }

            messagesView
        }
        .screenStyle()
        .sheet(isPresented: $viewModel.showRestoreDialog) {
            if let backup = viewModel.selectedBackup {
                RestoreBackupDialog(
                    backup: backup,
                    isRestoring: viewModel.isRestoring,
                    onRestore: { destination in
                        Task {
                            await viewModel.performRestore(destination: destination)
                        }
                    },
                    onCancel: {
                        viewModel.cancelRestore()
                    }
                )
            }
        }
        .alert("Delete Backup", isPresented: $viewModel.showDeleteConfirmation) {
            Button("Cancel", role: .cancel) {
                viewModel.cancelDelete()
            }
            Button("Delete", role: .destructive) {
                viewModel.performDelete()
            }
        } message: {
            if let backup = viewModel.selectedBackup {
                Text("Are you sure you want to delete the backup from \(formatDate(backup.createdDate))? This action cannot be undone.")
            }
        }
    }
    
    private var totalSize: String {
        ByteCountFormatter.string(
            fromByteCount: viewModel.backups.reduce(0) { $0 + $1.compressedSize },
            countStyle: .file
        )
    }

    // MARK: - Backups List
    
    private var backupsList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(viewModel.sortedBackups, id: \.id) { backup in
                    BackupRow(
                        backup: backup,
                        isOld: isOldBackup(backup),
                        onRestore: {
                            viewModel.requestRestore(backup)
                        },
                        onDelete: {
                            viewModel.requestDelete(backup)
                        }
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
                .scaleEffect(1.2)
            Text("Loading backups...")
                .font(.body)
                .foregroundColor(Theme.mute)
            
            Button("Cancel") {
                viewModel.cancelLoad()
            }
            .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    // MARK: - Empty State View
    
    private var emptyStateView: some View {
        EmptyScreen(
            headline: "Get removed files back",
            detail: "Backups made before cleanups are listed here.",
            buttonTitle: "Scan Backups",
            action: { viewModel.loadBackups() }
        )
    }

    // MARK: - Messages View

    @ViewBuilder
    private var messagesView: some View {
        if let errorMessage = viewModel.errorMessage {
            NoticeBar(icon: "xmark.circle.fill", color: Theme.review, text: errorMessage) {
                Button("Dismiss") { viewModel.dismissMessages() }
            }
        }

        if let successMessage = viewModel.successMessage {
            NoticeBar(icon: "checkmark.circle.fill", color: Theme.safe, text: successMessage) {
                Button("Dismiss") { viewModel.dismissMessages() }
            }
        }
    }

    // MARK: - Helper Methods
    
    private func isOldBackup(_ backup: Backup) -> Bool {
        let thirtyDaysAgo = Date().addingTimeInterval(-30 * 24 * 60 * 60)
        return backup.createdDate < thirtyDaysAgo
    }
    
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}

// MARK: - Backup Row

struct BackupRow: View {
    let backup: Backup
    let isOld: Bool
    let onRestore: () -> Void
    let onDelete: () -> Void
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "archivebox")
                .font(.system(size: 20))
                .foregroundColor(Theme.mute)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 8) {
                    Text(formatDate(backup.createdDate))
                        .font(Theme.Typeface.group)

                    if isOld {
                        Label("Old", systemImage: "clock")
                            .font(Theme.Typeface.caption)
                            .foregroundColor(Theme.regenerates)
                    }
                }

                Text("\(backup.fileCount) files · \(size(backup.originalSize)) originally · \(size(backup.compressedSize)) compressed")
                    .font(Theme.Typeface.caption)
                    .foregroundColor(Theme.mute)
                    .lineLimit(1)
            }

            Spacer()

            Button("Restore", action: onRestore)

            Button(action: onDelete) {
                Image(systemName: "trash")
            }
            .help("Delete this backup")
            .accessibilityLabel("Delete backup from \(formatDate(backup.createdDate))")
        }
    }

    private func size(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}

// MARK: - Restore Backup Dialog

struct RestoreBackupDialog: View {
    let backup: Backup
    let isRestoring: Bool
    let onRestore: (URL) -> Void
    let onCancel: () -> Void
    
    @State private var selectedDestination: URL?
    
    var body: some View {
        VStack(spacing: 20) {
            // Header
            HStack {
                Image(systemName: "arrow.counterclockwise.circle.fill")
                    .font(.system(size: 40))
                    .foregroundColor(Theme.mute)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text("Restore Backup")
                        .font(.title2)
                        .fontWeight(.semibold)
                    
                    Text("Created \(formatDate(backup.createdDate))")
                        .font(.body)
                        .foregroundColor(Theme.mute)
                }
                
                Spacer()
            }
            
            Divider()
            
            // Backup details
            VStack(alignment: .leading, spacing: 12) {
                detailRow(label: "Files", value: "\(backup.fileCount)")
                detailRow(label: "Original Size", value: ByteCountFormatter.string(fromByteCount: backup.originalSize, countStyle: .file))
                detailRow(label: "Compressed Size", value: ByteCountFormatter.string(fromByteCount: backup.compressedSize, countStyle: .file))
            }
            .padding()
            .background(Theme.panel)
            .cornerRadius(8)
            
            // Destination selection
            VStack(alignment: .leading, spacing: 8) {
                Text("Restore Destination")
                    .font(.headline)
                
                HStack {
                    if let destination = selectedDestination {
                        Text(destination.path)
                            .font(.body)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    } else {
                        Text("Select a destination folder...")
                            .font(.body)
                            .foregroundColor(Theme.mute)
                    }
                    
                    Spacer()
                    
                    Button("Choose...") {
                        selectDestination()
                    }
                    .buttonStyle(.bordered)
                }
                .padding()
                .background(Theme.panel)
                .cornerRadius(8)
            }
            
            Spacer()
            
            // Actions
            HStack(spacing: 12) {
                Button("Cancel") {
                    onCancel()
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .disabled(isRestoring)
                
                Spacer()
                
                Button(action: {
                    if let destination = selectedDestination {
                        onRestore(destination)
                    }
                }) {
                    HStack {
                        if isRestoring {
                            ProgressView()
                                .scaleEffect(0.8)
                                .frame(width: 16, height: 16)
                        } else {
                            Image(systemName: "arrow.counterclockwise")
                        }
                        Text(isRestoring ? "Restoring..." : "Restore")
                    }
                    .frame(minWidth: 120)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(selectedDestination == nil || isRestoring)
            }
        }
        .padding()
        .frame(width: 500, height: 400)
    }
    
    private func selectDestination() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = "Select destination for restored files"
        
        if panel.runModal() == .OK {
            selectedDestination = panel.url
        }
    }
    
    private func detailRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .foregroundColor(Theme.mute)
            Spacer()
            Text(value)
                .fontWeight(.medium)
        }
    }
    
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}

// MARK: - Preview

#Preview {
    BackupManagementView()
        .frame(width: 800, height: 600)
}
