import SwiftUI

/// The content loop on the phone: review AI drafts, approve them, and record where the team published them.
struct ContentBoardView: View {
    @Environment(Session.self) private var session
    @State private var board = Loader<[ContentCard]>()
    @State private var stage: ContentStage = .InReview

    var body: some View {
        NavigationStack {
            LoadedContent(loader: board, retry: load) { cards in
                List {
                    Section {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(ContentStage.allCases) { s in
                                    let count = cards.filter { $0.status == s.rawValue }.count
                                    Button { stage = s } label: {
                                        Text("\(s.label) \(count)")
                                            .font(.footnote.weight(.semibold))
                                            .padding(.horizontal, 12).padding(.vertical, 7)
                                            .background(stage == s ? Color.aisoAccent : Color.secondary.opacity(0.12), in: Capsule())
                                            .foregroundStyle(stage == s ? .white : .primary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                    }

                    let shown = cards.filter { $0.status == stage.rawValue }
                    if shown.isEmpty {
                        ContentUnavailableView("Nothing \(stage.label.lowercased())", systemImage: "tray",
                                               description: Text(stage == .InReview ? "Drafts the AI writes show up here for review." : "No content at this stage."))
                    }

                    ForEach(shown) { card in
                        NavigationLink(value: card) { ContentRow(card: card) }
                    }
                }
                .navigationDestination(for: ContentCard.self) { card in
                    ContentDetailView(card: card) { await load() }
                }
            }
            .navigationTitle("Content")
            .refreshable { await load() }
            .task { await load() }
        }
    }

    private func load() async {
        await board.load(session) { try await $0.get("/content") }
    }
}

private struct ContentRow: View {
    let card: ContentCard

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: card.kindIcon)
                .font(.title3).foregroundStyle(Color.aisoAccent)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 4) {
                Text(card.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                Text("\(card.kindLabel) · \(card.channel)").font(.caption).foregroundStyle(.secondary)
                if let error = card.error {
                    Text(error).font(.caption).foregroundStyle(.red).lineLimit(2)
                } else if let cited = card.citedBy {
                    Label("Cited by \(cited)", systemImage: "quote.bubble.fill").font(.caption).foregroundStyle(.green)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

/// One item: its draft (editable in review), and the next step for its stage.
struct ContentDetailView: View {
    @Environment(Session.self) private var session
    @Environment(\.dismiss) private var dismiss
    let card: ContentCard
    let changed: () async -> Void

    @State private var draft = ""
    @State private var imagePrompt = ""
    @State private var liveUrl = ""
    @State private var busy = false
    @State private var message: String?
    @State private var isError = false

    private var status: ContentStage { ContentStage(rawValue: card.status) ?? .Idea }
    private var editable: Bool { session.canEdit && (status == .InReview || status == .Approved) }

    var body: some View {
        Form {
            Section {
                Text(card.title).font(.headline)
                LabeledContent("Kind", value: card.kindLabel)
                LabeledContent("Channel", value: card.channel)
                LabeledContent("Stage", value: status.label)
                if let approvedBy = card.approvedBy { LabeledContent("Approved by", value: approvedBy) }
            } footer: {
                if let rationale = card.rationale { Text(rationale) }
            }

            if card.kind == "ImageAltText", let image = URL(string: card.question) {
                Section("Image") {
                    AsyncImage(url: image) { phase in
                        if let picture = phase.image {
                            picture.resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 8))
                        } else if phase.error != nil {
                            Label("The image didn't load.", systemImage: "photo.badge.exclamationmark").foregroundStyle(.secondary)
                        } else {
                            ProgressView()
                        }
                    }
                    .frame(maxHeight: 240)
                }
            } else {
                Section("Question") { Text(card.question) }
            }

            if let error = card.error {
                Section("Last attempt failed") { Text(error).foregroundStyle(.red) }
            }

            if status != .Idea && status != .Drafting {
                Section(card.kind == "ImageAltText" ? "Alt text" : "Draft") {
                    if editable {
                        TextEditor(text: $draft).frame(minHeight: card.kind == "ImageAltText" ? 80 : 260).font(.callout)
                    } else {
                        Text(card.draft ?? "—").font(.callout).textSelection(.enabled)
                    }
                }

                if card.kind == "SocialPost" {
                    Section("Image idea") {
                        if editable {
                            TextField("Describe the visual", text: $imagePrompt, axis: .vertical)
                        } else {
                            Text(card.imagePrompt ?? "—")
                        }
                    }
                }
            }

            if let live = card.liveUrl, let url = URL(string: live) {
                Section("Published") {
                    Link(destination: url) { Label(url.host() ?? live, systemImage: "safari") }
                    if let note = card.liveNote { Text(note).font(.caption).foregroundStyle(.secondary) }
                }
            }

            if session.canEdit {
                actions
            } else {
                Section { Text("This phone can view only. Analysts and administrators can review content.").font(.caption).foregroundStyle(.secondary) }
            }

            if let message {
                Section { Text(message).foregroundStyle(isError ? .red : .green) }
            }
        }
        .navigationTitle(status.label)
        .navigationBarTitleDisplayMode(.inline)
        .disabled(busy)
        .overlay { if busy { ProgressView().controlSize(.large) } }
        .onAppear {
            draft = card.draft ?? ""
            imagePrompt = card.imagePrompt ?? ""
            liveUrl = card.liveUrl ?? ""
        }
    }

    @ViewBuilder
    private var actions: some View {
        switch status {
        case .Idea:
            Section {
                Button("Write a draft with AI", systemImage: "wand.and.stars") { act("/draft", done: "Queued. The AI writes it within a minute.") }
                Button("Dismiss", systemImage: "xmark", role: .destructive) { act("/dismiss", done: "Dismissed.") }
            }
        case .Drafting:
            Section { Label("The AI is writing this. Pull to refresh the list in a minute.", systemImage: "hourglass") }
        case .InReview:
            Section {
                Button("Approve", systemImage: "checkmark.seal.fill") { act("/approve", body: DraftBody(draft: draft, imagePrompt: nilIfEmpty(imagePrompt)), done: "Approved. Your team can publish it now.") }
                Button("Save changes", systemImage: "square.and.arrow.down") { act("/save", body: DraftBody(draft: draft, imagePrompt: nilIfEmpty(imagePrompt)), done: "Saved.", stay: true) }
                Button("Rewrite with AI", systemImage: "arrow.clockwise") { act("/draft", done: "Queued for a new draft.") }
                Button("Dismiss", systemImage: "xmark", role: .destructive) { act("/dismiss", done: "Dismissed.") }
            }
        case .Approved, .Published, .Live:
            Section {
                TextField("https://… where it was published", text: $liveUrl)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button(status == .Approved ? "Mark as published" : "Update published link", systemImage: "link") {
                    act("/published", body: PublishedBody(url: liveUrl), done: "Saved. AISO checks the page shortly.")
                }
                .disabled(liveUrl.isEmpty)
            } header: {
                Text("Published by your team")
            } footer: {
                Text("AISO never publishes. Paste the live address and AISO checks it, then watches for AI engines citing it.")
            }
            Section {
                if status == .Approved {
                    Button("Save changes", systemImage: "square.and.arrow.down") { act("/save", body: DraftBody(draft: draft, imagePrompt: nilIfEmpty(imagePrompt)), done: "Saved.", stay: true) }
                }
                Button("Back to review", systemImage: "arrow.uturn.backward") { act("/reopen", done: "Back in review.") }
            }
        case .Cited:
            Section { Label("Cited by \(card.citedBy ?? "an AI engine"). The loop is complete.", systemImage: "trophy.fill").foregroundStyle(.green) }
        case .Dismissed:
            Section { Button("Restore", systemImage: "arrow.uturn.backward") { act("/restore", done: "Restored.") } }
        }
    }

    private func nilIfEmpty(_ text: String) -> String? {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : text
    }

    private func act(_ action: String, body: (some Encodable)? = Optional<String>.none, done: String, stay: Bool = false) {
        guard let api = session.api else { return }
        Task {
            busy = true
            defer { busy = false }
            do {
                try await api.post("/content/\(card.id.uuidString.lowercased())\(action)", body: body)
                (message, isError) = (done, false)
                await changed()
                if !stay {
                    try? await Task.sleep(for: .seconds(0.8))
                    dismiss()
                }
            } catch {
                (message, isError) = (Session.describe(error), true)
            }
        }
    }
}
