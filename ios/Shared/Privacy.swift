import SwiftUI

/// The link to the privacy policy of all apps, on the page of the family (`web/home/privacy/`).
/// The App Store asks for this link in each app.
struct PrivacyLink: SwiftUI.View {
    static let url = URL(string: "https://andiwand.github.io/almucantar/privacy/")!

    var body: some SwiftUI.View {
        Link("Privacy policy", destination: Self.url)
    }
}
