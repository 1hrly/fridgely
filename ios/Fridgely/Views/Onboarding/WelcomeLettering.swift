import SwiftUI
import UIKit
import CoreText

// Trace each Satisfy outline with a separate pen path in 100-point font coordinates.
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
                            let offset = letters.prefix(i).reduce(CGFloat(7)) { $0 + $1.advance }
                            let transform = CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: offset * scale, ty: 0)
                            letters[i].outline.applying(transform)
                                .fill(.white)
                                .mask {
                                    letters[i].pen.applying(transform)
                                        .trim(from: 0, to: writing ? 1 : 0)
                                        .stroke(style: StrokeStyle(lineWidth: 17 * scale, lineCap: .round, lineJoin: .round))
                                        .animation(.easeInOut(duration: 0.19).delay(delay + Double(i) * 0.122), value: writing)
                                }
                        }
                    }
                }
            let w = proxy.size.width
            let h = proxy.size.height
            if delay == 0 {
                sparkle(16, 0xFFAE16, delay + 0.11).position(x: w * 0.21, y: h * 0.12)
                sparkle(10, 0xB042DB, delay + 0.49).position(x: w * 0.28, y: h * 0.78)
                sparkle(18, 0xFFAC12, delay + 0.91).position(x: w * 0.73, y: h * 0.12)
                sparkle(8, 0x08AF92, delay + 1.03).position(x: w * 0.77, y: 0)
            } else {
                sparkle(12, 0x19A6CF, delay + 0.15).position(x: w * 0.21, y: h * 0.9)
                sparkle(14, 0xFFAA11, delay + 0.57).position(x: w * 0.36, y: h * 0.14)
                sparkle(17, 0xEF4179, delay + 1.22).position(x: w * 0.97, y: h * 0.18)
                sparkle(9, 0xFFA216, delay + 1.31).position(x: w * 0.93, y: h * 0.06)
            }
        }
        .aspectRatio(width / (delay == 0 ? 128 : 100), contentMode: .fit)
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

    private static let brush = CTFontCreateWithName("Satisfy-Regular" as CFString, 100, nil)

    private static func glyph(_ letter: Character) -> (advance: CGFloat, outline: Path, pen: Path)? {
        var code = String(letter).utf16.first!
        var id: CGGlyph = 0
        guard CTFontGetGlyphsForCharacters(brush, &code, &id, 1) else { return nil }
        let advance = CTFontGetAdvancesForGlyphs(brush, .horizontal, &id, nil, 1)
        var flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: 77)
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
            stroke((38, 30), (47, 23), (49, 11), (43, 5), (31, 6), (18, 15), (12, 31),
                   (16, 43), (29, 51), (33, 49), (19, 49), (5, 58), (1, 73), (5, 87),
                   (17, 93), (31, 89), (44, 68))
        case "W":
            stroke((24, 6), (12, 38), (6, 68), (9, 88), (16, 93), (27, 80), (41, 45),
                   (49, 10), (42, 27), (38, 67), (41, 87), (48, 92), (60, 79), (73, 46), (76, 21), (74, 3))
        case "a":
            stroke((24, 46), (25, 39), (18, 40), (7, 52), (2, 72), (8, 76), (21, 67), (29, 47))
            stroke((29, 47), (24, 70), (29, 76), (38, 72), (50, 55))
        case "t":
            stroke((20, 8), (6, 57), (8, 72), (15, 77), (28, 68), (37, 53))
            stroke((-6, 25), (16, 24), (41, 26))
        case "f":
            stroke((18, 7), (17, 21), (2, 74), (-6, 115), (-3, 121), (10, 115), (20, 99),
                   (20, 85), (11, 72), (4, 62), (10, 55), (26, 50), (42, 49))
        case "r": stroke((-6, 76), (14, 39), (15, 34), (10, 42), (15, 48), (23, 47), (26, 53), (17, 72), (24, 78), (36, 70), (47, 55))
        case "e": stroke((4, 62), (19, 53), (25, 43), (21, 39), (10, 45), (2, 63), (8, 76), (19, 76), (31, 68), (43, 55))
        case "s": stroke((2, 60), (18, 34), (13, 40), (24, 65), (21, 73), (12, 78), (5, 69))
        case "h": stroke((18, 8), (14, 28), (3, 75), (9, 52), (22, 41), (31, 42), (31, 52), (26, 70), (29, 76), (38, 72), (52, 57))
        case "l": stroke((18, 8), (17, 19), (2, 76))
        case ".": stroke((1, 75), (8, 73))
        default: break
        }
        return (CGFloat(advance), outline, pen)
    }
}
