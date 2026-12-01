import SwiftUI
import ThreeWhitesKit

/// The lifter's near side drawn over the video, with each measured angle as an arc and a label at its joint.
enum BodyOverlay {
    private static let bones: [(BodyPart, BodyPart)] = [
        (.head, .shoulder), (.shoulder, .hip), (.hip, .knee), (.knee, .ankle), (.shoulder, .elbow), (.elbow, .wrist)
    ]
    private static let arcRadius: CGFloat = 22
    private static let torsoArcRadius: CGFloat = 34
    private static let halo = GraphicsContext.Shading.color(.black.opacity(0.35))

    static func draw(_ frame: BodyFrame, angles: [BodyAngle], frameSize: CGSize, in context: inout GraphicsContext, size: CGSize) {
        func point(_ part: BodyPart) -> CGPoint? {
            frame.parts[part].map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
        }
        var skeleton = Path()
        for (from, to) in bones {
            guard let a = point(from), let b = point(to) else { continue }
            skeleton.move(to: a)
            skeleton.addLine(to: b)
        }
        context.stroke(skeleton, with: halo, style: StrokeStyle(lineWidth: 5, lineCap: .round))
        context.stroke(skeleton, with: .color(.white.opacity(0.9)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        for part in BodyPart.allCases where part != .head {
            guard let p = point(part) else { continue }
            context.fill(Path(ellipseIn: CGRect(x: p.x - 3.5, y: p.y - 3.5, width: 7, height: 7)), with: .color(.white))
        }

        let bounds = CGRect(origin: .zero, size: size).insetBy(dx: 4, dy: 4)
        var placed: [CGRect] = []
        for angle in angles {
            guard let degrees = BodyAngles.angle(angle, in: frame, frameSize: frameSize), let vertex = point(angle.vertex),
                  let (a, b) = ends(of: angle, at: vertex, point: point) else { continue }
            let radius = angle == .torso ? torsoArcRadius : arcRadius
            if angle == .torso {
                var upright = Path()
                upright.move(to: vertex)
                upright.addLine(to: CGPoint(x: vertex.x, y: vertex.y - radius - 10))
                context.stroke(upright, with: .color(.white.opacity(0.5)), style: StrokeStyle(lineWidth: 1.5, dash: [2, 3]))
            }
            let arc = arc(from: a, to: b, at: vertex, radius: radius)
            context.stroke(arc, with: halo, style: StrokeStyle(lineWidth: 5, lineCap: .round, dash: angle.dash))
            context.stroke(arc, with: .color(angle.videoColor), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: angle.dash))

            let text = context.resolve(Text("\(angle.title) \(AngleFormat.degrees(degrees))")
                .font(.system(size: 13, weight: .semibold).width(.condensed).monospacedDigit())
                .foregroundStyle(.white))
            let textSize = text.measure(in: size)
            let boxSize = CGSize(width: textSize.width + 26, height: textSize.height + 6)
            // On the line that halves the angle, so the label stays with its joint: outside a joint's angle,
            // but inside the torso's lean, which would otherwise land by the shins.
            let halving = CGPoint(x: unit(a - vertex).x + unit(b - vertex).x, y: unit(a - vertex).y + unit(b - vertex).y)
            let direction = unit(angle == .torso ? halving : CGPoint(x: -halving.x, y: -halving.y))
            let distance = radius + 8 + boxSize.width / 2
            var box = CGRect(x: vertex.x + direction.x * distance - boxSize.width / 2,
                             y: vertex.y + direction.y * distance - boxSize.height / 2,
                             width: boxSize.width, height: boxSize.height)
            let slide = CGPoint(x: -direction.y, y: direction.x)
            while placed.contains(where: { $0.intersects(box) }) {
                box = box.offsetBy(dx: slide.x * (box.height + 4), dy: slide.y * (box.height + 4))
            }
            box.origin.x = min(max(box.minX, bounds.minX), bounds.maxX - box.width)
            box.origin.y = min(max(box.minY, bounds.minY), bounds.maxY - box.height)
            placed.append(box)
            context.fill(Path(roundedRect: box, cornerRadius: box.height / 2), with: .color(.black.opacity(0.6)))
            context.fill(Path(ellipseIn: CGRect(x: box.minX + 8, y: box.midY - 3.5, width: 7, height: 7)), with: .color(angle.videoColor))
            context.draw(text, at: CGPoint(x: box.minX + 19 + textSize.width / 2, y: box.midY))
        }
    }

    /// The two limbs meeting at the joint; for the torso, upright and the back.
    private static func ends(of angle: BodyAngle, at vertex: CGPoint, point: (BodyPart) -> CGPoint?) -> (CGPoint, CGPoint)? {
        switch angle {
        case .knee: point(.hip).flatMap { a in point(.ankle).map { (a, $0) } }
        case .hip: point(.shoulder).flatMap { a in point(.knee).map { (a, $0) } }
        case .elbow: point(.shoulder).flatMap { a in point(.wrist).map { (a, $0) } }
        case .torso: point(.shoulder).map { (CGPoint(x: vertex.x, y: vertex.y - 100), $0) }
        }
    }

    private static func arc(from a: CGPoint, to b: CGPoint, at vertex: CGPoint, radius: CGFloat) -> Path {
        let start = atan2(a.y - vertex.y, a.x - vertex.x)
        var sweep = atan2(b.y - vertex.y, b.x - vertex.x) - start
        if sweep > .pi { sweep -= 2 * .pi }
        if sweep < -.pi { sweep += 2 * .pi }
        var path = Path()
        path.addArc(center: vertex, radius: radius, startAngle: .radians(start), endAngle: .radians(start + sweep), clockwise: sweep < 0)
        return path
    }

    private static func unit(_ p: CGPoint) -> CGPoint {
        let length = hypot(p.x, p.y)
        return length > 0 ? CGPoint(x: p.x / length, y: p.y / length) : CGPoint(x: -1, y: 0)
    }
}

private func - (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x - b.x, y: a.y - b.y) }
