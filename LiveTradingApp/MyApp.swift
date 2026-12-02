import SwiftUI

@main
struct LiveTradingApp: App {
    var body: some Scene {
        WindowGroup {
            AppLaunchExperienceView(terminal: AppComposer.makeRootView())
        }
    }
}
