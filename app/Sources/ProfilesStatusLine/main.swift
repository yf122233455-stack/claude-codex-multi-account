import Foundation
import ProfilesCore

// Claude Code's status-line command for one Claude profile (installed by Claude
// Profiles into that profile's own settings.json). Reads the status JSON on stdin,
// saves only the subscription limits next to the profile's config, prints a short
// line. Usage: ProfilesStatusLine <profile config dir>
/// Parent pid and executable name of a process (sysctl; no environment read).
func processInfo(_ pid: Int32) -> (ppid: Int32, name: String)? {
    var info = kinfo_proc()
    var size = MemoryLayout<kinfo_proc>.stride
    var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
    guard sysctl(&mib, 4, &info, &size, nil, 0) == 0, size > 0 else { return nil }
    let name = withUnsafePointer(to: info.kp_proc.p_comm) {
        $0.withMemoryRebound(to: CChar.self, capacity: Int(MAXCOMLEN) + 1) { String(cString: $0) }
    }
    return (info.kp_eproc.e_ppid, name)
}

let input = FileHandle.standardInput.readDataToEndOfFile()
let usage = ClaudeStatusLine.usage(fromStatusInput: input)
if CommandLine.arguments.count > 1, CommandLine.arguments[1].hasPrefix("/") {
    let dir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    if let usage { try? ClaudeStatusLine.save(usage, in: dir) }
    // Tell the dashboard this profile has a live Claude Code session.
    if let session = ClaudeCLISessions.claudeAncestor(of: getppid(), info: processInfo) {
        ClaudeCLISessions.mark(pid: session, in: dir)
    }
}
print(ClaudeStatusLine.render(usage))
