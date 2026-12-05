import CoincideCore
import SwiftUI
import UniformTypeIdentifiers

/// Judges one pasted or opened email with the current settings. Nothing is moved.
struct TestView: View {
    @Environment(AppModel.self) private var model
    @State private var source = ""
    @State private var result: Decision?
    @State private var isRunning = false
    @State private var isImporting = false

    private static let samples: [(LocalizedStringKey, String)] = [
        ("Cold sales", "From: Mark from GrowthLeads <mark@growthleads-outreach.example>\nTo: you@example.com\nSubject: Quick question about your app\nList-Unsubscribe: <https://growthleads-outreach.example/u>\n\nHi there,\n\nI came across your company and wanted to reach out. We help founders like you 10x their inbound leads with our done-for-you SEO backlink packages. Can I send over pricing? 40% off this week only.\n\nBest,\nMark\n"),
        ("Phishing", "From: \"PayPaI Security\" <security@paypa1-verify.example>\nTo: you@example.com\nSubject: Your account has been limited\nContent-Type: text/html\n\n<p>Dear customer, we noticed unusual activity. Your account will be suspended in 24 hours unless you <a href=\"https://paypa1-verify.example/login\">confirm your password</a>.</p>\n"),
        ("A friend", "From: Priya Sharma <priya@example.org>\nTo: you@example.com\nSubject: Re: lunch on Friday?\n\nFriday works for me. 1pm at the usual place? I will bring the book I borrowed.\n\nPriya\n"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PageHeader(title: "Test", subtitle: "See what the model says about an email. Nothing is moved.")
            VStack(alignment: .leading, spacing: 8) {
                Text("Paste a message's raw source or open an .eml file. In Mail, View > Message > Raw Source shows it.")
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    Text("Samples:").foregroundStyle(.secondary)
                    ForEach(Array(Self.samples.enumerated()), id: \.offset) { _, sample in
                        Button(sample.0) {
                            source = sample.1
                            result = nil
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }
            TextEditor(text: $source)
                .font(.callout.monospaced())
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.hairline))
            HStack {
                Button("Open File…") { isImporting = true }
                Spacer()
                if isRunning { ProgressView().controlSize(.small) }
                Button("Check with \(model.modelName)") { run() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isRunning)
            }
            if let entry = result?.entry {
                Card {
                    HStack(alignment: .top, spacing: 12) {
                        IconBadge(symbol: entry.symbol, color: entry.color, size: 38)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(resultTitle(entry)).font(.title3.weight(.semibold))
                            Text(entry.reason).textSelection(.enabled)
                            Text("\(entry.source), \(entry.seconds, format: .number.precision(.fractionLength(1))) s. This was only a test, so nothing was moved.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .padding(.horizontal, 36)
        .padding(.top, 22)
        .padding(.bottom, 28)
        .frame(maxWidth: 772)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.paper)
        .animation(.snappy, value: result?.entry.id)
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.emailMessage, .plainText, .data]) { outcome in
            guard case .success(let url) = outcome else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url) {
                source = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
                result = nil
            }
        }
    }

    private func resultTitle(_ entry: HistoryEntry) -> LocalizedStringKey {
        switch entry.action {
        case .kept: entry.verdict == .coldPitch ? "Cold pitch: it would stay, because you let those through" : "Legitimate: it would stay in your Inbox"
        case .movedToJunk: "\(entry.verdictName): it would go to Junk"
        case .flagged: "\(entry.verdictName): it would be flagged"
        case .skipped: "Filtering is paused"
        case .failed: "It could not be checked"
        }
    }

    private func run() {
        isRunning = true
        result = nil
        var text = source
        // Text pasted without headers is treated as the body of a message.
        let hasHeaders = text.contains(":") && (text.contains("\n\n") || text.contains("\r\n\r\n"))
        if !hasHeaders { text = "Subject: (pasted text)\n\n" + text }
        let email = MIMEParser.message(fromRaw: Data(text.utf8))
        Task {
            result = await model.test(email)
            isRunning = false
        }
    }
}
