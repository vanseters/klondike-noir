#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

/// Where things sit on a card face, shared by both apps. Every length is a fraction of the card's width, except
/// the `y` of a pip, which is a fraction of its height.
///
/// The corner index has a lane to itself down each side: nothing in the middle of a card reaches into it.
public enum CardFaceLayout {
    // Corner index: the rank with its suit underneath, both centred on `indexX`.
    public static let indexX: CGFloat = 0.11
    public static let rankY: CGFloat = 0.125
    public static let rankCapHeight: CGFloat = 0.127
    /// The widest rank, "10", is squeezed to this.
    public static let rankMaxWidth: CGFloat = 0.166
    public static let indexSuitY: CGFloat = 0.27
    public static let indexSuitSize: CGFloat = 0.11

    public static let pipSize: CGFloat = 0.155

    // The framed portrait on the Jack, Queen and King.
    public static let courtWidth: CGFloat = 0.58
    public static let courtHeight: CGFloat = 0.72 * BoardLayout.aspect

    /// Classic pip arrangement for 2–10, on a 3-column grid. Lower-half pips point downwards.
    public static func pips(rank: Int) -> [CGPoint] { layouts[rank] ?? [] }

    private static let layouts: [Int: [CGPoint]] = {
        let l: CGFloat = 0.34, c: CGFloat = 0.5, r: CGFloat = 0.66
        let top: CGFloat = 0.2, mid: CGFloat = 0.5, bottom: CGFloat = 0.8
        func row(_ y: CGFloat) -> [CGPoint] { [CGPoint(x: l, y: y), CGPoint(x: r, y: y)] }
        func centre(_ ys: CGFloat...) -> [CGPoint] { ys.map { CGPoint(x: c, y: $0) } }
        let four = row(top) + row(bottom)
        let six = four + row(mid)
        let eight = four + row(0.4) + row(0.6)
        return [
            2: centre(top, bottom),
            3: centre(top, mid, bottom),
            4: four,
            5: four + centre(mid),
            6: six,
            7: six + centre(0.35),
            8: six + centre(0.35, 0.65),
            9: eight + centre(mid),
            10: eight + centre(0.3, 0.7),
        ]
    }()
}
