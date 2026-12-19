import SwiftUI
import UIKit
import CoreText

// Trace each Alex Brush outline with a separate pen path in 100-point font coordinates.
struct WelcomeLettering: View {
    let writing: Bool

    var body: some View {
        VStack(spacing: DS.small) {
            line("Eat fresh.", colors: [0x154169, 0x006F80, 0x007963], delay: 0)
            line("Waste less.", colors: [0x822654, 0xC32053, 0xC34017], delay: 1.31)
        }
        .frame(maxWidth: 330)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Eat fresh. Waste less.")
        .accessibilityAddTraits(.isHeader)
    }

    private func line(_ text: String, colors: [UInt32], delay: Double) -> some View {
        let letters = text.compactMap(Self.glyph)
        let width = letters.reduce(CGFloat(12)) { $0 + $1.advance }

        return GeometryReader { proxy in
            let scale = proxy.size.width / width
            LinearGradient(colors: colors.map { Color(hex: $0) },
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay { Image(uiImage: Self.grain).resizable(resizingMode: .tile) }
                .mask {
                    ZStack(alignment: .topLeading) {
                        ForEach(letters.indices, id: \.self) { i in
                            let offset = letters.prefix(i).reduce(CGFloat(4)) { $0 + $1.advance }
                            let transform = CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: offset * scale, ty: 0)
                            letters[i].outline.applying(transform)
                                .fill(.white)
                                .overlay { letters[i].outline.applying(transform).stroke(.white, lineWidth: 0.8 * scale) }
                                .mask {
                                    letters[i].pen.applying(transform)
                                        .trim(from: 0, to: writing ? 1 : 0)
                                        .stroke(style: StrokeStyle(lineWidth: 15 * scale, lineCap: .round, lineJoin: .round))
                                        .animation(.easeInOut(duration: 0.19).delay(delay + Double(i) * 0.122), value: writing)
                                }
                        }
                    }
                }
            let w = proxy.size.width
            let h = proxy.size.height
            if delay == 0 {
                sparkle(16, 0xFFAE16, delay + 0.11).position(x: w * 0.29, y: h * 0.19)
                sparkle(10, 0xB042DB, delay + 0.49).position(x: w * 0.33, y: h * 0.83)
                sparkle(18, 0xFFAC12, delay + 0.91).position(x: w * 0.73, y: h * 0.12)
                sparkle(8, 0x08AF92, delay + 1.03).position(x: w * 0.77, y: 0)
            } else {
                sparkle(12, 0x19A6CF, delay + 0.15).position(x: w * 0.07, y: h * 0.91)
                sparkle(14, 0xFFAA11, delay + 0.57).position(x: w * 0.47, y: h * 0.16)
                sparkle(17, 0xEF4179, delay + 1.22).position(x: w * 0.97, y: h * 0.18)
                sparkle(9, 0xFFA216, delay + 1.31).position(x: w * 0.93, y: h * 0.06)
            }
        }
        .aspectRatio(width / 94, contentMode: .fit)
    }

    private func sparkle(_ size: CGFloat, _ tint: UInt32, _ delay: Double) -> some View {
        Path { path in
            let r = size / 2
            let center = CGPoint(x: r, y: r)
            path.move(to: CGPoint(x: r, y: 0))
            for point in [CGPoint(x: size, y: r), CGPoint(x: r, y: size),
                          CGPoint(x: 0, y: r), CGPoint(x: r, y: 0)] {
                path.addQuadCurve(to: point, control: center)
            }
        }
        .fill(Color(hex: tint))
        .frame(width: size, height: size)
        .scaleEffect(writing ? 1 : 0)
        .rotationEffect(.degrees(writing ? 0 : -65))
        .opacity(writing ? 0.9 : 0)
        .animation(.spring(duration: 0.48, bounce: 0.5).delay(delay), value: writing)
    }

    // Bake translucent flecks once so the texture stays fixed as the pen moves.
    private static let grain: UIImage = {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        return UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64), format: format).image { renderer in
            let context = renderer.cgContext
            var seed: UInt32 = 391
            for y in 0..<128 {
                for x in 0..<128 {
                    seed = seed &* 1664525 &+ 1013904223
                    let value = CGFloat(seed >> 24) / 255
                    context.setFillColor(gray: value > 0.5 ? 1 : 0, alpha: abs(value - 0.5) * 0.54)
                    context.fill(CGRect(x: CGFloat(x) / 2, y: CGFloat(y) / 2, width: 0.5, height: 0.5))
                }
            }
        }
    }()

    private static let brush = CTFontCreateWithName("AlexBrush-Regular" as CFString, 100, nil)

    private static func glyph(_ letter: Character) -> (advance: CGFloat, outline: Path, pen: Path)? {
        var code = String(letter).utf16.first!
        var id: CGGlyph = 0
        guard CTFontGetGlyphsForCharacters(brush, &code, &id, 1) else { return nil }
        let advance = CTFontGetAdvancesForGlyphs(brush, .horizontal, &id, nil, 1)
        var flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: 70)
        let outline = CTFontCreatePathForGlyph(brush, id, &flip).map { Path($0) } ?? Path()
        var pen = Path()
        func stroke(_ points: (CGFloat, CGFloat)...) {
            for (i, point) in points.enumerated() {
                let p = CGPoint(x: point.0, y: point.1)
                if i == 0 { pen.move(to: p) } else { pen.addLine(to: p) }
            }
        }
        switch letter {
        case "E":
            stroke((67, 17), (75, 14), (75, 6), (63, 3), (42, 9), (33, 22), (39, 33), (54, 35),
                   (59, 31), (50, 28), (30, 33), (9, 47), (3, 64), (12, 74), (35, 76), (55, 69),
                   (65, 55), (63, 44), (55, 42), (41, 48), (34, 59), (39, 65))
        case "W":
            stroke((31, 46), (18, 55), (5, 53), (6, 40), (20, 24), (43, 10), (60, 9), (59, 20),
                   (22, 80), (56, 42), (84, 21), (67, 50), (62, 68), (68, 76), (88, 71),
                   (106, 55), (116, 34), (117, 19), (111, 13), (124, 16))
        case "a":
            stroke((33, 41), (26, 37), (10, 47), (1, 63), (6, 70), (17, 64), (35, 42))
            stroke((35, 42), (24, 61), (26, 69), (35, 66), (47, 51))
        case "t":
            stroke((22, 30), (5, 54), (1, 66), (8, 70), (23, 64), (34, 53))
            stroke((4, 40), (40, 38))
        case "f":
            stroke((39, 22), (33, 19), (25, 25), (4, 68), (-9, 87), (-20, 90), (-24, 82))
            stroke((5, 40), (38, 38))
        case "r": stroke((0, 58), (13, 42), (19, 31), (16, 40), (21, 44), (28, 41), (15, 60), (17, 69), (28, 68), (43, 54))
        case "e": stroke((1, 56), (14, 54), (25, 44), (23, 39), (14, 42), (0, 58), (-1, 67), (9, 70), (31, 51))
        case "s": stroke((-2, 59), (29, 31), (21, 57), (17, 66), (7, 69), (2, 59), (9, 66), (29, 64), (41, 53))
        case "h": stroke((27, 21), (-4, 69), (8, 54), (31, 40), (20, 61), (22, 69), (30, 67), (41, 55))
        case "l": stroke((28, 22), (4, 54), (2, 67), (10, 69), (27, 55))
        case ".": stroke((12, 66), (13, 69))
        default: break
        }
        return (CGFloat(advance), outline, pen)
    }
}
