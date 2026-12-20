import SwiftUI

enum Tab: String, CaseIterable {
    case closet = "Closet", outfits = "Outfits", lookbook = "Lookbook", settings = "Settings"
    var symbol: String {
        switch self {
        case .closet: "tshirt"
        case .outfits: "sparkles"
        case .lookbook: "book.closed"
        case .settings: "gearshape"
        }
    }
}

@main
struct ClosetApp: App {
    @State private var store = Store()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .onChange(of: phase) { _, new in
                    if new == .active { store.checkShared() }
                }
        }
    }
}

struct RootView: View {
    @Environment(Store.self) private var store
    @State private var tab: Tab = .closet

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.bg.ignoresSafeArea()
            Group {
                switch tab {
                case .closet: ClosetView()
                case .outfits: OutfitsView()
                case .lookbook: LookbookView()
                case .settings: SettingsView()
                }
            }
            .safeAreaPadding(.bottom, 84)
            if tab == .closet {
                VStack(spacing: 12) {
                    fab("cart") { store.buying = true }
                    fab("plus") { store.adding = true }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(.trailing, 24).padding(.bottom, 96)
            }
            TabBar(tab: $tab)
        }
        .onChange(of: store.pendingLink) { _, new in
            if new != nil { tab = .closet }
        }
    }
}

private func fab(_ symbol: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Image(systemName: symbol).font(.system(size: 22, weight: .semibold)).foregroundStyle(Theme.onAccent)
            .frame(width: 53, height: 53).background(Theme.accent, in: Circle()).shadow(color: .black.opacity(0.16), radius: 6, y: 4)
    }
}

struct TabBar: View {
    @Binding var tab: Tab

    var body: some View {
        HStack(spacing: 1) {
            ForEach(Tab.allCases, id: \.self) { t in
                Button { tab = t } label: {
                    VStack(spacing: 1) {
                        Image(systemName: t.symbol).font(.system(size: 18))
                        Text(t.rawValue).font(.system(size: 10, weight: tab == t ? .semibold : .medium))
                    }
                    .foregroundStyle(tab == t ? Theme.accent : Theme.muted)
                    .frame(width: 85, height: 49)
                    .background(tab == t ? Theme.wash : .clear, in: Capsule())
                }.buttonStyle(.plain)
            }
        }
        .padding(5)
        .background(Theme.glass, in: Capsule())
        .overlay(Capsule().stroke(Theme.line))
        .padding(.bottom, 4)
    }
}
