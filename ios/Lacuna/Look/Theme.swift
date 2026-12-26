import LacunaKit
import SwiftUI

extension Color {
    /// A colour of the brand, for light and dark.
    static func brand(_ role: Palette.Role) -> Color {
        Color(uiColor: UIColor { traits in
            let colour = traits.userInterfaceStyle == .dark ? Palette.dark(role) : Palette.light(role)
            return UIColor(red: colour.red, green: colour.green, blue: colour.blue, alpha: 1)
        })
    }
}

extension Font {
    /// Headwords and numbers are set in the system's serif, New York. Everything else is in the system font.
    static func serif(_ style: Font.TextStyle, _ weight: Font.Weight = .semibold) -> Font { .system(style, design: .serif, weight: weight) }
}

/// The page behind everything.
struct Paper: View {
    var body: some View { Color.brand(.paper).ignoresSafeArea() }
}

extension View {
    /// Text of a comfortable width in the middle of a wide screen.
    func readable(_ width: CGFloat = 680) -> some View { frame(maxWidth: width).frame(maxWidth: .infinity) }

    /// A card on the page.
    func card(padding: CGFloat = 16) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.brand(.card), in: .rect(cornerRadius: 20))
    }

    func paper() -> some View { background(Paper()) }

    /// Shorter animations become none when the user wants less motion.
    func gentle<Value: Equatable>(_ value: Value) -> some View { modifier(Gentle(value: value)) }
}

extension View {
    /// Shakes the head: each new number above 0 moves it once. It stays still when the user wants less motion.
    func shake(_ times: Int) -> some View { modifier(Shake(times: times)) }
}

private struct Shake: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var isStill
    let times: Int
    func body(content: Content) -> some View {
        let part = isStill || times == 0 ? 0.0 : 1.0
        return content.keyframeAnimator(initialValue: 0.0, trigger: times) { [part] view, x in view.offset(x: part * x) } keyframes: { _ in
            KeyframeTrack {
                LinearKeyframe(8, duration: 0.06)
                LinearKeyframe(-8, duration: 0.08)
                LinearKeyframe(5, duration: 0.07)
                LinearKeyframe(0, duration: 0.06)
            }
        }
    }
}

private struct Gentle<Value: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var isStill
    let value: Value
    func body(content: Content) -> some View { content.animation(isStill ? nil : .snappy(duration: 0.25), value: value) }
}

/// The main button of a screen: the marigold piece that fills the gap.
struct MainButton: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .padding(.vertical, 14)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(Color.brand(isEnabled ? .onMarigold : .quiet))
            .background(Color.brand(isEnabled ? .marigold : .line), in: .rect(cornerRadius: 16))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(.rect(cornerRadius: 16))
    }
}

/// A button that matters less.
struct QuietButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .padding(.vertical, 12)
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(Color.brand(.ink))
            .background(Color.brand(.card), in: .rect(cornerRadius: 16))
            .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Color.brand(.line), lineWidth: 1.5) }
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(.rect(cornerRadius: 16))
    }
}

/// How far something is: a line that a marigold piece fills.
struct GapBar: View {
    let value: Double
    let label: String

    var body: some View {
        GeometryReader { space in
            Capsule().fill(Color.brand(.line)).overlay(alignment: .leading) {
                Capsule().fill(Color.brand(.marigold)).frame(width: max(space.size.height, space.size.width * min(1, max(0, value))))
            }
        }
        .frame(height: 8)
        .gentle(value)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(percent(min(1, max(0, value))))
        .accessibilityRespondsToUserInteraction(false)
        .contentShape(.accessibility, Rectangle().inset(by: -18)) // a finger that explores the screen finds the thin bar
    }
}

/// A small heading above a group.
struct Heading: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(Color.brand(.quiet)).accessibilityAddTraits(.isHeader)
    }
}

extension EnvironmentValues {
    /// The window is wider than high, with room for two columns. RootView measures it.
    @Entry var isWide = false
}

/// Two parts side by side in landscape, one above the other in portrait and at the largest text sizes.
struct SideBySide<First: View, Second: View>: View {
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.isWide) private var isWide
    @ViewBuilder let first: First
    @ViewBuilder let second: Second

    var body: some View {
        let columns = isWide && !textSize.isAccessibilitySize
        let layout = columns ? AnyLayout(HStackLayout(alignment: .top, spacing: 24)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 20))
        layout {
            // as high as they want to be: side by side they were offered less, and cut their text short
            first.frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            second.frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
        }
        .readable(columns ? 1080 : 680)
    }
}

/// As many columns of one width as fit. Not lazy: a short list does not need that, and its height is the same wherever the page is scrolled to.
struct Columns: Layout {
    let least: CGFloat
    var space: CGFloat = 16
    var rowSpace: CGFloat = 10
    /// Whether the low ones of a row stand at its top, and not in its middle.
    var atTop = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        // a parent may ask with no width, or with an endless one
        let width = min(10_000, max(1, proposal.width ?? least)), rows = heights(subviews, columns(width))
        return CGSize(width: width, height: rows.reduce(0, +) + rowSpace * CGFloat(max(0, rows.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let columns = columns(bounds.width)
        var top = bounds.minY
        for (row, height) in heights(subviews, columns).enumerated() {
            for place in 0..<columns.count where row * columns.count + place < subviews.count {
                let left = bounds.minX + CGFloat(place) * (columns.width + space)
                subviews[row * columns.count + place].place(at: CGPoint(x: left, y: atTop ? top : top + height / 2), anchor: atTop ? .topLeading : .leading, proposal: ProposedViewSize(width: columns.width, height: height))
            }
            top += height + rowSpace
        }
    }

    private func columns(_ width: CGFloat) -> (count: Int, width: CGFloat) {
        let count = max(1, Int((width + space) / (least + space)))
        return (count, max(0, (width - space * CGFloat(count - 1)) / CGFloat(count)))
    }

    private func heights(_ subviews: Subviews, _ columns: (count: Int, width: CGFloat)) -> [CGFloat] {
        stride(from: 0, to: subviews.count, by: columns.count).map { first in
            (first..<min(first + columns.count, subviews.count)).map { subviews[$0].sizeThatFits(ProposedViewSize(width: columns.width, height: nil)).height }.max() ?? 0
        }
    }
}

/// Lays its parts out like words in a line, and starts a new line when one is full.
struct Flow: Layout {
    var space: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let places = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: proposal.width ?? places.map(\.maxX).max() ?? 0, height: places.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, place) in zip(subviews, arrange(subviews, width: bounds.width)) {
            view.place(at: CGPoint(x: bounds.minX + place.minX, y: bounds.minY + place.minY), proposal: ProposedViewSize(place.size))
        }
    }

    private func arrange(_ views: Subviews, width: CGFloat) -> [CGRect] {
        var places: [CGRect] = [], x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0
        for view in views {
            let size = view.sizeThatFits(ProposedViewSize(width: width.isFinite ? width : nil, height: nil))
            if x > 0, x + size.width > width {
                (x, y, line) = (0, y + line + space, 0)
            }
            places.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            (x, line) = (x + size.width + space, max(line, size.height))
        }
        return places
    }
}
