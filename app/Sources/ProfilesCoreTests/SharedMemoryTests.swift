import Foundation
import ProfilesCore
import XCTest

final class SharedMemoryTests: XCTestCase {
    static let allTests: [(String, (SharedMemoryTests) -> () async throws -> Void)] = [
        ("testSaveReadAppendSearchDelete", testSaveReadAppendSearchDelete),
        ("testFileNamesAreSafe", testFileNamesAreSafe),
        ("testMCPHandshakeAndTools", testMCPHandshakeAndTools),
        ("testDesktopConfigPreservesOtherSettings", testDesktopConfigPreservesOtherSettings),
        ("testDesktopConfigRefusesUnparseableFile", testDesktopConfigRefusesUnparseableFile),
    ]

    private func tempRoot() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    func testSaveReadAppendSearchDelete() async throws {
        let root = tempRoot(); defer { try? FileManager.default.removeItem(at: root) }
        let store = SharedMemoryStore(root: root)
        try store.save(title: "项目 进度", content: "完成了登录页")
        try store.save(title: "项目 进度", content: "下一步：设置页", append: true)
        let n = try store.read(title: "项目 进度")
        XCTAssertEqual(n.title, "项目 进度")
        XCTAssertEqual(n.content, "完成了登录页\n\n下一步：设置页")
        XCTAssertEqual(store.search("设置页").map(\.title), ["项目 进度"])
        XCTAssertEqual(store.list().count, 1)
        try store.delete(title: "项目 进度")
        XCTAssertTrue(store.list().isEmpty)
    }

    func testFileNamesAreSafe() async throws {
        XCTAssertEqual(SharedMemoryStore.fileName(for: "../../etc/passwd"), "etcpasswd.md")
        XCTAssertEqual(SharedMemoryStore.fileName(for: "  a  b  "), "a-b.md")
        XCTAssertEqual(SharedMemoryStore.fileName(for: "///"), "")
    }

    func testMCPHandshakeAndTools() async throws {
        let root = tempRoot(); defer { try? FileManager.default.removeItem(at: root) }
        let server = SharedMemoryServer(store: SharedMemoryStore(root: root))
        func json(_ s: String?) -> [String: Any] {
            (try? JSONSerialization.jsonObject(with: Data((s ?? "").utf8)) as? [String: Any]) ?? [:]
        }
        let ini = json(server.handle(#"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}"#))
        let result = ini["result"] as? [String: Any]
        XCTAssertEqual(result?["protocolVersion"] as? String, "2025-06-18")
        XCTAssertNotNil((result?["capabilities"] as? [String: Any])?["tools"])
        XCTAssertNil(server.handle(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#))
        let list = json(server.handle(#"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"#))
        let names = ((list["result"] as? [String: Any])?["tools"] as? [[String: Any]])?.compactMap { $0["name"] as? String }
        XCTAssertEqual(names, ["memory_save", "memory_list", "memory_read", "memory_search", "memory_delete"])
        _ = server.handle(#"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"memory_save","arguments":{"title":"Plan","content":"ship v1"}}}"#)
        let read = json(server.handle(#"{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"memory_read","arguments":{"title":"Plan"}}}"#))
        let text = (((read["result"] as? [String: Any])?["content"] as? [[String: Any]])?.first?["text"] as? String) ?? ""
        XCTAssertTrue(text.contains("ship v1"))
        let missing = json(server.handle(#"{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"memory_read","arguments":{"title":"Nope"}}}"#))
        XCTAssertEqual((missing["result"] as? [String: Any])?["isError"] as? Bool, true)
        let unknown = json(server.handle(#"{"jsonrpc":"2.0","id":6,"method":"bogus"}"#))
        XCTAssertEqual((unknown["error"] as? [String: Any])?["code"] as? Int, -32601)
    }

    func testDesktopConfigPreservesOtherSettings() async throws {
        let dir = tempRoot(); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent(ClaudeDesktopMCPConfig.fileName)
        try Data(#"{"mcpServers":{"other":{"command":"x"}},"theme":"dark"}"#.utf8).write(to: file)
        XCTAssertTrue(try ClaudeDesktopMCPConfig.apply(enabled: true, serverPath: "/A/mcp", dataDir: dir))
        XCTAssertFalse(try ClaudeDesktopMCPConfig.apply(enabled: true, serverPath: "/A/mcp", dataDir: dir))  // idempotent
        var obj = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [String: Any]
        var servers = obj["mcpServers"] as! [String: Any]
        XCTAssertNotNil(servers["other"])
        XCTAssertEqual((servers[SharedMemoryServer.name] as? [String: Any])?["command"] as? String, "/A/mcp")
        XCTAssertEqual(obj["theme"] as? String, "dark")
        XCTAssertTrue(try ClaudeDesktopMCPConfig.apply(enabled: true, serverPath: "/B/mcp", dataDir: dir))  // app moved
        XCTAssertTrue(try ClaudeDesktopMCPConfig.apply(enabled: false, serverPath: "/B/mcp", dataDir: dir))
        obj = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [String: Any]
        servers = obj["mcpServers"] as! [String: Any]
        XCTAssertNil(servers[SharedMemoryServer.name])
        XCTAssertNotNil(servers["other"])
    }

    func testDesktopConfigRefusesUnparseableFile() async throws {
        let dir = tempRoot(); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent(ClaudeDesktopMCPConfig.fileName)
        try Data("{ not json".utf8).write(to: file)
        var threw = false
        do { try ClaudeDesktopMCPConfig.apply(enabled: true, serverPath: "/A", dataDir: dir) } catch { threw = true }
        XCTAssertTrue(threw)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "{ not json")
    }
}
