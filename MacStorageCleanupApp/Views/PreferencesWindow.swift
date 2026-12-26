import SwiftUI
import MacStorageCleanupCore

/// Preferences window for configuring application settings
struct PreferencesWindow: View {
    @StateObject private var viewModel = PreferencesViewModel()
    @StateObject private var updateService = AppUpdaterService.shared
    @StateObject private var helperService = PrivilegedHelperService.shared
    @State private var helperMessage: String?
    @Environment(\.dismiss) private var dismiss
    
    /// A segmented picker rather than a `TabView`: in a sheet, the TabView's tab bar was
    /// sized before its labels were measured and showed "G..." until a tab was clicked.
    private enum Tab: String, CaseIterable {
        case general = "General"
        case backup = "Backup"
        case cleanup = "Cleanup"
        case thresholds = "Thresholds"
        case scheduled = "Scheduled"
        case about = "About"
    }

    @State private var tab = Tab.general

    var body: some View {
        VStack(spacing: 0) {
            Picker("Settings section", selection: $tab) {
                ForEach(Tab.allCases, id: \.self) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()

            Group {
                switch tab {
                case .general: generalPreferencesTab
                case .backup: backupPreferencesTab
                case .cleanup: cleanupPreferencesTab
                case .thresholds: thresholdPreferencesTab
                case .scheduled: scheduledCleanupTab
                case .about: aboutTab
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.top, 12)
        // Settings holds the "Check Now" button, so an update is often installed while
        // this sheet is up. AppKit refuses to quit under a sheet unless it says otherwise.
        .background(AllowsQuitWhileShown())
        .frame(width: 600)
        .frame(minHeight: 560)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    dismiss()
                }
            }
            
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    viewModel.savePreferences()
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }
    
    // MARK: - General Preferences Tab
    
    private var generalPreferencesTab: some View {
        Form {
            Section {
                Toggle("Show menu bar icon", isOn: $viewModel.showMenuBarIcon)
                    .help("Display a menu bar icon with quick access to system stats")
                
                Toggle("Launch at login", isOn: $viewModel.launchAtLogin)
                    .disabled(true)
                    .help("Launch at login is temporarily disabled until system integration is wired up")
            } header: {
                Text("Menu Bar")
                    .font(.headline)
            }
            
            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(helperStatusTitle)
                        Text("Lets “Free RAM” run without asking for your password every time.")
                            .font(.caption)
                            .foregroundColor(Theme.mute)
                    }

                    Spacer()

                    if helperService.isInstalled {
                        Button("Remove", action: removeHelper)
                    } else {
                        Button("Install…", action: installHelper)
                    }
                }

                if let helperMessage = helperMessage {
                    Text(helperMessage)
                        .font(.caption)
                        .foregroundColor(Theme.mute)
                }
            } header: {
                Text("Memory Helper")
                    .font(.headline)
            }

            Section {
                Text("The menu bar icon provides quick access to system statistics and cleanup tools without opening the main window.")
                    .font(.caption)
                    .foregroundColor(Theme.mute)

                Text("Launch at login is currently shown for visibility, but it is disabled until a signed-in login item integration is added.")
                    .font(.caption)
                    .foregroundColor(Theme.mute)
            }
        }
        .formStyle(.grouped)
        .padding()
        .onAppear { helperService.refreshStatus() }
    }
    
    // MARK: - Memory Helper

    private var helperStatusTitle: String {
        switch helperService.status {
        case .enabled:
            return "Installed"
        case .requiresApproval:
            return "Waiting for your approval in System Settings"
        default:
            return "Not installed"
        }
    }

    private func installHelper() {
        helperMessage = nil
        do {
            try helperService.install()
            helperMessage = "Installed. “Free RAM” now runs without a password."
        } catch PrivilegedHelperService.HelperError.needsApproval {
            helperService.openLoginItemsSettings()
            helperMessage = PrivilegedHelperService.HelperError.needsApproval.errorDescription
        } catch {
            helperMessage = error.localizedDescription
        }
    }

    private func removeHelper() {
        helperMessage = nil
        do {
            try helperService.uninstall()
            helperMessage = "Removed. “Free RAM” will ask for your password again."
        } catch {
            helperMessage = error.localizedDescription
        }
    }

    // MARK: - Backup Preferences Tab
    
    private var backupPreferencesTab: some View {
        Form {
            Section {
                Toggle("Create backups before deletion by default", isOn: $viewModel.createBackupsByDefault)
                    .help("When enabled, files will be backed up before deletion operations")
            } header: {
                Text("Backup Settings")
                    .font(.headline)
            }
            
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Backup Location")
                        .font(.subheadline)
                        .foregroundColor(Theme.mute)
                    
                    HStack {
                        Text(viewModel.backupLocation)
                            .font(.body)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                        
                        Spacer()
                        
                        Button("Change...") {
                            viewModel.selectBackupLocation()
                        }
                        .buttonStyle(.bordered)
                        
                        Button("Reveal") {
                            viewModel.revealBackupLocation()
                        }
                        .buttonStyle(.bordered)
                    }
                }
            } header: {
                Text("Storage")
                    .font(.headline)
            }
            
            Section {
                Text("Backups are compressed archives that allow you to restore files if needed. Old backups can be managed from the Backup Management view.")
                    .font(.caption)
                    .foregroundColor(Theme.mute)
            }
        }
        .formStyle(.grouped)
        .padding()
    }
    
    // MARK: - Cleanup Preferences Tab
    
    private var cleanupPreferencesTab: some View {
        Form {
            Section {
                Toggle("Move files to Trash instead of permanent deletion", isOn: $viewModel.moveToTrashByDefault)
                    .help("When enabled, files will be moved to Trash where they can be recovered")
            } header: {
                Text("Deletion Behavior")
                    .font(.headline)
            }
            
            Section {
                Toggle("Debug Mode (simulate deletions)", isOn: $viewModel.debugMode)
                    .help("When enabled, cleanup operations will be simulated without actually deleting files")
            } header: {
                Text("Developer")
                    .font(.headline)
            }

            Section {
                Toggle("Include developer tool caches", isOn: $viewModel.scanIncludeDeveloperCaches)
                    .help("Xcode, Android SDK, Gradle, Kotlin/Native and similar")
                Toggle("Include AI agent caches", isOn: $viewModel.scanIncludeAIAgentCaches)
            } header: {
                Text("Scan Coverage")
                    .font(.headline)
            } footer: {
                Text("These only hide rows — scanning costs nothing on a machine that has none of these tools, since the paths simply do not exist. Chromium app caches (Chrome, Slack, Spotify) are always scanned.")
                    .font(.caption)
                    .foregroundColor(Theme.mute)
            }

            Section {
                if viewModel.projectFolders.isEmpty {
                    Text("No folders chosen — the app guesses at the usual folder names instead.")
                        .font(.caption)
                        .foregroundColor(Theme.mute)
                } else {
                    ForEach(viewModel.projectFolders, id: \.self) { root in
                        HStack {
                            Image(systemName: "folder")
                                .foregroundColor(Theme.mute)
                            Text(root)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            Button {
                                viewModel.removeProjectFolder(root)
                            } label: {
                                Image(systemName: "minus.circle")
                            }
                            .buttonStyle(.borderless)
                            .help("Stop scanning this folder")
                        }
                    }
                }

                Button("Add Folder…") {
                    viewModel.addProjectFolder()
                }

                Toggle("Also offer build output in these folders for cleanup", isOn: $viewModel.scanProjectBuildArtifacts)
                    .disabled(viewModel.projectFolders.isEmpty)
                    .help("build/, node_modules/, DerivedData/, Pods/ and similar. Only offered when a project file sits beside them, and symlinks are never followed out of the folder.")
            } header: {
                Text("Project Folders")
                    .font(.headline)
            } footer: {
                Text("Used to read which toolchain versions your projects pin, so a version still in use is never offered for deletion. With no folders chosen the app guesses at conventional names and misses code kept elsewhere.")
                    .font(.caption)
                    .foregroundColor(Theme.mute)
            }
            
            Section {
                Text("Moving files to Trash is safer as it allows recovery. Permanent deletion immediately removes files and cannot be undone.")
                    .font(.caption)
                    .foregroundColor(Theme.mute)
            }
        }
        .formStyle(.grouped)
        .padding()
    }
    
    // MARK: - Threshold Preferences Tab
    
    private var thresholdPreferencesTab: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Old file threshold:")
                        Spacer()
                        TextField("Days", value: $viewModel.oldFileThresholdDays, format: .number)
                            .frame(width: 80)
                            .textFieldStyle(.roundedBorder)
                        Text("days")
                    }
                    
                    if let warning = viewModel.oldFileThresholdWarning {
                        HStack(spacing: 4) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(Theme.regenerates)
                                .font(.caption)
                            Text(warning)
                                .font(.caption)
                                .foregroundColor(Theme.regenerates)
                        }
                    }
                    
                    Text("Files not accessed for this many days will be flagged as old files. Valid range: 30-1095 days.")
                        .font(.caption)
                        .foregroundColor(Theme.mute)
                }
            } header: {
                Text("Old Files")
                    .font(.headline)
            }
            
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Large file threshold:")
                        Spacer()
                        TextField("MB", value: $viewModel.largeFileSizeThresholdMB, format: .number)
                            .frame(width: 80)
                            .textFieldStyle(.roundedBorder)
                        Text("MB")
                    }
                    
                    Text("Files larger than this size will be flagged as large files.")
                        .font(.caption)
                        .foregroundColor(Theme.mute)
                }
            } header: {
                Text("Large Files")
                    .font(.headline)
            }
            
            Section {
                Button("Reset to Defaults") {
                    viewModel.oldFileThresholdDays = 365
                    viewModel.largeFileSizeThresholdMB = 100
                }
                .buttonStyle(.bordered)
            }
        }
        .formStyle(.grouped)
        .padding()
    }
    
    // MARK: - Scheduled Cleanup Tab
    
    private var scheduledCleanupTab: some View {
        Form {
            Section {
                Toggle("Enable scheduled cleanup", isOn: $viewModel.enableScheduledCleanup)
                    .help("Automatically run cleanup operations at regular intervals")
            } header: {
                Text("Scheduled Cleanup")
                    .font(.headline)
            }
            
            if viewModel.enableScheduledCleanup {
                Section {
                    Picker("Cleanup interval:", selection: $viewModel.scheduledCleanupInterval) {
                        Text("Daily").tag(CleanupInterval.daily)
                        Text("Weekly").tag(CleanupInterval.weekly)
                        Text("Monthly").tag(CleanupInterval.monthly)
                    }
                    .pickerStyle(.radioGroup)
                } header: {
                    Text("Frequency")
                        .font(.headline)
                }
                
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Select categories to include in scheduled cleanup:")
                            .font(.subheadline)
                        
                        ForEach(Array(UserPreferences.safeCategories).sorted(by: { $0.rawValue < $1.rawValue }), id: \.self) { category in
                            Toggle(category.displayName, isOn: Binding(
                                get: { viewModel.scheduledCategories.contains(category) },
                                set: { isOn in
                                    if isOn {
                                        viewModel.scheduledCategories.insert(category)
                                    } else {
                                        viewModel.scheduledCategories.remove(category)
                                    }
                                }
                            ))
                        }
                        
                        if let warning = viewModel.scheduledCategoriesWarning {
                            HStack(spacing: 4) {
                                Image(systemName: "info.circle.fill")
                                    .foregroundColor(Theme.mute)
                                    .font(.caption)
                                Text(warning)
                                    .font(.caption)
                                    .foregroundColor(Theme.mute)
                            }
                            .padding(.top, 4)
                        }
                    }
                } header: {
                    Text("Categories")
                        .font(.headline)
                }
                
                Section {
                    Text("Only safe categories (caches and temporary files) can be included in scheduled cleanup. Other categories require manual confirmation.")
                        .font(.caption)
                        .foregroundColor(Theme.mute)
                }
            }
        }
        .formStyle(.grouped)
        .padding()
    }
    
    // MARK: - About Tab
    
    private var aboutTab: some View {
        VStack(spacing: 24) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 72, height: 72)
                .accessibilityHidden(true)
            
            Text("Mac Storage Cleanup")
                .font(.title)
                .fontWeight(.semibold)
            
            Text("Version \(appVersion)")
                .font(.subheadline)
                .foregroundColor(Theme.mute)
            
            Divider()
                .padding(.vertical, 8)
            
            VStack(alignment: .leading, spacing: 12) {
                Text("A powerful tool to clean up your Mac and free up storage space.")
                    .font(.body)
                    .multilineTextAlignment(.center)
                
                Text("Features:")
                    .font(.headline)
                    .padding(.top, 8)
                
                VStack(alignment: .leading, spacing: 8) {
                    bulletPoint("Clean system and application caches")
                    bulletPoint("Remove temporary files and logs")
                    bulletPoint("Find and manage large files")
                    bulletPoint("Scheduled automatic cleanup")
                    bulletPoint("Safe file deletion with backup support")
                }
            }
            .frame(maxWidth: 400)

            Divider()
                .frame(maxWidth: 400)

            VStack(spacing: 8) {
                Toggle("Check for updates automatically", isOn: $viewModel.checkForUpdatesAutomatically)
                    .onChange(of: viewModel.checkForUpdatesAutomatically) { enabled in
                        updateService.setAutomaticChecks(enabled)
                    }

                Text("Checks hourly for a new release, downloads it in the background and asks before installing. Updates are signed with a key that is separate from the app's certificate, and this is the app's only network request.")
                    .font(.caption)
                    .foregroundColor(Theme.mute)
                    .multilineTextAlignment(.center)

                HStack(spacing: 8) {
                    Button("Check Now") {
                        updateService.checkForUpdates()
                    }
                    .disabled(!updateService.canCheckForUpdates)

                    if let update = updateService.availableUpdate {
                        Text("Version \(update.displayVersionString) ready")
                            .font(.caption)
                            .foregroundColor(Theme.mute)
                    }
                }
            }
            .frame(maxWidth: 400)

            Spacer()
            
            Text("© 2026 Mac Storage Cleanup")
                .font(.caption)
                .foregroundColor(Theme.mute)
        }
        .padding()
    }
    
    private func bulletPoint(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("•")
                .foregroundColor(Theme.mute)
            Text(text)
                .font(.body)
        }
    }
    
    private var appVersion: String {
        if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
           let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String {
            return "\(version) (\(build))"
        }
        return "1.0.0"
    }
}

/// Lets the app quit while the window hosting this view is shown as a sheet.
private struct AllowsQuitWhileShown: NSViewRepresentable {
    private final class Probe: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.preventsApplicationTerminationWhenModal = false
        }
    }

    func makeNSView(context: Context) -> NSView { Probe() }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

// MARK: - Preview

#Preview {
    PreferencesWindow()
}
