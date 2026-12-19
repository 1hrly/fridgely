import SwiftUI

struct ReportMenu: View {
    let kind: String
    let content: String
    @State private var confirming = false
    @State private var sending = false
    @State private var result: String?

    init(kind: String, content: String) {
        self.kind = kind
        self.content = content
    }

    init(recipe: RecipeSuggestion) {
        let ingredients = recipe.ingredients.map { "\($0.name): \($0.quantity) \($0.unit)" }
        let details = [recipe.title] + ingredients + (recipe.pantry ?? []) + recipe.steps
        self.init(kind: "recipe", content: details.joined(separator: "\n") + Self.estimates(recipe.nutrition))
    }

    static func estimates(_ values: NutritionEstimate?) -> String {
        guard let values else { return "" }
        return "\n\(values.calories) kcal, \(values.protein) g protein, \(values.carbs) g carbs, \(values.fat) g fat"
    }

    private var label: String {
        kind == "recipe" ? "Report Inaccurate or Unsafe Recipe" : "Report inaccurate or unsafe result"
    }

    var body: some View {
        #if !IPHONE_PREVIEW
        Menu {
            Button(label, role: .destructive) { confirming = true }
            Link("Contact Support", destination: FridgelyLinks.support)
        } label: {
            Group {
                if sending { KitLoadingIndicator() }
                else { FridgeIcon(.kitDotsHorizontal, size: 24) }
            }
            .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel(sending ? "Sending report" : kind == "recipe" ? "Recipe options" : "Result options")
        .disabled(sending)
        .confirmationDialog("Send this \(kind) to Fridgely for review?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Send report") { Task { await send() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("We send the result text and your account identifier to Fridgely, not the original photo or prompt.")
        }
        .alert("Content report", isPresented: Binding(get: { result != nil }, set: { if !$0 { result = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(result ?? "") }
        #endif
    }

    private func send() async {
        guard !sending, !ProcessInfo.processInfo.arguments.contains("-uiTesting") else { return }
        sending = true
        defer { sending = false }
        do {
            try await APIClient.shared.report(kind: kind, content: content)
            result = "Report received. Thank you for helping us review this result."
        } catch {
            result = "Report not sent. \(error.localizedDescription) You can also use Contact Support."
        }
    }
}
