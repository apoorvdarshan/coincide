import SwiftUI

struct SupportView: View {
    var body: some View {
        PageScroll(title: "Support", subtitle: "Coincide is free and open source. If it saves you time, here is how to help.") {
            LinkSection(title: "Chip in") {
                LinkRow(title: "Ko-fi", detail: "Buy me a coffee", symbol: "cup.and.saucer", url: "https://ko-fi.com/apoorvdarshan")
                LinkRow(title: "GitHub Sponsors", detail: "Sponsor the work each month", symbol: "heart", url: "https://github.com/sponsors/apoorvdarshan")
            }

            LinkSection(title: "Free ways to help") {
                LinkRow(title: "Star it on GitHub", detail: "Helps other people find it", symbol: "star", url: AboutView.repository)
                LinkRow(title: "Upvote on Product Hunt", detail: "Or leave a review there", symbol: "arrowtriangle.up", url: AboutView.productHunt)
                LinkRow(title: "Report a bug or ask for a feature", detail: "Opens a new GitHub issue", symbol: "ladybug", url: AboutView.repository + "/issues/new")
            }

            ShareLink(item: URL(string: AboutView.website)!, message: Text("Coincide: an open-source AI spam filter for Apple Mail")) {
                Label("Share Coincide", systemImage: "square.and.arrow.up")
            }
            .controlSize(.large)
        }
    }
}
