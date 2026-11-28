import XCTest
@testable import BlockerCore

final class ShieldTiltTests: XCTestCase {
    private let period = ShieldTilt.period, top = ShieldTilt.amplitude

    func testSwaysToBothExtremesAndCrossesCentreBothWays() {
        XCTAssertEqual(ShieldTilt.degrees(at: 0), 0, accuracy: 1e-9)
        XCTAssertEqual(ShieldTilt.degrees(at: period / 4), top, accuracy: 1e-9)
        XCTAssertEqual(ShieldTilt.degrees(at: period / 2), 0, accuracy: 1e-9)
        XCTAssertEqual(ShieldTilt.degrees(at: 3 * period / 4), -top, accuracy: 1e-9)
        XCTAssertLessThan(ShieldTilt.degrees(at: period / 2 + 0.01), 0)
        XCTAssertGreaterThan(ShieldTilt.degrees(at: period + 0.01), 0)
    }

    func testNeverRestsAndStaysWithinTheAmplitude() {
        let step = 0.05
        var stillSteps = 0, nearCentre = 0
        for index in 0..<Int(period * 3 / step) {
            let now = ShieldTilt.degrees(at: Double(index) * step)
            let next = ShieldTilt.degrees(at: Double(index + 1) * step)
            XCTAssertLessThanOrEqual(abs(now), top + 1e-9)
            if abs(next - now) < 0.02 { stillSteps += 1 }
            if abs(now) < 0.1 { nearCentre += 1 }
        }
        // It only slows at the two turning points, and passes the centre without stopping there.
        XCTAssertLessThanOrEqual(stillSteps, 12)
        XCTAssertLessThanOrEqual(nearCentre, 6)
    }

    func testLeftAndRightSwingsMirrorEachOther() {
        for index in 0..<64 {
            let t = Double(index) * 0.05
            XCTAssertEqual(ShieldTilt.degrees(at: t + period / 2), -ShieldTilt.degrees(at: t), accuracy: 1e-9)
            XCTAssertEqual(ShieldTilt.degrees(at: -t), -ShieldTilt.degrees(at: t), accuracy: 1e-9)
        }
    }

    func testRepeatsEveryPeriodAtWallClockMagnitudes() {
        let now = 817_000_000.25
        let base = now - now.truncatingRemainder(dividingBy: period)
        for offset in [0.3, 0.7, 2.5, 3.1] {
            let expected = ShieldTilt.degrees(at: offset)
            XCTAssertEqual(ShieldTilt.degrees(at: offset + period * 7), expected, accuracy: 1e-9)
            XCTAssertEqual(ShieldTilt.degrees(at: offset - period), expected, accuracy: 1e-9)
            XCTAssertEqual(ShieldTilt.degrees(at: base + offset), expected, accuracy: 1e-4)
        }
    }
}
