import Foundation

public enum UsageFormatting {
    public static func remainingPercent(usedPercent: Int) -> Int {
        if usedPercent < 0 {
            return 100
        }
        if usedPercent > 100 {
            return 0
        }
        return 100 - usedPercent
    }

    public static func optionalRemainingPercent(_ bucket: UsageBucket?) -> Int? {
        guard let bucket else {
            return nil
        }
        return remainingPercent(usedPercent: bucket.usedPercent)
    }

    public static func windowLabel(minutes: Int?) -> String {
        guard let minutes, minutes > 0 else {
            return "primary"
        }
        if minutes % (7 * 24 * 60) == 0 {
            return "\(minutes / (7 * 24 * 60))w"
        }
        if minutes % (24 * 60) == 0 {
            return "\(minutes / (24 * 60))d"
        }
        if minutes % 60 == 0 {
            return "\(minutes / 60)h"
        }
        return "\(minutes)m"
    }

    public static func resetText(epoch: Int64?, now: Date = Date(), calendar: Calendar = .current) -> String {
        guard let epoch, epoch > 0 else {
            return "unknown"
        }

        let resetDate = Date(timeIntervalSince1970: TimeInterval(epoch))
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")

        if calendar.isDate(resetDate, inSameDayAs: now) {
            formatter.dateStyle = .none
            formatter.timeStyle = .short
        } else {
            formatter.dateFormat = "MMM d, yyyy h:mm a"
        }

        return formatter.string(from: resetDate)
    }

    public static func untilText(epoch: Int64?, now: Date = Date()) -> String {
        guard let epoch, epoch > 0 else {
            return "unknown"
        }

        var remaining = Int(Date(timeIntervalSince1970: TimeInterval(epoch)).timeIntervalSince(now).rounded())
        if remaining < 0 {
            return "now"
        }

        let days = remaining / 86_400
        remaining %= 86_400
        let hours = remaining / 3600
        remaining %= 3600
        let minutes = remaining / 60

        var parts: [String] = []
        if days > 0 {
            parts.append(unit(days, singular: "day"))
        }
        if hours > 0 {
            parts.append(unit(hours, singular: "hour"))
        }
        if days == 0 && minutes > 0 {
            parts.append(unit(minutes, singular: "minute"))
        }

        if parts.isEmpty {
            return "less than 1 minute left"
        }

        return "in \(parts.prefix(2).joined(separator: " "))"
    }

    public static func percentText(_ percent: Int?) -> String {
        guard let percent else {
            return "n/a"
        }
        return "\(percent)%"
    }

    public static func displayLimitLabel(_ limit: UsageLimit) -> String {
        let name = limit.limitName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !name.isEmpty {
            return name
        }

        let id = limit.limitId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if id.lowercased() == "codex" {
            return "Codex"
        }
        return id.isEmpty ? "Codex" : id
    }

    private static func unit(_ value: Int, singular: String) -> String {
        value == 1 ? "1 \(singular)" : "\(value) \(singular)s"
    }
}
