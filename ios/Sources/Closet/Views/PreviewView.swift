import SwiftUI
import PhotosUI

struct PreviewView: View {
    @State var items: [Item]
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var mode = 0
    @State private var bodyPick: PhotosPickerItem?
    @State private var body_: UIImage? = PreviewView.loadBody()
    @State private var landmarks: BodyLandmarks = .fallback
    @State private var swapping: Category?
    private let service: VirtualTryOnService = PoseOverlayTryOn()

    private static var bodyURL: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("body.jpg") }
    private static func loadBody() -> UIImage? { UIImage(contentsOfFile: bodyURL.path) }

    private var sorted: [Item] { items.sorted { order($0.category) < order($1.category) } }

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                Picker("", selection: $mode) { Text("Flat lay").tag(0); Text("On me").tag(1) }.pickerStyle(.segmented).padding(.horizontal, 24)
                Group {
                    if mode == 0 { flatLay } else { onMe }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.photo, in: RoundedRectangle(cornerRadius: 20)).padding(.horizontal, 24)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(sorted) { it in
                            Button { swapping = it.category } label: {
                                Label("Swap \(it.category.singular.lowercased())", systemImage: "arrow.triangle.2.circlepath")
                                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.accent)
                                    .padding(.horizontal, 12).padding(.vertical, 8).background(Theme.wash, in: Capsule())
                            }.buttonStyle(.plain)
                        }
                    }.padding(.horizontal, 24)
                }
            }
            .padding(.bottom, 12)
            .background(Theme.bg)
            .navigationTitle("Preview").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .onChange(of: bodyPick) { _, p in Task { await setBody(p) } }
            .task(id: body_?.size.width) { await relayout() }
            .sheet(item: $swapping) { cat in
                SlotPicker(slot: cat, fixed: items.filter { $0.category != cat }.map(\.id)) { id in
                    if let new = store.item(id), let idx = items.firstIndex(where: { $0.category == cat }) { items[idx] = new }
                }
            }
        }
    }

    private var flatLay: some View {
        let cols = [GridItem(.flexible()), GridItem(.flexible())]
        return ScrollView {
            LazyVGrid(columns: cols, spacing: 8) {
                ForEach(sorted) { it in ItemImage(item: it).frame(height: 150).padding(6) }
            }.padding(12)
        }
    }

    private var onMe: some View {
        Group {
            if let body_ {
                GeometryReader { geo in
                    let fit = fitted(body_.size, in: geo.size)
                    ZStack(alignment: .topLeading) {
                        Image(uiImage: body_).resizable().scaledToFit().frame(width: geo.size.width, height: geo.size.height)
                        ForEach(sorted.reversed()) { it in
                            let f = landmarks.frame(for: it.category, in: fit.size)
                            ItemImage(item: it).frame(width: f.width, height: f.height)
                                .position(x: fit.origin.x + f.midX, y: fit.origin.y + f.midY)
                                .opacity(it.category == .outerwear ? 0.92 : 1)
                        }
                    }
                }
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "figure.stand").font(.system(size: 48)).foregroundStyle(Theme.muted)
                    Text("Add a full-body photo to see this outfit on you.").font(.footnote).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                }.padding()
            }
            PhotosPicker(selection: $bodyPick, matching: .images) {
                Label(body_ == nil ? "Choose body photo" : "Change photo", systemImage: "person.crop.rectangle")
                    .font(.system(size: 12, weight: .semibold)).padding(8).background(.ultraThinMaterial, in: Capsule())
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom).padding(10)
        }
    }

    private func fitted(_ image: CGSize, in box: CGSize) -> CGRect {
        let s = min(box.width / image.width, box.height / image.height)
        let size = CGSize(width: image.width * s, height: image.height * s)
        return CGRect(x: (box.width - size.width) / 2, y: (box.height - size.height) / 2, width: size.width, height: size.height)
    }

    private func setBody(_ p: PhotosPickerItem?) async {
        guard let p, let data = try? await p.loadTransferable(type: Data.self), let img = UIImage(data: data) else { return }
        let up = VisionKit2.upright(img, maxSide: 1600)
        try? up.jpegData(compressionQuality: 0.85)?.write(to: PreviewView.bodyURL)
        body_ = up
    }

    private func relayout() async {
        if case .overlay(let l) = await service.render(items: items, bodyPhoto: body_) { landmarks = l }
    }
}
