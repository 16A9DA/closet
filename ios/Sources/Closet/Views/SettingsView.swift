import SwiftUI

struct SettingsView: View {
    @Environment(Store.self) private var store
    @State private var baseURL = Config.baseURL
    @State private var token = Config.token
    @State private var profile = StyleProfile()
    @State private var fits = ""
    @State private var colors = ""
    @State private var occasions = ""
    @State private var status: String?
    @State private var seeding = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("http://localhost:8000", text: $baseURL).textInputAutocapitalization(.never).keyboardType(.URL).autocorrectionDisabled()
                    SecureField("Bearer token (optional)", text: $token)
                    Button("Save and test connection") { Task { await test() } }
                    if let status { Text(status).font(.footnote).foregroundStyle(Theme.muted) }
                } header: { Text("Backend") } footer: {
                    Text("Simulator: http://localhost:8000. On an iPhone use your Mac's LAN IP, for example http://192.168.1.20:8000.")
                }
                Section("Style profile") {
                    TextField("Preferred fits (comma separated)", text: $fits)
                    TextField("Favorite colors", text: $colors)
                    TextField("Occasions", text: $occasions)
                    Button("Save profile") { Task { await saveProfile() } }
                }
                #if DEBUG
                Section("Debug") {
                    Button(seeding ? "Loading..." : "Load sample wardrobe") { Task { await seed() } }.disabled(seeding)
                }
                #endif
            }
            .scrollContentBackground(.hidden).background(Theme.bg)
            .navigationTitle("Settings")
            .onAppear {
                fits = store.profile.preferredFits.joined(separator: ", ")
                colors = store.profile.favoriteColors.joined(separator: ", ")
                occasions = store.profile.occasions.joined(separator: ", ")
            }
        }
    }

    private func list(_ s: String) -> [String] { s.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }

    private func test() async {
        Config.baseURL = baseURL.trimmingCharacters(in: .whitespaces)
        Config.token = token
        do {
            try await store.api.health()
            await store.refresh()
            status = store.error == nil ? "Connected. \(store.items.count) items." : "Reachable, but: \(store.error ?? "")"
        } catch { status = "Failed: \(error.localizedDescription)" }
    }

    private func saveProfile() async {
        let p = StyleProfile(preferredFits: list(fits), favoriteColors: list(colors), occasions: list(occasions))
        do { try await store.api.saveProfile(p); store.profile = p; status = "Profile saved." } catch { status = error.localizedDescription }
    }

    private func seed() async {
        seeding = true; defer { seeding = false }
        do { try await Seed.load(into: store); status = "Loaded \(store.items.count) items." } catch { status = error.localizedDescription }
    }
}
