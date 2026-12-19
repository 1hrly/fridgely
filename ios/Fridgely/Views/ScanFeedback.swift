import SwiftUI

struct ScanFeedback: View {
    enum Stage: Equatable {
        case scanning, missed, matched(Int), unconfirmed

        var tone: KitTone {
            switch self {
            case .scanning: .discovery
            case .missed, .unconfirmed: .danger
            case .matched: .success
            }
        }

        var mascot: ImageResource {
            switch self {
            case .scanning: .fridgeLens
            case .missed, .unconfirmed: .fridgeScanMiss
            case .matched: .fridgeScanMatch
            }
        }

        var title: String {
            switch self {
            case .scanning: "Scanning your photo"
            case .missed: "I can’t see an open fridge"
            case .unconfirmed: "No new groceries found"
            case .matched: "Fridge scanned!"
            }
        }

        var detail: String {
            switch self {
            case .scanning: "Looking for shelves, groceries and dates."
            case .missed: "Open the door and take a well-lit photo with the shelves in view."
            case .unconfirmed: "If anything’s missing, try a clearer photo of the shelves."
            case .matched(0): "I didn’t spot any new groceries to add."
            case .matched(1): "I found one new grocery. Check it before adding it."
            case .matched(let count): "I found \(count) new groceries. Check them before adding them."
            }
        }

        var canReview: Bool {
            if case .matched(let count) = self { return count > 0 }
            return false
        }
    }

    let stage: Stage
    let image: UIImage
    let review: () -> Void
    let retry: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Image(uiImage: image)
                    .resizable().scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: 230)
                    .padding(8)
                    .background(Palette.surface.opacity(0.8), in: RoundedRectangle(cornerRadius: 24))
                    .accessibilityLabel("Selected photo")
                FridgeMark(image: stage.mascot, looping: stage == .scanning)
                    .frame(height: 158)
                    .background(Circle().fill(stage.tone.soft))
                VStack(spacing: 10) {
                    if stage == .scanning {
                        KitLoading(label: stage.title, kind: .generation)
                    } else {
                        Text(stage.title).font(FridgeType.heading).foregroundStyle(stage.tone.text)
                    }
                    Text(stage.detail).font(FridgeType.body).foregroundStyle(Palette.ink)
                }
                .multilineTextAlignment(.center)
                .padding(18).frame(maxWidth: .infinity)
                .background(stage.tone.soft, in: RoundedRectangle(cornerRadius: 22))
                .accessibilityElement(children: .combine)
                .accessibilityFocused($focused)
                .id(stage.title)
                .transition(reduceMotion ? .identity : .opacity)
            }
            .padding(20)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if stage != .scanning {
                VStack(spacing: 8) {
                    if stage.canReview {
                        Button(action: review) {
                            Text("Review groceries").frame(maxWidth: .infinity)
                        }.buttonStyle(KitButtonStyle())
                    }
                    Button(action: retry) {
                        Label("Try another photo", fridgeIcon: .kitCamera).frame(maxWidth: .infinity)
                    }.buttonStyle(KitButtonStyle(variant: stage.canReview ? .ghost : .primary))
                }
                .padding(.horizontal, 20).padding(.vertical, 12).background(.regularMaterial)
            }
        }
        .onChange(of: stage, initial: true) { focused = true }
    }
}
