import XCTest
@testable import BlockerCore

final class RuleLookupTests: XCTestCase {
    private func make(_ raw: String, enabled: Bool = true, note: String = "") -> BlockRule {
        let reading = NumberInput.interpret(raw)
        return try! RuleFactory.make(kind: reading.kind, rawInput: raw, targetLength: reading.targetLength,
                                     enabled: enabled, note: note).get()
    }

    func testCompleteNumberInsideARange() {
        let range = make("028888")
        XCTAssertEqual(RuleLookup.verdict(for: "028 8881 2345", in: [range]), .blocked(by: [range]))
        XCTAssertEqual(RuleLookup.verdict(for: "+84 28 8881 2345", in: [range]), .blocked(by: [range]))
    }

    func testSingleNumber() {
        let single = make("0901234567")
        XCTAssertEqual(RuleLookup.verdict(for: "0901234567", in: [single]), .blocked(by: [single]))
        XCTAssertEqual(RuleLookup.verdict(for: "0901234568", in: [single]), .notBlocked(pattern: "84901234568"))
    }

    func testPausedEntryIsNotBlocked() {
        let paused = make("090123", enabled: false)
        XCTAssertEqual(RuleLookup.verdict(for: "0901234567", in: [paused]), .paused(by: [paused]))
        let active = make("0901234567")
        XCTAssertEqual(RuleLookup.verdict(for: "0901234567", in: [paused, active]), .blocked(by: [active]))
    }

    func testPartialNumbers() {
        let range = make("090123")
        XCTAssertEqual(RuleLookup.verdict(for: "0901234", in: [range]), .rangeBlocked(by: [range]))
        XCTAssertEqual(RuleLookup.verdict(for: "0901", in: [range]), .none)
        XCTAssertEqual(RuleLookup.verdict(for: "", in: [range]), .none)
        XCTAssertEqual(RuleLookup.verdict(for: "vay", in: [range]), .none)
        XCTAssertEqual(RuleLookup.verdict(for: "1234567890", in: [range]), .invalid)
        XCTAssertEqual(RuleLookup.verdict(for: "090123456789", in: [range]), .invalid)
    }

    func testRangeOfAnotherLengthDoesNotCover() {
        // 0283… expands to 11-digit landlines; a 10-digit number starting the same is not inside.
        let range = BlockRule(id: UUID(), kind: .prefix, rawInput: "028388", pattern: "8428388", targetLength: 12, enabled: true, note: "")
        XCTAssertFalse(RuleLookup.covers(range, value: 84_283_881_234, length: 11))
    }

    func testFilter() {
        let range = make("028888", note: "Quảng cáo")
        let single = make("0901234567", note: "vay tiền")
        let rules = [range, single]
        XCTAssertEqual(RuleLookup.filter(rules, query: ""), rules)
        XCTAssertEqual(RuleLookup.filter(rules, query: "4567"), [single])
        XCTAssertEqual(RuleLookup.filter(rules, query: "028 8881 2345"), [range], "a range shows for numbers inside it")
        XCTAssertEqual(RuleLookup.filter(rules, query: "+84 90"), [single])
        XCTAssertEqual(RuleLookup.filter(rules, query: "quang cao"), [range])
        XCTAssertEqual(RuleLookup.filter(rules, query: "VAY"), [single])
        XCTAssertEqual(RuleLookup.filter(rules, query: "zzz"), [])
    }
}
