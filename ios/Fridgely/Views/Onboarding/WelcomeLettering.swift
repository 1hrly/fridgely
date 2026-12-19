import SwiftUI
import UIKit
import CoreText

// Trace each Caveat Brush outline with a separate pen path in 100-point font coordinates.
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
                                .mask {
                                    letters[i].pen.applying(transform)
                                        .trim(from: 0, to: writing ? 1 : 0)
                                        .stroke(style: StrokeStyle(lineWidth: 26 * scale, lineCap: .round, lineJoin: .round))
                                        .animation(.easeInOut(duration: 0.19).delay(delay + Double(i) * 0.122), value: writing)
                                }
                        }
                    }
                }
            let w = proxy.size.width
            let h = proxy.size.height
            if delay == 0 {
                sparkle(16, 0xFFAE16, delay + 0.11).position(x: w * 0.21, y: h * 0.10)
                sparkle(10, 0xB042DB, delay + 0.49).position(x: w * 0.375, y: h * 0.79)
                sparkle(18, 0xFFAC12, delay + 0.91).position(x: w * 0.73, y: h * 0.12)
                sparkle(8, 0x08AF92, delay + 1.03).position(x: w * 0.77, y: 0)
            } else {
                sparkle(12, 0x19A6CF, delay + 0.15).position(x: w * 0.07, y: h * 0.91)
                sparkle(14, 0xFFAA11, delay + 0.57).position(x: w * 0.52, y: h * 0.08)
                sparkle(17, 0xEF4179, delay + 1.22).position(x: w * 0.97, y: h * 0.18)
                sparkle(9, 0xFFA216, delay + 1.31).position(x: w * 0.93, y: h * 0.06)
            }
        }
        .aspectRatio(width / 84, contentMode: .fit)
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

    private static let brush = CTFontCreateWithName("CaveatBrush-Regular" as CFString, 100, nil)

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
            stroke((36, 12), (16, 13), (9, 45), (11, 67), (36, 66))
            stroke((9, 42), (33, 38))
        case "W": stroke((16, 8), (10, 39), (16, 68), (27, 49), (36, 9), (38, 49), (46, 65), (56, 40), (57, 8))
        case "a":
            stroke((28, 38), (16, 33), (8, 51), (12, 65), (24, 60), (29, 39))
            stroke((29, 39), (34, 67))
        case "t":
            stroke((21, 7), (14, 43), (17, 71))
            stroke((3, 29), (38, 26))
        case "f":
            stroke((36, 12), (24, 7), (16, 17), (12, 44), (13, 74))
            stroke((0, 31), (32, 30))
        case "r": stroke((11, 29), (14, 72), (12, 45), (21, 36), (33, 35))
        case "e": stroke((7, 52), (29, 42), (26, 32), (15, 35), (8, 54), (16, 68), (32, 62))
        case "s": stroke((26, 41), (19, 33), (10, 40), (24, 59), (20, 68), (5, 61))
        case "h": stroke((13, 6), (10, 69), (17, 45), (30, 34), (31, 72))
        case "l": stroke((12, 4), (9, 46), (14, 73))
        case ".": stroke((9, 60), (9, 68))
        default: break
        }
        return (CGFloat(advance), outline, pen)
    }
}
