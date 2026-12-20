import SwiftUI
import PhotosUI

struct AddItemView: View {
    var initialLink: String?
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var draft = Draft()
    @State private var photoPick: PhotosPickerItem?
    @State private var tagPick: PhotosPickerItem?
    @State private var shotPick: PhotosPickerItem?
    @State private var rawPhoto: UIImage?
    @State private var cutout: UIImage?
    @State private var tagImage: UIImage?
    @State private var tagText = ""
    @State private var shot: UIImage?
    @State private var link = ""
    @State private var busy = false
    @State private var errorText: String?
    @State private var note: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    preview
                    PhotosPicker(selection: $photoPick, matching: .images) { Label("Item photo", systemImage: "photo") }
                    PhotosPicker(selection: $tagPick, matching: .images) {
                        Label(tagImage == nil ? "Tag photo (reads the label)" : "Tag photo added", systemImage: "tag")
                    }
                    PhotosPicker(selection: $shotPick, matching: .images) {
                        Label(shot == nil ? "Screenshot from gallery" : "Screenshot added", systemImage: "rectangle.on.rectangle")
                    }
                    HStack {
                        Image(systemName: "link").foregroundStyle(Theme.muted)
                        TextField("Product link", text: $link).textInputAutocapitalization(.never).keyboardType(.URL).autocorrectionDisabled()
                        if !link.isEmpty { Button("Fetch") { Task { await fetchLink() } }.disabled(busy) }
                    }
                } header: { Text("Sources") } footer: {
                    Text("Combine any of these. Fields merge, and everything stays editable.")
                }
                Section {
                    Button { Task { await analyze() } } label: {
                        HStack { Text("Auto-fill from photos"); if busy { Spacer(); ProgressView() } }
                    }.disabled(busy || (rawPhoto == nil && tagImage == nil && shot == nil))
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
            .onChange(of: tagPick) { _, p in Task { await loadTag(p) } }
            .onChange(of: shotPick) { _, p in Task { await loadShot(p) } }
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
        busy = true; defer { busy = false }
        rawPhoto = VisionKit2.upright(img)
        cutout = await VisionKit2.cutout(img)
        if draft.source == .photo { draft.source = .photo }
    }

    private func loadTag(_ p: PhotosPickerItem?) async {
        guard let img = await image(from: p) else { return }
        busy = true; defer { busy = false }
        tagImage = VisionKit2.upright(img, maxSide: 2000)
        tagText = await VisionKit2.ocr(img)
        note = tagText.isEmpty ? "No text found on the tag." : "Tag text read on device."
    }

    private func loadShot(_ p: PhotosPickerItem?) async {
        guard let img = await image(from: p) else { return }
        shot = VisionKit2.upright(img, maxSide: 2000)
    }

    private func analyze() async {
        busy = true; errorText = nil; defer { busy = false }
        let api = store.api
        do {
            if rawPhoto != nil || tagImage != nil {
                let images = [rawPhoto, tagImage].compactMap { $0?.jpegData(compressionQuality: 0.8) }
                let s = try await api.analyze(images: images, ocr: tagText)
                draft.apply(s)
                if tagImage != nil { draft.source = .tag }
            }
            if let shot, let data = shot.jpegData(compressionQuality: 0.8) {
                let s = try await api.importScreenshot(data)
                draft.apply(s)
                if cutout == nil {
                    let region = s.bbox.map { VisionKit2.crop(shot, $0) } ?? shot
                    cutout = await VisionKit2.cutout(region)
                }
                draft.source = .screenshot
            }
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
            errorText = "That page blocked reading. Share a screenshot of the product instead."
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
