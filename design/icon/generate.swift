// Generates the app icon layers (SVG, engraving converted to outlines), the Icon Composer assets
// and a flattened SVG used for previews.
// Usage: swift design/icon/generate.swift <output-directory>
import AppKit
import CoreText

let canvas: CGFloat = 1024
let unit = canvas / 100
let plateCenter = CGPoint(x: 58 * unit, y: 60 * unit)

struct Layer {
    let name: String
    let svgBody: String
}

func circle(_ r: CGFloat, fill: String, stroke: String? = nil, strokeWidth: CGFloat = 0) -> String {
    let strokeAttributes = stroke.map { " stroke=\"\($0)\" stroke-width=\"\(String(format: "%.1f", strokeWidth))\"" } ?? ""
    return "<circle cx=\"\(plateCenter.x)\" cy=\"\(plateCenter.y)\" r=\"\(r * unit)\" fill=\"\(fill)\"\(strokeAttributes)/>"
}

func svg(_ body: String, defs: String = "") -> String {
    """
    <svg xmlns="http://www.w3.org/2000/svg" width="\(Int(canvas))" height="\(Int(canvas))" viewBox="0 0 \(Int(canvas)) \(Int(canvas))">
    <defs>\(defs)</defs>
    \(body)
    </svg>
    """
}

struct GlyphRun {
    let font: CTFont
    let glyphs: [CGGlyph]
    let widths: [CGFloat]
    var width: CGFloat { widths.reduce(0, +) }

    init(_ text: String, font: CTFont, tracking: CGFloat) {
        let characters = Array(text.utf16)
        var glyphs = [CGGlyph](repeating: 0, count: characters.count)
        CTFontGetGlyphsForCharacters(font, characters, &glyphs, characters.count)
        var advances = [CGSize](repeating: .zero, count: glyphs.count)
        CTFontGetAdvancesForGlyphs(font, .horizontal, glyphs, &advances, glyphs.count)
        self.font = font
        self.glyphs = glyphs
        self.widths = advances.map { $0.width + tracking }
    }
}

func point(onArcAt angle: CGFloat, radius: CGFloat) -> CGPoint {
    CGPoint(x: plateCenter.x + cos(angle) * radius, y: plateCenter.y + sin(angle) * radius)
}

/// Lays `run` clockwise along the arc starting at `startOffset` (arc length from the text center).
func outline(_ run: GlyphRun, radius: CGFloat, centerAngle: CGFloat, startOffset: CGFloat, tracking: CGFloat) -> String {
    let capHeight = CTFontGetCapHeight(run.font)
    var offset = startOffset
    var commands = ""
    for (glyph, width) in zip(run.glyphs, run.widths) {
        let angle = centerAngle + (offset + width / 2) / radius
        offset += width
        guard let glyphPath = CTFontCreatePathForGlyph(run.font, glyph, nil) else { continue }
        let origin = point(onArcAt: angle, radius: radius)
        var transform = CGAffineTransform(translationX: origin.x, y: origin.y)
            .rotated(by: angle + .pi / 2)
            .scaledBy(x: 1, y: -1)
            .translatedBy(x: -(width - tracking) / 2, y: -capHeight / 2)
        if let placed = glyphPath.copy(using: &transform) {
            commands += svgPathData(placed)
        }
    }
    return commands
}

func svgPathData(_ path: CGPath) -> String {
    var data = ""
    path.applyWithBlock { element in
        let p = element.pointee.points
        func f(_ point: CGPoint) -> String { String(format: "%.2f %.2f", point.x, point.y) }
        switch element.pointee.type {
        case .moveToPoint: data += "M\(f(p[0]))"
        case .addLineToPoint: data += "L\(f(p[0]))"
        case .addQuadCurveToPoint: data += "Q\(f(p[0])) \(f(p[1]))"
        case .addCurveToPoint: data += "C\(f(p[0])) \(f(p[1])) \(f(p[2]))"
        case .closeSubpath: data += "Z"
        @unknown default: break
        }
    }
    return data
}

let engravingColor = "#B3A995"
let engravingRadius = 40 * unit
let engravingCenter = -CGFloat.pi * 0.64
let engravingTracking = 1.6 * unit
let engravingFont = NSFont.systemFont(ofSize: 6.2 * unit, weight: .bold) as CTFont
let dotRadius = 1.15 * unit
let dotSpacing = 3.0 * unit
let dotsGap = dotSpacing * 2 + dotRadius * 2 + engravingTracking * 2
let three = GlyphRun("THREE", font: engravingFont, tracking: engravingTracking)
let whites = GlyphRun("WHITES", font: engravingFont, tracking: engravingTracking)
let engravingStart = -(three.width + dotsGap + whites.width) / 2
let words = outline(three, radius: engravingRadius, centerAngle: engravingCenter, startOffset: engravingStart, tracking: engravingTracking)
    + outline(whites, radius: engravingRadius, centerAngle: engravingCenter,
              startOffset: engravingStart + three.width + dotsGap, tracking: engravingTracking)
let dotsCenter = engravingStart + three.width + dotsGap / 2
let dots = (-1...1).map { index -> String in
    let angle = engravingCenter + (dotsCenter + CGFloat(index) * dotSpacing) / engravingRadius
    let center = point(onArcAt: angle, radius: engravingRadius)
    return "<circle cx=\"\(center.x)\" cy=\"\(center.y)\" r=\"\(dotRadius)\" fill=\"\(engravingColor)\"/>"
}.joined()

let layers = [
    Layer(name: "background", svgBody: svg(
        "<rect width=\"\(canvas)\" height=\"\(canvas)\" fill=\"url(#ink)\"/>",
        defs: "<linearGradient id=\"ink\" x1=\"0\" y1=\"0\" x2=\"0\" y2=\"1\"><stop offset=\"0\" stop-color=\"#28241D\"/><stop offset=\"1\" stop-color=\"#110F0B\"/></linearGradient>")),
    Layer(name: "plate", svgBody: svg(
        circle(52, fill: "url(#face)") + circle(46, fill: "none", stroke: "#DDD5C7", strokeWidth: 0.9 * unit)
            + circle(33, fill: "none", stroke: "#E2DBCE", strokeWidth: 0.7 * unit),
        defs: "<radialGradient id=\"face\" cx=\"40%\" cy=\"30%\" r=\"80%\"><stop offset=\"0\" stop-color=\"#FFFFFF\"/><stop offset=\"1\" stop-color=\"#E7E1D6\"/></radialGradient>")),
    Layer(name: "engraving", svgBody: svg("<path d=\"\(words)\" fill=\"\(engravingColor)\"/>" + dots)),
    Layer(name: "hub", svgBody: svg(
        circle(15, fill: "url(#steel)") + circle(7, fill: "#110F0B"),
        defs: "<linearGradient id=\"steel\" x1=\"0\" y1=\"0\" x2=\"1\" y2=\"1\"><stop offset=\"0\" stop-color=\"#F0EEEA\"/><stop offset=\".5\" stop-color=\"#A6A299\"/><stop offset=\"1\" stop-color=\"#85817A\"/></linearGradient>"))
]

let output = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "design/icon")
let layerDirectory = output.appendingPathComponent("layers")
try FileManager.default.createDirectory(at: layerDirectory, withIntermediateDirectories: true)
let iconAssets = output.appendingPathComponent("ThreeWhites.icon/Assets")
try FileManager.default.createDirectory(at: iconAssets, withIntermediateDirectories: true)
for layer in layers {
    try layer.svgBody.write(to: layerDirectory.appendingPathComponent("\(layer.name).svg"), atomically: true, encoding: .utf8)
    if layer.name != "background" {
        try layer.svgBody.write(to: iconAssets.appendingPathComponent("\(layer.name).svg"), atomically: true, encoding: .utf8)
    }
}
let flattened = svg(layers.map { layer in
    layer.svgBody
        .replacingOccurrences(of: "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"1024\" height=\"1024\" viewBox=\"0 0 1024 1024\">", with: "<g>")
        .replacingOccurrences(of: "</svg>", with: "</g>")
}.joined())
try flattened.write(to: output.appendingPathComponent("icon-flat.svg"), atomically: true, encoding: .utf8)
print("written to \(output.path)")
