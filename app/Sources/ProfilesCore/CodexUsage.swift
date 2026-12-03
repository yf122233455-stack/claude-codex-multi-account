import Foundation

/// A Codex account's usage limits as Codex itself last recorded them. Codex writes
/// a `token_count` event with `rate_limits` into its session files after each turn
/// — that local file is the only source (no network, no login data: CLAUDE.md #1/#2).
public struct CodexUsage: Codable, Sendable, Equatable {
    public struct Window: Codable, Sendable, Equatable {
        /// 0–100.
        public let usedPercent: Double
        public let windowMinutes: Int
        public let resetsAt: Date?

        public init(usedPercent: Double, windowMinutes: Int, resetsAt: Date?) {
            self.usedPercent = usedPercent
            self.windowMinutes = windowMinutes
            self.resetsAt = resetsAt
        }

        /// Percent still in use at `now`: a window whose reset time has passed is back to 0.
        public func used(at now: Date) -> Double {
            if let resetsAt, resetsAt <= now { return 0 }
            return min(max(usedPercent, 0), 100)
        }
    }

    /// The short window (5 hours) and the long one (a week).
    public let primary: Window?
    public let secondary: Window?
    public let plan: String?
    /// When Codex recorded these numbers.
    public let observedAt: Date

    public init(primary: Window?, secondary: Window?, plan: String?, observedAt: Date) {
        self.primary = primary
        self.secondary = secondary
        self.plan = plan
        self.observedAt = observedAt
    }

    // MARK: Parsing

    /// One session-file line → usage, or nil if it isn't a `token_count` event
    /// carrying rate limits.
    public static func parse(line: Substring) -> CodexUsage? {
        guard line.contains("\"rate_limits\""),
              let obj = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
              let payload = obj["payload"] as? [String: Any],
              payload["type"] as? String == "token_count",
              let limits = payload["rate_limits"] as? [String: Any] else { return nil }
        let primary = window(limits["primary"])
        let secondary = window(limits["secondary"])
        guard primary != nil || secondary != nil else { return nil }
        let observed = (obj["timestamp"] as? String).flatMap(parseDate) ?? Date.distantPast
        return CodexUsage(primary: primary, secondary: secondary,
                          plan: limits["plan_type"] as? String, observedAt: observed)
    }

    private static func window(_ any: Any?) -> Window? {
        guard let w = any as? [String: Any], let used = (w["used_percent"] as? NSNumber)?.doubleValue else { return nil }
        let minutes = (w["window_minutes"] as? NSNumber)?.intValue ?? 0
        let resets = (w["resets_at"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) }
        return Window(usedPercent: used, windowMinutes: minutes, resetsAt: resets)
    }

    static func parseDate(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }
}

/// Reads the newest usage numbers from a Codex home's `sessions/` folder. Only the
/// few most recently written session files are opened, and only their tail.
public struct CodexUsageReader {
    public let home: URL

    public init(home: URL) { self.home = home }

    /// The most recent usage event, or nil if Codex hasn't recorded any yet.
    public func latest(filesToScan: Int = 3, tailBytes: UInt64 = 256 * 1024) -> CodexUsage? {
        let sessions = home.appendingPathComponent("sessions", isDirectory: true).resolvingSymlinksInPath()
        let fs = FileManager.default
        guard let walker = fs.enumerator(at: sessions, includingPropertiesForKeys: [.contentModificationDateKey],
                                         options: [.skipsHiddenFiles]) else { return nil }
        var files: [(URL, Date)] = []
        for case let url as URL in walker where url.pathExtension == "jsonl" {
            let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            files.append((url, date))
        }
        var best: CodexUsage?
        for (url, _) in files.sorted(by: { $0.1 > $1.1 }).prefix(filesToScan) {
            guard let found = Self.lastUsage(in: url, tailBytes: tailBytes) else { continue }
            if best == nil || found.observedAt > best!.observedAt { best = found }
        }
        return best
    }

    static func lastUsage(in url: URL, tailBytes: UInt64) -> CodexUsage? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        try? handle.seek(toOffset: size > tailBytes ? size - tailBytes : 0)
        let data = (try? handle.readToEnd()) ?? Data()
        let text = String(decoding: data, as: UTF8.self)
        for line in text.split(whereSeparator: \.isNewline).reversed() {
            if let usage = CodexUsage.parse(line: line) { return usage }
        }
        return nil
    }
}

/// When a shared account's desktop started (shared accounts take turns, so the
/// latest start before an event says who was using the shared sessions folder).
public struct CodexLaunchMark: Codable, Sendable, Equatable {
    public let id: String
    public let since: Date
    public init(id: String, since: Date) { self.id = id; self.since = since }
}

/// Shared accounts all write into the stock `sessions/`, so a usage event there
/// belongs to whichever shared account was running when Codex recorded it: the
/// one with the latest known start before the event. With no known start (older
/// history, or Codex opened outside Claude Profiles) it's the stock login.
public func codexUsageOwner(of usage: CodexUsage, launches: [CodexLaunchMark],
                            fallback: String = CodexStat.stockID) -> String {
    launches.filter { $0.since <= usage.observedAt }.max { $0.since < $1.since }?.id ?? fallback
}

/// Add a start to the log (deduped, oldest dropped past `limit`).
public func codexRecordLaunch(_ mark: CodexLaunchMark, in log: [CodexLaunchMark], limit: Int = 50) -> [CodexLaunchMark] {
    guard !log.contains(mark) else { return log }
    return Array((log + [mark]).sorted { $0.since < $1.since }.suffix(limit))
}

// MARK: - Comparing accounts by remaining quota

public extension CodexUsage {
    /// Percent still available right now: the tighter of the two windows, since
    /// hitting either one blocks the account. Nil when no window is known.
    func headroom(at now: Date = Date()) -> Double? {
        let used = [primary, secondary].compactMap { $0?.used(at: now) }
        guard let worst = used.max() else { return nil }
        return max(0, 100 - worst)
    }
}

/// One account in the overview's quota list.
public struct QuotaAccount: Identifiable, Sendable, Equatable {
    public enum Product: String, Sendable { case claude, codex }
    public let id: String
    public let name: String
    public let product: Product
    public let usage: CodexUsage?

    public init(id: String, name: String, product: Product, usage: CodexUsage?) {
        self.id = id
        self.name = name
        self.product = product
        self.usage = usage
    }
}

public enum QuotaRanking {
    /// Accounts with numbers, most headroom first (ties keep input order);
    /// accounts without numbers are returned separately.
    public static func rank(_ accounts: [QuotaAccount], now: Date = Date()) -> (ranked: [QuotaAccount], unknown: [QuotaAccount]) {
        let known = accounts.enumerated().compactMap { i, a in a.usage?.headroom(at: now).map { (i, a, $0) } }
        let ranked = known.sorted { $0.2 != $1.2 ? $0.2 > $1.2 : $0.0 < $1.0 }.map(\.1)
        let unknown = accounts.filter { $0.usage?.headroom(at: now) == nil }
        return (ranked, unknown)
    }

    /// The account to switch to next: most headroom, and some left at all.
    public static func suggestion(_ accounts: [QuotaAccount], now: Date = Date()) -> QuotaAccount? {
        rank(accounts, now: now).ranked.first { ($0.usage?.headroom(at: now) ?? 0) > 0 }
    }

    /// The account closest to its limit (lowest headroom), if any has numbers.
    public static func tightest(_ accounts: [QuotaAccount], now: Date = Date()) -> QuotaAccount? {
        rank(accounts, now: now).ranked.last
    }
}
