import SwiftUI

struct KitchenPreferences: View {
    @Binding var kitchen: Kitchen

    var body: some View {
        KitchenPortions(kitchen: $kitchen)
        LabeledContent("Diet") {
            Picker("Diet", selection: $kitchen.diet) {
                ForEach(Diet.allCases, id: \.self) { Text($0.rawValue) }
            }.kitSelectControl().labelsHidden()
        }
    }
}

struct KitchenPortions: View {
    @Binding var kitchen: Kitchen

    var body: some View {
        KitStepper("Cooking for \(kitchen.people)", value: $kitchen.people, in: 1...24)
        LabeledContent("Goal") {
            Picker("Goal", selection: $kitchen.goal) {
                ForEach(KitchenGoal.allCases, id: \.self) { Text($0.rawValue) }
            }.kitSelectControl().labelsHidden()
        }
    }
}

struct KitchenSkill: View {
    @Binding var kitchen: Kitchen
    var onReselect: (() -> Void)? = nil

    var body: some View {
        KitRadioGroup(title: "Skill", selection: Binding(get: { kitchen.confident }, set: { value in
            if kitchen.confident == value { onReselect?() }
            kitchen.confident = value
        }),
                      options: [("Beginner", false), ("Confident", true)])
    }
}

struct KitchenAppliances: View {
    @Binding var kitchen: Kitchen

    var body: some View {
        ForEach(Appliance.allCases, id: \.self) { tool in
            Toggle(tool.rawValue, isOn: Binding(get: { kitchen.equipment.contains(tool) }, set: { enabled in
                if enabled { kitchen.equipment.insert(tool) } else { kitchen.equipment.remove(tool) }
            }))
        }
    }
}
