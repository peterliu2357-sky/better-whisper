import SwiftUI
import WisperCore

/// Thin bars across the whole width of the page. Still and faint while nothing is recorded; while recording, the
/// microphone's loudness flows through them from right to left, newest on the right.
struct StudioWaveform: View {
    let levels: AudioLevels
    let isLive: Bool
    @State private var motion = Motion()

    private static let barWidth: CGFloat = 2
    private static let pitch: CGFloat = 6
    private static let minimumHeight: CGFloat = 4

    var body: some View {
        // Still bars need no clock.
        TimelineView(.animation(paused: !isLive)) { timeline in
            Canvas { context, size in
                let count = Int(size.width / Self.pitch)
                if isLive {
                    let position = motion.advance(to: levels, at: timeline.date)
                    draw(&context, size: size, count: count, position: position)
                } else {
                    for slot in 0..<count {
                        let height = Self.minimumHeight + (size.height * 0.5 - Self.minimumHeight) * Self.stillShape(slot, of: count)
                        bar(&context, x: size.width - CGFloat(slot + 1) * Self.pitch, height: height, size: size, color: Theme.hairline)
                    }
                }
            }
        }
        .accessibilityElement()
        .accessibilityIdentifier("home-waveform")
        .accessibilityLabel("Microphone level")
        .accessibilityValue(isLive ? String(format: "%.2f", levels.peak) : "")
    }

    private func draw(_ context: inout GraphicsContext, size: CGSize, count: Int, position: Double) {
        // One extra bar on the left, sliding out under the edge.
        for slot in 0...count {
            let index = motion.total - slot
            let age = position - Double(index)
            guard age > -1 else { continue }
            let x = size.width - CGFloat(age + 1) * Self.pitch
            guard x > -Self.pitch else { break }
            // Still arriving: a bar grows to its height over the time it takes to slide in.
            let arrival = CGFloat(min(1, max(0, age + 1)))
            let height = Self.minimumHeight + (size.height - Self.minimumHeight) * CGFloat(motion.value(of: index)) * arrival
            // Before the recording began there was nothing: those bars stay low and faint.
            bar(&context, x: x, height: height, size: size, color: index > 0 ? Theme.accent : Theme.hairline)
        }
    }

    private func bar(_ context: inout GraphicsContext, x: CGFloat, height: CGFloat, size: CGSize, color: Color) {
        let rect = CGRect(x: x, y: (size.height - height) / 2, width: Self.barWidth, height: height)
        context.fill(Path(roundedRect: rect, cornerRadius: Self.barWidth / 2), with: .color(color))
    }

    /// A quiet shape for the still bars, the same every time: a few slow swells, between 0 and 1.
    private static func stillShape(_ slot: Int, of count: Int) -> CGFloat {
        let t = Double(slot)
        let swell = sin(t * 0.21) * sin(t * 0.057 + 1.3)
        let ripple = sin(t * 1.7) * 0.25
        return CGFloat(min(1, max(0, abs(swell) * 0.8 + ripple * abs(swell))))
    }

    /// Every bar of the recording so far and where the row is right now, kept across frames.
    /// `AudioLevels` only holds the newest bars; a row this wide shows more than that.
    private final class Motion {
        private var history: [Float] = []
        private(set) var total = 0
        private var position = 0.0
        private var lastFrame = Date.distantPast
        /// Bars per second, learned from how fast they arrive.
        private var pace = 10.0
        private var lastArrival = Date.distantPast

        /// The loudness of the bar with this running number, 1 being the recording's first.
        func value(of index: Int) -> Float {
            let offset = history.count - 1 - (total - index)
            return history.indices.contains(offset) ? history[offset] : 0
        }

        func advance(to levels: AudioLevels, at now: Date) -> Double {
            if levels.total < total || lastFrame == .distantPast || now.timeIntervalSince(lastFrame) > 1 {
                // A new recording.
                history = levels.bars
                total = levels.total
                position = Double(total)
                lastArrival = levels.updatedAt
            }
            if levels.total > total {
                let arrived = levels.total - total
                let gap = levels.updatedAt.timeIntervalSince(lastArrival)
                if gap > 0.01, gap < 1 {
                    pace += (min(60, max(4, Double(arrived) / gap)) - pace) * 0.2
                }
                history.append(contentsOf: levels.bars.suffix(arrived))
                // More than the widest screen shows.
                if history.count > 400 { history.removeFirst(history.count - 400) }
                total = levels.total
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
