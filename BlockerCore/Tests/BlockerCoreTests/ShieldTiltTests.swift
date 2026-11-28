import XCTest
@testable import BlockerCore

final class ShieldTiltTests: XCTestCase {
    private let lean = ShieldTilt.lean, rest = ShieldTilt.rest, top = ShieldTilt.amplitude

    func testOneCycleLeansLeftRestsLeansRightRests() {
        XCTAssertEqual(ShieldTilt.degrees(at: 0), 0, accuracy: 1e-9)
        XCTAssertEqual(ShieldTilt.degrees(at: lean / 2), -top, accuracy: 1e-9)
        XCTAssertEqual(ShieldTilt.degrees(at: lean), 0, accuracy: 1e-9)
        XCTAssertEqual(ShieldTilt.degrees(at: lean + rest / 2), 0, accuracy: 1e-9)
        XCTAssertEqual(ShieldTilt.degrees(at: lean + rest + lean / 2), top, accuracy: 1e-9)
        XCTAssertEqual(ShieldTilt.degrees(at: 2 * lean + rest), 0, accuracy: 1e-9)
        XCTAssertEqual(ShieldTilt.degrees(at: 2 * lean + rest + rest / 2), 0, accuracy: 1e-9)
    }

    func testLeftHalfNeverLeansRightAndRightHalfNeverLeansLeft() {
        for step in 0..<180 {
            let t = Double(step) * 0.01
            XCTAssertLessThanOrEqual(ShieldTilt.degrees(at: t), 0)
            XCTAssertGreaterThanOrEqual(ShieldTilt.degrees(at: t + lean + rest), 0)
        }
    }

    func testRepeatsEveryPeriodAtWallClockMagnitudesAndBeforeZero() {
        let now = 817_000_000.25
        for offset in [0.3, 0.7, 2.5, 3.1] {
            let expected = ShieldTilt.degrees(at: offset)
            XCTAssertEqual(ShieldTilt.degrees(at: offset + ShieldTilt.period * 7), expected, accuracy: 1e-9)
            XCTAssertEqual(ShieldTilt.degrees(at: offset - ShieldTilt.period), expected, accuracy: 1e-9)
            let base = now - now.truncatingRemainder(dividingBy: ShieldTilt.period)
            XCTAssertEqual(ShieldTilt.degrees(at: base + offset), expected, accuracy: 1e-5)
        }
    }

    func testKeepsMovingOverTime() {
        let samples = (0..<36).map { ShieldTilt.degrees(at: Double($0) * 0.1) }
        XCTAssertEqual(samples.min() ?? 0, -top, accuracy: 0.1)
        XCTAssertEqual(samples.max() ?? 0, top, accuracy: 0.1)
    }
}
