import SwiftUI

/// The settings and the credits.
struct SettingsView: SwiftUI.View {
    @AppStorage(Settings.terrainHorizon) private var terrainHorizon = true
    @Environment(\.dismiss) private var dismiss

    /// The attribution that the license of the elevation data requires.
    static let terrainAttribution = "Terrain: " + DemCache.defaultSource.attribution

    var body: some SwiftUI.View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Terrain horizon", isOn: $terrainHorizon)
                } footer: {
                    Text(
                        "Shows the mountains around you and the visible sunrise and sunset. The app downloads the "
                            + "elevation data around your place (a few MB per square degree) and keeps it for offline use.")
                }
                Section("Credits") {
                    Text(Self.terrainAttribution).font(.footnote)
                    Text("Map: Natural Earth (public domain), naturalearthdata.com").font(.footnote)
                }
                Section {
                    PrivacyLink()
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}
