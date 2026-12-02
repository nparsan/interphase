import SwiftUI

struct GoalConfetti: View {
    let celebration: GoalCelebration?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let colors: [Color] = [
        Color(red: 0.96, green: 0.78, blue: 0.43),
        Color(red: 0.55, green: 0.84, blue: 0.71),
        Color(red: 0.79, green: 0.68, blue: 0.95),
        Color(red: 0.94, green: 0.62, blue: 0.61)
    ]

    var body: some View {
        Group {
            if let celebration {
                if reduceMotion {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 22))
                        .padding(12)
                        .glassEffect(.regular, in: .circle)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    TimelineView(.animation) { timeline in
                        Canvas { context, size in
                            let elapsed = max(0, timeline.date.timeIntervalSince(celebration.startedAt))
                            let fade = max(0, min(1, (1.40 - elapsed) / 0.48))
                            let reach = min(size.width * 0.45, 215)
                            let height = min(size.height * 0.55, 130)

                            for index in 0..<26 {
                                let angle = Double(index) * 2.39996
                                let speed = 0.4 + Double(index % 6) / 7
                                let x = size.width * 0.5 + cos(angle) * reach * speed * elapsed
                                let y = size.height * 0.40 - abs(sin(angle)) * height * elapsed
                                    + height * elapsed * elapsed * 0.54
                                let length = Double(5 + index % 4)
                                let width = max(2, abs(sin(angle + elapsed * 7)) * 4.0)
                                let frame = CGRect(x: x, y: y, width: width, height: length)
                                let piece = Path(roundedRect: frame, cornerRadius: 1)
                                context.fill(piece, with: .color(colors[index % colors.count].opacity(fade)))
                            }
                        }
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
