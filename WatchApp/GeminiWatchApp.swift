import GeminiWatchCore
import SwiftUI

@main
@MainActor
struct GeminiWatchApp: App {
    @State private var store = ChatStore()

    var body: some Scene {
        WindowGroup {
            RootNavigationView()
                .environment(store)
        }
    }
}
