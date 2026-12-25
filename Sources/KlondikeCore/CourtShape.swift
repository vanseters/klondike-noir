/// Colour slots used by the court-card artwork. Suit-specific ones are resolved per card.
public enum CourtInk: Sendable {
    case primary, accent, hair, skin, gold, ivory, ink, eye, lips, jewel, leaf, wood, steel, rose, ray

    /// The slot's colour as 0xRRGGBB. Noir palette: black, ivory and gold, with deep red only for the red suits.
    public func hex(for card: Card) -> UInt32 {
        switch self {
        case .primary: return card.isRed ? 0x8C1626 : 0x17181D
        case .accent:
            switch card.suit {
            case .spades: return 0x4B4E57   // pewter
            case .hearts: return 0x4A1220   // oxblood
            case .diamonds: return 0x8A6A3A // bronze
            case .clubs: return 0x2F3B36    // bottle green-black
            }
        case .hair:
            if card.rank == 13 { // Kings are older: greys and silvers
                switch card.suit {
                case .spades: return 0x8E9096
                case .hearts: return 0xBDB7AD
                case .diamonds: return 0xA99880
                case .clubs: return 0xE2DED6
                }
            }
            switch card.suit {
            case .spades: return 0x1C1B1E
            case .hearts: return 0x3A1D15
            case .diamonds: return 0x9A8263
            case .clubs: return 0x2A231E
            }
        case .skin: return 0xECDFCF
        case .gold, .ray: return 0xC9A04E
        case .ivory: return 0xEAE2D1
        case .ink: return 0x141519
        case .eye: return 0x1E2026
        case .lips: return 0x8C2E38
        case .jewel: return 0x1A1B20    // onyx
        case .leaf: return 0x2F3B33
        case .wood: return 0x4A3A2C
        case .steel: return 0xA9ADB3
        case .rose: return 0x8C1626
        }
    }

    public var opacity: Double { self == .ray ? 0.16 : 1 }
}

/// Engraving-style textures drawn over a shape's fill, clipped to the shape.
public enum CourtPattern: Sendable {
    case hatch    // fine diagonal shading
    case strands  // hair texture
    case lattice  // gold brocade on the robes
}

/// One filled and/or outlined shape of a portrait. Each app parses `svg` into its own path type.
public struct CourtShape: Sendable {
    public let svg: String
    public let fill: CourtInk?
    public let stroke: Double
    public let pattern: CourtPattern?

    init(_ svg: String, fill: CourtInk?, stroke: Double, pattern: CourtPattern? = nil) {
        self.svg = svg
        self.fill = fill
        self.stroke = stroke
        self.pattern = pattern
    }
}
