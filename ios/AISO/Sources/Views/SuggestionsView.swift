import SwiftUI

/// What to change to be named and cited more often, by status and priority.
struct SuggestionsView: View {
    @Environment(Session.self) private var session
    @State private var feed = Loader<[Suggestion]>()
    @State private var status = "ToDo"

    var body: some View {
        NavigationStack {
            LoadedContent(loader: feed, retry: load) { all in
                let shown = all.filter { $0.status == status }
                List {
                    Section {
                        Picker("Status", selection: $status) {
                            Text("To do (\(all.filter { $0.status == "ToDo" }.count))").tag("ToDo")
                            Text("Live (\(all.filter { $0.status == "LiveAwaitingEngines" }.count))").tag("LiveAwaitingEngines")
                            Text("Done (\(all.filter { $0.status == "Confirmed" }.count))").tag("Confirmed")
                        }
                        .pickerStyle(.segmented)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                    }

                    if shown.isEmpty {
                        ContentUnavailableView("Nothing here", systemImage: "checkmark.circle", description: Text("No suggestions with this status."))
                    }

                    ForEach(["Critical", "High", "Medium", "Low"], id: \.self) { priority in
                        let items = shown.filter { $0.priority == priority }
                        if !items.isEmpty {
                            Section(priority) {
                                ForEach(items) { item in
                                    NavigationLink(value: item) { SuggestionRow(item: item) }
                                }
                            }
                        }
                    }
                }
                .navigationDestination(for: Suggestion.self) { SuggestionDetailView(item: $0) }
            }
            .navigationTitle("Suggestions")
            .refreshable { await load() }
            .task { await load() }
        }
    }

    private func load() async {
        await feed.load(session) { try await $0.get("/suggestions") }
    }
}

private struct SuggestionRow: View {
    let item: Suggestion

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle().fill(priorityColor(item.priority)).frame(width: 8, height: 8).padding(.top, 6)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title).font(.subheadline.weight(.semibold)).lineLimit(3)
                Text("\(item.channel) · \(item.owner)").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

struct SuggestionDetailView: View {
    let item: Suggestion

    var body: some View {
        List {
            Section {
                Text(item.title).font(.title3.bold())
                HStack {
                    Pill(text: item.priority, color: priorityColor(item.priority))
                    Pill(text: item.statusLabel, color: item.status == "Confirmed" ? .green : item.status == "ToDo" ? .orange : .blue)
                    Pill(text: item.owner)
                }
            } footer: {
                Text(item.channel)
            }

            Section("What to do") { Text(item.detail).font(.callout) }

            if !item.evidence.isEmpty {
                Section("Why") { Text(item.evidence).font(.callout) }
            }

            if !item.statusDetail.isEmpty {
                Section("Status") { Text(item.statusDetail).font(.callout) }
            }

            if !item.engineTips.isEmpty {
                Section("Per engine") {
                    ForEach(item.engineTips, id: \.self) { tip in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(tip.engine).font(.caption.weight(.semibold))
                            Text(tip.tip).font(.callout)
                        }
                    }
                }
            }
        }
        .navigationTitle(item.channel)
        .navigationBarTitleDisplayMode(.inline)
    }
}
