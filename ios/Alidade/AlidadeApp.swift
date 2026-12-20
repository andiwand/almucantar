import SwiftUI

@main
struct AlidadeApp: App {
    @State private var model = Model(scene: ScreenshotMode.scene)
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            NavigationStack(path: $model.path) {
                if LineUpDemo.current != nil, let shot = ScreenshotScene.moonShot() {
                    LiveScreen(shot: shot, unixUtc: shot.unixUtc)
                } else {
                    HomeScreen().navigationDestination(for: Screen.self, destination: screen)
                }
            }
            .environment(model)
            .tint(Shade.apricot)
            .environment(\.glassColor, Shade.night)
            .preferredColorScheme(.dark)
            .task { await model.load() }
            .onChange(of: scenePhase) { if scenePhase == .active { Task { await model.followDevice() } } }
        }
    }

    @ViewBuilder
    private func screen(_ screen: Screen) -> some View {
        switch screen {
        case .spots(let moment): SpotsScreen(moment: moment)
        case .shot(let shot): ShotScreen(shot: shot)
        case .shotMap(let shot): ShotMapScreen(shot: shot)
        case .live(let shot, let t): LiveScreen(shot: shot, unixUtc: t)
        case .eclipse(let event): EclipseScreen(event: event)
        case .kept: KeptScreen()
        }
    }
}
