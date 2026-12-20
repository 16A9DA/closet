import SwiftUI

struct SettingsView: View {
    @Environment(Store.self) private var store
    @State private var profile = StyleProfile()
    @State private var fits = ""
    @State private var colors = ""
    @State private var occasions = ""
    @State private var status: String?
    @State private var apiKey = Claude.key

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("sk-ant-...", text: $apiKey).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Save key") { Claude.key = apiKey; status = Claude.ready ? "Key saved." : "Key cleared." }
                } header: { Text("Claude") } footer: {
                    Text("Used on this phone only. Turns on AI outfit ranking and reading photos, tags and screenshots.")
                }
                if let status { Text(status).font(.footnote).foregroundStyle(Theme.muted) }
                Section("Style profile") {
                    TextField("Preferred fits (comma separated)", text: $fits)
                    TextField("Favorite colors", text: $colors)
                    TextField("Occasions", text: $occasions)
                    Button("Save profile") { Task { await saveProfile() } }
                }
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

    private func saveProfile() async {
        let p = StyleProfile(preferredFits: list(fits), favoriteColors: list(colors), occasions: list(occasions))
        store.saveProfile(p); status = "Profile saved."
    }

}
