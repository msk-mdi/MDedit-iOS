import UIKit

// The editor's engine (App/Engine) came from MdEdit for the Mac and keeps
// AppKit's names, so fixes carry across between the two. Here they stand
// for UIKit's types.
typealias NSFont = UIFont
typealias NSColor = UIColor
typealias NSImage = UIImage
typealias NSBezierPath = UIBezierPath
typealias NSRect = CGRect
typealias NSPoint = CGPoint
typealias NSSize = CGSize
typealias NSEdgeInsets = UIEdgeInsets
typealias NSTextStorageEditActions = NSTextStorage.EditActions

/// The Mac's alert sound, for commands with nothing to act on. iOS has no
/// such sound; a light tap says the same.
@MainActor
enum NSSound {
    static func beep() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}

// MARK: - Fonts

/// The font traits the engine asks `NSFontManager` for.
struct NSFontTraitMask: OptionSet, Hashable {
    let rawValue: UInt
    static let italicFontMask = NSFontTraitMask(rawValue: 1 << 0)
    static let boldFontMask = NSFontTraitMask(rawValue: 1 << 1)

    var symbolicTraits: UIFontDescriptor.SymbolicTraits {
        var traits: UIFontDescriptor.SymbolicTraits = []
        if contains(.boldFontMask) { traits.insert(.traitBold) }
        if contains(.italicFontMask) { traits.insert(.traitItalic) }
        return traits
    }
}

/// `NSFontManager`'s conversions, through font descriptors.
final class NSFontManager: Sendable {
    static let shared = NSFontManager()

    func convert(_ font: UIFont, toHaveTrait traits: NSFontTraitMask) -> UIFont {
        let descriptor = font.fontDescriptor
        let wanted = descriptor.symbolicTraits.union(traits.symbolicTraits)
        if let converted = descriptor.withSymbolicTraits(wanted) {
            return UIFont(descriptor: converted, size: font.pointSize)
        }
        // A family with no italic: slant the upright face, as AppKit does.
        if traits.contains(.italicFontMask) {
            let bold = traits.contains(.boldFontMask) ? convert(font, toHaveTrait: .boldFontMask) : font
            let slanted = bold.fontDescriptor.withMatrix(CGAffineTransform(a: 1, b: 0, c: 0.2, d: 1, tx: 0, ty: 0))
            return UIFont(descriptor: slanted, size: font.pointSize)
        }
        return font
    }

    func convert(_ font: UIFont, toNotHaveTrait traits: NSFontTraitMask) -> UIFont {
        let descriptor = font.fontDescriptor
        let wanted = descriptor.symbolicTraits.subtracting(traits.symbolicTraits)
        guard let converted = descriptor.withSymbolicTraits(wanted) else { return font }
        return UIFont(descriptor: converted, size: font.pointSize)
    }

    func convert(_ font: UIFont, toSize size: CGFloat) -> UIFont {
        font.withSize(size)
    }

    func font(withFamily family: String, traits: NSFontTraitMask, weight: Int, size: CGFloat) -> UIFont? {
        let descriptor = UIFontDescriptor(fontAttributes: [.family: family])
        let font = UIFont(descriptor: descriptor, size: size)
        guard font.familyName == family else { return nil }
        return traits.isEmpty ? font : convert(font, toHaveTrait: traits)
    }
}

// MARK: - Appearance

/// Light or dark, as the engine asks of AppKit's appearances.
struct NSAppearance: Equatable, Sendable {
    struct Name: Hashable, Sendable {
        let isDark: Bool
        static let aqua = Name(isDark: false)
        static let darkAqua = Name(isDark: true)
    }

    let name: Name

    init?(named name: Name) { self.name = name }

    init(traits: UITraitCollection) {
        name = traits.userInterfaceStyle == .dark ? .darkAqua : .aqua
    }

    func bestMatch(from names: [Name]) -> Name? {
        names.contains(name) ? name : names.first
    }
}

// MARK: - Colours

extension UIColor {
    static var controlAccentColor: UIColor { .tintColor }

    struct ColorSpaceName: Sendable {
        static let sRGB = ColorSpaceName()
        static let deviceRGB = ColorSpaceName()
        static let genericRGB = ColorSpaceName()
    }

    /// The colour in sRGB components. UIKit colours already are, for the
    /// colours the engine makes.
    func usingColorSpace(_ space: ColorSpaceName) -> UIColor? {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        guard getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return nil }
        return UIColor(red: red, green: green, blue: blue, alpha: alpha)
    }

    private var rgba: (red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return (red, green, blue, alpha)
    }

    var redComponent: CGFloat { rgba.red }
    var greenComponent: CGFloat { rgba.green }
    var blueComponent: CGFloat { rgba.blue }
    var alphaComponent: CGFloat { rgba.alpha }

    var brightnessComponent: CGFloat {
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        return brightness
    }

    func blended(withFraction fraction: CGFloat, of other: UIColor) -> UIColor? {
        let a = rgba, b = other.rgba
        return UIColor(
            red: a.red + (b.red - a.red) * fraction,
            green: a.green + (b.green - a.green) * fraction,
            blue: a.blue + (b.blue - a.blue) * fraction,
            alpha: a.alpha + (b.alpha - a.alpha) * fraction
        )
    }

    convenience init(calibratedRed red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
        self.init(red: red, green: green, blue: blue, alpha: alpha)
    }

    convenience init(srgbRed red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
        self.init(red: red, green: green, blue: blue, alpha: alpha)
    }

    convenience init(calibratedWhite white: CGFloat, alpha: CGFloat) {
        self.init(white: white, alpha: alpha)
    }
}

extension UIColor {
    static var platformLabel: UIColor { .label }
}

/// Exports and the bundled KaTeX and Mermaid (`BundledScripts.swift`).
@MainActor
enum Exporter {}

// MARK: - Drawing

extension CGRect {
    /// Fills with the current fill colour, as AppKit's `NSRectFill`.
    func fill() { UIRectFill(self) }

    func fill(using operation: CGBlendMode) { UIRectFillUsingBlendMode(self, operation) }
}

extension CGBlendMode {
    static var sourceOver: CGBlendMode { .normal }
}

extension UIBezierPath {
    convenience init(roundedRect rect: CGRect, xRadius: CGFloat, yRadius: CGFloat) {
        self.init(roundedRect: rect, cornerRadius: min(xRadius, yRadius))
    }
}

extension UIImage {
    /// AppKit's drawing call, for whole images drawn into flipped views,
    /// which UIKit's always are.
    func draw(in rect: CGRect, from source: CGRect, operation: CGBlendMode, fraction: CGFloat, respectFlipped: Bool, hints: [AnyHashable: Any]?) {
        draw(in: rect, blendMode: operation, alpha: fraction)
    }
}

extension UIFont {
    func advancement(forCGGlyph glyph: CGGlyph) -> CGSize {
        var glyph = glyph
        var advance = CGSize.zero
        CTFontGetAdvancesForGlyphs(self as CTFont, .horizontal, &glyph, &advance, 1)
        return advance
    }

    static var systemFontSize: CGFloat { 17 }
}

extension NSLayoutManager {
    /// Line metrics as AppKit's layout manager gives them for a font.
    func defaultLineHeight(for font: UIFont) -> CGFloat { ceil(font.lineHeight) }

    func defaultBaselineOffset(for font: UIFont) -> CGFloat { font.ascender }
}

// MARK: - Text views

extension NSTextContainer {
    nonisolated(unsafe) private static let textViewKey = UnsafeRawPointer(UnsafeMutableRawPointer.allocate(byteCount: 1, alignment: 1))

    private final class WeakBox: NSObject {
        weak var view: UITextView?
        init(_ view: UITextView?) { self.view = view }
    }

    /// The text view laying out into this container. AppKit keeps this link
    /// itself; `MarkdownTextView` sets it on iOS.
    var textView: UITextView? {
        get { (objc_getAssociatedObject(self, Self.textViewKey) as? WeakBox)?.view }
        set { objc_setAssociatedObject(self, Self.textViewKey, WeakBox(newValue), .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
}

extension UITextView {
    /// Where the text container sits in the view, as AppKit's text view says.
    var textContainerOrigin: CGPoint { CGPoint(x: textContainerInset.left, y: textContainerInset.top) }

    var visibleRect: CGRect { bounds }
}

extension UIView {
    func setNeedsDisplay(_ rect: CGRect, avoidAdditionalLayout: Bool) { setNeedsDisplay(rect) }
}

// MARK: - Pasteboard

extension UIPasteboard {
    enum PasteboardType { case string }

    /// A link on the clipboard, read only when there is one, so making a
    /// link does not ask to paste anything else.
    func string(forType type: PasteboardType) -> String? {
        hasURLs ? url?.absoluteString : nil
    }
}

// MARK: - Editing commands

/// The input handler and table editor work on AppKit's text view; on iOS
/// that is the editor's own.
typealias NSTextView = MarkdownTextView

/// AppKit's key-binding actions, which the input handler switches on. iOS
/// has no such responder methods: `EditorViewController` maps the keys and
/// typing that stand for them to these selectors.
class NSResponder: NSObject {
    @objc func insertNewline(_ sender: Any?) {}
    @objc func insertTab(_ sender: Any?) {}
    @objc func insertBacktab(_ sender: Any?) {}
    @objc func deleteBackward(_ sender: Any?) {}
    @objc func moveUp(_ sender: Any?) {}
    @objc func moveDown(_ sender: Any?) {}
    @objc func cancelOperation(_ sender: Any?) {}
}

/// The context being drawn into, as AppKit names it.
enum NSGraphicsContext {
    struct Current {
        let cgContext: CGContext
    }

    static var current: Current? { UIGraphicsGetCurrentContext().map(Current.init) }
}

extension NSAttributedString.Key {
    /// AppKit's tooltip attribute; iOS shows none, so it is only carried.
    static let toolTip = NSAttributedString.Key("NSToolTip")
}

extension UITextView {
    /// Moves the caret to where restyled text now puts it, as AppKit's
    /// text view does when asked.
    func updateInsertionPointStateAndRestartTimer(_ restart: Bool) {
        for case let display as UITextSelectionDisplayInteraction in interactions {
            display.setNeedsSelectionUpdate()
        }
    }
}

extension UIWindow {
    /// The view that has the keyboard, as AppKit's window says.
    var firstResponder: UIView? {
        func search(_ view: UIView) -> UIView? {
            if view.isFirstResponder { return view }
            for subview in view.subviews {
                if let found = search(subview) { return found }
            }
            return nil
        }
        return search(self)
    }
}
