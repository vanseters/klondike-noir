/// A playing-card suit.
public enum Suit: Int, CaseIterable, Hashable, Sendable {
    case spades, hearts, diamonds, clubs

    public var isRed: Bool { self == .hearts || self == .diamonds }

    public var symbol: String {
        switch self {
        case .spades: return "♠"
        case .hearts: return "♥"
        case .diamonds: return "♦"
        case .clubs: return "♣"
        }
    }

    public var name: String {
        switch self {
        case .spades: return "Spades"
        case .hearts: return "Hearts"
        case .diamonds: return "Diamonds"
        case .clubs: return "Clubs"
        }
    }
}

/// A single playing card. Rank runs from 1 (Ace) to 13 (King).
public struct Card: Identifiable, Hashable, Sendable {
    public let suit: Suit
    public let rank: Int
    public var isFaceUp: Bool

    public init(suit: Suit, rank: Int, isFaceUp: Bool = false) {
        precondition((1...13).contains(rank), "rank must be 1...13")
        self.suit = suit
        self.rank = rank
        self.isFaceUp = isFaceUp
    }

    /// Stable identity (0...51), independent of whether the card is face up.
    public var id: Int { suit.rawValue * 13 + (rank - 1) }

    public var isRed: Bool { suit.isRed }

    public var rankLabel: String {
        switch rank {
        case 1: return "A"
        case 11: return "J"
        case 12: return "Q"
        case 13: return "K"
        default: return String(rank)
        }
    }

    public var displayName: String {
        let names = ["Ace", "2", "3", "4", "5", "6", "7", "8", "9", "10", "Jack", "Queen", "King"]
        return "\(names[rank - 1]) of \(suit.name)"
    }

    /// A shuffled deck. Uses its own Fisher–Yates shuffle (rather than the standard library's) so a
    /// seed always produces the same deal on every platform and Swift version; the built-in deal
    /// library depends on that.
    public static func shuffledDeck(using rng: inout SeededGenerator) -> [Card] {
        var deck = fullDeck()
        for i in stride(from: deck.count - 1, to: 0, by: -1) {
            let j = Int(rng.next() % UInt64(i + 1))
            deck.swapAt(i, j)
        }
        return deck
    }

    /// A full, ordered, face-down 52-card deck.
    public static func fullDeck() -> [Card] {
        Suit.allCases.flatMap { suit in (1...13).map { Card(suit: suit, rank: $0) } }
    }
}

/// Identifies one of the 13 piles on a Klondike table.
public enum PileID: Hashable, Sendable {
    case stock
    case waste
    case foundation(Int) // 0...3
    case tableau(Int)    // 0...6

    public static let allFoundations: [PileID] = (0..<4).map { .foundation($0) }
    public static let allTableaus: [PileID] = (0..<7).map { .tableau($0) }
}

/// Small, fast, seedable RNG (SplitMix64) so deals can be reproduced.
public struct SeededGenerator: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
