import XCTest
@testable import BlockerCore

final class WarnOnlyTests: XCTestCase {
    private func make(_ raw: String, action: RuleAction, enabled: Bool = true, note: String = "") throws -> BlockRule {
        let reading = NumberInput.interpret(raw)
        return try RuleFactory.make(kind: reading.kind, rawInput: raw, targetLength: reading.targetLength,
                                    enabled: enabled, note: note, action: action).get()
    }

    private func temporaryURL(_ name: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("\(name)-\(UUID().uuidString).bin")
    }

    // `0283999` is 84 283 999 + 4 digits at length 12: 10,000 numbers.
    private let wideLower: UInt64 = 842_839_990_000
    private let wideUpper: UInt64 = 842_839_999_999

    // MARK: Saved lists

    func testListSavedBeforeWarnOnlyLoadsAsBlock() throws {
        let legacy = """
        [{"enabled":true,"id":"6A2F41D2-3C1B-4D7A-9C1E-0F7E8B2B5A10","kind":"prefix","note":"quảng cáo",
          "pattern":"8428888","rawInput":"028888","targetLength":12}]
        """
        let rules = try JSONDecoder().decode([BlockRule].self, from: Data(legacy.utf8))
        XCTAssertEqual(rules.count, 1)
        XCTAssertEqual(rules[0].action, .block)
        XCTAssertEqual(rules[0].note, "quảng cáo")
    }

    func testWarnActionSurvivesArchiveRoundTrip() throws {
        let rule = try make("0283999", action: .warn, note: "Tổng đài")
        let url = temporaryURL("rules")
        defer { try? FileManager.default.removeItem(at: url) }
        try RuleArchive.save([rule], to: url)
        let loaded = try RuleArchive.loadIfPresent(from: url)
        XCTAssertEqual(loaded, [rule])
        XCTAssertEqual(loaded.first?.action, .warn)
    }

    func testFactoryDefaultsToBlock() throws {
        let reading = NumberInput.interpret("0901234567")
        let rule = try RuleFactory.make(kind: reading.kind, rawInput: "0901234567", targetLength: reading.targetLength,
                                        enabled: true, note: "").get()
        XCTAssertEqual(rule.action, .block)
    }

    // MARK: Build

    func testWarnEntryRingsAndIsNotBlocked() throws {
        let warn = try make("0283999", action: .warn, note: "Tổng đài")
        let build = BlocklistBuild.evaluate(rules: [warn])
        XCTAssertEqual(build.mergedCount, 0)
        XCTAssertTrue(build.ranges.isEmpty)
        XCTAssertEqual(build.warnedCount, 10_000)
        XCTAssertEqual(build.warnSegments, [
            WarnSegment(range: NumberRange(lower: wideLower, upper: wideUpper), ruleID: warn.id, label: "Tổng đài"),
        ])
        XCTAssertEqual(build.totalCount, 10_000)
        XCTAssertEqual(build.enabledSum, 10_000)
        XCTAssertEqual(build.estimates.first?.action, .warn)
    }

    func testDisabledWarnEntryIsIgnored() throws {
        let warn = try make("0283999", action: .warn, enabled: false)
        let build = BlocklistBuild.evaluate(rules: [warn])
        XCTAssertEqual(build.warnedCount, 0)
        XCTAssertTrue(build.warnSegments.isEmpty)
    }

    func testBlockingWinsOverWarning() throws {
        // Warn the whole 028 399 9… range, block one number inside it.
        let warn = try make("0283999", action: .warn, note: "Tổng đài")
        let block = try make("02839991234", action: .block)
        let build = BlocklistBuild.evaluate(rules: [warn, block])
        XCTAssertEqual(build.mergedCount, 1)
        XCTAssertEqual(build.ranges, [NumberRange(lower: 842_839_991_234, upper: 842_839_991_234)])
        XCTAssertEqual(build.warnedCount, 9_999)
        XCTAssertEqual(build.warnSegments.map(\.range), [
            NumberRange(lower: wideLower, upper: 842_839_991_233),
            NumberRange(lower: 842_839_991_235, upper: wideUpper),
        ])
        XCTAssertEqual(build.totalCount, 10_000)
    }

    func testWarnInsideBlockedRangeAddsNothing() throws {
        let block = try make("0283999", action: .block)
        let warn = try make("02839991234", action: .warn, note: "x")
        let build = BlocklistBuild.evaluate(rules: [warn, block])
        XCTAssertEqual(build.mergedCount, 10_000)
        XCTAssertEqual(build.warnedCount, 0)
        XCTAssertTrue(build.warnSegments.isEmpty)
    }

    func testNarrowerWarnEntryOwnsItsNumbers() throws {
        let wide = try make("0283999", action: .warn, note: "Dải rộng")
        let narrow = try make("02839991234", action: .warn, note: "Số cụ thể")
        // Wide first in the list: the more specific label still wins.
        let build = BlocklistBuild.evaluate(rules: [wide, narrow])
        XCTAssertEqual(build.warnedCount, 10_000)
        XCTAssertEqual(build.warnSegments.map(\.ruleID), [wide.id, narrow.id, wide.id])
        XCTAssertEqual(build.warnSegments[1].range, NumberRange(lower: 842_839_991_234, upper: 842_839_991_234))
        XCTAssertEqual(build.warnSegments.map(\.label), ["Dải rộng", "Số cụ thể", "Dải rộng"])
    }

    func testEqualWarnRangesGoToTheEntryHigherInTheList() throws {
        let first = try make("0283999", action: .warn, note: "A")
        let second = try make("0283999", action: .warn, note: "B")
        let build = BlocklistBuild.evaluate(rules: [first, second])
        XCTAssertEqual(build.warnSegments.map(\.ruleID), [first.id])
        XCTAssertEqual(build.warnedCount, 10_000)
    }

    func testHardCapCountsBlockedAndWarnedTogether() throws {
        // Each 6-digit landline prefix at length 12 covers 100,000 numbers.
        var rules: [BlockRule] = []
        for index in 10...20 {
            rules.append(try make("0283\(index)", action: .block))
        }
        for index in 10...19 {
            rules.append(try make("0243\(index)", action: .warn, note: "x"))
        }
        // 11 + 10 = 21 × 100,000 = 2,100,000 > hard cap; neither half alone exceeds it.
        let build = BlocklistBuild.evaluate(rules: rules)
        XCTAssertEqual(build.mergedCount, 1_100_000)
        XCTAssertEqual(build.warnedCount, 1_000_000)
        XCTAssertEqual(build.totalCount, 2_100_000)
        XCTAssertTrue(build.hardCapExceeded)
        XCTAssertTrue(build.reachesSoftCap)
    }

    func testWarnAndBlockOfSameNumbersAreDuplicates() throws {
        let warn = try make("0283999", action: .warn)
        let block = try make("+84 283999", action: .block)
        XCTAssertEqual([warn].firstDuplicate(of: block)?.id, warn.id)
    }

    // MARK: Labels

    func testLabelCleaning() {
        XCTAssertNil(WarnLabel.clean("  \n "))
        XCTAssertEqual(WarnLabel.clean(" Tổng đài\n quảng cáo "), "Tổng đài quảng cáo")
        let long = String(repeating: "a", count: 100)
        let cleaned = WarnLabel.clean(long)
        XCTAssertEqual(cleaned?.count, WarnLabel.maximumLength)
        XCTAssertEqual(cleaned?.last, "…")
    }

    func testEmptyNoteUsesFallbackLabel() throws {
        let named = try make("0283999", action: .warn, note: "Tổng đài")
        let unnamed = try make("0247300", action: .warn, note: "   ")
        let build = BlocklistBuild.evaluate(rules: [named, unnamed])
        let entries = build.warnEntries(fallbackLabel: "Cảnh báo (AntiCall)")
        XCTAssertEqual(entries.map(\.label), ["Cảnh báo (AntiCall)", "Tổng đài"])
        XCTAssertFalse(entries.contains { $0.label.isEmpty })
    }

    // MARK: Range subtraction

    func testSubtract() {
        let range = NumberRange(lower: 10, upper: 20)
        XCTAssertEqual(NumberRange.subtract([], from: range), [range])
        XCTAssertEqual(NumberRange.subtract([NumberRange(lower: 0, upper: 30)], from: range), [])
        XCTAssertEqual(NumberRange.subtract([NumberRange(lower: 12, upper: 13), NumberRange(lower: 18, upper: 25)], from: range),
                       [NumberRange(lower: 10, upper: 11), NumberRange(lower: 14, upper: 17)])
        XCTAssertEqual(NumberRange.subtract([NumberRange(lower: 0, upper: 9), NumberRange(lower: 21, upper: 22)], from: range),
                       [range])
        XCTAssertEqual(NumberRange.subtract([NumberRange(lower: 10, upper: 10), NumberRange(lower: 20, upper: 20)], from: range),
                       [NumberRange(lower: 11, upper: 19)])
        XCTAssertEqual(NumberRange.subtract([NumberRange(lower: 0, upper: 10)], from: range),
                       [NumberRange(lower: 11, upper: 20)])
    }

    // MARK: File

    func testWarnlistRoundTripSharesLabelsAndStreamsNumbers() throws {
        let url = temporaryURL("warnlist")
        defer { try? FileManager.default.removeItem(at: url) }
        let entries = [
            WarnEntry(range: NumberRange(lower: 30, upper: 31), label: "Tổng đài"),
            WarnEntry(range: NumberRange(lower: 10, upper: 12), label: "Vay tiền"),
            WarnEntry(range: NumberRange(lower: 20, upper: 20), label: "Tổng đài"),
        ]
        try WarnlistFile.write(entries, to: url)
        let loaded = try WarnlistFile.read(at: url)
        XCTAssertEqual(loaded, entries.sorted { $0.range.lower < $1.range.lower })

        var numbers: [Int64] = []
        var labels: [String] = []
        try WarnlistFile.forEachNumber(at: url) { number, label in
            numbers.append(number)
            labels.append(label)
        }
        XCTAssertEqual(numbers, [10, 11, 12, 20, 30, 31])
        XCTAssertEqual(labels, ["Vay tiền", "Vay tiền", "Vay tiền", "Tổng đài", "Tổng đài", "Tổng đài"])
    }

    func testWarnlistRejectsOverlap() {
        let url = temporaryURL("warnlist")
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertThrowsError(try WarnlistFile.write([
            WarnEntry(range: NumberRange(lower: 10, upper: 20), label: "a"),
            WarnEntry(range: NumberRange(lower: 15, upper: 25), label: "b"),
        ], to: url))
    }

    func testWarnlistRejectsTruncatedAndForeignFiles() throws {
        let url = temporaryURL("warnlist")
        defer { try? FileManager.default.removeItem(at: url) }
        try WarnlistFile.write([WarnEntry(range: NumberRange(lower: 1, upper: 2), label: "a")], to: url)
        let data = try Data(contentsOf: url)
        try Data(data.dropLast(3)).write(to: url)
        XCTAssertThrowsError(try WarnlistFile.read(at: url)) { XCTAssertEqual($0 as? BlocklistFileError, .truncated) }
        try Data("CBLK000000000000000000".utf8).write(to: url)
        XCTAssertThrowsError(try WarnlistFile.read(at: url)) { XCTAssertEqual($0 as? BlocklistFileError, .badMagic) }
    }

    func testEmptyWarnlistIsReadable() throws {
        let url = temporaryURL("warnlist")
        defer { try? FileManager.default.removeItem(at: url) }
        try WarnlistFile.write([], to: url)
        XCTAssertEqual(try WarnlistFile.read(at: url), [])
    }

    func testBuildSegmentsWriteCleanly() throws {
        let wide = try make("0283999", action: .warn, note: "Dải rộng")
        let narrow = try make("02839991234", action: .warn, note: "Số cụ thể")
        let block = try make("02839995555", action: .block)
        let build = BlocklistBuild.evaluate(rules: [wide, narrow, block])
        let url = temporaryURL("warnlist")
        defer { try? FileManager.default.removeItem(at: url) }
        try WarnlistFile.write(build.warnEntries(fallbackLabel: "x"), to: url)
        var count: UInt64 = 0
        var previous: Int64 = -1
        var blockedSeen = false
        try WarnlistFile.forEachNumber(at: url) { number, _ in
            XCTAssertGreaterThan(number, previous)
            if number == 842_839_995_555 { blockedSeen = true }
            previous = number
            count += 1
        }
        XCTAssertFalse(blockedSeen)
        XCTAssertEqual(count, build.warnedCount)
        XCTAssertEqual(count, 9_999)
    }

    // MARK: Wave 1 features with warn entries

    func testSharedListKeepsWarnAction() throws {
        let warn = try make("0283999", action: .warn, note: "Tổng đài")
        let data = try JSONEncoder().encode([warn])
        let incoming = try ListImport.decode(data).get()
        let rows = ListImport.plan(incoming: incoming, existing: [])
        XCTAssertEqual(rows.map(\.status), [.new])
        XCTAssertEqual(rows.first?.rule.action, .warn)
        XCTAssertEqual(rows.first?.rule.note, "Tổng đài")
    }

    func testWarnedNumbersDoNotTriggerRangeOffer() throws {
        let warnedOld = try make("0901234567", action: .warn)
        let blockedNew = try make("0901239999", action: .block)
        XCTAssertNil(RangeSuggestion.suggest(after: blockedNew, in: [blockedNew, warnedOld]))

        let blockedOld = try make("0901234567", action: .block)
        let warnedNew = try make("0901239999", action: .warn)
        XCTAssertNil(RangeSuggestion.suggest(after: warnedNew, in: [warnedNew, blockedOld]))
    }

    func testRangeOfferCoversOnlyBlockedNumbersAndCanWarn() throws {
        let old = try make("0901234567", action: .block)
        let warned = try make("0901235555", action: .warn)
        let new = try make("0901239999", action: .block)
        let suggestion = try XCTUnwrap(RangeSuggestion.suggest(after: new, in: [new, old, warned]))
        XCTAssertEqual(Set(suggestion.coveredRuleIDs), [old.id, new.id])
        let rule = suggestion.makeRule(action: .warn)
        XCTAssertEqual(rule.action, .warn)
        XCTAssertEqual(rule.kind, .prefix)
        // Accepting the range as warn-only keeps the two blocked numbers blocked.
        let build = BlocklistBuild.evaluate(rules: [rule, new, old, warned])
        XCTAssertEqual(build.mergedCount, 2)
        XCTAssertEqual(build.warnedCount, 9_998)
    }

    func testWarnPrefixDoesNotSuppressRangeOffer() throws {
        // A warn-only range around the new number does not block it, so the offer still makes sense.
        let warnRange = try make("090123", action: .warn)
        let old = try make("0901234567", action: .block)
        let new = try make("0901239999", action: .block)
        XCTAssertNil(RangeSuggestion.suggest(after: new, in: [new, old, warnRange]),
                     "the same range is already in the list, as warn-only")
        // A narrower warn-only range that holds the new number.
        let narrowWarn = try make("0901239", action: .warn)
        let suggestion = try XCTUnwrap(RangeSuggestion.suggest(after: new, in: [new, old, narrowWarn]))
        XCTAssertEqual(suggestion.nationalPattern, "090123")
    }

    func testLookupSaysWarnedNotBlocked() throws {
        let warn = try make("0283999", action: .warn, note: "Tổng đài")
        XCTAssertEqual(RuleLookup.verdict(for: "028 3999 1234", in: [warn]), .warned(by: [warn]))
        XCTAssertEqual(RuleLookup.verdict(for: "02839991", in: [warn]), .rangeWarned(by: [warn]))

        let block = try make("02839991234", action: .block)
        XCTAssertEqual(RuleLookup.verdict(for: "028 3999 1234", in: [warn, block]), .blocked(by: [block]))
        XCTAssertEqual(RuleLookup.verdict(for: "028 3999 1235", in: [warn, block]), .warned(by: [warn]))

        let paused = try make("0283999", action: .warn, enabled: false)
        XCTAssertEqual(RuleLookup.verdict(for: "028 3999 1234", in: [paused]), .paused(by: [paused]))
    }
}
