import KlondikeCore
import SwiftUI

enum Palette {
    // Noir: a spotlit black table, ivory cards, gold detailing and one deep red.
    static let tableLight = Color(red: 0.165, green: 0.165, blue: 0.19)
    static let tableMid = Color(red: 0.075, green: 0.075, blue: 0.087)
    static let tableDark = Color(red: 0.02, green: 0.02, blue: 0.025)
    // Card stock: a muted, warm ivory that sits softly on the dark table rather than glowing.
    static let paper = Color(red: 0.878, green: 0.851, blue: 0.788)
    static let paperShade = Color(red: 0.820, green: 0.788, blue: 0.718)
    static let red = Color(red: 0.62, green: 0.10, blue: 0.17)
    static let ink = Color(red: 0.08, green: 0.082, blue: 0.098)
    static let gold = Color(red: 0.79, green: 0.63, blue: 0.31)
    static let backTop = Color(red: 0.11, green: 0.11, blue: 0.13)
    static let backBottom = Color(red: 0.06, green: 0.06, blue: 0.07)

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
                .strokeBorder(isHighlighted ? Palette.gold : .black.opacity(0.22),
                              lineWidth: isHighlighted ? max(2, width * 0.03) : 0.75)
        )
        .shadow(color: .black.opacity(0.28), radius: width * 0.02, x: 0, y: width * 0.012)
        .accessibilityElement()
        .accessibilityLabel(card.isFaceUp ? card.displayName : "Face-down card")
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
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.leading, width * 0.055)
                .padding(.top, width * 0.04)
            CornerIndex(card: card, width: width)
                .rotationEffect(.degrees(180))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(.trailing, width * 0.055)
                .padding(.bottom, width * 0.04)
        }
        .foregroundStyle(color)
    }
}

private struct CornerIndex: View {
    let card: Card
    let width: CGFloat

    var body: some View {
        VStack(spacing: width * 0.01) {
            Text(card.rankLabel)
                .font(.system(size: width * 0.2, weight: .bold, design: .rounded))
                .tracking(card.rank == 10 ? -width * 0.015 : 0)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Image(systemName: card.suit.symbolName)
                .font(.system(size: width * 0.13))
        }
        .frame(width: width * 0.22)
    }
}

/// Classic pip arrangement for 2–10, on a 3-column grid. Lower-half pips point downwards.
private struct PipArt: View {
    let card: Card
    let width: CGFloat
    let height: CGFloat

    private static let layouts: [Int: [(CGFloat, CGFloat)]] = {
        let l: CGFloat = 0.31, c: CGFloat = 0.5, r: CGFloat = 0.69
        let top: CGFloat = 0.2, bottom: CGFloat = 0.8, mid: CGFloat = 0.5
        let corners = [(l, top), (r, top), (l, bottom), (r, bottom)]
        return [
            2: [(c, top), (c, bottom)],
            3: [(c, top), (c, mid), (c, bottom)],
            4: corners,
            5: corners + [(c, mid)],
            6: corners + [(l, mid), (r, mid)],
            7: corners + [(l, mid), (r, mid), (c, 0.35)],
            8: corners + [(l, mid), (r, mid), (c, 0.35), (c, 0.65)],
            9: [(l, top), (r, top), (l, 0.4), (r, 0.4), (l, 0.6), (r, 0.6), (l, bottom), (r, bottom), (c, mid)],
            10: [(l, top), (r, top), (l, 0.4), (r, 0.4), (l, 0.6), (r, 0.6), (l, bottom), (r, bottom),
                 (c, 0.3), (c, 0.7)],
        ]
    }()

    var body: some View {
        let pips = Self.layouts[card.rank] ?? []
        ZStack {
            ForEach(Array(pips.enumerated()), id: \.offset) { _, pip in
                Image(systemName: card.suit.symbolName)
                    .font(.system(size: width * 0.17))
                    .rotationEffect(.degrees(pip.1 > 0.55 ? 180 : 0))
                    .position(x: pip.0 * width, y: pip.1 * height)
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
