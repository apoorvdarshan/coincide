import CoincideCore
import SwiftUI

/// A rounded panel used across the app.
struct Card<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.separator.opacity(0.5)))
    }
}

struct SectionTitle: View {
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey?

    init(_ title: LocalizedStringKey, subtitle: LocalizedStringKey? = nil) {
        self.title = title
        self.subtitle = subtitle
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.headline)
            if let subtitle {
                Text(subtitle).font(.callout).foregroundStyle(.secondary)
            }
        }
    }
}

/// A page that scrolls and keeps its content at a readable width.
struct PageScroll<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                content
            }
            .frame(maxWidth: 720, alignment: .leading)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
    }
}

/// A colored round badge with a symbol, used for verdicts.
struct IconBadge: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 30

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.15), in: Circle())
    }
}

extension HistoryEntry {
    var title: LocalizedStringKey {
        switch action {
        case .kept: "Kept in Inbox"
        case .movedToJunk: verdict == .phishing ? "Phishing, moved to Junk" : "Spam, moved to Junk"
        case .flagged: verdict == .phishing ? "Phishing, flagged" : "Spam, flagged"
        case .skipped: "Skipped"
        case .failed: "Could not be checked"
        }
    }

    var symbol: String {
        switch action {
        case .kept: "checkmark"
        case .movedToJunk: verdict == .phishing ? "exclamationmark.shield.fill" : "xmark.bin.fill"
        case .flagged: "flag.fill"
        case .skipped: "pause.fill"
        case .failed: "exclamationmark.triangle.fill"
        }
    }

    var color: Color {
        switch action {
        case .kept: .green
        case .movedToJunk: .red
        case .flagged: .orange
        case .skipped: .secondary
        case .failed: .yellow
        }
    }

    /// `Name <a@b.com>` shown as the name, or the address when there is no name.
    var senderName: String {
        guard let open = sender.lastIndex(of: "<") else { return sender }
        let name = sender[..<open].trimmingCharacters(in: CharacterSet(charactersIn: " \""))
        return name.isEmpty ? SenderRules.bareAddress(sender) : name
    }

    var senderAddress: String { SenderRules.bareAddress(sender) }

    var isCaught: Bool { action == .movedToJunk || action == .flagged }
}

extension ProviderPreset {
    var symbol: String {
        switch id {
        case "apple": "apple.intelligence"
        case "ollama", "lmstudio": "desktopcomputer"
        case "custom": "server.rack"
        case _ where cliTool != nil: "terminal"
        default: "cloud"
        }
    }

    var tagline: LocalizedStringKey {
        switch id {
        case "apple": "Free, private, no setup"
        case "ollama", "lmstudio": "A model you run yourself"
        case "custom": "Any OpenAI-compatible address"
        case _ where cliTool != nil: "Uses the tool's own sign-in"
        default: "Your own API key"
        }
    }

    /// The name without its qualifier, for small cards.
    var shortName: String {
        switch id {
        case "apple": "Apple Intelligence"
        case "ollama": "Ollama"
        case "lmstudio": "LM Studio"
        case "custom": "Other server"
        default: name
        }
    }
}
