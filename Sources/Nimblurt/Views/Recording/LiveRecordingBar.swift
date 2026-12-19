import SwiftUI

struct LiveRecordingBar: View {
    let session: DictationSession

    var body: some View {
        RecordingBar(
            phase: session.phase, startedAt: session.startedAt, target: session.recordingTarget,
            handsFree: session.handsFree, levels: session.levels,
            finish: { session.finish() }, cancel: { session.cancel() })
    }
}

/// The target and the controls stay anchored as the level and time change.
/// No recognized text or window title is displayed over another app.
struct RecordingBar: View {
    let phase: DictationSession.Phase
    let startedAt: Date
    let target: RecordingTarget
    let handsFree: Bool
    let levels: MicrophoneLevels
    let finish: () -> Void
    let cancel: () -> Void
    @Environment(\.recorderPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        RecorderSurface {
            HStack(spacing: 12) {
                if phase == .recording {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 7) {
                            Circle().fill(palette.recording).frame(width: 8, height: 8)
                                .overlay(Circle().stroke(palette.recording.opacity(0.19), lineWidth: 3))
                                .accessibilityHidden(true)
                            Text(startedAt, style: .timer)
                                .font(.system(size: 17, weight: .semibold, design: .rounded))
                                .monospacedDigit().lineLimit(1).fixedSize()
                            if handsFree {
                                Image(systemName: "lock.fill").font(.system(size: 10))
                                    .foregroundStyle(palette.secondary)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(handsFree ? "Listening, hands-free" : "Listening")
                        targetLabel
                    }
                    .frame(width: 94, alignment: .leading)
                    LevelMeter(levels: levels, tint: palette.accent).frame(height: 37)
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(phase.rawValue).font(.system(size: 14, weight: .semibold))
                        targetLabel
                    }
                    Spacer(minLength: 0)
                }

                // Reserve the finish button's place during processing. A second
                // click there must never land on Cancel and discard the result.
                HStack(spacing: 3) {
                    if phase != .delivering {
                        RecorderButton(role: .cancel, action: cancel)
                    }
                    if phase == .recording {
                        RecorderButton(role: .finish, action: finish)
                    } else {
                        ProcessingMark().frame(width: 44, height: 44)
                    }
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: phase)
        }
    }

    private var targetLabel: some View {
        HStack(spacing: 4) {
            Image(systemName: target.symbol).font(.system(size: 10, weight: .semibold))
                .frame(width: 11)
            Text(target.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
        }
        .foregroundStyle(palette.secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Destination, \(target.title)")
        .help(target.title)
    }
}

private struct ProcessingMark: View {
    @Environment(\.recorderPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var running = false

    var body: some View {
        ZStack {
            Circle().stroke(palette.accent.opacity(0.2), lineWidth: 2)
            Circle().trim(from: 0, to: 0.32)
                .stroke(palette.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(running && !reduceMotion ? 360 : 0))
                .animation(
                    reduceMotion ? nil : .linear(duration: 1.1).repeatForever(autoreverses: false),
                    value: running)
            Image(nsImage: Artwork.mark).foregroundStyle(palette.accent)
        }
        .frame(width: 34, height: 34)
        .accessibilityHidden(true)
        .onAppear { running = true }
    }
}
