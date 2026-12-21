import SwiftUI

/// Colors for the soft 3D chat bubbles on the welcome screen and the tour.
struct BubbleTone {
    let top: Color   // lit upper face
    let face: Color  // lower face
    let side: Color  // extruded edge and tinted shadow
    let ink: Color

    // Pale faces and soft inks keep the bubbles quieter than the headline.
    static let violet = BubbleTone(top: Color(hex: 0xFCFAFF), face: Color(hex: 0xEFE8FF), side: Color(hex: 0xD6C8F6), ink: Color(hex: 0x8B6CC8))
    static let cherry = BubbleTone(top: Color(hex: 0xFFFAFA), face: Color(hex: 0xFFE8EA), side: Color(hex: 0xF3C3C9), ink: Color(hex: 0xC4545F))
    static let blue = BubbleTone(top: Color(hex: 0xF9FCFF), face: Color(hex: 0xE6F1FF), side: Color(hex: 0xBCD4F3), ink: Color(hex: 0x4F7EBB))
    static let white = BubbleTone(top: .white, face: Color(hex: 0xFDFBF7), side: Color(hex: 0xEDE3D3), ink: Color(hex: 0x5E7A75))
    // Sprig's instructions on tour pages need full-strength text to stay readable.
    static let note = BubbleTone(top: .white, face: Color(hex: 0xFDFBF7), side: Color(hex: 0xEDE3D3), ink: TourType.ink)
}

/// A chat bubble with thickness, a lit face and a glossy highlight. Depth
/// comes from layers, not a perspective transform, which stalled app-window
/// captures on the iPhone.
struct BubbleBody: View {
    let tone: BubbleTone
    let tail: CGFloat
    var trailing = false
    var centered = false
    var maxRadius = CGFloat.infinity
    let depth: CGFloat

    var body: some View {
        let shape = ChatBubbleShape(tail: tail, trailing: trailing, centered: centered, maxRadius: maxRadius)
        GeometryReader { box in
            let height = box.size.height - tail
            // Size the gloss like a one-line bubble so tall ones don't get a band.
            let lip = min(height, min(height * 0.46, maxRadius) * 2.2)
            ZStack(alignment: .topLeading) {
                // A darker copy underneath gives the bubble its thickness.
                shape.fill(tone.side).offset(y: depth)
                shape.fill(LinearGradient(colors: [tone.top, tone.face], startPoint: .top, endPoint: .bottom))
                // Gloss along the upper edge, lit from the top left.
                Capsule()
                    .fill(LinearGradient(colors: [.white.opacity(0.9), .white.opacity(0.1)], startPoint: .top, endPoint: .bottom))
                    .frame(width: box.size.width * 0.4, height: lip * 0.2)
                    .offset(x: lip * 0.42, y: lip * 0.12)
                shape.stroke(LinearGradient(colors: [.white, .white.opacity(0)], startPoint: .top, endPoint: .center), lineWidth: 1)
            }
            .compositingGroup()
            .shadow(color: tone.side.opacity(0.3), radius: depth * 1.5, y: depth * 1.1)
        }
    }
}

/// A rounded bubble with a short tail curling down from a lower corner, or
/// from the middle of the lower edge when it points at Sprig below.
struct ChatBubbleShape: Shape {
    let tail: CGFloat
    let trailing: Bool
    var centered = false
    var maxRadius = CGFloat.infinity

    func path(in rect: CGRect) -> Path {
        let body = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: max(1, rect.height - tail))
        let radius = min(body.height * 0.46, maxRadius)
        let x = centered ? body.midX - radius : body.minX
        var hook = Path()
        hook.move(to: CGPoint(x: x + radius * 0.4, y: body.maxY - radius * 0.6))
        hook.addLine(to: CGPoint(x: x + radius * 1.6, y: body.maxY - 1))
        hook.addQuadCurve(to: CGPoint(x: x + radius * 0.15, y: rect.maxY),
                          control: CGPoint(x: x + radius, y: body.maxY + tail * 0.55))
        hook.addQuadCurve(to: CGPoint(x: x + radius * 0.4, y: body.maxY - radius * 0.6),
                          control: CGPoint(x: x + radius * 0.45, y: body.maxY + tail * 0.1))
        hook.closeSubpath()
        let bubble = Path(roundedRect: body, cornerRadius: radius, style: .continuous).union(hook)
        guard trailing else { return bubble }
        return bubble.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: rect.minX + rect.maxX, ty: 0))
    }
}
