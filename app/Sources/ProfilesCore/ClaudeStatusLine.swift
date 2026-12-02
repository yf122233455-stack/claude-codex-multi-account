import Foundation

/// Claude subscription limits per profile, via Claude Code's status line.
///
/// Claude Code pipes a JSON status to its `statusLine` command on every refresh;
/// for subscribers it carries `rate_limits.five_hour` / `seven_day`
/// (`used_percentage`, `resets_at`). Each profile's Claude Code config
/// (`~/.claude-code-instances/<slug>/settings.json` — never `~/.claude`, never the
/// default Claude) gets the bundled `ProfilesStatusLine` helper as its status
/// line; it saves just those numbers to `profiles-usage.json` next to the config
/// and prints a short line. No network, no credentials (CLAUDE.md #1/#2).
public enum ClaudeStatusLine {
    public static let helperName = "ProfilesStatusLine"
    public static let usageFileName = "profiles-usage.json"

    // MARK: Parsing the status input

    /// The `rate_limits` windows in one status-line input, or nil if there are none.
    public static func usage(fromStatusInput data: Data, now: Date = Date()) -> CodexUsage? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let limits = obj["rate_limits"] as? [String: Any] else { return nil }
        func window(_ key: String, minutes: Int) -> CodexUsage.Window? {
            guard let w = limits[key] as? [String: Any],
                  let used = (w["used_percentage"] as? NSNumber)?.doubleValue else { return nil }
            let resets = (w["resets_at"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) }
            return CodexUsage.Window(usedPercent: used, windowMinutes: minutes, resetsAt: resets)
        }
        let five = window("five_hour", minutes: 300)
        let week = window("seven_day", minutes: 10080)
        guard five != nil || week != nil else { return nil }
        return CodexUsage(primary: five, secondary: week, plan: nil, observedAt: now)
    }

    /// The line shown at the bottom of Claude Code: "5h 12% · 7d 76%".
    public static func render(_ usage: CodexUsage?, now: Date = Date()) -> String {
        guard let usage else { return "" }
        var parts: [String] = []
        if let w = usage.primary { parts.append("5h \(Int(w.used(at: now).rounded()))%") }
        if let w = usage.secondary { parts.append("7d \(Int(w.used(at: now).rounded()))%") }
        return parts.joined(separator: " · ")
    }

    // MARK: The saved numbers

    public static func usageFile(in configDir: URL) -> URL {
        configDir.appendingPathComponent(usageFileName)
    }

    public static func save(_ usage: CodexUsage, in configDir: URL) throws {
        let data = try JSONEncoder().encode(usage)
        try data.write(to: usageFile(in: configDir), options: .atomic)
    }

    public static func read(in configDir: URL) -> CodexUsage? {
        guard let data = try? Data(contentsOf: usageFile(in: configDir)) else { return nil }
        return try? JSONDecoder().decode(CodexUsage.self, from: data)
    }

    // MARK: Installing into a profile's settings.json

    public enum InstallResult: Equatable {
        case unchanged, installed, removed
        /// The profile already has its own status line; it was left alone.
        case foreign
    }

    public enum InstallError: Error, Equatable { case unreadable }

    /// The command string for a profile: `'<helper>' '<configDir>'`.
    public static func command(helper: String, configDir: URL) -> String {
        "\(shellQuote(helper)) \(shellQuote(configDir.path))"
    }

    static func shellQuote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// Add (or with `enabled: false`, remove) our status line in
    /// `<configDir>/settings.json`, keeping every other setting. A status line
    /// that isn't ours is never replaced; an unparsable file is never touched.
    @discardableResult
    public static func apply(enabled: Bool, helper: String, configDir: URL) throws -> InstallResult {
        let fs = FileManager.default
        let file = configDir.appendingPathComponent("settings.json")
        var root: [String: Any] = [:]
        if let data = try? Data(contentsOf: file), !data.isEmpty {
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw InstallError.unreadable
            }
            root = obj
        }
        let current = root["statusLine"] as? [String: Any]
        let currentCommand = current?["command"] as? String
        let ours = currentCommand?.contains(helperName) ?? false
        if current != nil && !ours { return .foreign }

        if enabled {
            let wanted = command(helper: helper, configDir: configDir)
            if currentCommand == wanted { return .unchanged }
            root["statusLine"] = ["type": "command", "command": wanted, "padding": 0] as [String: Any]
        } else {
            guard ours else { return .unchanged }
            root.removeValue(forKey: "statusLine")
        }
        try fs.createDirectory(at: configDir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try data.write(to: file, options: .atomic)
        return enabled ? .installed : .removed
    }
}
