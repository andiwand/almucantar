import SwiftUI

/// The settings of alidade, behind the gear of the start page: the privacy policy and the sources. iOS corrects the lens
/// of the camera, so the app has no setting for it.
struct SettingsView: SwiftUI.View {
    /// Nil until the star data is there.
    let starAttribution: String?
    @Environment(\.dismiss) private var dismiss

    var body: some SwiftUI.View {
        NavigationStack {
            Form {
                Section {
                    Text("iOS corrects the lens of the camera, so there is nothing to set.").foregroundStyle(Shade.inkSoft)
                } header: {
                    Text("Camera lens")
                }
                .listRowBackground(Shade.print)
                Section {
                    PrivacyLink()
                    if let starAttribution { source(starAttribution) }
                    source("Terrain: " + DemCache.defaultSource.attribution)
                    source("Places: Natural Earth (public domain), naturalearthdata.com")
                } header: {
                    Text("About")
                } footer: {
                    Text("The app downloads the elevation data around your places (a few MB) and keeps it for offline use.")
                }
                .listRowBackground(Shade.print)
            }
            .scrollContentBackground(.hidden)
            .background(Shade.paper)
            .toolbarBackground(Shade.paper, for: .navigationBar)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func source(_ text: String) -> some SwiftUI.View { Text(text).font(.footnote).foregroundStyle(Shade.inkSoft) }
}
