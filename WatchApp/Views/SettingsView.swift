import GeminiWatchCore
import SwiftUI

struct SettingsView: View {
    @Environment(ChatStore.self) private var store

    @State private var apiKeyDraft = ""
    @State private var statusMessage: String?
    @State private var showDeleteAllConfirmation = false

    var body: some View {
        Form {
            apiKeySection
            modelSection
            dangerZoneSection
        }
        .navigationTitle("Postavke")
        .confirmationDialog(
            "Obrisati sve chatove?",
            isPresented: $showDeleteAllConfirmation,
            titleVisibility: .visible
        ) {
            Button("Obriši sve", role: .destructive) {
                Task { await store.deleteAllChats() }
            }
            Button("Odustani", role: .cancel) {}
        }
    }

    private var apiKeySection: some View {
        Section("Gemini API ključ") {
            HStack(spacing: 6) {
                Image(systemName: store.hasAPIKey ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(store.hasAPIKey ? .green : .orange)
                Text(store.hasAPIKey ? "Ključ spremljen" : "Ključ nije postavljen")
                    .font(.caption)
            }

            SecureField("Zalijepi API ključ", text: $apiKeyDraft)
                .autocorrectionDisabled()

            Button("Spremi ključ") {
                saveKey()
            }
            .disabled(apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            if store.hasAPIKey {
                Button("Ukloni ključ", role: .destructive) {
                    clearKey()
                }
            }

            if let statusMessage {
                Text(statusMessage)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var modelSection: some View {
        Section("Ponašanje") {
            Picker(
                "Model",
                selection: Binding(
                    get: { store.selectedModel },
                    set: { store.updateModel($0) }
                )
            ) {
                ForEach(GeminiModel.allCases) { model in
                    Text(model.shortName).tag(model)
                }
            }

            Toggle(
                "Kratki odgovori",
                isOn: Binding(
                    get: { store.conciseReplies },
                    set: { store.updateConciseReplies($0) }
                )
            )
        }
    }

    private var dangerZoneSection: some View {
        Section("Podaci") {
            Button("Obriši sve chatove", role: .destructive) {
                showDeleteAllConfirmation = true
            }
            .disabled(store.sessions.isEmpty)
        }
    }

    private func saveKey() {
        do {
            try store.saveAPIKey(apiKeyDraft)
            apiKeyDraft = ""
            statusMessage = "Ključ je sigurno spremljen u Keychain."
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func clearKey() {
        do {
            try store.clearAPIKey()
            statusMessage = "Ključ je uklonjen."
        } catch {
            statusMessage = error.localizedDescription
        }
    }
}
