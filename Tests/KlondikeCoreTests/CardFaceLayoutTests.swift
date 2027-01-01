import XCTest
@testable import KlondikeCore

final class CardFaceLayoutTests: XCTestCase {
    private typealias Face = CardFaceLayout

    /// The right-hand edge of the corner index, which the middle of the card must stay clear of.
    private let laneEdge = Face.indexX + max(Face.rankMaxWidth, Face.indexSuitSize) / 2

    func testEveryNumberCardHasItsPips() {
        for rank in 2...10 { XCTAssertEqual(Face.pips(rank: rank).count, rank) }
    }

    func testPipsStayClearOfTheCornersAndOfEachOther() {
        for rank in 2...10 {
            let pips = Face.pips(rank: rank)
            for (i, a) in pips.enumerated() {
                XCTAssertGreaterThan(a.x - Face.pipSize / 2, laneEdge + 0.03, "rank \(rank)")
                XCTAssertLessThan(a.x + Face.pipSize / 2, 1 - laneEdge - 0.03, "rank \(rank)")
                for b in pips[(i + 1)...] {
                    let distance = hypot(a.x - b.x, (a.y - b.y) * BoardLayout.aspect)
                    XCTAssertGreaterThan(distance, Face.pipSize, "rank \(rank)")
                }
            }
        }
    }

    func testCourtFrameStaysClearOfTheCorners() {
        XCTAssertGreaterThan((1 - Face.courtWidth) / 2, laneEdge)
    }

    /// In a fanned column, the strip left showing includes the whole corner index.
    func testCornerIndexShowsInAFannedColumn() {
        XCTAssertLessThan(Face.indexSuitY + Face.indexSuitSize / 2, 0.26 * BoardLayout.aspect)
    }
}
