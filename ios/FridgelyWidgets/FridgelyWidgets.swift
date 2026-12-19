import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct FridgelyWidgets: WidgetBundle {
    var body: some Widget {
        ShelfWidget()
        CookingWidget()
        ShoppingWidget()
    }
}

private struct ShoppingWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ShoppingAttributes.self) { context in
            panel(context).padding()
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) { panel(context) }
            } compactLeading: {
                Text("Shop").foregroundStyle(.yellow)
            } compactTrailing: {
                Text(String(context.attributes.nickname.prefix(2)))
            } minimal: {
                Text(String(context.attributes.nickname.prefix(1)))
            }
        }
    }

    @ViewBuilder private func panel(_ context: ActivityViewContext<ShoppingAttributes>) -> some View {
        if context.isStale {
            Text("Shopping status expired")
        } else {
            VStack(alignment: .leading) {
                Text("\(context.attributes.nickname) is shopping").font(.headline)
                HStack {
                    ForEach(["Eggs", "Milk"], id: \.self) { label in
                        if context.state.requested.contains(label.lowercased()) {
                            Text("\(label) listed").font(.caption)
                        } else {
                            Button(intent: RequestGroceryIntent(label, shopper: context.attributes.shopper)) {
                                Text("+ \(label)")
                            }.buttonStyle(.bordered)
                        }
                    }
                    Spacer()
                    Text(context.state.until, style: .timer).font(.caption.monospacedDigit()).frame(width: 70)
                }
            }.privacySensitive()
        }
    }
}

private struct ShelfEntry: TimelineEntry {
    let date: Date
    let shelf: FridgeSnapshot?
    var index = 0
}

private struct ShelfProvider: TimelineProvider {
    func placeholder(in context: Context) -> ShelfEntry {
        .init(date: .now, shelf: .init(name: "Spinach", amount: "150 g", revision: "", expiry: .now,
                                     ideas: ["Spinach scramble"], validUntil: .distantFuture))
    }

    func getSnapshot(in context: Context, completion: @escaping (ShelfEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : entry)
    }

    private var entry: ShelfEntry {
        let shelf = FridgeSnapshot.current
        return ShelfEntry(date: .now, shelf: shelf, index: FridgeSnapshot.store?.integer(forKey: "idea") ?? 0)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ShelfEntry>) -> Void) {
        let first = entry
        var entries = [first]
        if let cutoff = first.shelf?.validUntil, cutoff > .now {
            entries.append(ShelfEntry(date: cutoff, shelf: nil))
        }
        completion(Timeline(entries: entries, policy: .never))
    }
}

struct RollDinnerIntent: AppIntent {
    static var title: LocalizedStringResource { "Another dinner" }

    func perform() async throws -> some IntentResult {
        let store = FridgeSnapshot.store
        store?.set((store?.integer(forKey: "idea") ?? 0) + 1, forKey: "idea")
        WidgetCenter.shared.reloadTimelines(ofKind: FridgeSnapshot.kind)
        return .result()
    }
}

private struct ShelfWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: FridgeSnapshot.kind, provider: ShelfProvider()) { entry in
            VStack(alignment: .leading, spacing: 8) {
                if let item = entry.shelf, item.validUntil > entry.date {
                    HStack(alignment: .firstTextBaseline) {
                        Text(item.name).font(.headline)
                        Text(item.amount).font(.subheadline)
                        Spacer()
                        if let expiry = item.expiry {
                            Text(expiry, format: .dateTime.month().day()).font(.caption)
                        }
                    }
                    if !item.ideas.isEmpty {
                        Text(item.ideas[entry.index % item.ideas.count]).font(.title3).lineLimit(1)
                    }
                    HStack {
                        Button(intent: FinishGroceryIntent(item.revision)) { Text("Finished") }
                            .buttonStyle(.borderedProminent).tint(Color(red: 0.28, green: 0.19, blue: 0.66))
                        if item.ideas.count > 1 {
                            Button(intent: RollDinnerIntent()) { Text("Next dinner") }.buttonStyle(.bordered)
                        }
                    }
                } else {
                    Text("Fridgely").font(.headline)
                    Text("Open your fridge to refresh the shelf.")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .privacySensitive()
            .containerBackground(for: .widget) {
                LinearGradient(colors: [Color(red: 0.85, green: 0.92, blue: 1), .white],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            .environment(\.colorScheme, .light)
        }
        .configurationDisplayName("Use first")
        .description("Check off the whole grocery or browse dinners for your fridge.")
        .supportedFamilies([.systemMedium])
    }
}

private struct CookingWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CookingAttributes.self) { context in
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(context.attributes.title).font(.headline).lineLimit(1)
                    Spacer()
                    Text("\(context.state.step)/\(context.state.total)").monospacedDigit()
                }
                Text(context.state.instruction).lineLimit(2)
                HStack {
                    ForEach(context.state.timers) { timer in
                        VStack(alignment: .leading) {
                            Text(timer.name).font(.caption).lineLimit(1)
                            countdown(timer)
                        }
                    }
                    confirmation(context)
                }
            }
            .padding().activityBackgroundTint(Color(red: 0.94, green: 0.92, blue: 1))
            .environment(\.colorScheme, .light)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text("Step \(context.state.step)/\(context.state.total)").foregroundStyle(.yellow)
                }
                DynamicIslandExpandedRegion(.trailing) { compact(context) }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading) {
                        Text(context.state.instruction).lineLimit(2)
                        confirmation(context)
                    }
                }
            } compactLeading: {
                Text("\(context.state.step)/\(context.state.total)").foregroundStyle(.yellow)
            } compactTrailing: {
                compact(context)
            } minimal: {
                Text("\(context.state.step)").foregroundStyle(.yellow)
            }
        }
    }

    @ViewBuilder private func confirmation(_ context: ActivityViewContext<CookingAttributes>) -> some View {
        if context.state.step == context.state.total && !context.isStale {
            Button(intent: CookedIntent(context.attributes.session)) { Text("I cooked this") }
                .font(.caption).buttonStyle(.borderedProminent)
        }
    }

    @ViewBuilder private func compact(_ context: ActivityViewContext<CookingAttributes>) -> some View {
        if let timer = context.state.timers.first {
            countdown(timer).frame(width: 62)
        } else {
            Text("Cook").font(.caption)
        }
    }

    private func countdown(_ timer: CookingTimer) -> some View {
        Text(timerInterval: timer.started...timer.end, countsDown: true).monospacedDigit().minimumScaleFactor(0.65)
    }
}
