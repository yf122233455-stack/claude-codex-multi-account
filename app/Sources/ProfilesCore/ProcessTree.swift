import Foundation

/// A parsed `ps -axo pid=,ppid=,pcpu=,rss=` table and per-tree totals — the same
/// attribution model engine.sh uses for Claude (main PID + every descendant, CPU
/// summed per-core so it can exceed 100%, RSS summed). Pure, so it's unit-tested;
/// the app feeds it one `ps` run per tick.
public struct ProcessTable: Sendable {
    public struct Row: Sendable, Equatable {
        public let pid: Int32
        public let ppid: Int32
        public let cpu: Double
        public let rssKB: Int
    }

    public let rows: [Int32: Row]

    public init(rows: [Row]) {
        var map: [Int32: Row] = [:]
        for r in rows { map[r.pid] = r }
        self.rows = map
    }

    /// Parse `ps -axo pid=,ppid=,pcpu=,rss=` output. Malformed lines are skipped.
    public static func parse(_ text: String) -> ProcessTable {
        var out: [Row] = []
        for line in text.split(whereSeparator: \.isNewline) {
            let f = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard f.count >= 4, let pid = Int32(f[0]), let ppid = Int32(f[1]),
                  let cpu = Double(f[2].replacingOccurrences(of: ",", with: ".")),
                  let rss = Int(f[3]) else { continue }
            out.append(Row(pid: pid, ppid: ppid, cpu: cpu, rssKB: rss))
        }
        return ProcessTable(rows: out)
    }

    /// `root` and all its descendants (root first). Empty when `root` isn't listed.
    public func tree(_ root: Int32) -> [Int32] {
        guard rows[root] != nil else { return [] }
        var children: [Int32: [Int32]] = [:]
        for r in rows.values where r.pid != r.ppid { children[r.ppid, default: []].append(r.pid) }
        var out: [Int32] = []
        var queue = [root]
        var seen = Set<Int32>()
        while let pid = queue.first {
            queue.removeFirst()
            guard seen.insert(pid).inserted else { continue }
            out.append(pid)
            queue.append(contentsOf: (children[pid] ?? []).sorted())
        }
        return out
    }

    /// Summed CPU % / memory MB / process count over `root`'s tree.
    public func totals(_ root: Int32) -> (cpu: Double, memMB: Double, procs: Int) {
        let pids = tree(root)
        var cpu = 0.0, kb = 0
        for p in pids { if let r = rows[p] { cpu += r.cpu; kb += r.rssKB } }
        return ((cpu * 10).rounded() / 10, Double(kb) / 1024.0, pids.count)
    }
}

/// One Codex account as the dashboard shows it: identity, whether its desktop app
/// is the one running, live tree metrics when it is, and local launch stats.
public struct CodexStat: Identifiable, Sendable, Equatable {
    public static let stockID = "stock"

    public let id: String
    public let name: String
    public let running: Bool
    public let cpu: Double
    public let mem: Double
    public let procs: Int
    public let opens: Int
    /// `yyyy-MM-dd` of the last open from Claude Profiles, "" if never.
    public let last: String
    /// Shared: uses the stock Codex chats + projects; one shared account runs at a
    /// time (opening another switches). Separate: own chats + projects, can run
    /// alongside any other account. The stock installation is always shared.
    public let shared: Bool
    /// The usage limits Codex last recorded for this account (nil = none seen yet).
    public let usage: CodexUsage?

    public init(id: String, name: String, running: Bool, cpu: Double = 0, mem: Double = 0,
                procs: Int = 0, opens: Int = 0, last: String = "", shared: Bool = true,
                usage: CodexUsage? = nil) {
        self.shared = shared
        self.usage = usage
        self.id = id
        self.name = name
        self.running = running
        self.cpu = cpu
        self.mem = mem
        self.procs = procs
        self.opens = opens
        self.last = last
    }

    public var isStock: Bool { id == Self.stockID }
}
