import SwiftUI

/// One group of removable items, as drawn under the disk bar.
struct DiskBlock: Identifiable, Equatable {
    let id: String
    let size: Int64
    let selected: Int64

    var name: String { id }

    /// Widths proportional to size, with none narrower than `minimum` so every block can
    /// still be clicked.
    static func widths(for sizes: [Int64], in total: CGFloat, spacing: CGFloat, minimum: CGFloat = 5) -> [CGFloat] {
        guard !sizes.isEmpty else { return [] }
        let available = max(0, total - spacing * CGFloat(sizes.count - 1))
        // With too many blocks for the minimum, share the room equally.
        guard minimum * CGFloat(sizes.count) < available else {
            return Array(repeating: available / CGFloat(sizes.count), count: sizes.count)
        }

        var widths = Array(repeating: minimum, count: sizes.count)
        var pinned = Set<Int>()
        // Pinning a small block to the minimum shrinks the share left for the rest, which
        // can push another one under it, so repeat until nothing changes.
        while true {
            let flexible = sizes.indices.filter { !pinned.contains($0) }
            let room = available - minimum * CGFloat(pinned.count)
            let weight = flexible.reduce(0.0) { $0 + Double(max(sizes[$1], 0)) }
            var changed = false
            for index in flexible {
                let width = weight > 0
                    ? room * CGFloat(Double(max(sizes[index], 0)) / weight)
                    : room / CGFloat(flexible.count)
                if width < minimum {
                    pinned.insert(index)
                    widths[index] = minimum
                    changed = true
                } else {
                    widths[index] = width
                }
            }
            if !changed { return widths }
        }
    }
}

/// The volume as one bar: in use, removable, selected and free. With blocks, the
/// removable part is enlarged underneath, one block per group.
struct DiskBar: View {
    let total: Int64
    let used: Int64
    var found: Int64 = 0
    var selected: Int64 = 0
    var blocks: [DiskBlock] = []
    var height: CGFloat = 16
    /// Replaces the spoken summary, for callers that only know proportions.
    var summary: String? = nil
    var onToggle: (DiskBlock) -> Void = { _ in }

    private static let connectorHeight: CGFloat = 22
    private static let blockHeight: CGFloat = 34
    private static let labelledWidth: CGFloat = 64

    private var usedShare: CGFloat { share(of: used) }
    private var foundShare: CGFloat { min(share(of: found), usedShare) }

    private func share(of bytes: Int64) -> CGFloat {
        guard total > 0 else { return 0 }
        return min(1, max(0, CGFloat(bytes) / CGFloat(total)))
    }

    var body: some View {
        VStack(spacing: 0) {
            strip
            if !blocks.isEmpty && found > 0 {
                connector
                zoomed
            }
        }
    }

    private var strip: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let selectedShare = found > 0 ? min(1, CGFloat(selected) / CGFloat(found)) : 0
            HStack(spacing: 0) {
                Theme.used.frame(width: width * (usedShare - foundShare))
                ZStack(alignment: .trailing) {
                    Theme.found
                    Theme.accent.frame(width: width * foundShare * selectedShare)
                }
                .frame(width: width * foundShare)
                Spacer(minLength: 0)
            }
            .background(Theme.free)
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .animation(.easeOut(duration: 0.25), value: selected)
        .accessibilityElement()
        .accessibilityLabel(accessibilitySummary)
    }

    private var accessibilitySummary: String {
        if let summary { return summary }
        var summary = "Disk use: \(Self.format(used)) used"
        if found > 0 { summary += ", of which \(Self.format(found)) can be removed" }
        return summary + "; \(Self.format(total - used)) free"
    }

    /// Ties the removable segment of the strip to the blocks below it.
    private var connector: some View {
        GeometryReader { geometry in
            Path { path in
                let size = geometry.size
                path.move(to: CGPoint(x: size.width * (usedShare - foundShare), y: 0))
                path.addLine(to: CGPoint(x: size.width * usedShare, y: 0))
                path.addLine(to: CGPoint(x: size.width, y: size.height))
                path.addLine(to: CGPoint(x: 0, y: size.height))
                path.closeSubpath()
            }
            .fill(Theme.soft)
        }
        .frame(height: Self.connectorHeight)
        .accessibilityHidden(true)
    }

    private var zoomed: some View {
        GeometryReader { geometry in
            let widths = DiskBlock.widths(for: blocks.map(\.size), in: geometry.size.width, spacing: 2)
            HStack(alignment: .top, spacing: 2) {
                ForEach(Array(zip(blocks, widths)), id: \.0.id) { block, width in
                    blockButton(block, width: width)
                }
            }
        }
        .frame(height: Self.blockHeight + 30)
        .background(Theme.soft)
    }

    private func blockButton(_ block: DiskBlock, width: CGFloat) -> some View {
        let description = "\(block.name), \(Self.format(block.size))"
            + (block.selected > 0 ? ", \(Self.format(block.selected)) selected" : "")
        let selectedShare = block.size > 0 ? min(1, CGFloat(block.selected) / CGFloat(block.size)) : 0

        return Button { onToggle(block) } label: {
            VStack(alignment: .leading, spacing: 6) {
                ZStack(alignment: .leading) {
                    Theme.found
                    Theme.accent.frame(width: width * selectedShare)
                }
                .frame(height: Self.blockHeight)

                if width >= Self.labelledWidth {
                    Text(block.name)
                        .font(Theme.Typeface.caption)
                        .foregroundColor(Theme.ink)
                        .lineLimit(1)
                        .padding(.leading, 8)
                }
            }
            .frame(width: width, alignment: .leading)
            .frame(maxHeight: .infinity, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(description)
        .accessibilityLabel(description)
    }

    private static func format(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: max(0, bytes), countStyle: .file)
    }
}
