import SwiftUI

/// The settings of a sky view, behind the gear. All of them are on this one sheet. `first` is a section at the top
/// (the red light at night), `switches` are the ones of the app, and `lens` has the rows of the camera lens.
struct SettingsSheet<First: SwiftUI.View, Switches: SwiftUI.View, Lens: SwiftUI.View>: SwiftUI.View {
    /// What the app says under the rows of the lens.
    let lensNote: String
    let sources: [String]
    /// The color of the switches.
    var accent = SkyColors.yellow
    @ViewBuilder let first: First
    @ViewBuilder let switches: Switches
    @ViewBuilder let lens: Lens

    @AppStorage(Settings.terrainHorizon) private var terrainOn = true
    @Environment(\.dismiss) private var dismiss

    var body: some SwiftUI.View {
        NavigationStack {
            Form {
                first.skyRows()
                Section("This view") {
                    Toggle("Mountains on the horizon", isOn: $terrainOn)
                    switches
                }
                .skyRows()
                Section {
                    lens.tint(.white)
                } header: {
                    Text("Camera lens")
                } footer: {
                    Text("iOS corrects the lens of the camera, so there is nothing to set. " + lensNote)
                }
                .skyRows()
                Section {
                    PrivacyLink().tint(.white)
                    ForEach(sources, id: \.self) { Text($0).font(.footnote) }
                } header: {
                    Text("About")
                } footer: {
                    Text("The app downloads the elevation data around your place (a few MB) and keeps it for offline use.")
                }
                .skyRows()
            }
            .skyList()
            .tint(accent)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
    }
}
