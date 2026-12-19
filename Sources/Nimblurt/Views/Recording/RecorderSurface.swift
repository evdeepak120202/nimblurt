import SwiftUI

enum RecorderPalette {
    static let mint = Color(rgb: 0x80EBC8)
    static let ink = Color(rgb: 0x082925)
    static let secondary = Color(rgb: 0xBED0D4)
    static let coral = Color(rgb: 0xFF8275)
    static let top = Color(rgb: 0x203338)
    static let bottom = Color(rgb: 0x101A21)
}

enum RecorderLayout {
    static let size = CGSize(width: 352, height: 64)
}

struct RecorderSurface<Content: View>: View {
    @Environment(\.colorSchemeContrast) private var contrast
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(.leading, 21).padding(.trailing, 10)
            .frame(width: RecorderLayout.size.width, height: RecorderLayout.size.height)
            .foregroundStyle(.white)
            .background(
                LinearGradient(
                    colors: [RecorderPalette.top, RecorderPalette.bottom], startPoint: .top, endPoint: .bottom
                ),
                in: Capsule()
            )
            .overlay {
                Capsule().strokeBorder(
                    .white.opacity(contrast == .increased ? 0.72 : 0.18), lineWidth: 1
                )
                .allowsHitTesting(false)
            }
            .preferredColorScheme(.dark)
    }
}

struct RecorderButton: View {
    enum Role { case cancel, finish }
    let role: Role
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        let finish = role == .finish
        let label = finish ? "Finish dictation" : "Cancel dictation"
        Button(action: action) {
            Image(systemName: finish ? "checkmark" : "xmark")
                .font(.system(size: finish ? 17 : 14, weight: .bold))
                .foregroundStyle(finish ? RecorderPalette.ink : .white)
                .frame(width: 38, height: 38)
                .background(
                    finish ? RecorderPalette.mint : .white.opacity(hovered ? 0.19 : 0.09), in: Circle()
                )
                .overlay(Circle().strokeBorder(.white.opacity(0.12)))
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

    var body: some View {
        RecorderSurface {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: 34, height: 34)
                    .foregroundStyle(RecorderPalette.mint)
                    .background(RecorderPalette.mint.opacity(0.12), in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 14, weight: .semibold)).lineLimit(detail == nil ? 2 : 1)
                    if let detail {
                        Text(detail).font(.system(size: 12)).foregroundStyle(RecorderPalette.secondary)
                            .lineLimit(2)
                    }
                }
                .minimumScaleFactor(0.91).accessibilityElement(children: .combine)
                if let actionTitle {
                    Spacer(minLength: 0)
                    Button(actionTitle) { action() }
                        .buttonStyle(ActionStyle(compact: true, onDark: true))
                        .fixedSize().padding(.trailing, 6)
                } else {
                    Color.clear.frame(width: 11, height: 1)
                }
            }
        }
    }
}
