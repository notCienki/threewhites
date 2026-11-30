import SwiftUI
import ThreeWhitesKit

/// The lifter's near side drawn over the video, with each measured angle as an arc and a label at its joint.
enum BodyOverlay {
    private static let bones: [(BodyPart, BodyPart)] = [
        (.head, .shoulder), (.shoulder, .hip), (.hip, .knee), (.knee, .ankle), (.shoulder, .elbow), (.elbow, .wrist)
    ]
    private static let arcRadius: CGFloat = 22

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
        context.stroke(skeleton, with: .color(.black.opacity(0.35)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        context.stroke(skeleton, with: .color(.white.opacity(0.9)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        for part in BodyPart.allCases where part != .head {
            guard let p = point(part) else { continue }
            context.fill(Path(ellipseIn: CGRect(x: p.x - 3.5, y: p.y - 3.5, width: 7, height: 7)), with: .color(.white))
        }

        var labelSlots: [CGRect] = []
        for angle in angles {
            guard let degrees = BodyAngles.angle(angle, in: frame, frameSize: frameSize), let vertex = point(angle.vertex) else { continue }
            if let arc = arc(angle, at: vertex, point: point) {
                context.stroke(arc, with: .color(angle.color), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            }
            let text = context.resolve(Text(AngleFormat.degrees(degrees))
                .font(.system(size: 13, weight: .semibold, design: .default).width(.condensed).monospacedDigit())
                .foregroundStyle(.white))
            let textSize = text.measure(in: size)
            var origin = CGPoint(x: vertex.x - arcRadius - textSize.width - 14, y: vertex.y - textSize.height / 2 - 3)
            if origin.x < 4 { origin.x = vertex.x + arcRadius + 6 }
            var box = CGRect(origin: origin, size: CGSize(width: textSize.width + 16, height: textSize.height + 6))
            while labelSlots.contains(where: { $0.intersects(box) }) { box.origin.y += box.height + 4 }
            labelSlots.append(box)
            context.fill(Path(roundedRect: box, cornerRadius: box.height / 2), with: .color(.black.opacity(0.6)))
            context.fill(Path(ellipseIn: CGRect(x: box.minX + 6, y: box.midY - 2.5, width: 5, height: 5)), with: .color(angle.color))
            context.draw(text, at: CGPoint(x: box.minX + 13 + textSize.width / 2, y: box.midY))
        }
    }

    /// The arc between the two limbs meeting at the joint; for the torso, between upright and the back.
    private static func arc(_ angle: BodyAngle, at vertex: CGPoint, point: (BodyPart) -> CGPoint?) -> Path? {
        let ends: (CGPoint, CGPoint)?
        switch angle {
        case .knee: ends = point(.hip).flatMap { a in point(.ankle).map { (a, $0) } }
        case .hip: ends = point(.shoulder).flatMap { a in point(.knee).map { (a, $0) } }
        case .elbow: ends = point(.shoulder).flatMap { a in point(.wrist).map { (a, $0) } }
        case .torso: ends = point(.shoulder).map { (CGPoint(x: vertex.x, y: vertex.y - 100), $0) }
        }
        guard let (a, b) = ends else { return nil }
        let start = atan2(a.y - vertex.y, a.x - vertex.x)
        var sweep = atan2(b.y - vertex.y, b.x - vertex.x) - start
        if sweep > .pi { sweep -= 2 * .pi }
        if sweep < -.pi { sweep += 2 * .pi }
        let radius = angle == .torso ? arcRadius + 10 : arcRadius
        var path = Path()
        path.addArc(center: vertex, radius: radius, startAngle: .radians(start), endAngle: .radians(start + sweep), clockwise: sweep < 0)
        return path
    }
}
