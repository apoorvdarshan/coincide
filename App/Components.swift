import CoincideCore
import SwiftUI

// MARK: Theme

/// The app's look: warm paper and burgundy, to match the wax seal.
enum Theme {
    private static func dynamic(light: (CGFloat, CGFloat, CGFloat), dark: (CGFloat, CGFloat, CGFloat)) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let c = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: 1)
        })
    }

    /// The page behind everything.
    static let paper = dynamic(light: (0.957, 0.941, 0.910), dark: (0.098, 0.090, 0.086))
    /// Panels that sit on the page.
    static let card = dynamic(light: (0.996, 0.988, 0.972), dark: (0.149, 0.137, 0.129))
    /// Fields and tiles that sit on a panel.
    static let inset = dynamic(light: (0.949, 0.933, 0.902), dark: (0.200, 0.184, 0.173))
    static let hairline = Color.primary.opacity(0.09)

    static func title(_ size: CGFloat) -> Font {
        .system(size: size, weight: .semibold, design: .serif)
    }
}

// MARK: Layout

/// A page with a serif title, kept at a readable width.
struct PageScroll<Content: View>: View {
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey?
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                PageHeader(title: title, subtitle: subtitle)
                content
            }
            .frame(maxWidth: 700, alignment: .leading)
            .padding(.horizontal, 36)
            .padding(.top, 22)
            .padding(.bottom, 36)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.paper)
    }
}

struct PageHeader: View {
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(Theme.title(30))
            if let subtitle {
                Text(subtitle).font(.title3).foregroundStyle(.secondary)
            }
        }
    }
}

/// A soft panel. Rows inside it are separated with `RowDivider`.
struct Card<Content: View>: View {
    var padding: CGFloat = 18
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.hairline))
            .shadow(color: .black.opacity(0.05), radius: 10, y: 3)
    }
}

struct RowDivider: View {
    var inset: CGFloat = 18

    var body: some View {
        Rectangle().fill(Theme.hairline).frame(height: 1).padding(.leading, inset)
    }
}

/// A small caps label above a group, with an optional note.
struct SectionTitle: View {
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey?

    init(_ title: LocalizedStringKey, subtitle: LocalizedStringKey? = nil) {
        self.title = title
        self.subtitle = subtitle
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .kerning(0.8)
                .foregroundStyle(.secondary)
            if let subtitle {
                Text(subtitle).font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding(.leading, 4)
    }
}

/// A group: its label and its panel.
struct Group_<Content: View>: View {
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title, subtitle: subtitle)
            content
        }
    }
}

// MARK: Small pieces

/// A colored round badge with a symbol, used for verdicts.
struct IconBadge: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 30

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.44, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.14), in: Circle())
    }
}

/// A small rounded label with a symbol, used for status.
struct StatusChip: View {
    let text: LocalizedStringKey
    let symbol: String
    let color: Color

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.caption.weight(.medium))
            .foregroundStyle(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(color.opacity(0.12), in: Capsule())
    }
}

/// A provider's logo on a small tile.
struct LogoTile: View {
    let preset: ProviderPreset
    var size: CGFloat = 36

    var body: some View {
        Group {
            if let asset = preset.logoAsset {
                Image(asset)
                    .resizable()
                    .scaledToFit()
                    .padding(size * 0.2)
            } else {
                Image(systemName: preset.symbol)
                    .font(.system(size: size * 0.46, weight: .medium))
            }
        }
        .foregroundStyle(.primary)
        .frame(width: size, height: size)
        .background(Theme.inset, in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: size * 0.27, style: .continuous).strokeBorder(Theme.hairline))
    }
}

/// A switch with a title and a line of explanation, as one row of a panel.
struct SettingRow: View {
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail {
                    Text(detail).font(.callout).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }
}

/// A selectable card with a symbol and a title.
struct ChoiceCard: View {
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    let symbol: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: symbol)
                        .font(.title2)
                        .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    Spacer()
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    if let detail {
                        Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(Theme.hairline), lineWidth: isSelected ? 2 : 1))
            .shadow(color: .black.opacity(0.05), radius: 10, y: 3)
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A text field drawn to sit on a panel.
struct InsetField<Field: View>: View {
    let label: LocalizedStringKey
    @ViewBuilder var field: Field

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.callout.weight(.medium)).foregroundStyle(.secondary)
            field
                .textFieldStyle(.plain)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Theme.inset, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.hairline))
        }
    }
}

// MARK: Model helpers

extension HistoryEntry {
    var title: LocalizedStringKey {
        switch action {
        case .kept: "Kept in Inbox"
        case .movedToJunk: "\(verdictName), moved to Junk"
        case .flagged: "\(verdictName), flagged"
        case .skipped: "Skipped"
        case .failed: "Could not be checked"
        }
    }

    var verdictName: String { (verdict ?? .spam).displayName }

    var symbol: String {
        switch action {
        case .kept: "checkmark"
        case .movedToJunk, .flagged: (verdict ?? .spam).symbol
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

extension VerdictKind {
    var displayName: String {
        switch self {
        case .legitimate: "Legitimate"
        case .spam: "Spam"
        case .coldPitch: "Cold pitch"
        case .scam: "Scam"
        case .phishing: "Phishing"
        }
    }

    var symbol: String {
        switch self {
        case .legitimate: "checkmark"
        case .spam: "xmark.bin.fill"
        case .coldPitch: "megaphone.fill"
        case .scam: "exclamationmark.octagon.fill"
        case .phishing: "exclamationmark.shield.fill"
        }
    }
}

extension ProviderPreset {
    /// The bundled logo, when there is one.
    var logoAsset: String? {
        switch id {
        case "openai": "logo-openai"
        case "anthropic": "logo-anthropic"
        case "gemini": "logo-gemini"
        case "openrouter": "logo-openrouter"
        case "deepseek": "logo-deepseek"
        case "ollama": "logo-ollama"
        case "lmstudio": "logo-lmstudio"
        case "cli-claude": "logo-claude"
        case "cli-codex": "logo-codex"
        case "cli-opencode": "logo-opencode"
        default: nil
        }
    }

    var symbol: String {
        switch id {
        case "apple": "apple.intelligence"
        case "custom": "server.rack"
        case _ where cliTool != nil: "terminal"
        default: "cloud"
        }
    }

    var tagline: LocalizedStringKey {
        switch id {
        case "apple": "Free and private. Nothing to set up."
        case "ollama", "lmstudio": "A model you run yourself."
        case "custom": "Any OpenAI-compatible address."
        case _ where cliTool != nil: "Uses the tool's own sign-in. No key."
        default: "Uses your own API key."
        }
    }

    /// The name without its qualifier.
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
