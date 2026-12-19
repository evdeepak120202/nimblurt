import SwiftUI

struct RecorderPalette {
    let primary: Color
    let secondary: Color
    let accent: Color
    let checkmark: Color
    let recording: Color

    static let classic = RecorderPalette(
        primary: .white, secondary: Color(rgb: 0xBED0D4), accent: Color(rgb: 0x80EBC8),
        checkmark: Color(rgb: 0x082925), recording: Color(rgb: 0xFF8275))
    static let glass = RecorderPalette(
        primary: .primary, secondary: .secondary, accent: .accentInk,
        checkmark: Color(nsColor: .controlBackgroundColor), recording: Color(nsColor: .systemRed))
}

extension EnvironmentValues {
    var recorderPalette: RecorderPalette { appTheme == .glass ? .glass : .classic }
}

enum RecorderLayout {
    static let size = CGSize(width: 352, height: 64)
}

struct RecorderSurface<Content: View>: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.recorderPalette) private var palette
    @Environment(\.colorSchemeContrast) private var contrast
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(.leading, 21).padding(.trailing, 10)
            .frame(width: RecorderLayout.size.width, height: RecorderLayout.size.height)
            .foregroundStyle(palette.primary)
            .background {
                if theme == .classic {
                    Capsule().fill(
                        LinearGradient(
                            colors: [Color(rgb: 0x203338), Color(rgb: 0x101A21)],
                            startPoint: .top, endPoint: .bottom))
                }
            }
            .appGlass(cornerRadius: RecorderLayout.size.height / 2)
            .overlay {
                if theme == .classic || contrast == .increased {
                    Capsule().strokeBorder(palette.primary.opacity(contrast == .increased ? 0.72 : 0.18))
                        .allowsHitTesting(false)
                }
            }
            .preferredColorScheme(theme == .classic ? .dark : nil)
    }
}

struct RecorderButton: View {
    enum Role { case cancel, finish }
    let role: Role
    let action: () -> Void
    @Environment(\.recorderPalette) private var palette
    @State private var hovered = false

    var body: some View {
        let finish = role == .finish
        let label = finish ? "Finish dictation" : "Cancel dictation"
        Button(action: action) {
            Image(systemName: finish ? "checkmark" : "xmark")
                .font(.system(size: finish ? 17 : 14, weight: .bold))
                .foregroundStyle(finish ? palette.checkmark : palette.primary)
                .frame(width: 38, height: 38)
                .background(
                    finish ? palette.accent : palette.primary.opacity(hovered ? 0.19 : 0.09), in: Circle()
                )
                .overlay(Circle().strokeBorder(palette.primary.opacity(0.12)))
                .brightness(finish && hovered ? 0.06 : 0)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(label).help(label)
        .onHover { hovered = $0 }
    }
}

struct RecordingNotice: View {
    let title: String
    let detail: String?
    let symbol: String
    let actionTitle: String?
    let action: @MainActor () -> Void
    @Environment(\.appTheme) private var theme
    @Environment(\.recorderPalette) private var palette

    var body: some View {
        RecorderSurface {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: 34, height: 34)
                    .foregroundStyle(palette.accent)
                    .background(palette.accent.opacity(0.12), in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 14, weight: .semibold)).lineLimit(detail == nil ? 2 : 1)
                    if let detail {
                        Text(detail).font(.system(size: 12)).foregroundStyle(palette.secondary)
                            .lineLimit(2)
                    }
                }
                .minimumScaleFactor(0.91).accessibilityElement(children: .combine)
                if let actionTitle {
                    Spacer(minLength: 0)
                    Group {
                        let button = Button(actionTitle) { action() }
                        if theme == .glass {
                            button.buttonStyle(.bordered).buttonBorderShape(.capsule)
                        } else {
                            button.buttonStyle(ActionStyle(compact: true, onDark: true))
                        }
                    }.fixedSize().padding(.trailing, 6)
                } else {
                    Color.clear.frame(width: 11, height: 1)
                }
            }
        }
    }
}
