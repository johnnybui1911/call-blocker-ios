import Foundation

/// The home shield's idle motion: a continuous sway from one side to the other and back,
/// with no pause at the centre. The angle is a pure function of the clock, so the motion has
/// no state that can be lost when the status changes or the app returns from the background.
public enum ShieldTilt {
    /// Largest lean to either side, in degrees.
    public static let amplitude = 5.0
    /// Seconds for one full sway: left extreme to right extreme and back.
    public static let period = 3.2

    /// Rotation in degrees at `seconds`; negative leans left, positive leans right.
    public static func degrees(at seconds: Double) -> Double {
        amplitude * sin(2 * .pi * seconds / period)
    }
}
