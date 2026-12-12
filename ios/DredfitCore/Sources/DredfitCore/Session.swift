//
//  What a workout looks like on the day: the session value types, the
//  rotation, the probe, and the duration estimate.
//

import Foundation

// MARK: - Session

public enum LoadUnit: String, Codable, Sendable {
    case reps, hold
}

/// The last set of an exercise, swapped for one set of the NEXT variation.
/// It is not a question and not a new screen: the number comes back through
/// the per-set channel that already exists.
public struct SessionProbe: Codable, Equatable, Sendable {
    public let variation: Int
    public let name: String
    public let unit: LoadUnit
    public let load: Int
    public let perSide: Bool

    public init(variation: Int, name: String, unit: LoadUnit, load: Int, perSide: Bool) {
        self.variation = variation
        self.name = name
        self.unit = unit
        self.load = load
        self.perSide = perSide
    }

    /// "4" / "15 sec" / "4 per side" — one set, so no "N×".
    public var display: String {
        let side = perSide ? " " + String(localized: "per side", bundle: .module) : ""
        switch unit {
        case .reps: return "\(load)\(side)"
        case .hold: return "\(load) " + String(localized: "sec", bundle: .module) + side
        }
    }
}

public struct SessionExercise: Codable, Equatable, Identifiable, Sendable {
    public var id: Pattern { pattern }
    public let pattern: Pattern
    public let name: String
    /// 1-based index along the pattern's ladder. There are no tiers, only
    /// variations.
    public let variation: Int
    public let unit: LoadUnit
    public let load: Int          // the BASE dose: reps or seconds, per side if perSide
    public let perSide: Bool
    public let sets: Int
    public let restSetSec: Int
    public let restExerciseSec: Int
    /// Per-set doses, descending — `9-8-8`. OPTIONAL on purpose, and the
    /// optionality is compatibility, not style: a journal written by an older
    /// build carries no such key. `nil` means a uniform plan.
    public let loads: [Int]?
    /// Present only where the probe condition (`probeAllowed`) holds. The WORKING sets
    /// are already one fewer — the session's volume does not grow.
    public let probe: SessionProbe?

    /// The floor for THIS exercise. Service state: it never leaves the
    /// process, so it is out of `CodingKeys` (a journal must not carry it) and
    /// out of `==` (two plans that differ only here are the same plan). The
    /// reference keeps it non-enumerable for exactly these two reasons.
    public internal(set) var setsFloor: Int

    private enum CodingKeys: String, CodingKey {
        case pattern, name, variation, unit, load, perSide, sets,
             restSetSec, restExerciseSec, loads, probe
    }

    /// `setsFloor` carries a default for one reason: a caller OUTSIDE the
    /// engine rebuilding an exercise (the app's remaining-minutes estimate
    /// does) cannot know the floor this plan was built with and does not need
    /// to — nothing outside the engine reads it. Inside the engine every call
    /// site passes it explicitly.
    public init(pattern: Pattern, name: String, variation: Int, unit: LoadUnit,
                load: Int, perSide: Bool, sets: Int, restSetSec: Int,
                restExerciseSec: Int, loads: [Int]?, probe: SessionProbe?,
                setsFloor: Int = EngineConfig.setsFloor) {
        self.pattern = pattern
        self.name = name
        self.variation = variation
        self.unit = unit
        self.load = load
        self.perSide = perSide
        self.sets = sets
        self.restSetSec = restSetSec
        self.restExerciseSec = restExerciseSec
        self.loads = loads
        self.probe = probe
        self.setsFloor = setsFloor
    }

    /// Records written before v3 carry `tier` where this now reads
    /// `variation`, and no `probe` at all. The JOURNAL decodes them rather
    /// than dropping them, because history is what actually happened and a
    /// record that will not decode is history lost.
    ///
    /// Such a record decodes with `variation == 0`, which is no rung of any
    /// ladder and is meant to read as exactly one thing: this line predates
    /// the variation ladders, and its own `name` is the only truth about what
    /// was done. The old tier numbers point at DIFFERENT movements in the v3
    /// ladders, so
    /// re-resolving a name through them would quietly rewrite the person's
    /// history — the very failure the library pin exists to prevent.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        pattern = try c.decode(Pattern.self, forKey: .pattern)
        name = try c.decode(String.self, forKey: .name)
        variation = try c.decodeIfPresent(Int.self, forKey: .variation) ?? 0
        unit = try c.decode(LoadUnit.self, forKey: .unit)
        load = try c.decode(Int.self, forKey: .load)
        perSide = try c.decode(Bool.self, forKey: .perSide)
        sets = try c.decode(Int.self, forKey: .sets)
        restSetSec = try c.decode(Int.self, forKey: .restSetSec)
        restExerciseSec = try c.decode(Int.self, forKey: .restExerciseSec)
        loads = try c.decodeIfPresent([Int].self, forKey: .loads)
        probe = try c.decodeIfPresent(SessionProbe.self, forKey: .probe)
        setsFloor = EngineConfig.setsFloor
    }

    public static func == (lhs: SessionExercise, rhs: SessionExercise) -> Bool {
        lhs.pattern == rhs.pattern && lhs.name == rhs.name
            && lhs.variation == rhs.variation && lhs.unit == rhs.unit
            && lhs.load == rhs.load && lhs.perSide == rhs.perSide
            && lhs.sets == rhs.sets && lhs.restSetSec == rhs.restSetSec
            && lhs.restExerciseSec == rhs.restExerciseSec
            && lhs.loads == rhs.loads && lhs.probe == rhs.probe
    }

    /// Every set's planned dose, uniform plan included.
    ///
    /// Bounded by the SCALE, not by the record: `sets` comes back out of the
    /// journal unclamped and this is called from a row body on the main
    /// thread, so a hand-edited `Int.max` would allocate until the app is
    /// killed. No exercise ever had more sets than the scale has bands, so the
    /// valid domain never notices the clamp.
    var perSetLoads: [Int] {
        let count = min(max(sets, 0), EngineConfig.setsMax)
        guard let loads, !loads.isEmpty else {
            return Array(repeating: load, count: count)
        }
        return Array(loads.prefix(count))
    }

    /// What set `index` is planned to run at — the plan's own answer, before
    /// anything the trainee reports.
    public func plannedLoad(set index: Int) -> Int {
        guard let loads, !loads.isEmpty else { return load }
        return loads[min(max(index, 0), loads.count - 1)]
    }

    /// The volume the plan asks for across all WORKING sets. The probe is not
    /// in it: it belongs to another variation, and adding up reps of two
    /// different movements is exactly the incommensurability the model forbids.
    public var plannedVolume: Int { perSetLoads.reduce(0, +) }

    /// "3×12", "3×10 per side", "3×40 sec" — "9-8-8" when the sets differ.
    public var display: String {
        let side = perSide ? " " + String(localized: "per side", bundle: .module) : ""
        let head = loads.map { $0.map(String.init).joined(separator: "-") } ?? "\(sets)×\(load)"
        switch unit {
        case .reps: return "\(head)\(side)"
        case .hold: return "\(head) " + String(localized: "sec", bundle: .module) + side
        }
    }
}

public struct Session: Codable, Equatable, Sendable {
    public let sessionNumber: Int          // counter + 1
    public let warmupMin: Int
    public let cooldownMin: Int
    public let exercises: [SessionExercise]
    public let estimatedTotalMin: Double
}

// MARK: - Building the session

extension Engine {

    public static func estimatedMin(
        exercises: [SessionExercise],
        ends: Int = EngineConfig.warmupMin + EngineConfig.cooldownMin) -> Double {
        var workSec = 0.0
        for ex in exercises {
            let sides = ex.perSide ? 2 : 1
            workSec += ex.unit == .reps
                ? Double(ex.plannedVolume * sides) * EngineConfig.tempoSecPerRep
                : Double(ex.plannedVolume * sides)
            // The probe counts as its own set: the session's volume does not
            // grow, and it does not shrink either.
            var sets = ex.sets
            if let probe = ex.probe {
                let pSides = probe.perSide ? 2 : 1
                workSec += probe.unit == .reps
                    ? Double(probe.load * pSides) * EngineConfig.tempoSecPerRep
                    : Double(probe.load * pSides)
                sets += 1
            }
            workSec += Double((sets - 1) * ex.restSetSec) + Double(ex.restExerciseSec)
        }
        return roundedToTenths((workSec + Double(ends * 60)) / 60)
    }

    /// Rounded to 0.1 min the way the reference does it — `toFixed(1)`: the
    /// nearest tenth to the EXACT value of the double, with a tie taken to the
    /// larger number.
    ///
    /// `(x * 10).rounded() / 10` is not that, and the two answers differ by a
    /// whole tenth in both directions. 2079 s / 60 is 34.649999999999999 as a
    /// double — under 34.65, so the reference prints 34.6 — but `x * 10` rounds
    /// that product up to exactly 346.5 and `.rounded()` then says 34.7. Going
    /// the other way, 2115 s / 60 is exactly 35.25, a real tie: the reference
    /// takes 35.3 while any round-half-to-even conversion takes 35.2.
    ///
    /// A tie is exactly a value that is an ODD number of quarters — 10x is a
    /// half-integer only for x = m/4 with m odd, because a dyadic fraction has
    /// no other way to sit halfway between two tenths. Scaling by four is exact
    /// for every finite double, so the test itself introduces no error.
    static func roundedToTenths(_ value: Double) -> Double {
        guard value.isFinite else { return value }
        let quarters = value * 4
        if quarters == quarters.rounded(), quarters.truncatingRemainder(dividingBy: 2) != 0 {
            return (value * 10).rounded(.up) / 10
        }
        return Double(String(format: "%.1f", value)) ?? value
    }

    /// The probe condition. The dose is on its variation's ceiling, the
    /// variation is not the top one, and the last answer for the pattern was
    /// not "hard". That last clause does NOT follow from `failStreak`: a
    /// deload zeroes the streak, and "hard" does not stop having been said.
    /// The gate reads the JOURNAL OF WHAT WAS SHOWN, not only the dose the
    /// plan climbed to. A trainee whose real maximum is 14 against a ceiling
    /// of 15 would be handed the probe over and over, do it, and have the
    /// result thrown away — because in that same session they honestly enter
    /// 14 for the old movement. Not maxed, no probe, and the last set stays a
    /// working one. This works because a fact is journalled as entered, not as
    /// the plan's top.
    static func probeAllowed(_ p: Pattern, _ pos: Position, lastHard: Set<Pattern>,
                             shown: [Pattern: [Int: Int]]) -> Bool {
        let ceiling = Dose.grid(Library.unit(p, pos.variation)).max
        return !Library.isTop(p, pos.variation)
            && pos.dose >= ceiling
            && (shown[p]?[pos.variation] ?? 0) >= ceiling
            && !lastHard.contains(p)
    }

    /// The probe a session hands `p` at `pos` — one set of the next variation
    /// at its grid's floor — or nil where `probeAllowed` says no. Public so a
    /// preview of the next plan asks the engine's own question instead of a
    /// copy of it; `pos` and the two journals come from a state the engine
    /// handed out.
    public static func probe(_ p: Pattern, at pos: Position, lastHard: Set<Pattern>,
                             shown: [Pattern: [Int: Int]]) -> SessionProbe? {
        guard probeAllowed(p, pos, lastHard: lastHard, shown: shown) else { return nil }
        let nv = pos.variation + 1
        let nUnit = Library.unit(p, nv)
        return SessionProbe(variation: nv, name: Library.name(p, nv), unit: nUnit,
                            load: Dose.grid(nUnit).min, perSide: Library.sides(p, nv) == 2)
    }

    /// The rotating patterns of the session at `counter`, in the window's own
    /// order: the first is the one the rotation starts from, and over any
    /// eight sessions in a row it visits all eight of them. The session itself
    /// lists its movements in `Pattern.ordered`, so this order cannot be read
    /// back off a plan — the app's short workout needs it and must not keep a
    /// copy of the formula.
    ///
    /// Clamped like every public entry: the product below traps near `Int.max`.
    public static func rotationWindow(counter: Int) -> [Pattern] {
        let n = rotating.count
        let start = (EngineState.clamped(counter, 0, EngineConfig.countMax) * EngineConfig.rotationStep) % n
        return (0..<(EngineConfig.patternsPerSession - 1)).map { rotating[(start + $0) % n] }
    }

    /// A pure function: the only input is the state.
    public static func generateSession(_ dirty: EngineState) -> Session {
        // Every public entry heals its input first, as the reference does on
        // every build. Identity on the valid domain.
        let state = dirty.sanitized()
        let chosen = Set([Pattern.pull] + rotationWindow(counter: state.counter))
        let useBar = state.hasBar && state.counter % 2 == 1
        let patterns = Pattern.ordered.filter { chosen.contains($0) }
            .map { $0 == .pull && useBar ? Pattern.pullBar : $0 }

        let pullSets = patterns.contains(where: { Pattern.pullSide.contains($0) })
            ? pullSlotSets(state)
            : EngineConfig.setsMax

        let exercises: [SessionExercise] = patterns.map { p in
            let pos = state.position(p)
            let unit = Library.unit(p, pos.variation)
            let sides = Library.sides(p, pos.variation)
            // ONE order of cuts: the sets band, the sets handle, the
            // pull-caps-push gate — each may only lower — and `clampSets`
            // keeps the result at or above the floor.
            let ownSets = setsAfterCut(sets: pos.sets, cut: pos.cut)
            let floor = min(EngineConfig.setsFloor, ownSets)
            let slotSets = clampSets(
                Pattern.pushSide.contains(p) ? min(ownSets, pullSets) : ownSets, floor: floor)
            // The pause is a property of the BAND (the sets in the state), not
            // of the number shown: a cut takes volume off, not recovery.
            let restSet = Library.isTop(p, pos.variation) && pos.sets <= EngineConfig.setsBase
                ? EngineConfig.restSetTopVarSec
                : (EngineConfig.restSetByBand[pos.sets] ?? EngineConfig.restSetSec)

            // The probe replaces the LAST of the remaining sets.
            let probe = Engine.probe(p, at: pos, lastHard: state.lastHard, shown: state.shown)
            let probing = probe != nil
            let sets = probing ? slotSets - 1 : slotSets
            return SessionExercise(
                pattern: p, name: Library.name(p, pos.variation), variation: pos.variation,
                unit: unit, load: pos.dose, perSide: sides == 2, sets: sets,
                restSetSec: restSet, restExerciseSec: EngineConfig.restExerciseSec,
                loads: planLoads(p, pos, sets: sets), probe: probe,
                // With a probe the floor drops to one working set: the slot's
                // second set is taken by the probe, and the shared floor of two
                // is held by the slot as a whole, not by one half of it.
                setsFloor: probing ? max(1, floor - 1) : floor)
        }

        // The postcondition "a descent never adds load" is checked ON THE
        // RESULT rather than derived from the way the cut is built: the
        // pull-caps-push gate can move a plan's sets on its own.
        var ordNow: [Pattern: Int] = [:]
        for ex in exercises { ordNow[ex.pattern] = posOrd(ex.pattern, state.position(ex.pattern)) }
        let trimmed = repairDescent(exercises, shownWork: state.shownWork,
                                    shownOrd: state.shownOrd, ordNow: ordNow,
                                    gateLift: gateLift(patterns, state: state, pullSets: pullSets))

        return Session(
            sessionNumber: state.counter + 1,
            warmupMin: EngineConfig.warmupMin,
            cooldownMin: EngineConfig.cooldownMin,
            exercises: trimmed,
            estimatedTotalMin: estimatedMin(
                exercises: trimmed, ends: EngineConfig.warmupMin + EngineConfig.cooldownMin))
    }

    /// How many sets each push's pull cap has given back since the push was
    /// last shown: its cap now, `min(own, pull slot)`, less its cap then from
    /// the memory of that showing. The rise of the push's OWN cap, not of the
    /// slot — a cap that never cut the push gives it nothing however far the
    /// pull climbs, and a hold the repair keeps for a cause of its own stays.
    ///
    /// None after a set was taken off the push since that showing, nor when
    /// its own sets are fewer than then: both are descents, and a descent
    /// never adds work. A push with no memory at all was last shown by a build
    /// that kept none — it gets its whole cap back once (the scale's top
    /// stands for "all of it"), and the showing writes the memory.
    static func gateLift(_ patterns: [Pattern], state: EngineState, pullSets: Int) -> [Pattern: Int] {
        var lift: [Pattern: Int] = [:]
        for p in patterns where Pattern.pushSide.contains(p) && !state.shownSkip.contains(p) {
            guard let capThen = state.shownCap[p] else {
                lift[p] = EngineConfig.setsMax
                continue
            }
            let pos = state.position(p)
            let own = setsAfterCut(sets: pos.sets, cut: pos.cut)
            guard let ownThen = state.shownOwn[p], own >= ownThen else { continue }
            let rise = min(own, pullSets) - min(ownThen, capThen)
            if rise > 0 { lift[p] = rise }
        }
        return lift
    }

    /// The plan a build without the pull-cap memory drew from this state: a
    /// push with no memory gets no one-time release, and everything else is
    /// `generateSession` — the same plan once every push has the memory. For
    /// the app, about a workout started on such a build and still in progress
    /// after the update: its snapshot is keyed on this plan, and the plan drawn
    /// now would hand a frozen push its sets back between two of them. The
    /// reference has no twin of it: a workout in progress across an update is
    /// the app's case, not the engine's.
    public static func sessionWithoutTheOneTimeRelease(_ dirty: EngineState) -> Session {
        var state = dirty.sanitized()
        let cap = pullSlotSets(state)
        // A showing remembered under the cap the plan is drawn under: the cap
        // has risen by nothing since, so the repair lifts nothing.
        for p in Pattern.pushSide where state.shownCap[p] == nil {
            rememberCap(&state, p, state.position(p), cap: cap)
        }
        return generateSession(state)
    }

    /// The pull slot's set count caps the push of the same session, and it
    /// reads the WEAKER of the slot's two branches rather than whichever one
    /// stands today: on diverged branches the push plan would otherwise flip
    /// every session with no cause on screen. `state` is already sanitized.
    static func pullSlotSets(_ state: EngineState) -> Int {
        func own(_ p: Pattern) -> Int {
            let q = state.position(p)
            return setsAfterCut(sets: q.sets, cut: q.cut)
        }
        return state.hasBar ? min(own(.pull), own(.pullBar)) : own(.pull)
    }

    /// The two numbers the pull-caps-push gate weighs for one push: the sets
    /// its own position stands on (the band less the cut) and the pull slot's
    /// cap. A session shows the smaller, and only the probe and the
    /// postcondition repair take more off. Nil for anything but a push — the
    /// cap reaches nothing else.
    ///
    /// Read-only, for the plan's rows: a push showing fewer sets than it
    /// stands on has a cause the person cannot see on that row, and the app
    /// has to name it without restating the rule.
    public static func pullCap(on p: Pattern, in dirty: EngineState) -> (own: Int, cap: Int)? {
        guard Pattern.pushSide.contains(p) else { return nil }
        let state = dirty.sanitized()
        let pos = state.position(p)
        return (setsAfterCut(sets: pos.sets, cut: pos.cut), pullSlotSets(state))
    }

    /// The work of an exercise in the units of the measure: sets × dose ×
    /// sides, sub-steps included. The probe is NOT in it (see `plannedVolume`).
    static func exerciseWork(_ ex: SessionExercise) -> Int {
        ex.plannedVolume * (ex.perSide ? 2 : 1)
    }

    /// The work a SHOWING remembers. It differs from
    /// `exerciseWork` on exactly one shape — a probing appearance, where the
    /// probe does not remove a set but OCCUPIES one: the position still holds
    /// the same `sets`, and the session is no shorter for it, which is why
    /// `estimatedMin` counts the probe as its own set. The memory is written
    /// as if the borrowed set were still there.
    ///
    /// Counting the probe at its own dose does not save it: the repair below
    /// can only TAKE SETS OFF, so its base has to be about slots rather than
    /// about reps. With the working-sets base the depth of a comeback would
    /// stop being monotone in the length of the break (84 days would meet a
    /// person higher than 56 do), and a descent would take away the set the
    /// probe had borrowed.
    static func shownWorkOf(_ ex: SessionExercise) -> Int {
        guard ex.probe != nil else { return exerciseWork(ex) }
        return exerciseWork(ex) + ex.load * (ex.perSide ? 2 : 1)
    }

    /// THE POSTCONDITION REPAIR. The invariant the model promises is "if a
    /// pattern's position did not rise, its plan cannot get heavier".
    /// Deriving it from the shape of the cut does not hold up, so it is
    /// checked on the result: a
    /// movement whose position has not risen since it was last shown, and
    /// whose shown work has grown, loses sets until it stops. The loop is
    /// finite (taking a set off strictly reduces the work) and bounded below
    /// by the floor.
    ///
    /// An exercise WITH A PROBE is left alone: it has one working set fewer by
    /// construction, so there is nothing to trim inside a probing appearance.
    ///
    /// Its memory IS written, by `shownWorkOf`, which counts the set the probe
    /// occupied. What is compared is the work of one and the same movement:
    /// same variation, same unit, same sides. By the working sets alone the
    /// base would sit one set below the position, so this loop would take away
    /// a set the probe had only borrowed (a 20-day comeback would read `2×13`
    /// while the position held three) and the depth of a comeback would stop
    /// being monotone in the break.
    ///
    /// The comparison is NON-STRICT: "the position did not rise" covers both
    /// "fell" and "stood still".
    ///
    /// A push whose position STANDS gets back what its pull cap has given back
    /// since that showing (`gateLift`), on top of what the repair holds and never
    /// above what the cap allows. Without it the repair would keep the count the
    /// cap once showed until the position moved — on 5×15, until the push fell —
    /// and "the sets return once the pull catches up" would not be true. A push
    /// that FELL stays under the repair whole: a descent never adds work.
    private static func repairDescent(_ exercises: [SessionExercise],
                                      shownWork: [Pattern: Int], shownOrd: [Pattern: Int],
                                      ordNow: [Pattern: Int],
                                      gateLift: [Pattern: Int]) -> [SessionExercise] {
        exercises.map { ex in
            let p = ex.pattern
            if ex.probe != nil { return ex }
            guard let work = shownWork[p], let ord = shownOrd[p] else { return ex }
            if (ordNow[p] ?? 0) > ord { return ex }
            var cur = ex
            while cur.sets > cur.setsFloor, exerciseWork(cur) > work {
                cur = withSets(cur, cur.sets - 1, floor: cur.setsFloor)
            }
            let lift = (ordNow[p] ?? 0) == ord ? (gateLift[p] ?? 0) : 0
            if lift > 0, cur.sets < ex.sets {
                cur = withSets(ex, min(ex.sets, cur.sets + lift), floor: ex.setsFloor)
            }
            return cur
        }
    }

    /// Rebuild an exercise on a different set count. The pause is NOT
    /// recomputed: the postcondition repair takes volume off, not recovery.
    /// The sub-step is rebuilt for the new count — it cannot ask for more sets
    /// than are left, and clamping to `sets-1` keeps "`load` is the plan's
    /// minimum" true.
    private static func withSets(_ ex: SessionExercise, _ requested: Int,
                                 floor: Int) -> SessionExercise {
        let sets = clampSets(requested, floor: floor)
        let high = ex.loads?.first ?? ex.load
        let carried = ex.loads?.filter { $0 > ex.load }.count ?? 0
        let sub = min(carried, max(sets - 1, 0))
        let loads: [Int]? = sub > 0 ? (0..<sets).map { $0 < sub ? high : ex.load } : nil
        return SessionExercise(
            pattern: ex.pattern, name: ex.name, variation: ex.variation, unit: ex.unit,
            load: ex.load, perSide: ex.perSide, sets: sets,
            restSetSec: ex.restSetSec, restExerciseSec: ex.restExerciseSec,
            loads: loads, probe: ex.probe, setsFloor: ex.setsFloor)
    }
}
