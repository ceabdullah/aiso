import SwiftUI

struct MoreView: View {
    @Environment(Session.self) private var session
    @State private var confirmSignOut = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink { SeoView() } label: { Label("Technical SEO", systemImage: "stethoscope") }
                }

                Section("This phone") {
                    LabeledContent("Signed in as", value: session.me?.name ?? "…")
                    LabeledContent("Role", value: session.me?.role ?? "…")
                    if let server = session.server {
                        LabeledContent("Server", value: server.host() ?? server.absoluteString)
                    }
                    Button("Unpair this phone", role: .destructive) { confirmSignOut = true }
                }

                Section {
                    Text("AISO checks how ChatGPT, Gemini, Perplexity, Claude and other AI engines answer customer questions about the bank, and what to change to be named and cited more often.")
                        .font(.footnote).foregroundStyle(.secondary)
                } footer: {
                    Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")")
                }
            }
            .navigationTitle("More")
            .confirmationDialog("Unpair this phone?", isPresented: $confirmSignOut, titleVisibility: .visible) {
                Button("Unpair", role: .destructive) { session.signOut() }
            } message: {
                Text("You'll need a new pairing link to use AISO again. An administrator can also revoke the phone in the Security tab.")
            }
        }
    }
}

/// Each website's technical SEO health, its issues, and which page answers each customer question.
struct SeoView: View {
    @Environment(Session.self) private var session
    @State private var seo = Loader<[SeoChannel]>()

    var body: some View {
        LoadedContent(loader: seo, retry: load) { channels in
            List {
                if channels.isEmpty {
                    ContentUnavailableView("No crawl yet", systemImage: "stethoscope", description: Text("Run an audit to crawl the websites."))
                }

                ForEach(channels) { channel in
                    Section {
                        HStack(spacing: 14) {
                            ScoreRing(value: channel.health, size: 56, lineWidth: 6)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Health").font(.caption).foregroundStyle(.secondary)
                                if let previous = channel.previousHealth {
                                    let delta = channel.health - previous
                                    Text(String(format: "%+.1f since the last crawl", delta)).font(.caption).foregroundStyle(delta >= 0 ? .green : .red)
                                }
                                Text("\(channel.pagesChecked) pages · \(channel.asOfUtc.relative)").font(.caption).foregroundStyle(.secondary)
                            }
                        }

                        ForEach(channel.issues) { issue in
                            DisclosureGroup {
                                VStack(alignment: .leading, spacing: 6) {
                                    if !issue.why.isEmpty { Text(issue.why).font(.caption) }
                                    if let note = issue.note { Text(note).font(.caption).foregroundStyle(.secondary) }
                                    ForEach(issue.examples.prefix(3), id: \.self) { example in
                                        Text(example).font(.caption2.monospaced()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                                    }
                                }
                            } label: {
                                HStack {
                                    Text(issue.title).font(.subheadline)
                                    Spacer()
                                    Text(issue.siteWide ? "site" : "\(issue.pages)/\(issue.total)")
                                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                }
                            }
                        }

                        let gaps = channel.topics.filter { $0.pageUrl == nil }
                        if !gaps.isEmpty {
                            DisclosureGroup("\(gaps.count) questions without a page") {
                                ForEach(gaps) { topic in
                                    Text("\(languageFlag(topic.languageCode)) \(topic.question)").font(.caption)
                                }
                            }
                        }
                    } header: {
                        Text(channel.channel)
                    }
                }
            }
        }
        .navigationTitle("Technical SEO")
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        await seo.load(session) { try await $0.get("/seo") }
    }
}
