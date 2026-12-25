#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

/// Where a card sits on screen.
public struct Placement: Identifiable {
    public let card: Card
    public let pile: PileID
    public let index: Int
    public let center: CGPoint
    public let z: Double
    public var id: Int { card.id }
}

/// Pure geometry for the table: card size, pile positions, tableau fanning and drop targets.
/// Everything scales with the window.
public struct BoardLayout {
    public static let aspect: CGFloat = 1.4

    public let size: CGSize
    public let cardWidth: CGFloat
    public let cardHeight: CGFloat
    public let gap: CGFloat
    public let leftEdge: CGFloat
    public let topRowY: CGFloat
    public let tableauY: CGFloat

    public init(size: CGSize) {
        self.size = size
        let byWidth = size.width / 8.4
        let byHeight = size.height / (Self.aspect * 4.2)
        cardWidth = max(44, min(byWidth, byHeight))
        cardHeight = cardWidth * Self.aspect
        gap = cardWidth * 0.18
        leftEdge = (size.width - (7 * cardWidth + 6 * gap)) / 2
        topRowY = cardWidth * 0.28 + cardHeight / 2
        tableauY = topRowY + cardHeight + cardWidth * 0.3
    }

    public var cardSize: CGSize { CGSize(width: cardWidth, height: cardHeight) }

    public func columnX(_ column: Int) -> CGFloat {
        leftEdge + CGFloat(column) * (cardWidth + gap) + cardWidth / 2
    }

    public func slotCenter(_ pile: PileID) -> CGPoint {
        switch pile {
        case .stock: return CGPoint(x: columnX(0), y: topRowY)
        case .waste: return CGPoint(x: columnX(1), y: topRowY)
        case .foundation(let i): return CGPoint(x: columnX(3 + i), y: topRowY)
        case .tableau(let i): return CGPoint(x: columnX(i), y: tableauY)
        }
    }

    public func rect(centeredAt point: CGPoint) -> CGRect {
        CGRect(x: point.x - cardWidth / 2, y: point.y - cardHeight / 2, width: cardWidth, height: cardHeight)
    }

    /// Vertical offsets for each card in a tableau column, squeezed when the column gets long.
    public func tableauOffsets(_ column: [Card]) -> [CGFloat] {
        guard !column.isEmpty else { return [] }
        let downStep = cardHeight * 0.1
        var upStep = cardHeight * 0.26
        let available = size.height - tableauY - cardHeight / 2 - cardWidth * 0.15
        let downs = column.dropLast().filter { !$0.isFaceUp }.count
        let ups = column.count - 1 - downs
        if ups > 0 {
            let needed = CGFloat(downs) * downStep + CGFloat(ups) * upStep
            if needed > available {
                upStep = max(cardHeight * 0.12, (available - CGFloat(downs) * downStep) / CGFloat(ups))
            }
        }
        var offsets: [CGFloat] = []
        var y: CGFloat = 0
        for card in column {
            offsets.append(y)
            y += card.isFaceUp ? upStep : downStep
        }
        return offsets
    }

    public func placements(for state: TableState, drawCount: Int) -> [Placement] {
        var result: [Placement] = []
        result.reserveCapacity(52)

        let stockCenter = slotCenter(.stock)
        for (i, card) in state.stock.enumerated() {
            result.append(Placement(card: card, pile: .stock, index: i, center: stockCenter, z: Double(i)))
        }

        let wasteCenter = slotCenter(.waste)
        let fanned = drawCount == 3 ? min(3, state.waste.count) : 1
        for (i, card) in state.waste.enumerated() {
            let fanPosition = max(0, i - (state.waste.count - fanned))
            let center = CGPoint(x: wasteCenter.x + CGFloat(fanPosition) * cardWidth * 0.24, y: wasteCenter.y)
            result.append(Placement(card: card, pile: .waste, index: i, center: center, z: 100 + Double(i)))
        }

        for (f, pile) in state.foundations.enumerated() {
            let center = slotCenter(.foundation(f))
            for (i, card) in pile.enumerated() {
                result.append(Placement(card: card, pile: .foundation(f), index: i, center: center,
                                        z: 400 + Double(f * 20 + i)))
            }
        }

        for (c, column) in state.tableau.enumerated() {
            let base = slotCenter(.tableau(c))
            for (i, offset) in tableauOffsets(column).enumerated() {
                result.append(Placement(card: column[i], pile: .tableau(c), index: i,
                                        center: CGPoint(x: base.x, y: base.y + offset), z: 200 + Double(i)))
            }
        }
        return result
    }

    /// The area that accepts a drop for a pile. Tableau columns accept drops anywhere along their length.
    public func dropRect(for pile: PileID, state: TableState) -> CGRect {
        let slot = rect(centeredAt: slotCenter(pile))
        guard case .tableau(let c) = pile, let lastOffset = tableauOffsets(state.tableau[c]).last else {
            return slot
        }
        return CGRect(x: slot.minX, y: slot.minY, width: slot.width, height: slot.height + lastOffset)
    }

    /// The legal pile that the dragged card overlaps most, if any.
    public func dropTarget(for dragged: CGRect, state: TableState, isLegal: (PileID) -> Bool) -> PileID? {
        var best: (pile: PileID, area: CGFloat)?
        for pile in PileID.allFoundations + PileID.allTableaus where isLegal(pile) {
            let overlap = dropRect(for: pile, state: state).intersection(dragged)
            guard !overlap.isNull else { continue }
            let area = overlap.width * overlap.height
            if area > (best?.area ?? 0) { best = (pile, area) }
        }
        return best?.pile
    }
}
