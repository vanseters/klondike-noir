import Foundation

/// The outcome of one finished (won or abandoned) game.
public struct GameResult: Codable, Equatable, Sendable {
    /// `Difficulty.rawValue`, or nil for a plain random deal.
    public var level: Int?
    public var drawCount: Int
    public var won: Bool
    public var seconds: Int
    public var moves: Int
    public var score: Int
    public var usedUndo: Bool
    public var cardsOnFoundations: Int

    public init(level: Int?, drawCount: Int, won: Bool, seconds: Int, moves: Int, score: Int,
                usedUndo: Bool, cardsOnFoundations: Int) {
        self.level = level
        self.drawCount = drawCount
        self.won = won
        self.seconds = seconds
        self.moves = moves
        self.score = score
        self.usedUndo = usedUndo
        self.cardsOnFoundations = cardsOnFoundations
    }

    public var difficulty: Difficulty? { level.flatMap(Difficulty.init(rawValue:)) }
}

/// Totals for one slice of games (for example "Draw 3, Expert" or "everything").
public struct StatsBucket: Codable, Equatable, Sendable {
    public var played = 0
    public var won = 0
    public var currentStreak = 0
    public var bestStreak = 0
    public var bestSeconds: Int?
    public var bestScore = 0
    public var fewestMoves: Int?
    public var totalWinSeconds = 0

    public init() {}

    public var winRate: Double { played == 0 ? 0 : Double(won) / Double(played) }
    public var averageWinSeconds: Int? { won == 0 ? nil : totalWinSeconds / won }

    /// Adds a result and returns the names of any personal bests it set.
    @discardableResult
    mutating func add(_ result: GameResult) -> [String] {
        played += 1
        guard result.won else {
            currentStreak = 0
            return []
        }
        var records: [String] = []
        won += 1
        currentStreak += 1
        totalWinSeconds += result.seconds
        if currentStreak > bestStreak {
            if bestStreak > 0 { records.append("Longest streak") }
            bestStreak = currentStreak
        }
        if let best = bestSeconds {
            if result.seconds < best { records.append("Fastest win"); bestSeconds = result.seconds }
        } else {
            bestSeconds = result.seconds
        }
        if result.score > bestScore {
            if bestScore > 0 { records.append("High score") }
            bestScore = result.score
        }
        if let fewest = fewestMoves {
            if result.moves < fewest { records.append("Fewest moves"); fewestMoves = result.moves }
        } else {
            fewestMoves = result.moves
        }
        return records
    }
}

public struct Achievement: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let detail: String
    public let symbol: String

    public static let all: [Achievement] = [
        Achievement(id: "firstWin", title: "First Victory", detail: "Win a game", symbol: "flag.checkered"),
        Achievement(id: "noUndo", title: "Clean Sweep", detail: "Win without using undo", symbol: "hand.raised.slash"),
        Achievement(id: "quick", title: "Quick Hands", detail: "Win in under 3 minutes", symbol: "stopwatch"),
        Achievement(id: "streak5", title: "On a Roll", detail: "Win 5 games in a row", symbol: "flame"),
        Achievement(id: "drawThree", title: "Triple Threat", detail: "Win a Draw 3 game", symbol: "rectangle.stack"),
        Achievement(id: "expert", title: "Expert Touch", detail: "Win an Expert, Master or Grandmaster deal", symbol: "star"),
        Achievement(id: "grandmaster", title: "Grandmaster", detail: "Win a Grandmaster deal", symbol: "crown"),
        Achievement(id: "allLevels", title: "Completionist", detail: "Win at every difficulty level", symbol: "checkmark.seal"),
        Achievement(id: "devoted", title: "Devoted", detail: "Play 100 games", symbol: "heart"),
        Achievement(id: "hundredWins", title: "Centurion", detail: "Win 100 games", symbol: "medal"),
    ]

    public static func named(_ id: String) -> Achievement? { all.first { $0.id == id } }
}

/// Everything returned after recording a game, for the win screen.
public struct RecordOutcome: Equatable, Sendable {
    public var xpGained: Int
    public var newLevel: Int?
    public var newRecords: [String]
    public var newAchievements: [Achievement]
}

/// Lifetime statistics and progression. Codable so it can be saved as JSON.
public struct PlayerStats: Codable, Equatable, Sendable {
    public private(set) var buckets: [String: StatsBucket] = [:]
    public private(set) var xp = 0
    public private(set) var achievements: Set<String> = []

    public init() {}

    // MARK: Buckets

    /// Bucket key. `drawCount` nil means both draw modes; `level` .none means every level combined,
    /// `.some(nil)` means random deals only.
    public static func key(drawCount: Int?, level: Int??) -> String {
        let d = drawCount.map(String.init) ?? "all"
        let l: String
        switch level {
        case .none: l = "all"
        case .some(.none): l = "random"
        case .some(.some(let value)): l = String(value)
        }
        return "\(d)-\(l)"
    }

    public func bucket(drawCount: Int?, level: Int??) -> StatsBucket {
        buckets[Self.key(drawCount: drawCount, level: level)] ?? StatsBucket()
    }

    public var overall: StatsBucket { bucket(drawCount: nil, level: .none) }

    // MARK: Progression

    /// XP for a win at each level (random deals sit in the middle); Draw 3 earns 50% more, and
    /// winning without undo adds 25%. A loss earns 2 XP per card that reached a foundation.
    public static func xp(for result: GameResult) -> Int {
        guard result.won else { return result.cardsOnFoundations * 2 }
        let base: Double
        switch result.difficulty {
        case .easy: base = 100
        case .medium: base = 150
        case .hard: base = 250
        case .expert: base = 400
        case .master: base = 600
        case .grandmaster: base = 1000
        case nil: base = 200
        }
        var total = base * (result.drawCount == 3 ? 1.5 : 1)
        if !result.usedUndo { total *= 1.25 }
        return Int(total.rounded())
    }

    /// Total XP needed to reach `level` (level 1 needs 0; each level needs 200 more than the last).
    public static func xpNeeded(forLevel level: Int) -> Int { 100 * (level - 1) * level }

    public static func level(forXP xp: Int) -> Int {
        var level = 1
        while xpNeeded(forLevel: level + 1) <= xp { level += 1 }
        return level
    }

    public var level: Int { Self.level(forXP: xp) }

    /// Progress through the current level, 0...1.
    public var levelProgress: Double {
        let start = Self.xpNeeded(forLevel: level)
        let end = Self.xpNeeded(forLevel: level + 1)
        return Double(xp - start) / Double(end - start)
    }

    public var xpToNextLevel: Int { Self.xpNeeded(forLevel: level + 1) - xp }

    public static func rank(forLevel level: Int) -> String {
        switch level {
        case ..<3: return "Novice"
        case 3..<5: return "Apprentice"
        case 5..<8: return "Card Sharp"
        case 8..<11: return "Strategist"
        case 11..<15: return "Expert"
        case 15..<20: return "Master"
        default: return "Grandmaster"
        }
    }

    public var rank: String { Self.rank(forLevel: level) }

    // MARK: Recording

    @discardableResult
    public mutating func record(_ result: GameResult) -> RecordOutcome {
        let levelBefore = level
        var records: [String] = []
        let keys = [
            Self.key(drawCount: result.drawCount, level: .some(result.level)),
            Self.key(drawCount: result.drawCount, level: .none),
            Self.key(drawCount: nil, level: .some(result.level)),
            Self.key(drawCount: nil, level: .none),
        ]
        for (i, key) in keys.enumerated() {
            var bucket = buckets[key] ?? StatsBucket()
            let found = bucket.add(result)
            buckets[key] = bucket
            if i == 0 { records = found } // report bests for the exact level and draw mode played
        }

        let gained = Self.xp(for: result)
        xp += gained

        var unlocked: [Achievement] = []
        func unlock(_ id: String, if condition: Bool) {
            guard condition, !achievements.contains(id), let a = Achievement.named(id) else { return }
            achievements.insert(id)
            unlocked.append(a)
        }
        let all = overall
        if result.won {
            unlock("firstWin", if: true)
            unlock("noUndo", if: !result.usedUndo)
            unlock("quick", if: result.seconds < 180)
            unlock("streak5", if: all.currentStreak >= 5)
            unlock("drawThree", if: result.drawCount == 3)
            unlock("expert", if: (result.level ?? -1) >= Difficulty.expert.rawValue)
            unlock("grandmaster", if: result.level == Difficulty.grandmaster.rawValue)
            unlock("allLevels", if: Difficulty.allCases.allSatisfy { bucket(drawCount: nil, level: .some($0.rawValue)).won > 0 })
            unlock("hundredWins", if: all.won >= 100)
        }
        unlock("devoted", if: all.played >= 100)

        let levelAfter = level
        return RecordOutcome(xpGained: gained, newLevel: levelAfter > levelBefore ? levelAfter : nil,
                             newRecords: records, newAchievements: unlocked)
    }
}
