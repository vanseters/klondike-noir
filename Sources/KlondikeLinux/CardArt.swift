import CGtk4
import Foundation
import KlondikeCore

/// All card art, drawn in code. Every function draws a card `w` wide with its top-left corner at (0, 0).
extension Painter {
    static let aspect = Double(BoardLayout.aspect)

    /// A soft shadow under a card, reaching about `w * 0.05` past its edges.
    func cardShadow(_ w: Double) {
        let h = w * Self.aspect
        color(Palette.black, 0.06)
        for i in 1...6 {
            let spread = w * 0.007 * Double(i)
            roundedRect(-spread, w * 0.012 - spread, w + 2 * spread, h + 2 * spread, w * 0.08 + spread)
            fill()
        }
    }

    func card(_ card: Card, _ w: Double) {
        let h = w * Self.aspect
        isolated {
            roundedRect(0, 0, w, h, w * 0.08)
            clip()
            if card.isFaceUp { cardFace(card, w, h) } else { cardBack(w, h) }
        }
        color(Palette.black, 0.22)
        border(0, 0, w, h, w * 0.08, width: 0.75)
    }

    // MARK: Face

    private func cardFace(_ card: Card, _ w: Double, _ h: Double) {
        verticalGradient(Palette.paper, Palette.paperShade, height: h)
        cairo_paint(cr)
        if card.rank > 10 {
            court(card, w, h)
        } else if card.rank == 1 {
            ace(card, w, h)
        } else {
            pips(card, w, h)
        }
        cornerIndex(card, w)
        isolated {
            translate(w, h)
            rotateHalfTurn()
            cornerIndex(card, w)
        }
    }

    private func cornerIndex(_ card: Card, _ w: Double) {
        color(Palette.ink(for: card))
        let x = w * 0.115
        text(card.rankLabel, x, w * 0.135, capHeight: w * 0.145, maxWidth: w * 0.165, face: .sans)
        suit(card.suit, x, w * 0.295, size: w * 0.115)
        fill()
    }

    /// Classic pip arrangement for 2–10. Lower-half pips point downwards.
    private static let pipLayouts: [Int: [(Double, Double)]] = {
        let l = 0.31, c = 0.5, r = 0.69, top = 0.2, mid = 0.5, bottom = 0.8
        let corners = [(l, top), (r, top), (l, bottom), (r, bottom)]
        let eight = [(l, top), (r, top), (l, 0.4), (r, 0.4), (l, 0.6), (r, 0.6), (l, bottom), (r, bottom)]
        return [
            2: [(c, top), (c, bottom)],
            3: [(c, top), (c, mid), (c, bottom)],
            4: corners,
            5: corners + [(c, mid)],
            6: corners + [(l, mid), (r, mid)],
            7: corners + [(l, mid), (r, mid), (c, 0.35)],
            8: corners + [(l, mid), (r, mid), (c, 0.35), (c, 0.65)],
            9: eight + [(c, mid)],
            10: eight + [(c, 0.3), (c, 0.7)],
        ]
    }()

    private func pips(_ card: Card, _ w: Double, _ h: Double) {
        color(Palette.ink(for: card))
        for (px, py) in Self.pipLayouts[card.rank] ?? [] {
            isolated {
                translate(px * w, py * h)
                if py > 0.55 { rotateHalfTurn() }
                suit(card.suit, 0, 0, size: w * 0.165)
                fill()
            }
        }
    }

    private func ace(_ card: Card, _ w: Double, _ h: Double) {
        color(Palette.gold, 0.9)
        circle(w / 2, h / 2, w * 0.301)
        stroke(w * 0.018)
        color(Palette.ink(for: card), 0.25)
        circle(w / 2, h / 2, w * 0.266)
        stroke(w * 0.008)
        color(Palette.ink(for: card))
        suit(card.suit, w / 2, h / 2, size: w * 0.31)
        fill()
    }

    // MARK: Court cards

    /// A framed, double-ended portrait of the Jack, Queen or King, dressed in the suit's colours.
    private func court(_ card: Card, _ w: Double, _ h: Double) {
        let pw = w * 0.62, ph = h * 0.72, r = w * 0.03
        let gold = CourtInk.gold.hex(for: card)
        isolated {
            translate((w - pw) / 2, (h - ph) / 2)
            isolated {
                roundedRect(0, 0, pw, ph, r)
                clip()
                color(0xE4DCCB)
                cairo_paint(cr)
                portrait(card, pw, ph / 2)
                translate(pw, ph)
                rotateHalfTurn()
                portrait(card, pw, ph / 2)
            }
            color(gold)
            line(0, ph / 2, pw, ph / 2)
            stroke(max(0.6, w * 0.006))
            let inset = w * 0.017
            border(inset, inset, pw - 2 * inset, ph - 2 * inset, max(0, r - inset), width: max(0.5, w * 0.005))
            color(Palette.ink(for: card))
            border(0, 0, pw, ph, r, width: max(0.75, w * 0.009))
        }
    }

    /// One half of a court card, drawn from `CourtArtData` into a `w` x `h` box.
    private func portrait(_ card: Card, _ w: Double, _ h: Double) {
        let shapes: [CourtShape]
        switch card.rank {
        case 13: shapes = CourtArtData.king
        case 12: shapes = CourtArtData.queen
        default: shapes = CourtArtData.jack
        }
        let outline = CourtInk.ink.hex(for: card)
        isolated {
            cairo_rectangle(cr, 0, 0, w, h)
            clip()
            // Uniform scale, anchored to the bottom edge (the mirror line) and centred horizontally.
            let s = min(w / 100, h / 80)
            translate((w - 100 * s) / 2, h - 80 * s)
            scale(s)
            cairo_set_line_cap(cr, CAIRO_LINE_CAP_ROUND)
            cairo_set_line_join(cr, CAIRO_LINE_JOIN_ROUND)
            for shape in shapes {
                if let ink = shape.fill {
                    svg(shape.svg)
                    color(ink.hex(for: card), ink.opacity)
                    fill()
                }
                if let pattern = shape.pattern {
                    isolated {
                        svg(shape.svg)
                        clip()
                        engrave(pattern, outline: outline, gold: CourtInk.gold.hex(for: card), scale: s)
                    }
                }
                if shape.stroke > 0 {
                    svg(shape.svg)
                    color(outline)
                    stroke(max(0.4 / s, shape.stroke))
                }
            }
        }
    }

    /// Fills the current clip with an engraving texture, in the 100 x 80 art box.
    private func engrave(_ pattern: CourtPattern, outline: UInt32, gold: UInt32, scale s: Double) {
        let width = max(0.25 / s, 0.35)
        switch pattern {
        case .hatch:
            parallelLines(angle: 135, spacing: 1.5)
            color(outline, 0.45)
            stroke(width)
        case .strands:
            parallelLines(angle: 170, spacing: 1.3)
            color(outline, 0.35)
            stroke(width * 0.85)
        case .lattice:
            let spacing = 6.0
            parallelLines(angle: 45, spacing: spacing)
            parallelLines(angle: 135, spacing: spacing)
            color(gold, 0.6)
            stroke(width)
            // Small studs at the centre of each lattice diamond.
            let step = spacing * 2.0.squareRoot()
            for i in -20...20 {
                for j in -20...20 {
                    let a = 10 + step / 2 + Double(i) * step // x - y
                    let b = 90 + step / 2 + Double(j) * step // x + y
                    let x = (a + b) / 2, y = (b - a) / 2
                    if (-5...105).contains(x), (-5...85).contains(y) { circle(x, y, 0.55) }
                }
            }
            color(gold, 0.8)
            fill()
        }
    }

    private func parallelLines(angle degrees: Double, spacing: Double) {
        let a = degrees * .pi / 180, reach = 90.0
        let dx = cos(a), dy = sin(a)
        for offset in stride(from: -reach, through: reach, by: spacing) {
            let x = 50 - dy * offset, y = 40 + dx * offset
            line(x - dx * reach, y - dy * reach, x + dx * reach, y + dy * reach)
        }
    }

    // MARK: Back

    /// Black-and-gold Art Deco card back: double gold frame, a sunburst, and a stepped diamond medallion.
    private func cardBack(_ w: Double, _ h: Double) {
        verticalGradient(Palette.backTop, Palette.backBottom, height: h)
        cairo_paint(cr)
        let thin = max(0.5, w * 0.009), thick = max(0.75, w * 0.014)
        let o = w * 0.06, i = w * 0.095
        color(Palette.gold, 0.9)
        roundedRect(o, o, w - 2 * o, h - 2 * o, w * 0.035)
        stroke(thick)
        color(Palette.gold, 0.45)
        roundedRect(i, i, w - 2 * i, h - 2 * i, w * 0.025)
        stroke(thin)

        roundedRect(i, i, w - 2 * i, h - 2 * i, w * 0.025)
        clip()
        let cx = w / 2, cy = h / 2
        color(Palette.gold, 0.26)
        for k in 0..<48 {
            let a = Double(k) * .pi / 24
            line(cx, cy, cx + cos(a) * h, cy + sin(a) * h)
        }
        stroke(thin)

        let r = w * 0.2
        func medallion(_ size: Double) { diamond(cx, cy, size, size * 1.35) }
        medallion(r); color(Palette.backBottom); fill()
        medallion(r); color(Palette.gold); stroke(thick)
        medallion(r * 0.78); color(Palette.gold, 0.6); stroke(thin)
        medallion(r * 0.42); color(Palette.gold); fill()
        medallion(r * 0.16); color(Palette.backBottom); fill()

        color(Palette.gold, 0.7)
        for (x, y, start) in [(i, i, 0.0), (w - i, i, 0.5), (w - i, h - i, 1.0), (i, h - i, 1.5)] {
            for k in 1...3 {
                cairo_new_sub_path(cr)
                cairo_arc(cr, x, y, w * 0.05 * Double(k), start * .pi, (start + 0.5) * .pi)
            }
        }
        stroke(thin)
    }

    // MARK: Table furniture

    /// The marker shown where a pile is empty.
    func slot(_ pile: PileID, _ w: Double, canRecycle: Bool) {
        let h = w * Self.aspect
        roundedRect(0, 0, w, h, w * 0.08)
        color(Palette.gold, 0.04)
        fill()
        isolated {
            cairo_set_dash(cr, [w * 0.06, w * 0.04], 2, 0)
            color(Palette.gold, 0.32)
            border(0, 0, w, h, w * 0.08, width: max(1, w * 0.015))
        }
        color(Palette.gold, 0.4)
        switch pile {
        case .stock:
            let r = w * 0.13, line = w * 0.035
            if canRecycle {
                // A circular arrow: click to turn the waste back over.
                cairo_arc(cr, w / 2, h / 2, r, -0.3 * .pi, 1.35 * .pi)
                stroke(line)
                let a = -0.3 * Double.pi
                let x = w / 2 + cos(a) * r, y = h / 2 + sin(a) * r, s = w * 0.065
                polygon([(x - s * 1.25, y - s * 0.65), (x + s * 0.75, y - s * 0.95), (x + s * 0.35, y + s * 0.95)])
                fill()
            } else {
                circle(w / 2, h / 2, r)
                stroke(line)
                let d = r * 0.7071
                self.line(w / 2 - d, h / 2 - d, w / 2 + d, h / 2 + d)
                stroke(line)
            }
        case .foundation:
            text("A", w / 2, h / 2, capHeight: w * 0.24, face: .serif)
        case .tableau:
            text("K", w / 2, h / 2, capHeight: w * 0.21, face: .serif)
        case .waste:
            break
        }
    }

    /// Size of the Auto Finish plaque for a given card width.
    static func plaqueSize(_ cardWidth: Double) -> (w: Double, h: Double) { (cardWidth * 0.68, cardWidth * 0.96) }

    /// Auto Finish, styled as a small Art Deco plaque to match the card backs.
    func plaque(_ cardWidth: Double) {
        let (w, h) = Self.plaqueSize(cardWidth)
        color(Palette.black, 0.09)
        for i in 1...5 {
            let s = w * 0.014 * Double(i)
            roundedRect(-s, w * 0.03 - s, w + 2 * s, h + 2 * s, w * 0.07 + s)
            fill()
        }
        roundedRect(0, 0, w, h, w * 0.07)
        verticalGradient(Palette.backTop, Palette.backBottom, height: h)
        fill()
        color(Palette.gold, 0.9)
        border(0, 0, w, h, w * 0.07, width: max(1, w * 0.02))
        color(Palette.gold, 0.4)
        border(w * 0.075, w * 0.075, w * 0.85, h - w * 0.15, w * 0.03, width: max(0.5, w * 0.01))

        // Three chevrons pointing toward the foundations.
        let ch = h * 0.18, top = h * 0.17, step = w * 0.115
        isolated {
            cairo_set_line_cap(cr, CAIRO_LINE_CAP_ROUND)
            for k in 0..<3 {
                let x = w * 0.305 + Double(k) * step
                line(x, top, x + step * 1.4, top + ch / 2)
                cairo_line_to(cr, x, top + ch)
                color(Palette.gold, 0.35 + 0.3 * Double(k))
                stroke(max(1, ch * 0.1))
            }
        }
        color(Palette.gold)
        text("AUTO", w / 2, h * 0.485, capHeight: w * 0.115, maxWidth: w * 0.7, face: .serif,
             weight: PANGO_WEIGHT_MEDIUM, tracking: w * 0.035)
        line(w * 0.27, h * 0.61, w * 0.43, h * 0.61)
        line(w * 0.57, h * 0.61, w * 0.73, h * 0.61)
        stroke(max(0.5, w * 0.008))
        diamond(w / 2, h * 0.61, w * 0.04, w * 0.04)
        fill()
        text("FINISH", w / 2, h * 0.735, capHeight: w * 0.115, maxWidth: w * 0.7, face: .serif,
             weight: PANGO_WEIGHT_MEDIUM, tracking: w * 0.035)
    }
}
