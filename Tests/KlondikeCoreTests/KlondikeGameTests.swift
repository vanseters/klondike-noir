import XCTest
@testable import KlondikeCore

final class KlondikeGameTests: XCTestCase {
    private func card(_ rank: Int, _ suit: Suit, up: Bool = true) -> Card {
        Card(suit: suit, rank: rank, isFaceUp: up)
    }

    func testDealLayout() {
        let game = KlondikeGame(seed: 42)
        for i in 0..<7 {
            let column = game.state.tableau[i]
            XCTAssertEqual(column.count, i + 1)
            XCTAssertTrue(column.last!.isFaceUp)
            XCTAssertTrue(column.dropLast().allSatisfy { !$0.isFaceUp })
        }
        XCTAssertEqual(game.state.stock.count, 24)
        XCTAssertTrue(game.state.stock.allSatisfy { !$0.isFaceUp })
        XCTAssertTrue(game.state.waste.isEmpty)
        let all = game.state.stock + game.state.tableau.flatMap { $0 }
        XCTAssertEqual(Set(all.map(\.id)).count, 52)
    }

    func testSameSeedSameDeal() {
        XCTAssertEqual(KlondikeGame(seed: 7).state, KlondikeGame(seed: 7).state)
        XCTAssertNotEqual(KlondikeGame(seed: 7).state, KlondikeGame(seed: 8).state)
    }

    func testDrawOneAndRecycle() {
        var game = KlondikeGame(drawCount: 1, seed: 1)
        for _ in 0..<24 { XCTAssertTrue(game.drawFromStock()) }
        XCTAssertTrue(game.state.stock.isEmpty)
        XCTAssertEqual(game.state.waste.count, 24)
        let wasteBefore = game.state.waste
        XCTAssertTrue(game.drawFromStock()) // recycle
        XCTAssertEqual(game.state.stock.count, 24)
        XCTAssertTrue(game.state.waste.isEmpty)
        XCTAssertTrue(game.drawFromStock())
        // First card drawn after recycling is the first one that was originally drawn.
        XCTAssertEqual(game.state.waste.last?.id, wasteBefore.first?.id)
    }

    func testDrawThree() {
        var game = KlondikeGame(drawCount: 3, seed: 1)
        let top3 = game.state.stock.suffix(3).reversed().map(\.id)
        game.drawFromStock()
        XCTAssertEqual(game.state.waste.map(\.id), top3)
        XCTAssertEqual(game.state.stock.count, 21)
        for _ in 0..<7 { game.drawFromStock() }
        XCTAssertEqual(game.state.stock.count, 0)
        XCTAssertEqual(game.state.waste.count, 24)
    }

    func testDrawFromEmptyDoesNothing() {
        var table = TableState()
        table.tableau[0] = [card(13, .spades)]
        var game = KlondikeGame(state: table)
        XCTAssertFalse(game.drawFromStock())
        XCTAssertFalse(game.canUndo)
    }

    func testTableauRules() {
        var table = TableState()
        table.tableau[0] = [card(9, .spades)]
        table.tableau[1] = [card(8, .hearts)]
        table.tableau[2] = [card(8, .clubs)]
        table.tableau[3] = [card(7, .diamonds)]
        table.tableau[4] = [card(12, .hearts)]
        let game = KlondikeGame(state: table)
        XCTAssertTrue(game.canMove(from: .tableau(1), index: 0, to: .tableau(0)))  // red 8 on black 9
        XCTAssertFalse(game.canMove(from: .tableau(2), index: 0, to: .tableau(0))) // black on black
        XCTAssertTrue(game.canMove(from: .tableau(3), index: 0, to: .tableau(2)))  // red 7 on black 8
        XCTAssertFalse(game.canMove(from: .tableau(3), index: 0, to: .tableau(0))) // wrong rank
        XCTAssertFalse(game.canMove(from: .tableau(4), index: 0, to: .tableau(5))) // only Kings to empty
    }

    func testKingToEmptyColumnAndRunMove() {
        var table = TableState()
        table.tableau[0] = [card(2, .clubs, up: false), card(13, .spades), card(12, .hearts), card(11, .clubs)]
        table.tableau[1] = [card(5, .hearts)]
        var game = KlondikeGame(state: table)
        XCTAssertFalse(game.canPickUp(from: .tableau(0), index: 0)) // face-down card
        XCTAssertTrue(game.canPickUp(from: .tableau(0), index: 1))
        XCTAssertTrue(game.move(from: .tableau(0), index: 1, to: .tableau(2)))
        XCTAssertEqual(game.state.tableau[2].map(\.rank), [13, 12, 11])
        XCTAssertEqual(game.state.tableau[0].count, 1)
        XCTAssertTrue(game.state.tableau[0][0].isFaceUp, "exposed card flips automatically")
    }

    func testBrokenRunCannotBePickedUp() {
        var table = TableState()
        table.tableau[0] = [card(10, .spades), card(9, .clubs)] // same colour
        let game = KlondikeGame(state: table)
        XCTAssertFalse(game.canPickUp(from: .tableau(0), index: 0))
        XCTAssertTrue(game.canPickUp(from: .tableau(0), index: 1))
    }

    func testFoundationRules() {
        var table = TableState()
        table.tableau[0] = [card(1, .hearts)]
        table.tableau[1] = [card(2, .hearts)]
        table.tableau[2] = [card(2, .diamonds)]
        var game = KlondikeGame(state: table)
        XCTAssertFalse(game.canMove(from: .tableau(1), index: 0, to: .foundation(0)))
        XCTAssertTrue(game.move(from: .tableau(0), index: 0, to: .foundation(0)))
        XCTAssertFalse(game.canMove(from: .tableau(2), index: 0, to: .foundation(0))) // wrong suit
        XCTAssertTrue(game.canMove(from: .tableau(1), index: 0, to: .foundation(0)))
    }

    func testOnlyOneCardToFoundation() {
        var table = TableState()
        table.foundations[0] = [card(1, .hearts)]
        table.tableau[0] = [card(3, .spades), card(2, .hearts)]
        let game = KlondikeGame(state: table)
        XCTAssertFalse(game.canMove(from: .tableau(0), index: 0, to: .foundation(0)))
        XCTAssertTrue(game.canMove(from: .tableau(0), index: 1, to: .foundation(0)))
    }

    func testBestDestinationPrefersFoundation() {
        var table = TableState()
        table.waste = [card(1, .clubs)]
        table.tableau[0] = [card(9, .hearts)]
        var game = KlondikeGame(state: table)
        XCTAssertEqual(game.bestDestination(from: .waste, index: 0), .foundation(0))
        XCTAssertTrue(game.autoMove(from: .waste, index: 0))
        XCTAssertEqual(game.state.foundations[0].count, 1)
    }

    func testBestDestinationSkipsPointlessKingMove() {
        var table = TableState()
        table.tableau[0] = [card(13, .clubs)]
        let game = KlondikeGame(state: table)
        XCTAssertNil(game.bestDestination(from: .tableau(0), index: 0))
    }

    func testUndoRestoresEverything() {
        var game = KlondikeGame(seed: 3)
        let start = game.state
        game.drawFromStock()
        game.drawFromStock()
        XCTAssertTrue(game.canUndo)
        game.undo()
        game.undo()
        XCTAssertEqual(game.state, start)
        XCTAssertFalse(game.canUndo)
    }

    func testAutoFinishWins() {
        var table = TableState()
        // All 52 cards face up, split over four columns as descending alternating runs is not
        // required for auto-finish: each column only needs its lowest card on top.
        for (i, suit) in Suit.allCases.enumerated() {
            table.tableau[i] = (1...13).reversed().map { card($0, suit) }
        }
        var game = KlondikeGame(state: table)
        XCTAssertTrue(game.canAutoFinish)
        var steps = 0
        while game.autoFinishStep() { steps += 1 }
        XCTAssertEqual(steps, 52)
        XCTAssertTrue(game.isWon)
        XCTAssertFalse(game.canAutoFinish)
    }

    func testScoring() {
        var table = TableState()
        table.waste = [card(1, .spades)]
        table.tableau[0] = [card(4, .hearts, up: false), card(2, .hearts)]
        table.tableau[1] = [card(3, .clubs)]
        var game = KlondikeGame(state: table)
        game.move(from: .waste, index: 0, to: .foundation(0))      // +10
        game.move(from: .tableau(0), index: 1, to: .tableau(1))    // +5 for flip
        XCTAssertEqual(game.state.score, 15)
        XCTAssertEqual(game.state.moveCount, 2)
    }

    /// Plays many random games with a naive strategy and checks invariants never break.
    func testRandomPlayKeepsInvariants() {
        for seed in UInt64(0)..<200 {
            var game = KlondikeGame(drawCount: seed % 2 == 0 ? 1 : 3, seed: seed)
            var rng = SeededGenerator(seed: seed &* 31)
            for _ in 0..<400 {
                var legal: [(PileID, Int, PileID)] = []
                for src in [PileID.waste] + PileID.allTableaus + PileID.allFoundations {
                    for idx in game.cards(in: src).indices {
                        for dst in PileID.allFoundations + PileID.allTableaus
                            where game.canMove(from: src, index: idx, to: dst) {
                            legal.append((src, idx, dst))
                        }
                    }
                }
                if let m = legal.randomElement(using: &rng), Int.random(in: 0..<3, using: &rng) > 0 {
                    XCTAssertTrue(game.move(from: m.0, index: m.1, to: m.2))
                } else if !game.drawFromStock() {
                    break
                }
                if Int.random(in: 0..<20, using: &rng) == 0 { game.undo() }

                let s = game.state
                let all = s.stock + s.waste + s.foundations.flatMap { $0 } + s.tableau.flatMap { $0 }
                XCTAssertEqual(all.count, 52)
                XCTAssertEqual(Set(all.map(\.id)).count, 52)
                XCTAssertTrue(s.stock.allSatisfy { !$0.isFaceUp })
                XCTAssertTrue(s.waste.allSatisfy(\.isFaceUp))
                for column in s.tableau where !column.isEmpty {
                    XCTAssertTrue(column.last!.isFaceUp)
                }
                for f in s.foundations {
                    XCTAssertEqual(f.map(\.rank), Array(0..<f.count).map { $0 + 1 })
                    XCTAssertEqual(Set(f.map(\.suit)).count, f.isEmpty ? 0 : 1)
                }
            }
        }
    }
}

final class PassLimitAndSolverTests: XCTestCase {
    func testPassLimit() {
        var game = KlondikeGame(drawCount: 3, maxPasses: 3, seed: 9)
        for pass in 0..<3 {
            while !game.state.stock.isEmpty { XCTAssertTrue(game.drawFromStock()) }
            if pass < 2 {
                XCTAssertTrue(game.canDraw)
                XCTAssertTrue(game.drawFromStock()) // recycle
            }
        }
        XCTAssertEqual(game.passesRemaining, 0)
        XCTAssertFalse(game.canRecycle)
        XCTAssertFalse(game.canDraw)
        XCTAssertFalse(game.drawFromStock())
        game.undo()
        XCTAssertTrue(game.canDraw)
    }

    func testUnlimitedPasses() {
        var game = KlondikeGame(drawCount: 1, seed: 2)
        for _ in 0..<(25 * 5) { XCTAssertTrue(game.drawFromStock()) }
        XCTAssertNil(game.passesRemaining)
    }

    func testSolverOnTrivialPosition() {
        var table = TableState()
        for (i, suit) in Suit.allCases.enumerated() {
            table.tableau[i] = (1...13).reversed().map { Card(suit: suit, rank: $0, isFaceUp: true) }
        }
        XCTAssertEqual(Solver.solve(table, drawCount: 1), .solved)
    }

    func testSolverDetectsDeadPosition() {
        var table = TableState()
        // Seven exposed cards that can't go anywhere, everything else buried face down, no stock.
        let tops = [Card(suit: .spades, rank: 5), Card(suit: .clubs, rank: 5), Card(suit: .hearts, rank: 5),
                    Card(suit: .diamonds, rank: 5), Card(suit: .spades, rank: 9), Card(suit: .clubs, rank: 9),
                    Card(suit: .hearts, rank: 9)]
        let buried = Card.fullDeck().filter { card in !tops.contains { $0.id == card.id } }
        for col in 0..<7 {
            table.tableau[col] = buried.enumerated().filter { $0.offset % 7 == col }.map(\.element)
            table.tableau[col].append(Card(suit: tops[col].suit, rank: tops[col].rank, isFaceUp: true))
        }
        XCTAssertEqual(Solver.solve(table, drawCount: 1), .unsolvable)
    }

    /// Every deal the solver accepts must actually be winnable: replay a found deal and
    /// make sure the solver's answer is stable and the deal is a normal one.
    func testFindsWinnableDeals() {
        var rng = SeededGenerator(seed: 2024)
        var found = 0
        for _ in 0..<5 {
            if let seed = Solver.findWinnableSeed(drawCount: 1, attempts: 20, using: &rng) {
                found += 1
                let game = KlondikeGame(drawCount: 1, seed: seed)
                XCTAssertEqual(Solver.solve(game.state, drawCount: 1), .solved)
            }
        }
        XCTAssertEqual(found, 5)
    }
}

final class DealLibraryTests: XCTestCase {
    func testEveryLevelHasDeals() {
        for draw in [1, 3] {
            for level in Difficulty.allCases {
                let seeds = DealLibrary.seeds(drawCount: draw, difficulty: level)
                XCTAssertGreaterThan(seeds.count, 100, "draw \(draw) \(level)")
                XCTAssertEqual(Set(seeds).count, seeds.count)
            }
        }
    }

    /// Re-solves a few deals from every level. This also proves the seeded shuffle reproduces
    /// the same deals on this machine as on the machine that rated them.
    func testLibraryDealsAreWinnable() {
        for draw in [1, 3] {
            for level in Difficulty.allCases {
                for seed in DealLibrary.seeds(drawCount: draw, difficulty: level).prefix(2) {
                    let game = KlondikeGame(drawCount: draw, seed: seed)
                    XCTAssertEqual(Solver.solve(game.state, drawCount: draw), .solved, "draw \(draw) \(level)")
                }
            }
        }
    }

    func testRandomSeedAvoidsRepeat() {
        let seeds = DealLibrary.seeds(drawCount: 1, difficulty: .easy)
        for _ in 0..<50 {
            XCTAssertNotEqual(DealLibrary.randomSeed(drawCount: 1, difficulty: .easy, excluding: seeds[0]), seeds[0])
        }
    }

    func testShuffleIsStable() {
        // Pinned so a change to the shuffle (which would invalidate the deal library) fails loudly.
        var rng = SeededGenerator(seed: 12345)
        let deck = Card.shuffledDeck(using: &rng)
        XCTAssertEqual(Set(deck.map(\.id)).count, 52)
        XCTAssertEqual(deck.prefix(8).map(\.id), [31, 34, 44, 47, 39, 9, 25, 46])
    }
}

final class MoveFinderTests: XCTestCase {
    private func up(_ rank: Int, _ suit: Suit) -> Card { Card(suit: suit, rank: rank, isFaceUp: true) }
    private func down(_ rank: Int, _ suit: Suit) -> Card { Card(suit: suit, rank: rank, isFaceUp: false) }

    func testFreshDealsUsuallyHaveMoves() {
        let withMoves = (UInt64(0)..<100).filter { KlondikeGame(drawCount: 1, seed: $0).hasUsefulMove }.count
        XCTAssertGreaterThan(withMoves, 95)
    }

    func testWonGameHasNoMoves() {
        var table = TableState()
        for (i, suit) in Suit.allCases.enumerated() { table.foundations[i] = (1...13).map { up($0, suit) } }
        XCTAssertFalse(KlondikeGame(state: table).hasUsefulMove)
    }

    func testBackAndForthDoesNotCount() {
        // 7♥ can hop between 8♠ and 8♣ forever, but that never reveals anything.
        var table = TableState()
        table.tableau[0] = [down(2, .hearts), up(8, .spades), up(7, .hearts)]
        table.tableau[1] = [down(3, .hearts), up(8, .clubs)]
        let game = KlondikeGame(state: table)
        XCTAssertTrue(game.canMove(from: .tableau(0), index: 2, to: .tableau(1)))
        XCTAssertFalse(game.hasUsefulMove)
    }

    func testRevealingMoveCounts() {
        var table = TableState()
        table.tableau[0] = [down(2, .hearts), up(7, .hearts)]
        table.tableau[1] = [down(3, .hearts), up(8, .clubs)]
        XCTAssertTrue(KlondikeGame(state: table).hasUsefulMove)
    }

    func testStockCardCounts() {
        var table = TableState()
        table.tableau[0] = [down(2, .hearts), up(8, .clubs)]
        table.stock = [down(7, .diamonds), down(5, .spades)]
        XCTAssertTrue(KlondikeGame(state: table, drawCount: 1).hasUsefulMove)
    }

    func testDrawThreeHidesSomeStockCards() {
        var table = TableState()
        table.tableau[0] = [down(2, .hearts), up(8, .clubs)]
        // Draw three only ever shows the third card of this stock (the 4♠); the 7♦ stays buried.
        table.stock = [down(4, .spades), down(7, .diamonds), down(5, .spades)]
        XCTAssertFalse(KlondikeGame(state: table, drawCount: 3).hasUsefulMove)
        XCTAssertTrue(KlondikeGame(state: table, drawCount: 1).hasUsefulMove)
    }

    func testNoPassesLeftMeansWasteIsDead() {
        var table = TableState()
        table.tableau[0] = [down(2, .hearts), up(8, .clubs)]
        table.waste = [up(7, .diamonds), up(5, .spades)]
        table.recycleCount = 2
        XCTAssertFalse(KlondikeGame(state: table, drawCount: 1, maxPasses: 3).hasUsefulMove)
        XCTAssertTrue(KlondikeGame(state: table, drawCount: 1).hasUsefulMove)
    }

    func testEmptyingColumnCountsOnlyWithAKingWaiting() {
        var table = TableState()
        table.tableau[0] = [up(7, .hearts)]
        table.tableau[1] = [down(3, .hearts), up(8, .clubs)]
        XCTAssertFalse(KlondikeGame(state: table).hasUsefulMove)
        table.stock = [down(13, .spades)]
        XCTAssertTrue(KlondikeGame(state: table).hasUsefulMove)
    }

    func testTakingBackFromFoundationCounts() {
        var table = TableState()
        table.foundations[0] = (1...6).map { up($0, .hearts) }      // 6♥ on top
        table.tableau[0] = [down(2, .clubs), up(7, .spades)]
        table.waste = [up(5, .clubs)]                               // 5♣ needs a red 6
        XCTAssertTrue(KlondikeGame(state: table).hasUsefulMove)
    }
}

final class PlayerStatsTests: XCTestCase {
    private func result(won: Bool, level: Int? = Difficulty.medium.rawValue, draw: Int = 1, seconds: Int = 300,
                        moves: Int = 120, score: Int = 500, undo: Bool = true, cards: Int = 52) -> GameResult {
        GameResult(level: level, drawCount: draw, won: won, seconds: seconds, moves: moves, score: score,
                   usedUndo: undo, cardsOnFoundations: won ? 52 : cards)
    }

    func testCountsAndStreaks() {
        var stats = PlayerStats()
        stats.record(result(won: true))
        stats.record(result(won: true))
        stats.record(result(won: false, cards: 10))
        stats.record(result(won: true))
        let b = stats.bucket(drawCount: 1, level: .some(Difficulty.medium.rawValue))
        XCTAssertEqual(b.played, 4)
        XCTAssertEqual(b.won, 3)
        XCTAssertEqual(b.currentStreak, 1)
        XCTAssertEqual(b.bestStreak, 2)
        XCTAssertEqual(b.winRate, 0.75)
        XCTAssertEqual(stats.overall.played, 4)
        XCTAssertEqual(stats.bucket(drawCount: 3, level: .none).played, 0)
    }

    func testBucketsAreSeparate() {
        var stats = PlayerStats()
        stats.record(result(won: true, level: nil, draw: 3))
        XCTAssertEqual(stats.bucket(drawCount: 3, level: .some(nil)).won, 1)
        XCTAssertEqual(stats.bucket(drawCount: 1, level: .some(nil)).won, 0)
        XCTAssertEqual(stats.bucket(drawCount: nil, level: .some(nil)).won, 1)
        XCTAssertEqual(stats.bucket(drawCount: 3, level: .none).won, 1)
    }

    func testPersonalBests() {
        var stats = PlayerStats()
        XCTAssertEqual(stats.record(result(won: true, seconds: 300, moves: 120, score: 500)).newRecords, [])
        let o = stats.record(result(won: true, seconds: 200, moves: 130, score: 600))
        XCTAssertEqual(Set(o.newRecords), ["Fastest win", "High score", "Longest streak"])
        let b = stats.bucket(drawCount: 1, level: .some(Difficulty.medium.rawValue))
        XCTAssertEqual(b.bestSeconds, 200)
        XCTAssertEqual(b.fewestMoves, 120)
        XCTAssertEqual(b.averageWinSeconds, 250)
    }

    func testXPAndLevels() {
        XCTAssertEqual(PlayerStats.xp(for: result(won: true, level: Difficulty.easy.rawValue)), 100)
        XCTAssertEqual(PlayerStats.xp(for: result(won: true, level: Difficulty.grandmaster.rawValue, draw: 3, undo: false)), 1875)
        XCTAssertEqual(PlayerStats.xp(for: result(won: false, cards: 12)), 24)
        XCTAssertEqual(PlayerStats.level(forXP: 0), 1)
        XCTAssertEqual(PlayerStats.level(forXP: 199), 1)
        XCTAssertEqual(PlayerStats.level(forXP: 200), 2)
        XCTAssertEqual(PlayerStats.level(forXP: 600), 3)
        var stats = PlayerStats()
        let o = stats.record(result(won: true, level: Difficulty.hard.rawValue))
        XCTAssertEqual(o.xpGained, 250)
        XCTAssertEqual(o.newLevel, 2)
        XCTAssertEqual(stats.rank, "Novice")
        XCTAssertEqual(stats.xpToNextLevel, 350)
    }

    func testAchievements() {
        var stats = PlayerStats()
        let first = stats.record(result(won: true, level: Difficulty.grandmaster.rawValue, draw: 3, seconds: 100, undo: false))
        XCTAssertEqual(Set(first.newAchievements.map(\.id)),
                       ["firstWin", "noUndo", "quick", "drawThree", "expert", "grandmaster"])
        XCTAssertTrue(stats.record(result(won: true, level: Difficulty.grandmaster.rawValue)).newAchievements.isEmpty)
        for level in Difficulty.allCases { stats.record(result(won: true, level: level.rawValue)) }
        XCTAssertTrue(stats.achievements.contains("allLevels"))
        XCTAssertTrue(stats.achievements.contains("streak5"))
    }

    func testCodableRoundTrip() throws {
        var stats = PlayerStats()
        stats.record(result(won: true))
        stats.record(result(won: false, cards: 3))
        let data = try JSONEncoder().encode(stats)
        XCTAssertEqual(try JSONDecoder().decode(PlayerStats.self, from: data), stats)
    }
}

final class SoundSynthTests: XCTestCase {
    func testEverySoundIsUsable() {
        for effect in SoundEffect.allCases {
            let samples = SoundSynth.samples(for: effect)
            XCTAssertGreaterThan(samples.count, 1_000, "\(effect)")
            XCTAssertLessThan(Double(samples.count) / SoundSynth.sampleRate, 2.0, "\(effect)")
            XCTAssertLessThanOrEqual(samples.map(abs).max() ?? 0, 1, "\(effect)")
            XCTAssertFalse(samples.contains { $0.isNaN }, "\(effect)")
            XCTAssertLessThan(abs(samples.last ?? 1), 0.001, "\(effect) should end silently")
        }
    }

    func testSoundsAreDeterministic() {
        XCTAssertEqual(SoundSynth.samples(for: .shuffle), SoundSynth.samples(for: .shuffle))
    }
}
