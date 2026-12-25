import Foundation
import KlondikeCore

/// Debug builds can open on a prepared table, to look at states that are slow to reach by playing:
/// `KLONDIKE_NOIR_TABLE=finish` (Auto Finish ready) or `KLONDIKE_NOIR_TABLE=stuck`.
enum DebugTable {
    static var requested: KlondikeGame? {
        #if DEBUG
        var table = TableState()
        func up(_ suit: Suit, _ rank: Int) -> Card { Card(suit: suit, rank: rank, isFaceUp: true) }
        switch ProcessInfo.processInfo.environment["KLONDIKE_NOIR_TABLE"] {
        case "finish":
            // Everything up to the 9s is home; four alternating runs are left.
            for (i, suit) in Suit.allCases.enumerated() {
                table.foundations[i] = (1...9).map { up(suit, $0) }
            }
            for (column, suits) in [[Suit.spades, .hearts], [.hearts, .spades], [.clubs, .diamonds], [.diamonds, .clubs]].enumerated() {
                table.tableau[column] = [13, 12, 11, 10].enumerated().map { up(suits[$0.offset % 2], $0.element) }
            }
            return KlondikeGame(state: table)
        case "stuck":
            // Only black cards of one rank: nothing can be built on anything.
            table.tableau[0] = [up(.spades, 5)]
            table.tableau[1] = [up(.clubs, 5)]
            table.tableau[2] = [up(.spades, 9)]
            table.stock = [Card(suit: .clubs, rank: 9)]
            return KlondikeGame(state: table)
        default:
            return nil
        }
        #else
        return nil
        #endif
    }
}
