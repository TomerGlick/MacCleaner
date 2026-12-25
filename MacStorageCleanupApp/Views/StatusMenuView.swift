import SwiftUI

/// The menu bar popover.
///
/// Everything here has to be visible without scrolling: this is a panel that appears under
/// a click and disappears on the next one, and a stat you have to scroll to find is a stat
/// you will not look at. So the layout is fixed — health, storage and one row per stat —
/// and any new stat has to earn its place.
struct StatusMenuView: View {
    @StateObject private var statsService = SystemStatsService.shared
    @StateObject private var memoryService = MemoryCleanupService.shared
    @State private var machineName = Host.current().localizedName ?? "MacBook"

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            storage
                .padding(.top, 18)

            VStack(spacing: 0) {
                StatRow(title: "Memory", value: statsService.memoryUsed,
                        detail: "Pressure \(Int(statsService.memoryPressure))%") {
                    Button(memoryService.isFreeingMemory ? "Freeing…" : "Free RAM", action: freeUpMemory)
                        .controlSize(.small)
                        .disabled(memoryService.isFreeingMemory)
                }
                divider
                StatRow(title: "CPU", value: "\(Int(statsService.cpuUsage))%",
                        detail: "\(Int(statsService.cpuTemperature))°C est.")
                divider
                StatRow(title: "Network", value: "↓ \(statsService.networkDownload)",
                        detail: "↑ \(statsService.networkUpload)")
                divider
                StatRow(title: "Battery", value: "\(statsService.batteryLevel)%",
                        detail: statsService.batteryState)
                divider
                StatRow(title: "Battery health", value: "\(statsService.batteryMaxCapacity)%",
                        detail: statsService.batteryCycleCount > 0
                            ? "\(statsService.batteryCycleCount) cycles"
                            : statsService.batteryHealth)
                divider
                StatRow(title: "Uptime", value: statsService.uptime, detail: "Since last restart")
            }
            .padding(.top, 10)

            Spacer(minLength: 0)

            // Reserved rather than conditional: a line appearing and vanishing would
            // move the buttons under the pointer mid-click.
            Text(memoryService.statusMessage ?? " ")
                .font(Theme.Typeface.caption)
                .foregroundColor(Theme.mute)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 4)

            footer
        }
        .font(Theme.Typeface.body)
        .foregroundColor(Theme.ink)
        .monospacedDigit()
        .padding(20)
        .frame(width: 400, height: StatusMenuView.popoverHeight)
        .background(Theme.background)
    }

    /// Kept next to the layout it describes, so the popover cannot be sized from a guess.
    static let popoverHeight: CGFloat = 520

    private var header: some View {
        HStack(spacing: 16) {
            HealthRing(health: statsService.health)

            VStack(alignment: .leading, spacing: 2) {
                Text(statsService.health.band.label)
                    .font(.system(size: 17, weight: .semibold))

                Text(statsService.health.issues.first ?? "Nothing needs attention")
                    .foregroundColor(Theme.mute)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)
        }
        .help(([machineName] + statsService.health.issues).joined(separator: "\n"))
    }

    private var volumeName: String {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        return (try? home.resourceValues(forKeys: [.volumeNameKey]))?.volumeName ?? "Macintosh HD"
    }

    private var storage: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(statsService.availableStorage) free")
                        .font(.system(size: 17, weight: .semibold))
                    Text("\(volumeName), \(Int(statsService.diskUsedPercent))% used")
                        .font(Theme.Typeface.caption)
                        .foregroundColor(Theme.mute)
                }

                Spacer()

                Button("Free up space", action: openAppAndScan)
                    .buttonStyle(.borderedProminent)
            }

            DiskBar(
                total: 1000,
                used: Int64(statsService.diskUsedPercent * 10),
                height: 10,
                summary: "\(Int(statsService.diskUsedPercent))% used"
            )
        }
        .padding(14)
        .background(Theme.panel)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var divider: some View {
        Theme.line.frame(height: 1)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Button(action: openMainApp) {
                Text("Open Mac Storage Cleanup")
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity)
            }

            Button("Quit", action: quitApp)
                .help("Quit Mac Storage Cleanup")
        }
        .controlSize(.large)
    }

    private func openAppAndScan() {
        // Post notification to trigger scan
        NotificationCenter.default.post(name: NSNotification.Name("StartStorageScan"), object: nil)

        // Open main app
        openMainApp()
    }

    private func freeUpMemory() {
        Task {
            await memoryService.freeUpMemory()
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            memoryService.clearStatusMessage()
        }
    }

    private func quitApp() {
        MenuBarManager.shared.togglePopover()
        // The only path that really tears the process down; Cmd+Q just hides
        // the windows and leaves the menu bar session running.
        AppDelegate.allowsTermination = true
        NSApp.terminate(nil)
    }

    private func openMainApp() {
        // Close the popover first
        MenuBarManager.shared.togglePopover()

        // The app delegate owns window restoration: it leaves menu bar only mode,
        // brings back windows parked by a Cmd+Q, and creates one if none exist.
        NotificationCenter.default.post(name: NSNotification.Name("ShowMainWindow"), object: nil)
    }
}

/// One stat on one line, with room for an action at the end.
private struct StatRow<Action: View>: View {
    let title: String
    let value: String
    let detail: String
    @ViewBuilder var action: Action

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .foregroundColor(Theme.mute)
                .frame(width: 92, alignment: .leading)
            Text(value)
                .fontWeight(.semibold)
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(detail)
                .foregroundColor(Theme.mute)
                .lineLimit(1)
            action
        }
        .frame(height: 37)
    }
}

extension StatRow where Action == EmptyView {
    init(title: String, value: String, detail: String) {
        self.init(title: title, value: value, detail: detail) { EmptyView() }
    }
}

/// The health score as a ring that fills with the score and takes its colour from the band.
private struct HealthRing: View {
    let health: SystemHealth

    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.free, lineWidth: 6)

            Circle()
                .trim(from: 0, to: CGFloat(health.score) / 100)
                .stroke(health.band.color, style: StrokeStyle(lineWidth: 6))
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.4), value: health.score)

            Text("\(health.score)")
                .font(.system(size: 20, weight: .semibold))
        }
        .frame(width: 54, height: 54)
        .padding(3)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Health score \(health.score) out of 100, \(health.band.label)")
    }
}

#Preview {
    StatusMenuView()
}
