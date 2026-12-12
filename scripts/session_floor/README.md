# session_floor

How short can the short workout be? Measured over the real engine: it asks
`Engine.generateSession`, `Engine.estimatedMin`, `Engine.setCut` and the app's
own `ShortWorkout.plan`, and adds no duration arithmetic, selection rule or
rotation formula.

`Sources/SessionFloor/` links the app's `ShortWorkout.swift`, `SessionAhead.swift`,
`SetFacts.swift` and `SetFacts+Holds.swift` by SYMLINK (never copies); the last
three are only there because `ShortWorkout.minutes` calls them. `AppShims.swift`
holds the stand-ins `SetFacts.swift` names and the script never reaches.

## Run

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
cd scripts/session_floor
swift run SessionFloor                    # summary on stdout
swift run SessionFloor --csv /tmp/x.csv   # and every cell
```

Debug configuration only: `main.swift` uses `@testable import DredfitCore` for
the sanitizer (every named state must survive `sanitized()` unchanged, or the
run stops) and the band-entry dose.

## The cells

Columns, in minutes as the engine returns them: 1 full plan, 2 full plan with
every movement on the sets floor (as `sessionLengthRange()` does), 3 the short
version, 4 the short version with its three movements on the floor (picked on
the original state, taken from the floored session).

- (a) UNIFORM: every pattern on its k-th position of the growth walk (cut 0),
  shorter ladders clamped at their top, counters 0...7 (`counter mod 8` fixes
  both the rotation start and whether `pull_bar` is in the slot), bar off/on,
  journal empty / at the ceiling (probes armed).
- (b) EXACT minimum: the cheapest position per movement is found by engine
  calls over every valid position (any dose, any sub-step, journal armed or
  not), the states are built with the movements outside the short version at
  the very top, and each is measured through the same pipeline. A fixed-seed
  random search over states with cuts and journals checks nothing goes lower.
