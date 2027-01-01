import KlondikeCore
import SwiftUI

enum Palette {
    // Noir: a spotlit black table, ivory cards, gold detailing and one bright red.
    static let tableLight = Color(red: 0.165, green: 0.165, blue: 0.19)
    static let tableMid = Color(red: 0.075, green: 0.075, blue: 0.087)
    static let tableDark = Color(red: 0.02, green: 0.02, blue: 0.025)
    // Card stock: a muted, warm ivory that sits softly on the dark table rather than glowing.
    static let paper = Color(red: 0.878, green: 0.851, blue: 0.788)
    static let paperShade = Color(red: 0.820, green: 0.788, blue: 0.718)
    static let red = Color(red: 0.77, green: 0.12, blue: 0.19)
    static let ink = Color(red: 0.08, green: 0.082, blue: 0.098)
    static let gold = Color(red: 0.79, green: 0.63, blue: 0.31)
    static let backTop = Color(red: 0.11, green: 0.11, blue: 0.13)
    static let backBottom = Color(red: 0.06, green: 0.06, blue: 0.07)
    /// The rim of a face-down card, so that stacked backs can be told apart and counted.
    static let backEdge = Color(red: 0.47, green: 0.45, blue: 0.42)

    static func ink(for card: Card) -> Color { card.isRed ? red : ink }
}

extension Suit {
    /// SF Symbol name, so suits never render as colour emoji.
    var symbolName: String {
        switch self {
        case .spades: return "suit.spade.fill"
        case .hearts: return "suit.heart.fill"
        case .diamonds: return "suit.diamond.fill"
        case .clubs: return "suit.club.fill"
        }
    }
}

struct CardView: View {
    let card: Card
    let width: CGFloat
    var isHighlighted = false

    var body: some View {
        let radius = width * 0.08
        ZStack {
            if card.isFaceUp {
                CardFace(card: card, width: width)
            } else {
                CardBack(width: width)
            }
        }
        .frame(width: width, height: width * BoardLayout.aspect)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(edge, lineWidth: edgeWidth)
        )
        .shadow(color: .black.opacity(0.28), radius: width * 0.02, x: 0, y: width * 0.012)
        .accessibilityElement()
        .accessibilityLabel(card.isFaceUp ? card.displayName : "Face-down card")
    }

    private var edge: Color {
        if isHighlighted { return Palette.gold }
        return card.isFaceUp ? .black.opacity(0.22) : Palette.backEdge
    }

    private var edgeWidth: CGFloat {
        if isHighlighted { return max(2, width * 0.03) }
        return card.isFaceUp ? 0.75 : max(1, width * 0.01)
    }
}

// MARK: - Face

private struct CardFace: View {
    let card: Card
    let width: CGFloat

    var body: some View {
        let height = width * BoardLayout.aspect
        let color = Palette.ink(for: card)
        ZStack {
            LinearGradient(colors: [Palette.paper, Palette.paperShade], startPoint: .top, endPoint: .bottom)
            if card.rank > 10 {
                CourtArt(card: card, width: width)
            } else if card.rank == 1 {
                AceArt(card: card, width: width)
            } else {
                PipArt(card: card, width: width, height: height)
            }
            CornerIndex(card: card, width: width)
            CornerIndex(card: card, width: width)
                .rotationEffect(.degrees(180))
        }
        .foregroundStyle(color)
    }
}

private struct CornerIndex: View {
    let card: Card
    let width: CGFloat

    var body: some View {
        ZStack {
            Text(card.rankLabel)
                .font(.system(size: width * CardFaceLayout.rankCapHeight / 0.705, weight: .bold, design: .rounded))
                .tracking(card.rank == 10 ? -width * 0.012 : 0)
                .fixedSize()
                .scaleEffect(x: card.rank == 10 ? 0.94 : 1) // keeps "10" within `rankMaxWidth`
                .position(x: width * CardFaceLayout.indexX, y: width * CardFaceLayout.rankY)
            Image(systemName: card.suit.symbolName)
                .font(.system(size: width * CardFaceLayout.indexSuitSize))
                .position(x: width * CardFaceLayout.indexX, y: width * CardFaceLayout.indexSuitY)
        }
        .frame(width: width, height: width * BoardLayout.aspect)
    }
}

private struct PipArt: View {
    let card: Card
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        ZStack {
            ForEach(Array(CardFaceLayout.pips(rank: card.rank).enumerated()), id: \.offset) { _, pip in
                Image(systemName: card.suit.symbolName)
                    .font(.system(size: width * CardFaceLayout.pipSize))
                    .rotationEffect(.degrees(pip.y > 0.55 ? 180 : 0))
                    .position(x: pip.x * width, y: pip.y * height)
            }
        }
        .frame(width: width, height: height)
    }
}

private struct AceArt: View {
    let card: Card
    let width: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(Palette.gold.opacity(0.9), lineWidth: width * 0.018)
                .frame(width: width * 0.62, height: width * 0.62)
            Circle()
                .strokeBorder(Palette.ink(for: card).opacity(0.25), lineWidth: width * 0.008)
                .frame(width: width * 0.54, height: width * 0.54)
            Image(systemName: card.suit.symbolName)
                .font(.system(size: width * 0.34))
        }
    }
}

// MARK: - Back

/// Black-and-gold Art Deco card back: double gold frame, a sunburst, and a stepped diamond medallion.
struct CardBack: View {
    let width: CGFloat

    var body: some View {
        ZStack {
            LinearGradient(colors: [Palette.backTop, Palette.backBottom], startPoint: .top, endPoint: .bottom)
            Canvas { context, size in
                let gold = Palette.gold
                let line = max(0.5, width * 0.009)
                let outer = CGRect(origin: .zero, size: size).insetBy(dx: width * 0.06, dy: width * 0.06)
                let inner = outer.insetBy(dx: width * 0.035, dy: width * 0.035)
                context.stroke(Path(roundedRect: outer, cornerRadius: width * 0.035),
                               with: .color(gold.opacity(0.9)), lineWidth: max(0.75, width * 0.014))
                context.stroke(Path(roundedRect: inner, cornerRadius: width * 0.025),
                               with: .color(gold.opacity(0.45)), lineWidth: line)

                // Sunburst from the centre, clipped to the inner frame.
                var panel = context
                panel.clip(to: Path(roundedRect: inner, cornerRadius: width * 0.025))
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                var rays = Path()
                let reach = size.height
                for i in 0..<48 {
                    let a = Double(i) * .pi / 24
                    rays.move(to: c)
                    rays.addLine(to: CGPoint(x: c.x + CGFloat(cos(a)) * reach, y: c.y + CGFloat(sin(a)) * reach))
                }
                panel.stroke(rays, with: .color(gold.opacity(0.26)), lineWidth: line)

                // Stepped diamond medallion.
                func diamond(_ r: CGFloat) -> Path {
                    var p = Path()
                    p.move(to: CGPoint(x: c.x, y: c.y - r * 1.35))
                    p.addLine(to: CGPoint(x: c.x + r, y: c.y))
                    p.addLine(to: CGPoint(x: c.x, y: c.y + r * 1.35))
                    p.addLine(to: CGPoint(x: c.x - r, y: c.y))
                    p.closeSubpath()
                    return p
                }
                let r = width * 0.2
                panel.fill(diamond(r), with: .color(Palette.backBottom))
                panel.stroke(diamond(r), with: .color(gold), lineWidth: max(0.75, width * 0.014))
                panel.stroke(diamond(r * 0.78), with: .color(gold.opacity(0.6)), lineWidth: line)
                panel.fill(diamond(r * 0.42), with: .color(gold))
                panel.fill(diamond(r * 0.16), with: .color(Palette.backBottom))

                // Corner fans.
                for (corner, start) in [(CGPoint(x: inner.minX, y: inner.minY), 0.0),
                                        (CGPoint(x: inner.maxX, y: inner.minY), Double.pi / 2),
                                        (CGPoint(x: inner.maxX, y: inner.maxY), Double.pi),
                                        (CGPoint(x: inner.minX, y: inner.maxY), 3 * Double.pi / 2)] {
                    for k in 1...3 {
                        let radius = width * 0.05 * CGFloat(k)
                        var arc = Path()
                        arc.addArc(center: corner, radius: radius, startAngle: .radians(start),
                                   endAngle: .radians(start + .pi / 2), clockwise: false)
                        panel.stroke(arc, with: .color(gold.opacity(0.7)), lineWidth: line)
                    }
                }
            }
        }
    }
}

// MARK: - Empty pile marker

struct SlotView: View {
    let pile: PileID
    let width: CGFloat
    var canRecycle = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: width * 0.08, style: .continuous)
        ZStack {
            shape.fill(Palette.gold.opacity(0.04))
            shape.strokeBorder(Palette.gold.opacity(0.32), style: StrokeStyle(lineWidth: max(1, width * 0.015),
                                                                         dash: [width * 0.06, width * 0.04]))
            label
                .foregroundStyle(Palette.gold.opacity(0.4))
        }
        .frame(width: width, height: width * BoardLayout.aspect)
    }

    @ViewBuilder private var label: some View {
        switch pile {
        case .stock:
            Image(systemName: canRecycle ? "arrow.counterclockwise" : "circle.slash")
                .font(.system(size: width * 0.3, weight: .semibold))
        case .foundation:
            Text("A").font(.system(size: width * 0.34, weight: .bold, design: .serif))
        case .tableau:
            Text("K").font(.system(size: width * 0.3, weight: .bold, design: .serif))
        case .waste:
            EmptyView()
        }
    }
}
