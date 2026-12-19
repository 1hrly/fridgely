import SwiftUI
import UIKit

// Original single-line lettering. Each glyph follows the pen, including the crossbars.
struct WelcomeLettering: View {
    let writing: Bool

    var body: some View {
        VStack(spacing: DS.small) {
            line("Eat fresh.", colors: [0xC82689, 0x7934DB, 0x3451DE, 0x00859D, 0x008258], delay: 0)
            line("Waste less.", colors: [0x006EA9, 0x4651E3, 0x9231CD, 0xD51E79, 0xD9441B], delay: 0.68)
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
                            letters[i].path
                                .applying(CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: offset * scale, ty: 0))
                                .trim(from: 0, to: writing ? 1 : 0)
                                .stroke(style: StrokeStyle(lineWidth: 5.9 * scale, lineCap: .round, lineJoin: .round))
                                .animation(.linear(duration: 0.105).delay(delay + Double(i) * 0.068), value: writing)
                        }
                    }
                }
            let w = proxy.size.width
            let h = proxy.size.height
            if delay == 0 {
                sparkle(16, 0xFFAE16, delay + 0.06).position(x: w * 0.16, y: h * 0.14)
                sparkle(10, 0xB042DB, delay + 0.26).position(x: w * 0.36, y: h * 0.82)
                sparkle(18, 0xFFAC12, delay + 0.48).position(x: w * 0.73, y: h * 0.12)
                sparkle(8, 0x08AF92, delay + 0.54).position(x: w * 0.77, y: 0)
            } else {
                sparkle(12, 0x19A6CF, delay + 0.08).position(x: w * 0.07, y: h * 0.91)
                sparkle(14, 0xFFAA11, delay + 0.30).position(x: w * 0.48, y: h * 0.08)
                sparkle(17, 0xEF4179, delay + 0.64).position(x: w * 0.97, y: h * 0.18)
                sparkle(9, 0xFFA216, delay + 0.69).position(x: w * 0.93, y: h * 0.06)
            }
        }
        .aspectRatio(width / 65, contentMode: .fit)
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

    private static func glyph(_ letter: Character) -> (advance: CGFloat, path: Path)? {
        var path = Path()
        func move(_ x: CGFloat, _ y: CGFloat) { path.move(to: CGPoint(x: x, y: y)) }
        func curve(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat, _ x: CGFloat, _ y: CGFloat) {
            path.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: a, y: b), control2: CGPoint(x: c, y: d))
        }
        let advance: CGFloat
        switch letter {
        case "E":
            advance = 36
            move(33, 15); curve(36, -1, 2, 9, 11, 23); curve(14, 28, 20, 26, 22, 25)
            curve(-9, 26, -3, 63, 35, 39)
        case "W":
            advance = 50
            move(5, 11); curve(0, 55, 8, 61, 25, 17)
            curve(19, 71, 44, 41, 51, 7)
        case "a":
            advance = 28
            move(20, 28); curve(11, 15, -6, 43, 5, 47); curve(11, 50, 19, 34, 22, 25)
            curve(17, 42, 17, 55, 30, 38)
        case "t":
            advance = 21
            move(17, 11); curve(13, 19, -4, 66, 23, 38)
            move(2, 24); curve(8, 23, 16, 22, 25, 22)
        case "f":
            advance = 22
            move(0, 37); curve(45, 14, 21, -14, 11, 29)
            curve(9, 40, 0, 65, 7, 60); curve(14, 55, 17, 43, 11, 37)
            curve(14, 40, 20, 40, 23, 36)
        case "r":
            advance = 22
            move(0, 37); curve(7, 31, 12, 19, 7, 23); curve(2, 29, 14, 30, 18, 28)
            curve(12, 41, 10, 56, 25, 37)
        case "e":
            advance = 24
            move(0, 39); curve(28, 34, 19, 14, 7, 27)
            curve(-4, 39, 4, 60, 26, 37)
        case "s":
            advance = 21
            move(0, 39); curve(9, 29, 15, 19, 15, 24)
            curve(8, 33, 27, 44, 10, 48); curve(3, 49, 1, 43, 8, 45)
            curve(13, 47, 19, 43, 23, 38)
        case "h":
            advance = 28
            move(0, 38); curve(32, 11, 15, -12, 7, 24)
            curve(5, 33, 4, 41, 2, 47); curve(15, 18, 27, 20, 20, 38)
            curve(17, 47, 21, 52, 29, 40)
        case "l":
            advance = 17
            move(0, 39); curve(30, 7, 13, -7, 6, 22)
            curve(0, 45, 5, 57, 19, 38)
        case ".":
            advance = 13
            move(7, 45); curve(7, 45, 7, 46, 7, 47)
        case " ": advance = 18
        default: return nil
        }
        return (advance, path)
    }
}
