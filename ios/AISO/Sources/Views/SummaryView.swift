import Charts
import SwiftUI

/// Each channel's score and how often each AI engine shows the brand, plus starting an audit.
struct SummaryView: View {
    @Environment(Session.self) private var session
    @State private var summary = Loader<DashboardSummary>()
    @State private var brand = Loader<BrandInsights?>()
    @State private var run = Loader<RunState>()
    @State private var runError: String?

    var body: some View {
        NavigationStack {
            LoadedContent(loader: summary, retry: load) { data in
                List {
                    Section { RunCard(state: run.value, lastRunUtc: data.lastRunUtc, canEdit: session.canEdit, error: runError, start: startRun) }

                    Section("Channels") {
                        ForEach(data.targets) { channel in
                            NavigationLink(value: channel) { ChannelRow(channel: channel, threshold: data.alertThreshold) }
                        }
                    }

                    if case let insights?? = brand.value, !insights.shareOfVoice.isEmpty {
                        Section {
                            ShareOfVoiceView(insights: insights)
                        } header: {
                            Text("Share of voice")
                        } footer: {
                            Text("Banks the engines named in \(insights.answersAnalyzed) answers\(insights.fromSimulatedOnly ? ", from simulated engines only" : "").")
                        }
                    }
                }
                .navigationDestination(for: ChannelSummary.self) { ChannelDetailView(channel: $0) }
            }
            .navigationTitle("Summary")
            .refreshable { await load() }
            .task { await load() }
            .task(id: run.value?.queued == true || run.value?.running != nil) { await pollRun() }
        }
    }

    private func load() async {
        async let a: Void = summary.load(session) { try await $0.get("/summary") }
        async let b: Void = brand.load(session) { api -> BrandInsights? in try? await api.get("/brand") }
        async let c: Void = run.load(session) { try await $0.get("/run") }
        _ = await (a, b, c)
    }

    /// While an audit is queued or running, follow its progress; reload the scores when it ends.
    private func pollRun() async {
        guard run.value?.queued == true || run.value?.running != nil else { return }
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(5))
            await run.load(session) { try await $0.get("/run") }
            if run.value?.queued == false, run.value?.running == nil {
                await summary.load(session) { try await $0.get("/summary") }
                return
            }
        }
    }

    private func startRun() async {
        guard let api = session.api else { return }
        do {
            runError = nil
            let state: RunState = try await api.post("/run")
            await run.load(session) { _ in state }
        } catch {
            runError = Session.describe(error)
        }
    }
}

private struct RunCard: View {
    let state: RunState?
    let lastRunUtc: Date?
    let canEdit: Bool
    let error: String?
    let start: () async -> Void
    @State private var confirming = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let running = state?.running {
                HStack {
                    ProgressView().controlSize(.small)
                    Text("Audit running · \(running.stage)").font(.subheadline.weight(.semibold))
                }
                ProgressView(value: running.fraction)
                Text([running.target, running.answersTotal > 0 ? "\(running.answersDone)/\(running.answersTotal) answers" : nil, running.lastEngine]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
            } else if state?.queued == true {
                Label("Audit queued. The worker starts it within a minute.", systemImage: "clock")
                    .font(.subheadline)
            } else {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Last audit").font(.caption).foregroundStyle(.secondary)
                        Text(lastRunUtc?.relative ?? "never").font(.subheadline.weight(.semibold))
                    }
                    Spacer()
                    if canEdit {
                        Button("Run audit", systemImage: "play.fill") { confirming = true }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }

            if let error {
                Text(error).font(.caption).foregroundStyle(.red)
            }
        }
        .padding(.vertical, 4)
        .confirmationDialog("Audit all channels now?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Run audit") { Task { await start() } }
        } message: {
            Text("Every switched-on AI engine answers every test question. Paid engines are charged for their answers.")
        }
    }
}

private struct ChannelRow: View {
    let channel: ChannelSummary
    let threshold: Int

    var body: some View {
        HStack(spacing: 14) {
            ScoreRing(value: channel.overallScore, size: 54, lineWidth: 6)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(channel.displayName).font(.headline)
                    if let score = channel.overallScore, score < Double(threshold) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).font(.caption)
                            .accessibilityLabel("Below the alert threshold")
                    }
                }
                Text(channel.kindLabel).font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 4) {
                    ForEach(channel.engines) { engine in
                        Pill(text: "\(shortName(engine.engine)) \(Int(engine.rate.rounded()))%", color: engine.simulated ? .secondary : Color.score(engine.rate))
                    }
                }
            }
            Spacer(minLength: 0)
            if let delta = channel.delta, abs(delta) >= 0.5 {
                Label(String(format: "%+.0f", delta), systemImage: delta > 0 ? "arrow.up" : "arrow.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(delta > 0 ? .green : .red)
                    .labelStyle(.titleAndIcon)
            }
        }
        .padding(.vertical, 4)
    }

    private func shortName(_ engine: String) -> String {
        engine.split(separator: " ").first.map(String.init) ?? engine
    }
}

private struct ShareOfVoiceView: View {
    let insights: BrandInsights

    var body: some View {
        let top = Array(insights.shareOfVoice.prefix(6))
        Chart(top) { mention in
            BarMark(x: .value("Answers", mention.answers), y: .value("Bank", mention.brand))
                .foregroundStyle(mention.isOwn ? Color.aisoAccent : Color.secondary.opacity(0.5))
                .annotation(position: .trailing) { Text("\(mention.answers)").font(.caption2).foregroundStyle(.secondary) }
        }
        .chartXAxis(.hidden)
        .frame(height: CGFloat(top.count) * 30 + 10)
        .padding(.vertical, 6)
    }
}

/// One channel: score breakdown, its 30-day trend and each engine's visibility.
struct ChannelDetailView: View {
    let channel: ChannelSummary

    var body: some View {
        List {
            Section {
                HStack(spacing: 18) {
                    ScoreRing(value: channel.overallScore, size: 92, lineWidth: 10)
                    VStack(alignment: .leading, spacing: 8) {
                        metric("On-page", channel.onPageScore)
                        metric("AI visibility", channel.promptVisibilityScore)
                        if let at = channel.lastAuditUtc {
                            Text("Audited \(at.relative)").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.vertical, 6)
            }

            if channel.trend.count > 1 {
                Section("Last 30 days") {
                    Chart(channel.trend) { point in
                        LineMark(x: .value("Date", point.atUtc), y: .value("Score", point.overall))
                            .foregroundStyle(Color.aisoAccent)
                            .interpolationMethod(.monotone)
                        AreaMark(x: .value("Date", point.atUtc), y: .value("Score", point.overall))
                            .foregroundStyle(Color.aisoAccent.opacity(0.12).gradient)
                            .interpolationMethod(.monotone)
                    }
                    .chartYScale(domain: 0 ... 100)
                    .frame(height: 170)
                    .padding(.vertical, 6)
                }
            }

            Section {
                ForEach(channel.engines) { engine in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(engine.engine).font(.subheadline.weight(.semibold))
                            if engine.simulated { Pill(text: "simulated") }
                            Spacer()
                            Text("\(Int(engine.rate.rounded()))%").font(.subheadline.weight(.bold)).monospacedDigit()
                                .foregroundStyle(Color.score(engine.rate))
                        }
                        ProgressView(value: engine.rate / 100).tint(Color.score(engine.rate))
                        Text("Shows the brand in \(engine.visible) of \(engine.evaluated) answers · cites your site in \(engine.cited)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            } header: {
                Text("AI engines")
            } footer: {
                Text("Simulated engines answer without web search, so they don't count towards the score.")
            }

            Section {
                LabeledContent("Test questions", value: "\(channel.activePrompts)")
                if let url = URL(string: channel.baseUrl) {
                    Link(destination: url) { LabeledContent("Address", value: url.host() ?? channel.baseUrl) }
                }
            }
        }
        .navigationTitle(channel.displayName)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func metric(_ title: String, _ value: Double?) -> some View {
        HStack {
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            Spacer()
            Text(value.map { String(format: "%.0f", $0) } ?? "—").font(.subheadline.weight(.semibold)).monospacedDigit()
                .foregroundStyle(Color.score(value))
        }
    }
}
