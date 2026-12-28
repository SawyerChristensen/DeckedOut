import SwiftUI
import UIKit

// What a picture taken off screen can't have, and what is drawn instead. Each of these is declared under the name
// SwiftUI uses, so the game's own code picks it up with nothing in it changed: a name declared in the module being
// compiled goes before an imported one. (Two are named in prepare.py instead, because an overload
// of a modifier that a view uses is ambiguous: `.font(` and `.accessibilityFocused(`.)

// MARK: - Text sizes

/// Text on the Mac doesn't grow with the text size, so these are the sizes the iPhone gives each text style, from
/// Apple's table, for `--text largest`. At the default size the real font is used, untouched.
enum TextSizes {
    private static let order: [DynamicTypeSize] = [.xSmall, .small, .medium, .large, .xLarge, .xxLarge, .xxxLarge,
                                                   .accessibility1, .accessibility2, .accessibility3, .accessibility4, .accessibility5]
    private static func points(_ style: Font.TextStyle) -> [CGFloat] {
        switch style {
        case .largeTitle:  return [31, 32, 33, 34, 36, 38, 40, 44, 48, 52, 56, 60]
        case .title:       return [25, 26, 27, 28, 30, 32, 34, 38, 43, 48, 53, 58]
        case .title2:      return [19, 20, 21, 22, 24, 26, 28, 34, 39, 44, 50, 56]
        case .title3:      return [17, 18, 19, 20, 22, 24, 26, 31, 37, 43, 49, 55]
        case .callout:     return [13, 14, 15, 16, 18, 20, 22, 26, 32, 38, 44, 51]
        case .subheadline: return [12, 13, 14, 15, 17, 19, 21, 25, 30, 36, 42, 49]
        case .footnote:    return [12, 12, 12, 13, 15, 17, 19, 23, 27, 33, 38, 44]
        case .caption:     return [11, 11, 11, 12, 14, 16, 18, 22, 26, 32, 37, 43]
        case .caption2:    return [11, 11, 11, 11, 13, 15, 17, 20, 24, 29, 34, 40]
        default:           return [14, 15, 16, 17, 19, 21, 23, 28, 33, 40, 47, 53] // body and headline
        }
    }

    static func points(_ style: Font.TextStyle, at size: DynamicTypeSize) -> CGFloat {
        points(style)[order.firstIndex(of: size) ?? 3]
    }
    static func growth(_ style: Font.TextStyle, at size: DynamicTypeSize) -> CGFloat {
        points(style, at: size) / points(style, at: .large)
    }
}

/// Stands in for `Font` wherever a view writes `.font(.headline)` and the like.
struct SizedFont {
    let make: (DynamicTypeSize) -> Font

    private static func style(_ style: Font.TextStyle, weight: Font.Weight? = nil, design: Font.Design? = nil) -> SizedFont {
        SizedFont { size in
            if size == .large { return .system(style, design: design, weight: weight) }
            return .system(size: TextSizes.points(style, at: size), weight: weight ?? (style == .headline ? .semibold : .regular), design: design)
        }
    }

    static let largeTitle = style(.largeTitle), title = style(.title), title2 = style(.title2), title3 = style(.title3)
    static let headline = style(.headline), subheadline = style(.subheadline), body = style(.body), callout = style(.callout)
    static let footnote = style(.footnote), caption = style(.caption), caption2 = style(.caption2)

    static func system(_ style: Font.TextStyle, design: Font.Design? = nil, weight: Font.Weight? = nil) -> SizedFont {
        self.style(style, weight: weight, design: design)
    }
    static func system(size: CGFloat, weight: Font.Weight? = nil, design: Font.Design? = nil) -> SizedFont {
        SizedFont { _ in .system(size: size, weight: weight, design: design) }
    }
    static func custom(_ name: String, fixedSize: CGFloat) -> SizedFont { SizedFont { _ in .custom(name, fixedSize: fixedSize) } }
    static func custom(_ name: String, size: CGFloat, relativeTo style: Font.TextStyle = .body) -> SizedFont {
        SizedFont { .custom(name, fixedSize: size * TextSizes.growth(style, at: $0)) }
    }

    func weight(_ weight: Font.Weight) -> SizedFont { SizedFont { make($0).weight(weight) } }
    func bold() -> SizedFont { SizedFont { make($0).bold() } }
    func italic() -> SizedFont { SizedFont { make($0).italic() } }
    func width(_ width: Font.Width) -> SizedFont { SizedFont { make($0).width(width) } }
    func leading(_ leading: Font.Leading) -> SizedFont { SizedFont { make($0).leading(leading) } }
    func monospaced() -> SizedFont { SizedFont { make($0).monospaced() } }
    func monospacedDigit() -> SizedFont { SizedFont { make($0).monospacedDigit() } }
}

private struct SizedFontModifier: ViewModifier {
    let font: SizedFont
    @Environment(\.dynamicTypeSize) private var size
    func body(content: Content) -> some View { content.font(font.make(size)) }
}

extension View {
    func sizedFont(_ font: SizedFont) -> some View { modifier(SizedFontModifier(font: font)) }
}

/// A length that follows the text size, as SwiftUI's own does on an iPhone.
@propertyWrapper
struct ScaledMetric<Value: BinaryFloatingPoint>: DynamicProperty {
    private let base: Value
    private let style: Font.TextStyle
    @Environment(\.dynamicTypeSize) private var size

    init(wrappedValue: Value, relativeTo style: Font.TextStyle = .body) {
        base = wrappedValue
        self.style = style
    }
    var wrappedValue: Value { base * Value(TextSizes.growth(style, at: size)) }
}

// MARK: - Views the system draws with UIKit

/// The top of what a scrolling view holds, cut where its frame ends.
struct ScrollView<Content: View>: View {
    private let content: Content
    init(_ axes: Axis.Set = .vertical, showsIndicators: Bool = true, @ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        content
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
            .clipped()
    }
}

/// What stands under a navigation bar (the rules), without the bar.
struct NavigationStack<Content: View>: View {
    private let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View { content }
}

/// UIKit views (the glint on the trophy) aren't drawn.
@MainActor protocol UIViewRepresentable: View {
    associatedtype UIViewType: UIView
    associatedtype Coordinator = Void
    typealias Context = StandInContext<Self>
    func makeUIView(context: Context) -> UIViewType
    func updateUIView(_ view: UIViewType, context: Context)
    func makeCoordinator() -> Coordinator
}
struct StandInContext<Representable: UIViewRepresentable> { let coordinator: Representable.Coordinator }
extension UIViewRepresentable { var body: some View { Color.clear } }
extension UIViewRepresentable where Coordinator == Void { func makeCoordinator() {} }

/// VoiceOver's place on the screen. Off screen SwiftUI draws whatever is marked with it as nothing at all, and as
/// tall as the page.
extension View {
    func notFocused(_ condition: AccessibilityFocusState<Bool>.Binding) -> some View { self }
    func notFocused<Value: Hashable>(_ binding: AccessibilityFocusState<Value>.Binding, equals value: Value) -> some View { self }
}

/// How a text turns into the next. Off screen, one that changes in an animation would keep its old words, in their old
/// place, for good; so none is animated (`Stage.take` says so for every view, and this for those that ask for one).
extension View {
    func noContentTransition(_: ContentTransition) -> some View { contentTransition(.identity) }
}

/// The close button's disc of glass.
struct GlassStandIn: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .frame(width: 34, height: 34)
            .background(Circle().fill(.black.opacity(0.35)))
            .overlay(Circle().stroke(.white.opacity(0.25), lineWidth: 1))
    }
}
