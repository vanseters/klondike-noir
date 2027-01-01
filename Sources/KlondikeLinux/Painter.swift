import CGtk4
import Foundation
import KlondikeCore

/// Noir: a spotlit black table, ivory cards, gold detailing and one bright red (the Mac app's palette).
enum Palette {
    static let tableLight: UInt32 = 0x2A2A30
    static let tableMid: UInt32 = 0x131316
    static let tableDark: UInt32 = 0x050506
    static let paper: UInt32 = 0xE0D9C9
    static let paperShade: UInt32 = 0xD1C9B7
    static let red: UInt32 = 0xC41F30
    static let ink: UInt32 = 0x141519
    static let gold: UInt32 = 0xC9A14F
    static let backTop: UInt32 = 0x1C1C21
    static let backBottom: UInt32 = 0x0F0F12
    /// The rim of a face-down card, so that stacked backs can be told apart and counted.
    static let backEdge: UInt32 = 0x78736B
    static let black: UInt32 = 0x000000

    static func ink(for card: Card) -> UInt32 { card.isRed ? red : ink }
}

/// A thin wrapper over a Cairo context with the handful of operations the card art needs.
struct Painter {
    let cr: OpaquePointer

    /// Draws into a new texture of `width` x `height` units at `scale` pixels per unit.
    static func texture(width: Double, height: Double, scale: Double, _ draw: (Painter) -> Void) -> OpaquePointer {
        let w = Int32(max(1, (width * scale).rounded(.up))), h = Int32(max(1, (height * scale).rounded(.up)))
        let surface = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, w, h)!
        let cr = cairo_create(surface)!
        // Fill the rounded-up pixel size exactly, so the texture maps onto its rectangle without a seam.
        cairo_scale(cr, Double(w) / width, Double(h) / height)
        draw(Painter(cr: cr))
        cairo_destroy(cr)
        cairo_surface_flush(surface)
        let stride = Int(cairo_image_surface_get_stride(surface))
        let bytes = g_bytes_new(cairo_image_surface_get_data(surface), gsize(stride * Int(h)))
        // Cairo's ARGB32 is a native-endian word: B, G, R, A in memory on both x86-64 and ARM.
        let texture = gdk_memory_texture_new(w, h, GDK_MEMORY_B8G8R8A8_PREMULTIPLIED, bytes, gsize(stride))!
        g_bytes_unref(bytes)
        cairo_surface_destroy(surface)
        return texture
    }

    // MARK: State

    func isolated(_ draw: () -> Void) {
        cairo_save(cr)
        draw()
        cairo_restore(cr)
    }

    func translate(_ x: Double, _ y: Double) { cairo_translate(cr, x, y) }
    func scale(_ s: Double) { cairo_scale(cr, s, s) }
    func rotateHalfTurn() { cairo_rotate(cr, .pi) }
    func clip() { cairo_clip(cr) }

    func color(_ hex: UInt32, _ alpha: Double = 1) {
        cairo_set_source_rgba(cr, Double((hex >> 16) & 0xFF) / 255, Double((hex >> 8) & 0xFF) / 255,
                              Double(hex & 0xFF) / 255, alpha)
    }

    func verticalGradient(_ top: UInt32, _ bottom: UInt32, height: Double) {
        let pattern = cairo_pattern_create_linear(0, 0, 0, height)!
        for (offset, hex) in [(0.0, top), (1.0, bottom)] {
            cairo_pattern_add_color_stop_rgb(pattern, offset, Double((hex >> 16) & 0xFF) / 255,
                                             Double((hex >> 8) & 0xFF) / 255, Double(hex & 0xFF) / 255)
        }
        cairo_set_source(cr, pattern)
        cairo_pattern_destroy(pattern)
    }

    // MARK: Paths

    func fill(keep: Bool = false) { if keep { cairo_fill_preserve(cr) } else { cairo_fill(cr) } }

    func stroke(_ width: Double) {
        cairo_set_line_width(cr, width)
        cairo_stroke(cr)
    }

    func line(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) {
        cairo_move_to(cr, x1, y1)
        cairo_line_to(cr, x2, y2)
    }

    func polygon(_ points: [(Double, Double)]) {
        for (i, p) in points.enumerated() {
            if i == 0 { cairo_move_to(cr, p.0, p.1) } else { cairo_line_to(cr, p.0, p.1) }
        }
        cairo_close_path(cr)
    }

    func circle(_ x: Double, _ y: Double, _ radius: Double) {
        cairo_new_sub_path(cr)
        cairo_arc(cr, x, y, radius, 0, 2 * .pi)
        cairo_close_path(cr)
    }

    func diamond(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double) {
        polygon([(x, y - ry), (x + rx, y), (x, y + ry), (x - rx, y)])
    }

    func roundedRect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double) {
        cairo_new_sub_path(cr)
        cairo_arc(cr, x + w - r, y + r, r, -.pi / 2, 0)
        cairo_arc(cr, x + w - r, y + h - r, r, 0, .pi / 2)
        cairo_arc(cr, x + r, y + h - r, r, .pi / 2, .pi)
        cairo_arc(cr, x + r, y + r, r, .pi, 3 * .pi / 2)
        cairo_close_path(cr)
    }

    /// Outlines a rounded rectangle with the stroke kept inside its bounds.
    func border(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double, width: Double) {
        roundedRect(x + width / 2, y + width / 2, w - width, h - width, max(0, r - width / 2))
        stroke(width)
    }

    /// Adds an SVG path using the absolute commands the court artwork uses (M, L, C, Q, Z).
    func svg(_ d: String) {
        let tokens = d.split(separator: " ")
        var i = 0
        var command: Substring = "M"
        func point() -> (Double, Double) {
            defer { i += 2 }
            return (Double(tokens[i]) ?? 0, Double(tokens[i + 1]) ?? 0)
        }
        while i < tokens.count {
            if tokens[i].first!.isLetter {
                command = tokens[i]
                i += 1
                if command == "Z" { cairo_close_path(cr) }
                continue
            }
            switch command {
            case "M":
                let p = point()
                cairo_move_to(cr, p.0, p.1)
                command = "L" // further pairs after M are line-tos, as in SVG
            case "C":
                let a = point(), b = point(), p = point()
                cairo_curve_to(cr, a.0, a.1, b.0, b.1, p.0, p.1)
            case "Q":
                var x = 0.0, y = 0.0
                cairo_get_current_point(cr, &x, &y)
                let c = point(), p = point()
                cairo_curve_to(cr, x + (c.0 - x) * 2 / 3, y + (c.1 - y) * 2 / 3,
                               p.0 + (c.0 - p.0) * 2 / 3, p.1 + (c.1 - p.1) * 2 / 3, p.0, p.1)
            default:
                let p = point()
                cairo_line_to(cr, p.0, p.1)
            }
        }
    }

    /// Adds a suit symbol `size` tall, centred on (x, y). Drawn as curves so it never depends on fonts.
    func suit(_ suit: Suit, _ x: Double, _ y: Double, size: Double) {
        // The symbols are drawn in a 100 x 100 box.
        isolated {
            translate(x - size / 2, y - size / 2)
            scale(size / 100)
            switch suit {
            case .hearts:
                svg("M 50 96 C 40 82 4 60 4 31 C 4 14 16 4 28 4 C 38 4 46 10 50 20 C 54 10 62 4 72 4 C 84 4 96 14 96 31 C 96 60 60 82 50 96 Z")
            case .diamonds:
                svg("M 50 2 C 58 18 72 36 87 50 C 72 64 58 82 50 98 C 42 82 28 64 13 50 C 28 36 42 18 50 2 Z")
            case .spades:
                svg("M 50 3 C 58 20 95 40 95 63 C 95 77 85 85 74 85 C 65 85 57 80 53.5 72 C 54 84 58 92 67 97 L 33 97 C 42 92 46 84 46.5 72 C 43 80 35 85 26 85 C 15 85 5 77 5 63 C 5 40 42 20 50 3 Z")
            case .clubs:
                circle(50, 25, 21.5)
                circle(25, 60, 21.5)
                circle(75, 60, 21.5)
                circle(50, 51, 13)
                svg("M 53 58 C 53.5 78 58 91 68 97 L 32 97 C 42 91 46.5 78 47 58 Z")
            }
        }
    }

    // MARK: Text

    enum Face {
        case sans, serif

        /// First installed family wins; the generic name at the end always resolves to something.
        var families: String {
            switch self {
            case .sans: return "Nunito, Adwaita Sans, Cantarell, Liberation Sans, Noto Sans, sans-serif"
            case .serif: return "Playfair Display, Noto Serif, Liberation Serif, DejaVu Serif, serif"
            }
        }
    }

    /// Draws text centred on (x, y) by its visible ink. Capitals come out `capHeight` tall whichever font is
    /// installed. Letters with a tail (a J or Q in some fonts) are shrunk to that height, and anything wider than
    /// `maxWidth` is squeezed to fit.
    func text(_ string: String, _ x: Double, _ y: Double, capHeight: Double, maxWidth: Double = .infinity,
              face: Face, weight: PangoWeight = PANGO_WEIGHT_BOLD, tracking: Double = 0) {
        let layout = pango_cairo_create_layout(cr)!
        let font = pango_font_description_new()!
        pango_font_description_set_family(font, face.families)
        pango_font_description_set_weight(font, weight)
        // Lay out at a large fixed size and scale the drawing: exact sizes, no hinting surprises.
        let base = 200.0
        pango_font_description_set_absolute_size(font, base * Double(PANGO_SCALE))
        pango_layout_set_font_description(layout, font)
        pango_font_description_free(font)

        var ink = PangoRectangle()
        pango_layout_set_text(layout, "H", -1)
        pango_layout_get_pixel_extents(layout, &ink, nil)
        let capital = ink.height

        pango_layout_set_text(layout, string, -1)
        pango_layout_get_pixel_extents(layout, &ink, nil)
        let scaleY = capHeight / Double(max(1, capital, ink.height))
        if tracking != 0 {
            let attributes = pango_attr_list_new()!
            pango_attr_list_insert(attributes, pango_attr_letter_spacing_new(Int32(tracking / scaleY * Double(PANGO_SCALE))))
            pango_layout_set_attributes(layout, attributes)
            pango_attr_list_unref(attributes)
        }
        pango_layout_get_pixel_extents(layout, &ink, nil)
        let scaleX = min(scaleY, maxWidth / Double(max(1, ink.width)))
        isolated {
            translate(x, y)
            cairo_scale(cr, scaleX, scaleY)
            cairo_translate(cr, -Double(ink.x) - Double(ink.width) / 2, -Double(ink.y) - Double(ink.height) / 2)
            pango_cairo_layout_path(cr, layout)
            cairo_fill(cr)
        }
        g_object_unref(UnsafeMutableRawPointer(layout))
    }
}
