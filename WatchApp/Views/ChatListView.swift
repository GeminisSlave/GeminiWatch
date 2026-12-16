import GeminiWatchCore
import SwiftUI

struct ChatListView: View {
    @Environment(ChatStore.self) private var store
    @State private var isCreatingChat = false

    let onOpenChat: (UUID) -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        List {
            if !store.hasAPIKey {
                apiKeyPromptSection
            }

            if let listError = store.listErrorMessage {
                listErrorSection(listError)
            }

            newChatSection

            if store.isLoading && store.sessions.isEmpty {
                ProgressView("Učitavanje…")
                    .frame(maxWidth: .infinity)
            } else if store.sessions.isEmpty {
                emptyHistorySection
            } else {
                chatHistorySection
            }
        }
        .navigationTitle("Gemini")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: onOpenSettings) {
                    Image(systemName: store.hasAPIKey ? "gearshape.fill" : "key.fill")
                        .foregroundStyle(store.hasAPIKey ? Color.primary : Color.orange)
                }
                .accessibilityLabel("Postavke")
            }
        }
    }

    private var apiKeyPromptSection: some View {
        Section {
            Button(action: onOpenSettings) {
                HStack(spacing: 8) {
                    Image(systemName: "key.fill")
                        .foregroundStyle(.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Postavi API ključ")
                            .font(.headline)
                        Text("Potreban za Gemini odgovore")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func listErrorSection(_ message: String) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 4) {
                Text(message)
                    .font(.caption2)
                    .foregroundStyle(.orange)
                Button("U redu") {
                    store.clearListError()
                }
                .font(.caption2.weight(.semibold))
            }
        }
    }

    private var newChatSection: some View {
        Section {
            Button {
                guard !isCreatingChat else { return }
                isCreatingChat = true
                Task {
                    defer { isCreatingChat = false }
                    let created = await store.createChat()
                    onOpenChat(created.id)
                }
            } label: {
                Label("Novi chat", systemImage: "square.and.pencil")
                    .font(.headline)
                    .foregroundStyle(.blue)
            }
            .disabled(isCreatingChat)
        }
    }

    private var emptyHistorySection: some View {
        Section {
            VStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.title3)
                    .foregroundStyle(.blue)
                Text("Još nema chatova")
                    .font(.footnote.weight(.semibold))
                Text("Pokreni novi chat i sve poruke će ostati spremljene ovdje.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .listRowBackground(Color.clear)
        }
    }

    private var chatHistorySection: some View {
        Section("Povijest (\(store.sessions.count))") {
            ForEach(store.sessions) { session in
                Button {
                    onOpenChat(session.id)
                } label: {
                    ChatRowView(session: session)
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button(role: .destructive) {
                        Task { await store.deleteChat(id: session.id) }
                    } label: {
                        Label("Obriši", systemImage: "trash")
                    }
                }
            }
        }
    }
}
