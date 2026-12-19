import SwiftUI

// Each group stocks one position in the illustration. Demo food never enters SwiftData.
private nonisolated struct SampleFridge: Hashable {
    let names: [String]
    let hour: Int

    init(after previous: SampleFridge? = nil) {
        let shelves = [
            ["Eggs", "Yogurt", "Cheese", "Butter"], ["Cherries", "Blueberries", "Grapes", "Strawberries"], ["Juice", "Milk", "Water"],
            ["Soup", "Tofu", "Leftovers", "Pasta"], ["Avocado", "Tomato", "Pepper", "Mushrooms"], ["Jam", "Lemon", "Peach", "Apple"],
            ["Carrot", "Greens", "Broccoli", "Cucumber"], ["Corn", "Peas", "Eggplant", "Onion"], ["Mango", "Orange", "Kiwi", "Pear"],
        ]
        let last = Set(previous?.names ?? [])
        names = shelves.compactMap { options in
            options.filter { !last.contains($0) }.randomElement()
        }
        hour = [8, 12, 17, 21].filter { $0 != previous?.hour }.randomElement() ?? 12
    }
}

struct DemoScanView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var fridge = SampleFridge()

    var body: some View {
        NavigationStack {
            DemoScanRound(fridge: fridge) {
                Haptics.tap()
                fridge = SampleFridge(after: fridge)
            }
            .id(fridge)
            .fridgeBackground(hour: fridge.hour, framing: .onboarding)
            .fridgeNavigationTitle(Text("Demo scan"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("closeDemoScan")
                }
            }
        }
    }
}

private struct DemoScanRound: View {
    let fridge: SampleFridge
    let replay: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Namespace private var flight
    @State private var sweeping = false
    @State private var found = 0
    @State private var finished = false

    private var complete: Bool { finished || reduceMotion }
    private var count: Int { complete ? fridge.names.count : found }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { space in
                ScrollView {
                    VStack(spacing: 12) {
                        illustration
                            .frame(width: max(0, min(340, space.size.width - 36, max(200, space.size.height - 268))))
                        inventory
                    }
                    .frame(maxWidth: 440)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, minHeight: space.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            VStack(spacing: 10) {
                Button {
                    if complete {
                        replay()
                    } else {
                        Haptics.confirm()
                        finished = true
                    }
                } label: {
                    Label(complete ? "Scan another fridge" : "Show results", fridgeIcon: complete ? .kitArrowRotateCcw : .kitArrowRight)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(KitButtonStyle())
                .accessibilityIdentifier(complete ? "replayDemoScan" : "skipDemoScan")
                Text("Just a demo. Your groceries won't change.")
                    .font(FridgeType.caption)
                    .foregroundStyle(Palette.muted)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: 440)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
        .task(id: complete) {
            guard !complete else { return }
            do {
                try await scan()
            } catch is CancellationError {
                // Dismissing or skipping a scan cancels any remaining arrivals.
            } catch {
                finished = true
            }
        }
    }

    private func scan() async throws {
        try await Task.sleep(for: .milliseconds(420))
        let beat = 420
        withAnimation(.linear(duration: Double(fridge.names.count * beat) / 1000)) {
            sweeping = true
        }
        try await Task.sleep(for: .milliseconds(beat / 2))
        for index in fridge.names.indices {
            withAnimation(.spring(duration: 0.48, bounce: 0.14)) { found = index + 1 }
            if index.isMultiple(of: 3) { Haptics.tick() }
            try await Task.sleep(for: .milliseconds(beat))
        }
        Haptics.notify(.success)
        withAnimation(.easeOut(duration: 0.2)) { finished = true }
    }

    private var illustration: some View {
        Image(.demoFridge)
            .resizable()
            .aspectRatio(340.0 / 320.0, contentMode: .fit)
            .overlay {
                GeometryReader { proxy in
                    // Coordinates share the SVG's 340 x 320 view box, including the door pockets.
                    let scale = proxy.size.width / 340
                    ForEach(fridge.names.indices, id: \.self) { index in
                        let column = index % 3
                        let x = CGFloat([76, 157, 274][column])
                        let y = CGFloat(87 + 69 * (index / 3))
                        shelfItem(index, size: (column == 2 ? 54 : 60) * scale)
                            .position(x: x * scale, y: y * scale)
                    }
                    if !complete {
                        scanLine
                            .frame(width: 316 * scale, height: 32 * scale)
                            .position(x: 169 * scale, y: (sweeping ? 245 : 38) * scale)
                            .transition(.opacity)
                    }
                }
            }
            .accessibilityHidden(true)
    }

    private var scanLine: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(colors: [.clear, Palette.violetFill.opacity(0.52)], startPoint: .top, endPoint: .bottom)
            Capsule()
                .fill(Color.white)
                .frame(height: 3)
                .shadow(color: Palette.violetFill, radius: 3)
        }
    }

    private func shelfItem(_ index: Int, size: CGFloat) -> some View {
        let image = GroceryIcon.image(for: fridge.names[index])
        return ZStack {
            Ellipse()
                .fill(Palette.actionInk.opacity(0.13))
                .frame(width: size * 0.73, height: size * 0.13)
                .offset(y: size * 0.4)
            Image(image).resizable()
            if index >= count {
                flyingIcon(index)
            } else {
                FridgeIcon(.kitCheckCircle, size: size * 0.34)
                    .background(.white, in: Circle())
                    .offset(x: size * 0.38, y: -size * 0.31)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .frame(width: size, height: size)
    }

    // Only the copy moves. The grocery stays on the shelf like it would in a photo.
    private func flyingIcon(_ index: Int) -> some View {
        Image(GroceryIcon.image(for: fridge.names[index]))
            .resizable()
            .matchedGeometryEffect(id: index, in: flight)
            .transition(.identity)
    }

    private var inventory: some View {
        VStack(spacing: 14) {
            let header = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout())
            header {
                Text("Demo fridge").fridgeHeading(FridgeType.heading, color: Palette.cherry)
                if !typeSize.isAccessibilitySize { Spacer() }
                KitCircularProgress(value: Double(count), total: Double(fridge.names.count)).accessibilityHidden(true)
                Text("\(count) of \(fridge.names.count) added")
                    .font(FridgeType.detail.monospacedDigit())
                    .foregroundStyle(complete ? Color.accentColor : Palette.muted)
                    .contentTransition(.numericText())
                    .accessibilityIdentifier("demoScanCount")
            }
            let column = typeSize.isAccessibilitySize ? GridItem(.flexible()) : GridItem(.adaptive(minimum: 90), spacing: 8)
            LazyVGrid(columns: [column], spacing: 10) {
                ForEach(fridge.names.indices, id: \.self) { index in
                    let arrived = index < count
                    let cell = typeSize.isAccessibilitySize ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 3))
                    cell {
                        ZStack {
                            Circle().fill(Palette.sky).opacity(arrived ? 0 : 0.65)
                            if arrived { flyingIcon(index) }
                        }
                        .frame(width: 34, height: 34)
                        .accessibilityHidden(true)
                        Text(fridge.names[index])
                            .font(FridgeType.caption)
                            .foregroundStyle(Palette.ink)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .opacity(arrived ? 1 : 0)
                            .accessibilityIdentifier("demoGrocery-\(index)")
                        if typeSize.isAccessibilitySize { Spacer() }
                    }
                    .accessibilityHidden(!arrived)
                }
            }
        }
        .padding(16)
        .softSurface()
    }
}

#Preview {
    DemoScanView()
}
