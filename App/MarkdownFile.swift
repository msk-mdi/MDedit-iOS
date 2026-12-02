import MarkdownKit
import UIKit
import UniformTypeIdentifiers

extension UTType {
    /// Markdown has no system-declared type; this is the one other apps use.
    static let markdown = UTType(importedAs: "net.daringfireball.markdown", conformingTo: .plainText)
}

/// A text file on disk, through `UIDocument` so Files, iCloud Drive and
/// other providers coordinate reading, saving and conflicts.
///
/// The text itself lives in the editor's storage once one is open; the
/// document reads it from there to save.
///
/// `UIDocument` calls back on the main queue, where all of this is used;
/// it is not marked as isolated there, hence the unchecked conformance.
final class MarkdownFile: UIDocument, @unchecked Sendable {
    /// The text as last read from disk.
    private(set) var text = ""
    /// How the file was stored, so saving writes it back the same way.
    private var format = FileFormat()
    /// The editor's text, read at each save.
    var currentText: (() -> String)?
    /// Called when the file changed on disk and the text was read again.
    var onReload: ((String) -> Void)?

    private var hasLoaded = false

    override func load(fromContents contents: Any, ofType typeName: String?) throws {
        guard let data = contents as? Data else { throw CocoaError(.fileReadCorruptFile) }
        guard data.count <= FileFormat.maxBytes else { throw CocoaError(.fileReadTooLarge) }
        let (text, format) = try FileFormat.decode(data)
        self.text = text
        self.format = format
        // Opening reads the file once; any read after that is a change
        // made elsewhere, which the editor takes in.
        if hasLoaded { onReload?(text) }
        hasLoaded = true
    }

    override func contents(forType typeName: String) throws -> Any {
        let text = currentText?() ?? text
        let data = try format.encode(text)
        self.text = text
        return data
    }

    /// Markdown for markdown and plain text; code, coloured as its
    /// language, for anything else.
    var syntax: DocumentSyntax {
        DocumentSyntax.forFile(named: fileURL.lastPathComponent)
    }

    var displayName: String {
        fileURL.deletingPathExtension().lastPathComponent
    }
}
