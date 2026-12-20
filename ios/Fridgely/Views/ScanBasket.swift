import SwiftUI

// Only the illustrations move. A scan stays a proposal until the user applies it.
struct ScanBasket: View {
    let image: UIImage
    let edits: [AssistantUpdate.Edit]
    var stocked: [String] = []
    let review: () -> Void
    @State private var start = Date.now
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    private var spacing: Double { min(0.18, 1.25 / Double(max(1, edits.count - 1))) }
    private var duration: Double { 1.21 + spacing * Double(max(0, edits.count - 1)) }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                GeometryReader { proxy in
                    let width = proxy.size.width
                    let ratio = image.size.width / max(image.size.height, 1)
                    let photo = CGSize(width: min(width, 224 * ratio), height: min(224, width / ratio))
                    let icons = edits.map { GroceryIcon.image(for: $0.after?.food.name ?? "", category: $0.after?.food.category) }
                    ZStack(alignment: .top) {
                        Image(uiImage: image).resizable().scaledToFit()
                            .frame(width: photo.width, height: photo.height)
                            .clipShape(RoundedRectangle(cornerRadius: 22))
                            .shadow(color: Palette.midnight.opacity(0.12), radius: 8, y: 4)
                            .position(x: width / 2, y: 112)
                        TimelineView(.animation) { frame in
                            let time = max(0, frame.date.timeIntervalSince(start) - 0.12)
                            let impact = time - 0.70
                            let last = min(edits.count - 1, max(0, Int(impact / spacing)))
                            let age = max(0, impact - Double(last) * spacing)
                            let bounce = sin(min(1, age / 0.27) * .pi) * exp(-age * 4)
                            ZStack {
                                Ellipse().fill(Palette.midnight.opacity(0.09)).frame(width: 152, height: 13)
                                    .position(x: width / 2, y: 404)
                                RoundedRectangle(cornerRadius: 31)
                                    .stroke(Palette.honey, lineWidth: 10)
                                    .frame(width: 108, height: 87)
                                    .position(x: width / 2, y: 337 + bounce * 6)
                                ForEach(edits.indices, id: \.self) { i in
                                    let t = (time - Double(i) * spacing) / 0.76
                                    if t > 0 && (t < 1 || i >= last - 3) {
                                        flight(icons[i], index: i, width: width, photo: photo, progress: min(1, t))
                                    }
                                }
                                basketFront
                                    .scaleEffect(x: 1 + bounce * 0.04, y: 1 - bounce * 0.1, anchor: .bottom)
                                    .position(x: width / 2, y: 372)
                                ForEach(0..<4, id: \.self) { i in
                                    let side: Double = i.isMultiple(of: 2) ? 1 : -1
                                    Image(systemName: "sparkle").font(.system(size: i < 2 ? 21 : 12))
                                        .foregroundStyle(i < 2 ? Palette.honey : Palette.violetFill)
                                        .scaleEffect(bounce * 1.5)
                                        .position(x: width / 2 + side * (i < 2 ? 101 : 86),
                                                  y: (i < 2 ? 321 : 299) - bounce * 14)
                                }
                            }
                        }
                    }
                }
                .frame(height: 422)
                Text("Fridge scanned!").font(FridgeType.title)
                Text(edits.count == 1 ? "1 grocery ready to review" : "\(edits.count) groceries ready to review")
                    .font(FridgeType.body).foregroundStyle(Palette.dusk)
                if !stocked.isEmpty {
                    Text(stocked.count == 1 ? "1 more is already in your fridge" : "\(stocked.count) more are already in your fridge")
                        .font(FridgeType.detail).foregroundStyle(Palette.dusk)
                }
            }
            .padding(DS.screenPadding)
        }
        .safeAreaInset(edge: .bottom) {
            Button(action: review) { Text("Review groceries").frame(maxWidth: .infinity) }
                .buttonStyle(KitButtonStyle()).padding(DS.screenPadding)
        }
        .task {
            if !reduceMotion && !voiceOver {
                start = .now
                do { try await Task.sleep(for: .seconds(duration)) } catch { return }
            }
            guard !Task.isCancelled else { return }
            review()
        }
    }

    private func flight(_ art: ImageResource, index: Int, width: CGFloat, photo: CGSize, progress t: Double) -> some View {
        let box = edits[index].bounds?.rect(in: photo)
        let originX = (box?.midX ?? photo.width / 2) - photo.width / 2
        let originY = (box?.midY ?? photo.height / 2) + 112 - photo.height / 2
        let lane = [-48.0, 16, 48, -16][index % 4]
        let finish = index.isMultiple(of: 2) ? 341.0 : 328.0
        let ease = t * t * (3 - 2 * t)
        let arc = 4 * t * (1 - t)
        let x = width / 2 + originX * (1 - ease) + lane * ease
        let y = originY + (finish - originY) * t * t - 26 * arc
        return Image(art).resizable().scaledToFit().frame(width: 60, height: 60)
            .shadow(color: Palette.midnight.opacity(0.18), radius: 4, y: 3)
            .scaleEffect(min(1, t * 5) * (1 + 0.28 * arc))
            .rotationEffect(.degrees(lane * (0.25 + arc * 0.55)))
            .position(x: x, y: y)
    }

    private var basketFront: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 20)
                .fill(LinearGradient(colors: [Palette.violetFill, Palette.dusk], startPoint: .top, endPoint: .bottom))
                .frame(width: 151, height: 65)
                .overlay {
                    HStack(spacing: 10) {
                        ForEach(0..<8, id: \.self) { _ in
                            Capsule().fill(Palette.lilac.opacity(0.5)).frame(width: 6, height: 27)
                        }
                    }.offset(y: 4)
                }
            Capsule().fill(Palette.violetFill).frame(width: 170, height: 16)
                .overlay(alignment: .top) { Capsule().fill(.white.opacity(0.3)).frame(width: 158, height: 3) }
            Image(systemName: "heart.fill").font(.system(size: 17)).foregroundStyle(Palette.berry)
                .frame(width: 36, height: 36).background(Palette.honey, in: Circle()).offset(y: 19)
        }
    }
}

struct ScanGrid: View {
    let image: UIImage
    let edits: [AssistantUpdate.Edit]
    var stocked: [String] = []
    let skipped: Set<String>
    let toggle: (String) -> Void
    let dateLabel: (AssistantUpdate.Edit) -> String?
    let setCount: (String, Int) -> Void
    @State private var showPhoto = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                FridgeMark(image: showPhoto ? .fridgeScout : skipped.isEmpty ? .fridgeScanMatch : .fridgeTally,
                           grounded: true)
                    .frame(width: 56, height: 60)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Your basket").font(FridgeType.heading)
                    Text("\(edits.count - skipped.count) of \(edits.count) selected").font(FridgeType.detail)
                        .foregroundStyle(Palette.dusk).monospacedDigit()
                }
                Spacer()
                Button {
                    withAnimation(reduceMotion ? nil : .snappy) { showPhoto.toggle() }
                } label: {
                    Image(uiImage: image).resizable().scaledToFill().frame(width: 58, height: 48).clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: showPhoto ? "chevron.up" : "arrow.up.left.and.arrow.down.right")
                                .font(.system(size: 11, weight: .bold)).padding(5).background(.white, in: Circle())
                        }
                }
                .accessibilityLabel(showPhoto ? "Hide photo" : "Show photo")
                .accessibilityIdentifier("scanPhoto")
            }
            if showPhoto {
                ReviewPhoto(image: image, edits: edits, skipped: skipped, toggle: toggle)
                Text("Locations are approximate. Tap a number or a grocery to change your selection.")
                    .font(FridgeType.detail).foregroundStyle(Palette.dusk)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: typeSize.isAccessibilitySize ? 1 : 2), spacing: 12) {
                ForEach(edits.indices, id: \.self) { i in
                    let edit = edits[i]
                    if let food = edit.after?.food {
                        tile(food, edit: edit, index: i)
                    }
                }
            }
            if !stocked.isEmpty { AlreadyStocked(names: stocked) }
            FreshnessNotice()
        }
        .foregroundStyle(Palette.ink)
    }

    private func tile(_ food: AssistantFood, edit: AssistantUpdate.Edit, index: Int) -> some View {
        let selected = !skipped.contains(edit.id)
        let tone = [Palette.blush, Palette.sky, KitToken.green50, KitToken.orange50, Palette.lilac][index % 5]
        let amount = food.amount.isEmpty ? "1" : food.amount
        return VStack(spacing: 0) {
            Button {
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.24)) { toggle(edit.id) }
            } label: {
                VStack(spacing: 4) {
                    ZStack {
                        Circle().fill(tone).frame(width: 60, height: 60)
                        Image(GroceryIcon.image(for: food.name, category: food.category))
                            .resizable().scaledToFit().frame(width: 58, height: 58)
                            .scaleEffect(selected ? 1 : 0.84).opacity(selected ? 1 : 0.5)
                    }
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: .topLeading) {
                        if showPhoto { Text("\(index + 1)").font(FridgeType.caption).foregroundStyle(Palette.violetFill) }
                    }
                    .overlay(alignment: .topTrailing) { KitCheckbox(checked: selected) }
                    Text(food.name.prefix(1).uppercased() + food.name.dropFirst()).font(FridgeType.label)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity).contentShape(Rectangle())
            }
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("scanTile-\(index + 1)")
            if AssistantFood.isCount(food.unit), let value = food.quantity, value.rounded() == value {
                HStack(spacing: 0) {
                    countButton(-1, value: Int(value), edit: edit)
                    Text(value.formatted()).font(FridgeType.label.monospacedDigit())
                        .contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity).accessibilityLabel("Quantity \(value.formatted())")
                    countButton(1, value: Int(value), edit: edit)
                }
                .disabled(!selected)
                if let alternative = edit.alternateCount, selected {
                    Button {
                        setCount(edit.id, alternative)
                    } label: {
                        Text("Count unclear · Use \(alternative)?")
                            .font(FridgeType.caption).foregroundStyle(Palette.amber)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 44)
                            .background(KitToken.orange25, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .accessibilityLabel("Uncertain count. Use \(alternative) for \(food.name)")
                    .padding(.bottom, 4)
                }
            } else {
                Text(amount).font(FridgeType.label.monospacedDigit()).foregroundStyle(Palette.violetFill).frame(minHeight: 44)
            }
            if let twin = edit.possibleMatch {
                Text(selected ? "Adding as new, not your \(twin)" : "Maybe your \(twin)? Tick to add as new")
                    .font(FridgeType.caption).foregroundStyle(Palette.amber)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 6).padding(.vertical, 6).frame(maxWidth: .infinity)
                    .background(KitToken.orange25, in: RoundedRectangle(cornerRadius: 12))
                    .padding(.bottom, 4)
            }
            if edit.after?.expiresAt != nil, let date = dateLabel(edit) {
                Text(date).font(FridgeType.caption).foregroundStyle(Palette.dusk).padding(.bottom, 6)
            }
        }
        .buttonStyle(.plain)
        .multilineTextAlignment(.center).padding(.horizontal, 10).padding(.top, 10).padding(.bottom, 3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(.white, in: RoundedRectangle(cornerRadius: 21))
        .overlay { RoundedRectangle(cornerRadius: 21).strokeBorder(selected ? Palette.violetFill.opacity(0.38) : .clear, lineWidth: 1.5) }
    }

    private func countButton(_ delta: Int, value: Int, edit: AssistantUpdate.Edit) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { setCount(edit.id, value + delta) }
        } label: {
            Image(systemName: delta < 0 ? "minus" : "plus")
                .font(.system(size: 13, weight: .bold)).foregroundStyle(Palette.violetFill)
                .frame(width: 28, height: 28).background(Palette.lilac, in: Circle())
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel((delta < 0 ? "Decrease " : "Increase ") + (edit.after?.food.name ?? "quantity"))
        .disabled(!(1...1_000_000).contains(value + delta))
    }
}

// Groceries the scan recognized but left alone because they're already on the list.
struct AlreadyStocked: View {
    let names: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Already in your fridge", fridgeIcon: .kitCheckCircle)
                .font(FridgeType.label).foregroundStyle(Palette.ink)
            Text(names.formatted(.list(type: .and)))
                .font(FridgeType.body).foregroundStyle(Palette.dusk)
                .fixedSize(horizontal: false, vertical: true)
            Text("Recognized in your photo. Nothing changes for these.")
                .font(FridgeType.caption).foregroundStyle(Palette.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.cardPadding)
        .background(.white, in: RoundedRectangle(cornerRadius: 21))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("alreadyStocked")
    }
}
