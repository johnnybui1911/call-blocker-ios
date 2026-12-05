import Foundation

/// One run of numbers and the label iOS shows when any of them calls.
public struct WarnEntry: Equatable, Sendable {
    public let range: NumberRange
    public let label: String

    public init(range: NumberRange, label: String) {
        self.range = range
        self.label = label
    }
}

public enum WarnLabel {
    /// iOS truncates long caller labels anyway; this keeps the file small and the label readable.
    public static let maximumLength = 60

    /// A label on one line, trimmed, at most `maximumLength` characters.
    /// Returns nil when nothing readable is left.
    public static func clean(_ text: String) -> String? {
        let oneLine = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        guard !oneLine.isEmpty else { return nil }
        if oneLine.count <= maximumLength { return oneLine }
        return String(oneLine.prefix(maximumLength - 1)).trimmingCharacters(in: .whitespaces) + "…"
    }
}

/// Warn-only list for the Call Directory extension, stored as ranges so the file
/// stays small however many numbers an entry covers. Little-endian:
///
/// ```
/// 0  magic         4 bytes  "CWRN"
/// 4  version       UInt16   1
/// 6  reserved      UInt16   0
/// 8  labelCount    UInt32
/// 12 segmentCount  UInt32
/// 16 labels        (UInt16 byteLength, UTF-8 bytes) × labelCount
///    segments      (Int64 lower, Int64 upper, UInt32 labelIndex) × segmentCount,
///                  strictly ascending and disjoint
/// ```
///
/// A missing file means no warnings. `blocklist.bin` does not change.
public enum WarnlistFile {
    public static let fileName = "warnlist.bin"
    public static let magic = Data("CWRN".utf8)
    public static let version: UInt16 = 1
    static let headerLength = 16
    static let segmentLength = 20

    public static func write(_ entries: [WarnEntry], to url: URL) throws {
        let sorted = entries.sorted { $0.range.lower < $1.range.lower }
        var labels: [String] = []
        var labelIndex: [String: UInt32] = [:]
        var segments = Data()
        var previousUpper: UInt64?
        for entry in sorted {
            if let previousUpper, entry.range.lower <= previousUpper {
                throw BlocklistFileError.notStrictlyAscending
            }
            guard entry.range.upper <= UInt64(Int64.max) else {
                throw BlocklistFileError.unreadableNumber
            }
            previousUpper = entry.range.upper
            let label = WarnLabel.clean(entry.label) ?? ""
            let index: UInt32
            if let known = labelIndex[label] {
                index = known
            } else {
                index = UInt32(labels.count)
                labels.append(label)
                labelIndex[label] = index
            }
            appendLE(Int64(entry.range.lower), to: &segments)
            appendLE(Int64(entry.range.upper), to: &segments)
            appendLE(index, to: &segments)
        }

        var data = Data()
        data.append(magic)
        appendLE(version, to: &data)
        appendLE(UInt16(0), to: &data)
        appendLE(UInt32(labels.count), to: &data)
        appendLE(UInt32(sorted.count), to: &data)
        for label in labels {
            let bytes = Data(label.utf8)
            appendLE(UInt16(bytes.count), to: &data)
            data.append(bytes)
        }
        data.append(segments)

        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }

    /// Reads the whole file. It holds ranges, not numbers, so it is small.
    public static func read(at url: URL) throws -> [WarnEntry] {
        let data = try Data(contentsOf: url)
        guard data.count >= headerLength else { throw BlocklistFileError.truncated }
        guard data.prefix(4) == magic else { throw BlocklistFileError.badMagic }
        let fileVersion: UInt16 = readLE(data, offset: 4)
        guard fileVersion == version else { throw BlocklistFileError.unsupportedVersion }
        let labelCount = Int(readLE(data, offset: 8) as UInt32)
        let segmentCount = Int(readLE(data, offset: 12) as UInt32)

        var offset = headerLength
        var labels: [String] = []
        for _ in 0..<labelCount {
            guard offset + 2 <= data.count else { throw BlocklistFileError.truncated }
            let length = Int(readLE(data, offset: offset) as UInt16)
            offset += 2
            guard offset + length <= data.count else { throw BlocklistFileError.truncated }
            let start = data.startIndex + offset
            guard let label = String(data: data[start..<(start + length)], encoding: .utf8) else {
                throw BlocklistFileError.unreadableNumber
            }
            labels.append(label)
            offset += length
        }

        let (expected, overflow) = segmentCount.multipliedReportingOverflow(by: segmentLength)
        guard !overflow, data.count - offset == expected else { throw BlocklistFileError.truncated }
        var entries: [WarnEntry] = []
        entries.reserveCapacity(segmentCount)
        var previousUpper: Int64?
        for _ in 0..<segmentCount {
            let lower: Int64 = readLE(data, offset: offset)
            let upper: Int64 = readLE(data, offset: offset + 8)
            let index = Int(readLE(data, offset: offset + 16) as UInt32)
            offset += segmentLength
            guard lower >= 0, lower <= upper, index < labels.count else {
                throw BlocklistFileError.unreadableNumber
            }
            if let previousUpper, lower <= previousUpper {
                throw BlocklistFileError.notStrictlyAscending
            }
            previousUpper = upper
            entries.append(WarnEntry(range: NumberRange(lower: UInt64(lower), upper: UInt64(upper)), label: labels[index]))
        }
        return entries
    }

    /// Every warned number in ascending order with its label, ready for
    /// `addIdentificationEntry(withNextSequentialPhoneNumber:label:)`.
    public static func forEachNumber(at url: URL, _ body: (Int64, String) throws -> Void) throws {
        for entry in try read(at: url) {
            var value = entry.range.lower
            while true {
                try body(Int64(value), entry.label)
                if value == entry.range.upper { break }
                value += 1
            }
        }
    }
}
