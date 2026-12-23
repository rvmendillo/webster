/// The logo: three lines of a page. In the middle one a piece is missing, and a marigold piece fills the gap.
///
/// This is the only drawing of it. The app draws these shapes, and scripts/brand-assets.mjs reads them from this file for the icons and
/// the launch screen. Measures are parts of a square of 100 by 100.
public struct Logo: Sendable {
    public struct Piece: Equatable, Sendable {
        public let x: Double, y: Double, width: Double, height: Double, radius: Double
        /// The piece that fills the gap.
        public let fills: Bool
    }

    public static let size = 100.0
    public static let pieces = [
        Piece(x: 20, y: 24, width: 60, height: 11, radius: 5.5, fills: false),
        Piece(x: 20, y: 44.5, width: 15, height: 11, radius: 5.5, fills: false),
        Piece(x: 41, y: 41, width: 24, height: 18, radius: 6, fills: true),
        Piece(x: 71, y: 44.5, width: 9, height: 11, radius: 4.5, fills: false),
        Piece(x: 20, y: 65, width: 42, height: 11, radius: 5.5, fills: false),
    ]
    public static let name = "Lacuna"
    public static let tagline = "Find the gaps. Fill them."
}
