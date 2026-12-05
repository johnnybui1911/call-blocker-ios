import Foundation

/// An offer to block the whole range two blocked numbers share.
public struct RangeSuggestion: Equatable, Sendable {
    /// E.164 digits of the proposed prefix, no plus.
    public let pattern: String
    /// Full E.164 length the prefix expands to.
    public let targetLength: Int
    public let count: UInt64
    public let first: UInt64
    public let last: UInt64
    /// The single numbers already in the list that the range would cover.
    public let coveredRuleIDs: [UUID]

    /// The prefix the way the user would type it, `090123`.
    public var nationalPattern: String { NumberDisplay.national(pattern) }

    /// Shortest shared start that counts as "almost the same number", counted as typed.
    public static let minimumSharedDigits = Limits.minimumPrefixDigits
    /// Longest prefix ever proposed. Sharing more digits still proposes this one, so the
    /// range stays a real range (1,000 mobile or 10,000 landline numbers at most narrow).
    public static let maximumProposedDigits = 7

    /// Looks for an enabled, blocked single number of the same length that starts with
    /// the same 6 or 7 digits as `newRule`, and proposes the range they share.
    /// Warn-only entries never count: the offer is about numbers the user blocked.
    /// Returns nil when nothing matches, when an enabled entry already blocks the
    /// new number, when that range is already in the list, or when the range would
    /// push the list past the cap.
    public static func suggest(after newRule: BlockRule, in rules: [BlockRule]) -> RangeSuggestion? {
        guard newRule.kind == .fullNumber, newRule.enabled, newRule.action == .block,
              case .success(let newRange) = ExpansionMath.range(for: newRule) else { return nil }
        let others = rules.filter { $0.id != newRule.id }

        let alreadyCovered = others.contains { rule in
            guard rule.enabled, rule.action == .block, rule.kind == .prefix,
                  case .success(let range) = ExpansionMath.range(for: rule) else { return false }
            return range.lower <= newRange.lower && newRange.upper <= range.upper
        }
        if alreadyCovered { return nil }

        let length = newRule.pattern.count
        var bestShared = 0
        for rule in others where rule.enabled && rule.action == .block && rule.kind == .fullNumber
            && rule.pattern.count == length && rule.pattern != newRule.pattern {
            bestShared = max(bestShared, sharedPrefixLength(rule.pattern, newRule.pattern))
        }
        // Count digits the way they are typed: national, with the leading 0.
        let typedShared = bestShared - Limits.countryCode.count + 1
        guard bestShared > 0, typedShared >= minimumSharedDigits else { return nil }

        let typedProposed = min(typedShared, maximumProposedDigits)
        let pattern = String(newRule.pattern.prefix(typedProposed + Limits.countryCode.count - 1))
        guard case .success(let span) = ExpansionMath.prefixSpan(pattern: pattern, targetLength: length) else { return nil }

        let candidate = BlockRule(id: UUID(), kind: .prefix, rawInput: NumberDisplay.national(pattern),
                                  pattern: pattern, targetLength: length, enabled: true, note: "")
        if others.contains(where: { $0.blocksSameNumbers(as: candidate) }) { return nil }
        if BlocklistBuild.evaluate(rules: others + [newRule, candidate]).hardCapExceeded { return nil }

        let covered = (others + [newRule]).filter { rule in
            guard rule.kind == .fullNumber, rule.action == .block,
                  case .success(let range) = ExpansionMath.range(for: rule) else { return false }
            return span.first <= range.lower && range.upper <= span.last
        }.map(\.id)

        return RangeSuggestion(pattern: pattern, targetLength: length, count: span.count,
                               first: span.first, last: span.last, coveredRuleIDs: covered)
    }

    /// The entry to save when the user accepts: blocked, or only warned when the
    /// user is not sure about the whole range.
    public func makeRule(id: UUID = UUID(), action: RuleAction = .block, note: String = "") -> BlockRule {
        BlockRule(id: id, kind: .prefix, rawInput: nationalPattern, pattern: pattern,
                  targetLength: targetLength, enabled: true, note: note, action: action)
    }

    private static func sharedPrefixLength(_ lhs: String, _ rhs: String) -> Int {
        var count = 0
        for (a, b) in zip(lhs, rhs) {
            guard a == b else { break }
            count += 1
        }
        return count
    }
}
