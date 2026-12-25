import Foundation
import KlondikeCore

/// One player's session: the current game plus timing, pausing, statistics and preferences.
/// Knows nothing about GTK; the window listens through the callbacks.
/// (The Mac app's `GameModel` plays the same role there; keep their rules in step.)
final class GameSession {
    enum Change {
        /// Cards moved on the current deal.
        case move
        /// A different deal is on the table.
        case deal
        /// Anything else: pause, statistics, preferences, warnings.
        case status
    }

    private(set) var game: KlondikeGame
    /// The level of the current deal, or nil for a plain random deal (which may be unwinnable).
    private(set) var difficulty: Difficulty?
    private(set) var isAutoFinishing = false
    private(set) var isPaused = false
    /// True when no useful move is left (see `KlondikeGame.hasUsefulMove`).
    private(set) var isStuck = false
    private var stuckWarningDismissed = false
    /// Cards touched by the latest action, drawn above everything else while they move.
    private(set) var recentlyMoved: Set<Int> = []
    private(set) var stats: PlayerStats
    /// What the last win earned, for the win screen.
    private(set) var lastOutcome: RecordOutcome?

    var soundOn: Bool {
        didSet {
            persist()
            onChange(.status)
        }
    }

    var onChange: (Change) -> Void = { _ in }
    /// Effect, volume, delay in seconds. Only called while sound is on.
    var onSound: (SoundEffect, Float, Double) -> Void = { _, _, _ in }

    private let store: SaveStore
    private let now: () -> Date
    private var pending: GameResult?
    private var startDate: Date?
    private var endDate: Date?
    private var pauseStart: Date?
    private var pausedTotal: TimeInterval = 0
    private var usedUndo = false
    private var resultRecorded = false

    init(store: SaveStore, game: KlondikeGame? = nil, now: @escaping () -> Date = Date.init) {
        self.store = store
        self.now = now
        var save = store.load()
        if let unfinished = save.pending {
            save.stats.record(unfinished)
            save.pending = nil
            store.save(save)
        }
        let count = save.drawCount == 3 ? 3 : 1
        let level = save.level.flatMap(Difficulty.init(rawValue:))
        difficulty = level
        stats = save.stats
        soundOn = save.soundOn
        self.game = game ?? KlondikeGame(drawCount: count,
                                         seed: Self.seed(drawCount: count, difficulty: level, excluding: nil))
        refreshStuck()
    }

    var drawCount: Int { game.drawCount }
    var canUndo: Bool { game.canUndo && !isAutoFinishing && !isPaused }
    var canAutoFinish: Bool { game.canAutoFinish && !isAutoFinishing && !isPaused }
    var canPause: Bool { startDate != nil && !game.isWon && !isAutoFinishing }
    var showsWin: Bool { game.isWon && !isAutoFinishing }
    var showsStuckWarning: Bool {
        isStuck && !stuckWarningDismissed && !game.isWon && !isAutoFinishing && !isPaused
    }
    var acceptsMoves: Bool { !isAutoFinishing && !isPaused && !game.isWon }

    // MARK: - Dealing

    func newGame(drawCount: Int? = nil) {
        deal(drawCount: drawCount ?? game.drawCount, difficulty: difficulty)
    }

    /// Deals a new game at `level`; nil means plain random deals.
    func newGame(level: Difficulty?) {
        deal(drawCount: game.drawCount, difficulty: level)
    }

    /// Restart the current deal from the beginning.
    func restartDeal() {
        start(KlondikeGame(drawCount: game.drawCount, seed: game.seed), difficulty: difficulty)
    }

    private func deal(drawCount: Int, difficulty: Difficulty?) {
        let seed = Self.seed(drawCount: drawCount, difficulty: difficulty, excluding: game.seed)
        start(KlondikeGame(drawCount: drawCount, seed: seed), difficulty: difficulty)
    }

    private func start(_ newGame: KlondikeGame, difficulty newDifficulty: Difficulty?) {
        // Leaving a game that has been started but not won counts as a loss.
        if startDate != nil, !resultRecorded, !game.isWon { stats.record(result(won: false)) }
        game = newGame
        difficulty = newDifficulty
        recentlyMoved = []
        startDate = nil
        endDate = nil
        pauseStart = nil
        pausedTotal = 0
        isPaused = false
        isAutoFinishing = false
        usedUndo = false
        resultRecorded = false
        lastOutcome = nil
        pending = nil
        persist()
        refreshStuck()
        play(.shuffle)
        onChange(.deal)
    }

    private static func seed(drawCount: Int, difficulty: Difficulty?, excluding: UInt64?) -> UInt64? {
        guard let difficulty else { return nil }
        return DealLibrary.randomSeed(drawCount: drawCount, difficulty: difficulty, excluding: excluding)
    }

    // MARK: - Playing

    func draw() {
        guard acceptsMoves else { return }
        let before = Set(game.state.waste.map(\.id))
        let recycling = game.state.stock.isEmpty
        guard game.drawFromStock() else {
            play(.invalid)
            return
        }
        recentlyMoved = Set(game.state.waste.map(\.id)).subtracting(before)
        play(recycling ? .undo : .draw)
        didAct()
    }

    /// Click on a card: draw if it's the stock, otherwise send it to its best destination.
    func tap(_ pile: PileID, index: Int) {
        guard acceptsMoves else { return }
        if pile == .stock { draw(); return }
        guard let destination = game.bestDestination(from: pile, index: index) else {
            play(.invalid)
            return
        }
        move(from: pile, index: index, to: destination)
    }

    @discardableResult
    func move(from source: PileID, index: Int, to destination: PileID) -> Bool {
        guard acceptsMoves else { return false }
        let cards = game.cards(in: source)
        guard game.move(from: source, index: index, to: destination) else { return false }
        recentlyMoved = Set(cards.dropFirst(index).map(\.id))
        if case .foundation = destination { play(.foundation) } else { play(.place) }
        if case .tableau = source, index > 0, !cards[index - 1].isFaceUp { play(.flip, volume: 0.8, after: 0.09) }
        didAct()
        return true
    }

    func undo() {
        guard canUndo else { return }
        game.undo()
        recentlyMoved = []
        usedUndo = true
        if !game.isWon { endDate = nil }
        play(.undo)
        refreshStuck()
        savePending()
        onChange(.move)
    }

    /// Starts Auto Finish. The window then calls `autoFinishStep()` on a timer until it returns false.
    func beginAutoFinish() -> Bool {
        guard canAutoFinish else { return false }
        isAutoFinishing = true
        onChange(.status)
        return true
    }

    /// Plays one card to a foundation. Returns false when there is nothing left to do.
    func autoFinishStep() -> Bool {
        guard isAutoFinishing else { return false }
        let before = Set(game.state.foundations.joined().map(\.id))
        guard game.autoFinishStep() else {
            isAutoFinishing = false
            onChange(.status)
            return false
        }
        recentlyMoved = Set(game.state.foundations.joined().map(\.id)).subtracting(before)
        play(.foundation, volume: 0.6)
        didAct()
        return true
    }

    func dismissStuckWarning() {
        stuckWarningDismissed = true
        onChange(.status)
    }

    private func didAct() {
        refreshStuck()
        if startDate == nil { startDate = now() }
        if game.isWon {
            if endDate == nil { endDate = now() }
            recordWin()
        } else {
            savePending()
        }
        onChange(.move)
    }

    private func refreshStuck() {
        let stuck = !game.isWon && !game.hasUsefulMove
        // A new stuck position (e.g. after an undo and different play) warns again.
        if stuck != isStuck || !stuck { stuckWarningDismissed = false }
        isStuck = stuck
    }

    private func play(_ effect: SoundEffect, volume: Float = 1, after delay: Double = 0) {
        if soundOn { onSound(effect, volume, delay) }
    }

    /// The shuffle heard when the app opens on a fresh deal.
    func playOpeningShuffle() { play(.shuffle, after: 0.3) }

    // MARK: - Clock

    var elapsed: TimeInterval {
        guard let start = startDate else { return 0 }
        let end = endDate ?? pauseStart ?? now()
        return max(0, end.timeIntervalSince(start) - pausedTotal)
    }

    func togglePause() {
        if isPaused {
            if let pauseStart { pausedTotal += now().timeIntervalSince(pauseStart) }
            pauseStart = nil
            isPaused = false
        } else {
            guard canPause else { return }
            pauseStart = now()
            isPaused = true
        }
        onChange(.status)
    }

    // MARK: - Statistics

    private func result(won: Bool) -> GameResult {
        GameResult(level: difficulty?.rawValue, drawCount: game.drawCount, won: won,
                   seconds: Int(elapsed.rounded()), moves: game.state.moveCount,
                   score: game.state.score, usedUndo: usedUndo,
                   cardsOnFoundations: game.state.foundations.reduce(0) { $0 + $1.count })
    }

    private func recordWin() {
        guard !resultRecorded else { return }
        resultRecorded = true
        lastOutcome = stats.record(result(won: true))
        play(.win, after: isAutoFinishing ? 0.25 : 0.15)
        pending = nil
        persist()
    }

    private func savePending() {
        guard startDate != nil, !resultRecorded else { return }
        pending = result(won: false)
        persist()
    }

    func resetStats() {
        stats = PlayerStats()
        persist()
        onChange(.status)
    }

    private func persist() {
        store.save(SaveData(drawCount: game.drawCount, level: difficulty?.rawValue, soundOn: soundOn,
                            stats: stats, pending: pending))
    }
}
