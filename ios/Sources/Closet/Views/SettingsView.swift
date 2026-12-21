import SwiftUI

struct SettingsView: View {
    @Environment(Store.self) private var store
    @State private var profile = StyleProfile()
    @State private var fits = ""
    @State private var colors = ""
    @State private var occasions = ""
    @State private var status: String?
    @State private var apiKey = Claude.key
    @State private var rereading = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("sk-ant-...", text: $apiKey).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Save key") { Claude.key = apiKey; status = Claude.ready ? "Key saved." : "Key cleared." }
                } header: { Text("Claude") } footer: {
                    Text("Used on this phone only. Turns on AI outfit ranking and reading photos, tags and screenshots.")
                }
                Section {
                    Button(rereading ? "Reading..." : "Re-read all items") {
                        Task {
                            rereading = true; defer { rereading = false }
                            let n = await store.rereadAll { i, total in status = "Reading \(i + 1) of \(total)..." }
                            status = n == 0 ? "Nothing was read. Check your Claude key." : "Re-read \(n) items."
                        }
                    }.disabled(rereading || !Claude.ready)
                } footer: { Text("Claude re-reads every saved photo with the latest stylist criteria and updates type, fit, pattern, design details, formality and warmth. Name, color, brand and size stay. Replaces those fields if you edited them by hand.") }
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
