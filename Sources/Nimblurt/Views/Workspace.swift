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
    @Environment(Library.self) private var library
    @Environment(DictationSession.self) private var session

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Color.stroke.frame(width: 1)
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
            .padding(.horizontal, 34).padding(.bottom, 24).padding(.top, 39)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Color.paper)
        }
        .tint(.accentInk)
        .frame(minWidth: 880, minHeight: 610)
        .ignoresSafeArea(.container, edges: .top)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(nsImage: Artwork.mark).resizable().frame(width: 31, height: 31).foregroundStyle(
                    Color.accentInk)
                Text("Nimblurt").font(.system(size: 22, weight: .bold, design: .rounded)).tracking(-0.65)
            }
            .overlay(alignment: .bottomLeading) {
                if let beta = AppRelease.current.beta {
                    Text("Beta \(beta)").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                        .offset(x: 39, y: 13)
                }
            }
            .padding(.leading, 10).padding(.bottom, 25)
            ForEach(Page.allCases, id: \.self) { item in
                if item == .models { Divider().padding(.vertical, 11).padding(.horizontal, 9) }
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
                    .foregroundStyle(page == item ? Color.accentInk : .headline)
                    .background(page == item ? Color.selectedRow : Color.clear, in: .rect(cornerRadius: 9))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(page == item ? .isSelected : [])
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
            .buttonStyle(.plain).help("Configure speech and cleanup")
        }
        .padding(.horizontal, 14).padding(.top, 48).padding(.bottom, 15)
        .frame(width: 202).background(Color.rail)
    }
}
