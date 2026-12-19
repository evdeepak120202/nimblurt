import SwiftUI

enum AppTheme: String, CaseIterable {
    case classic
    case glass

    static let storageKey = "appTheme"

    var accent: Color { self == .glass ? Color(nsColor: .controlAccentColor) : .accentInk }
}

extension EnvironmentValues {
    @Entry var appTheme: AppTheme = .classic
}

/// Panels have a separate hosting tree from the workspace. Each root observes
/// the same preference so a switch never recreates the window or its session.
struct ThemedRoot<Content: View>: View {
    @AppStorage(AppTheme.storageKey) private var theme: AppTheme = .classic
    @ViewBuilder let content: () -> Content

    var body: some View {
        content().environment(\.appTheme, theme).tint(theme.accent)
    }
}

extension View {
    func appGlass(cornerRadius: CGFloat) -> some View {
        modifier(FloatingSurface(cornerRadius: cornerRadius))
    }

    func appSheetBackground() -> some View {
        background { ThemeBackground() }
    }

    func framedGroup() -> some View {
        modifier(ContentSurface())
    }
}

/// Reserve glass for controls and navigation. The content underneath remains
/// a stable surface for text, even when the user chooses a vivid accent.
private struct FloatingSurface: ViewModifier {
    let cornerRadius: CGFloat
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if theme == .classic {
            content
        } else if reduceTransparency || contrast == .increased {
            content.background(Color(nsColor: .controlBackgroundColor), in: shape)
                .overlay(shape.strokeBorder(.primary.opacity(0.32)).allowsHitTesting(false))
        } else if #available(macOS 26, *) {
            // Keep foreground symbols in the app's appearance. A separate
            // glass layer prevents vibrancy masks from erasing small glyphs
            // over the dark recording artwork or a transparent NSPanel.
            content.background {
                shape.fill(.clear)
                    .glassEffect(.regular, in: shape)
                    .background(Color(nsColor: .controlBackgroundColor).opacity(0.72), in: shape)
                    .allowsHitTesting(false)
            }
        } else {
            content.background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(.primary.opacity(0.12)).allowsHitTesting(false))
        }
    }
}

private struct ContentSurface: ViewModifier {
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let glass = theme == .glass
        let shape = RoundedRectangle(cornerRadius: glass ? 16 : 12)
        content.background {
            if glass && !reduceTransparency && contrast != .increased {
                shape.fill(.regularMaterial)
            } else {
                shape.fill(glass ? Color(nsColor: .controlBackgroundColor) : .paper)
            }
        }
        .overlay {
            shape.strokeBorder(
                contrast == .increased ? Color.secondary : glass ? .primary.opacity(0.1) : .stroke
            )
            .allowsHitTesting(false)
        }
    }
}

struct ThemeBackground: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if theme == .glass {
            Color(nsColor: .windowBackgroundColor)
                .overlay {
                    if !reduceTransparency && contrast != .increased {
                        LinearGradient(
                            colors: [
                                Color.accentInk.opacity(scheme == .dark ? 0.12 : 0.08),
                                Color.clear, theme.accent.opacity(0.045),
                            ],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        )
                        .accessibilityHidden(true)
                    }
                }
                .clipped()
                .allowsHitTesting(false)
        } else {
            Color.paper
        }
    }
}
