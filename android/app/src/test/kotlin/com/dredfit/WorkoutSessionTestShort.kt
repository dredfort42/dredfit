//
//  Port of ios/DredfitTests/WorkoutSessionTests+Short.swift: the short
//  workout through the flow — three movements walked, the other three handed
//  over as skips, and nothing else about the flow different.
//

package com.dredfit

import com.dredfit.core.FeedbackResult
import com.dredfit.core.Pattern
import com.dredfit.core.Position
import com.dredfit.journal.WorkoutSnapshot
import com.dredfit.store.AppStore
import com.dredfit.store.nextSession
import com.dredfit.store.resumableWorkout
import com.dredfit.store.settleAbandonedWorkout
import com.dredfit.workout.SessionAhead
import com.dredfit.workout.ShortWorkout
import com.dredfit.workout.Warmup
import com.dredfit.workout.WorkoutSession
import com.dredfit.workout.WorkoutSession.Phase
import com.dredfit.workout.WorkoutSessionStore
import com.dredfit.workout.completeSet
import com.dredfit.workout.declineCooldown
import com.dredfit.workout.declineWarmup
import com.dredfit.workout.finishNow
import com.dredfit.workout.hasProgress
import com.dredfit.workout.leaveExercise
import com.dredfit.workout.leaveExerciseSummary
import com.dredfit.workout.minutesLeft
import com.dredfit.workout.notTrained
import com.dredfit.workout.planMinutesLeft
import com.dredfit.workout.skipRest
import com.dredfit.workout.skipSet
import com.dredfit.workout.warmupMoves
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonArray
import java.nio.file.Files
import java.nio.file.Paths
import java.nio.file.StandardCopyOption
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlin.test.fail

class WorkoutSessionTestShort : WorkoutSessionTestCase() {

    private fun makeShortFlow(store: AppStore): WorkoutSession =
        makeFlow(store, short = assertNotNull(ShortWorkout.plan(store.nextSession, store.engineState)))

    /** Every set done, every block declined, up to the rating. */
    private fun walk(flow: WorkoutSession) {
        repeat(200) {
            when (flow.phase) {
                Phase.WarmupIntro -> flow.declineWarmup()
                Phase.Work -> flow.completeSet()
                is Phase.Rest -> flow.skipRest()
                Phase.ExerciseSummary -> flow.leaveExerciseSummary()
                Phase.CooldownIntro -> flow.declineCooldown()
                Phase.Feedback -> return
                else -> fail("${flow.phase} is not on this walk")
            }
        }
        fail("the walk never reached the rating")
    }

    private fun positions(store: AppStore, patterns: Collection<Pattern>): Map<Pattern, Position> =
        patterns.associateWith { store.engineState.position(it) }

    /** The warm-up's last move prepares the first movement the workout walks,
     *  which a short workout can make another than the session's. */
    @Test
    fun theWarmUpLeadsIntoTheFirstMovementWalked() {
        val store = makeStore()
        val patterns = store.nextSession.exercises.map { it.pattern }
        val opening = assertNotNull(patterns.firstOrNull { Warmup.leadIn(it) != Warmup.leadIn(patterns[0]) },
                                    "the premise: a movement of the session with a lead-in of its own")
        val flow = makeFlow(store, short = patterns.dropWhile { it != opening })
        assertEquals(opening, flow.exercises.first().pattern)
        assertEquals(Warmup.leadIn(opening), flow.warmupMoves.last().id)
    }

    @Test
    fun aShortWorkoutWalksThreeAndHandsTheOthersOverAsSkips() {
        val store = makeStore()
        val flow = makeShortFlow(store)
        val walked = flow.exercises.map { it.pattern }
        val omitted = flow.omitted.map { it.pattern }.toSet()
        assertEquals(3, walked.size)
        assertEquals(flow.session.exercises.map { it.pattern }.toSet() - walked.toSet(), omitted)
        val before = positions(store, Pattern.allCases)

        walk(flow)
        assertEquals(omitted, flow.notTrained, "what the rating screen lists as skipped")
        assertEquals(0, store.engineState.counter, "nothing is settled before the rating")
        flow.rate(FeedbackResult.plan)

        assertEquals(1, store.engineState.counter, "a short workout is a workout")
        assertEquals(before.filterKeys { it in omitted }, positions(store, omitted),
                     "a movement left out stays where it was")
        for (pattern in walked) {
            assertNotEquals(before[pattern], store.engineState.position(pattern), "${pattern.rawValue} was trained")
        }
        val record = store.records.last()
        assertEquals(omitted, record.skipped)
        assertEquals(flow.session.exercises, record.exercises, "the journal keeps the whole session")
        assertNull(record.interrupted)
        assertNull(store.pendingWorkout)
        assertNotEquals(flow.session.exercises.map { it.pattern }, store.nextSession.exercises.map { it.pattern },
                        "and the rotation moves on")
    }

    /** A set and a movement skipped inside the short workout are the skips
     *  they always are, beside the three that were never in it. */
    @Test
    fun skipsInsideAShortWorkoutLandBesideTheOmitted() {
        val store = makeStore()
        val flow = makeShortFlow(store)
        val omitted = flow.omitted.map { it.pattern }.toSet()
        val short = flow.exercises[0].pattern
        val left = flow.exercises[1].pattern
        val before = positions(store, Pattern.allCases)
        flow.declineWarmup()
        flow.skipSet()
        flow.exIndex = 1
        flow.setIndex = 0
        flow.leaveExercise()
        assertEquals(setOf(left), flow.skippedPatterns, "only what a person skipped")
        walk(flow)
        flow.rate(FeedbackResult.plan)

        val record = store.records.last()
        assertEquals(omitted + left, record.skipped)
        assertEquals(mapOf(short to 1), record.setsSkipped)
        assertEquals(1, store.engineState.position(short).cut, "the skipped set lands after the rating")
        assertEquals(before.filterKeys { it in omitted || it == left }, positions(store, omitted + left))
    }

    /** Nobody has done anything yet: "Exit" must not ask, and Today must not
     *  offer an empty workout back. */
    @Test
    fun beingShortIsNotProgress() {
        val store = makeStore()
        val flow = makeShortFlow(store)
        assertFalse(flow.hasProgress)
        flow.declineWarmup()
        assertFalse(flow.hasProgress)
        assertEquals(false, store.pendingWorkout?.hasProgress)
        assertNull(store.resumableWorkout(now = clock))
        flow.completeSet()
        assertTrue(flow.hasProgress)
        assertNotNull(store.resumableWorkout(now = clock))
    }

    @Test
    fun theMinutesLeftCountTheThree() {
        val store = makeStore()
        val flow = makeShortFlow(store)
        assertEquals(ShortWorkout.minutes(flow.session, flow.exercises.map { it.pattern }), flow.planMinutesLeft,
                     "the number on the button that started it")
        flow.declineWarmup()
        assertEquals(SessionAhead.minutes(flow.exercises, ends = flow.session.cooldownMin), flow.minutesLeft)
        assertTrue(assertNotNull(flow.minutesLeft) <
                       SessionAhead.minutes(flow.session.exercises, ends = flow.session.cooldownMin))
    }

    @Test
    fun finishNowInAShortWorkoutSkipsTheRestOfTheThree() {
        val flow = makeShortFlow(makeStore())
        flow.declineWarmup()
        repeat(flow.totalSets) {
            flow.completeSet()
            flow.skipRest()
        }
        flow.finishNow()
        assertEquals(flow.exercises.drop(1).map { it.pattern }.toSet(), flow.skippedPatterns)
        assertEquals(5, flow.notTrained.size)
    }

    // MARK: - The snapshot

    @Test
    fun aShortWorkoutComesBackShortWhoeverOpensIt() {
        val first = makeShortFlow(makeStore())
        first.declineWarmup()
        first.completeSet()
        // The file itself, for the Swift probe: swift-backup-probe's README
        // has the command that reads it back.
        val out = Paths.get("build", "cross-platform", "android-state-short.json")
        Files.createDirectories(out.parent)
        Files.copy(tempPath, out, StandardCopyOption.REPLACE_EXISTING)

        val relaunched = makeStore()
        val snapshot = assertNotNull(relaunched.resumableWorkout(now = clock))
        assertEquals(first.exercises.map { it.pattern }, snapshot.shortPlan)
        val flow = makeFlow(relaunched, resume = snapshot)
        assertEquals(first.exercises, flow.exercises)
        assertEquals(Phase.Rest(60), flow.phase)
        walk(flow)
        flow.rate(FeedbackResult.plan)
        assertEquals(first.omitted.map { it.pattern }.toSet(), relaunched.records.last().skipped)
    }

    /** The key iOS writes, and its absence: a full workout writes none, and a
     *  snapshot without it is a full workout. */
    @Test
    fun onlyAShortWorkoutWritesTheKey() {
        fun json(flow: WorkoutSession, store: AppStore): JsonObject {
            flow.declineWarmup()
            flow.completeSet()
            return assertNotNull(store.pendingWorkout).toJson()
        }
        val store = makeStore()
        val short = makeShortFlow(store)
        val written = json(short, store)
        assertEquals(short.exercises.map { JsonPrimitive(it.pattern.rawValue) },
                     assertNotNull(written["shortPlan"]).jsonArray.toList())

        val old = WorkoutSnapshot.fromJson(JsonObject(written - "shortPlan"))
        assertNull(old.shortPlan)
        assertEquals(6, makeFlow(store, resume = old).exercises.size)

        val full = makeStore(tempDir.resolve("full.json"))
        assertNull(json(makeFlow(full), full)["shortPlan"])
    }

    /** Off disk the list can be anything, and so can the index into it. Both
     *  readers — the flow and the settlement — survive every pair. */
    @Test
    fun aHostileShortPlanNeitherCrashesNorLosesTheWorkout() {
        val store = makeStore()
        val first = makeFlow(store)
        first.declineWarmup()
        first.completeSet()
        val written = assertNotNull(store.pendingWorkout)
        val all = first.session.exercises.map { it.pattern }
        val plans = listOf(emptyList(), listOf(Pattern.pullBar), listOf(all[0], all[0]),
                           listOf(all[5], Pattern.pullBar, all[5]), all)
        for (plan in plans) for (index in listOf(Int.MIN_VALUE, 0, 2, 5, Int.MAX_VALUE)) {
            val snapshot = written.copy(shortPlan = plan, exIndex = index)
            val flow = makeFlow(store, resume = snapshot)
            assertTrue(flow.exIndex in flow.exercises.indices, "$plan, $index")
            assertEquals(6, flow.exercises.size + flow.omitted.size)
            val settled = WorkoutSessionStore.settlement(snapshot, first.session)
            assertTrue(settled.skipped.containsAll(flow.omitted.map { it.pattern }), "$plan, $index")
        }
    }

    // MARK: - A short workout nobody came back to

    @Test
    fun aForgottenShortWorkoutIsSettledAsTheThree() {
        val store = makeStore()
        val flow = makeShortFlow(store)
        val before = positions(store, Pattern.allCases)
        flow.declineWarmup()
        // Two movements done in full, left in the rest before the third.
        repeat(2) {
            while (!flow.isLastSet) { flow.completeSet(); flow.skipRest() }
            flow.completeSet()
            if (flow.phase == Phase.ExerciseSummary) flow.leaveExerciseSummary()
            if (flow.exIndex == 0) flow.skipRest()
        }
        assertEquals(1, flow.exIndex)
        val savedAt = assertNotNull(store.pendingWorkout).savedAt

        assertTrue(store.settleAbandonedWorkout(now = savedAt.plus(WorkoutSessionStore.forgottenAfter)))
        val record = store.records.last()
        val trained = flow.exercises.take(2).map { it.pattern }.toSet()
        assertEquals(flow.session.exercises.map { it.pattern }.toSet() - trained, record.skipped)
        assertNull(record.interrupted)
        assertNull(record.setsSkipped)
        for (pattern in trained) {
            assertNotEquals(before[pattern], store.engineState.position(pattern), "${pattern.rawValue} was trained")
        }
    }

    /** The other end of the index: past the third movement everything is
     *  behind, and the three left out are still nobody's achievement. */
    @Test
    fun aShortWorkoutLeftOnItsRatingSkipsOnlyTheOmitted() {
        val store = makeStore()
        val flow = makeShortFlow(store)
        walk(flow)
        val settled = WorkoutSessionStore.settlement(assertNotNull(store.pendingWorkout), flow.session)
        assertEquals(flow.omitted.map { it.pattern }.toSet(), settled.skipped)
    }
}
