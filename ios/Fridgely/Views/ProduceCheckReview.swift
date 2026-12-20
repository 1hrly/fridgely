import SwiftUI

struct ProduceCheckReview: View {
    let edits: [AssistantUpdate.Edit]
    let skipped: Set<String>

    var body: some View {
        let notes = edits.compactMap { edit -> String? in
            guard !skipped.contains(edit.id), let after = edit.after,
                  let concern = after.shelf.produceConcern else { return nil }
            return "\(after.food.name) · \(concern.reason)"
        }
        if !notes.isEmpty {
            KitAlert(message: notes.joined(separator: "\n") + "\nCheck these by hand. Applying flags them for your next check-in without changing dates.",
                     tone: .warning, title: "Check produce early")
        }
    }
}
