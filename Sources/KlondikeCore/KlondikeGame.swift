/// Everything on the table at one moment. Value type, so snapshots for undo are cheap copies.
public struct TableState: Equatable, Sendable {
    /// Face-down draw pile. The last element is the top card.
    public var stock: [Card] = []
    /// Face-up discard pile. The last element is the top (playable) card.
    public var waste: [Card] = []
    /// Four foundations, built up by suit from Ace to King.
    public var foundations: [[Card]] = Array(repeating: [], count: 4)
    /// Seven tableau columns. The last element of each is the bottom-most (exposed) card.
    public var tableau: [[Card]] = Array(repeating: [], count: 7)
    public var moveCount = 0
    public var score = 0
    /// How many times the waste has been turned back over into the stock.
    public var recycleCount = 0

    public init() {}

    public subscript(pile: PileID) -> [Card] {
        get {
            switch pile {
            case .stock: return stock
            case .waste: return waste
            case .foundation(let i): return foundations[i]
            case .tableau(let i): return tableau[i]
            }
        }
        set {
            switch pile {
            case .stock: stock = newValue
            case .waste: waste = newValue
            case .foundation(let i): foundations[i] = newValue
            case .tableau(let i): tableau[i] = newValue
            }
        }
    }
}

/// Klondike solitaire rules engine with unlimited undo.
///
/// Scoring follows the common "standard" scheme: waste→tableau +5, any card→foundation +10,
/// turning over a tableau card +5, foundation→tableau −15, recycling the waste −100 in
/// draw-one (free in draw-three). Score never drops below zero.
public struct KlondikeGame: Sendable {
    public private(set) var state: TableState
    public private(set) var drawCount: Int
    /// Total trips allowed through the stock, or nil for unlimited.
    public private(set) var maxPasses: Int?
    public private(set) var seed: UInt64
    private var history: [TableState] = []

    /// Deal a new game. `drawCount` is 1 or 3. Pass a `seed` to reproduce a deal.
    public init(drawCount: Int = 1, maxPasses: Int? = nil, seed: UInt64? = nil) {
        precondition(drawCount == 1 || drawCount == 3, "drawCount must be 1 or 3")
        precondition(maxPasses.map { $0 >= 1 } ?? true, "maxPasses must be at least 1")
        self.drawCount = drawCount
        self.maxPasses = maxPasses
        let actualSeed = seed ?? UInt64.random(in: .min ... .max)
        self.seed = actualSeed
        var rng = SeededGenerator(seed: actualSeed)
        self.state = KlondikeGame.deal(Card.shuffledDeck(using: &rng))
    }

    /// Start from an explicit table (useful for tests and puzzles).
    public init(state: TableState, drawCount: Int = 1, maxPasses: Int? = nil) {
        self.state = state
        self.drawCount = drawCount
        self.maxPasses = maxPasses
        self.seed = 0
    }

    /// Lay out a shuffled deck: column n gets n+1 cards with only the last face up; the rest is stock.
    public static func deal(_ deck: [Card]) -> TableState {
        precondition(deck.count == 52, "a deal needs 52 cards")
        var table = TableState()
        var remaining = deck[...]
        for column in 0..<7 {
            for row in 0...column {
                var card = remaining.removeFirst()
                card.isFaceUp = (row == column)
                table.tableau[column].append(card)
            }
        }
        table.stock = remaining.map { var c = $0; c.isFaceUp = false; return c }
        return table
    }

    // MARK: - Queries

    public func cards(in pile: PileID) -> [Card] { state[pile] }

    public var canUndo: Bool { !history.isEmpty }

    /// Passes through the stock left after the current one, or nil when unlimited.
    public var passesRemaining: Int? {
        maxPasses.map { max(0, $0 - 1 - state.recycleCount) }
    }

    /// Can the waste be turned back over into the stock (ignoring whether the stock is empty)?
    public var canRecycle: Bool { passesRemaining.map { $0 > 0 } ?? true }

    /// True when the stock button does anything at all.
    public var canDraw: Bool { !state.stock.isEmpty || (!state.waste.isEmpty && canRecycle) }

    public var isWon: Bool { state.foundations.allSatisfy { $0.count == 13 } }

    /// True when every remaining card is face up and nothing is left to draw,
    /// so the game can be finished automatically.
    public var canAutoFinish: Bool {
        !isWon && state.stock.isEmpty && state.waste.isEmpty
            && state.tableau.allSatisfy { $0.allSatisfy(\.isFaceUp) }
    }

    /// Can the cards from `index` to the end of `pile` be picked up as a unit?
    public func canPickUp(from pile: PileID, index: Int) -> Bool {
        let cards = state[pile]
        guard cards.indices.contains(index) else { return false }
        switch pile {
        case .stock:
            return false
        case .waste, .foundation:
            return index == cards.count - 1
        case .tableau:
            let run = cards[index...]
            guard run.allSatisfy(\.isFaceUp) else { return false }
            return zip(run, run.dropFirst()).allSatisfy { upper, lower in
                lower.rank == upper.rank - 1 && lower.isRed != upper.isRed
            }
        }
    }

    /// Would moving the run starting at `index` of `source` onto `destination` be legal?
    public func canMove(from source: PileID, index: Int, to destination: PileID) -> Bool {
        guard source != destination, canPickUp(from: source, index: index) else { return false }
        let moving = state[source][index...]
        guard let lead = moving.first else { return false }
        let target = state[destination]

        switch destination {
        case .stock, .waste:
            return false
        case .foundation:
            guard moving.count == 1 else { return false }
            if let top = target.last {
                return top.suit == lead.suit && lead.rank == top.rank + 1
            }
            return lead.rank == 1
        case .tableau:
            if let top = target.last {
                return top.isFaceUp && top.isRed != lead.isRed && lead.rank == top.rank - 1
            }
            return lead.rank == 13
        }
    }

    /// The most useful legal destination for a click on a card: foundations first, then
    /// a non-empty tableau column, then an empty one. Returns nil if nothing is legal.
    public func bestDestination(from source: PileID, index: Int) -> PileID? {
        guard canPickUp(from: source, index: index) else { return nil }
        let isTopCard = index == state[source].count - 1

        if isTopCard, !isFoundation(source) {
            if let f = PileID.allFoundations.first(where: { canMove(from: source, index: index, to: $0) }) {
                return f
            }
        }
        let columns = PileID.allTableaus.filter { canMove(from: source, index: index, to: $0) }
        if let occupied = columns.first(where: { !state[$0].isEmpty }) {
            return occupied
        }
        // Moving a King that already sits at the base of a column into another empty column is pointless.
        if case .tableau = source, index == 0 { return nil }
        return columns.first
    }

    // MARK: - Actions

    /// Turn cards from the stock to the waste, or recycle the waste when the stock is empty.
    /// Returns false when both are empty.
    @discardableResult
    public mutating func drawFromStock() -> Bool {
        if state.stock.isEmpty {
            guard !state.waste.isEmpty, canRecycle else { return false }
            saveForUndo()
            state.recycleCount += 1
            state.stock = state.waste.reversed().map { var c = $0; c.isFaceUp = false; return c }
            state.waste.removeAll()
            if drawCount == 1 && maxPasses == nil { adjustScore(-100) }
        } else {
            saveForUndo()
            for _ in 0..<min(drawCount, state.stock.count) {
                var card = state.stock.removeLast()
                card.isFaceUp = true
                state.waste.append(card)
            }
        }
        state.moveCount += 1
        return true
    }

    /// Move the run starting at `index` of `source` onto `destination`, if legal.
    @discardableResult
    public mutating func move(from source: PileID, index: Int, to destination: PileID) -> Bool {
        guard canMove(from: source, index: index, to: destination) else { return false }
        saveForUndo()

        var from = state[source]
        let moving = Array(from[index...])
        from.removeSubrange(index...)
        state[source] = from
        state[destination].append(contentsOf: moving)

        switch (source, destination) {
        case (_, .foundation): adjustScore(10)
        case (.waste, .tableau): adjustScore(5)
        case (.foundation, .tableau): adjustScore(-15)
        default: break
        }
        flipExposedCard(in: source)
        state.moveCount += 1
        return true
    }

    /// Move the clicked card (and anything on it) to its best destination.
    @discardableResult
    public mutating func autoMove(from source: PileID, index: Int) -> Bool {
        guard let destination = bestDestination(from: source, index: index) else { return false }
        return move(from: source, index: index, to: destination)
    }

    /// Play one card to a foundation, preferring the lowest rank. Returns false when nothing moved.
    /// Call repeatedly (e.g. on a timer) to animate an auto-finish.
    @discardableResult
    public mutating func autoFinishStep() -> Bool {
        var candidates: [(PileID, Int)] = []
        for pile in PileID.allTableaus + [.waste] {
            let cards = state[pile]
            if !cards.isEmpty { candidates.append((pile, cards.count - 1)) }
        }
        candidates.sort { state[$0.0][$0.1].rank < state[$1.0][$1.1].rank }
        for (pile, index) in candidates {
            if let f = PileID.allFoundations.first(where: { canMove(from: pile, index: index, to: $0) }) {
                return move(from: pile, index: index, to: f)
            }
        }
        return false
    }

    public mutating func undo() {
        guard let previous = history.popLast() else { return }
        state = previous
    }

    // MARK: - Helpers

    private func isFoundation(_ pile: PileID) -> Bool {
        if case .foundation = pile { return true }
        return false
    }

    private mutating func saveForUndo() {
        history.append(state)
    }

    private mutating func adjustScore(_ delta: Int) {
        state.score = max(0, state.score + delta)
    }

    private mutating func flipExposedCard(in pile: PileID) {
        guard case .tableau(let i) = pile, let last = state.tableau[i].indices.last,
              !state.tableau[i][last].isFaceUp else { return }
        state.tableau[i][last].isFaceUp = true
        adjustScore(5)
    }
}
