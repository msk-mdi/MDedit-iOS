import Foundation
import MarkdownKit

extension Exporter {
    /// KaTeX and Mermaid, when the app bundle carries them
    /// (`Scripts/fetch-vendor.sh` before building). Several MB
    /// with the fonts inlined, so the app's own are read once.
    static func bundledScripts(in bundle: Bundle = .main) -> HTMLRenderer.ScriptAssets? {
        bundle == .main ? mainBundleScripts : readScripts(in: bundle)
    }

    private static let mainBundleScripts = readScripts(in: .main)

    private static func readScripts(in bundle: Bundle) -> HTMLRenderer.ScriptAssets? {
        guard let vendor = bundle.resourceURL?.appendingPathComponent("vendor", isDirectory: true) else { return nil }
        func read(_ path: String) -> String? {
            try? String(contentsOf: vendor.appendingPathComponent(path), encoding: .utf8)
        }
        guard var css = read("katex/katex.min.css"),
              let katex = read("katex/katex.min.js"),
              let autoRender = read("katex/contrib/auto-render.min.js"),
              let mermaid = read("mermaid/mermaid.min.js")
        else { return nil }
        // KaTeX's fonts, inlined so the stylesheet needs nothing beside it.
        let fonts = vendor.appendingPathComponent("katex/fonts", isDirectory: true)
        for file in (try? FileManager.default.contentsOfDirectory(at: fonts, includingPropertiesForKeys: nil)) ?? []
        where file.pathExtension == "woff2" {
            guard let data = try? Data(contentsOf: file) else { continue }
            css = css.replacingOccurrences(
                of: "url(fonts/\(file.lastPathComponent))",
                with: "url(data:font/woff2;base64,\(data.base64EncodedString()))"
            )
        }
        return HTMLRenderer.ScriptAssets(katexCSS: css, katexJS: katex, autoRenderJS: autoRender, mermaidJS: mermaid)
    }
}
