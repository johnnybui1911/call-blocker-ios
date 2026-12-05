import Foundation

/// Reads a block list file someone sent and works out what merging it would add.
/// The file is the backup format: a JSON array of `BlockRule`. Nothing in it is
/// trusted: every row is rebuilt from its digits and checked again.
public enum ListImport {
    /// More rows than this is not a list a person made by hand.
    public static let maximumRows = 5_000
    /// Larger files are refused before decoding.
    public static let maximumFileBytes = 2_000_000

    public enum ReadError: Error, Equatable {
        case tooLarge
        case notAList
        case tooManyRows(Int)
        case empty
    }

    public enum RowStatus: Equatable, Sendable {
        /// Can be merged. Selected by default.
        case new
        /// The list already blocks exactly these numbers.
        case alreadyInList
        /// An earlier row of the same file blocks exactly these numbers.
        case repeatedInFile
        /// The digits do not make a number or range the app can block.
        case invalid
    }

    public struct Row: Identifiable, Equatable, Sendable {
        /// Position in the file.
        public let id: Int
        /// Rebuilt entry with a fresh id. For an invalid row it is the row as read.
        public let rule: BlockRule
        public let status: RowStatus
        public let count: UInt64

        public var canMerge: Bool { status == .new }
    }

    public static func decode(_ data: Data) -> Result<[BlockRule], ReadError> {
        guard data.count <= maximumFileBytes else { return .failure(.tooLarge) }
        guard let rules = try? JSONDecoder().decode([BlockRule].self, from: data) else { return .failure(.notAList) }
        guard !rules.isEmpty else { return .failure(.empty) }
        guard rules.count <= maximumRows else { return .failure(.tooManyRows(rules.count)) }
        return .success(rules)
    }

    /// Classifies each incoming row against the current list.
    public static func plan(incoming: [BlockRule], existing: [BlockRule]) -> [Row] {
        var accepted: [BlockRule] = []
        var rows: [Row] = []
        rows.reserveCapacity(incoming.count)
        for (index, raw) in incoming.enumerated() {
            guard let rebuilt = rebuild(raw), case .success(let range) = ExpansionMath.range(for: rebuilt) else {
                rows.append(Row(id: index, rule: raw, status: .invalid, count: 0))
                continue
            }
            let status: RowStatus
            if existing.contains(where: { $0.blocksSameNumbers(as: rebuilt) }) {
                status = .alreadyInList
            } else if accepted.contains(where: { $0.blocksSameNumbers(as: rebuilt) }) {
                status = .repeatedInFile
            } else {
                status = .new
                accepted.append(rebuilt)
            }
            rows.append(Row(id: index, rule: rebuilt, status: status, count: range.count))
        }
        return rows
    }

    /// The list after adding the chosen rows. Rows that cannot be merged are ignored.
    /// New entries go first, in file order, the way a newly blocked number does.
    public static func merged(existing: [BlockRule], rows: [Row], selected: Set<Int>) -> [BlockRule] {
        let added = rows.filter { $0.canMerge && selected.contains($0.id) }.map(\.rule)
        return added + existing
    }

    /// Rebuilds a row from its digits only, so a bad `rawInput` or id in the file cannot
    /// leak into the list. Returns nil when the digits are not a Vietnamese number.
    static func rebuild(_ rule: BlockRule) -> BlockRule? {
        guard !rule.pattern.isEmpty,
              rule.pattern.allSatisfy({ $0.isASCII && $0.isNumber }),
              rule.pattern.hasPrefix(Limits.countryCode) else { return nil }
        let national = NumberDisplay.national(rule.pattern)
        let length = rule.kind == .prefix ? rule.targetLength : NumberInput.fullLength(forPattern: rule.pattern)
        let note = String(rule.note.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
        guard case .success(let made) = RuleFactory.make(kind: rule.kind, rawInput: national, targetLength: length,
                                                          enabled: rule.enabled, note: note, action: rule.action),
              made.pattern == rule.pattern else { return nil }
        return made
    }
}
