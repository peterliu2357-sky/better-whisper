#if canImport(SwiftUI)
import SwiftUI

/// Live microphone loudness as bars, newest on the right. Shared by the app and the keyboard.
public struct WaveformView: View {
    private let levels: AudioLevels
    private let barCount: Int

    /// Shows the newest `barCount` bars.
    public init(levels: AudioLevels, barCount: Int = AudioLevels.capacity) {
        self.levels = levels
        self.barCount = barCount
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 2) {
            ForEach(0..<barCount, id: \.self) { index in
                Capsule()
                    .frame(width: 3, height: 3 + 19 * CGFloat(bar(at: index)))
            }
        }
        .frame(height: 22)
        .animation(.linear(duration: 0.08), value: levels)
        .accessibilityElement()
        .accessibilityIdentifier("waveform")
        .accessibilityLabel("Microphone level")
        .accessibilityValue(String(format: "%.2f", levels.peak))
    }

    /// Bars fill from the right, so an empty window is a flat line.
    private func bar(at index: Int) -> Float {
        let offset = index - (barCount - levels.bars.count)
        return levels.bars.indices.contains(offset) ? levels.bars[offset] : 0
    }
}
#endif
