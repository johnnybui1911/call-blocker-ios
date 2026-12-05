import Foundation

public struct RuleEstimate: Equatable, Identifiable, Sendable {
    public let id: UUID
    public let count: UInt64
    public let enabled: Bool
    public let invalid: Bool
    public let action: RuleAction

    public init(id: UUID, count: UInt64, enabled: Bool, invalid: Bool, action: RuleAction = .block) {
        self.id = id
        self.count = count
        self.enabled = enabled
        self.invalid = invalid
        self.action = action
    }

    public var reachesSoftCap: Bool {
        count >= Limits.softCap
    }
}

/// A run of numbers that ring with one warn-only entry's label.
public struct WarnSegment: Equatable, Sendable {
    public let range: NumberRange
    public let ruleID: UUID
    /// The entry's note, cleaned for iOS. Nil when the note is empty; the app then
    /// uses its own neutral label.
    public let label: String?

    public init(range: NumberRange, ruleID: UUID, label: String?) {
        self.range = range
        self.ruleID = ruleID
        self.label = label
    }
}

public struct BlocklistBuild: Equatable, Sendable {
    public let estimates: [RuleEstimate]
    /// Sum of enabled entries (block and warn) before overlap is removed.
    public let enabledSum: UInt64
    /// Numbers that will actually be blocked, after merge and dedup.
    public let mergedCount: UInt64
    /// Blocked numbers, merged, strictly ascending.
    public let ranges: [NumberRange]
    /// Numbers that ring with a label. Disjoint from `ranges` and from each other,
    /// strictly ascending.
    public let warnSegments: [WarnSegment]
    /// Numbers covered by `warnSegments`.
    public let warnedCount: UInt64
    public let skippedRuleIDs: [UUID]

    /// Blocked plus warned numbers: everything the extension hands to iOS.
    public var totalCount: UInt64 {
        let (sum, overflow) = mergedCount.addingReportingOverflow(warnedCount)
        return overflow ? UInt64.max : sum
    }

    public var reachesSoftCap: Bool {
        totalCount >= Limits.softCap
    }

    /// The cap covers blocked and warned numbers together: both are entries the
    /// extension has to load within the same budget.
    public var hardCapExceeded: Bool {
        totalCount > Limits.hardCap
    }

    public static func evaluate(rules: [BlockRule]) -> BlocklistBuild {
        var estimates: [RuleEstimate] = []
        var blockRanges: [NumberRange] = []
        var warnCandidates: [WarnCandidate] = []
        var skipped: [UUID] = []
        estimates.reserveCapacity(rules.count)

        for (order, rule) in rules.enumerated() {
            switch ExpansionMath.range(for: rule) {
            case .failure:
                skipped.append(rule.id)
                estimates.append(RuleEstimate(id: rule.id, count: 0, enabled: rule.enabled, invalid: true, action: rule.action))
            case .success(let range):
                estimates.append(RuleEstimate(
                    id: rule.id,
                    count: range.count,
                    enabled: rule.enabled,
                    invalid: false,
                    action: rule.action
                ))
                guard rule.enabled else { continue }
                switch rule.action {
                case .block:
                    blockRanges.append(range)
                case .warn:
                    warnCandidates.append(WarnCandidate(range: range, ruleID: rule.id,
                                                        label: WarnLabel.clean(rule.note), order: order))
                }
            }
        }

        let merged = NumberRange.merge(blockRanges)
        let warnSegments = partitionWarnings(warnCandidates, excluding: merged)

        var overflow = false
        let mergedCount = sum(merged.map(\.count), overflow: &overflow)
        let warnedCount = sum(warnSegments.map(\.range.count), overflow: &overflow)
        let enabledSum = sum(
            estimates.filter { $0.enabled && !$0.invalid }.map(\.count),
            overflow: &overflow
        )

        return BlocklistBuild(
            estimates: estimates,
            enabledSum: enabledSum,
            mergedCount: overflow ? UInt64.max : mergedCount,
            ranges: merged,
            warnSegments: warnSegments,
            warnedCount: overflow ? UInt64.max : warnedCount,
            skippedRuleIDs: skipped
        )
    }

    /// What the extension writes to the warn list: every segment with the label iOS
    /// shows. Segments without a note get `fallbackLabel`.
    public func warnEntries(fallbackLabel: String) -> [WarnEntry] {
        let fallback = WarnLabel.clean(fallbackLabel) ?? "AntiCall"
        return warnSegments.map { WarnEntry(range: $0.range, label: $0.label ?? fallback) }
    }

    struct WarnCandidate {
        let range: NumberRange
        let ruleID: UUID
        let label: String?
        let order: Int
    }

    /// Gives every warned number exactly one owner.
    ///
    /// Blocking wins over warning, so blocked numbers are removed first. Where two
    /// warn-only entries overlap, the narrower entry wins (its label is the more
    /// specific one), then the one higher in the list.
    static func partitionWarnings(_ candidates: [WarnCandidate], excluding blocked: [NumberRange]) -> [WarnSegment] {
        let ordered = candidates.sorted { lhs, rhs in
            if lhs.range.count != rhs.range.count { return lhs.range.count < rhs.range.count }
            return lhs.order < rhs.order
        }
        var taken = blocked
        var segments: [WarnSegment] = []
        for candidate in ordered {
            let pieces = NumberRange.subtract(taken, from: candidate.range)
            guard !pieces.isEmpty else { continue }
            segments.append(contentsOf: pieces.map { WarnSegment(range: $0, ruleID: candidate.ruleID, label: candidate.label) })
            taken = NumberRange.merge(taken + pieces)
        }
        return segments.sorted { $0.range.lower < $1.range.lower }
    }

    private static func sum(_ values: [UInt64], overflow: inout Bool) -> UInt64 {
        var total: UInt64 = 0
        for value in values {
            let (next, didOverflow) = total.addingReportingOverflow(value)
            if didOverflow {
                overflow = true
                return UInt64.max
            }
            total = next
        }
        return total
    }

    public func forEach(_ body: (UInt64) throws -> Void) rethrows {
        for range in ranges {
            var value = range.lower
            while true {
                try body(value)
                if value == range.upper { break }
                value += 1
            }
        }
    }
}
