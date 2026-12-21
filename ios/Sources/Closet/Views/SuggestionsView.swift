import SwiftUI

struct SuggestionsView: View {
    let anchor: Item
    @Environment(Store.self) private var store
    @State private var result: SuggestOut?
    @State private var errorText: String?
    @State private var loading = true
    @State private var preview: PreviewTarget?
    @State private var dress: Dress?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("BUILT AROUND ONE PIECE").eyebrow().tracking(1.65)
                    Text("\(anchor.name) looks").font(.system(size: 31, weight: .semibold)).tracking(-0.95).foregroundStyle(Theme.ink)
                    if let result {
                    if !result.aiRanked && !result.outfits.isEmpty {
                        Text(Claude.ready ? "Claude was unavailable. Ranked by rules." : "Add your Claude key in Settings for AI ranking.").font(.footnote).foregroundStyle(Theme.muted)
                    }
                        Text(result.outfits.isEmpty ? (dress.map { "No \($0.rawValue.lowercased()) look possible. Add more \($0.rawValue.lowercased()) pieces." } ?? "Not enough pieces yet.") : "\(result.outfits.count) outfit\(result.outfits.count == 1 ? "" : "s") from your closet.")
                            .font(.system(size: 14)).foregroundStyle(Theme.muted)
                    }
                }
                HStack(spacing: 8) {
                    CategoryChip(label: "Any", selected: dress == nil) { dress = nil }
                    ForEach(Dress.allCases) { d in CategoryChip(label: d.rawValue, selected: dress == d) { dress = d } }
                }
                HStack(spacing: 12) {
                    ItemImage(item: anchor).padding(8).frame(width: 96, height: 96).background(Theme.photo, in: RoundedRectangle(cornerRadius: 16))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(anchor.name).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.ink)
                        HStack(spacing: 5) {
                            Image(systemName: "pin.fill").font(.system(size: 10))
                            Text("Pinned").font(.system(size: 11, weight: .semibold))
                        }.foregroundStyle(Theme.accent)
                    }
                }
                .foregroundStyle(Theme.accent).padding(.horizontal, 10).padding(.vertical, 6).background(Theme.wash, in: Capsule())
                if loading { ProgressView().frame(maxWidth: .infinity).padding(.top, 40) }
                if let errorText { Text(errorText).font(.footnote).foregroundStyle(.red) }
                if let result {
                    ForEach(Array(result.outfits.enumerated()), id: \.element.id) { index, o in
                        let items = o.itemIds.compactMap { store.item($0) }.sorted { order($0.category) < order($1.category) }
                        OutfitCard(title: o.title, occasion: String(format: "%02d  /  %@", index + 1, o.occasion), reason: o.reason, items: items,
                                   pinnedIds: [anchor.id], saved: store.savedSignature(o.itemIds),
                                   onSave: { Task { try? await store.save(OutfitDraft(itemIds: o.itemIds, mode: o.mode, title: o.title, occasion: o.occasion, reason: o.reason)) } },
                                   onPreview: { preview = PreviewTarget(items: items) })
                    }
                }
            }
            .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 20)
        }
        .background(Theme.bg)
        .navigationTitle("Outfits").navigationBarTitleDisplayMode(.inline)
        .task(id: dress) { await load() }
        .sheet(item: $preview) { PreviewView(items: $0.items) }
    }

    private func load() async {
        loading = true; errorText = nil; defer { loading = false }
        do { result = try await store.api.suggest(fixed: [anchor.id], dress: dress, count: 3) } catch { errorText = error.localizedDescription }
    }
}

func order(_ c: Category) -> Int {
    switch c {
    case .outerwear: 0
    case .layer: 1
    case .top: 2
    case .bottom: 3
    case .shoes: 4
    case .accessory: 5
    }
}

struct PreviewTarget: Identifiable { let id = UUID(); let items: [Item] }
