import SwiftUI

struct LookbookView: View {
    @Environment(Store.self) private var store
    @State private var preview: PreviewTarget?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    PageHeader(eyebrowText: "SAVED LOOKS", title: "Lookbook").padding(.top, 12)
                    if store.outfits.isEmpty {
                        Text("Saved outfits show up here.").font(.footnote).foregroundStyle(Theme.muted)
                    }
                    ForEach(store.outfits) { o in
                        let items = o.itemIds.compactMap { store.item($0) }.sorted { order($0.category) < order($1.category) }
                        OutfitCard(title: o.title.isEmpty ? "Outfit" : o.title, occasion: o.occasion.isEmpty ? o.mode.rawValue : o.occasion, reason: o.reason, items: items,
                                   saved: o.isFavorite, onSave: { Task { await store.toggleFavorite(o) } },
                                   onPreview: { preview = PreviewTarget(items: items) })
                            .contextMenu { Button("Delete", role: .destructive) { Task { await store.delete(o) } } }
                    }
                }
                .padding(.horizontal, 24).padding(.bottom, 60)
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $preview) { PreviewView(items: $0.items) }
        }
    }
}
