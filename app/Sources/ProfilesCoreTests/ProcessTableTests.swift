import Foundation
import ProfilesCore
import XCTest

final class ProcessTableTests: XCTestCase {
    static let allTests: [(String, (ProcessTableTests) -> () async throws -> Void)] = [
        ("testParsesAndSumsTree", testParsesAndSumsTree),
        ("testIgnoresSiblingsAndJunk", testIgnoresSiblingsAndJunk),
        ("testMissingRootIsEmpty", testMissingRootIsEmpty),
        ("testParsesNamesWithSpaces", testParsesNamesWithSpaces),
        ("testUsageOfSeveralTrees", testUsageOfSeveralTrees),
        ("testFindsCodexCLIProcesses", testFindsCodexCLIProcesses),
        ("testCodexCLIOwnerByLockPath", testCodexCLIOwnerByLockPath),
    ]

    private let sample = """
        1     0   0.0   1000
      100     1  12.5  204800
      101   100  40.0  102400
      102   101   7.5   51200
      200     1  99.0  999999
      201   200   1.0   1024
    """

    func testParsesAndSumsTree() async throws {
        let t = ProcessTable.parse(sample)
        XCTAssertEqual(t.tree(100), [100, 101, 102])
        let s = t.totals(100)
        XCTAssertEqual(s.procs, 3)
        XCTAssertEqual(s.cpu, 60.0)            // per-core sum, may exceed 100
        XCTAssertEqual(s.memMB, 350.0)         // (204800+102400+51200) KB
    }

    func testIgnoresSiblingsAndJunk() async throws {
        let t = ProcessTable.parse(sample + "\nnot a row\n  300 1 x 5\n")
        XCTAssertFalse(t.tree(100).contains(200))
        XCTAssertNil(t.rows[300])
        XCTAssertEqual(t.totals(200).procs, 2)
    }

    func testMissingRootIsEmpty() async throws {
        let t = ProcessTable.parse(sample)
        XCTAssertEqual(t.tree(999), [])
        XCTAssertEqual(t.totals(999).procs, 0)
    }

    private let named = """
      100     1  10.0  102400 /Users/x/.local/bin/claude
      101   100   2.0   20480 node
      300     1   0.5   40960 node
      301   300  20.0  204800 /Users/x/.nvm/lib/node_modules/@openai/codex/vendor/bin/codex
      302   301   1.0   10240 /bin/zsh
      400     1   5.0   10240 /Applications/ChatGPT.app/Contents/Frameworks/Codex Framework.framework/Helpers/codex
      500     1   1.0   10240 /Users/x/.codex/packages/app-server-daemon/releases/x/codex
      600     1   3.0   20480 /opt/homebrew/bin/codex
    """

    func testParsesNamesWithSpaces() async throws {
        let t = ProcessTable.parse(named)
        XCTAssertEqual(t.rows[400]?.name, "/Applications/ChatGPT.app/Contents/Frameworks/Codex Framework.framework/Helpers/codex")
        XCTAssertEqual(t.rows[101]?.name, "node")
        XCTAssertEqual(ProcessTable.parse(sample).rows[100]?.name, "")
    }

    func testUsageOfSeveralTrees() async throws {
        let t = ProcessTable.parse(named)
        let u = t.usage(of: [100, 101, 999])
        XCTAssertEqual(u?.sessions, 2)
        XCTAssertEqual(u?.cpu, 12.0)          // 101 is inside 100's tree: counted once
        XCTAssertEqual(u?.memMB, 120.0)
        XCTAssertNil(t.usage(of: [999]))
    }

    func testFindsCodexCLIProcesses() async throws {
        let found = ProcessTable.parse(named).codexCLIProcesses()
        XCTAssertEqual(found.map(\.pid), [301, 600])
        XCTAssertEqual(found.first?.root, 300)    // measured from its npm node launcher
        XCTAssertEqual(found.last?.root, 600)
    }

    func testCodexCLIOwnerByLockPath() async throws {
        let homes = [(id: "stock", path: "/Users/x/.codex"),
                     (id: "A", path: "/Users/x/Library/Application Support/Claude Profiles/Codex/a/codex")]
        let stockFiles = ["/Users/x/.codex/state_5.sqlite", "/Users/x/.codex/tmp/arg0-macos/codex-arg0abc/.lock"]
        let sharedA = ["/Users/x/.codex/state_5.sqlite",
                       "/Users/x/Library/Application Support/Claude Profiles/Codex/a/codex/tmp/arg0-macos/q/.lock"]
        XCTAssertEqual(codexCLIOwner(openFiles: stockFiles, homes: homes), "stock")
        XCTAssertEqual(codexCLIOwner(openFiles: sharedA, homes: homes), "A")
        XCTAssertNil(codexCLIOwner(openFiles: ["/Users/x/.codex/state_5.sqlite"], homes: homes))
    }
}
