import SwiftUI
import PhotosUI

struct BuyView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var draft = Draft()
    @State private var link = ""
    @State private var pick: PhotosPickerItem?
    @State private var camera = false
    @State private var photo: UIImage?
    @State private var result: BuyResult?
    @State private var ideas: BuyIdeas?
    @State private var busy = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button { camera = true } label: { Label("Take a photo", systemImage: "camera") }
                    PhotosPicker(selection: $pick, matching: .images) { Label("Choose from gallery", systemImage: "photo") }
                    HStack {
                        Image(systemName: "link").foregroundStyle(Theme.muted)
                        TextField("Product link (optional)", text: $link).textInputAutocapitalization(.never).keyboardType(.URL).autocorrectionDisabled()
                        if !link.isEmpty { Button("Fetch") { Task { await fetch() } }.disabled(busy) }
                    }
                } header: { Text("Something you are considering") }
                if !draft.name.isEmpty {
                    Section("Detected") {
                        Text(draft.name).font(.system(size: 15, weight: .semibold))
                        Text([draft.category.singular, draft.primaryColor].filter { !$0.isEmpty }.joined(separator: " · ")).font(.footnote).foregroundStyle(Theme.muted)
                    }
                }
                Section {
                    Button { Task { await check() } } label: {
                        HStack { Text("Check it"); if busy { Spacer(); ProgressView() } }
                    }.disabled(busy || draft.name.trimmingCharacters(in: .whitespaces).isEmpty)
                    if let errorText { Text(errorText).font(.footnote).foregroundStyle(.red) }
                }
                if let result { resultSection(result) }
                if let ideas {
                    ideaSection("Worth buying", ideas.buy, tint: Theme.accent)
                    ideaSection("Skip, you already have these", ideas.skip, tint: Theme.camel)
                }
            }
            .scrollContentBackground(.hidden).background(Theme.bg)
            .navigationTitle("Buy or skip").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .task { ideas = try? await store.api.buyIdeas() }
            .onChange(of: pick) { _, p in
                Task {
                    guard let d = try? await p?.loadTransferable(type: Data.self), let img = UIImage(data: d) else { return }
                    await read(img)
                }
            }
            .fullScreenCover(isPresented: $camera) { CameraPicker { img in Task { await read(img) } }.ignoresSafeArea() }
        }
    }

    private func resultSection(_ r: BuyResult) -> some View {
        Section("Verdict") {
            HStack {
                Text(r.verdict.uppercased()).font(.system(size: 13, weight: .bold))
                    .foregroundStyle(r.verdict == "buy" ? Theme.onAccent : Theme.ink)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(r.verdict == "buy" ? Theme.accent : r.verdict == "skip" ? Theme.camel.opacity(0.35) : Theme.surface, in: Capsule())
                Text("\(r.unlocked) new outfits").font(.system(size: 14, weight: .semibold))
            }
            Text(r.reason).font(.footnote).foregroundStyle(Theme.muted)
            ForEach(r.duplicates, id: \.self) { id in
                if let it = store.item(id) { Label("Similar: \(it.name)", systemImage: "square.on.square").font(.footnote) }
            }
            ForEach(Array(r.examples.enumerated()), id: \.offset) { _, ids in
                Text("With " + ids.compactMap { store.item($0)?.name }.joined(separator: ", ")).font(.footnote).foregroundStyle(Theme.muted)
            }
        }
    }

    private func ideaSection(_ title: String, _ list: [BuyIdea], tint: Color) -> some View {
        Section(title) {
            if list.isEmpty { Text("Nothing here.").font(.footnote).foregroundStyle(Theme.muted) }
            ForEach(list) { idea in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(idea.name).font(.system(size: 15, weight: .semibold))
                        Spacer()
                        if idea.verdict == "buy" { Text("+\(idea.unlocked)").font(.system(size: 13, weight: .bold)).foregroundStyle(tint) }
                    }
                    Text(idea.reason).font(.caption).foregroundStyle(Theme.muted)
                }
            }
        }
    }

    private func fetch() async {
        busy = true; errorText = nil; defer { busy = false }
        do {
            let s = try await store.api.importLink(link)
            draft.apply(s); draft.source = .link; draft.sourceUrl = link
        } catch let e as APIError where e.status == 422 {
            errorText = "That page blocked reading. Fill the fields by hand."
        } catch { errorText = error.localizedDescription }
    }

    private func read(_ img: UIImage) async {
        busy = true; errorText = nil; defer { busy = false }
        photo = VisionKit2.upright(img)
        let text = await VisionKit2.ocr(img)
        do {
            if let data = photo?.jpegData(compressionQuality: 0.8) { draft.apply(try await store.api.analyze(images: [data], ocr: text)) }
            if draft.name.isEmpty { draft.name = "Item" }
            await check()
        } catch { errorText = error.localizedDescription }
    }

    private func check() async {
        busy = true; errorText = nil; defer { busy = false }
        do { result = try await store.api.evaluate(draft) } catch { errorText = error.localizedDescription }
    }
}
