import SwiftUI

struct SlotPicker: View {
    let slot: Category
    let fixed: [String]
    var onPick: (String) -> Void
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var ranked: [RankedItem] = []
    @State private var loading = true

    var body: some View {
        NavigationStack {
            ScrollView {
                if loading { ProgressView().padding(.top, 40) }
                if !loading && ranked.isEmpty { Text("No \(slot.plural.lowercased()) yet.").foregroundStyle(Theme.muted).padding(.top, 40) }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                    ForEach(ranked, id: \.itemId) { r in
                        if let item = store.item(r.itemId) {
                            Button { onPick(item.id); dismiss() } label: {
                                ZStack(alignment: .topTrailing) {
                                    ItemCard(item: item)
                                    if !fixed.isEmpty {
                                        Text("\(Int((r.score * 100).rounded()))%").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.accent)
                                            .padding(.horizontal, 8).padding(.vertical, 4).background(Theme.wash, in: Capsule()).padding(8)
                                    }
                                }
                            }.buttonStyle(.plain)
                        }
                    }
                }.padding(.horizontal, 24)
            }
            .background(Theme.bg)
            .navigationTitle(fixed.isEmpty ? slot.plural : "Best \(slot.plural.lowercased()) for this look").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .task {
                ranked = (try? await store.api.rankSlot(slot, fixed: fixed)) ?? []
                loading = false
            }
        }
    }
}
