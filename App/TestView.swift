import CoincideCore
import SwiftUI
import UniformTypeIdentifiers

/// Judges one pasted or dropped email with the current settings. Nothing is moved.
struct TestView: View {
    @Environment(AppModel.self) private var model
    @State private var source = ""
    @State private var result: Decision?
    @State private var isRunning = false
    @State private var isImporting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Paste a message's raw source, or open an .eml file. In Mail, View > Message > Raw Source shows it.")
                .foregroundStyle(.secondary)
            TextEditor(text: $source)
                .font(.body.monospaced())
                .border(.separator)
            HStack {
                Button("Open File…") { isImporting = true }
                Button("Check") { run() }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isRunning)
                if isRunning { ProgressView().controlSize(.small) }
                Spacer()
            }
            if let entry = result?.entry {
                GroupBox {
                    VStack(alignment: .leading, spacing: 4) {
                        Label(HistoryView.title(entry), systemImage: HistoryView.symbol(entry))
                            .font(.headline)
                            .foregroundStyle(HistoryView.color(entry))
                        Text(entry.reason)
                        Text("\(entry.source), \(entry.seconds, format: .number.precision(.fractionLength(1))) s. Nothing was moved.")
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding()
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

    private func run() {
        isRunning = true
        result = nil
        var text = source
        // A message pasted without headers is treated as body text only.
        if !text.contains(":") || text.range(of: "\n\n") == nil && text.range(of: "\r\n\r\n") == nil {
            text = "Subject: (pasted text)\n\n" + text
        }
        let email = MIMEParser.message(fromRaw: Data(text.utf8))
        Task {
            result = await model.test(email)
            isRunning = false
        }
    }
}
