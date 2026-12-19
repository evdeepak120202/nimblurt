import SwiftUI

/// Only the most recent meter readings are drawn. Silence is a row of dots.
/// Reduce Motion replaces the moving history with a segmented peak indicator.
struct LevelMeter: View {
    let levels: MicrophoneLevels
    var tint = RecorderPalette.classic.accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Canvas { context, size in
            let samples = levels.samples
            let pitch = size.width / CGFloat(samples.count)
            let width = min(pitch * 0.67, 3)
            for (index, sample) in samples.enumerated() {
                let position = CGFloat(index) / CGFloat(samples.count - 1)
                let energy = CGFloat(sample)
                let lit = CGFloat(index) < CGFloat(levels.current) * CGFloat(samples.count)
                let height =
                    reduceMotion
                    ? (lit ? size.height * 0.5 : width)
                    : width + (size.height - width) * pow(energy, 1.5)
                let rect = CGRect(
                    x: pitch * (CGFloat(index) + 0.5) - width / 2, y: (size.height - height) / 2,
                    width: width, height: height)
                let alpha = reduceMotion ? (lit ? 1.0 : 0.3) : 0.52 + Double(position) * 0.48
                context.fill(
                    Path(roundedRect: rect, cornerRadius: width / 2),
                    with: .color(tint.opacity(alpha)))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Microphone level")
        .accessibilityValue("\(Int(levels.current * 100)) percent")
    }
}
