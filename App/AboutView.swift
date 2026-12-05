import SwiftUI

struct AboutView: View {
    private static let repository = "https://github.com/apoorvdarshan/coincide"

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "Version \(short) (\(build))"
    }

    var body: some View {
        PageScroll {
            Card(padding: 20) {
                HStack(spacing: 16) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 72, height: 72)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Coincide").font(.title2.weight(.semibold))
                        Text("An open-source spam filter for Apple Mail.")
                        Text(version).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                }
            }

            section("Project") {
                LinkRow(title: "Source code on GitHub", detail: "apoorvdarshan/coincide", symbol: "chevron.left.forwardslash.chevron.right", url: Self.repository)
                LinkRow(title: "Report a bug", detail: "Opens a new GitHub issue", symbol: "ladybug", url: Self.repository + "/issues/new")
                LinkRow(title: "Releases", detail: "New versions and what changed", symbol: "shippingbox", url: Self.repository + "/releases")
            }

            section("Follow") {
                LinkRow(title: "X", detail: "@apoorvdarshan", symbol: "at", url: "https://x.com/apoorvdarshan")
                LinkRow(title: "Instagram", detail: "@apoorvxi", symbol: "camera", url: "https://www.instagram.com/apoorvxi")
                LinkRow(title: "Website", detail: "apoorvdarshan.com", symbol: "globe", url: "https://apoorvdarshan.com")
            }

            section("Support") {
                LinkRow(title: "Ko-fi", detail: "Buy me a coffee", symbol: "cup.and.saucer", url: "https://ko-fi.com/apoorvdarshan")
                LinkRow(title: "GitHub Sponsors", detail: "Sponsor the work", symbol: "heart", url: "https://github.com/sponsors/apoorvdarshan")
            }

            Text("Coincide has no server, account or analytics. Your settings, keys and history stay on this Mac.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private func section<Content: View>(_ title: LocalizedStringKey, @ViewBuilder rows: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title)
            Card(padding: 0) {
                VStack(spacing: 0) {
                    _VariadicDividers { rows() }
                }
            }
        }
    }
}

/// Stacks rows with a divider between each pair.
private struct _VariadicDividers<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        Group(subviews: content) { subviews in
            ForEach(Array(subviews.enumerated()), id: \.offset) { index, row in
                if index > 0 { Divider().padding(.leading, 52) }
                row
            }
        }
    }
}

struct LinkRow: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let symbol: String
    let url: String
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button {
            if let url = URL(string: url) { openURL(url) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.title3)
                    .foregroundStyle(.tint)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).fontWeight(.medium)
                    Text(detail).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "arrow.up.right").foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(url)
    }
}
