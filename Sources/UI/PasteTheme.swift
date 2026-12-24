import SwiftUI
import AppKit

/// Shared visual language for the PasteClone interface.
///
/// The direction follows Paste's warm, colourful identity: a cream frosted
/// shelf, colour-coded clipboard cards and a single warm orange accent, with
/// generous rounded corners. Every helper resolves light / dark mode on its own.
enum PasteTheme {
    static let panelCornerRadius: CGFloat = 28
    static let cardCornerRadius: CGFloat = 20
    static let previewCornerRadius: CGFloat = 24

    // MARK: Colour helpers

    static func isDark(_ appearance: NSAppearance) -> Bool {
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }

    static func nsColor(_ hex: UInt32, alpha: CGFloat = 1) -> NSColor {
        let red = CGFloat((hex >> 16) & 0xFF) / 255
        let green = CGFloat((hex >> 8) & 0xFF) / 255
        let blue = CGFloat(hex & 0xFF) / 255
        return NSColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }

    static func dynamicNSColor(light: UInt32, dark: UInt32, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) -> NSColor {
        NSColor(name: nil) { appearance in
            let darkMode = isDark(appearance)
            return nsColor(darkMode ? dark : light, alpha: darkMode ? darkAlpha : lightAlpha)
        }
    }

    static func dynamicColor(light: UInt32, dark: UInt32, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) -> Color {
        Color(nsColor: dynamicNSColor(light: light, dark: dark, lightAlpha: lightAlpha, darkAlpha: darkAlpha))
    }

    /// Warm coral accent — Paste's product identity. The deeper tone keeps white
    /// button text readable; the vivid tone is used for selection rings.
    static var blue: Color { Color(nsColor: nsColor(0xE85A1F)) }
    /// Paste's signature coral orange, used for the card selection ring.
    static var blueBright: Color { Color(nsColor: nsColor(0xFB5F31)) }
    static var warmAccent: Color { Color(nsColor: nsColor(0xFB5F31)) }

    static var panelBackground: Color {
        dynamicColor(light: 0xFDF7EF, dark: 0x1C1C21)
    }
    static var previewSurface: Color {
        dynamicColor(light: 0xFFFDF9, dark: 0x222228)
    }
    static var previewEmptySurface: Color {
        dynamicColor(light: 0xFCF8F1, dark: 0x202026)
    }
    static var subtleSurface: Color {
        dynamicColor(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.045, darkAlpha: 0.07)
    }
    static var hairline: Color {
        Color(nsColor: dynamicNSColor(light: 0x111216, dark: 0xFFFFFF, lightAlpha: 0.085, darkAlpha: 0.11))
    }

    // MARK: Clipboard item colours

    static func accent(for item: ClipboardItem) -> Color {
        if item.isColor, let hex = item.colorHex, let color = NSColor(hex: hex) {
            return Color(nsColor: color)
        }
        if item.isSnippet {
            return dynamicColor(light: 0x8B5CF6, dark: 0xC7B2FF)
        }
        switch item.type {
        case ClipType.link:
            return dynamicColor(light: 0x158AF2, dark: 0x7CC0FF)
        case ClipType.image:
            return dynamicColor(light: 0xFB5F31, dark: 0xFFB08A)
        case ClipType.file:
            return dynamicColor(light: 0x2FA968, dark: 0x8FDBB4)
        default:
            return dynamicColor(light: 0xE8930C, dark: 0xFFCE75)
        }
    }

    static func cardSurface(for item: ClipboardItem) -> Color {
        // Paste's cards read as warm white paper; type colour arrives through
        // the icon, preview content and a very light accent wash.
        if item.isColor {
            return dynamicColor(light: 0xFFFFFF, dark: 0x27282F)
        }
        if item.isSnippet {
            return dynamicColor(light: 0xFDFAFF, dark: 0x282330)
        }
        switch item.type {
        case ClipType.link:
            return dynamicColor(light: 0xFBFDFF, dark: 0x202830)
        case ClipType.image:
            return dynamicColor(light: 0xFFFCF8, dark: 0x2B2421)
        case ClipType.file:
            return dynamicColor(light: 0xFCFEFA, dark: 0x202A24)
        default:
            return dynamicColor(light: 0xFFFCF5, dark: 0x272521)
        }
    }

    static func badgeSurface(for item: ClipboardItem) -> Color {
        accent(for: item).opacity(0.14)
    }

    static func previewColumnBackground(for item: ClipboardItem?) -> Color {
        guard let item else { return previewEmptySurface }
        return cardSurface(for: item).opacity(0.36)
    }
}

// MARK: - AppKit chrome button

final class ChromeButton: NSButton {
    enum Style {
        case primary
        case secondary
        case soft
        case accentSoft
        case icon
        case filter
        case filterActive
    }

    var chromeStyle: Style = .secondary {
        didSet { refreshChrome() }
    }

    private var symbolName: String?

    init(title: String, symbol: String? = nil, style: Style = .secondary, target: AnyObject? = nil, action: Selector? = nil) {
        self.chromeStyle = style
        self.symbolName = symbol
        super.init(frame: .zero)
        self.target = target
        self.action = action
        isBordered = false
        wantsLayer = true
        setButtonType(.momentaryChange)
        imagePosition = .imageLeading
        imageHugsTitle = true
        focusRingType = .none
        self.title = title
        refreshChrome()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var intrinsicContentSize: NSSize {
        var size = super.intrinsicContentSize
        if chromeStyle == .icon || title.isEmpty {
            size.width = 34
            size.height = 34
        } else {
            size.height = 34
            size.width += 24
        }
        return size
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        refreshChrome()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshChrome()
    }

    func update(title newTitle: String? = nil, symbol newSymbol: String? = nil, style newStyle: Style? = nil) {
        if let newTitle { title = newTitle }
        if let newSymbol { symbolName = newSymbol }
        if let newStyle { chromeStyle = newStyle }
        refreshChrome()
    }

    private func refreshChrome() {
        guard let layer else { return }
        let dark = PasteTheme.isDark(effectiveAppearance)
        let label = dark ? PasteTheme.nsColor(0xFFFFFF, alpha: 0.88) : PasteTheme.nsColor(0x1A1B20, alpha: 0.88)
        let muted = dark ? PasteTheme.nsColor(0xFFFFFF, alpha: 0.62) : PasteTheme.nsColor(0x1A1B20, alpha: 0.60)
        let blue = dark ? PasteTheme.nsColor(0xFFB08A) : PasteTheme.nsColor(0xE85A1F)
        let blueFill = dark ? PasteTheme.nsColor(0xFB5F31) : PasteTheme.nsColor(0xE85A1F)

        var background = NSColor.clear
        var foreground = label
        var border = NSColor.clear
        var borderWidth: CGFloat = 0
        var radius: CGFloat = 15
        let fontSize: CGFloat = 12

        switch chromeStyle {
        case .primary:
            background = blueFill
            foreground = .white
            borderWidth = 0
            radius = 15
        case .secondary:
            background = dark ? PasteTheme.nsColor(0xFFFFFF, alpha: 0.09) : PasteTheme.nsColor(0xFFFFFF, alpha: 0.86)
            border = dark ? PasteTheme.nsColor(0xFFFFFF, alpha: 0.11) : PasteTheme.nsColor(0x111216, alpha: 0.09)
            borderWidth = 1
            radius = 15
        case .soft:
            background = dark ? PasteTheme.nsColor(0xFFFFFF, alpha: 0.07) : PasteTheme.nsColor(0x111216, alpha: 0.055)
            borderWidth = 0
            radius = 13
        case .accentSoft:
            background = dark ? PasteTheme.nsColor(0xFB5F31, alpha: 0.22) : PasteTheme.nsColor(0xFB5F31, alpha: 0.12)
            border = dark ? PasteTheme.nsColor(0xFFB08A, alpha: 0.32) : PasteTheme.nsColor(0xFB5F31, alpha: 0.18)
            borderWidth = 1
            foreground = blue
            radius = 15
        case .icon:
            background = dark ? PasteTheme.nsColor(0xFFFFFF, alpha: 0.08) : PasteTheme.nsColor(0xFFFFFF, alpha: 0.72)
            border = dark ? PasteTheme.nsColor(0xFFFFFF, alpha: 0.10) : PasteTheme.nsColor(0x111216, alpha: 0.07)
            borderWidth = 1
            radius = 12
        case .filter:
            background = .clear
            foreground = muted
            borderWidth = 0
            radius = 13
        case .filterActive:
            background = dark ? PasteTheme.nsColor(0xFB5F31, alpha: 0.24) : PasteTheme.nsColor(0xFB5F31, alpha: 0.12)
            border = dark ? PasteTheme.nsColor(0xFFB08A, alpha: 0.32) : PasteTheme.nsColor(0xFB5F31, alpha: 0.18)
            borderWidth = 1
            foreground = blue
            radius = 13
        }

        layer.cornerRadius = radius
        layer.cornerCurve = .continuous
        layer.backgroundColor = background.cgColor
        layer.borderColor = border.cgColor
        layer.borderWidth = borderWidth

        let font = NSFont.systemFont(ofSize: fontSize, weight: chromeStyle == .filter || chromeStyle == .filterActive ? .medium : .semibold)
        self.font = font
        attributedTitle = NSAttributedString(
            string: title,
            attributes: [.font: font, .foregroundColor: foreground]
        )
        contentTintColor = foreground

        let configuration = NSImage.SymbolConfiguration(pointSize: 11.5, weight: .semibold)
        if let symbolName, let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) {
            self.image = image
            imagePosition = title.isEmpty ? .imageOnly : .imageLeading
        } else if title.isEmpty {
            self.image = nil
        } else {
            // Preserve a previously supplied image only when no explicit symbol is used.
            imagePosition = .noImage
        }
    }
}

// MARK: - Rounded search field container

final class SearchBarContainer: NSView {
    let searchField: NSSearchField
    private var isEditing = false

    init(searchField: NSSearchField) {
        self.searchField = searchField
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerCurve = .continuous

        searchField.translatesAutoresizingMaskIntoConstraints = false
        addSubview(searchField)
        NSLayoutConstraint.activate([
            searchField.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            searchField.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            searchField.centerYAnchor.constraint(equalTo: centerYAnchor),
            searchField.heightAnchor.constraint(equalToConstant: 26)
        ])

        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(editingBegan), name: NSControl.textDidBeginEditingNotification, object: searchField)
        center.addObserver(self, selector: #selector(editingEnded), name: NSControl.textDidEndEditingNotification, object: searchField)
        refreshAppearance()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        refreshAppearance()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshAppearance()
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(searchField)
    }

    @objc private func editingBegan() {
        isEditing = true
        refreshAppearance()
    }

    @objc private func editingEnded() {
        isEditing = false
        refreshAppearance()
    }

    private func refreshAppearance() {
        guard let layer else { return }
        let dark = PasteTheme.isDark(effectiveAppearance)
        layer.cornerRadius = 12
        layer.cornerCurve = .continuous
        layer.borderWidth = isEditing ? 1.6 : 1
        layer.backgroundColor = (dark ? PasteTheme.nsColor(0xFFFFFF, alpha: 0.085) : PasteTheme.nsColor(0xFFFFFF, alpha: 0.88)).cgColor
        layer.borderColor = (isEditing
            ? PasteTheme.nsColor(0xFB5F31, alpha: 0.95)
            : (dark ? PasteTheme.nsColor(0xFFFFFF, alpha: 0.11) : PasteTheme.nsColor(0x111216, alpha: 0.09))).cgColor
        layer.shadowColor = NSColor.black.cgColor
        layer.shadowOpacity = isEditing ? (dark ? 0.28 : 0.10) : (dark ? 0.12 : 0.035)
        layer.shadowRadius = isEditing ? 13 : 6
        layer.shadowOffset = CGSize(width: 0, height: 3)
    }
}

// MARK: - Small AppKit drawing helpers

extension PasteTheme {
    static func drawPaperBackground(in bounds: NSRect, dark: Bool) {
        let top = dark ? nsColor(0x24242A) : nsColor(0xFFFDF8)
        let bottom = dark ? nsColor(0x16161B) : nsColor(0xF8F0E6)
        NSGradient(starting: top, ending: bottom)?.draw(in: bounds, angle: -90)
    }

    static func cardDividerColor(dark: Bool) -> NSColor {
        dark ? nsColor(0xFFFFFF, alpha: 0.10) : nsColor(0x111216, alpha: 0.08)
    }
}
