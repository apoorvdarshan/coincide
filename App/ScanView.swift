import CoincideCore
import SwiftUI

struct ScanView: View {
    @Environment(AppModel.self) private var model
    @Bindable var scan: MailScan
    @State private var choosingFolders = false
    @State private var confirmStart = false
    @State private var suggestionsOnly = true

    var body: some View {
        PageScroll(title: "Scan Mail", subtitle: "Check existing messages when you choose. Review changes before applying them.") {
            if !scan.running && scan.results.isEmpty {
                ScanControls(scan: scan, choosingFolders: $choosingFolders, confirmStart: $confirmStart)
            }
            if !scan.status.isEmpty { progress }
            if let problem = scan.problem {
                Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            }
            if !scan.running && !scan.results.isEmpty {
                review.onChange(of: scan.applying) { _, active in if !active { suggestionsOnly = false } }
            }
        }
        .sheet(isPresented: $choosingFolders) {
            FolderChooser(scan: scan)
        }
        .sheet(isPresented: $scan.reviewing) {
            ChangeReview(scan: scan)
        }
        .confirmationDialog("Start this scan?", isPresented: $confirmStart, titleVisibility: .visible) {
            Button("Start Scan") { scan.start(model: model) }
            Button("Cancel", role: .cancel) {}
        } message: {
            if scan.options.listsOnly {
                Text("Coincide will read message headers in the selected folders and save subscription details on this Mac. No model is used.")
            } else {
                Text("This uses \(model.modelName) and your fallback settings. Hosted models may charge per message. Coincide saves subscription details locally. No messages will move until you confirm.")
            }
        }
    }

    private var progress: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(scan.stopping ? "Stopping…" : scan.paused ? "Paused" : scan.status).font(.headline)
                    Spacer()
                    if scan.running {
                        Button(scan.paused ? "Resume" : "Pause") { scan.paused.toggle() }
                        Button("Cancel") { scan.cancel() }
                    }
                }
                .disabled(scan.stopping)
                if scan.total > 0 {
                    ProgressView(value: Double(scan.total - scan.pending), total: Double(scan.total))
                } else if scan.running { ProgressView().controlSize(.small) }
                Text("\(scan.processed) processed  ·  \(scan.pending) pending  ·  \(scan.skipped) skipped  ·  \(scan.failed) failed")
                    .monospacedDigit().foregroundStyle(.secondary)
                if scan.running {
                    Text("Pause and cancel take effect between requests. You can switch pages while the scan runs.")
                        .font(.callout).foregroundStyle(.secondary)
                } else {
                    if scan.failed > 0 && !scan.results.isEmpty {
                        Button("Show All Results") { suggestionsOnly = false }
                    }
                    Button("View Subscriptions") { model.page = .subscriptions }
                }
            }
        }
    }

    private var review: some View {
        let suggestions = scan.results.filter(\.eligible)
        let rows = suggestionsOnly ? suggestions : scan.results
        return VStack(alignment: .leading, spacing: 12) {
            Picker("Results", selection: $suggestionsOnly) {
                Text("Suggested changes (\(suggestions.count))").tag(true)
                Text("All results (\(scan.results.count))").tag(false)
            }.pickerStyle(.segmented)
            HStack {
                Button("New Scan") {
                    scan.results = []
                    scan.selection = []
                    scan.status = ""
                    scan.problem = nil
                }
                Spacer()
                Button(scan.selection.isEmpty ? "Select Suggestions" : "Deselect All") {
                    scan.selection = scan.selection.isEmpty ? Set(suggestions.map(\.id)) : []
                }.disabled(suggestions.isEmpty)
                Button("Review \(scan.selection.count) Changes…") { scan.reviewing = true }
                    .buttonStyle(.borderedProminent).disabled(scan.selection.isEmpty)
            }
            if rows.isEmpty { Text("No changes suggested.").foregroundStyle(.secondary) }
            LazyVStack(alignment: .leading, spacing: 8) {
                ForEach(rows) { row in
                    Card(padding: 12) {
                        HStack {
                            if row.eligible {
                                Toggle("Select \(row.message.subject)", isOn: $scan.selection.contains(row.id))
                                    .labelsHidden().toggleStyle(.checkbox)
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text(row.message.subject.isEmpty ? "(no subject)" : row.message.subject).font(.headline)
                                Text("\(row.message.sender) · \(row.message.folderName) · \(row.message.date.formatted(date: .abbreviated, time: .omitted))")
                                    .foregroundStyle(.secondary)
                                Text(row.decision.reason).font(.callout)
                            }
                            Spacer()
                            Text(row.outcome ?? row.actionLabel).fontWeight(.medium)
                        }
                    }
                }
            }
        }
        .disabled(scan.busy)
    }
}

extension Binding where Value: SetAlgebra {
    func contains(_ element: Value.Element) -> Binding<Bool> {
        Binding<Bool>(get: { wrappedValue.contains(element) }, set: { selected in
            if selected { wrappedValue.insert(element) } else { wrappedValue.remove(element) }
        })
    }
}

private extension ScanRow {
    var actionLabel: String {
        switch decision.action {
        case .kept: "Keep"
        case .flagged: "Flag"
        case .movedToJunk: "Move to Junk"
        case .failed: "Failed"
        case .skipped: "Skipped"
        }
    }
}

private struct ScanControls: View {
    @Environment(AppModel.self) private var model
    @Bindable var scan: MailScan
    @Binding var choosingFolders: Bool
    @Binding var confirmStart: Bool

    var body: some View {
        let listsOnly = scan.options.listsOnly
        VStack(alignment: .leading, spacing: 14) {
            Picker("Scan for", selection: $scan.options.listsOnly) {
                Text("Junk & subscriptions").tag(false)
                Text("Subscriptions only").tag(true)
            }.pickerStyle(.segmented)
            Card {
                Form {
                    HStack {
                        Text(scan.options.folders.map(\.title).sorted().joined(separator: ", ")).lineLimit(2)
                        Spacer()
                        Button("Choose Folders…") { choosingFolders = true }
                    }
                    Picker("Received", selection: $scan.options.range) {
                        ForEach(ScanOptions.Range.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    if scan.options.range == .custom {
                        DatePicker("From", selection: $scan.options.from, in: ...Date.now, displayedComponents: .date)
                        DatePicker("Through", selection: $scan.options.through, in: ...Date.now, displayedComponents: .date)
                    }
                    TextField("Sender contains", text: $scan.options.sender, prompt: Text("Any sender"))
                    Toggle("Unread only", isOn: $scan.options.unread)
                    if !listsOnly {
                        Toggle("Recheck previously processed messages", isOn: $scan.options.recheck)
                        Stepper("Up to \(scan.options.perMinute) checks per minute", value: $scan.options.perMinute, in: 1...60)
                    }
                }
            }
            if listsOnly {
                Text("Reads headers only. No AI calls or unsubscribe requests.")
            } else {
                Text("Uses \(model.modelName), your rules and your fallback settings. \(model.settings.sendBody ? "Message text is included." : "Headers only.") \(model.settings.mode == .watchOnly ? "Watch Only suggests orange flags." : "Review suggested moves to Junk.")")
                if !model.settings.enabled { Text("Filtering is paused. Enable filtering or scan for subscriptions only.") }
                if let error = model.modelProblem { Text("Model: \(error)").foregroundStyle(.orange) }
            }
            Text("Open Mail first. Coincide skips messages without a Message-ID and counts duplicate copies once. Choose Recheck to review previous scans again.")
                .font(.callout).foregroundStyle(.secondary)
            Button("Scan Existing Emails…", systemImage: "tray.full") { confirmStart = true }
                .buttonStyle(.borderedProminent)
                .disabled(scan.busy || scan.options.folders.isEmpty || (!listsOnly && (!model.settings.enabled || model.modelProblem != nil))
                          || (scan.options.range == .custom && Calendar.current.compare(scan.options.from, to: scan.options.through, toGranularity: .day) == .orderedDescending))
        }
    }
}

private struct FolderChooser: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var scan: MailScan

    var body: some View {
        VStack(alignment: .leading) {
            Text("Choose folders").font(Theme.title(22))
            Text("Load folder names from Mail to choose individual folders. Each selection covers that folder only.")
            List(scan.available) { folder in
                Toggle(folder.title, isOn: $scan.options.folders.contains(folder)).toggleStyle(.checkbox)
            }
            if let problem = scan.problem { Text(problem).foregroundStyle(.orange) }
            HStack {
                Button("Load Folders from Mail") { Task { await scan.loadFolders() } }
                if scan.loadingFolders { ProgressView().controlSize(.small) }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }.disabled(scan.loadingFolders)
        }.padding(22).frame(width: 510, height: 420)
    }
}

private struct ChangeReview: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var scan: MailScan

    var body: some View {
        let rows = scan.results.filter { scan.selection.contains($0.id) }
        VStack(alignment: .leading, spacing: 12) {
            Text("Review changes").font(Theme.title(22))
            Text("Changes in Mail can sync to all your devices. Check each message before continuing.")
            List(rows) { row in
                VStack(alignment: .leading) {
                    Text(row.message.subject).bold()
                    Text("\(row.actionLabel) · \(row.message.sender) · \(row.message.folderName)")
                }
            }
            HStack {
                Button("Cancel") { dismiss() }
                Spacer()
                if scan.applying { ProgressView().controlSize(.small) }
                Button("Apply \(rows.count) Changes", role: .destructive) {
                    Task { await scan.apply(); dismiss() }
                }.buttonStyle(.borderedProminent)
            }.disabled(scan.applying)
        }.padding(22).frame(width: 540, height: 420).interactiveDismissDisabled(scan.applying)
    }
}
