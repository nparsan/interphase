import SwiftUI

struct GlassClockFace: View {
    let time: String
    let dark: Bool
    let highContrast: Bool

    // Beveled segment outlines on a 50 × 92 grid.
    private static let segments: [[CGPoint]] = [
        [CGPoint(x: 12, y: 2), CGPoint(x: 39, y: 2), CGPoint(x: 44, y: 6),
         CGPoint(x: 38, y: 11), CGPoint(x: 13, y: 11), CGPoint(x: 7, y: 6)],
        [CGPoint(x: 47, y: 10), CGPoint(x: 50, y: 14), CGPoint(x: 50, y: 38),
         CGPoint(x: 46, y: 43), CGPoint(x: 41, y: 38), CGPoint(x: 41, y: 16)],
        [CGPoint(x: 46, y: 49), CGPoint(x: 50, y: 54), CGPoint(x: 50, y: 77),
         CGPoint(x: 47, y: 82), CGPoint(x: 41, y: 76), CGPoint(x: 41, y: 55)],
        [CGPoint(x: 13, y: 80), CGPoint(x: 38, y: 80), CGPoint(x: 44, y: 85),
         CGPoint(x: 39, y: 90), CGPoint(x: 12, y: 90), CGPoint(x: 7, y: 85)],
        [CGPoint(x: 5, y: 49), CGPoint(x: 10, y: 55), CGPoint(x: 10, y: 76),
         CGPoint(x: 4, y: 82), CGPoint(x: 1, y: 77), CGPoint(x: 1, y: 54)],
        [CGPoint(x: 4, y: 10), CGPoint(x: 10, y: 16), CGPoint(x: 10, y: 38),
         CGPoint(x: 5, y: 43), CGPoint(x: 1, y: 38), CGPoint(x: 1, y: 14)],
        [CGPoint(x: 12, y: 41), CGPoint(x: 38, y: 41), CGPoint(x: 43, y: 46),
         CGPoint(x: 38, y: 51), CGPoint(x: 12, y: 51), CGPoint(x: 7, y: 46)]
    ]
    private static let activeSegments: [[Int]] = [
        [0, 1, 2, 3, 4, 5], [1, 2], [0, 1, 3, 4, 6], [0, 1, 2, 3, 6],
        [1, 2, 5, 6], [0, 2, 3, 5, 6], [0, 2, 3, 4, 5, 6], [0, 1, 2],
        [0, 1, 2, 3, 4, 5, 6], [0, 1, 2, 3, 5, 6]
    ]

    var body: some View {
        Canvas { context, size in
            let tally: CGFloat = time.reduce(0) { $0 + ($1 == ":" ? 21 : 56) }
            let scale = min(size.width / max(1, tally - 6), size.height / 92)
            var pen = (size.width - (tally - 6) * scale) / 2
            let top = (size.height - 92 * scale) / 2
            let palette = activeColors

            for character in time {
                if character == ":" {
                    for y in [34.0, 59.0] {
                        let dot = CGRect(
                            x: pen + 3 * scale, y: top + (y - 4) * scale,
                            width: 8 * scale, height: 8 * scale
                        )
                        context.fill(Path(ellipseIn: dot), with: .color(palette[1]))
                    }
                    pen += 21 * scale
                } else if let digit = character.wholeNumberValue, (0...9).contains(digit) {
                    for index in Self.activeSegments[digit] {
                        let outline = Self.segments[index]
                        let points = outline.map {
                            CGPoint(x: pen + $0.x * scale, y: top + $0.y * scale)
                        }
                        let path = Path { shape in
                            shape.addLines(points)
                            shape.closeSubpath()
                        }
                        context.fill(path, with: .linearGradient(
                            Gradient(colors: palette),
                            startPoint: CGPoint(x: path.boundingRect.minX, y: path.boundingRect.minY),
                            endPoint: CGPoint(x: path.boundingRect.maxX, y: path.boundingRect.maxY)
                        ))
                        context.stroke(path, with: .color(palette[0].opacity(0.44)), lineWidth: 0.6)
                    }
                    pen += 56 * scale
                }
            }
        }
        .accessibilityHidden(true)
    }

    private var activeColors: [Color] {
        if highContrast { return dark ? [.white, .white, .white] : [.black, .black, .black] }
        return dark ? [Color(white: 0.99), Color(white: 0.89), Color(white: 0.70)]
            : [Color(white: 0.34), Color(white: 0.15), Color(white: 0.08)]
    }
}
