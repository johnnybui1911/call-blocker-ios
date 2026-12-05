import XCTest
@testable import BlockerCore

final class RangeSuggestionTests: XCTestCase {
    private func number(_ raw: String, enabled: Bool = true) -> BlockRule {
        let reading = NumberInput.interpret(raw)
        return try! RuleFactory.make(kind: reading.kind, rawInput: raw, targetLength: reading.targetLength,
                                     enabled: enabled, note: "").get()
    }

    func testTwoMobileNumbersSharingSixDigitsProposeTenThousand() throws {
        let old = number("0901234567")
        let new = number("0901239999")
        let suggestion = try XCTUnwrap(RangeSuggestion.suggest(after: new, in: [new, old]))
        XCTAssertEqual(suggestion.nationalPattern, "090123")
        XCTAssertEqual(suggestion.count, 10_000)
        XCTAssertEqual(suggestion.first, 84_901_230_000)
        XCTAssertEqual(suggestion.last, 84_901_239_999)
        XCTAssertEqual(Set(suggestion.coveredRuleIDs), [old.id, new.id])
        let rule = suggestion.makeRule()
        XCTAssertEqual(rule.kind, .prefix)
        XCTAssertEqual(rule.rawInput, "090123")
        XCTAssertEqual(try ExpansionMath.range(for: rule).get().count, 10_000)
    }

    func testLandlineSharingSixDigitsProposesHundredThousand() throws {
        let old = number("02838911111")
        let new = number("02838999999")
        let suggestion = try XCTUnwrap(RangeSuggestion.suggest(after: new, in: [old]))
        XCTAssertEqual(suggestion.nationalPattern, "028389")
        XCTAssertEqual(suggestion.count, 100_000)
    }

    func testSharingMoreThanSevenDigitsStillProposesSeven() throws {
        let old = number("0901234567")
        let new = number("0901234500")
        let suggestion = try XCTUnwrap(RangeSuggestion.suggest(after: new, in: [old]))
        XCTAssertEqual(suggestion.nationalPattern, "0901234")
        XCTAssertEqual(suggestion.count, 1_000)
    }

    func testFiveSharedDigitsIsNotEnough() {
        let old = number("0901234567")
        let new = number("0901299999")
        XCTAssertNil(RangeSuggestion.suggest(after: new, in: [old]))
    }

    func testPausedNumbersAndPrefixesDoNotTrigger() {
        let paused = number("0901234567", enabled: false)
        let new = number("0901239999")
        XCTAssertNil(RangeSuggestion.suggest(after: new, in: [paused]))
        XCTAssertNil(RangeSuggestion.suggest(after: number("090123"), in: [number("0901234567")]))
        XCTAssertNil(RangeSuggestion.suggest(after: number("0901239999", enabled: false), in: [number("0901234567")]))
    }

    func testNoOfferWhenARangeAlreadyCoversTheNumber() {
        let valid = number("090123")
        XCTAssertNil(RangeSuggestion.suggest(after: number("0901239999"), in: [valid, number("0901234567")]))
    }

    func testNoOfferWhenTheSameRangeIsInTheListButPaused() {
        let pausedRange = number("090123", enabled: false)
        XCTAssertNil(RangeSuggestion.suggest(after: number("0901239999"), in: [pausedRange, number("0901234567")]))
    }

    func testNoOfferWhenItWouldPassTheCap() throws {
        // 19 landline ranges of 100,000 = 1,900,000; one more range of 100,000 would pass 2,000,000.
        var rules: [BlockRule] = []
        for area in 10...28 {
            rules.append(number("0283\(area)"))
        }
        rules.append(number("02899991111"))
        let new = number("02899992222")
        XCTAssertLessThanOrEqual(BlocklistBuild.evaluate(rules: rules + [new]).mergedCount, Limits.hardCap)
        let suggestion = RangeSuggestion.suggest(after: new, in: rules)
        // Sharing 9 digits proposes 7 digits = 10,000 numbers, which still fits.
        XCTAssertEqual(suggestion?.count, 10_000)
        // Nine more 7-digit ranges (90,000) leave room for the list but not for the offer.
        for block in 0...8 {
            rules.append(number("028400\(block)"))
        }
        // One unrelated number makes the list exactly one over the cap once the range is added.
        rules.append(number("0909999999"))
        XCTAssertLessThanOrEqual(BlocklistBuild.evaluate(rules: rules + [new]).mergedCount, Limits.hardCap)
        XCTAssertGreaterThan(BlocklistBuild.evaluate(rules: rules + [suggestion!.makeRule()]).mergedCount, Limits.hardCap)
        XCTAssertNil(RangeSuggestion.suggest(after: new, in: rules))
    }

    func testDifferentLengthsNeverMatch() {
        // A 10-digit and an 11-digit number sharing a start are different kinds of number.
        let landline = number("02812345678")
        let other = BlockRule(id: UUID(), kind: .fullNumber, rawInput: "0281234567", pattern: "84281234567",
                              targetLength: 11, enabled: true, note: "")
        XCTAssertNil(RangeSuggestion.suggest(after: landline, in: [other]))
    }
}
