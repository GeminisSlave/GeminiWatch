import GeminiWatchCore
import SwiftUI

enum WatchDestination: Hashable {
    case chat(UUID)
    case settings
}

struct RootNavigationView: View {
    @Environment(ChatStore.self) private var store
    @State private var path: [WatchDestination] = []

    var body: some View {
        NavigationStack(path: $path) {
            ChatListView(
                onOpenChat: { sessionID in
                    path.append(.chat(sessionID))
                },
                onOpenSettings: {
                    path.append(.settings)
                }
            )
            .navigationDestination(for: WatchDestination.self) { destination in
                switch destination {
                case let .chat(sessionID):
                    ChatDetailView(
                        sessionID: sessionID,
                        onOpenSettings: { path.append(.settings) }
                    )
                case .settings:
                    SettingsView()
                }
            }
        }
        .task {
            await store.load()
        }
        .onChange(of: store.sessions.map(\.id)) { _, validIDs in
            let validSet = Set(validIDs)
            path.removeAll { destination in
                if case let .chat(id) = destination {
                    return !validSet.contains(id)
                }
                return false
            }
        }
    }
}
