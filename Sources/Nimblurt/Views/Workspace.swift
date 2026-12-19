import SwiftUI

enum Page: String, CaseIterable {
    case dictation = "Dictation"
    case history = "History"
    case dictionary = "Dictionary"
    case snippets = "Snippets"
    case models = "Models"
    case rules = "App rules"
    case settings = "Settings"

    var symbol: String {
        switch self {
        case .dictation: "waveform"
        case .history: "clock.arrow.circlepath"
        case .dictionary: "book.closed"
        case .snippets: "text.quote"
        case .models: "cpu"
        case .rules: "rectangle.on.rectangle"
        case .settings: "gearshape"
        }
    }
}

struct Workspace: View {
    @Binding var page: Page
    @Environment(\.appTheme) private var theme
    private var glass: Bool { theme == .glass }
    @Environment(Library.self) private var library
    @Environment(DictationSession.self) private var session
    @Environment(LocalModels.self) private var models
    @Environment(Updates.self) private var updates

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .appGlass(cornerRadius: 22)
                .padding(glass ? 10 : 0)
            if !glass { Color.stroke.frame(width: 1) }
            VStack(spacing: 16) {
                if let issue = library.issue { Notice(message: issue) { library.issue = nil } }
                if let error = session.shortcutError { Notice(message: error) }
                switch page {
                case .dictation: DictationView(page: $page)
                case .history: HistoryView()
                case .dictionary: PhraseBook(kind: .word).id(page)
                case .snippets: PhraseBook(kind: .snippet).id(page)
                case .models: ModelsView()
                case .rules: AppRulesView()
                case .settings: PreferencesView()
                }
            }
            .padding(.leading, glass ? 15 : 34).padding(.trailing, glass ? 28 : 34)
            .padding(.bottom, 24).padding(.top, 39)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .background { ThemeBackground() }
        .tint(theme.accent)
        .frame(minWidth: 880, minHeight: 610)
        .ignoresSafeArea(.container, edges: .top)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 9) {
                Image(nsImage: Artwork.mark).resizable().frame(width: 30, height: 30)
                    .foregroundStyle(glass ? Color.primary : Color.accentInk).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Nimblurt").font(.system(size: 21, weight: .bold, design: .rounded)).tracking(-0.6)
                    if let beta = updates.release.beta {
                        Text("Beta \(beta)").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    }
                }
            }
            .accessibilityElement(children: .combine)
            .padding(.leading, 10).padding(.bottom, 19)
            ForEach(Page.allCases, id: \.self) { item in
                if item == .models { Divider().padding(.vertical, 11).padding(.horizontal, 9) }
                if item == .settings, updates.release.supportsUpdates,
                    let version = updates.availableVersion
                {
                    UpdateSidebarRow(version: version, action: updates.check)
                        .disabled(!updates.canCheck || session.isBusy || models.downloading != nil)
                }
                let selected = page == item
                Button {
                    page = item
                } label: {
                    HStack(spacing: 11) {
                        Image(systemName: item.symbol).font(.system(size: 15, weight: .medium)).frame(
                            width: 21)
                        Text(item.rawValue).font(
                            .system(size: 14, weight: page == item ? .semibold : .medium))
                        Spacer()
                        if item == .dictation && session.isBusy {
                            Circle().fill(Color.accentInk).frame(width: 7, height: 7)
                        }
                    }
                    .padding(.horizontal, 12).frame(height: 38)
                    .foregroundStyle(glass ? Color.primary : selected ? .accentInk : .headline)
                    .background {
                        if selected {
                            RoundedRectangle(cornerRadius: glass ? 18 : 9)
                                .fill(glass ? theme.accent.opacity(0.18) : Color.selectedRow)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(SidebarButton(selected: selected, glass: glass))
                .accessibilityAddTraits(selected ? .isSelected : [])
                .help(item.rawValue)
            }
            Spacer()
            Button {
                page = .models
            } label: {
                VStack(alignment: .leading, spacing: 5) {
                    Label(
                        library.settings.routing,
                        systemImage: library.settings.routing == "Remote server" ? "network" : "macbook"
                    )
                    .fontWeight(.medium)
                    Text(library.settings.currentModel(.speech))
                        .foregroundStyle(Color.muted).lineLimit(1).font(.system(size: 12))
                }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(SidebarButton(selected: false, glass: glass)).help("Configure speech and cleanup")
        }
        .padding(.horizontal, glass ? 10 : 14).padding(.top, glass ? 38 : 48).padding(.bottom, glass ? 8 : 15)
        .frame(width: glass ? 194 : 202).background(glass ? Color.clear : Color.rail)
    }
}

private struct SidebarButton: ButtonStyle {
    let selected: Bool
    let glass: Bool
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                Color.primary.opacity(configuration.isPressed ? 0.1 : hovered && !selected ? 0.055 : 0),
                in: .rect(cornerRadius: glass ? 18 : 9)
            )
            .onHover { hovered = $0 }
    }
}

struct UpdateSidebarRow: View {
    let version: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                Image(systemName: "arrow.up.circle.fill").font(.system(size: 19)).frame(width: 21)
                    .padding(.trailing, 9)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Update available").font(.system(size: 13, weight: .semibold))
                    Text(version).font(.system(size: 12)).foregroundStyle(Color.muted)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold))
            }
            .lineLimit(1)
            .foregroundStyle(Color.accentInk)
            .padding(.horizontal, 12).frame(height: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Update available, \(version)")
        .accessibilityHint("Review the release notes and installation options")
        .help("Review update to \(version)…")
    }
}
