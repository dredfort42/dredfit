//
//  The short workout's choice of movements. The rule is a pure function of
//  the session and the state, so it is checked over every counter rather than
//  by example — and the claim it was chosen for, that nothing starves on
//  short workouts alone, is checked by running them.
//

import XCTest
import DredfitCore
@testable import Dredfit

@MainActor
final class ShortWorkoutTests: AppStoreTestCase {

    override var tempURLPrefix: String { "dredfit-short" }

    private func state(counter: Int, hasBar: Bool = false, dose: [Pattern: Int] = [:]) -> EngineState {
        var state = EngineState.initial
        state.counter = counter
        state.hasBar = hasBar
        for (pattern, value) in dose { state.doses[pattern] = value }
        return state
    }

    private func plan(_ state: EngineState) throws -> [Pattern] {
        try XCTUnwrap(ShortWorkout.plan(for: Engine.generateSession(state), state: state),
                      "counter \(state.counter) offers no short version")
    }

    /// The slot that is neither the pull nor the anchor.
    private func laggard(_ state: EngineState) throws -> Pattern? {
        let anchor = Engine.rotationWindow(counter: state.counter).first
        return try plan(state).first { !Pattern.pullSide.contains($0) && $0 != anchor }
    }

    // MARK: - The three slots

    func testThreeOfTheSessionInItsOwnOrderWithThePullAndTheAnchor() throws {
        for hasBar in [false, true] {
            for counter in 0..<16 {
                let state = state(counter: counter, hasBar: hasBar)
                let trained = Engine.generateSession(state).exercises.map(\.pattern)
                let chosen = try plan(state)
                XCTAssertEqual(chosen.count, 3)
                XCTAssertEqual(chosen, trained.filter(chosen.contains), "the session's own order")
                // The branch the session took: with the bar on, the odd
                // sessions pull vertically.
                let pull: Pattern = hasBar && counter % 2 == 1 ? .pullBar : .pull
                XCTAssertTrue(chosen.contains(pull), "counter \(counter), bar \(hasBar): the pull is never left out")
                let anchor = try XCTUnwrap(Engine.rotationWindow(counter: counter).first)
                XCTAssertTrue(chosen.contains(anchor), "counter \(counter): the anchor is always trained")
            }
        }
    }

    /// Whoever has the fewest steps behind them, wherever they stand in the
    /// window — and never the one with the most.
    func testTheLaggardIsTheMovementWithTheLeastProgress() throws {
        for counter in 0..<8 {
            let others = Engine.rotationWindow(counter: counter).dropFirst()
            for behind in others {
                var state = EngineState.initial
                state.counter = counter
                for pattern in Pattern.allCases where pattern != behind { state.vars[pattern] = 2 }
                XCTAssertEqual(try laggard(state), behind, "counter \(counter)")
            }
        }
    }

    /// One step of the dose is enough: the measure is the growth events, not
    /// the variation alone.
    func testOneStepOfTheDoseDecidesTheLaggard() throws {
        for counter in 0..<8 {
            for behind in Engine.rotationWindow(counter: counter).dropFirst() {
                var dose: [Pattern: Int] = [:]
                for pattern in Pattern.allCases where pattern != behind {
                    let grid = Dose.grid(Library.unit(pattern, 1))
                    dose[pattern] = grid.min + grid.step
                }
                XCTAssertEqual(try laggard(state(counter: counter, dose: dose)), behind, "counter \(counter)")
            }
        }
    }

    func testATieGoesToTheOneTheRotationReachesFirst() throws {
        var differsFromSessionOrder = false
        for counter in 0..<8 {
            let state = state(counter: counter)
            let window = Engine.rotationWindow(counter: counter)
            XCTAssertEqual(try laggard(state), window[1], "counter \(counter): a clean start ties everywhere")
            let inSessionOrder = Pattern.ordered.first { window.dropFirst().contains($0) }
            if inSessionOrder != window[1] { differsFromSessionOrder = true }
        }
        XCTAssertTrue(differsFromSessionOrder, "or the two orders could not be told apart here")
    }

    func testTheChoiceIsAFunctionOfTheStateAlone() throws {
        let state = state(counter: 5, dose: [.squat: 9, .calf: 6])
        let first = try plan(state)
        for _ in 0..<20 { XCTAssertEqual(try plan(state), first) }
    }

    func testNothingToShortenInASessionOfThreeOrFewer() throws {
        let six = Engine.generateSession(.initial)
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(six))
        // The very three a short version would pick, so nothing but the count
        // can refuse them.
        let three = try plan(.initial).map(\.rawValue)
        for count in [0, 1, 3] {
            var json = try XCTUnwrap(object as? [String: Any])
            json["exercises"] = try XCTUnwrap(json["exercises"] as? [[String: Any]])
                .filter { three.prefix(count).contains($0["pattern"] as? String ?? "") }
            let small = try JSONDecoder().decode(Session.self, from: JSONSerialization.data(withJSONObject: json))
            XCTAssertEqual(small.exercises.count, count)
            XCTAssertNil(ShortWorkout.plan(for: small, state: .initial), "\(count) movements")
        }
    }

    // MARK: - What the anchor is for

    /// Nothing but short workouts, completed and rated through the store, from
    /// every point of the rotation and from uneven ladders: any eight in a row
    /// train every movement. "Pull and the two lowest" fails exactly this.
    func testEightShortWorkoutsInARowTrainEveryMovement() throws {
        for hasBar in [false, true] {
            let expected = Set(hasBar ? Pattern.allCases : Pattern.ordered)
            for start in 0..<8 {
                let store = makeStore(storageURL: tempURL.appendingPathExtension("\(hasBar)-\(start)"))
                defer { try? FileManager.default.removeItem(at: tempURL.appendingPathExtension("\(hasBar)-\(start)")) }
                store.update {
                    $0.engineState.counter = start
                    $0.engineState.hasBar = hasBar
                    // Three strong movements, far enough ahead that sixteen
                    // sessions do not let the rest catch up with them.
                    for strong in [Pattern.squat, .pushH, .hinge] { $0.engineState.vars[strong] = 4 }
                }
                var trained: [Set<Pattern>] = []
                var day = Date(timeIntervalSince1970: 1_900_000_000)
                for workout in 0..<16 {
                    let session = store.nextSession
                    let plan = try XCTUnwrap(ShortWorkout.plan(for: session, state: store.engineState))
                    let omitted = ShortWorkout.omitted(from: session, plan: plan).map(\.pattern)
                    store.completeWorkout(session: session, result: workout % 4 == 3 ? .less : .plan,
                                          skipped: Set(omitted), date: day)
                    trained.append(Set(plan))
                    day += 2 * 86_400
                }
                XCTAssertEqual(store.engineState.counter, start + 16, "every one of them counted")
                for first in 0...8 {
                    let seen = trained[first..<(first + 8)].reduce(into: Set<Pattern>()) { $0.formUnion($1) }
                    XCTAssertEqual(seen, expected, "bar \(hasBar), from counter \(start), workouts \(first)…")
                }
            }
        }
    }

    // MARK: - The length on the button

    func testTheLengthIsTheEnginesEstimateOverTheThreeWithBothBlocks() throws {
        let session = Engine.generateSession(.initial)
        let chosen = try plan(.initial)
        let three = session.exercises.filter { chosen.contains($0.pattern) }
        let minutes = ShortWorkout.minutes(of: session, plan: chosen)
        XCTAssertEqual(minutes, Int(Engine.estimatedMin(exercises: three).rounded()))
        XCTAssertLessThan(minutes, Int(session.estimatedTotalMin.rounded()))
        XCTAssertEqual(ShortWorkout.minutes(of: session, plan: nil), Int(session.estimatedTotalMin.rounded()),
                       "the same arithmetic as the plan's own number")
    }

    /// "About 16 minutes at its shortest", and about 23 for the full plan —
    /// "How it works", the store and the site say it. The sweep over the whole
    /// library is scripts/session_floor; the first workout is where it finds
    /// both minimums.
    func testTheShortestWorkoutsAreTheNumbersTheTextsName() throws {
        var floored = EngineState.initial
        for pattern in Pattern.allCases {
            floored = Engine.setCut(state: floored, pattern: pattern,
                                    cut: Engine.cutMax(sets: floored.position(pattern).sets))
        }
        let chosen = try plan(.initial)
        let session = Engine.generateSession(floored)
        XCTAssertEqual(ShortWorkout.minutes(of: session, plan: chosen), 16)
        XCTAssertEqual(ShortWorkout.minutes(of: session, plan: nil), 23)
    }

    // MARK: - The list off disk

    func testAPlanOnlyEverPicksFromTheSession() {
        let session = Engine.generateSession(.initial)
        let all = session.exercises.map(\.pattern)
        func walked(_ plan: [Pattern]?) -> [Pattern] { ShortWorkout.exercises(of: session, plan: plan).map(\.pattern) }
        XCTAssertEqual(walked(nil), all)
        XCTAssertEqual(walked([]), all, "an empty list is no short version")
        XCTAssertEqual(walked([.pullBar]), all, "nor is one made of movements this session does not have")
        XCTAssertEqual(walked([.pull, .pull, .pullBar, all[0]]), all.filter { [.pull, all[0]].contains($0) },
                       "a duplicate and a stranger change nothing, and the session keeps its order")
        XCTAssertTrue(ShortWorkout.omitted(from: session, plan: []).isEmpty)
        XCTAssertEqual(ShortWorkout.omitted(from: session, plan: Array(all.prefix(3))).map(\.pattern),
                       Array(all.dropFirst(3)))
    }
}
