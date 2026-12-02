import Foundation
import ProfilesCore

// Claude Code's status-line command for one Claude profile (installed by Claude
// Profiles into that profile's own settings.json). Reads the status JSON on stdin,
// saves only the subscription limits next to the profile's config, prints a short
// line. Usage: ProfilesStatusLine <profile config dir>
let input = FileHandle.standardInput.readDataToEndOfFile()
let usage = ClaudeStatusLine.usage(fromStatusInput: input)
if let usage, CommandLine.arguments.count > 1, CommandLine.arguments[1].hasPrefix("/") {
    let dir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    try? ClaudeStatusLine.save(usage, in: dir)
}
print(ClaudeStatusLine.render(usage))
