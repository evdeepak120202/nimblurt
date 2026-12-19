import SwiftUI

/// The same two previews appear over the welcome art, in setup and in Settings.
struct AppearancePicker: View {
    enum Placement { case welcome, setup, settings }
    let placement: Placement

    @AppStorage(AppTheme.storageKey) private var theme: AppTheme = .classic
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    private var detail: String {
        if theme == .glass {
            if reduceTransparency { return "Reduce Transparency is on. Panels stay solid." }
            if contrast == .increased { return "Increase Contrast is on. Panels stay solid." }
            if #unavailable(macOS 26) { return "Uses translucent material on this macOS version." }
        }
        return "Follows your Mac’s light or dark appearance."
    }

    var body: some View {
        Group {
            if placement == .settings {
                HStack(spacing: 24) {
                    VStack(alignment: .leading, spacing: 5) {
                        title
                        caption
                    }
                    Spacer(minLength: 0)
                    choices.frame(width: 284)
                }
            } else {
                VStack(spacing: 12) {
                    title
                    choices
                    caption
                }
            }
        }
        .foregroundStyle(placement == .setup ? Color.white : Color.headline)
    }

    private var title: some View {
        Text("Appearance").font(.system(size: placement == .settings ? 13 : 15, weight: .semibold))
            .accessibilityAddTraits(.isHeader)
    }

    private var caption: some View {
        Text(detail).font(.callout)
            .foregroundStyle(placement == .setup ? Color.white.opacity(0.88) : Color.muted)
            .multilineTextAlignment(placement == .settings ? .leading : .center)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var choices: some View {
        HStack(spacing: 14) {
            choice(.classic, title: "Classic")
            choice(.glass, title: "Liquid Glass")
        }
    }

    private func choice(_ option: AppTheme, title: String) -> some View {
        let selected = theme == option
        let accent = placement == .setup ? Color.white : theme.accent
        let unselected = placement == .setup ? Color.white.opacity(0.72) : Color.secondary
        return Button {
            theme = option
        } label: {
            VStack(spacing: 7) {
                AppearancePreview(theme: option)
                    .padding(3)
                    .overlay {
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(selected ? accent : .clear, lineWidth: 2)
                    }
                HStack(spacing: 5) {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected ? accent : unselected)
                    Text(title).fontWeight(selected ? .semibold : .regular)
                }
                .font(.system(size: 13))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A miniature of the dictation workspace with the real banner artwork, a
/// selected sidebar row and mock transcript lines. Never reads user history.
private struct AppearancePreview: View {
    let theme: AppTheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    private var glass: Bool { theme == .glass }
    private var translucent: Bool { glass && !reduceTransparency && contrast != .increased }

    var body: some View {
        Color.paper.aspectRatio(1.8, contentMode: .fit)
            .overlay {
                if translucent {
                    LinearGradient(
                        colors: [.cyan.opacity(0.25), .mint.opacity(0.13), .blue.opacity(0.17)],
                        startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            }
            .overlay {
                GeometryReader { proxy in
                    HStack(spacing: 0) {
                        sidebar.frame(width: proxy.size.width * 0.26)
                        content
                    }
                }
            }
            .clipShape(.rect(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.primary.opacity(0.15)))
            .accessibilityHidden(true)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 2) {
                ForEach([Color.red, .yellow, .green], id: \.self) { color in
                    Circle().fill(color).frame(width: 4, height: 4)
                }
            }
            Capsule().fill(theme.accent.opacity(0.75)).frame(height: 6)
            ForEach(0..<3, id: \.self) { _ in
                Capsule().fill(Color.muted.opacity(0.45)).frame(height: 2)
            }
            Spacer(minLength: 0)
        }
        .padding(6)
        .background {
            if translucent {
                RoundedRectangle(cornerRadius: 6).fill(.ultraThinMaterial)
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.white.opacity(0.5)))
            } else {
                Color.rail
            }
        }
        .padding(glass ? 4 : 0)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 4) {
            Capsule().fill(Color.headline.opacity(0.7)).frame(width: 30, height: 3)
            Image(nsImage: Artwork.landscape)
                .resizable().scaledToFit().clipShape(.rect(cornerRadius: 5))
                .overlay(alignment: .leading) {
                    VStack(alignment: .leading, spacing: 4) {
                        Capsule().fill(.white).frame(width: 30, height: 3)
                        Capsule().fill(Color(rgb: 0x8CEED0)).frame(
                            width: 21, height: 6)
                    }.padding(.leading, 6)
                }
            HStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { _ in
                    Capsule().fill(Color.muted.opacity(0.36)).frame(height: 2)
                }
            }
            .padding(.horizontal, 5).padding(.vertical, 3)
            .background(Color.rail.opacity(translucent ? 0.8 : 1), in: Capsule())
            .padding(.top, glass ? -9 : -3)
            Spacer(minLength: 0)
            Capsule().fill(Color.muted.opacity(0.42)).frame(height: 2)
            Capsule().fill(Color.muted.opacity(0.42)).frame(width: 45, height: 2)
        }
        .padding(7)
    }
}
