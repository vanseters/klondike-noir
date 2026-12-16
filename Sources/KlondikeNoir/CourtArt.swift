import KlondikeCore
import SwiftUI

/// Colour slots used by the court-card artwork. Suit-specific ones are resolved per card.
enum CourtInk {
    case primary, accent, hair, skin, gold, ivory, ink, eye, lips, jewel, leaf, wood, steel, rose, ray
}

/// Engraving-style textures drawn over a shape's fill, clipped to the shape.
enum CourtPattern {
    case hatch    // fine diagonal shading
    case strands  // hair texture
    case lattice  // gold brocade on the robes

    /// Pattern lines in the 100 x 80 art box (with margin), built once.
    var lines: Path {
        switch self {
        case .hatch: return Self.hatchLines
        case .strands: return Self.strandLines
        case .lattice: return Self.latticeLines
        }
    }

    private static func parallelLines(angle degrees: Double, spacing: CGFloat) -> Path {
        var path = Path()
        let a = degrees * .pi / 180
        let dir = CGPoint(x: CGFloat(cos(a)), y: CGFloat(sin(a)))
        let normal = CGPoint(x: -dir.y, y: dir.x)
        let center = CGPoint(x: 50, y: 40)
        let reach: CGFloat = 90
        var offset = -reach
        while offset <= reach {
            let base = CGPoint(x: center.x + normal.x * offset, y: center.y + normal.y * offset)
            path.move(to: CGPoint(x: base.x - dir.x * reach, y: base.y - dir.y * reach))
            path.addLine(to: CGPoint(x: base.x + dir.x * reach, y: base.y + dir.y * reach))
            offset += spacing
        }
        return path
    }

    private static let hatchLines = parallelLines(angle: 135, spacing: 1.5)
    private static let strandLines = parallelLines(angle: 170, spacing: 1.3)
    private static let latticeLines: Path = {
        var path = parallelLines(angle: 45, spacing: latticeSpacing)
        path.addPath(parallelLines(angle: 135, spacing: latticeSpacing))
        return path
    }()
    private static let latticeSpacing: CGFloat = 6

    /// Small studs at the centre of each lattice diamond.
    static let latticeDots: Path = {
        // Lines run through (50, 40) along x - y = const and x + y = const, spaced 6 apart, so
        // diamond centres sit half a step (in x - y and x + y) away from those lines.
        var path = Path()
        let step = latticeSpacing * CGFloat(2).squareRoot()
        for i in -20...20 {
            for j in -20...20 {
                let a = 10 + step / 2 + CGFloat(i) * step    // x - y
                let b = 90 + step / 2 + CGFloat(j) * step    // x + y
                let x = (a + b) / 2, y = (b - a) / 2
                guard (-5...105).contains(x), (-5...85).contains(y) else { continue }
                path.addEllipse(in: CGRect(x: x - 0.55, y: y - 0.55, width: 1.1, height: 1.1))
            }
        }
        return path
    }()
}

/// One filled and/or outlined shape of a portrait.
struct CourtShape {
    let path: Path
    let fill: CourtInk?
    let stroke: CGFloat
    let pattern: CourtPattern?

    init(_ svg: String, fill: CourtInk?, stroke: CGFloat, pattern: CourtPattern? = nil) {
        self.path = SVGPath.parse(svg)
        self.fill = fill
        self.stroke = stroke
        self.pattern = pattern
    }
}

/// Minimal parser for the absolute SVG path commands the artwork uses (M, L, C, Q, Z).
enum SVGPath {
    static func parse(_ d: String) -> Path {
        let tokens = d.split(separator: " ")
        var path = Path()
        var i = 0
        var command: Character = "M"

        func number() -> CGFloat {
            defer { i += 1 }
            return CGFloat(Double(tokens[i]) ?? 0)
        }
        func point() -> CGPoint {
            let x = number()
            let y = number()
            return CGPoint(x: x, y: y)
        }

        while i < tokens.count {
            let token = tokens[i]
            if token.count == 1, let c = token.first, c.isLetter {
                command = c
                i += 1
                if c == "Z" { path.closeSubpath() }
                continue
            }
            switch command {
            case "M":
                path.move(to: point())
                command = "L" // further pairs after M are line-tos, as in SVG
            case "L":
                path.addLine(to: point())
            case "C":
                let c1 = point()
                let c2 = point()
                path.addCurve(to: point(), control1: c1, control2: c2)
            case "Q":
                let c = point()
                path.addQuadCurve(to: point(), control: c)
            default:
                i += 1
            }
        }
        return path
    }
}

/// Noir palette: black, ivory and gold, with deep red only for the red suits.
private enum CourtPalette {
    static let outline = Color(hex: 0x141519)
    static let gold = Color(hex: 0xC9A04E)

    static func color(_ ink: CourtInk, for card: Card) -> Color {
        switch ink {
        case .primary: return card.isRed ? Color(hex: 0x8C1626) : Color(hex: 0x17181D)
        case .accent:
            switch card.suit {
            case .spades: return Color(hex: 0x4B4E57)   // pewter
            case .hearts: return Color(hex: 0x4A1220)   // oxblood
            case .diamonds: return Color(hex: 0x8A6A3A) // bronze
            case .clubs: return Color(hex: 0x2F3B36)    // bottle green-black
            }
        case .hair:
            if card.rank == 13 { // Kings are older: greys and silvers
                switch card.suit {
                case .spades: return Color(hex: 0x8E9096)
                case .hearts: return Color(hex: 0xBDB7AD)
                case .diamonds: return Color(hex: 0xA99880)
                case .clubs: return Color(hex: 0xE2DED6)
                }
            }
            switch card.suit {
            case .spades: return Color(hex: 0x1C1B1E)
            case .hearts: return Color(hex: 0x3A1D15)
            case .diamonds: return Color(hex: 0x9A8263)
            case .clubs: return Color(hex: 0x2A231E)
            }
        case .skin: return Color(hex: 0xECDFCF)
        case .gold: return gold
        case .ivory: return Color(hex: 0xEAE2D1)
        case .ink: return outline
        case .eye: return Color(hex: 0x1E2026)
        case .lips: return Color(hex: 0x8C2E38)
        case .jewel: return Color(hex: 0x1A1B20)    // onyx
        case .leaf: return Color(hex: 0x2F3B33)
        case .wood: return Color(hex: 0x4A3A2C)
        case .steel: return Color(hex: 0xA9ADB3)
        case .rose: return Color(hex: 0x8C1626)
        case .ray: return gold.opacity(0.16)
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

/// Original court-card design: a framed, double-ended portrait of the Jack, Queen or King,
/// dressed in the suit's colours.
struct CourtArt: View {
    let card: Card
    let width: CGFloat

    var body: some View {
        let height = width * BoardLayout.aspect
        let panel = RoundedRectangle(cornerRadius: width * 0.03, style: .continuous)
        let ink = Palette.ink(for: card)
        ZStack {
            panel.fill(Color(hex: 0xE4DCCB))
            VStack(spacing: 0) {
                CourtPortrait(card: card, width: width)
                CourtPortrait(card: card, width: width).rotationEffect(.degrees(180))
            }
            .clipShape(panel)
            Rectangle()
                .fill(CourtPalette.gold)
                .frame(height: max(0.6, width * 0.006))
            panel.inset(by: width * 0.017)
                .strokeBorder(CourtPalette.gold, lineWidth: max(0.5, width * 0.005))
            panel.strokeBorder(ink, lineWidth: max(0.75, width * 0.009))
        }
        .frame(width: width * 0.62, height: height * 0.72)
    }
}

/// One half of a court card: the portrait, drawn from `CourtArtData`.
private struct CourtPortrait: View {
    let card: Card
    let width: CGFloat

    private var shapes: [CourtShape] {
        switch card.rank {
        case 13: return CourtArtData.king
        case 12: return CourtArtData.queen
        default: return CourtArtData.jack
        }
    }

    var body: some View {
        Canvas { context, size in
            // Uniform scale, anchored to the bottom edge (the mirror line) and centred horizontally.
            let scale = min(size.width / 100, size.height / 80)
            let origin = CGPoint(x: (size.width - 100 * scale) / 2, y: size.height - 80 * scale)
            let transform = CGAffineTransform(translationX: origin.x, y: origin.y).scaledBy(x: scale, y: scale)

            for shape in shapes {
                let path = shape.path.applying(transform)
                if let fill = shape.fill {
                    context.fill(path, with: .color(CourtPalette.color(fill, for: card)))
                }
                if let pattern = shape.pattern {
                    context.drawLayer { layer in
                        layer.clip(to: path)
                        let lineWidth = max(0.25, 0.35 * scale)
                        switch pattern {
                        case .hatch:
                            layer.stroke(pattern.lines.applying(transform),
                                         with: .color(CourtPalette.outline.opacity(0.45)), lineWidth: lineWidth)
                        case .strands:
                            layer.stroke(pattern.lines.applying(transform),
                                         with: .color(CourtPalette.outline.opacity(0.35)), lineWidth: lineWidth * 0.85)
                        case .lattice:
                            layer.stroke(pattern.lines.applying(transform),
                                         with: .color(CourtPalette.gold.opacity(0.6)), lineWidth: lineWidth)
                            layer.fill(CourtPattern.latticeDots.applying(transform),
                                       with: .color(CourtPalette.gold.opacity(0.8)))
                        }
                    }
                }
                if shape.stroke > 0 {
                    context.stroke(path, with: .color(CourtPalette.outline),
                                   style: StrokeStyle(lineWidth: max(0.4, shape.stroke * scale),
                                                      lineCap: .round, lineJoin: .round))
                }
            }

        }
    }
}
