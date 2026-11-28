# Home shield stands still on the iPhone: cause and fix

## Outcome

The green "Đang bảo vệ" shield stood still because the code after the UI fixes only tilted the red
shield. The tilt the owner saw before was never written for the green shield: it was the red
shield's repeating animation that kept running after the status turned green at launch.
The fix tilts the shield in both states from one clock-driven schedule.

## Cause

Baseline `cb43d74`: `startLoops()` ran on appear. On a real iPhone the first frame has an unknown
extension status (red look), so it started `withAnimation(.repeatForever) { rocking = true }`.
A moment later CallKit answered "enabled", the look turned green and the rotation value became 0,
but SwiftUI kept the repeating animation alive, now swinging between 0° and about 5° to the left.
That is the "rotate left and back" motion. Launched directly in the green state
(`-demoState home`), the same build does not move at all.

After `19ed845` / `a031db2` / `81b5e65`: the repeating animation was replaced by
`TimelineView`, and `tiltedShield` returned the plain shield when `isProtected || reduceMotion`.
The green shield therefore never tilts, with or without a status change at launch.

Changes between `cb43d74` and `a031db2` that touch the tilt:

| Change | Effect on the tilt |
| --- | --- |
| `rocking` state, `startLoops()`, `onAppear`, `onChange(of: isProtected)` removed | Removes the leaked repeating animation that moved the green shield |
| `tiltedShield`: plain shield when `isProtected || reduceMotion` | Green shield is still by design: this is the cause |
| Red tilt driven by `TimelineView(.animation)` and `tilt(at:)` | Red shield tilts left, rest, right, rest (works) |
| `scenePhase` pause on the red tilt (`19ed845`), removed again in `a031db2` | No effect on green; red works either way on the Simulator |
| Rings moved to a `TimelineView` paused on `scenePhase != .active` | Rings only, not the shield rotation |

## Measurements

iPhone 17 Pro Simulator, iOS 26.3, Dark, Debug. Angle of the shield's long axis from vertical, in
degrees, two frames per second for 8 s. "Late" means the status starts unknown and turns enabled
0.6 s after launch, as on a real iPhone (temporary debug hook, not committed).

| Build | State | Angle per frame (°) | Result |
| --- | --- | --- | --- |
| `cb43d74` | green, direct | +0.7 +0.6 +0.5 +0.8 +0.3 +0.7 +1.1 +0.4 +0.7 +0.6 +0.6 +1.2 +0.6 +0.6 +0.4 +0.6 | still |
| `cb43d74` | green, late | -2.6 -9.8 -12.8 -10.8 -4.5 -0.6 -1.0 -7.2 -12.1 -12.2 -7.2 -1.0 -0.4 -4.2 -10.4 -12.9 | swings to one side and back |
| `a031db2` | green, direct | -0.4 +0.1 +0.2 +0.1 0.0 +0.1 +0.1 +0.1 +0.1 +0.1 +0.1 +0.1 -0.3 +0.1 +0.1 +0.1 | still |
| `a031db2` | green, late | -0.1 0.0 +0.1 0.0 0.0 +0.1 +0.1 +0.2 +0.1 0.0 +0.1 +0.1 -0.2 +0.1 +0.1 +0.1 | still |
| fix | green, direct | +3.1 0.0 -2.3 -4.9 -1.8 +0.1 +4.4 +4.2 +0.1 -1.8 -4.9 -2.4 -0.4 +3.7 +4.7 +0.8 | left, rest, right, rest |
| fix | green, late | +4.8 +1.0 0.0 -4.5 -3.5 +0.1 +2.3 +5.1 +2.2 +0.1 -4.0 -4.3 +0.2 +1.2 +5.0 +2.9 | left, rest, right, rest |
| fix | green, after background and foreground | -0.1 +2.3 +5.0 +1.9 +0.1 -4.2 -4.3 +0.3 +1.9 +5.1 +2.8 +0.1 -3.2 -4.6 -0.7 +0.5 | keeps going |
| fix | green, Reduce Motion on | +0.2 +0.2 +0.2 +0.2 +0.2 +0.2 | still |
| fix | red | +2.8 -0.1 -3.2 -4.8 -1.2 0.0 +4.3 +3.7 -0.1 -2.2 -5.0 -2.3 -0.1 +3.9 +4.3 -0.1 | unchanged |

The `cb43d74` "late" row is exaggerated in size (its crop clips the leaning shield); the point is
that it moves to one side only. Small non-zero values on still rows are the check mark's asymmetry.

The red shield at `a031db2` tilted in every case tried (fresh launch, no demo state, background and
foreground, Light, Release) and stood still only with Reduce Motion on.

## Fix

- `BlockerCore/Sources/BlockerCore/ShieldTilt.swift`: the schedule as a pure function of time, with
  unit tests in `ShieldTiltTests.swift`.
- `ios/App/ShieldView.swift`: tilt in both states; no `scenePhase`; the tilt and the rings share one
  timeline that pauses only for Reduce Motion or when the shield is scrolled off the screen.

Timeline ticks logged with a temporary probe: about 60 per second in the foreground. With another
app in front they stopped (one log line in 6 s, against one per second before). With the shield
scrolled away they stopped for the whole 6 s and resumed on return.

## Later change: continuous sway

The owner then asked for the motion the red shield had before: a sway from side to side with no
rest at the centre. `ShieldTilt` is now `5° × sin(2π t / 3.2 s)`, the same ±5° and 1.6 s per swing
as the original `easeInOut(duration: 1.6).repeatForever(autoreverses: true)`, for both states.
The "left, rest, right, rest" rows in the table above describe the first version of the fix.

## Not verified

- Nothing was run on a real iPhone.
- Lock and unlock, and Low Power Mode, could not be driven on the Simulator.
