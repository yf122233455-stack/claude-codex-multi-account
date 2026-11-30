import Foundation
import ProfilesCore
import XCTest

final class ProcessTableTests: XCTestCase {
    static let allTests: [(String, (ProcessTableTests) -> () async throws -> Void)] = [
        ("testParsesAndSumsTree", testParsesAndSumsTree),
        ("testIgnoresSiblingsAndJunk", testIgnoresSiblingsAndJunk),
        ("testMissingRootIsEmpty", testMissingRootIsEmpty),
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
}
