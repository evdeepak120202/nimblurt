import SwiftUI

extension Color {
    static let accentInk = Color(light: 0x006C60, dark: 0x70E5CB)
    static let paper = Color(light: 0xFDFEFE, dark: 0x172028)
    static let rail = Color(light: 0xF1F5F6, dark: 0x10181F)
    static let stroke = Color(light: 0xDCE4E6, dark: 0x32404A)
    static let muted = Color(light: 0x54646F, dark: 0xABBFC6)
    static let selectedRow = Color(light: 0xD7F2EA, dark: 0x1E423F)
    static let headline = Color(light: 0x152735, dark: 0xECF6F7)
    static let buttonFill = Color(rgb: 0x00695D)

    init(rgb: Int) {
        self.init(nsColor: NSColor(rgb: rgb))
    }

    private init(light: Int, dark: Int) {
        self.init(
            nsColor: NSColor(name: nil) { appearance in
                NSColor(rgb: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
            })
    }
}

extension NSColor {
    fileprivate convenience init(rgb: Int) {
        self.init(
            srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
}

enum Artwork {
    static func load(_ name: String) -> NSImage {
        let url =
            Bundle.main.url(forResource: name, withExtension: "png")
            ?? URL(filePath: FileManager.default.currentDirectoryPath)
            .appending(path: "Resources/\(name).png")
        return NSImage(contentsOf: url) ?? NSImage()
    }
    static let sunrise = load("FirstLight")
    static let landscape = load("NightRun")
    static let mark: NSImage = {
        let image = load("Mark")
        image.isTemplate = true
        image.size = NSSize(width: 19, height: 19)
        return image
    }()

    /// The status item tints one template image. Cut out the arrow and its
    /// surrounding gap so both stay visible on any menu bar background.
    static let updateMark: NSImage = {
        let image = NSImage(size: NSSize(width: 29, height: 19), flipped: false) { bounds in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            mark.draw(in: NSRect(origin: .zero, size: mark.size))
            let badge = CGRect(x: bounds.maxX - 11, y: bounds.maxY - 11, width: 11, height: 11)
            context.saveGState()
            defer { context.restoreGState() }
            context.setBlendMode(.clear)
            context.fillEllipse(in: badge.insetBy(dx: -1, dy: -1))
            context.setBlendMode(.normal)
            context.setFillColor(gray: 0, alpha: 1)
            context.fillEllipse(in: badge)
            context.translateBy(x: badge.midX, y: badge.midY)
            context.setBlendMode(.clear)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.setLineWidth(1.5)
            context.move(to: CGPoint(x: 0, y: -2.5))
            context.addLine(to: CGPoint(x: 0, y: 2.5))
            context.addLines(between: [CGPoint(x: -2.5, y: 0), CGPoint(x: 0, y: 2.5), CGPoint(x: 2.5, y: 0)])
            context.strokePath()
            return true
        }
        image.isTemplate = true
        return image
    }()
}

struct ActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    var compact = false
    var onDark = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 13 : 14, weight: .semibold))
            .foregroundStyle(onDark ? Color(rgb: 0x0A3031) : Color.white)
            .padding(.horizontal, compact ? 14 : 19)
            .frame(height: compact ? 32 : 41)
            .background(
                (onDark ? Color(rgb: 0x8CEED0) : Color.buttonFill).opacity(configuration.isPressed ? 0.8 : 1),
                in: RoundedRectangle(cornerRadius: compact ? 8 : 11)
            )
            .opacity(enabled ? 1 : 0.55)
            .contentShape(Rectangle())
    }
}

struct PageHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder let trailing: () -> Trailing

    init(_ title: String, @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }) {
        self.title = title
        self.trailing = trailing
    }

    var body: some View {
        HStack(spacing: 18) {
            Text(title).font(.system(size: 26, weight: .bold)).tracking(-0.7)
                .foregroundStyle(Color.headline)
            Spacer()
            trailing()
        }
        .frame(minHeight: 35)
    }
}

struct Notice: View {
    let message: String
    var dismiss: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Image(systemName: "exclamationmark.circle").foregroundStyle(Color.accentInk)
            Text(message).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            Spacer()
            if let dismiss {
                Button("Dismiss", systemImage: "xmark", action: dismiss)
                    .labelStyle(.iconOnly).buttonStyle(.plain)
            }
        }
        .padding(12).background(Color.selectedRow, in: .rect(cornerRadius: 10))
    }
}

extension View {
    func framedGroup() -> some View {
        self.background(Color.paper, in: .rect(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.stroke))
    }
}

struct CopyButton: View {
    var text: String
    @State private var copied = false

    var body: some View {
        Button(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc") {
            TextInsertion.copy(text)
            copied = true
        }
        .buttonStyle(.borderless).foregroundStyle(copied ? Color.accentInk : .muted)
        .disabled(text.isEmpty)
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(1.4))
            if !Task.isCancelled { copied = false }
        }
    }
}
