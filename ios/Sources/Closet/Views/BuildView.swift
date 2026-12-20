import SwiftUI

struct BuildView: View {
    @Environment(Store.self) private var store
    @State private var picks: [Category: String] = [:]
    @State private var picking: Category?
    @State private var busy = false
    @State private var note: String?
    @State private var preview: PreviewTarget?
    @State private var title = ""
    @State private var weatherOpen = false

    private let slots: [Category] = [.outerwear, .layer, .top, .bottom, .shoes, .accessory]
    private var chosen: [Item] { slots.compactMap { picks[$0].flatMap(store.item) } }
    private var complete: Bool { [Category.top, .bottom, .shoes].allSatisfy { picks[$0] != nil } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    PageHeader(eyebrowText: "PICK IN ANY ORDER", title: "Build").padding(.top, 12)
                    ForEach(slots) { slot in
                        SlotRow(category: slot, item: picks[slot].flatMap(store.item), onTap: { picking = slot },
                                onClear: { picks[slot] = nil })
                    }
                    Button { weatherOpen = true } label: {
                        Label("Dress for today's weather", systemImage: "cloud.sun").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.accent)
                            .padding(.horizontal, 12).padding(.vertical, 7).background(Theme.wash, in: Capsule())
                    }.buttonStyle(.plain)
                    Button { Task { await surprise() } } label: {
                        HStack { if busy { ProgressView() } else { Image(systemName: "wand.and.stars") }; Text("Surprise me").font(.system(size: 16, weight: .semibold)) }
                            .foregroundStyle(Theme.accent).frame(maxWidth: .infinity).frame(height: 48).background(Theme.wash, in: Capsule())
                    }.buttonStyle(.plain).disabled(busy)
                    if let note { Text(note).font(.footnote).foregroundStyle(Theme.muted) }
                    if complete {
                        HStack(spacing: 10) {
                            Button("Preview on me") { preview = PreviewTarget(items: chosen) }
                                .buttonStyle(.bordered).tint(Theme.accent)
                            Button(store.savedSignature(chosen.map(\.id)) ? "Saved" : "Save to Lookbook") { Task { await save() } }
                                .buttonStyle(.borderedProminent).tint(Theme.accent)
                                .disabled(store.savedSignature(chosen.map(\.id)))
                        }
                    }
                    if !picks.isEmpty { Button("Clear all", role: .destructive) { picks = [:]; note = nil }.font(.footnote) }
                }
                .padding(.horizontal, 24).padding(.bottom, 60)
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $picking) { slot in
                SlotPicker(slot: slot, fixed: picks.filter { $0.key != slot }.map(\.value)) { id in picks[slot] = id }
            }
            .sheet(item: $preview) { PreviewView(items: $0.items) }
            .sheet(isPresented: $weatherOpen) { WeatherView() }
        }
    }

    private func surprise() async {
        busy = true; note = nil; defer { busy = false }
        do {
            let r = try await store.api.suggest(fixed: Array(picks.values), count: 1)
            guard let o = r.outfits.first else { note = "Not enough pieces to complete this look."; return }
            for id in o.itemIds { if let it = store.item(id) { picks[it.category] = id } }
            title = o.title
            note = o.reason
        } catch { note = error.localizedDescription }
    }

    private func save() async {
        let mode: Mode = .builder
        try? await store.save(OutfitDraft(itemIds: chosen.map(\.id), mode: mode, title: title.isEmpty ? "My outfit" : title, occasion: "", reason: note ?? ""))
    }
}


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
