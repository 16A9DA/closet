import SwiftUI

struct OutfitsView: View {
    @Environment(Store.self) private var store
    @State private var filter: Category?
    @State private var selected: Item?
    @State private var weatherOpen = false

    private var shown: [Item] { store.items.filter { filter == nil || $0.category == filter } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 11) {
                    PageHeader(eyebrowText: "TAP A PIECE TO STYLE IT", title: "Outfits").padding(.top, 12)
                    Button { weatherOpen = true } label: {
                        Label("Dress for today's weather", systemImage: "cloud.sun").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.accent)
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
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                        ForEach(shown) { item in
                            Button { selected = item } label: { ItemCard(item: item) }.buttonStyle(.plain)
                        }
                    }
                    if store.items.isEmpty {
                        Text("Add pieces in Closet first. Then tap one here to see outfits around it.").font(.footnote).foregroundStyle(Theme.muted).padding(.top, 20)
                    }
                }
                .padding(.horizontal, 24).padding(.bottom, 60)
            }
            .navigationDestination(item: $selected) { SuggestionsView(anchor: $0) }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $weatherOpen) { WeatherView() }
        }
    }
}
