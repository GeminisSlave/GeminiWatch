import GeminiWatchCore
import SwiftUI

struct ChatRowView: View, Equatable {
    let session: ChatSession

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(session.title)
                .font(.headline)
                .lineLimit(1)
                .foregroundStyle(.primary)

            Text(session.lastMessagePreview)
                .font(.caption2)
                .lineLimit(2)
                .foregroundStyle(.secondary)

            HStack(spacing: 6) {
                Label("\(session.messageCount)", systemImage: "bubble.left")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.blue)

                Spacer()

                Text(session.updatedAt, format: .dateTime.day().month(.abbreviated).hour().minute())
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            .padding(.top, 1)
        }
        .padding(.vertical, 2)
    }
}
