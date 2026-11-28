import Foundation

/// The home shield's idle motion: lean left and come back, rest, lean right and come back,
/// rest, repeat. The angle is a pure function of the clock, so the motion has no state that
/// can be lost when the status changes or the app returns from the background.
public enum ShieldTilt {
    /// Seconds for one lean out and back.
    public static let lean = 1.4
    /// Seconds standing upright between two leans.
    public static let rest = 0.4
    /// Largest lean, in degrees.
    public static let amplitude = 5.0
    /// Seconds for the whole left-rest-right-rest cycle.
    public static let period = 2 * (lean + rest)

    /// Rotation in degrees at `seconds`; negative leans left, positive leans right.
    public static func degrees(at seconds: Double) -> Double {
        var x = seconds.truncatingRemainder(dividingBy: period)
        if x < 0 { x += period }
        if x < lean { return -amplitude * sin(.pi * x / lean) }
        let y = x - lean - rest
        if y >= 0 && y < lean { return amplitude * sin(.pi * y / lean) }
        return 0
    }
}
