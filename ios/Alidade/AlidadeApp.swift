import SwiftUI

@main
struct AlidadeApp: App {
    @State private var model = Model(scene: ScreenshotMode.scene)

    var body: some Scene {
        WindowGroup {
            NavigationStack(path: $model.path) {
                HomeScreen().navigationDestination(for: Screen.self, destination: screen)
            }
            .environment(model)
            .tint(Shade.rose)
            // The paper is light, and the photos have their own dark.
            .preferredColorScheme(.light)
            .task { await model.load() }
        }
    }

    @ViewBuilder
    private func screen(_ screen: Screen) -> some View {
        switch screen {
        case .subject: SubjectScreen()
        case .landmark: LandmarkScreen()
        case .from: FromScreen()
        case .spot(let purpose): SpotScreen(purpose: purpose)
        case .dates: DatesScreen()
        case .moments: MomentsScreen()
        case .spots(let moment): SpotsScreen(moment: moment)
        case .when: WhenScreen()
        case .place(let start, let days): PlaceScreen(startUtc: start, days: days)
        case .shot(let shot): ShotScreen(shot: shot)
        case .shotMap(let shot): ShotMapScreen(shot: shot)
        case .live(let shot, let t): LiveScreen(shot: shot, unixUtc: t)
        case .eclipses: EclipsesScreen()
        case .eclipse(let event): EclipseScreen(event: event)
        }
    }
}
