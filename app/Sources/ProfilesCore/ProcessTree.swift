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
        /// Executable path or name (`comm`), "" when the table had no such column.
        public var name: String = ""
    }

    public let rows: [Int32: Row]

    public init(rows: [Row]) {
        var map: [Int32: Row] = [:]
        for r in rows { map[r.pid] = r }
        self.rows = map
    }

    /// Parse `ps -axo pid=,ppid=,pcpu=,rss=[,comm=]` output (comm last, may hold
    /// spaces). Malformed lines are skipped.
    public static func parse(_ text: String) -> ProcessTable {
        var out: [Row] = []
        for line in text.split(whereSeparator: \.isNewline) {
            let f = line.split(maxSplits: 4, omittingEmptySubsequences: true, whereSeparator: { $0 == " " || $0 == "\t" })
            guard f.count >= 4, let pid = Int32(f[0]), let ppid = Int32(f[1]),
                  let cpu = Double(f[2].replacingOccurrences(of: ",", with: ".")),
                  let rss = Int(f[3]) else { continue }
            let name = f.count > 4 ? String(f[4]).trimmingCharacters(in: .whitespaces) : ""
            out.append(Row(pid: pid, ppid: ppid, cpu: cpu, rssKB: rss, name: name))
        }
        return ProcessTable(rows: out)
    }

    /// The `ps` arguments this table expects.
    public static let psArguments = ["-axo", "pid=,ppid=,pcpu=,rss=,comm="]

    /// Summed usage over several process trees (overlaps counted once).
    public func usage(of roots: [Int32]) -> CLIUsage? {
        var seen = Set<Int32>()
        var cpu = 0.0, kb = 0
        var sessions = 0
        for root in roots where rows[root] != nil {
            sessions += 1
            for p in tree(root) where seen.insert(p).inserted {
                if let r = rows[p] { cpu += r.cpu; kb += r.rssKB }
            }
        }
        guard sessions > 0 else { return nil }
        return CLIUsage(sessions: sessions, cpu: (cpu * 10).rounded() / 10, memMB: Double(kb) / 1024.0)
    }

    /// Codex CLI processes: the native `codex` binary, not anything inside an app
    /// bundle or the desktop's app-server. For each, the root to measure: its npm
    /// `node` launcher when it has one, else itself.
    public func codexCLIProcesses() -> [(pid: Int32, root: Int32)] {
        rows.values.compactMap { r in
            guard (r.name as NSString).lastPathComponent == "codex",
                  !r.name.contains(".app/"), !r.name.contains("/packages/app-server") else { return nil }
            let parent = rows[r.ppid]
            let root = (parent.map { ($0.name as NSString).lastPathComponent == "node" } ?? false) ? r.ppid : r.pid
            return (r.pid, root)
        }
        .sorted { $0.pid < $1.pid }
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
    /// Codex CLI sessions running as this account (nil = none).
    public let cli: CLIUsage?

    public init(id: String, name: String, running: Bool, cpu: Double = 0, mem: Double = 0,
                procs: Int = 0, opens: Int = 0, last: String = "", shared: Bool = true,
                usage: CodexUsage? = nil, cli: CLIUsage? = nil) {
        self.shared = shared
        self.usage = usage
        self.cli = cli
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

/// CPU / memory of an account's command-line sessions (Claude Code or Codex CLI).
public struct CLIUsage: Sendable, Equatable {
    public let sessions: Int
    /// Summed per-core CPU % (can exceed 100, like Activity Monitor).
    public let cpu: Double
    public let memMB: Double

    public init(sessions: Int, cpu: Double, memMB: Double) {
        self.sessions = sessions
        self.cpu = cpu
        self.memMB = memMB
    }
}

/// Which Codex home a CLI process uses, from the paths of its open files (`lsof`
/// names only). Codex keeps a lock under `<CODEX_HOME>/tmp/arg0…` for its whole
/// life, and a shared account's home differs from the stock one even though
/// they share chats. Returns the id of the matching home (longest match wins).
public func codexCLIOwner(openFiles: [String], homes: [(id: String, path: String)]) -> String? {
    var best: (id: String, len: Int)?
    for home in homes {
        let prefix = home.path.hasSuffix("/") ? home.path : home.path + "/"
        guard openFiles.contains(where: { $0.hasPrefix(prefix + "tmp/arg0") }) else { continue }
        if best == nil || prefix.count > best!.len { best = (home.id, prefix.count) }
    }
    return best?.id
}

/// An account's command-line sessions for the dashboard: current usage plus the
/// recent CPU / memory history (one sample per tick) for the sparklines.
public struct CLISession: Sendable, Equatable {
    public let usage: CLIUsage
    public let cpu: [Double]
    public let mem: [Double]

    public init(usage: CLIUsage, cpu: [Double] = [], mem: [Double] = []) {
        self.usage = usage
        self.cpu = cpu
        self.mem = mem
    }

    /// Fold a new sample into per-key histories (kept to `limit` points) and
    /// return the sessions to show. Keys without a sample are dropped.
    public static func fold(_ samples: [String: CLIUsage], cpu: inout [String: [Double]],
                            mem: inout [String: [Double]], limit: Int = 60) -> [String: CLISession] {
        cpu = cpu.filter { samples[$0.key] != nil }
        mem = mem.filter { samples[$0.key] != nil }
        var out: [String: CLISession] = [:]
        for (key, u) in samples {
            cpu[key, default: []].append(u.cpu)
            mem[key, default: []].append(u.memMB)
            if cpu[key]!.count > limit { cpu[key]!.removeFirst(cpu[key]!.count - limit) }
            if mem[key]!.count > limit { mem[key]!.removeFirst(mem[key]!.count - limit) }
            out[key] = CLISession(usage: u, cpu: cpu[key]!, mem: mem[key]!)
        }
        return out
    }
}
