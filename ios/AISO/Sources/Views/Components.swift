import SwiftUI

extension Color {
    static let aisoNavy = Color(red: 0x14 / 255, green: 0x21 / 255, blue: 0x3D / 255)
    static let aisoAccent = Color(red: 0x1F / 255, green: 0xA6 / 255, blue: 0x7A / 255)

    /// Same bands as the dashboard: good, fair, poor.
    static func score(_ value: Double?) -> Color {
        guard let value else { return .secondary }
        return value >= 70 ? .green : value >= 40 ? .orange : .red
    }
}

/// Loads one value from the API for a screen, with pull-to-refresh and an error to show.
@MainActor
@Observable
final class Loader<Value> {
    private(set) var value: Value?
    private(set) var error: String?
    private(set) var isLoading = false

    func load(_ session: Session, _ fetch: @escaping (APIClient) async throws -> Value) async {
        guard let api = session.api else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            value = try await fetch(api)
            error = nil
        } catch is CancellationError {
        } catch let urlError as URLError where urlError.code == .cancelled {
        } catch APIError.signedOut {
            session.signOut()
        } catch {
            self.error = Session.describe(error)
        }
    }
}

/// Shows a loader's value, a spinner the first time, or its error with a retry.
struct LoadedContent<Value, Content: View>: View {
    let loader: Loader<Value>
    let retry: () async -> Void
    @ViewBuilder let content: (Value) -> Content

    var body: some View {
        if let value = loader.value {
            content(value)
        } else if let error = loader.error {
            ContentUnavailableView {
                Label("Couldn't load", systemImage: "wifi.exclamationmark")
            } description: {
                Text(error)
            } actions: {
                Button("Try again") { Task { await retry() } }.buttonStyle(.borderedProminent)
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct ScoreRing: View {
    let value: Double?
    var size: CGFloat = 64
    var lineWidth: CGFloat = 7

    var body: some View {
        ZStack {
            Circle().stroke(Color.secondary.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(min(max((value ?? 0) / 100, 0), 1)))
                .stroke(Color.score(value), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(value.map { String(format: "%.0f", $0) } ?? "—")
                .font(.system(size: size * 0.32, weight: .bold, design: .rounded))
                .monospacedDigit()
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(value.map { "Score \(Int($0.rounded())) of 100" } ?? "No score yet")
    }
}

struct Pill: View {
    let text: String
    var color: Color = .secondary

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(color.opacity(0.15), in: Capsule())
            .foregroundStyle(color)
    }
}

extension Date {
    var relative: String { formatted(.relative(presentation: .named)) }
}

func priorityColor(_ priority: String) -> Color {
    switch priority {
    case "Critical": .red
    case "High": .orange
    case "Medium": .yellow
    default: .secondary
    }
}

func languageFlag(_ code: String) -> String {
    switch code.prefix(2) {
    case "tr": "🇹🇷"
    case "en": "🇬🇧"
    case "de": "🇩🇪"
    case "ar": "🇸🇦"
    case "ru": "🇷🇺"
    default: "🌐"
    }
}
