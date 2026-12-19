import SwiftUI

struct FridgeMark: View {
    private let ink = Color(hex: 0x064C40)
    private let mint = Color(hex: 0xCEFFE9)

    var body: some View {
        ZStack {
            HStack(spacing: 1) {
                Image(systemName: "leaf.fill").scaleEffect(x: -1, y: 1)
                Image(systemName: "leaf.fill").font(.title2)
            }
            .font(.body)
            .foregroundStyle(Color(hex: 0xE1FF88))
            .offset(y: -37)

            VStack(spacing: 3) {
                UnevenRoundedRectangle(topLeadingRadius: 13, bottomLeadingRadius: 3, bottomTrailingRadius: 3, topTrailingRadius: 13)
                    .fill(.linearGradient(colors: [.white, mint], startPoint: .top, endPoint: .bottom))
                    .frame(height: 29)
                    .overlay {
                        HStack(spacing: 5) {
                            Capsule().frame(width: 4, height: 8)
                            Circle().trim(from: 0.08, to: 0.42)
                                .stroke(style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                                .frame(width: 11, height: 11)
                            Capsule().frame(width: 4, height: 8)
                        }
                        .foregroundStyle(ink)
                    }
                UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 13, bottomTrailingRadius: 13, topTrailingRadius: 3)
                    .fill(.linearGradient(colors: [.white, mint], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(height: 41)
                    .overlay(alignment: .topLeading) {
                        Capsule().fill(ink).frame(width: 4, height: 16).padding(7)
                    }
            }
            .frame(width: 62)
            .background(ink, in: RoundedRectangle(cornerRadius: 13))
            .shadow(color: ink, radius: 0, y: 4)
            .offset(y: 7)

            Group {
                Image(systemName: "sparkle").font(.body).offset(x: 37, y: -22)
                Image(systemName: "sparkle").font(.caption).offset(x: -38, y: 13)
            }
            .foregroundStyle(Color(hex: 0xFFEE97))
        }
        .frame(width: 88, height: 100)
        .dynamicTypeSize(.medium)
        .accessibilityHidden(true)
    }
}
