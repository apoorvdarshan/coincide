import CoincideCore
import SwiftUI

struct SubscriptionsView: View {
    @Environment(AppModel.self) private var model
    @Bindable var lists: SubscriptionModel
    @State private var query = ""
    @State private var filter: Filter = .all
    @State private var order: Order = .recent
    @State private var reviewing = false
    @State private var confirmClear = false
    @State private var history: MailingList?

    private enum Filter: String, CaseIterable {
        case all = "All lists", available = "One-click", saved = "Protected", attempted = "Requests"
    }

    private enum Order: String, CaseIterable {
        case recent = "Most recent", count = "Most messages", name = "Sender"
    }

    private var visible: [MailingList] {
        let items = lists.items.filter { item in
            guard query.isEmpty || [item.sender, item.recipient, item.listID].contains(where: {
                $0.localizedCaseInsensitiveContains(query)
            }) else { return false }
            switch filter {
            case .all: return true
            case .available: return item.canRequest
            case .saved: return item.protected
            case .attempted: return item.lastAttempt != nil
            }
        }
        switch order {
        case .recent: return items
        case .count: return items.sorted { $0.count > $1.count }
        case .name: return items.sorted { $0.sender.localizedStandardCompare($1.sender) == .orderedAscending }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PageHeader(title: "Subscriptions", subtitle: "Mailing lists found in incoming mail and your scans.")
            HStack {
                Button("Scan Mail…") { model.page = .scan }
                Button("Refresh", systemImage: "arrow.clockwise") { lists.refresh() }
                    .labelStyle(.iconOnly)
                Spacer()
                Picker("Show", selection: $filter) {
                    ForEach(Filter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.labelsHidden().fixedSize()
                Picker("Order", selection: $order) {
                    ForEach(Order.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.labelsHidden().fixedSize()
            }
            Text("Select trusted lists for one-click unsubscribe. For other lists, review the original in Mail. Protect a list to exclude it from requests.")
                .font(.callout).foregroundStyle(.secondary)
            if let error = lists.problem { Text(error).foregroundStyle(.orange) }
            if !lists.status.isEmpty { Text(lists.status) }
            if lists.items.isEmpty {
                ContentUnavailableView("No mailing lists yet", systemImage: "newspaper",
                    description: Text("Choose Scan Mail → Subscriptions only to find older lists without using AI."))
            } else if visible.isEmpty {
                ContentUnavailableView.search
            } else {
                List(visible) { item in
                    SubscriptionRow(item: item, selected: $lists.selected.contains(item.id),
                                    protect: { lists.protect(item) }, history: { history = item })
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
            HStack {
                Button("Clear Records…", role: .destructive) { confirmClear = true }
                    .disabled(model.scan.busy)
                Spacer()
                if !lists.selected.isEmpty { Button("Deselect All") { lists.selected = [] } }
                Button("Unsubscribe (\(lists.selected.count))…") {
                    lists.review = lists.items.filter { lists.selected.contains($0.id) && $0.canRequest }
                    reviewing = !lists.review.isEmpty
                }.disabled(lists.selected.isEmpty).buttonStyle(.borderedProminent)
            }
        }
        .padding(.horizontal, 28).padding(.vertical, 20)
        .disabled(lists.sending)
        .searchable(text: $query, prompt: "Sender, mailing list or recipient")
        .onAppear { lists.refresh() }
        .onChange(of: model.scan.running) { _, active in if !active { lists.refresh() } }
        .onChange(of: model.lastExtensionActivity) { _, _ in lists.refresh() }
        .sheet(isPresented: $reviewing) { UnsubscribeReview(lists: lists) }
        .sheet(item: $history) { RequestHistory(list: $0) }
        .confirmationDialog("Clear subscription and scan records?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear Records", role: .destructive) {
                model.scan.results = []
                model.scan.selection = []
                model.scan.status = ""
                lists.clear()
            }
        } message: {
            Text("Removes saved lists, protection, request history, scan results and duplicate tracking. Activity stays. This cannot undo changes in Mail or unsubscribe requests.")
        }
    }
}

private struct SubscriptionRow: View {
    let item: MailingList
    @Binding var selected: Bool
    let protect: () -> Void
    let history: () -> Void

    private var frequency: String {
        let days = Calendar.current.dateComponents([.day], from: item.firstSeen, to: item.received).day ?? 0
        if item.count == 1 { return "1 message" }
        if days == 0 { return "\(item.count) messages in one day" }
        let weekly = Double(item.count) * 7 / Double(days + 1)
        return "\(item.count) messages · \(weekly.formatted(.number.precision(.fractionLength(1))))/week"
    }

    private var mailLink: URL? {
        guard item.messageID.contains("@"),
              let id = "<\(item.messageID)>".addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { return nil }
        return URL(string: "message://\(id)")
    }

    var body: some View {
        HStack(spacing: 12) {
            Toggle("Select \(item.sender)", isOn: $selected)
                .toggleStyle(.checkbox).labelsHidden().disabled(!item.canRequest)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.sender).font(.headline).lineLimit(2).textSelection(.enabled)
                if !item.listID.isEmpty { Text(item.listID).lineLimit(1) }
                if !item.recipient.isEmpty { Text("To \(item.recipient)").lineLimit(1) }
                Text("\(frequency) · \(item.firstSeen.formatted(date: .abbreviated, time: .omitted)) – \(item.received.formatted(date: .abbreviated, time: .omitted))")
                if let attempt = item.lastAttempt {
                    Button(attempt.outcome == "Pending" ? "Unconfirmed · History" : "\(attempt.outcome) · History", action: history)
                        .buttonStyle(.link)
                }
            }.font(.callout)
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                Button(item.protected ? "Unprotect" : "Protect", systemImage: item.protected ? "lock.fill" : "lock.open", action: protect)
                if let mailLink { Link("Show in Mail", destination: mailLink) }
                if !item.protected && item.lastAttempt == nil {
                    Text(item.canRequest ? "One-click" : "Manual only").foregroundStyle(.secondary)
                        .help("Direct requests require an HTTPS one-click link on the sender’s domain and passing DKIM and DMARC checks.")
                }
            }.controlSize(.small)
        }.padding(.vertical, 8)
    }
}

private struct UnsubscribeReview: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var lists: SubscriptionModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Confirm unsubscribe requests").font(Theme.title(22))
            Text("Contact only senders you trust. Each request can confirm your address is active. The sender may take a few days to stop delivery.")
            List(lists.review) { item in
                VStack(alignment: .leading) {
                    Text(item.sender).bold()
                    Text(item.listID)
                    Text("For \(item.recipient) · Send to \(item.endpoint?.host ?? "")").textSelection(.enabled)
                }
            }
            HStack {
                Button("Cancel") { dismiss() }
                Spacer()
                if lists.sending { Text(lists.status) }
                Button("Send \(lists.review.count) Requests", role: .destructive) {
                    Task { await lists.sendConfirmed(); dismiss() }
                }.buttonStyle(.borderedProminent)
            }.disabled(lists.sending)
        }.padding(22).frame(width: 530, height: 420).interactiveDismissDisabled(lists.sending)
    }
}

private struct RequestHistory: View {
    @Environment(\.dismiss) private var dismiss
    let list: MailingList
    @State private var events = [MailingList.Attempt]()
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading) {
            Text(list.sender).font(.headline)
            if let problem { Text(problem) }
            List(Array(events.enumerated()), id: \.offset) { _, event in
                Text("\(event.date.formatted()) · \(event.outcome)")
            }
            Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
        }.padding(22).frame(width: 460, height: 300)
        .onAppear {
            do { events = try ReviewStore(directory: SharedGroup.directory()).attempts(for: list.id) }
            catch { problem = error.localizedDescription }
        }
    }
}
