import SwiftUI

struct SetupView: View {
    @Binding var stage: SetupStage
    @Environment(DictationSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.appTheme) private var theme
    @State private var showingAppearance = false

    var body: some View {
        GeometryReader { proxy in
            let welcome = stage == .welcome
            let panelWidth = max(480, min(proxy.size.width * 0.55, 620))
            ZStack(alignment: .leading) {
                NightSky(stage: stage, panelWidth: panelWidth)
                if welcome {
                    WelcomeScreen(begin: advance) {
                        navigate(.complete)
                    }
                    .padding(.leading, max(60, proxy.size.width * 0.09))
                    .transition(.opacity)
                } else {
                    if stage == .preferences {
                        appearanceChoices
                            .frame(
                                width: proxy.size.width - panelWidth, height: proxy.size.height,
                                alignment: .bottom
                            )
                            .offset(x: panelWidth)
                            .transition(.opacity)
                    }
                    steps
                        .padding(.horizontal, max(40, panelWidth * 0.1))
                        .padding(.top, 54).padding(.bottom, 40)
                        .frame(width: panelWidth, height: proxy.size.height)
                        .background {
                            if theme == .glass {
                                RoundedRectangle(cornerRadius: 24).fill(
                                    Color.paper.opacity(reduceTransparency ? 1 : 0.78)
                                )
                                .appGlass(cornerRadius: 24)
                                .padding(12)
                            } else {
                                Color.paper
                            }
                        }
                        .transition(reduceMotion ? .opacity : .move(edge: .leading).combined(with: .opacity))
                }
            }
            .overlay(alignment: .topTrailing) {
                if welcome {
                    appearanceButton.padding(.top, 32).padding(.trailing, 32)
                }
            }
        }
        .frame(minWidth: 880, minHeight: 610)
        .background(Color(rgb: 0x0D2035))
        .ignoresSafeArea(.container, edges: .top)
        .tint(theme.accent)
    }

    private var appearanceButton: some View {
        Button {
            showingAppearance.toggle()
        } label: {
            Label("Appearance", systemImage: "swatchpalette")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 14).frame(height: 32)
                .background(Color(rgb: 0x0D2035).opacity(0.78), in: Capsule())
                .appGlass(cornerRadius: 16)
                .overlay(Capsule().strokeBorder(.white.opacity(0.28)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .popover(isPresented: $showingAppearance, arrowEdge: .bottom) {
            AppearancePicker(placement: .welcome).frame(width: 320).padding(20)
        }
    }

    private var appearanceChoices: some View {
        AppearancePicker(placement: .setup)
            .frame(maxWidth: 344)
            .padding(.horizontal, 24)
            .padding(.bottom, 30)
            .padding(.top, 70)
            .frame(maxWidth: .infinity)
            .background {
                let shade = Color(rgb: 0x071723)
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: shade.opacity(0.78), location: 0.26),
                        .init(color: shade, location: 1),
                    ], startPoint: .top, endPoint: .bottom
                )
            }
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(nsImage: Artwork.mark).resizable().frame(width: 26, height: 26)
                    .foregroundStyle(Color.accentInk).accessibilityHidden(true)
                Text("Nimblurt").font(.system(size: 19, weight: .bold, design: .rounded)).tracking(-0.55)
                Spacer()
                Button("Skip setup") { navigate(.complete) }.buttonStyle(.plain)
                    .foregroundStyle(Color.muted).disabled(session.isBusy)
            }
            stepProgress.padding(.top, 24)
            Group {
                switch stage {
                case .microphone: MicrophoneStep(advance: advance)
                case .typing: TypingStep(advance: advance)
                case .preferences: DefaultsStep(advance: advance)
                case .practice: PracticeStep(complete: advance)
                case .welcome, .complete: EmptyView()
                }
            }
            .id(stage)
            .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 10)))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            Button("Back", systemImage: "chevron.left") { navigate(stage.previous) }
                .buttonStyle(.plain).foregroundStyle(Color.muted)
                .keyboardShortcut("[", modifiers: .command).disabled(session.isBusy)
        }.foregroundStyle(theme == .glass ? Color.primary : .headline)
    }

    private var stepProgress: some View {
        let steps = SetupStage.steps
        let index = steps.firstIndex(of: stage) ?? 0
        return HStack(spacing: 6) {
            ForEach(steps.indices, id: \.self) { position in
                Capsule().fill(position <= index ? theme.accent : Color.stroke)
                    .frame(height: 4)
            }
        }.accessibilityElement(children: .ignore)
            .accessibilityLabel("Step \(index + 1) of \(steps.count)")
    }

    private func advance() { navigate(stage.next) }

    private func navigate(_ next: SetupStage) {
        if stage == .practice { session.endPractice() }
        withAnimation(reduceMotion ? nil : .smooth(duration: stage == .welcome ? 0.52 : 0.28)) {
            stage = next
        }
    }
}

private struct WelcomeScreen: View {
    let begin: () -> Void
    let skip: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Welcome to")
                .font(.system(size: 27, weight: .medium, design: .rounded))
                .foregroundStyle(Color(rgb: 0xB6EFDE))
            Text("Nimblurt")
                .font(.system(size: 81, weight: .bold, design: .rounded)).tracking(-3.5)
                .foregroundStyle(Color(rgb: 0xFAFFF4)).padding(.top, -5)
            Text("Speak a thought. See it appear\nwhere you’re typing.")
                .font(.system(size: 20, weight: .medium)).lineSpacing(4)
                .foregroundStyle(Color(rgb: 0xD7F0F2)).padding(.top, 12)
            HStack(spacing: 24) {
                Button(action: begin) {
                    HStack(spacing: 14) {
                        Text("Get started")
                        Image(systemName: "arrow.right")
                    }.padding(.horizontal, 5)
                }.buttonStyle(ActionStyle(onDark: true)).keyboardShortcut(.defaultAction)
                Button("Skip setup", action: skip)
                    .buttonStyle(.plain).font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
            }.padding(.top, 34)
        }
        .frame(maxHeight: .infinity, alignment: .center).padding(.bottom, 12)
    }
}

/// Anchor the moon to the artwork pane even when a user resizes the window.
private struct NightSky: View {
    let stage: SetupStage
    private var isWelcome: Bool { stage == .welcome }
    private var skyTint: Color {
        switch stage {
        case .welcome, .microphone, .complete: .clear
        case .typing: Color(rgb: 0x7673E8)
        case .preferences: Color(rgb: 0xDF88AF)
        case .practice: Color(rgb: 0xFFAD68)
        }
    }
    let panelWidth: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shining = false

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let visibleWidth = size.width - panelWidth
            let artWidth = max(size.width, size.height * 1000 / 680, isWelcome ? 0 : visibleWidth / 0.46)
            let artHeight = artWidth * 0.68
            let moonX = isWelcome ? size.width * 0.77 : panelWidth + visibleWidth / 2
            ZStack {
                Image(nsImage: Artwork.sunrise).resizable()
                LinearGradient(
                    colors: [skyTint.opacity(0.26), skyTint.opacity(0.1), .clear],
                    startPoint: .top, endPoint: .bottom
                )
                .blendMode(.screen)
                ForEach(
                    [
                        CGPoint(x: 0.576, y: 0.296), CGPoint(x: 0.959, y: 0.323),
                        CGPoint(x: 0.7, y: 0.09), CGPoint(x: 0.622, y: 0.38),
                    ], id: \.x
                ) { point in
                    Circle().fill(Color(rgb: 0xB7FFD7))
                        .frame(width: 10, height: 10).blur(radius: 4)
                        .opacity(shining ? 0.86 : 0.08)
                        .animation(
                            reduceMotion
                                ? nil
                                : .easeInOut(duration: 1.2 + point.y * 3)
                                    .repeatForever(autoreverses: true), value: shining
                        )
                        .position(x: artWidth * point.x, y: artHeight * point.y)
                }
            }
            .frame(width: artWidth, height: artHeight)
            .position(x: moonX - artWidth * 0.27, y: size.height * 0.5)
        }.clipped().accessibilityHidden(true)
            .onAppear { shining = !reduceMotion }
    }
}

struct SetupHeading: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(title).font(.system(size: 32, weight: .bold, design: .rounded))
                .tracking(-0.95).accessibilityAddTraits(.isHeader)
            Text(detail).font(.system(size: 15)).lineSpacing(3)
                .foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
        }
    }
}
