import AppKit
import Foundation
import KlondikeCore
import SwiftUI

/// Observable wrapper around the rules engine: adds animation, timing and preferences.
@MainActor
final class GameModel: ObservableObject {
    static let moveAnimation = Animation.spring(response: 0.3, dampingFraction: 0.86)
    private static let drawCountKey = "drawCount"
    private static let difficultyKey = "difficulty"
    private static let statsKey = "playerStats"
    private static let soundKey = "soundEnabled"
    private static let buttonSizeKey = "buttonSize"
    /// A snapshot of the game in progress, saved after every move. If the app quits mid-game it is
    /// counted as a loss at the next launch, the same as abandoning it for a new deal.
    private static let pendingKey = "pendingResult"

    @Published private(set) var game: KlondikeGame
    /// The level of the current deal, or nil for a plain random deal (which may be unwinnable).
    @Published private(set) var difficulty: Difficulty?
    @Published private(set) var startDate: Date?
    @Published private(set) var endDate: Date?
    @Published private(set) var isAutoFinishing = false
    /// True when no useful move is left (see `KlondikeGame.hasUsefulMove`).
    @Published private(set) var isStuck = false
    /// The player chose "Keep Playing" on the warning for the current position.
    @Published private(set) var stuckWarningDismissed = false
    /// Cards touched by the latest action, drawn above everything else while they animate.
    @Published private(set) var recentlyMoved: Set<Int> = []

    /// Lifetime statistics, XP and achievements. Saved to UserDefaults as JSON.
    @Published private(set) var stats: PlayerStats
    /// What the last win earned (XP, level-up, records, achievements), for the win screen.
    @Published private(set) var lastOutcome: RecordOutcome?
    @Published var showingStats = false
    /// The game is paused: the clock is stopped and the table is hidden.
    @Published private(set) var isPaused = false
    private var pauseStart: Date?
    private var pausedTotal: TimeInterval = 0
    @Published var confirmingStatsReset = false
    /// Draw-mode filter in the Statistics window: 0 = both, 1 = Draw 1, 3 = Draw 3.
    @Published var statsDrawFilter = 0
    private var usedUndo = false
    private let sounds: SoundPlayer
    /// Sound effects on/off, remembered between launches.
    @Published var soundOn: Bool {
        didSet {
            sounds.isEnabled = soundOn
            UserDefaults.standard.set(soundOn, forKey: Self.soundKey)
        }
    }
    /// Size of the status bar's buttons, remembered between launches.
    @Published var buttonSize: ButtonSize {
        didSet { UserDefaults.standard.set(buttonSize.rawValue, forKey: Self.buttonSizeKey) }
    }
    private var resultRecorded = false

    init() {
        let defaults = UserDefaults.standard
        let count = defaults.integer(forKey: Self.drawCountKey) == 3 ? 3 : 1
        // Stored as rawValue + 1 so that 0 (missing key) means the default level, and -1 means random.
        let storedLevel = defaults.integer(forKey: Self.difficultyKey)
        let level: Difficulty? = storedLevel < 0 ? nil : (Difficulty(rawValue: storedLevel - 1) ?? .medium)
        difficulty = level
        game = KlondikeGame(drawCount: count, seed: Self.seed(drawCount: count, difficulty: level, excluding: nil))

        var loaded = defaults.data(forKey: Self.statsKey)
            .flatMap { try? JSONDecoder().decode(PlayerStats.self, from: $0) } ?? PlayerStats()
        if let pending = defaults.data(forKey: Self.pendingKey)
            .flatMap({ try? JSONDecoder().decode(GameResult.self, from: $0) }) {
            loaded.record(pending)
            defaults.removeObject(forKey: Self.pendingKey)
            if let data = try? JSONEncoder().encode(loaded) { defaults.set(data, forKey: Self.statsKey) }
        }
        stats = loaded
        buttonSize = (defaults.object(forKey: Self.buttonSizeKey) as? Int).flatMap(ButtonSize.init) ?? .large
        let soundEnabled = defaults.object(forKey: Self.soundKey) as? Bool ?? true
        sounds = SoundPlayer(enabled: soundEnabled)
        soundOn = soundEnabled
        refreshStuck()
        sounds.play(.shuffle, after: 0.3)
    }

    var drawCount: Int { game.drawCount }
    var canUndo: Bool { game.canUndo && !isAutoFinishing }
    var isWon: Bool { game.isWon }

    /// Deal a new game, optionally switching the draw mode and/or the difficulty level.
    /// Pass `.some(nil)` as `difficulty` to switch to plain random deals.
    func newGame(drawCount: Int? = nil, difficulty newDifficulty: Difficulty?? = .none) {
        let count = drawCount ?? game.drawCount
        let level: Difficulty? = newDifficulty ?? difficulty
        let defaults = UserDefaults.standard
        defaults.set(count, forKey: Self.drawCountKey)
        defaults.set(level.map { $0.rawValue + 1 } ?? -1, forKey: Self.difficultyKey)
        let seed = Self.seed(drawCount: count, difficulty: level, excluding: game.seed)
        recordAbandonedGame()
        sounds.play(.shuffle)
        withAnimation(.easeInOut(duration: 0.45)) {
            difficulty = level
            game = KlondikeGame(drawCount: count, seed: seed)
            recentlyMoved = []
        }
        startDate = nil
        endDate = nil
        isAutoFinishing = false
        resetForNewDeal()
    }

    /// Restart the current deal from the beginning.
    func restartDeal() {
        let seed = game.seed
        recordAbandonedGame()
        sounds.play(.shuffle)
        withAnimation(.easeInOut(duration: 0.45)) {
            game = KlondikeGame(drawCount: game.drawCount, seed: seed)
            recentlyMoved = []
        }
        startDate = nil
        endDate = nil
        isAutoFinishing = false
        resetForNewDeal()
    }

    var levelTitle: String { difficulty?.title ?? "Random deal" }

    private static func seed(drawCount: Int, difficulty: Difficulty?, excluding: UInt64?) -> UInt64? {
        guard let difficulty else { return nil }
        return DealLibrary.randomSeed(drawCount: drawCount, difficulty: difficulty, excluding: excluding)
    }

    func draw() {
        guard !isAutoFinishing, !isPaused, !game.isWon else { return }
        let before = Set(game.state.waste.map(\.id))
        let recycling = game.state.stock.isEmpty
        var drew = false
        withAnimation(Self.moveAnimation) {
            if game.drawFromStock() {
                drew = true
                recentlyMoved = Set(game.state.waste.map(\.id)).subtracting(before)
            }
        }
        if drew {
            sounds.play(recycling ? .undo : .draw)
        } else {
            sounds.play(.invalid)
        }
        didAct()
    }

    /// Click on a card: draw if it's the stock, otherwise send it to its best destination.
    func tap(_ pile: PileID, index: Int) {
        guard !isAutoFinishing, !isPaused else { return }
        if pile == .stock { draw(); return }
        guard let destination = game.bestDestination(from: pile, index: index) else {
            sounds.play(.invalid)
            return
        }
        move(from: pile, index: index, to: destination)
    }

    @discardableResult
    func move(from source: PileID, index: Int, to destination: PileID) -> Bool {
        guard !isAutoFinishing, !isPaused else { return false }
        let ids = Set(game.cards(in: source).dropFirst(index).map(\.id))
        let sourceCards = game.cards(in: source)
        var willFlip = false
        if case .tableau = source, index > 0, index <= sourceCards.count, !sourceCards[index - 1].isFaceUp {
            willFlip = true
        }
        var moved = false
        withAnimation(Self.moveAnimation) {
            moved = game.move(from: source, index: index, to: destination)
            if moved { recentlyMoved = ids }
        }
        if moved {
            if case .foundation = destination {
                sounds.play(.foundation)
            } else {
                sounds.play(.place)
            }
            if willFlip { sounds.play(.flip, volume: 0.8, after: 0.09) }
            didAct()
        }
        return moved
    }

    func undo() {
        guard canUndo, !isPaused else { return }
        withAnimation(Self.moveAnimation) {
            game.undo()
            recentlyMoved = []
        }
        usedUndo = true
        sounds.play(.undo)
        if !game.isWon { endDate = nil }
        refreshStuck()
        savePending()
    }

    /// Play every remaining card to the foundations, one at a time.
    func autoFinish() {
        guard game.canAutoFinish, !isAutoFinishing, !isPaused else { return }
        isAutoFinishing = true
        Task { @MainActor in
            while isAutoFinishing {
                let before = game.state.foundations.flatMap { $0 }.map(\.id)
                var moved = false
                withAnimation(.easeOut(duration: 0.18)) {
                    moved = game.autoFinishStep()
                    if moved {
                        recentlyMoved = Set(game.state.foundations.flatMap { $0 }.map(\.id))
                            .subtracting(before)
                    }
                }
                guard moved else { break }
                sounds.play(.foundation, volume: 0.6)
                didAct()
                try? await Task.sleep(nanoseconds: 75_000_000)
            }
            isAutoFinishing = false
        }
    }

    var showsStuckWarning: Bool { isStuck && !stuckWarningDismissed && !isWon && !isAutoFinishing }

    func dismissStuckWarning() {
        stuckWarningDismissed = true
    }

    private func refreshStuck() {
        let stuck = !game.isWon && !game.hasUsefulMove
        if stuck != isStuck || !stuck {
            // A new stuck position (e.g. after an undo and different play) warns again.
            stuckWarningDismissed = false
        }
        isStuck = stuck
    }

    private func didAct() {
        refreshStuck()
        if startDate == nil { startDate = Date() }
        if game.isWon, endDate == nil { endDate = Date() }
        if game.isWon {
            recordWin()
        } else {
            savePending()
        }
    }

    // MARK: - Statistics

    private func currentResult(won: Bool) -> GameResult {
        GameResult(level: difficulty?.rawValue, drawCount: game.drawCount, won: won,
                   seconds: Int(elapsed(at: Date()).rounded()), moves: game.state.moveCount,
                   score: game.state.score, usedUndo: usedUndo,
                   cardsOnFoundations: game.state.foundations.reduce(0) { $0 + $1.count })
    }

    private func recordWin() {
        guard !resultRecorded else { return }
        resultRecorded = true
        lastOutcome = stats.record(currentResult(won: true))
        sounds.play(.win, after: isAutoFinishing ? 0.25 : 0.15)
        UserDefaults.standard.removeObject(forKey: Self.pendingKey)
        saveStats()
    }

    /// Leaving a game that has been started but not won counts as a loss.
    private func recordAbandonedGame() {
        guard startDate != nil, !resultRecorded, !game.isWon else { return }
        resultRecorded = true
        stats.record(currentResult(won: false))
        UserDefaults.standard.removeObject(forKey: Self.pendingKey)
        saveStats()
    }

    private func resetForNewDeal() {
        isPaused = false
        pauseStart = nil
        pausedTotal = 0
        usedUndo = false
        resultRecorded = false
        lastOutcome = nil
        UserDefaults.standard.removeObject(forKey: Self.pendingKey)
        refreshStuck()
    }

    private func savePending() {
        guard startDate != nil, !resultRecorded,
              let data = try? JSONEncoder().encode(currentResult(won: false)) else { return }
        UserDefaults.standard.set(data, forKey: Self.pendingKey)
    }

    private func saveStats() {
        if let data = try? JSONEncoder().encode(stats) {
            UserDefaults.standard.set(data, forKey: Self.statsKey)
        }
    }

    func resetStats() {
        stats = PlayerStats()
        saveStats()
    }

    func elapsed(at now: Date) -> TimeInterval {
        guard let start = startDate else { return 0 }
        let end = endDate ?? pauseStart ?? now
        return max(0, end.timeIntervalSince(start) - pausedTotal)
    }

    // MARK: - Pause

    var canPause: Bool { startDate != nil && !game.isWon && !isAutoFinishing }

    func togglePause() {
        if isPaused { resume() } else { pause() }
    }

    /// Stops the clock and hides the table until `resume()`.
    func pause() {
        guard canPause, !isPaused else { return }
        pauseStart = Date()
        withAnimation(.easeInOut(duration: 0.3)) { isPaused = true }
    }

    func resume() {
        guard isPaused else { return }
        if let pauseStart { pausedTotal += Date().timeIntervalSince(pauseStart) }
        pauseStart = nil
        withAnimation(.easeInOut(duration: 0.3)) { isPaused = false }
    }
}
