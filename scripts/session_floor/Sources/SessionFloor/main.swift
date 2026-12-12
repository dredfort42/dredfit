//
//  How short can the short workout be? Every number below comes from the real
//  engine (`generateSession`, `Engine.estimatedMin`, `Engine.setCut`) and the
//  app's own selection rule (`ShortWorkout.plan`). This file adds no duration
//  arithmetic, no selection rule and no rotation formula: it only builds
//  states, asks, and counts.
//

import Foundation
@testable import DredfitCore

// MARK: - Building states

let counters = Array(0..<8)   // start = 3c mod 8 and the bar slot = c odd: both fixed by c mod 8

/// A state with the named positions and nothing else changed. A cell the
/// sanitizer would move is not the cell that was named, so that is fatal.
/// `armed` writes the journal at the dose ceiling of every non-top variation
/// standing on its ceiling — the one thing a probe needs besides `lastHard`.
func makeState(counter: Int, hasBar: Bool, positions: [Pattern: Position],
               armed: Bool) -> EngineState {
    var s = EngineState.initial
    s.counter = counter
    s.hasBar = hasBar
    for p in Pattern.allCases {
        guard let pos = positions[p] else { continue }
        s.vars[p] = pos.variation
        s.doses[p] = pos.dose
        s.sets[p] = pos.sets != EngineConfig.setsBase ? pos.sets : nil
        s.sub[p] = pos.sub > 0 ? pos.sub : nil
        s.cut[p] = pos.cut > 0 ? pos.cut : nil
        let ceiling = Dose.grid(Library.unit(p, pos.variation)).max
        if armed, !Library.isTop(p, pos.variation), pos.dose >= ceiling {
            s.shown[p] = [pos.variation: ceiling]
        }
    }
    guard s.sanitized() == s else {
        fatalError("sanitizer moved a named state: counter \(counter) positions \(positions)")
    }
    return s
}

/// The app's own sets floor (`sessionLengthRange`).
func floored(_ state: EngineState) -> EngineState {
    var f = state
    for p in Pattern.allCases {
        f = Engine.setCut(state: f, pattern: p, cut: Engine.cutMax(sets: f.position(p).sets))
    }
    return f
}

// MARK: - The positions

/// Positions a growth walk visits, cut 0, in the engine's own measure. A dose
/// below its band's entry dose is legal but only a descent lands there, so
/// the uniform grid leaves it out and the exact minimum does not.
func positions(of p: Pattern, walkOnly: Bool) -> [Position] {
    var out: [Position] = []
    for v in 1...Library.count(p) {
        let unit = Library.unit(p, v)
        let g = Dose.grid(unit)
        let bands = Library.isTop(p, v) ? EngineConfig.setsBase...EngineConfig.setsMax
                                        : EngineConfig.setsBase...EngineConfig.setsBase
        for band in bands {
            let start = walkOnly ? Engine.bandStartDose(unit, sets: band) : g.min
            for dose in stride(from: start, through: g.max, by: g.step) {
                for sub in 0...(dose >= g.max ? 0 : band - 1) {
                    out.append(Position(variation: v, sets: band, dose: dose, sub: sub, cut: 0))
                }
            }
        }
    }
    return out
}

/// The walk's positions in order of `Engine.progress`, one per growth event
/// that has a position (the probe's ordinal between two variations has none).
var ladder: [Pattern: [Position]] = [:]
var progressTies = 0
for p in Pattern.allCases {
    let sorted = positions(of: p, walkOnly: true).enumerated().sorted {
        let a = Engine.progress(p, $0.element), b = Engine.progress(p, $1.element)
        return a != b ? a < b : $0.offset < $1.offset
    }.map(\.element)
    for i in 1..<sorted.count
    where Engine.progress(p, sorted[i]) == Engine.progress(p, sorted[i - 1]) { progressTies += 1 }
    ladder[p] = sorted
}
let longest = ladder.values.map(\.count).max() ?? 0

// MARK: - One cell

struct Cell {
    let journal: String
    let counter: Int
    let hasBar: Bool
    let k: Int
    let session: [Pattern]
    let chosen: [Pattern]
    let full: Double
    let fullFloor: Double
    let short: Double
    let shortFloor: Double
    let tie: Bool
    let choiceMoves: Bool
}

func measure(_ state: EngineState, journal: String, k: Int) -> Cell {
    let session = Engine.generateSession(state)
    guard let chosen = ShortWorkout.plan(for: session, state: state) else {
        fatalError("no short plan for counter \(state.counter)")
    }
    let fState = floored(state)
    let fSession = Engine.generateSession(fState)
    let pick = Set(chosen)
    let patterns = session.exercises.map(\.pattern)
    // The window the app's tie-break reads; a tie is two of them sharing the least progress.
    let steps = Engine.rotationWindow(counter: state.counter).dropFirst()
        .filter(patterns.contains).map { Engine.progress(state, $0) }
    let least = steps.min() ?? 0
    return Cell(
        journal: journal, counter: state.counter, hasBar: state.hasBar, k: k,
        session: patterns, chosen: chosen,
        full: session.estimatedTotalMin,
        fullFloor: fSession.estimatedTotalMin,
        short: Engine.estimatedMin(exercises: session.exercises.filter { pick.contains($0.pattern) }),
        shortFloor: Engine.estimatedMin(exercises: fSession.exercises.filter { pick.contains($0.pattern) }),
        tie: steps.filter { $0 == least }.count > 1,
        choiceMoves: ShortWorkout.plan(for: fSession, state: fState) != chosen)
}

// MARK: - (a) the uniform grid

var cells: [Cell] = []
for (journal, armed) in [("empty", false), ("ceiling", true)] {
    for hasBar in [false, true] {
        for counter in counters {
            for k in 0..<longest {
                var at: [Pattern: Position] = [:]
                for p in Pattern.allCases { at[p] = ladder[p]![min(k, ladder[p]!.count - 1)] }
                cells.append(measure(makeState(counter: counter, hasBar: hasBar, positions: at,
                                               armed: armed), journal: journal, k: k))
            }
        }
    }
}

// MARK: - (b) the exact minimum over mixed states

struct Option { let pos: Position; let armed: Bool; let minutes: Double }

/// What one movement costs on the sets floor at each position it can stand on,
/// asked of the real engine: the movement's own exercise out of a floored
/// session, ends excluded. The movement's ladder neighbours do not matter —
/// a duration is the sum over movements.
func options(_ p: Pattern) -> [Option] {
    let hasBar = p == .pullBar
    let counter = counters.first { c in
        p == .pull || p == .pullBar
            ? (p == .pullBar ? c % 2 == 1 : true) : Engine.rotationWindow(counter: c).contains(p)
    } ?? 0
    var out: [Option] = []
    for armed in [false, true] {
        for pos in positions(of: p, walkOnly: false) {
            let s = floored(makeState(counter: counter, hasBar: hasBar, positions: [p: pos], armed: armed))
            guard let ex = Engine.generateSession(s).exercises.first(where: { $0.pattern == p }) else {
                fatalError("\(p) not in the session at counter \(counter)")
            }
            out.append(Option(pos: pos, armed: armed, minutes: Engine.estimatedMin(exercises: [ex], ends: 0)))
        }
    }
    return out.enumerated().sorted {
        $0.element.minutes != $1.element.minutes ? $0.element.minutes < $1.element.minutes
                                                 : $0.offset < $1.offset
    }.map(\.element)
}
var cheapest: [Pattern: Option] = [:]
var cheapestArmed: [Pattern: Option] = [:]
for p in Pattern.allCases {
    let all = options(p)
    cheapest[p] = all[0]
    cheapestArmed[p] = all.first { $0.armed }
}

func topPosition(_ p: Pattern) -> Position {
    let v = Library.count(p)
    return Position(variation: v, sets: EngineConfig.setsMax,
                    dose: Dose.grid(Library.unit(p, v)).max, sub: 0, cut: 0)
}

struct Mixed { let cell: Cell; let laggard: Pattern; let state: EngineState }
var mixed: [Mixed] = []
var mixedFull: [(minutes: Double, counter: Int, hasBar: Bool)] = []
for hasBar in [false, true] {
    for counter in counters {
        let window = Engine.rotationWindow(counter: counter)
        let slot: Pattern = hasBar && counter % 2 == 1 ? .pullBar : .pull
        // The movements outside the short version stand at the very top, so that
        // the one named as laggard has the least progress by a clear margin.
        for laggard in window.dropFirst() {
            var at: [Pattern: Position] = [:]
            for p in window.dropFirst() { at[p] = topPosition(p) }
            for p in [slot, window[0], laggard] {
                at[p] = cheapest[p]!.pos
            }
            let state = makeState(counter: counter, hasBar: hasBar, positions: at, armed: false)
            let cell = measure(state, journal: "mixed", k: -1)
            guard Set(cell.chosen) == [slot, window[0], laggard] else { continue }
            mixed.append(Mixed(cell: cell, laggard: laggard, state: state))
        }
        // The full plan on the floor: every session movement at its cheapest.
        var at: [Pattern: Position] = [:]
        for p in [slot] + window { at[p] = cheapest[p]!.pos }
        let state = makeState(counter: counter, hasBar: hasBar, positions: at, armed: false)
        mixedFull.append((Engine.generateSession(floored(state)).estimatedTotalMin, counter, hasBar))
    }
}
// The armed journal can be shorter only if an armed option beats the plain one.
let armedWins = Pattern.allCases.filter { cheapestArmed[$0]!.minutes < cheapest[$0]!.minutes }

// A deterministic random check that no state, with cuts and journals, goes below it.
var seed: UInt64 = 20_261_211
func next(_ n: Int) -> Int {
    seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
    return Int((seed >> 33) % UInt64(n))
}
var randomMin = Double.infinity
for _ in 0..<20_000 {
    var at: [Pattern: Position] = [:]
    for p in Pattern.allCases {
        let all = positions(of: p, walkOnly: false)
        let base = all[next(all.count)]
        let cut = next(Engine.cutMax(sets: base.sets) + 1)
        let g = Dose.grid(Library.unit(p, base.variation))
        let sub = base.dose >= g.max ? 0 : min(base.sub, base.sets - cut - 1)
        at[p] = Position(variation: base.variation, sets: base.sets, dose: base.dose, sub: sub, cut: cut)
    }
    let state = makeState(counter: next(8), hasBar: next(2) == 1, positions: at, armed: next(2) == 1)
    randomMin = min(randomMin, measure(state, journal: "random", k: -1).shortFloor)
}

// MARK: - Report

func f(_ x: Double) -> String { String(format: "%.1f", x) }
func sortedBy(_ xs: [Cell], _ key: (Cell) -> Double) -> [Double] { xs.map(key).sorted() }
func where_(_ c: Cell) -> String {
    "journal=\(c.journal) counter=\(c.counter) bar=\(c.hasBar ? "on" : "off") k=\(c.k) short=[\(c.chosen.map(\.rawValue).joined(separator: ","))]"
}
var out = ""
func say(_ s: String = "") { out += s + "\n"; print(s) }

let columns: [(String, (Cell) -> Double)] = [
    ("1 full plan", { $0.full }), ("2 full on floor", { $0.fullFloor }),
    ("3 short", { $0.short }), ("4 short on floor", { $0.shortFloor })]

func aggregates(_ title: String, _ xs: [Cell]) {
    say("\(title): \(xs.count) cells")
    for (name, key) in columns {
        let v = sortedBy(xs, key)
        say("  col \(name): min \(f(v[0])) / median \(f(v[(v.count - 1) / 2])) (lower) / max \(f(v[v.count - 1]))")
    }
}
let gridEmpty = cells.filter { $0.journal == "empty" }
let gridArmed = cells.filter { $0.journal == "ceiling" }
say("session_floor: ten patterns, \(longest) walk positions on the longest ladder, counters 0...7 x bar off/on x journal empty/ceiling")
say("walk positions with equal progress inside one ladder: \(progressTies)")
aggregates("(a) UNIFORM grid, journal empty (reported grid)", gridEmpty)
aggregates("(a) UNIFORM grid, journal at ceiling (probes armed)", gridArmed)

for (name, col) in [("3 short", \Cell.short), ("4 short on floor", \Cell.shortFloor)] {
    for (label, rank) in [("longest", true), ("shortest", false)] {
        say("top-5 \(label), col \(name), grid journal empty:")
        let order = gridEmpty.enumerated().sorted {
            let a = $0.element[keyPath: col], b = $1.element[keyPath: col]
            return a != b ? (rank ? a > b : a < b) : $0.offset < $1.offset
        }.prefix(5)
        for e in order { say("  \(f(e.element[keyPath: col])) min  \(where_(e.element))") }
    }
}

say("clean start (EngineState.initial, bar off), counters 0...7: full / full on floor / short / short on floor")
for c in counters {
    var s = EngineState.initial
    s.counter = c
    let cell = measure(s, journal: "initial", k: 0)
    let grid = gridEmpty.first { $0.counter == c && !$0.hasBar && $0.k == 0 }!
    guard grid.full == cell.full, grid.shortFloor == cell.shortFloor else { fatalError("k=0 is not the clean start") }
    say("  counter \(c): \(f(cell.full)) / \(f(cell.fullFloor)) / \(f(cell.short)) / \(f(cell.shortFloor))  short=[\(cell.chosen.map(\.rawValue).joined(separator: ","))]")
}

let allGrid = cells
let minShortFloor = allGrid.map(\.shortFloor).min()!
let minFullFloor = allGrid.map(\.fullFloor).min()!
say("floors (grid, both journals): min col 4 = \(f(minShortFloor)) -> new declared floor \(Int(minShortFloor.rounded(.down))) min")
say("  grid, journal empty only: min col 4 = \(f(gridEmpty.map(\.shortFloor).min()!)), min col 2 = \(f(gridEmpty.map(\.fullFloor).min()!))")
say("  full-plan floor, min col 2 = \(f(minFullFloor)) exact, \(Int(minFullFloor.rounded(.down))) rounded down, \(Int(minFullFloor.rounded())) with the app's .rounded()")

say("(b) EXACT minimum over mixed states, short version on the floor")
let best = mixed.min { $0.cell.shortFloor < $1.cell.shortFloor }!
say("  \(mixed.count) built states, every one's short plan checked equal to the intended three")
say("  min col 4 = \(f(best.cell.shortFloor)) (counter \(best.cell.counter), bar \(best.cell.hasBar ? "on" : "off"), laggard \(best.laggard.rawValue), short=[\(best.cell.chosen.map(\.rawValue).joined(separator: ","))])")
for p in best.cell.chosen {
    let pos = best.state.position(p)
    say("    \(p.rawValue): variation \(pos.variation) '\(Library.name(p, pos.variation))' sets \(pos.sets) dose \(pos.dose) sub \(pos.sub)")
}
say("  min over 20000 deterministic random states (cuts, journals, any valid position) = \(f(randomMin)); below the exact minimum: \(randomMin < best.cell.shortFloor ? "YES, BUG" : "no")")
say("  (b) < (a, journal empty)? \(best.cell.shortFloor < gridEmpty.map(\.shortFloor).min()! ? "yes" : "no"): \(f(best.cell.shortFloor)) vs \(f(gridEmpty.map(\.shortFloor).min()!)); vs both journals: \(f(minShortFloor))")
say("  armed-journal option cheaper than its plain one for: \(armedWins.isEmpty ? "no pattern" : armedWins.map(\.rawValue).joined(separator: ","))")
let bestFull = mixedFull.min { $0.minutes < $1.minutes }!
say("  full plan on floor, every movement cheapest: min col 2 = \(f(bestFull.minutes)) (counter \(bestFull.counter), bar \(bestFull.hasBar ? "on" : "off")) vs grid \(f(minFullFloor))")

let ties = allGrid.filter(\.tie).count
let moves = allGrid.filter(\.choiceMoves).count
say("laggard tie-break decides in \(ties) of \(allGrid.count) grid cells (\(String(format: "%.1f", 100 * Double(ties) / Double(allGrid.count))) %); journal empty: \(gridEmpty.filter(\.tie).count) of \(gridEmpty.count)")
say("selecting on the floored state instead changes the chosen three in \(moves) of \(allGrid.count) grid cells (\(String(format: "%.1f", 100 * Double(moves) / Double(allGrid.count))) %)")
say("ladder spans (Engine.ladderSpan) / walk positions / variations:")
for p in Pattern.allCases { say("  \(p.rawValue): span \(Engine.ladderSpan(p)), positions \(ladder[p]!.count), variations \(Library.count(p))") }

if let i = CommandLine.arguments.firstIndex(of: "--csv"), i + 1 < CommandLine.arguments.count {
    var csv = "journal,counter,bar,k,session,short_pick,full,full_floor,short,short_floor,tie,floored_pick_differs\n"
    for c in cells {
        csv += "\(c.journal),\(c.counter),\(c.hasBar),\(c.k),\(c.session.map(\.rawValue).joined(separator: "+")),"
            + "\(c.chosen.map(\.rawValue).joined(separator: "+")),\(f(c.full)),\(f(c.fullFloor)),\(f(c.short)),\(f(c.shortFloor)),\(c.tie),\(c.choiceMoves)\n"
    }
    do { try csv.write(toFile: CommandLine.arguments[i + 1], atomically: true, encoding: .utf8) } catch {
        fatalError("cannot write the CSV: \(error)")
    }
}
