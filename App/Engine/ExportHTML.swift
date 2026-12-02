import CoreGraphics
import Foundation
import MarkdownKit

/// The choices export offers, remembered from one export to the next.
struct ExportOptions: Codable, Equatable {
    /// Writes the theme's stylesheet into exported HTML.
    var includeStylesheet = true
    /// A theme name, or nil for the editor's.
    var themeName: String?
    /// Local images go into the HTML as `data:` URIs.
    var embedImages = false
    /// A table of contents ahead of the content.
    var tableOfContents = false
    /// KaTeX and Mermaid go into the page, when the app carries them.
    var offlineScripts = true
    var paper: Paper = Locale.current.measurementSystem == .us ? .letter : .a4
    var margins: Margins = .normal
    /// The title at the top of each page and its number at the bottom.
    var headerAndFooter = true

    enum Paper: String, Codable, CaseIterable {
        case letter, legal, a4, a5

        var title: String {
            switch self {
            case .letter: String(localized: "US Letter")
            case .legal: String(localized: "US Legal")
            case .a4: "A4"
            case .a5: "A5"
            }
        }

        /// In points.
        var size: CGSize {
            switch self {
            case .letter: CGSize(width: 612, height: 792)
            case .legal: CGSize(width: 612, height: 1008)
            case .a4: CGSize(width: 595, height: 842)
            case .a5: CGSize(width: 420, height: 595)
            }
        }
    }

    enum Margins: String, Codable, CaseIterable {
        case narrow, normal, wide

        var title: String {
            switch self {
            case .narrow: String(localized: "Narrow")
            case .normal: String(localized: "Normal")
            case .wide: String(localized: "Wide")
            }
        }

        var points: CGFloat {
            switch self {
            case .narrow: 36
            case .normal: 54
            case .wide: 90
            }
        }
    }

    private static let key = "exportOptions"

    static func load(from defaults: UserDefaults = .standard) -> ExportOptions {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(ExportOptions.self, from: $0) } ?? ExportOptions()
    }

    func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }
}

/// The HTML side of exporting, which the iOS app shares: a theme's
/// stylesheet and a rendered page.
extension Exporter {
    // MARK: - Stylesheet

    /// A theme's light and dark variants as export uses them: the theme's
    /// colours with the chosen code palette, at the unzoomed font size.
    static func variants(themeName: String?, settings: Settings = Settings()) -> (light: Theme, dark: Theme) {
        (
            Theme.current(for: Theme.lightAppearance, settings: settings, themeName: themeName),
            Theme.current(for: Theme.darkAppearance, settings: settings, themeName: themeName)
        )
    }

    private static func variables(_ theme: Theme) -> String {
        var lines = [
            "--canvas: \(theme.canvas.cssValue);",
            "--text: \(theme.text.cssValue);",
            "--heading: \(theme.heading.cssValue);",
            "--marker: \(theme.marker.cssValue);",
            "--secondary: \(theme.secondaryText.cssValue);",
            "--link: \(theme.link.cssValue);",
            "--code-text: \(theme.codeText.cssValue);",
            "--code-background: \(theme.codeBackground.cssValue);",
            "--quote-bar: \(theme.quoteBar.cssValue);",
            "--quote-text: \(theme.quoteText.cssValue);",
            "--rule: \(theme.rule.cssValue);",
            "--accent: \(theme.accent.cssValue);",
            "--highlight: \(theme.highlight.cssValue);",
        ]
        for kind in SyntaxPalette.kinds {
            lines.append("--tok-\(ThemeFile.tokenProperty(kind)): \(theme.syntax.color(for: kind).cssValue);")
        }
        return lines.map { "  " + $0 }.joined(separator: "\n")
    }

    private static func fontStack(_ name: String?, fallback: String) -> String {
        guard let name else { return fallback }
        return "\"\(name.replacingOccurrences(of: "\"", with: ""))\", \(fallback)"
    }

    /// A stylesheet matching the editor's look in a theme, so an export reads
    /// like the document you were just editing. Dark mode follows the reader's
    /// system unless `includeDark` is off, as for formats with one appearance.
    static func stylesheet(themeName: String? = nil, settings: Settings = Settings(), includeDark: Bool = true) -> String {
        let (light, dark) = variants(themeName: themeName, settings: settings)
        let body = fontStack(settings.fontName, fallback: "-apple-system, BlinkMacSystemFont, \"Segoe UI\", sans-serif")
        let mono = fontStack(settings.monoFontName, fallback: "ui-monospace, SFMono-Regular, Menlo, monospace")
        // The editor's multiple is of the font's natural height, about 1.2em.
        let lineHeight = String(format: "%.2f", settings.lineHeight * 1.19)
        let darkBlock = includeDark ? """
        @media (prefers-color-scheme: dark) {
        :root {
        \(variables(dark))
        }
        }

        """ : ""
        let tokens = SyntaxPalette.kinds.map { kind in
            let name = ThemeFile.tokenProperty(kind)
            return ".tok-\(name) { color: var(--tok-\(name)); }"
        }.joined(separator: "\n")
        return """
        :root {
          color-scheme: \(includeDark ? "light dark" : "light");
        \(variables(light))
        }
        \(darkBlock)body {
          max-width: 46rem;
          margin: 3rem auto;
          padding: 0 1.25rem;
          font: \(Int(settings.fontSize))px/\(lineHeight) \(body);
          color: var(--text);
          background: var(--canvas);
        }
        h1, h2, h3, h4, h5, h6 { color: var(--heading); line-height: 1.25; margin: 1.6em 0 0.6em; }
        h1 { font-size: 1.9em; }
        h2 { font-size: 1.55em; }
        h3 { font-size: 1.3em; }
        h4 { font-size: 1.15em; }
        p { margin: 0.8em 0; }
        a { color: var(--link); }
        code {
          font: 0.9em \(mono);
          color: var(--code-text);
          background: var(--code-background);
          padding: 0.15em 0.35em;
          border-radius: 4px;
        }
        pre {
          background: var(--code-background);
          padding: 0.9rem 1rem;
          border-radius: 8px;
          overflow-x: auto;
        }
        pre code { background: none; padding: 0; }
        blockquote {
          margin: 1em 0;
          padding: 0.1em 1rem;
          border-left: 3px solid var(--quote-bar);
          color: var(--quote-text);
        }
        table { border-collapse: collapse; margin: 1em 0; }
        th, td { border: 1px solid var(--rule); padding: 0.4em 0.7em; }
        th { background: var(--code-background); }
        hr { border: none; border-top: 1px solid var(--rule); margin: 2em 0; }
        img { max-width: 100%; }
        mark { background: var(--highlight); color: inherit; padding: 0 0.1em; border-radius: 2px; }
        .heading-number { color: var(--marker); font-weight: normal; margin-right: 0.2em; }
        nav.toc { margin: 1.5em 0 2em; padding: 0.6em 1.2em; border-left: 3px solid var(--rule); }
        nav.toc ul { list-style: none; padding-left: 1.2em; margin: 0.2em 0; }
        nav.toc > ul { padding-left: 0; }
        nav.toc a { text-decoration: none; }
        .footnote-ref { font-size: 0.75em; line-height: 0; }
        dt { font-weight: 600; }
        dd { margin: 0 0 0.4em 1.5em; }
        .footnote-ref a, .footnote-backref { text-decoration: none; }
        .footnotes {
          margin-top: 3em;
          padding-top: 1em;
          border-top: 1px solid var(--rule);
          font-size: 0.9em;
        }
        .tok-comment { font-style: italic; }
        \(tokens)
        @media print {
          body { max-width: none; margin: 0; background: none; }
          pre, blockquote, table, img { break-inside: avoid; }
          h1, h2, h3, h4, h5, h6 { break-after: avoid; }
        }
        """
    }

    // MARK: - Rendering

    static func renderer(baseURL: URL?, options: ExportOptions, settings: Settings = Settings()) -> HTMLRenderer {
        var renderer = HTMLRenderer(baseURL: baseURL, extensions: settings.extensions)
        renderer.numberHeadings = settings.numberHeadings
        renderer.embedImages = options.embedImages
        renderer.scripts = options.offlineScripts ? bundledScripts() : nil
        return renderer
    }

    /// The markdown with `[TOC]` placed after any front matter, when asked for.
    nonisolated static func withTableOfContents(_ markdown: String, extensions: SyntaxExtensions = .all) -> String {
        let structure = BlockStructure(text: markdown as NSString, extensions: extensions)
        var line = 0
        while line < structure.lineCount,
              [.frontMatter, .frontMatterDelimiter].contains(structure.lines[line].kind) {
            line += 1
        }
        let insertion = line < structure.lineCount ? structure.index.range(ofLine: line).location : (markdown as NSString).length
        let text = markdown as NSString
        let separator = insertion > 0 && !text.substring(to: insertion).hasSuffix("\n") ? "\n" : ""
        return text.substring(to: insertion) + separator + "[TOC]\n\n" + text.substring(from: insertion)
    }

    /// A whole page, for Export as HTML.
    static func html(markdown: String, title: String, baseURL: URL?, options: ExportOptions, settings: Settings = Settings()) -> String {
        page(markdown: markdown, title: title, baseURL: baseURL, options: options, settings: settings)()
    }

    /// A whole page's rendering, with what it needs of the settings and
    /// theme read here, on the main thread, to be run on any.
    static func page(markdown: String, title: String, baseURL: URL?, options: ExportOptions, settings: Settings = Settings()) -> @Sendable () -> String {
        let extensions = settings.extensions
        let css = options.includeStylesheet ? stylesheet(themeName: options.themeName, settings: settings) : ""
        let renderer = renderer(baseURL: baseURL, options: options, settings: settings)
        return {
            let source = options.tableOfContents ? withTableOfContents(markdown, extensions: extensions) : markdown
            return renderer.renderDocument(markdown: source, title: title, css: css)
        }
    }

    /// The rendered body only, for pasting into mail or a CMS.
    static func htmlFragment(markdown: String, baseURL: URL?) -> String {
        let settings = Settings()
        var renderer = HTMLRenderer(baseURL: baseURL, extensions: settings.extensions)
        renderer.numberHeadings = settings.numberHeadings
        return renderer.render(markdown: markdown)
    }
}
