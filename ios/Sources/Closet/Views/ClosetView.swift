import SwiftUI

struct ClosetView: View {
    @Environment(Store.self) private var store
    @State private var filter: Category?
    @State private var adding = false
    @State private var buying = false
    @State private var selected: Item?

    private var shown: [Item] { store.items.filter { filter == nil || $0.category == filter } }
    private var summary: String {
        Category.allCases.compactMap { c in store.counts(c) > 0 ? "\(store.counts(c)) \(c.plural.lowercased())" : nil }.joined(separator: " · ")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 11) {
                    PageHeader(eyebrowText: "PERSONAL WARDROBE", title: "Closet").padding(.top, 12)
                    HStack(alignment: .top) {
                        Text(summary).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.muted)
                        Spacer(minLength: 8)
                        Text("\(store.items.count) pieces").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.accent)
                            .padding(.horizontal, 10).padding(.vertical, 6).background(Theme.wash, in: Capsule())
                    }
                    Button { buying = true } label: {
                        Label("Should I buy something?", systemImage: "cart").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.accent)
                            .padding(.horizontal, 12).padding(.vertical, 7).background(Theme.wash, in: Capsule())
                    }.buttonStyle(.plain)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 3) {
                            CategoryChip(label: "All", selected: filter == nil) { filter = nil }
                            ForEach(Category.allCases.filter { store.counts($0) > 0 }) { c in
                                CategoryChip(label: c.plural, selected: filter == c) { filter = c }
                            }
                        }
                    }
                    if let e = store.error, store.items.isEmpty {
                        Text("Backend unreachable: \(e)").font(.footnote).foregroundStyle(Theme.muted)
                    }
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                        ForEach(shown) { item in
                            Button { selected = item } label: { ItemCard(item: item) }.buttonStyle(.plain)
                        }
                    }
                    if store.items.isEmpty && store.error == nil {
                        Text("Nothing here yet. Tap + to add a piece, or load the sample wardrobe in Settings.").font(.footnote).foregroundStyle(Theme.muted).padding(.top, 20)
                    }
                }
                .padding(.horizontal, 24).padding(.bottom, 60)
            }
            .refreshable { await store.refresh() }
            .overlay(alignment: .bottomTrailing) {
                Button { adding = true } label: {
                    Image(systemName: "plus").font(.system(size: 22, weight: .semibold)).foregroundStyle(Theme.onAccent)
                        .frame(width: 53, height: 53).background(Theme.accent, in: Circle()).shadow(color: .black.opacity(0.16), radius: 6, y: 4)
                }.padding(.trailing, 24).padding(.bottom, 8)
            }
            .navigationDestination(item: $selected) { ItemDetailView(itemId: $0.id) }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $adding) { AddItemView() }
            .sheet(isPresented: $buying) { BuyView() }
            .sheet(isPresented: Binding(get: { store.pendingLink != nil }, set: { if !$0 { store.pendingLink = nil } })) {
                AddItemView(initialLink: store.pendingLink)
            }
        }
    }
}
