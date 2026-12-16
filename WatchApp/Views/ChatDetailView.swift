import GeminiWatchCore
import SwiftUI

struct ChatDetailView: View {
    @Environment(ChatStore.self) private var store

    let sessionID: UUID
    let onOpenSettings: () -> Void

    @State private var draftText = ""

    private var session: ChatSession? {
        store.session(id: sessionID)
    }

    private var isSending: Bool {
        store.isSending(in: sessionID)
    }

    private var sessionError: ChatSessionError? {
        store.error(for: sessionID)
    }

    var body: some View {
        Group {
            if let session {
                conversationBody(for: session)
            } else {
                Text("Chat nije pronađen.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(session?.title ?? "Chat")
    }

    private func conversationBody(for session: ChatSession) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if session.messages.isEmpty {
                        emptyChatPlaceholder
                    } else {
                        ForEach(session.messages) { message in
                            MessageBubbleView(message: message)
                                .id(message.id)
                        }
                    }

                    if isSending {
                        typingIndicator
                            .id("typing-indicator")
                    }

                    if let error = sessionError {
                        errorBanner(error)
                            .id("error-banner")
                    }

                    composerSection
                        .id("composer")
                }
                .padding(.horizontal, 4)
                .padding(.bottom, 8)
            }
            .onAppear {
                scrollToLatest(proxy: proxy, session: session, animated: false)
            }
            .onChange(of: session.messages.count) { _, _ in
                scrollToLatest(proxy: proxy, session: session, animated: true)
            }
            .onChange(of: isSending) { _, sending in
                if sending {
                    withAnimation {
                        proxy.scrollTo("typing-indicator", anchor: .bottom)
                    }
                }
            }
            .onChange(of: sessionError) { _, newError in
                if newError != nil {
                    withAnimation {
                        proxy.scrollTo("error-banner", anchor: .bottom)
                    }
                }
            }
        }
    }

    private var emptyChatPlaceholder: some View {
        VStack(spacing: 6) {
            Image(systemName: "waveform.and.mic")
                .font(.title3)
                .foregroundStyle(.blue)
            Text("Reci ili napiši poruku za Gemini.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
    }

    private var typingIndicator: some View {
        HStack(spacing: 6) {
            ProgressView()
                .controlSize(.mini)
            Text("Gemini razmišlja…")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.08))
        .clipShape(Capsule())
    }

    private func errorBanner(_ error: ChatSessionError) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(error.message)
                .font(.caption2)
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 6) {
                if error.isAuthError || !store.hasAPIKey {
                    Button("Postavke", action: onOpenSettings)
                        .font(.caption2.weight(.semibold))
                }
                if store.canRetryLastMessage(in: sessionID) && store.hasAPIKey {
                    Button("Pokušaj ponovo") {
                        Task { await store.retryLastMessage(in: sessionID) }
                    }
                    .font(.caption2.weight(.semibold))
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.16))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var composerSection: some View {
        VStack(spacing: 6) {
            TextField("Pitaj Gemini…", text: $draftText)
                .disabled(isSending)
                .onSubmit {
                    submitDraft()
                }

            if !draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Button {
                    submitDraft()
                } label: {
                    Label("Pošalji", systemImage: "paperplane.fill")
                        .font(.footnote.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.blue)
                .disabled(isSending)
            }
        }
        .padding(.top, 4)
    }

    private func submitDraft() {
        let messageToSend = draftText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !messageToSend.isEmpty, !isSending else { return }
        draftText = ""
        Task {
            await store.sendMessage(messageToSend, in: sessionID)
        }
    }

    private func scrollToLatest(proxy: ScrollViewProxy, session: ChatSession, animated: Bool) {
        let performScroll = {
            if let lastID = session.messages.last?.id {
                proxy.scrollTo(lastID, anchor: .bottom)
            } else {
                proxy.scrollTo("composer", anchor: .bottom)
            }
        }
        if animated {
            withAnimation { performScroll() }
        } else {
            performScroll()
        }
    }
}
