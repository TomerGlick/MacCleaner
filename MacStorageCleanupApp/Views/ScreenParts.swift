import SwiftUI

/// The title row every screen starts with, with its controls on the right.
struct ScreenHeader<Controls: View>: View {
    let title: String
    @ViewBuilder var controls: Controls

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(Theme.Typeface.screenTitle)
            Spacer()
            controls
        }
        .padding(.horizontal, Theme.Spacing.page)
        .padding(.top, Theme.Spacing.headerTop)
        .frame(minHeight: 36)
    }
}

/// The one sentence that sums a screen up, and a line explaining it.
struct ScreenHero: View {
    let headline: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(headline)
                .font(Theme.Typeface.headline)
                .monospacedDigit()
            Text(detail)
                .font(Theme.Typeface.subheadline)
                .foregroundColor(Theme.mute)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Theme.Spacing.page)
        .padding(.top, Theme.Spacing.heroTop)
        .padding(.bottom, Theme.Spacing.heroBottom)
    }
}

/// A screen with nothing loaded yet: what it is for, and the button that fills it.
struct EmptyScreen: View {
    let headline: String
    let detail: String
    let buttonTitle: String
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(headline)
                .font(Theme.Typeface.headline)
            Text(detail)
                .font(Theme.Typeface.subheadline)
                .foregroundColor(Theme.mute)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            Button(buttonTitle, action: action)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.top, 22)
        }
        .padding(Theme.Spacing.page)
        .frame(maxWidth: 560, alignment: .leading)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A message across the width of a screen, marked by an icon as well as its colour.
struct NoticeBar<Action: View>: View {
    let icon: String
    let color: Color
    let text: String
    @ViewBuilder var action: Action

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundColor(color)
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            action
        }
        .padding(.horizontal, Theme.Spacing.page)
        .padding(.vertical, 10)
        .background(Theme.panel)
        .overlay(alignment: .top) { Theme.line.frame(height: 1) }
    }
}

extension View {
    /// The type, text colour and background shared by every screen.
    func screenStyle() -> some View {
        font(Theme.Typeface.body)
            .foregroundColor(Theme.ink)
            .background(Theme.background)
    }

    /// A list row separated from the next by a line, not boxed in a card.
    func listRow() -> some View {
        padding(.vertical, 10)
            .overlay(alignment: .bottom) { Theme.line.frame(height: 1) }
            .padding(.horizontal, Theme.Spacing.page)
    }
}
