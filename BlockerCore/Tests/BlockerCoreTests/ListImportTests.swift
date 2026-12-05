import XCTest
@testable import BlockerCore

final class ListImportTests: XCTestCase {
    private func make(_ raw: String, enabled: Bool = true, note: String = "") -> BlockRule {
        let reading = NumberInput.interpret(raw)
        return try! RuleFactory.make(kind: reading.kind, rawInput: raw, targetLength: reading.targetLength,
                                     enabled: enabled, note: note).get()
    }

    func testBackupFileDecodes() throws {
        let rules = [make("028888"), make("0901234567", enabled: false, note: "vay tiền")]
        let data = try JSONEncoder().encode(rules)
        XCTAssertEqual(try ListImport.decode(data).get(), rules)
    }

    func testDecodeRejectsJunk() {
        XCTAssertEqual(ListImport.decode(Data("hello".utf8)), .failure(.notAList))
        XCTAssertEqual(ListImport.decode(Data("[]".utf8)), .failure(.empty))
        XCTAssertEqual(ListImport.decode(Data(count: ListImport.maximumFileBytes + 1)), .failure(.tooLarge))
    }

    func testDecodeRejectsTooManyRows() throws {
        let row = make("0901234567")
        let data = try JSONEncoder().encode(Array(repeating: row, count: ListImport.maximumRows + 1))
        XCTAssertEqual(ListImport.decode(data), .failure(.tooManyRows(ListImport.maximumRows + 1)))
    }

    func testPlanClassifiesRows() {
        let existing = [make("028888")]
        let incoming = [
            make("+84 28888"),            // same numbers as the list
            make("0901234567", note: " spam "),
            make("090 123 4567"),         // repeats the row above
            BlockRule(id: UUID(), kind: .fullNumber, rawInput: "x", pattern: "1234567890", targetLength: 11, enabled: true, note: ""),
            BlockRule(id: UUID(), kind: .prefix, rawInput: "0", pattern: "8428", targetLength: 12, enabled: true, note: ""),
        ]
        let rows = ListImport.plan(incoming: incoming, existing: existing)
        XCTAssertEqual(rows.map(\.status), [.alreadyInList, .new, .repeatedInFile, .invalid, .invalid])
        XCTAssertEqual(rows[1].count, 1)
        XCTAssertEqual(rows[1].rule.note, "spam")
        XCTAssertNotEqual(rows[1].rule.id, incoming[1].id, "merged rows get fresh ids")
        XCTAssertEqual(rows[1].rule.rawInput, "0901234567")
    }

    func testRebuildIgnoresAForgedRawInput() {
        let forged = BlockRule(id: UUID(), kind: .fullNumber, rawInput: "0281111111", pattern: "84901234567",
                               targetLength: 11, enabled: true, note: "")
        let rows = ListImport.plan(incoming: [forged], existing: [])
        XCTAssertEqual(rows[0].status, .new)
        XCTAssertEqual(rows[0].rule.pattern, "84901234567")
        XCTAssertEqual(rows[0].rule.rawInput, "0901234567")
    }

    func testMergeKeepsOnlySelectedNewRows() {
        let existing = [make("028888")]
        let incoming = [make("0901234567"), make("0912345678"), make("028888")]
        let rows = ListImport.plan(incoming: incoming, existing: existing)
        let merged = ListImport.merged(existing: existing, rows: rows, selected: [0, 2])
        XCTAssertEqual(merged.map(\.pattern), ["84901234567", "8428888"])
        XCTAssertEqual(merged.last, existing[0])
    }

    func testImportingTwiceAddsNothingNew() {
        let first = ListImport.plan(incoming: [make("0901234567")], existing: [])
        let list = ListImport.merged(existing: [], rows: first, selected: [0])
        let second = ListImport.plan(incoming: [make("0901234567")], existing: list)
        XCTAssertEqual(second.map(\.status), [.alreadyInList])
    }
}
