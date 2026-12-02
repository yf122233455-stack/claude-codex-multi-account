// ProfilesMemoryMCP — the shared-memory MCP server bundled in Claude Profiles.
// Each Claude Desktop profile launches it over stdio (configured by the app in
// that profile's claude_desktop_config.json). Fully local: it reads/writes
// Markdown notes in ~/Library/Application Support/Claude Profiles/Shared Memory
// and never touches the network or any credentials.
import Foundation
import ProfilesCore

setvbuf(stdout, nil, _IOLBF, 0)
let server = SharedMemoryServer(store: .standard)
while let line = readLine(strippingNewline: true) {
    let trimmed = line.trimmingCharacters(in: .whitespaces)
    guard !trimmed.isEmpty else { continue }
    if let response = server.handle(trimmed) {
        FileHandle.standardOutput.write(Data((response + "\n").utf8))
    }
}
