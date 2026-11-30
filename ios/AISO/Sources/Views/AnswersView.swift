import SwiftUI

/// What the AI engines answered to the test questions, filtered like the dashboard's Answers tab.
struct AnswersView: View {
    @Environment(Session.self) private var session
    @State private var answers = Loader<[Answer]>()
    @State private var facets = Loader<AnswerFacets>()
    @State private var visibility = "all"
    @State private var engine = ""
    @State private var channel = ""
    @State private var search = ""

    var body: some View {
        NavigationStack {
            LoadedContent(loader: answers, retry: load) { rows in
                List {
                    Section {
                        Picker("Show", selection: $visibility) {
                            Text("All").tag("all")
                            Text("Shows brand").tag("visible")
                            Text("Missing").tag("missing")
                        }
                        .pickerStyle(.segmented)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                    }

                    if rows.isEmpty {
                        ContentUnavailableView("No answers", systemImage: "text.bubble", description: Text("Nothing matches these filters."))
                    }

                    ForEach(rows) { answer in
                        NavigationLink(value: answer) { AnswerRow(answer: answer) }
                    }
                }
                .navigationDestination(for: Answer.self) { AnswerDetailView(answer: $0) }
            }
            .navigationTitle("Answers")
            .searchable(text: $search, prompt: "Question or answer text")
            .onSubmit(of: .search) { Task { await load() } }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { filterMenu }
            }
            .refreshable { await load() }
            .task { await facets.load(session) { try await $0.get("/answers/facets") } }
            .task(id: "\(visibility)|\(engine)|\(channel)") { await load() }
        }
    }

    private var filterMenu: some View {
        Menu {
            Picker("Engine", selection: $engine) {
                Text("All engines").tag("")
                ForEach(facets.value?.engines ?? [], id: \.key) { Text($0.name).tag($0.key) }
            }
            Picker("Channel", selection: $channel) {
                Text("All channels").tag("")
                ForEach(facets.value?.channels ?? [], id: \.code) { Text($0.name).tag($0.code) }
            }
        } label: {
            Image(systemName: engine.isEmpty && channel.isEmpty ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
        }
        .accessibilityLabel("Filter")
    }

    private func load() async {
        let query: [String: String?] = ["visibility": visibility, "engine": engine, "channel": channel, "search": search]
        await answers.load(session) { try await $0.get("/answers", query: query) }
    }
}

private struct AnswerRow: View {
    let answer: Answer

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: answer.error != nil ? "exclamationmark.octagon.fill" : answer.isVisible ? "checkmark.circle.fill" : "eye.slash.fill")
                    .foregroundStyle(answer.error != nil ? .red : answer.isVisible ? .green : .orange)
                Text(answer.engine).font(.caption.weight(.semibold))
                Text("· \(answer.channel)").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text(languageFlag(answer.languageCode)).font(.caption)
            }
            Text(answer.prompt).font(.subheadline.weight(.medium)).lineLimit(2)
            if let excerpt = answer.excerpt ?? answer.error {
                Text(excerpt).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .padding(.vertical, 2)
    }
}

struct AnswerDetailView: View {
    let answer: Answer

    var body: some View {
        List {
            Section {
                Text(answer.prompt).font(.headline)
                HStack {
                    Pill(text: answer.mentionsBrand ? "Names the brand" : "Brand not named", color: answer.mentionsBrand ? .green : .orange)
                    Pill(text: answer.citesOwnedDomain ? "Cites your site" : "Your site not cited", color: answer.citesOwnedDomain ? .green : .secondary)
                }
            } footer: {
                Text("\(answer.engine) · \(answer.channel) · \(answer.atUtc.formatted(date: .abbreviated, time: .shortened))")
            }

            if let error = answer.error {
                Section("Error") { Text(error).foregroundStyle(.red) }
            }

            if let excerpt = answer.excerpt {
                Section("Answer") {
                    Text(highlighted(excerpt)).font(.callout).textSelection(.enabled)
                }
            }

            if !answer.sources.isEmpty {
                Section("Sources cited") {
                    ForEach(answer.sources, id: \.url) { source in
                        if let url = URL(string: source.url) {
                            Link(destination: url) {
                                HStack {
                                    Image(systemName: source.isOwned ? "checkmark.seal.fill" : "link")
                                        .foregroundStyle(source.isOwned ? Color.aisoAccent : .secondary)
                                    Text(source.host).foregroundStyle(.primary)
                                    Spacer()
                                    if source.isOwned { Pill(text: "yours", color: .aisoAccent) }
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(answer.engine)
        .navigationBarTitleDisplayMode(.inline)
    }

    /// The brand keywords the answer matched, in bold accent colour.
    private func highlighted(_ text: String) -> AttributedString {
        var result = AttributedString(text)
        for keyword in Set(answer.matchedKeywords + answer.brandKeywords) where keyword.count > 1 {
            var searchRange = result.startIndex ..< result.endIndex
            while let range = result[searchRange].range(of: keyword, options: [.caseInsensitive, .diacriticInsensitive]) {
                result[range].foregroundColor = .aisoAccent
                result[range].font = .callout.bold()
                searchRange = range.upperBound ..< result.endIndex
            }
        }
        return result
    }
}
