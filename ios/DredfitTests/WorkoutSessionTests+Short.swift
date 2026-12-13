import XCTest
import DredfitCore
@testable import Dredfit

/// The short workout through the flow: three movements walked, the other
/// three handed over as skips — and nothing else about the flow different.
extension WorkoutSessionTests {

    func makeShortFlow(_ store: AppStore) throws -> WorkoutSession {
        let plan = try XCTUnwrap(ShortWorkout.plan(for: store.nextSession, state: store.engineState))
        return makeFlow(store, short: plan)
    }

    /// Every set done, every block declined, up to the rating.
    private func walk(_ flow: WorkoutSession, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<200 {
            switch flow.phase {
            case .warmupIntro: flow.declineWarmup()
            case .work: flow.completeSet()
            case .rest: flow.skipRest()
            case .exerciseSummary: flow.leaveExerciseSummary()
            case .cooldownIntro: flow.declineCooldown()
            case .feedback: return
            default: XCTFail("\(flow.phase) is not on this walk", file: file, line: line); return
            }
        }
        XCTFail("the walk never reached the rating", file: file, line: line)
    }

    private func positions(_ store: AppStore, _ patterns: some Sequence<Pattern>) -> [Pattern: Position] {
        Dictionary(uniqueKeysWithValues: patterns.map { ($0, store.engineState.position($0)) })
    }

    func testAShortWorkoutWalksThreeAndHandsTheOthersOverAsSkips() throws {
        let store = makeStore()
        let flow = try makeShortFlow(store)
        let walked = flow.exercises.map(\.pattern)
        let omitted = Set(flow.omitted.map(\.pattern))
        XCTAssertEqual(walked.count, 3)
        XCTAssertEqual(omitted, Set(flow.session.exercises.map(\.pattern)).subtracting(walked))
        let before = positions(store, Pattern.allCases)

        walk(flow)
        XCTAssertEqual(flow.notTrained, omitted, "what the rating screen lists as skipped")
        XCTAssertTrue(store.engineState.counter == 0, "nothing is settled before the rating")
        _ = flow.rate(.plan)

        XCTAssertEqual(store.engineState.counter, 1, "a short workout is a workout")
        XCTAssertEqual(positions(store, omitted), before.filter { omitted.contains($0.key) },
                       "a movement left out stays where it was")
        for pattern in walked {
            XCTAssertNotEqual(store.engineState.position(pattern), before[pattern], "\(pattern.rawValue) was trained")
        }
        let record = try XCTUnwrap(store.records.last)
        XCTAssertEqual(record.skipped, omitted)
        XCTAssertEqual(record.exercises, flow.session.exercises, "the journal keeps the whole session")
        XCTAssertNil(record.interrupted)
        XCTAssertNil(store.pendingWorkout)
        XCTAssertNotEqual(store.nextSession.exercises.map(\.pattern), flow.session.exercises.map(\.pattern),
                          "and the rotation moves on")
    }

    /// The warm-up's last move prepares the first movement the workout walks.
    /// A short workout can leave the session's first movement out, and a
    /// lead-in for a movement left out would prepare nothing that follows.
    func testTheWarmUpLeadsIntoTheFirstMovementWalked() throws {
        let store = makeStore()
        let patterns = store.nextSession.exercises.map(\.pattern)
        let opening = try XCTUnwrap(patterns.first { Warmup.leadIn(for: $0) != Warmup.leadIn(for: patterns[0]) },
                                    "the premise: a movement of the session with a lead-in of its own")
        let flow = makeFlow(store, short: Array(patterns.drop { $0 != opening }))
        XCTAssertEqual(flow.exercises.first?.pattern, opening)
        XCTAssertEqual(flow.warmupMoves.last?.id, Warmup.leadIn(for: opening))
    }

    /// A set and a movement skipped inside the short workout are the skips
    /// they always are, beside the three that were never in it.
    func testSkipsInsideAShortWorkoutLandBesideTheOmitted() throws {
        let store = makeStore()
        let flow = try makeShortFlow(store)
        let omitted = Set(flow.omitted.map(\.pattern))
        let (short, left) = (flow.exercises[0].pattern, flow.exercises[1].pattern)
        let before = positions(store, Pattern.allCases)
        flow.declineWarmup()
        flow.skipSet()
        flow.exIndex = 1
        flow.setIndex = 0
        flow.leaveExercise()
        XCTAssertEqual(flow.skippedPatterns, [left], "only what a person skipped")
        walk(flow)
        _ = flow.rate(.plan)

        let record = try XCTUnwrap(store.records.last)
        XCTAssertEqual(record.skipped, omitted.union([left]))
        XCTAssertEqual(record.setsSkipped, [short: 1])
        XCTAssertEqual(store.engineState.position(short).cut, 1, "the skipped set lands after the rating")
        XCTAssertEqual(positions(store, omitted.union([left])),
                       before.filter { omitted.contains($0.key) || $0.key == left })
    }

    /// Nobody has done anything yet: "Exit" must not ask, and Today must not
    /// offer an empty workout back.
    func testBeingShortIsNotProgress() throws {
        let store = makeStore()
        let flow = try makeShortFlow(store)
        XCTAssertFalse(flow.hasProgress)
        flow.declineWarmup()
        XCTAssertFalse(flow.hasProgress)
        XCTAssertEqual(try XCTUnwrap(store.pendingWorkout).hasProgress, false)
        XCTAssertNil(store.resumableWorkout(now: clock))
        flow.completeSet()
        XCTAssertTrue(flow.hasProgress)
        XCTAssertNotNil(store.resumableWorkout(now: clock))
    }

    func testTheMinutesLeftCountTheThree() throws {
        let store = makeStore()
        let flow = try makeShortFlow(store)
        XCTAssertEqual(flow.planMinutesLeft, ShortWorkout.minutes(of: flow.session, plan: flow.exercises.map(\.pattern)),
                       "the number on the button that started it")
        flow.declineWarmup()
        XCTAssertEqual(flow.minutesLeft,
                       SessionAhead.minutes(of: flow.exercises, ends: flow.session.cooldownMin))
        XCTAssertLessThan(try XCTUnwrap(flow.minutesLeft),
                          SessionAhead.minutes(of: flow.session.exercises, ends: flow.session.cooldownMin))
    }

    func testFinishNowInAShortWorkoutSkipsTheRestOfTheThree() throws {
        let store = makeStore()
        let flow = try makeShortFlow(store)
        flow.declineWarmup()
        for _ in 0..<flow.totalSets {
            flow.completeSet()
            flow.skipRest()
        }
        flow.finishNow()
        XCTAssertEqual(flow.skippedPatterns, Set(flow.exercises.dropFirst().map(\.pattern)))
        XCTAssertEqual(flow.notTrained.count, 5)
    }

    // MARK: - The snapshot

    func testAShortWorkoutComesBackShortWhoeverOpensIt() throws {
        let store = makeStore()
        let first = try makeShortFlow(store)
        first.declineWarmup()
        first.completeSet()

        let relaunched = makeStore()
        let snapshot = try XCTUnwrap(relaunched.resumableWorkout(now: clock))
        XCTAssertEqual(snapshot.shortPlan, first.exercises.map(\.pattern))
        let flow = makeFlow(relaunched, resume: snapshot)
        XCTAssertEqual(flow.exercises, first.exercises)
        XCTAssertEqual(flow.phase, .rest(seconds: 60))
        walk(flow)
        _ = flow.rate(.plan)
        XCTAssertEqual(relaunched.records.last?.skipped, Set(first.omitted.map(\.pattern)))
    }

    /// The key the Android port mirrors, and its absence: a full workout
    /// writes none, and a snapshot without it is a full workout.
    func testOnlyAShortWorkoutWritesTheKey() throws {
        func json(_ flow: WorkoutSession, _ store: AppStore) throws -> [String: Any] {
            flow.declineWarmup()
            flow.completeSet()
            let data = try JSONEncoder().encode(try XCTUnwrap(store.pendingWorkout))
            return try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        }
        let store = makeStore()
        let short = try makeShortFlow(store)
        var written = try json(short, store)
        XCTAssertEqual(written["shortPlan"] as? [String], short.exercises.map(\.pattern.rawValue))

        written["shortPlan"] = nil
        let old = try JSONDecoder().decode(WorkoutSnapshot.self, from: JSONSerialization.data(withJSONObject: written))
        XCTAssertNil(old.shortPlan)
        XCTAssertEqual(makeFlow(store, resume: old).exercises.count, 6)

        let full = makeStore(storageURL: tempURL.appendingPathExtension("full"))
        defer { try? FileManager.default.removeItem(at: tempURL.appendingPathExtension("full")) }
        XCTAssertNil(try json(makeFlow(full), full)["shortPlan"])
    }

    /// Off disk the list can be anything, and so can the index into it. Both
    /// readers — the flow and the settlement — survive every pair.
    func testAHostileShortPlanNeitherTrapsNorLosesTheWorkout() throws {
        let store = makeStore()
        let first = makeFlow(store)
        first.declineWarmup()
        first.completeSet()
        let written = try XCTUnwrap(store.pendingWorkout)
        let all = first.session.exercises.map(\.pattern)
        for plan in [[], [.pullBar], [all[0], all[0]], [all[5], .pullBar, all[5]], all] as [[Pattern]] {
            for index in [Int.min, 0, 2, 5, Int.max] {
                var snapshot = written
                snapshot.shortPlan = plan
                snapshot.exIndex = index
                let flow = makeFlow(store, resume: snapshot)
                XCTAssertTrue(flow.exercises.indices.contains(flow.exIndex), "\(plan), \(index)")
                XCTAssertEqual(flow.exercises.count + flow.omitted.count, 6)
                let settled = WorkoutSessionStore.settlement(of: snapshot, in: first.session)
                XCTAssertTrue(settled.skipped.isSuperset(of: flow.omitted.map(\.pattern)), "\(plan), \(index)")
            }
        }
    }

    // MARK: - A short workout nobody came back to

    func testAForgottenShortWorkoutIsSettledAsTheThree() throws {
        let store = makeStore()
        let flow = try makeShortFlow(store)
        let before = positions(store, Pattern.allCases)
        flow.declineWarmup()
        // Two movements done in full, left in the rest before the third.
        for _ in 0..<2 {
            while !flow.isLastSet { flow.completeSet(); flow.skipRest() }
            flow.completeSet()
            if flow.phase == .exerciseSummary { flow.leaveExerciseSummary() }
            if flow.exIndex == 0 { flow.skipRest() }
        }
        XCTAssertEqual(flow.exIndex, 1)
        let savedAt = try XCTUnwrap(store.pendingWorkout).savedAt

        XCTAssertTrue(store.settleAbandonedWorkout(now: savedAt + WorkoutSessionStore.forgottenAfter))
        let record = try XCTUnwrap(store.records.last)
        let trained = Set(flow.exercises.prefix(2).map(\.pattern))
        XCTAssertEqual(record.skipped, Set(flow.session.exercises.map(\.pattern)).subtracting(trained))
        XCTAssertNil(record.interrupted)
        XCTAssertNil(record.setsSkipped)
        for pattern in trained {
            XCTAssertNotEqual(store.engineState.position(pattern), before[pattern], "\(pattern.rawValue) was trained")
        }
    }

    /// The other end of the index: past the third movement everything is
    /// behind, and the three left out are still nobody's achievement.
    func testAShortWorkoutLeftOnItsRatingSkipsOnlyTheOmitted() throws {
        let store = makeStore()
        let flow = try makeShortFlow(store)
        walk(flow)
        let snapshot = try XCTUnwrap(store.pendingWorkout)
        let settled = WorkoutSessionStore.settlement(of: snapshot, in: flow.session)
        XCTAssertEqual(settled.skipped, Set(flow.omitted.map(\.pattern)))
    }
}
