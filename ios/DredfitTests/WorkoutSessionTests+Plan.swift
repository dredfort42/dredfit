import XCTest
import DredfitCore
@testable import Dredfit

/// What the plan sheet says: the status of every exercise in every phase, and
/// the minutes on the screens whose header says none.
extension WorkoutSessionTests {

    private func statuses(_ flow: WorkoutSession) -> [PlanStatus] {
        flow.exercises.indices.map(flow.planStatus)
    }

    private func status(_ index: Int, _ phase: WorkoutSession.Phase, onLastSet: Bool = false,
                        skipped: Bool = false) -> PlanStatus {
        .of(index, exIndex: 1, phase: phase, onLastSet: onLastSet, skipped: skipped)
    }

    /// Standing on the second exercise: the one before, itself, the one after.
    func testTheStatusOfEveryExerciseInEveryPhase() {
        func three(_ phase: WorkoutSession.Phase, onLastSet: Bool = false) -> [PlanStatus] {
            (0...2).map { status($0, phase, onLastSet: onLastSet) }
        }
        for phase in [WorkoutSession.Phase.warmupIntro, .warmup] {
            XCTAssertEqual(three(phase), [.ahead, .ahead, .ahead])
        }
        XCTAssertEqual(three(.work), [.done, .now, .ahead])
        XCTAssertEqual(three(.work, onLastSet: true), [.done, .now, .ahead], "its last set is still it")
        XCTAssertEqual(three(.rest(seconds: 60)), [.done, .now, .ahead], "between its sets")
        XCTAssertEqual(three(.rest(seconds: 60), onLastSet: true), [.done, .done, .ahead],
                       "the rest after its last set leads into the next movement")
        XCTAssertEqual(three(.exerciseSummary, onLastSet: true), [.done, .done, .ahead])
        for phase in [WorkoutSession.Phase.cooldownIntro, .cooldown, .feedback, .milestone([])] {
            XCTAssertEqual(three(phase, onLastSet: true), [.done, .done, .done])
        }
    }

    func testASkippedExerciseIsSkippedWhereverTheWorkoutStands() {
        for phase in [WorkoutSession.Phase.work, .rest(seconds: 60), .cooldownIntro, .cooldown] {
            XCTAssertEqual(status(0, phase, skipped: true), .skipped)
        }
    }

    /// The same marks off a live flow: they follow it.
    func testTheMarksFollowTheFlow() {
        let flow = makeFlow(makeStore())
        XCTAssertEqual(statuses(flow), Array(repeating: .ahead, count: 6))
        flow.declineWarmup()
        XCTAssertEqual(statuses(flow).prefix(2), [.now, .ahead])
        flow.leaveExercise()
        XCTAssertEqual(statuses(flow).prefix(3), [.skipped, .now, .ahead])
        while !flow.isLastSet { flow.completeSet(); flow.skipRest() }
        flow.completeSet()
        XCTAssertEqual(statuses(flow).prefix(3), [.skipped, .done, .ahead])
        flow.skipRest()
        XCTAssertEqual(statuses(flow).prefix(3), [.skipped, .done, .now])
    }

    /// From the announced length down to nothing, with no gap on the way and
    /// the header's own number wherever it has one.
    func testTheMinutesNeverHideAndNeverGrow() throws {
        let flow = makeFlow(makeStore())
        var last = Int(flow.session.estimatedTotalMin.rounded())
        XCTAssertEqual(flow.planMinutesLeft, last, "the offer stands before the whole plan")

        func step(_ place: String) throws {
            let minutes = try XCTUnwrap(flow.planMinutesLeft, place)
            XCTAssertLessThanOrEqual(minutes, last, place)
            if let header = flow.minutesLeft { XCTAssertEqual(minutes, header, place) }
            last = minutes
        }
        flow.beginWarmup()
        try step("the warm-up")
        let warmupStart = last
        XCTAssertNil(flow.minutesLeft, "the header still leaves the warm-up out")
        for move in 1..<flow.warmupMoves.count {
            flow.skipPosition(of: .warmup)
            try step("the warm-up, move \(move)")
        }
        let warmupEnd = last
        XCTAssertLessThan(warmupEnd, warmupStart, "the block gets shorter as it is walked")
        flow.skipPosition(of: .warmup)
        XCTAssertEqual(flow.phase, .work)
        try step("the work")
        XCTAssertLessThan(last, warmupEnd, "the block's last minute went with it")
        while !flow.isLastExercise {
            flow.leaveExercise()
            try step("exercise \(flow.exIndex)")
        }
    }

    func testTheCoolDownsOfferSaysItsOwnLength() {
        let flow = makeFlow(makeStore())
        flow.declineWarmup()
        flow.completeSet()
        flow.skipRest()
        flow.exIndex = 5
        flow.setIndex = flow.totalSets - 1
        flow.completeSet()
        if flow.phase == .exerciseSummary { flow.leaveExerciseSummary() }
        XCTAssertEqual(flow.phase, .cooldownIntro)
        XCTAssertNil(flow.minutesLeft)
        XCTAssertEqual(flow.planMinutesLeft, flow.cooldownIntroMinutes)
        flow.declineCooldown()
        XCTAssertNil(flow.planMinutesLeft, "nothing is left before the rating")
    }

    /// The rest of a hands-free run would start the next plank under the
    /// sheet, and the clock would credit it in full to someone still reading.
    /// The plan holds that rest still and hands it back with the whole
    /// count-in, as the technique sheet does (`freezeRestForTechnique`).
    func testThePlanHoldsTheRestThatStartsAHoldStill() throws {
        let (flow, _) = try holdFlow(.coreAntiExt)
        flow.startHoldExercise()
        run(flow, until: { flow.restStartsTheNextSet })
        run(flow, until: { flow.restClock.remaining == 2 })
        flow.openPlan()
        XCTAssertFalse(flow.restClock.isRunning)
        clock += 300
        flow.tick()
        XCTAssertTrue(flow.restStartsTheNextSet, "nothing ran out under the sheet")
        XCTAssertFalse(flow.holding)

        flow.closePlan()
        XCTAssertFalse(flow.planOpen)
        XCTAssertEqual(flow.restClock.endDate, clock + TimeInterval(BlockPause.reentrySeconds),
                       "the end of this rest starts a plank: not two seconds after the sheet closes")
        run(flow, until: { flow.phase == .work })
        XCTAssertTrue(flow.holding, "the run goes on once the sheet is closed")
    }

    /// Not over a hold under way — its count-in, the hold, the pause between
    /// sides — where the technique button is gone too: the hold would run
    /// out under the sheet and be credited in full. The clock is not touched,
    /// and the sheet opens again once the hold is over.
    func testThePlanStaysShutWhileAHoldIsUnderWay() throws {
        let (flow, _) = try holdFlow(.coreRot)
        flow.startHold()
        for (place, reached) in [("the count-in", { flow.holdCountingIn }),
                                 ("the hold", { flow.holding }),
                                 ("the pause between sides", { flow.holdSwitchPausing })] {
            run(flow, until: reached)
            let ends = { [flow.holdCountInClock, flow.holdClock, flow.holdSwitchClock].map(\.endDate) }
            let before = ends()
            flow.openPlan()
            XCTAssertFalse(flow.planOpen, place)
            XCTAssertEqual(ends(), before, place)
        }
        run(flow, until: { flow.phase != .work })
        flow.openPlan()
        XCTAssertTrue(flow.planOpen, "the rest after it")
    }

    /// The other half: a start that lands with the sheet already up — two
    /// fingers, one on Plan and one on Start, in one pass — starts nothing,
    /// and buys no run either.
    func testNoHoldStartsUnderThePlan() throws {
        let (flow, _) = try holdFlow(.coreAntiExt)
        flow.openPlan()
        flow.startHoldExercise()
        flow.startHold()
        XCTAssertFalse(flow.holdUnderWay)
        XCTAssertFalse(flow.holdAutoRun, "the one tap for the whole run did not land")
        flow.closePlan()
        flow.startHoldExercise()
        XCTAssertTrue(flow.holdCountingIn, "once the sheet is closed it does")
    }

    /// An ordinary rest hands the screen back and waits, so the sheet leaves
    /// it running, as the technique sheet does, and closing it moves nothing.
    func testAnOrdinaryRestRunsOnUnderThePlan() throws {
        let (flow, _) = try holdFlow(.coreAntiExt)
        flow.startHold()
        run(flow, until: { flow.phase != .work })
        XCTAssertFalse(flow.restStartsTheNextSet, "the premise: this rest waits for a tap")
        let end = flow.restClock.endDate
        flow.openPlan()
        XCTAssertNotNil(end)
        XCTAssertEqual(flow.restClock.endDate, end)
        run(flow, until: { flow.phase == .work })
        flow.closePlan()
        XCTAssertEqual(flow.phase, .work)
        XCTAssertFalse(flow.holding || flow.holdCountingIn, "the next set waits for its own tap")
    }

    /// A rest the person paused is still paused when the sheet closes: their
    /// own stop outranks the sheet's.
    func testAPausedRestStaysHeldThroughThePlan() throws {
        let (flow, _) = try holdFlow(.coreAntiExt)
        flow.startHoldExercise()
        run(flow, until: { flow.restStartsTheNextSet })
        flow.toggleBlockPause()
        flow.openPlan()
        clock += 60
        flow.closePlan()
        XCTAssertTrue(flow.blockPause.isHeld)
        XCTAssertFalse(flow.restClock.isRunning)
    }

    /// Both blocks stand still on the second the sheet opened on, and go on
    /// from it when the sheet closes.
    func testThePlanHoldsAWarmUpAndACoolDownStageStill() {
        let flow = makeFlow(makeStore())
        flow.beginWarmup()
        run(flow, for: 10)
        let warmup = (index: flow.warmup.index, remaining: flow.warmup.clock.remaining)
        flow.openPlan()
        XCTAssertFalse(flow.warmup.clock.isRunning)
        clock += 300
        flow.tick()
        XCTAssertEqual(flow.warmup.index, warmup.index, "the warm-up")
        flow.closePlan()
        XCTAssertEqual(flow.warmup.clock.endDate, clock + TimeInterval(warmup.remaining), "the warm-up")

        flow.finishWarmup()
        flow.completeSet()
        flow.skipRest()
        flow.exIndex = 5
        flow.setIndex = flow.totalSets - 1
        flow.completeSet()
        if flow.phase == .exerciseSummary { flow.leaveExerciseSummary() }
        flow.beginCooldown()
        run(flow, for: 10)
        XCTAssertEqual(flow.phase, .cooldown, "the premise")
        let cooldown = (index: flow.cooldown.index, remaining: flow.cooldown.clock.remaining)
        flow.openPlan()
        XCTAssertFalse(flow.cooldown.clock.isRunning)
        clock += 300
        flow.tick()
        XCTAssertEqual(flow.cooldown.index, cooldown.index, "the cool-down")
        flow.closePlan()
        XCTAssertEqual(flow.cooldown.clock.endDate, clock + TimeInterval(cooldown.remaining), "the cool-down")
    }
}
