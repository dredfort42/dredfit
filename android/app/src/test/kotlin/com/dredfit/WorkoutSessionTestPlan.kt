//
//  Port of ios/DredfitTests/WorkoutSessionTests+Plan.swift: what the plan
//  sheet says — the status of every exercise in every phase, and the minutes
//  on the screens whose header says none.
//
//  What the sheet holds still runs through the flow alone, as on iOS; that
//  the beat itself goes on behind the sheet over an ordinary rest is the
//  device suite's (WorkoutPlanSheetTest in androidTest).
//

package com.dredfit

import com.dredfit.core.Pattern
import com.dredfit.core.roundedAwayFromZero
import com.dredfit.workout.BlockPause
import com.dredfit.workout.GuidedBlock
import com.dredfit.workout.PlanStatus
import com.dredfit.workout.WorkoutSession
import com.dredfit.workout.WorkoutSession.Phase
import com.dredfit.workout.beginCooldown
import com.dredfit.workout.beginWarmup
import com.dredfit.workout.closePlan
import com.dredfit.workout.completeSet
import com.dredfit.workout.cooldownIntroMinutes
import com.dredfit.workout.declineCooldown
import com.dredfit.workout.declineWarmup
import com.dredfit.workout.finishWarmup
import com.dredfit.workout.holdUnderWay
import com.dredfit.workout.leaveExercise
import com.dredfit.workout.leaveExerciseSummary
import com.dredfit.workout.minutesLeft
import com.dredfit.workout.openPlan
import com.dredfit.workout.planMinutesLeft
import com.dredfit.workout.planStatus
import com.dredfit.workout.restStartsTheNextSet
import com.dredfit.workout.skipPosition
import com.dredfit.workout.skipRest
import com.dredfit.workout.startHold
import com.dredfit.workout.startHoldExercise
import com.dredfit.workout.toggleBlockPause
import com.dredfit.workout.warmupMoves
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class WorkoutSessionTestPlan : WorkoutSessionTestCase() {

    private fun statuses(flow: WorkoutSession): List<PlanStatus> = flow.exercises.indices.map(flow::planStatus)

    private fun status(index: Int, phase: Phase, onLastSet: Boolean = false, skipped: Boolean = false): PlanStatus =
        PlanStatus.of(index, exIndex = 1, phase = phase, onLastSet = onLastSet, skipped = skipped)

    /** Standing on the second exercise: the one before, itself, the one after. */
    @Test
    fun theStatusOfEveryExerciseInEveryPhase() {
        val (done, now, ahead) = PlanStatus.entries
        fun three(phase: Phase, onLastSet: Boolean = false) = (0..2).map { status(it, phase, onLastSet) }
        for (phase in listOf(Phase.WarmupIntro, Phase.Warmup)) {
            assertEquals(listOf(ahead, ahead, ahead), three(phase))
        }
        assertEquals(listOf(done, now, ahead), three(Phase.Work))
        assertEquals(listOf(done, now, ahead), three(Phase.Work, onLastSet = true), "its last set is still it")
        assertEquals(listOf(done, now, ahead), three(Phase.Rest(60)), "between its sets")
        assertEquals(listOf(done, done, ahead), three(Phase.Rest(60), onLastSet = true),
                     "the rest after its last set leads into the next movement")
        assertEquals(listOf(done, done, ahead), three(Phase.ExerciseSummary, onLastSet = true))
        for (phase in listOf(Phase.CooldownIntro, Phase.Cooldown, Phase.Feedback, Phase.Milestone(emptyList()))) {
            assertEquals(listOf(done, done, done), three(phase, onLastSet = true))
        }
    }

    @Test
    fun aSkippedExerciseIsSkippedWhereverTheWorkoutStands() {
        for (phase in listOf(Phase.Work, Phase.Rest(60), Phase.CooldownIntro, Phase.Cooldown)) {
            assertEquals(PlanStatus.skipped, status(0, phase, skipped = true))
        }
    }

    /** The same marks off a live flow: they follow it. */
    @Test
    fun theMarksFollowTheFlow() {
        val flow = makeFlow(makeStore())
        assertEquals(List(6) { PlanStatus.ahead }, statuses(flow))
        flow.declineWarmup()
        assertEquals(listOf(PlanStatus.now, PlanStatus.ahead), statuses(flow).take(2))
        flow.leaveExercise()
        assertEquals(listOf(PlanStatus.skipped, PlanStatus.now, PlanStatus.ahead), statuses(flow).take(3))
        while (!flow.isLastSet) { flow.completeSet(); flow.skipRest() }
        flow.completeSet()
        assertEquals(listOf(PlanStatus.skipped, PlanStatus.done, PlanStatus.ahead), statuses(flow).take(3))
        flow.skipRest()
        assertEquals(listOf(PlanStatus.skipped, PlanStatus.done, PlanStatus.now), statuses(flow).take(3))
    }

    /** From the announced length down to nothing, with no gap on the way and
     *  the header's own number wherever it has one. */
    @Test
    fun theMinutesNeverHideAndNeverGrow() {
        val flow = makeFlow(makeStore())
        var last = roundedAwayFromZero(flow.session.estimatedTotalMin).toInt()
        assertEquals(last, flow.planMinutesLeft, "the offer stands before the whole plan")

        fun step(place: String) {
            val minutes = assertNotNull(flow.planMinutesLeft, place)
            assertTrue(minutes <= last, "$place: $minutes after $last")
            flow.minutesLeft?.let { assertEquals(it, minutes, place) }
            last = minutes
        }
        flow.beginWarmup()
        step("the warm-up")
        val warmupStart = last
        assertNull(flow.minutesLeft, "the header still leaves the warm-up out")
        for (move in 1 until flow.warmupMoves.size) {
            flow.skipPosition(GuidedBlock.warmup)
            step("the warm-up, move $move")
        }
        val warmupEnd = last
        assertTrue(warmupEnd < warmupStart, "the block gets shorter as it is walked")
        flow.skipPosition(GuidedBlock.warmup)
        assertEquals(Phase.Work, flow.phase)
        step("the work")
        assertTrue(last < warmupEnd, "the block's last minute went with it")
        while (!flow.isLastExercise) {
            flow.leaveExercise()
            step("exercise ${flow.exIndex}")
        }
    }

    @Test
    fun theCoolDownsOfferSaysItsOwnLength() {
        val flow = makeFlow(makeStore())
        flow.declineWarmup()
        flow.completeSet()
        flow.skipRest()
        flow.exIndex = 5
        flow.setIndex = flow.totalSets - 1
        flow.completeSet()
        if (flow.phase == Phase.ExerciseSummary) flow.leaveExerciseSummary()
        assertEquals(Phase.CooldownIntro, flow.phase)
        assertNull(flow.minutesLeft)
        assertEquals(flow.cooldownIntroMinutes, flow.planMinutesLeft)
        flow.declineCooldown()
        assertNull(flow.planMinutesLeft, "nothing is left before the rating")
    }

    /** The rest of a hands-free run would start the next plank under the
     *  sheet, and the clock would credit it in full to someone still reading.
     *  The plan holds that rest still and hands it back with the whole
     *  count-in, as the technique sheet does (`freezeRestForTechnique`). */
    @Test
    fun thePlanHoldsTheRestThatStartsAHoldStill() {
        val (flow, _) = holdFlow(Pattern.coreAntiExt)
        flow.startHoldExercise()
        run(flow) { flow.restStartsTheNextSet }
        run(flow) { flow.restClock.remaining == 2 }
        flow.openPlan()
        assertFalse(flow.restClock.isRunning)
        advance(300)
        flow.tick()
        assertTrue(flow.restStartsTheNextSet, "nothing ran out under the sheet")
        assertFalse(flow.holding)

        flow.closePlan()
        assertFalse(flow.planOpen)
        assertEquals(clock.plusSeconds(BlockPause.reentrySeconds.toLong()), flow.restClock.endDate,
                     "the end of this rest starts a plank: not two seconds after the sheet closes")
        run(flow) { flow.phase == Phase.Work }
        assertTrue(flow.holding, "the run goes on once the sheet is closed")
    }

    /** Not over a hold under way — its count-in, the hold, the pause between
     *  sides — where the technique button is gone too: the hold would run out
     *  under the sheet and be credited in full. The clock is not touched, and
     *  the sheet opens again once the hold is over. */
    @Test
    fun thePlanStaysShutWhileAHoldIsUnderWay() {
        val (flow, _) = holdFlow(Pattern.coreRot)
        flow.startHold()
        for ((place, reached) in listOf<Pair<String, () -> Boolean>>(
            "the count-in" to { flow.holdCountingIn },
            "the hold" to { flow.holding },
            "the pause between sides" to { flow.holdSwitchPausing },
        )) {
            run(flow, done = reached)
            val ends = { listOf(flow.holdCountInClock, flow.holdClock, flow.holdSwitchClock).map { it.endDate } }
            val before = ends()
            flow.openPlan()
            assertFalse(flow.planOpen, place)
            assertEquals(before, ends(), place)
        }
        run(flow) { flow.phase != Phase.Work }
        flow.openPlan()
        assertTrue(flow.planOpen, "the rest after it")
    }

    /** The other half: a start that lands with the sheet already up — two
     *  fingers, one on Plan and one on Start, in one pass — starts nothing,
     *  and buys no run either. */
    @Test
    fun noHoldStartsUnderThePlan() {
        val (flow, _) = holdFlow(Pattern.coreAntiExt)
        flow.openPlan()
        flow.startHoldExercise()
        flow.startHold()
        assertFalse(flow.holdUnderWay)
        assertFalse(flow.holdAutoRun, "the one tap for the whole run did not land")
        flow.closePlan()
        flow.startHoldExercise()
        assertTrue(flow.holdCountingIn, "once the sheet is closed it does")
    }

    /** An ordinary rest hands the screen back and waits, so the sheet leaves
     *  it running, as the technique sheet does, and closing it moves nothing. */
    @Test
    fun anOrdinaryRestRunsOnUnderThePlan() {
        val (flow, _) = holdFlow(Pattern.coreAntiExt)
        flow.startHold()
        run(flow) { flow.phase != Phase.Work }
        assertFalse(flow.restStartsTheNextSet, "the premise: this rest waits for a tap")
        val end = assertNotNull(flow.restClock.endDate)
        flow.openPlan()
        assertEquals(end, flow.restClock.endDate)
        run(flow) { flow.phase == Phase.Work }
        flow.closePlan()
        assertEquals(Phase.Work, flow.phase)
        assertFalse(flow.holding || flow.holdCountingIn, "the next set waits for its own tap")
    }

    /** A rest the person paused is still paused when the sheet closes: their
     *  own stop outranks the sheet's. */
    @Test
    fun aPausedRestStaysHeldThroughThePlan() {
        val (flow, _) = holdFlow(Pattern.coreAntiExt)
        flow.startHoldExercise()
        run(flow) { flow.restStartsTheNextSet }
        flow.toggleBlockPause()
        flow.openPlan()
        advance(60)
        flow.closePlan()
        assertTrue(flow.blockPause.isHeld)
        assertFalse(flow.restClock.isRunning)
    }

    /** Both blocks stand still on the second the sheet opened on, and go on
     *  from it when the sheet closes. */
    @Test
    fun thePlanHoldsAWarmUpAndACoolDownStageStill() {
        val flow = makeFlow(makeStore())
        flow.beginWarmup()
        run(flow, 10)
        val warmupIndex = flow.warmup.index
        val warmupLeft = flow.warmup.clock.remaining
        flow.openPlan()
        assertFalse(flow.warmup.clock.isRunning)
        advance(300)
        flow.tick()
        assertEquals(warmupIndex, flow.warmup.index, "the warm-up")
        flow.closePlan()
        assertEquals(clock.plusSeconds(warmupLeft.toLong()), flow.warmup.clock.endDate, "the warm-up")

        flow.finishWarmup()
        flow.completeSet()
        flow.skipRest()
        flow.exIndex = 5
        flow.setIndex = flow.totalSets - 1
        flow.completeSet()
        if (flow.phase == Phase.ExerciseSummary) flow.leaveExerciseSummary()
        flow.beginCooldown()
        run(flow, 10)
        assertEquals(Phase.Cooldown, flow.phase, "the premise")
        val cooldownIndex = flow.cooldown.index
        val cooldownLeft = flow.cooldown.clock.remaining
        flow.openPlan()
        assertFalse(flow.cooldown.clock.isRunning)
        advance(300)
        flow.tick()
        assertEquals(cooldownIndex, flow.cooldown.index, "the cool-down")
        flow.closePlan()
        assertEquals(clock.plusSeconds(cooldownLeft.toLong()), flow.cooldown.clock.endDate, "the cool-down")
    }
}
