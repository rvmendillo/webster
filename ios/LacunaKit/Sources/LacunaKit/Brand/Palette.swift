import Foundation

/// The brand's colours. This is the only colour table: the app, the icons and the launch screen are made from it
/// (scripts/brand-assets.mjs reads this file).
public struct Palette: Sendable {
    public enum Role: String, CaseIterable, Sendable {
        /// The page, and a card on it.
        case paper, card
        /// Text, and text that matters less.
        case ink, quiet
        /// The gap and what fills it, and text on it.
        case marigold, onMarigold
        /// Marigold that can be read as text.
        case amber
        case right, wrong
        /// Lines and empty tracks.
        case line
        /// A filled surface of ink, and text on it.
        case deep, onDeep
    }

    public struct Colour: Equatable, Sendable {
        public let red: Double, green: Double, blue: Double
        public let hex: UInt32

        init(_ hex: UInt32) {
            self.hex = hex
            (red, green, blue) = (Double(hex >> 16 & 255) / 255, Double(hex >> 8 & 255) / 255, Double(hex & 255) / 255)
        }

        /// How light a colour looks, from 0 to 1 (WCAG 2.2).
        var luminance: Double {
            func linear(_ x: Double) -> Double { x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        }

        /// From 1, the same, to 21, black on white. Text needs 4.5.
        public func contrast(with other: Colour) -> Double {
            let (a, b) = (luminance, other.luminance)
            return (max(a, b) + 0.05) / (min(a, b) + 0.05)
        }
    }

    public static func light(_ role: Role) -> Colour {
        switch role {
        case .paper: Colour(0xFBF6E9)
        case .card: Colour(0xFFFFFF)
        case .ink: Colour(0x14203A)
        case .quiet: Colour(0x545E75)
        case .marigold: Colour(0xF5A81C)
        case .onMarigold: Colour(0x14203A)
        case .amber: Colour(0x875400)
        case .right: Colour(0x1B6843)
        case .wrong: Colour(0xA12A2A)
        case .line: Colour(0xE4DCC6)
        case .deep: Colour(0x14203A)
        case .onDeep: Colour(0xFBF6E9)
        }
    }

    public static func dark(_ role: Role) -> Colour {
        switch role {
        case .paper: Colour(0x0D1529)
        case .card: Colour(0x18233E)
        case .ink: Colour(0xF7F1E1)
        case .quiet: Colour(0xB3BCD1)
        case .marigold: Colour(0xFFB732)
        case .onMarigold: Colour(0x14203A)
        case .amber: Colour(0xFFC766)
        case .right: Colour(0x7DD6A3)
        case .wrong: Colour(0xFFA097)
        case .line: Colour(0x33405F)
        case .deep: Colour(0xF7F1E1)
        case .onDeep: Colour(0x14203A)
        }
    }

    /// Every pair of text and background that the app uses.
    public static let textOnBackground: [(text: Role, background: Role)] =
        [Role.ink, .quiet, .amber, .right, .wrong].flatMap { text in [Role.paper, .card].map { (text, $0) } } + [(.onMarigold, .marigold), (.onDeep, .deep)]
}
