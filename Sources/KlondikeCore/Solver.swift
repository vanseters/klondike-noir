/// A depth-first Klondike solver, used to pick deals that are known to be winnable.
///
/// It searches a pruned move set (it never moves cards off a foundation and only moves
/// tableau runs when that reveals a card, empties a column, or frees a card for a foundation),
/// so "solved" is always a real win, while "not solved" may occasionally reject a winnable deal.
/// That trade-off is fine for choosing Easy deals.
public enum Solver {
    public enum Result: Equatable, Sendable {
        case solved
        case unsolvable
        case gaveUp
    }

    /// Search for a win from `state`. `nodeLimit` caps the number of positions explored.
    public static func solve(_ state: TableState, drawCount: Int, maxPasses: Int? = nil,
                             nodeLimit: Int = 150_000) -> Result {
        analyze(state, drawCount: drawCount, maxPasses: maxPasses, nodeLimit: nodeLimit).result
    }

    public struct Analysis: Sendable {
        public let result: Result
        /// Positions explored before the answer was found: the main measure of how tricky a deal is.
        public let nodes: Int
        /// Moves (including draws) in the solution found, if any.
        public let solutionLength: Int?
    }

    /// Like `solve`, but also reports how much searching it took.
    public static func analyze(_ state: TableState, drawCount: Int, maxPasses: Int? = nil,
                               nodeLimit: Int = 150_000) -> Analysis {
        let rules = Rules(drawCount: drawCount, maxRecycles: maxPasses.map { $0 - 1 })
        var stack = [(Position(state), 0)]
        var seen = Set<Position>()
        while let (position, depth) = stack.popLast() {
            if position.isWon { return Analysis(result: .solved, nodes: seen.count, solutionLength: depth) }
            guard seen.insert(position).inserted else { continue }
            if seen.count > nodeLimit { return Analysis(result: .gaveUp, nodes: seen.count, solutionLength: nil) }
            // Children come back best-first; push in reverse so the best is explored first.
            for child in position.children(rules).reversed() where !seen.contains(child) {
                stack.append((child, depth + 1))
            }
        }
        return Analysis(result: .unsolvable, nodes: seen.count, solutionLength: nil)
    }

    /// Try random deals until one is proven winnable. Returns the seed, or nil after `attempts` deals.
    public static func findWinnableSeed(drawCount: Int, maxPasses: Int? = nil, attempts: Int = 40,
                                        nodeLimit: Int = 150_000,
                                        using rng: inout some RandomNumberGenerator) -> UInt64? {
        for _ in 0..<attempts {
            let seed = rng.next()
            let game = KlondikeGame(drawCount: drawCount, maxPasses: maxPasses, seed: seed)
            if solve(game.state, drawCount: drawCount, maxPasses: maxPasses, nodeLimit: nodeLimit) == .solved {
                return seed
            }
        }
        return nil
    }

    public static func findWinnableSeed(drawCount: Int, maxPasses: Int? = nil,
                                        attempts: Int = 40) -> UInt64? {
        var rng = SystemRandomNumberGenerator()
        return findWinnableSeed(drawCount: drawCount, maxPasses: maxPasses, attempts: attempts, using: &rng)
    }
}

private struct Rules {
    let drawCount: Int
    let maxRecycles: Int?
}

/// Compact, hashable table used by the search. Cards are encoded 0...51 (suit * 13 + rank - 1).
private struct Position: Hashable {
    var stock: [UInt8]           // last = top
    var waste: [UInt8]           // last = top
    var foundation: [UInt8]      // highest rank on each suit's foundation, 0 if empty (indexed by suit)
    var down: [[UInt8]]          // face-down cards per column
    var up: [[UInt8]]            // face-up cards per column, last = exposed
    var recycles: UInt8

    init(_ table: TableState) {
        func code(_ c: Card) -> UInt8 { UInt8(c.id) }
        stock = table.stock.map(code)
        waste = table.waste.map(code)
        foundation = [0, 0, 0, 0]
        for pile in table.foundations {
            if let top = pile.last { foundation[top.suit.rawValue] = UInt8(top.rank) }
        }
        down = table.tableau.map { $0.filter { !$0.isFaceUp }.map(code) }
        up = table.tableau.map { $0.filter(\.isFaceUp).map(code) }
        recycles = UInt8(min(table.recycleCount, 255))
    }

    var isWon: Bool { foundation.allSatisfy { $0 == 13 } }

    static func suit(_ c: UInt8) -> Int { Int(c) / 13 }
    static func rank(_ c: UInt8) -> Int { Int(c) % 13 + 1 }
    static func isRed(_ c: UInt8) -> Bool { let s = suit(c); return s == 1 || s == 2 } // hearts, diamonds

    func fitsFoundation(_ c: UInt8) -> Bool { Int(foundation[Self.suit(c)]) == Self.rank(c) - 1 }

    /// A foundation play that can never hurt: both opposite-colour cards one rank lower are already home.
    func isSafeFoundationPlay(_ c: UInt8) -> Bool {
        let r = Self.rank(c)
        if r <= 2 { return true }
        let opposite = Self.isRed(c) ? [0, 3] : [1, 2]
        return opposite.allSatisfy { Int(foundation[$0]) >= r - 1 }
    }

    static func fitsOn(_ c: UInt8, _ target: UInt8) -> Bool {
        isRed(c) != isRed(target) && rank(c) == rank(target) - 1
    }

    mutating func flip(_ col: Int) {
        if up[col].isEmpty, let card = down[col].popLast() { up[col].append(card) }
    }

    func children(_ rules: Rules) -> [Position] {
        // 1. Foundation plays. A safe one is forced: explore only that.
        var foundationMoves: [Position] = []
        if let top = waste.last, fitsFoundation(top) {
            var next = self
            next.waste.removeLast()
            next.foundation[Self.suit(top)] += 1
            if isSafeFoundationPlay(top) { return [next] }
            foundationMoves.append(next)
        }
        for col in 0..<7 {
            guard let top = up[col].last, fitsFoundation(top) else { continue }
            var next = self
            next.up[col].removeLast()
            next.flip(col)
            next.foundation[Self.suit(top)] += 1
            if isSafeFoundationPlay(top) { return [next] }
            foundationMoves.append(next)
        }

        // 2. Tableau to tableau.
        var revealing: [Position] = []
        var other: [Position] = []
        for src in 0..<7 where !up[src].isEmpty {
            for start in up[src].indices {
                let lead = up[src][start]
                let wholePile = start == 0
                // Only split a run if it frees the card above for a foundation.
                if !wholePile && !fitsFoundation(up[src][start - 1]) { continue }
                for dst in 0..<7 where dst != src {
                    if let target = up[dst].last {
                        guard Self.fitsOn(lead, target) else { continue }
                    } else {
                        guard down[dst].isEmpty, Self.rank(lead) == 13 else { continue }
                        // Moving a King from an otherwise empty column to another empty column is pointless.
                        if wholePile && down[src].isEmpty { continue }
                    }
                    var next = self
                    next.up[dst].append(contentsOf: up[src][start...])
                    next.up[src].removeSubrange(start...)
                    next.flip(src)
                    if wholePile && !down[src].isEmpty { revealing.append(next) } else { other.append(next) }
                    break // one destination per run is enough when several are equivalent
                }
            }
        }

        // 3. Waste to tableau.
        var fromWaste: [Position] = []
        if let top = waste.last {
            for dst in 0..<7 {
                if let target = up[dst].last {
                    guard Self.fitsOn(top, target) else { continue }
                } else {
                    guard down[dst].isEmpty, Self.rank(top) == 13 else { continue }
                }
                var next = self
                next.waste.removeLast()
                next.up[dst].append(top)
                fromWaste.append(next)
            }
        }

        // 4. Draw or recycle.
        var draws: [Position] = []
        if !stock.isEmpty {
            var next = self
            for _ in 0..<min(rules.drawCount, stock.count) { next.waste.append(next.stock.removeLast()) }
            draws.append(next)
        } else if !waste.isEmpty, rules.maxRecycles.map({ Int(recycles) < $0 }) ?? true {
            var next = self
            next.stock = waste.reversed()
            next.waste = []
            // With unlimited passes the count doesn't change the outcome; keep it fixed so states merge.
            if rules.maxRecycles != nil { next.recycles += 1 }
            draws.append(next)
        }

        return foundationMoves + revealing + fromWaste + other + draws
    }
}
