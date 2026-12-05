import Foundation

/// Answers "is this number blocked?" against the list, and filters the list by what was typed.
public enum RuleLookup {
    public enum Verdict: Equatable, Sendable {
        /// Nothing typed, or not enough to say anything.
        case none
        /// Not a Vietnamese number.
        case invalid
        /// A complete number that enabled entries block.
        case blocked(by: [BlockRule])
        /// A complete number that only enabled warn-only entries cover: it rings with a label.
        case warned(by: [BlockRule])
        /// Only paused entries cover it, so calls still ring.
        case paused(by: [BlockRule])
        /// A complete number nothing covers.
        case notBlocked(pattern: String)
        /// A partial number whose whole range enabled entries block.
        case rangeBlocked(by: [BlockRule])
        /// A partial number whose whole range only enabled warn-only entries cover.
        case rangeWarned(by: [BlockRule])
    }

    public static func verdict(for query: String, in rules: [BlockRule]) -> Verdict {
        guard query.contains(where: { $0.isNumber }) else { return .none }
        guard case .success(let pattern) = PhoneNormalizer.normalize(query) else { return .invalid }
        let full = NumberInput.fullLength(forPattern: pattern)
        if pattern.count > full { return .invalid }
        if pattern.count == full {
            guard let value = UInt64(pattern) else { return .invalid }
            let covering = rules.filter { covers($0, value: value, length: pattern.count) }
            // Blocking wins over warning, the same way the list is built.
            let enabled = covering.filter(\.enabled)
            let blocking = enabled.filter { $0.action == .block }
            if !blocking.isEmpty { return .blocked(by: blocking) }
            if !enabled.isEmpty { return .warned(by: enabled) }
            if !covering.isEmpty { return .paused(by: covering) }
            return .notBlocked(pattern: pattern)
        }
        // A partial number: say so only when an enabled range holds every number it starts.
        let enclosing = rules.filter { rule in
            rule.enabled && rule.kind == .prefix && rule.targetLength == full && pattern.hasPrefix(rule.pattern)
        }
        let blocking = enclosing.filter { $0.action == .block }
        if !blocking.isEmpty { return .rangeBlocked(by: blocking) }
        return enclosing.isEmpty ? .none : .rangeWarned(by: enclosing)
    }

    /// Entries worth showing for what was typed: digits that appear in the number,
    /// entries whose range covers the typed start, or words in the note.
    public static func filter(_ rules: [BlockRule], query: String) -> [BlockRule] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return rules }
        let candidates = digitForms(trimmed)
        return rules.filter { rule in
            let national = NumberDisplay.national(rule.pattern)
            for digits in candidates {
                if national.contains(digits) { return true }
                if rule.kind == .prefix, digits.hasPrefix(national) { return true }
            }
            return rule.note.range(of: trimmed, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }

    static func covers(_ rule: BlockRule, value: UInt64, length: Int) -> Bool {
        guard rule.targetLength == length || rule.kind == .fullNumber,
              case .success(let range) = ExpansionMath.range(for: rule) else { return false }
        return range.lower <= value && value <= range.upper
    }

    /// The typed digits as written, plus their national form when they start with
    /// a country code (`+84 90…`, `84 90…` and `0084 90…` also give `090…`).
    /// Empty when the query is not made of phone characters.
    static func digitForms(_ query: String) -> [String] {
        let allowed = Set("0123456789+ -().")
        guard query.allSatisfy({ allowed.contains($0) }) else { return [] }
        let digits = query.filter(\.isNumber)
        guard !digits.isEmpty else { return [] }
        var forms = [digits]
        for start in ["00" + Limits.countryCode, Limits.countryCode] where digits.hasPrefix(start) {
            forms.append("0" + digits.dropFirst(start.count))
            break
        }
        return forms
    }
}
