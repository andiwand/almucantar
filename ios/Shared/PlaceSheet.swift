import Almucantar
import SwiftUI

/// The place sheet: the place, the switches of the view, and the settings of the app, because all of them
/// describe the view. `first` is a section at the top (the red light at night), `switches` are the ones of the
/// app, and `more` is the page behind the last row.
struct PlaceSheet<First: SwiftUI.View, Switches: SwiftUI.View, More: SwiftUI.View>: SwiftUI.View {
    @ObservedObject var location: LocationProvider
    @ObservedObject var terrain: TerrainHorizon
    @ObservedObject var kept: KeptPlaces
    /// The facts of the day at the place, for example the sunrise and the sunset.
    let facts: [String]
    let moreTitle: String
    /// The color of the switches.
    var accent = SkyColors.yellow
    @ViewBuilder let first: First
    @ViewBuilder let switches: Switches
    @ViewBuilder let more: More

    @AppStorage(Settings.terrainHorizon) private var terrainOn = true
    @Environment(\.dismiss) private var dismiss
    @State private var map: MapStart?

    private enum MapStart: Int, Identifiable {
        case search, map
        var id: Int { rawValue }
    }

    var body: some SwiftUI.View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(location.shortName).font(.title2.weight(.bold)).accessibilityAddTraits(.isHeader)
                        Text(source).foregroundStyle(.secondary)
                        ForEach(facts, id: \.self) { Text($0).font(.subheadline).foregroundStyle(.secondary) }
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 18, bottom: 4, trailing: 18))
                }
                first.skyRows()
                Section {
                    row("Another town", "magnifyingglass") { map = .search }
                    row("Use my location", "location") { location.useDeviceLocation() }
                    row("Choose on the map", "map") { map = .map }
                    if kept.cache != nil && location.hasPlace {
                        NavigationLink {
                            OfflineTerrain(location: location, kept: kept)
                        } label: {
                            label("Keep the terrain offline", "arrow.down.to.line")
                        }
                    }
                } footer: {
                    if let text = status { Text(text) }
                }
                .skyRows()
                Section("This view") {
                    Toggle("Mountains on the horizon", isOn: $terrainOn)
                    switches
                }
                .skyRows()
                Section {
                    NavigationLink(moreTitle) { more }
                }
                .skyRows()
            }
            .skyList()
            .tint(accent)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
        .fullScreenCover(item: $map) { PlacePanel(location: location, kept: kept, startsWithSearch: $0 == .search).nestedRedLight() }
    }

    private func row(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some SwiftUI.View {
        Button(action: action) { label(title, symbol) }
    }

    private func label(_ title: String, _ symbol: String) -> some SwiftUI.View {
        Label {
            Text(title).foregroundStyle(Color.white)
        } icon: {
            Image(systemName: symbol).foregroundStyle(.white)
        }
    }

    private var source: String {
        if !location.hasPlace { return "A guess from your time zone" }
        return location.manual ? "The place you chose" : "From your location"
    }

    /// One line: a problem with the place first, then the download, then the terrain.
    private var status: String? {
        if let notice = location.notice { return notice }
        if let text = kept.stateText { return text }
        switch terrain.status {
        case .loading(let remaining): return "The terrain loads (\(remaining) \(remaining == 1 ? "tile" : "tiles") left)."
        case .missing: return terrain.profile == nil ? "The terrain is not loaded yet." : "Some of the terrain is not loaded yet."
        case .off, .ready: return nil
        }
    }
}

/// "Keep the terrain offline": the status and the kept places first, then the button for this place.
private struct OfflineTerrain: SwiftUI.View {
    @ObservedObject var location: LocationProvider
    @ObservedObject var kept: KeptPlaces
    @AppStorage(Settings.terrainHorizon) private var terrainOn = true

    var body: some SwiftUI.View {
        List {
            Section {
                Text(status).foregroundStyle(.secondary)
                ForEach(kept.places) { summary in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(LocationProvider.townName(summary.place.name))
                            Text(kept.text(summary)).font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Remove", role: .destructive) { Task { await kept.remove(summary.id) } }.buttonStyle(.borderless)
                    }
                }
            }
            .skyRows()
            Section {
                Button("Keep \(location.shortName)") { kept.keep(name: location.text, observer: location.observer) }
                    .tint(.white)
                    .disabled(kept.downloading || !terrainOn)
            } footer: {
                Text(terrainOn ? "For a trip without a network." : "The mountains on the horizon are off.")
            }
            .skyRows()
        }
        .skyList()
        .navigationTitle("Keep the terrain offline")
        .task { await kept.refresh() }
    }

    private var status: String { kept.stateText ?? (kept.places.isEmpty ? "No place is kept yet." : "These places work without a network.") }
}
