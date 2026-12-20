import SwiftUI

struct ItemDetailView: View {
    let itemId: String
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var confirmDelete = false
    @State private var building: Item?
    @State private var errorText: String?

    var body: some View {
        if let item = store.item(itemId) {
            let position = (store.items.firstIndex(of: item) ?? 0) + 1
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ZStack {
                        ItemImage(item: item).padding(.horizontal, 40).padding(.vertical, 28)
                    }
                    .frame(maxWidth: .infinity).frame(height: 306)
                    .background(Theme.photo, in: RoundedRectangle(cornerRadius: 20))
                    .overlay(alignment: .topLeading) {
                        Text(item.category.plural.uppercased()).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.ink)
                            .padding(.horizontal, 10).padding(.vertical, 6).background(Theme.raised, in: Capsule()).padding(13)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        Text(String(format: "%02d / %02d", position, store.items.count)).eyebrow(Theme.muted).padding(13)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.name).font(.system(size: 29, weight: .semibold)).tracking(-0.95).foregroundStyle(Theme.ink)
                        Text([item.material, "\(item.fit.rawValue) fit"].filter { !$0.isEmpty }.joined(separator: " · ")).font(.system(size: 13)).foregroundStyle(Theme.muted)
                    }
                    Divider().overlay(Theme.line)
                    VStack(spacing: 7) {
                        HStack {
                            Text("ITEM TAGS").eyebrow()
                            Spacer()
                            Text("Tap a tag to edit").font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.muted)
                        }
                        row("Color", item.primaryColor.capitalized)
                        if !item.brand.isEmpty { row("Brand", item.brand) }
                        if !item.size.isEmpty { row("Size", item.size) }
                        row("Fit", item.fit.rawValue.capitalized)
                        row("Formality", "\(item.formality) / 5")
                        if let d = item.details, !d.isEmpty { row("Design", d) }
                        row("Warmth", "\(item.warmth) / 5")
                        row("Season", item.seasons.isEmpty || item.seasons.contains("all") ? "All seasons" : item.seasons.map(\.capitalized).joined(separator: ", "))
                        if !item.sourceUrl.isEmpty { row("Source", item.sourceUrl) }
                    }
                    .contentShape(Rectangle()).onTapGesture { editing = true }
                    if let errorText { Text(errorText).font(.footnote).foregroundStyle(.red) }
                }
                .padding(.horizontal, 24).padding(.top, 8)
            }
            .safeAreaInset(edge: .bottom) {
                PrimaryButton(title: "Build outfits with this", symbol: "sparkles") { building = item }
                    .padding(.horizontal, 24).padding(.vertical, 8).background(Theme.bg)
            }
            .background(Theme.bg)
            .navigationTitle("Item detail").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Edit tags") { editing = true }
                        Button("Delete", role: .destructive) { confirmDelete = true }
                    } label: { Image(systemName: "ellipsis").foregroundStyle(Theme.ink) }
                }
            }
            .confirmationDialog("Delete \(item.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    Task {
                        do { try await store.delete(item); dismiss() } catch { errorText = error.localizedDescription }
                    }
                }
            }
            .sheet(isPresented: $editing) { EditItemView(item: item) }
            .navigationDestination(item: $building) { SuggestionsView(anchor: $0) }
        } else {
            Color.clear
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.ink)
            Spacer()
            TagPill(value: value)
        }
    }
}

struct EditItemView: View {
    let item: Item
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var draft = Draft()
    @State private var errorText: String?
    @State private var reading = false

    var body: some View {
        NavigationStack {
            DraftForm(draft: $draft)
                .navigationTitle(reading ? "Reading design..." : "Edit tags").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            Task {
                                do { try await store.update(item.id, draft); dismiss() } catch { errorText = error.localizedDescription }
                            }
                        }
                    }
                }
                .overlay(alignment: .bottom) { if let errorText { Text(errorText).font(.footnote).foregroundStyle(.red).padding() } }
        }
        .onAppear { draft = Draft(item) }
        .task { await readDesign() }
    }

    private func readDesign() async {
        guard Claude.ready, item.details?.isEmpty ?? true, let img = ImageStore.shared.cached(item.imagePath) else { return }
        let flat = UIGraphicsImageRenderer(size: img.size).image { c in
            UIColor.white.setFill(); c.fill(CGRect(origin: .zero, size: img.size)); img.draw(at: .zero)
        }
        guard let data = flat.jpegData(compressionQuality: 0.8) else { return }
        reading = true; defer { reading = false }
        guard let s = try? await store.api.analyze(images: [data], ocr: ""), let d = s.details, !d.isEmpty else { return }
        draft.details = d
        if let f = s.formality { draft.formality = f }
    }
}

struct DraftForm: View {
    @Binding var draft: Draft

    var body: some View {
        Form { DraftSections(draft: $draft) }
            .scrollContentBackground(.hidden).background(Theme.bg)
    }
}
