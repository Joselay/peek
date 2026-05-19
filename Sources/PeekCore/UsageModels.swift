import Foundation

public struct UsageBucket: Decodable, Equatable, Sendable {
    public let usedPercent: Int
    public let windowDurationMins: Int?
    public let resetsAt: Int64?

    public init(usedPercent: Int, windowDurationMins: Int?, resetsAt: Int64?) {
        self.usedPercent = usedPercent
        self.windowDurationMins = windowDurationMins
        self.resetsAt = resetsAt
    }
}

public struct Credits: Decodable, Equatable, Sendable {
    public let hasCredits: Bool
    public let unlimited: Bool
    public let balance: String?
}

public struct UsageLimit: Decodable, Equatable, Sendable {
    public let limitId: String?
    public let limitName: String?
    public let primary: UsageBucket?
    public let secondary: UsageBucket?
    public let credits: Credits?
    public let planType: String?
    public let rateLimitReachedType: String?

    public init(
        limitId: String?,
        limitName: String?,
        primary: UsageBucket?,
        secondary: UsageBucket?,
        credits: Credits? = nil,
        planType: String? = nil,
        rateLimitReachedType: String? = nil
    ) {
        self.limitId = limitId
        self.limitName = limitName
        self.primary = primary
        self.secondary = secondary
        self.credits = credits
        self.planType = planType
        self.rateLimitReachedType = rateLimitReachedType
    }

    var isSparkLimit: Bool {
        let name = limitName?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        let id = limitId?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        return name.contains("codex-spark") || id.contains("bengalfox")
    }
}

public struct UsageSnapshot: Equatable, Sendable {
    public let fetchedAt: Date
    public let primary: UsageLimit
    public let limits: [UsageLimit]

    public init(fetchedAt: Date, primary: UsageLimit, limits: [UsageLimit]) {
        self.fetchedAt = fetchedAt
        self.primary = primary
        self.limits = limits
    }
}
