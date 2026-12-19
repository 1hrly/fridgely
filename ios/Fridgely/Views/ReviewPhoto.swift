import SwiftUI
import UIKit

struct ReviewPhoto: View {
    let image: UIImage
    var edits: [AssistantUpdate.Edit] = []
    var skipped: Set<String> = []
    var toggle: ((String) -> Void)?

    var body: some View {
        let portrait = image.size.height > image.size.width
        RoundedRectangle(cornerRadius: DS.cardRadius)
            .fill(Palette.sky)
            .aspectRatio(portrait ? 3.0 / 4 : 4.0 / 3, contentMode: .fit)
            .overlay {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .accessibilityLabel(edits.isEmpty ? "Your plate" : "Your fridge")
                    // Measure the fitted JPEG, not the card's letterbox or the phone.
                    .overlay {
                        GeometryReader { photo in
                            ForEach(edits.indices, id: \.self) { index in
                                let edit = edits[index]
                                if let box = edit.bounds?.rect(in: photo.size), let toggle {
                                    marker(edit, number: index + 1, box: box, size: photo.size, toggle: toggle)
                                }
                            }
                        }
                    }
            }
            .clipShape(RoundedRectangle(cornerRadius: DS.cardRadius))
    }

    @ViewBuilder
    private func marker(_ edit: AssistantUpdate.Edit, number: Int, box: CGRect,
                        size: CGSize, toggle: @escaping (String) -> Void) -> some View {
        let selected = !skipped.contains(edit.id)
        let tint = selected ? Palette.violetFill : Palette.muted
        RoundedRectangle(cornerRadius: 10)
            .strokeBorder(.white, lineWidth: 3)
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(tint, style: StrokeStyle(lineWidth: 2, dash: selected ? [] : [5, 4]))
            }
            .frame(width: box.width, height: box.height)
            .position(x: box.midX, y: box.midY)
            .allowsHitTesting(false)
        Button { toggle(edit.id) } label: {
            Text("\(number)").font(FridgeType.label.monospacedDigit())
                .foregroundStyle(selected ? .white : Palette.muted)
                .lineLimit(1).minimumScaleFactor(0.6)
                .frame(width: 30, height: 30)
                .background(selected ? tint : .white, in: Circle())
                .overlay { Circle().strokeBorder(.white, lineWidth: 1) }
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(KitPressStyle())
        .accessibilityLabel(edit.after?.food.name ?? "Grocery \(number)")
        .accessibilityIdentifier("scanMarker-\(number)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .position(x: min(max(22, box.minX), max(22, size.width - 22)),
                  y: min(max(22, box.minY), max(22, size.height - 22)))
    }
}
