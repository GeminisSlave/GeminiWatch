import GeminiWatchCore
import SwiftUI

struct MessageBubbleView: View, Equatable {
    let message: ChatMessage

    private var isUser: Bool {
        message.role == .user
    }

    var body: some View {
        VStack(alignment: isUser ? .trailing : .leading, spacing: 3) {
            HStack(spacing: 4) {
                if !isUser {
                    Image(systemName: "sparkles")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.cyan)
                }
                Text(isUser ? "Ti" : "Gemini")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(isUser ? .blue : .cyan)
            }

            Text(message.text)
                .font(.footnote)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(bubbleBackground)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            Text(message.createdAt, format: .dateTime.hour().minute())
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: isUser ? .trailing : .leading)
    }

    private var bubbleBackground: Color {
        isUser ? Color.blue.opacity(0.32) : Color.white.opacity(0.12)
    }
}
