#if IPHONE_PREVIEW
import SwiftData
import SwiftUI
import UIKit

// Explicit device diagnostic. Only mounted with the in-memory test store.
struct LiveMistralCheck: View {
    @Environment(\.modelContext) private var context
    @State private var lines: [String] = []
    @State private var running = "Starting"
    private let api = APIClient.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Mistral live check").font(.title.bold())
            Text("Sample data only").foregroundStyle(.secondary)
            ForEach(lines.indices, id: \.self) { i in
                Text(lines[i]).font(.footnote).foregroundStyle(lines[i].hasPrefix("FAIL") ? Color.red : Color.primary)
            }
            Text(running).bold()
        }.padding().task { await run() }
    }

    private func record(_ status: String) {
        running = status
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("MistralCheck.txt")
        try? (lines + [status]).joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
    }

    private func check(_ name: String, _ work: () async throws -> String) async {
        record("Testing " + name)
        do {
            let result = try await work()
            lines.append("PASS " + name + " · " + result)
        } catch {
            lines.append("FAIL " + name + " · " + String(describing: error).prefix(200))
        }
        record("Next")
    }

    private func review(_ batch: AssistantUpdate) throws {
        guard !batch.edits.isEmpty else { throw APIError.http(422) }
        for undo in [false, true] {
            try KitchenStore.shared.dispatch(.review(batch, excluding: [], undo: undo), in: context)
        }
    }

    private func run() async {
        guard running == "Starting" else { return }
        UIApplication.shared.isIdleTimerDisabled = true
        defer { UIApplication.shared.isIdleTimerDisabled = false }
        let user = UserProfile(name: "Taylor", age: 30, gender: .undisclosed, checkinHour: 18)
        context.insert(user)
        let items = ["Eggs", "Tomatoes", "Bread"].map {
            FridgeItem(id: UUID().uuidString, name: $0, quantity: 6, unit: "pcs", expiresAt: Date.now.addingTimeInterval(172800))
        }
        for item in items { context.insert(item) }
        do { try context.save() } catch { record("Store failed"); return }
        let original = items.map(AssistantUpdate.Snapshot.init)
        let stock = original.map(\.food)
        await check("Consent") {
            guard (try? AIConsent(user)) == nil else { throw APIError.permissionRequired }
            return "blocked before opt-in"
        }
        user.aiConsentVersion = AIConsent.version
        guard let consent = try? AIConsent(user) else { record("Consent failed"); return }
        var history: [ChatTurn] = []
        await check("Chat") {
            let question = "How many eggs are in my fridge? Give the number in digits."
            let reply = try await api.chat(ChatRequest(message: question, history: [], user: user, inventory: stock, expired: [], energy: .automatic), consent: consent)
            history.append(ChatTurn(question: question, answer: reply.message))
            guard reply.message.contains("6") || reply.message.lowercased().contains("six") else { throw APIError.http(422) }
            return reply.message
        }
        await check("Follow-up and undo") {
            let reply = try await api.chat(ChatRequest(message: "I used two of those eggs. Update my fridge.", history: history, user: user, inventory: stock, expired: [], energy: .automatic), consent: consent)
            let batch = try AssistantUpdate(reply, original: original, hour: 18)
            guard batch.edits.first?.after?.food.quantity == 4 else { throw APIError.http(422) }
            try review(batch)
            guard items[0].quantity == 6 else { throw APIError.http(422) }
            return "6 to 4 to 6"
        }
        await check("Check-in") {
            let reply = try await api.chat(ChatRequest(message: "Change my daily check-in to 7 PM.", history: [], user: user, inventory: stock, expired: [], energy: .automatic), consent: consent)
            guard reply.checkinHour == 19 else { throw APIError.http(422) }
            return "19:00 proposed"
        }
        var found: [AssistantFood] = []
        await check("Fridge scan") {
            guard let image = UIImage(named: "SampleFridge.jpg"), let photo = ImageCompressor.jpeg(from: image) else { throw APIError.http(400) }
            let plan = try await api.scan(photo: photo, inventory: [], consent: consent)
            found = plan.changes.compactMap(\.item)
            let batch = try AssistantUpdate(plan, original: [], hour: 18, source: .scanIn)
            try review(batch)
            return "\(found.count) foods, \(batch.edits.compactMap(\.bounds).count) markers, undo"
        }
        for mode in ["Sample meals", "Dinner Deck", "Craving", "Remix", "Swap"] {
            await check(mode) {
                let food = mode == "Sample meals" ? found : stock
                guard !food.isEmpty else { throw APIError.http(422) }
                var brief = RecipeBrief(kitchen: Kitchen(), memory: KitchenMemory(), stock: food,
                                        mood: mode == "Craving" ? .comfort : nil, energy: .automatic, weather: nil)
                if mode == "Remix" { brief.required = [0]; brief.maxMinutes = 20; brief.focus = "More protein" }
                if mode == "Swap" { brief.required = [1] }
                let ideas = try await api.recipes(inventory: food, kitchen: brief, consent: consent)
                guard let first = ideas.first, ideas.allSatisfy({ recipe in
                    recipe.minutes <= (brief.maxMinutes ?? 360) && Set(recipe.ingredients.map(\.index)).isSuperset(of: brief.required)
                }) else { throw APIError.http(422) }
                if mode == "Dinner Deck" {
                    try review(AssistantUpdate(recipe: first, original: original, hour: 18))
                }
                return "\(ideas.count) · \(first.title)"
            }
        }
        await check("Snap plate") {
            let image = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 400)).image { ctx in
                UIColor.darkGray.setFill()
                ctx.fill(CGRect(x: 0, y: 0, width: 400, height: 400))
                UIColor.white.setFill()
                UIBezierPath(ovalIn: CGRect(x: 10, y: 10, width: 380, height: 380)).fill()
                for x in [50, 190] {
                    ("🍳" as NSString).draw(at: CGPoint(x: x, y: 105), withAttributes: [.font: UIFont.systemFont(ofSize: 140)])
                }
            }
            guard let photo = ImageCompressor.jpeg(from: image),
                  let plate = try await api.estimatePlate(photo: photo, inventory: stock, consent: consent),
                  plate.ingredients.contains(where: { $0.index == 0 }) else { throw APIError.http(422) }
            try review(AssistantUpdate(plate: plate, thumbnail: nil, original: original, hour: 18))
            guard try context.fetchCount(FetchDescriptor<MealEntry>()) == 0 else { throw APIError.http(422) }
            return plate.title + " · logged and undone"
        }
        user.aiConsentVersion = 0
        record("Finished")
    }
}
#endif
