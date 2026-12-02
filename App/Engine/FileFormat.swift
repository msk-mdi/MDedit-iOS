import Foundation

/// How a file's text was stored on disk, so saving writes it back the same way.
struct FileFormat: Equatable {
    var encoding: String.Encoding = .utf8
    var hasByteOrderMark = false
    /// The editor always works in `\n`; this is what a save turns it back into.
    var lineEnding = "\n"

    private static let utf8BOM: [UInt8] = [0xEF, 0xBB, 0xBF]
    private static let unicodeEncodings: Set<String.Encoding> = [
        .utf16, .utf16BigEndian, .utf16LittleEndian, .utf32, .utf32BigEndian, .utf32LittleEndian,
    ]

    /// Decodes file contents into editor text (always `\n` line endings).
    static func decode(_ data: Data) throws -> (text: String, format: FileFormat) {
        var format = FileFormat()
        var raw: String
        if data.starts(with: utf8BOM), let utf8 = String(data: data.dropFirst(utf8BOM.count), encoding: .utf8) {
            raw = utf8
            format.hasByteOrderMark = true
        } else if let utf8 = String(data: data, encoding: .utf8) {
            raw = utf8
        } else {
            // Only an encoding that reads every byte: a lossy guess shows
            // stand-ins for what it could not read, and the next save writes
            // them over the original bytes for good.
            var probed: NSString?
            var lossy: ObjCBool = false
            let detected = NSString.stringEncoding(
                for: data, encodingOptions: [.allowLossyKey: false], convertedString: &probed, usedLossyConversion: &lossy
            )
            guard let probed, detected != 0, !lossy.boolValue else {
                throw CocoaError(.fileReadInapplicableStringEncoding)
            }
            format.encoding = String.Encoding(rawValue: detected)
            // Zero bytes belong to UTF-16 and UTF-32, not to text in a
            // single-byte encoding: this is a binary file, such as a binary
            // property list or a signed configuration profile, and editing
            // its bytes as text would ruin it.
            if data.contains(0), !unicodeEncodings.contains(format.encoding) {
                throw CocoaError(.fileReadCorruptFile)
            }
            raw = probed as String
        }
        if raw.contains("\r\n") {
            format.lineEnding = "\r\n"
            raw = raw.replacingOccurrences(of: "\r\n", with: "\n")
        } else if raw.contains("\r") {
            // Classic Mac line endings: the parser and the text view would
            // otherwise disagree about where lines break.
            format.lineEnding = "\r"
        }
        // Any lone `\r` left, in a file that mixes endings, breaks a line too.
        if raw.contains("\r") { raw = raw.replacingOccurrences(of: "\r", with: "\n") }
        return (raw, format)
    }

    /// Reads and decodes a file away from the main thread: a file still
    /// downloading from iCloud, or on a slow or remote volume, would
    /// otherwise stall the whole app until it arrived.
    ///
    /// The stamp is the file's as it was before its bytes were read: a write
    /// landing during the read, or between it and the text reaching a
    /// document, then shows as a change still unseen, never as one already
    /// taken in. Stamped afterwards, the document held the old text under
    /// the new file's stamp, and saving replaced the newer file unasked.
    static func read(
        _ url: URL,
        using load: @escaping @Sendable (URL) throws -> Data = { try Data(contentsOf: $0) }
    ) async throws -> Contents {
        try await Task.detached(priority: .userInitiated) {
            try checkReadable(url)
            let stamp = FileStamp(of: url.resolvingSymlinksInPath())
            let (text, format) = try decode(load(url))
            return (text, format, stamp)
        }.value
    }

    /// A file's text, how it was stored, and what the file looked like
    /// just before it was read.
    typealias Contents = (text: String, format: FileFormat, stamp: FileStamp?)

    /// Past this, a file is not opened: read whole, copied as it is decoded
    /// and styled on the main thread, a log of hundreds of megabytes hung the
    /// app for minutes or ran it out of memory. 4.5 MB takes seconds.
    static let maxBytes = 32 * 1024 * 1024

    /// Refuses what reading would hang on or drown in: a named pipe blocks
    /// until something writes to it, and a huge file is read whole.
    static func checkReadable(_ url: URL) throws {
        // A symlink's own values say it is a link; what it points to counts.
        guard let values = try? url.resolvingSymlinksInPath().resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]) else { return }
        if values.isRegularFile == false { throw CocoaError(.fileReadUnknown, userInfo: [NSFilePathErrorKey: url.path]) }
        if let size = values.fileSize, size > maxBytes { throw CocoaError(.fileReadTooLarge, userInfo: [NSFilePathErrorKey: url.path]) }
    }

    /// Encodes editor text the way it was read. Throws rather than silently
    /// changing encoding when the text no longer fits the original one.
    func encode(_ text: String) throws -> Data {
        let contents = lineEnding == "\n" ? text : text.replacingOccurrences(of: "\n", with: lineEnding)
        guard let body = contents.data(using: encoding) else {
            throw CocoaError(.fileWriteInapplicableStringEncoding)
        }
        return hasByteOrderMark && encoding == .utf8 ? Data(Self.utf8BOM) + body : body
    }
}

/// What a file's modification date and size were, to tell whether anyone
/// has written to it since.
struct FileStamp: Equatable {
    var modified: Date
    var size: Int

    init?(of url: URL) {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let modified = attributes[.modificationDate] as? Date,
              let size = (attributes[.size] as? NSNumber)?.intValue
        else { return nil }
        self.modified = modified
        self.size = size
    }
}
