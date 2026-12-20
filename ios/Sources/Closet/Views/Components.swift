import SwiftUI

struct ItemImage: View {
    let item: Item
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                Image(systemName: item.category.symbol).font(.largeTitle).foregroundStyle(Theme.muted.opacity(0.5))
            }
        }
        .task(id: item.imagePath) {
            image = ImageStore.shared.cached(item.imagePath)
            if image == nil { image = await ImageStore.shared.load(item) }
        }
    }
}

struct ItemCard: View {
    let item: Item

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ItemImage(item: item)
                .padding(.horizontal, 20).padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .frame(height: 132)
                .background(Theme.photo, in: RoundedRectangle(cornerRadius: 16))
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                Text(item.category.plural.uppercased()).font(.system(size: 9, weight: .semibold)).tracking(1.1).foregroundStyle(Theme.muted)
            }.padding(.horizontal, 2)
        }
    }
}

struct CategoryChip: View {
    let label: String
    let selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label).font(.system(size: 13, weight: .medium))
                .foregroundStyle(selected ? Theme.onAccent : Theme.ink)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(selected ? Theme.accent : Theme.surface, in: Capsule())
        }.buttonStyle(.plain)
    }
}

struct TagPill: View {
    let value: String
    var showsChevron = true

    var body: some View {
        HStack(spacing: 7) {
            Text(value).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.ink)
            if showsChevron { Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(Theme.muted) }
        }
        .padding(.horizontal, 11).padding(.vertical, 7)
        .background(Theme.surface, in: Capsule())
        .overlay(Capsule().stroke(Theme.line))
    }
}

struct SlotRow: View {
    let category: Category
    let item: Item?
    var pinned = false
    var onTap: () -> Void
    var onClear: (() -> Void)?

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Group {
                    if let item { ItemImage(item: item).padding(6) } else { Image(systemName: "plus").foregroundStyle(Theme.muted) }
                }
                .frame(width: 64, height: 64)
                .background(Theme.photo, in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 2) {
                    Text(category.singular.uppercased()).eyebrow()
                    Text(item?.name ?? "Choose \(category.singular.lowercased())").font(.system(size: 15, weight: .semibold)).foregroundStyle(item == nil ? Theme.muted : Theme.ink)
                }
                Spacer()
                if item != nil, let onClear {
                    Button(action: onClear) { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.muted) }.buttonStyle(.plain)
                }
            }
            .padding(10)
            .background(pinned ? Theme.wash : Theme.raised, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(pinned ? Theme.accent : Theme.line))
        }.buttonStyle(.plain)
    }
}

struct OutfitCard: View {
    let title: String
    let occasion: String
    let reason: String
    let items: [Item]
    var pinnedIds: Set<String> = []
    var saved: Bool
    var onSave: () -> Void
    var onPreview: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 21, weight: .semibold)).foregroundStyle(Theme.ink)
                    Text(occasion.uppercased()).eyebrow().tracking(1.15)
                }
                Spacer()
                Button(action: onSave) {
                    Image(systemName: saved ? "heart.fill" : "heart").foregroundStyle(saved ? Theme.accent : Theme.ink)
                        .frame(width: 38, height: 38).background(Theme.surface, in: Circle())
                }.buttonStyle(.plain)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(items) { item in
                        let pinned = pinnedIds.contains(item.id)
                        ItemImage(item: item).padding(6)
                            .frame(width: 77, height: 108)
                            .background(pinned ? Theme.wash : .clear, in: RoundedRectangle(cornerRadius: 9))
                            .overlay(RoundedRectangle(cornerRadius: 9).stroke(pinned ? Theme.accent : .clear))
                            .overlay(alignment: .topTrailing) {
                                if pinned { Image(systemName: "pin.fill").font(.system(size: 8)).foregroundStyle(Theme.onAccent).frame(width: 19, height: 19).background(Theme.accent, in: Circle()).padding(3) }
                            }
                    }
                }.padding(5)
            }
            .background(Theme.photo, in: RoundedRectangle(cornerRadius: 13))
            if !reason.isEmpty {
                Label(reason, systemImage: "sparkle").font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.muted).labelStyle(.titleAndIcon)
            }
            Button(action: onPreview) {
                HStack(spacing: 7) {
                    Text("Preview on me").font(.system(size: 13, weight: .semibold))
                    Image(systemName: "arrow.right").font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(Theme.accent).frame(maxWidth: .infinity).frame(height: 36)
                .background(Theme.wash, in: Capsule())
            }.buttonStyle(.plain)
        }
        .padding(12)
        .background(Theme.raised, in: RoundedRectangle(cornerRadius: 21))
        .overlay(RoundedRectangle(cornerRadius: 21).stroke(Theme.line))
    }
}

struct CircleButton: View {
    let symbol: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.ink)
                .frame(width: 39, height: 39).background(Theme.surface, in: Circle())
        }.buttonStyle(.plain)
    }
}

struct PrimaryButton: View {
    let title: String
    var symbol: String?
    var disabled = false
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol { Image(systemName: symbol) }
                Text(title).font(.system(size: 16, weight: .semibold))
            }
            .foregroundStyle(Theme.onAccent).frame(maxWidth: .infinity).frame(height: 52)
            .background(Theme.accent.opacity(disabled ? 0.5 : 1), in: Capsule())
        }.buttonStyle(.plain).disabled(disabled)
    }
}

struct PageHeader: View {
    let eyebrowText: String
    let title: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(eyebrowText).eyebrow().tracking(2)
            Text(title).font(.system(size: 42, weight: .semibold)).tracking(-1.9).foregroundStyle(Theme.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
