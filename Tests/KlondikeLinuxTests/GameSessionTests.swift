import KlondikeCore
import XCTest
@testable import KlondikeLinux

final class GameSessionTests: XCTestCase {
    private var folder: URL!
    private var store: SaveStore { SaveStore(url: folder.appendingPathComponent("klondike-noir/save.json")) }
    private var clock = Date(timeIntervalSince1970: 1_000_000)

    override func setUp() {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    private func session(_ game: KlondikeGame? = nil) -> GameSession {
        GameSession(store: store, game: game, now: { [unowned self] in clock })
    }

    /// Everything home except the four Kings.
    private func nearlyWon() -> KlondikeGame {
        var table = TableState()
        for (i, suit) in Suit.allCases.enumerated() {
            table.foundations[i] = (1...12).map { Card(suit: suit, rank: $0, isFaceUp: true) }
            table.tableau[i] = [Card(suit: suit, rank: 13, isFaceUp: true)]
        }
        return KlondikeGame(state: table)
    }

    func testFirstLaunchDealsAMediumDrawOneGame() {
        let s = session()
        XCTAssertEqual(s.difficulty, .medium)
        XCTAssertEqual(s.drawCount, 1)
        XCTAssertTrue(s.soundOn)
        XCTAssertTrue(DealLibrary.seeds(drawCount: 1, difficulty: .medium).contains(s.game.seed))
    }

    func testPreferencesSurviveARelaunch() {
        let s = session()
        s.newGame(level: nil)
        s.newGame(drawCount: 3)
        s.soundOn = false
        let again = session()
        XCTAssertNil(again.difficulty)
        XCTAssertEqual(again.drawCount, 3)
        XCTAssertFalse(again.soundOn)
    }

    func testClockStartsWithTheFirstMoveAndStopsWhilePaused() {
        let s = session()
        clock += 50
        XCTAssertEqual(s.elapsed, 0)
        s.togglePause()
        XCTAssertFalse(s.isPaused, "nothing to pause before the first move")
        s.draw()
        clock += 10
        s.togglePause()
        clock += 100
        XCTAssertEqual(s.elapsed, 10)
        let moves = s.game.state.moveCount
        s.draw()
        s.undo()
        XCTAssertEqual(s.game.state.moveCount, moves, "the table is locked while paused")
        s.togglePause()
        clock += 5
        XCTAssertEqual(s.elapsed, 15)
    }

    func testAbandoningAStartedGameIsALossButAFreshDealIsNot() {
        let s = session()
        s.newGame()
        XCTAssertEqual(s.stats.overall.played, 0)
        s.draw()
        s.restartDeal()
        XCTAssertEqual(s.stats.overall.played, 1)
        XCTAssertEqual(s.stats.overall.won, 0)
        XCTAssertEqual(session().stats.overall.played, 1, "counted once, not again at the next launch")
    }

    func testQuittingMidGameCountsAsOneLossAtTheNextLaunch() {
        session().draw()
        XCTAssertEqual(session().stats.overall.played, 1)
        XCTAssertEqual(session().stats.overall.played, 1)
    }

    func testAutoFinishWinsAndRecordsTheGameOnce() {
        let s = session(nearlyWon())
        var sounds: [SoundEffect] = []
        s.onSound = { effect, _, _ in sounds.append(effect) }
        XCTAssertTrue(s.beginAutoFinish())
        XCTAssertFalse(s.beginAutoFinish())
        while s.autoFinishStep() {}
        XCTAssertTrue(s.showsWin)
        XCTAssertEqual(s.stats.overall.won, 1)
        XCTAssertEqual(sounds.filter { $0 == .win }.count, 1)
        XCTAssertNotNil(s.lastOutcome)
        s.newGame()
        XCTAssertEqual(session().stats.overall.played, 1)
        XCTAssertEqual(session().stats.overall.won, 1)
    }

    func testNewDealStopsAutoFinish() {
        let s = session(nearlyWon())
        XCTAssertTrue(s.beginAutoFinish())
        XCTAssertTrue(s.autoFinishStep())
        s.newGame()
        let moves = s.game.state.moveCount
        XCTAssertFalse(s.autoFinishStep())
        XCTAssertEqual(s.game.state.moveCount, moves)
    }

    func testMutedGameAsksForNoSound() {
        let s = session()
        s.soundOn = false
        s.onSound = { _, _, _ in XCTFail("played a sound while muted") }
        s.draw()
        s.newGame()
    }

    func testStuckWarningCanBeDismissed() {
        var table = TableState()
        table.tableau[0] = [Card(suit: .spades, rank: 5, isFaceUp: true)]
        table.tableau[1] = [Card(suit: .clubs, rank: 5, isFaceUp: true)]
        let s = session(KlondikeGame(state: table))
        XCTAssertTrue(s.showsStuckWarning)
        s.dismissStuckWarning()
        XCTAssertFalse(s.showsStuckWarning)
    }

    func testUnreadableSaveIsKeptAside() throws {
        try FileManager.default.createDirectory(at: store.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.url)
        let s = session()
        XCTAssertEqual(s.stats, PlayerStats())
        s.draw()
        let backup = store.url.appendingPathExtension("unreadable")
        XCTAssertEqual(try String(contentsOf: backup, encoding: .utf8), "not json")
    }

    func testSaveLocationFollowsXDG() {
        XCTAssertEqual(SaveStore.standard(environment: ["XDG_DATA_HOME": "/data"]).url.path, "/data/klondike-noir/save.json")
        XCTAssertTrue(SaveStore.standard(environment: ["XDG_DATA_HOME": "relative"]).url.path
            .hasSuffix("/.local/share/klondike-noir/save.json"))
    }
}
