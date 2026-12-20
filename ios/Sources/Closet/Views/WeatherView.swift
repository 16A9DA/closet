import SwiftUI

struct WeatherView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var result: WeatherSuggest?
    @State private var manualTemp = ""
    @State private var busy = false
    @State private var errorText: String?
    @State private var preview: PreviewTarget?
    @State private var location = LocationService()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("DRESSED FOR THE DAY").eyebrow().tracking(1.65)
                        Text(result?.weather.summary ?? "Today's weather").font(.system(size: 31, weight: .semibold)).tracking(-0.95).foregroundStyle(Theme.ink)
                        Text("Your location is used once for the forecast. It is not stored.").font(.system(size: 13)).foregroundStyle(Theme.muted)
                    }
                    PrimaryButton(title: busy ? "Checking..." : "Use my location", symbol: "location", disabled: busy) { Task { await byLocation() } }
                    HStack {
                        TextField("Or type a temperature in C", text: $manualTemp).keyboardType(.numbersAndPunctuation)
                            .padding(12).background(Theme.surface, in: RoundedRectangle(cornerRadius: 12))
                        Button("Go") { Task { await byTemp() } }.disabled(Double(manualTemp) == nil || busy)
                    }
                    if let errorText { Text(errorText).font(.footnote).foregroundStyle(.red) }
                    if let result {
                        if !result.aiRanked { Text(Claude.ready ? "Claude was unavailable. Ranked by rules." : "Add your Claude key in Settings for AI ranking.").font(.footnote).foregroundStyle(Theme.muted) }
                        ForEach(Array(result.outfits.enumerated()), id: \.element.id) { index, o in
                            let items = o.itemIds.compactMap { store.item($0) }.sorted { order($0.category) < order($1.category) }
                            OutfitCard(title: o.title, occasion: String(format: "%02d  /  %@", index + 1, o.occasion), reason: o.reason, items: items,
                                       saved: store.savedSignature(o.itemIds),
                                       onSave: { Task { try? await store.save(OutfitDraft(itemIds: o.itemIds, mode: o.mode, title: o.title, occasion: o.occasion, reason: o.reason)) } },
                                       onPreview: { preview = PreviewTarget(items: items) })
                        }
                        if result.outfits.isEmpty { Text("Not enough pieces yet.").font(.footnote).foregroundStyle(Theme.muted) }
                    }
                }
                .padding(.horizontal, 24).padding(.bottom, 24)
            }
            .background(Theme.bg)
            .navigationTitle("Weather").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .sheet(item: $preview) { PreviewView(items: $0.items) }
        }
    }

    private func byLocation() async {
        busy = true; errorText = nil; defer { busy = false }
        do {
            let c = try await location.current()
            result = try await store.api.weatherSuggest(lat: c.latitude, lon: c.longitude, tempC: nil)
        } catch let e as APIError { errorText = e.localizedDescription }
        catch { errorText = "No location. Allow it in Settings, or type a temperature." }
    }

    private func byTemp() async {
        guard let t = Double(manualTemp) else { return }
        busy = true; errorText = nil; defer { busy = false }
        do { result = try await store.api.weatherSuggest(lat: nil, lon: nil, tempC: t) } catch { errorText = error.localizedDescription }
    }
}
