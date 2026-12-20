import SwiftUI

struct DraftSections: View {
    @Binding var draft: Draft
    private let seasons = ["spring", "summer", "autumn", "winter", "all"]

    var body: some View {
        Section("Basics") {
            TextField("Name", text: $draft.name)
            Picker("Category", selection: $draft.category) { ForEach(Category.allCases) { Text($0.singular).tag($0) } }
            TextField("Subtype (e.g. chinos, derby)", text: $draft.subtype)
            TextField("Color", text: $draft.primaryColor)
            TextField("Design details (pockets, graphic, collar)", text: $draft.details)
            Picker("Fit", selection: $draft.fit) { ForEach(Fit.allCases) { Text($0.rawValue.capitalized).tag($0) } }
            Stepper("Formality \(draft.formality) / 5", value: $draft.formality, in: 1...5)
            Stepper("Warmth \(draft.warmth) / 5", value: $draft.warmth, in: 1...5)
        }
        Section("Seasons") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(seasons, id: \.self) { s in
                        CategoryChip(label: s.capitalized, selected: draft.seasons.contains(s)) {
                            if let i = draft.seasons.firstIndex(of: s) { draft.seasons.remove(at: i) } else { draft.seasons.append(s) }
                        }
                    }
                }
            }
        }
        Section("Label details") {
            TextField("Brand", text: $draft.brand)
            TextField("Product name", text: $draft.productName)
            TextField("Material", text: $draft.material)
            TextField("Size", text: $draft.size)
            TextField("Care", text: $draft.care)
        }
    }
}
