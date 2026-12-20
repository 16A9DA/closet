import SwiftUI
import PhotosUI

struct AddItemView: View {
    var initialLink: String?
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var draft = Draft()
    @State private var photoPick: PhotosPickerItem?
    @State private var camera = false
    @State private var rawPhoto: UIImage?
    @State private var cutout: UIImage?
    @State private var tagText = ""
    @State private var link = ""
    @State private var busy = false
    @State private var errorText: String?
    @State private var note: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    preview
                    Button { camera = true } label: { Label("Take a photo", systemImage: "camera") }
                    PhotosPicker(selection: $photoPick, matching: .images) { Label("Choose from gallery", systemImage: "photo") }
                    HStack {
                        Image(systemName: "link").foregroundStyle(Theme.muted)
                        TextField("Product link", text: $link).textInputAutocapitalization(.never).keyboardType(.URL).autocorrectionDisabled()
                        if !link.isEmpty { Button("Fetch") { Task { await fetchLink() } }.disabled(busy) }
                    }
                } header: { Text("Add from") } footer: {
                    Text(Claude.ready ? "Claude fills in the details. Everything stays editable." : "Add your Claude key in Settings to auto fill details.")
                }
                Section {
                    Button { Task { await analyze() } } label: {
                        HStack { Text("Auto-fill from photos"); if busy { Spacer(); ProgressView() } }
                    }.disabled(busy || rawPhoto == nil || !Claude.ready)
                    if let note { Text(note).font(.footnote).foregroundStyle(Theme.muted) }
                    if let errorText { Text(errorText).font(.footnote).foregroundStyle(.red) }
                }
                DraftSections(draft: $draft)
            }
            .scrollContentBackground(.hidden).background(Theme.bg)
            .navigationTitle("Add item").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }.disabled(busy || draft.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onChange(of: photoPick) { _, p in Task { await loadPhoto(p) } }
            .fullScreenCover(isPresented: $camera) {
                CameraPicker { img in Task { await loadImage(img) } }.ignoresSafeArea()
            }
            .task {
                if let initialLink, link.isEmpty {
                    link = initialLink
                    await fetchLink()
                }
            }
        }
    }

    private var preview: some View {
        ZStack {
            if let cutout { Image(uiImage: cutout).resizable().scaledToFit().padding(16) }
            else { Image(systemName: "tshirt").font(.largeTitle).foregroundStyle(Theme.muted.opacity(0.5)) }
        }
        .frame(maxWidth: .infinity).frame(height: 200)
        .background(Theme.photo, in: RoundedRectangle(cornerRadius: 16))
        .listRowInsets(EdgeInsets())
    }

    private func image(from pick: PhotosPickerItem?) async -> UIImage? {
        guard let pick, let data = try? await pick.loadTransferable(type: Data.self) else { return nil }
        return UIImage(data: data)
    }

    private func loadPhoto(_ p: PhotosPickerItem?) async {
        guard let img = await image(from: p) else { return }
        await loadImage(img)
    }

    private func loadImage(_ img: UIImage) async {
        busy = true
        rawPhoto = VisionKit2.upright(img)
        cutout = await VisionKit2.cutout(img)
        tagText = await VisionKit2.ocr(img)
        busy = false
        if Claude.ready { await analyze() }
    }

    private func analyze() async {
        guard let raw = rawPhoto, let data = raw.jpegData(compressionQuality: 0.8) else { return }
        busy = true; errorText = nil; defer { busy = false }
        do {
            let sug = try await store.api.analyze(images: [data], ocr: tagText)
            draft.apply(sug)
            note = "Filled what could be read. Check the fields below."
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func fetchLink() async {
        busy = true; errorText = nil; defer { busy = false }
        do {
            let s = try await store.api.importLink(link)
            draft.apply(s)
            draft.source = .link
            draft.sourceUrl = link
            if cutout == nil, let u = s.imageUrl, let url = URL(string: u), let (data, _) = try? await URLSession.shared.data(from: url), let img = UIImage(data: data) {
                cutout = await VisionKit2.cutout(img)
            }
            note = "Link read. Check the fields below."
        } catch let e as APIError where e.status == 422 {
            errorText = "That page blocked reading. Take a photo or pick one from the gallery instead."
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func save() async {
        busy = true; errorText = nil; defer { busy = false }
        do {
            _ = try await store.add(draft, image: cutout)
            dismiss()
        } catch {
            errorText = error.localizedDescription
        }
    }
}

struct DraftSections: View {
    @Binding var draft: Draft
    private let seasons = ["spring", "summer", "autumn", "winter", "all"]

    var body: some View {
        Section("Basics") {
            TextField("Name", text: $draft.name)
            Picker("Category", selection: $draft.category) { ForEach(Category.allCases) { Text($0.singular).tag($0) } }
            TextField("Subtype (e.g. chinos, derby)", text: $draft.subtype)
            TextField("Color", text: $draft.primaryColor)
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
