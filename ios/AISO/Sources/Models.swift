import Foundation

// JSON shapes of the AISO mobile API (/api/mobile/v1). Names follow the server's camelCase records.

struct Me: Decodable {
    let name: String
    let role: String
    let canEdit: Bool
}

struct DashboardSummary: Decodable {
    let targets: [ChannelSummary]
    let alertThreshold: Int
    let lastRunUtc: Date?
    let runRequested: Bool
    let plansPublished30d: Int
    let auditsInRetention: Int
}

struct ChannelSummary: Decodable, Identifiable, Hashable {
    let id: UUID
    let code: String
    let displayName: String
    let baseUrl: String
    let channelKind: String
    let overallScore: Double?
    let onPageScore: Double?
    let promptVisibilityScore: Double?
    let previousOverallScore: Double?
    let lastStatus: String?
    let lastAuditUtc: Date?
    let activePrompts: Int
    let engines: [EngineRate]
    let trend: [TrendPoint]

    var delta: Double? {
        guard let now = overallScore, let before = previousOverallScore else { return nil }
        return now - before
    }

    var kindLabel: String {
        switch channelKind {
        case "CoreWebPortal": "Website"
        case "DigitalChannel": "Digital channel"
        case "MobileAppStore": "App Store"
        case "Brand": "Brand"
        default: channelKind
        }
    }

    static func == (a: ChannelSummary, b: ChannelSummary) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

struct EngineRate: Decodable, Identifiable {
    var id: String { engineKey ?? engine }
    let engine: String
    let evaluated: Int
    let visible: Int
    let cited: Int
    let simulated: Bool
    let asOfUtc: Date?
    let engineKey: String?
    let rate: Double
    let citedRate: Double
}

struct TrendPoint: Decodable, Identifiable {
    var id: Date { atUtc }
    let atUtc: Date
    let overall: Double
    let onPage: Double
    let prompt: Double
}

struct RunState: Decodable {
    let queued: Bool
    let running: RunProgress?
}

struct RunProgress: Decodable {
    let startedAtUtc: Date
    let stage: String
    let target: String?
    let targetsDone: Int
    let targetsTotal: Int
    let answersDone: Int
    let answersTotal: Int
    let lastEngine: String?

    var fraction: Double {
        answersTotal > 0 ? Double(answersDone) / Double(answersTotal)
            : targetsTotal > 0 ? Double(targetsDone) / Double(targetsTotal) : 0
    }
}

struct BrandInsights: Decodable {
    let answersAnalyzed: Int
    let fromSimulatedOnly: Bool
    let shareOfVoice: [BrandMention]
    let sources: [SourceGroup]
    let asOfUtc: Date
}

struct BrandMention: Decodable, Identifiable {
    var id: String { brand }
    let brand: String
    let answers: Int
    let isOwn: Bool
}

struct SourceGroup: Decodable, Identifiable {
    var id: String { category }
    let category: String
    let citations: Int
    let topHosts: [String]
}

struct Suggestion: Decodable, Identifiable, Hashable {
    var id: String { channelCode + "|" + key }
    let key: String
    let channelCode: String
    let channel: String
    let title: String
    let detail: String
    let priority: String
    let category: String
    let owner: String
    let engines: [String]
    let evidence: String
    let status: String
    let statusDetail: String
    let engineTips: [EngineTip]

    static func == (a: Suggestion, b: Suggestion) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    var statusLabel: String {
        switch status {
        case "ToDo": "To do"
        case "LiveAwaitingEngines": "Live, waiting for AI"
        case "Confirmed": "Confirmed"
        default: status
        }
    }
}

struct EngineTip: Decodable, Hashable {
    let engine: String
    let tip: String
}

struct Answer: Decodable, Identifiable, Hashable {
    let id: UUID
    let atUtc: Date
    let channelCode: String
    let channel: String
    let engineKey: String
    let engine: String
    let languageCode: String
    let prompt: String
    let excerpt: String?
    let matchedKeywords: [String]
    let brandKeywords: [String]
    let mentionsBrand: Bool
    let citesOwnedDomain: Bool
    let sources: [CitedSource]
    let error: String?

    var isVisible: Bool { mentionsBrand || citesOwnedDomain }

    static func == (a: Answer, b: Answer) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

struct CitedSource: Decodable, Hashable {
    let host: String
    let url: String
    let isOwned: Bool
}

struct AnswerFacets: Decodable {
    struct Engine: Decodable, Hashable { let key: String; let name: String }
    struct Channel: Decodable, Hashable { let code: String; let name: String }
    let engines: [Engine]
    let channels: [Channel]
    let languages: [String]
}

struct SeoChannel: Decodable, Identifiable {
    var id: String { code }
    let code: String
    let channel: String
    let baseUrl: String
    let asOfUtc: Date
    let health: Double
    let previousHealth: Double?
    let pagesChecked: Int
    let issues: [SeoIssue]
    let topics: [TopicMatch]
}

struct SeoIssue: Decodable, Identifiable {
    var id: String { key }
    let key: String
    let title: String
    let why: String
    let weight: Int
    let pages: Int
    let total: Int
    let siteWide: Bool
    let examples: [String]
    let note: String?
}

struct TopicMatch: Decodable, Identifiable {
    var id: String { languageCode + question }
    let question: String
    let languageCode: String
    let pageUrl: String?
    let pageTitle: String?
}

struct ContentCard: Decodable, Identifiable, Hashable {
    let id: UUID
    let channel: String
    let channelKind: String
    let kind: String
    let status: String
    let title: String
    let question: String
    let languageCode: String
    let source: String
    let rationale: String?
    let draft: String?
    let imagePrompt: String?
    let platform: String?
    let liveUrl: String?
    let liveNote: String?
    let liveCheckedAtUtc: Date?
    let citedBy: String?
    let citedAtUtc: Date?
    let approvedBy: String?
    let error: String?
    let updatedAtUtc: Date
    let brand: String
    let host: String

    static func == (a: ContentCard, b: ContentCard) -> Bool { a.id == b.id && a.status == b.status && a.updatedAtUtc == b.updatedAtUtc }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    var kindLabel: String {
        switch kind {
        case "Article": "Web page"
        case "SocialPost": "Social post\(platform.map { " · \($0)" } ?? "")"
        case "AppStoreText": "App Store text"
        case "ImageAltText": "Alt text"
        default: kind
        }
    }

    var kindIcon: String {
        switch kind {
        case "Article": "doc.richtext"
        case "SocialPost": "bubble.left.and.text.bubble.right"
        case "AppStoreText": "app.badge"
        case "ImageAltText": "photo"
        default: "doc"
        }
    }
}

enum ContentStage: String, CaseIterable, Identifiable {
    case Idea, Drafting, InReview, Approved, Published, Live, Cited, Dismissed
    var id: String { rawValue }

    var label: String {
        switch self {
        case .InReview: "In review"
        default: rawValue
        }
    }
}

struct DraftBody: Encodable {
    let draft: String
    let imagePrompt: String?
}

struct PublishedBody: Encodable {
    let url: String
}
