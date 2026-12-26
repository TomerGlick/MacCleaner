import XCTest
@testable import MacStorageCleanupApp

final class DiskBarTests: XCTestCase {
    func testWidthsFillTheBarAndFollowSize() {
        let widths = DiskBlock.widths(for: [300, 100], in: 402, spacing: 2)
        XCTAssertEqual(widths, [300, 100])
    }

    func testTinyBlocksStayClickableWithoutOverflowing() {
        let widths = DiskBlock.widths(for: [1_000_000, 1, 0], in: 204, spacing: 2)
        XCTAssertEqual(widths, [190, 5, 5])
    }

    func testTooManyBlocksShareTheBarEqually() {
        let widths = DiskBlock.widths(for: Array(repeating: 1, count: 10), in: 48, spacing: 2)
        XCTAssertEqual(widths, Array(repeating: 3, count: 10))
    }
}
