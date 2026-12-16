/// Detects when a game is stuck: no move is left that could make progress.
///
/// Legal moves that can't help are ignored, so shuffling a card back and forth between two
/// equivalent columns doesn't count as "still having moves". A move counts as useful when it:
/// - plays a card to a foundation;
/// - reveals a face-down card, or frees a face-up card that can then go to a foundation;
/// - empties a column while there is a King somewhere that could use the space;
/// - plays a card from the stock or waste (any card the stock can still bring to the top counts,
///   following the draw count and the passes left);
/// - takes a card back off a foundation so that something new can be played onto it.
extension KlondikeGame {
    public var hasUsefulMove: Bool {
        if isWon { return false }
        return Self.hasUsefulMove(in: state, drawCount: drawCount, canRecycle: canRecycle,
                                  allowFoundationMoves: true, ignoredFoundationCard: nil)
    }

    /// Cards that drawing from the stock can bring to the top of the waste, without playing anything.
    public var reachableStockCards: [Card] {
        Self.reachableStockCards(in: state, drawCount: drawCount, canRecycle: canRecycle)
    }

    static func reachableStockCards(in state: TableState, drawCount: Int, canRecycle: Bool) -> [Card] {
        var reachable: [Card] = []
        if let top = state.waste.last { reachable.append(top) }
        var stock = state.stock
        var waste = state.waste
        var recycled = false
        while true {
            if stock.isEmpty {
                // One recycle plus a full pass shows every card a further pass could show.
                guard canRecycle, !recycled, !waste.isEmpty else { break }
                stock = waste.reversed()
                waste = []
                recycled = true
            }
            for _ in 0..<min(drawCount, stock.count) { waste.append(stock.removeLast()) }
            if let top = waste.last, !reachable.contains(where: { $0.id == top.id }) {
                reachable.append(top)
            }
        }
        return reachable
    }

    private static func fitsFoundation(_ card: Card, _ state: TableState) -> Bool {
        state.foundations.contains { pile in
            if let top = pile.last { return top.suit == card.suit && card.rank == top.rank + 1 }
            return card.rank == 1
        }
    }

    private static func fitsOn(_ card: Card, _ target: Card) -> Bool {
        target.isFaceUp && target.isRed != card.isRed && card.rank == target.rank - 1
    }

    /// Can `card` go onto some tableau column (a King onto an empty one)?
    private static func fitsTableau(_ card: Card, _ state: TableState, excludingColumn: Int? = nil) -> Bool {
        state.tableau.indices.contains { col in
            guard col != excludingColumn else { return false }
            if let top = state.tableau[col].last { return fitsOn(card, top) }
            return card.rank == 13
        }
    }

    static func hasUsefulMove(in state: TableState, drawCount: Int, canRecycle: Bool,
                              allowFoundationMoves: Bool, ignoredFoundationCard: Int?) -> Bool {
        let stockCards = reachableStockCards(in: state, drawCount: drawCount, canRecycle: canRecycle)

        // Stock and waste cards.
        for card in stockCards where fitsFoundation(card, state) || fitsTableau(card, state) {
            return true
        }

        // A King that could fill an empty column: face up in the tableau but not already at a column's base,
        // or reachable from the stock.
        let kingWantsColumn = stockCards.contains { $0.rank == 13 }
            || state.tableau.contains { column in
                column.indices.contains { i in
                    column[i].rank == 13 && column[i].isFaceUp && i > 0
                }
            }

        for (col, column) in state.tableau.enumerated() {
            guard let firstUp = column.firstIndex(where: \.isFaceUp) else { continue }
            // Top card to a foundation.
            if let top = column.last, top.id != ignoredFoundationCard, fitsFoundation(top, state) {
                return true
            }
            for i in firstUp..<column.count {
                // Only face-up, correctly stacked runs can move.
                let run = column[i...]
                let isRun = zip(run, run.dropFirst()).allSatisfy { fitsOn($1, $0) }
                guard isRun else { continue }
                let lead = column[i]

                let revealsCard = i > 0 && !column[i - 1].isFaceUp
                let emptiesColumn = i == 0
                let freesCardAbove = i > 0 && column[i - 1].isFaceUp
                    && (fitsFoundation(column[i - 1], state)
                        || stockCards.contains { fitsOn($0, column[i - 1]) })

                for dst in state.tableau.indices where dst != col {
                    let target = state.tableau[dst]
                    let legal: Bool
                    if let top = target.last { legal = fitsOn(lead, top) } else { legal = lead.rank == 13 }
                    guard legal else { continue }
                    if revealsCard || freesCardAbove { return true }
                    if emptiesColumn && !target.isEmpty && kingWantsColumn { return true }
                }
            }
        }

        // Taking a card back off a foundation, if that lets something new be played.
        if allowFoundationMoves {
            for f in state.foundations.indices {
                guard let card = state.foundations[f].last else { continue }
                for dst in state.tableau.indices {
                    guard let top = state.tableau[dst].last, fitsOn(card, top) else { continue }
                    var next = state
                    next.foundations[f].removeLast()
                    next.tableau[dst].append(card)
                    if hasUsefulMove(in: next, drawCount: drawCount, canRecycle: canRecycle,
                                     allowFoundationMoves: false, ignoredFoundationCard: card.id) {
                        return true
                    }
                }
            }
        }
        return false
    }
}
