#if canImport(SwiftUI)
import SwiftUI

/// Live microphone loudness as bars that flow from right to left, newest on the right.
/// Shared by the app and the keyboard.
///
/// Loudness arrives about ten times a second, in uneven steps. Drawing each arrival as it comes
/// looks like a stutter, so the view redraws every frame and glides: the row slides left at a
/// steady pace toward where the data says it should be, and the newest bar grows in.
public struct WaveformView: View {
    private let levels: AudioLevels
    private let barCount: Int
    @State private var motion = Motion()

    /// Shows the newest `barCount` bars.
    public init(levels: AudioLevels, barCount: Int = AudioLevels.capacity) {
        self.levels = levels
        self.barCount = barCount
    }

    private static let barWidth: CGFloat = 3
    private static let pitch: CGFloat = 5
    private static let minimumHeight: CGFloat = 3

    public var body: some View {
        let width = CGFloat(barCount) * Self.pitch
        let height: CGFloat = 22
        return TimelineView(.animation) { timeline in
            let position = motion.advance(to: levels, at: timeline.date)
            ZStack {
                ForEach(bars(at: position, width: width, height: height)) { bar in
                    Capsule()
                        .frame(width: Self.barWidth, height: bar.height)
                        .opacity(bar.opacity)
                        .position(x: bar.x + Self.barWidth / 2, y: height / 2)
                }
            }
            .frame(width: width, height: height)
        }
        .frame(width: CGFloat(barCount) * Self.pitch, height: 22)
        .accessibilityElement()
        .accessibilityIdentifier("waveform")
        .accessibilityLabel("Microphone level")
        .accessibilityValue(String(format: "%.2f", levels.peak))
    }

    private struct Bar: Identifiable {
        let id: Int
        let x: CGFloat
        let height: CGFloat
        let opacity: Double
    }

    /// The bars on screen when the row is at `position`, newest on the right.
    private func bars(at position: Double, width: CGFloat, height: CGFloat) -> [Bar] {
        var bars: [Bar] = []
        let newest = levels.total
        // One extra bar on the left, sliding out under the edge.
        for slot in 0...barCount {
            let index = newest - slot
            guard index > 0 else { break }
            let age = position - Double(index)
            guard age > -1 else { continue }
            // Still arriving: a bar grows to its height over the time it takes to slide in.
            let arrival = CGFloat(min(1, max(0, age + 1)))
            let x = width - CGFloat(age + 1) * Self.pitch
            guard x > -Self.pitch else { break }
            let barHeight = Self.minimumHeight + (height - Self.minimumHeight) * CGFloat(value(of: index)) * arrival
            // Fade out at the left edge instead of popping off.
            bars.append(Bar(id: index, x: x, height: barHeight, opacity: Double(min(1, max(0, x / Self.pitch + 1)))))
        }
        return bars
    }

    /// The loudness of the bar with this running number, 1 being the recording's first.
    private func value(of index: Int) -> Float {
        let offset = levels.bars.count - 1 - (levels.total - index)
        return levels.bars.indices.contains(offset) ? levels.bars[offset] : 0
    }

    /// Where the row is right now, in bars since the recording began. Kept across frames.
    private final class Motion {
        private var position = 0.0
        private var lastFrame = Date.distantPast
        /// Bars per second, learned from how fast they arrive.
        private var pace = 10.0
        private var lastTotal = 0
        private var lastArrival = Date.distantPast

        func advance(to levels: AudioLevels, at now: Date) -> Double {
            let total = levels.total
            if total < lastTotal || position > Double(total) + 1 || lastFrame == .distantPast {
                // A new recording.
                position = Double(total)
                lastTotal = total
                lastArrival = levels.updatedAt
            }
            if total > lastTotal {
                let gap = levels.updatedAt.timeIntervalSince(lastArrival)
                if gap > 0.01, gap < 1 {
                    let observed = Double(total - lastTotal) / gap
                    pace += (min(60, max(4, observed)) - pace) * 0.2
                }
                lastTotal = total
                lastArrival = levels.updatedAt
            }
            let elapsed = min(0.1, max(0, now.timeIntervalSince(lastFrame)))
            lastFrame = now
            // Slide at the learned pace, a little faster when behind and slower when ahead, and never
            // past the bar that is still arriving.
            let behind = Double(total) - position
            position = min(Double(total), position + elapsed * pace * (1 + 0.6 * (behind - 0.5)))
            position = max(position, Double(total) - 3)
            return position
        }
    }
}
#endif
