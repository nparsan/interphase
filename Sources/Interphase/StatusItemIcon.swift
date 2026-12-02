import AppKit

enum StatusItemIcon {
    static func image(progress: Double) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let travel = CGFloat(min(max(progress, 0), 1).squareRoot())
        let separation = 5.15 * travel
        // The paired arms face out on the alignment plate and trail behind once pulled apart.
        let bend = -1.35 + 3.85 * travel
        let image = NSImage(size: size, flipped: true) { _ in
            NSColor.black.setStroke()

            let chromosomes: [(x: CGFloat, y: CGFloat, upper: CGFloat, lower: CGFloat, width: CGFloat)] = [
                (8.82, 3.7, 1.68, 1.42, 1.10),
                (9.18, 8.98, 1.58, 1.70, 1.22),
                (8.94, 14.35, 1.53, 1.35, 1.10)
            ]
            for chromosome in chromosomes {
                let pair = NSBezierPath()
                pair.lineWidth = chromosome.width
                pair.lineCapStyle = .round
                pair.lineJoinStyle = .round
                for pole in [CGFloat(-1), 1] {
                    let direction = -pole
                    let x = chromosome.x + pole * separation
                    let y = chromosome.y
                    let top = x + direction * (bend + 0.18)
                    let bottom = x + direction * (bend * 0.82 - 0.22)
                    let shoulder = x - direction * 0.23

                    pair.move(to: NSPoint(x: top, y: y - chromosome.upper))
                    pair.curve(
                        to: NSPoint(x: x, y: y),
                        controlPoint1: NSPoint(x: top + direction * 0.08, y: y - chromosome.upper * 0.70),
                        controlPoint2: NSPoint(x: shoulder, y: y - 0.57)
                    )
                    pair.curve(
                        to: NSPoint(x: bottom, y: y + chromosome.lower),
                        controlPoint1: NSPoint(x: shoulder, y: y + 0.58),
                        controlPoint2: NSPoint(x: bottom - direction * 0.19, y: y + chromosome.lower * 0.72)
                    )
                }
                pair.stroke()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
