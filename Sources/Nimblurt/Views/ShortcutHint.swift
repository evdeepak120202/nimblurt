import SwiftUI

struct ShortcutHint: View {
    var key: TalkKey
    var body: some View {
        HStack(spacing: 3) {
            let keys = key.title.prefix { "⌥⌃⇧".contains($0) }
            ForEach(keys.map(String.init) + [String(key.title.dropFirst(keys.count))], id: \.self) { glyph in
                Text(glyph).font(.system(size: 13, weight: .medium)).padding(.horizontal, 5)
                    .frame(minWidth: 24, minHeight: 23)
                    .background(.white.opacity(0.14), in: .rect(cornerRadius: 5))
                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(.white.opacity(0.26)))
                    .shadow(color: .black.opacity(0.1), radius: 0.5, y: 1)
            }
        }
    }
}
