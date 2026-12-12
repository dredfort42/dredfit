//
//  Port of ios/DredfitTests/ShortWorkoutTests.swift: the short workout's
//  choice of movements. The rule is a pure function of the session and the
//  state, so it is checked over every counter rather than by example — and
//  the claim it was chosen for, that nothing starves on short workouts alone,
//  is checked by running them.
//

package com.dredfit

import com.dredfit.core.Dose
import com.dredfit.core.Engine
import com.dredfit.core.EngineState
import com.dredfit.core.FeedbackResult
import com.dredfit.core.Library
import com.dredfit.core.Pattern
import com.dredfit.core.cutMax
import com.dredfit.core.estimatedMin
import com.dredfit.core.generateSession
import com.dredfit.core.rotationWindow
import com.dredfit.core.roundedAwayFromZero
import com.dredfit.core.setCut
import com.dredfit.store.nextSession
import com.dredfit.workout.ShortWorkout
import java.time.Duration
import java.time.Instant
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class ShortWorkoutTest : AppStoreTestCase() {

    private fun state(counter: Int, hasBar: Boolean = false, dose: Map<Pattern, Int> = emptyMap()): EngineState =
        EngineState.initial.also {
            it.counter = counter
            it.hasBar = hasBar
            it.doses.putAll(dose)
        }

    private fun plan(state: EngineState): List<Pattern> =
        assertNotNull(ShortWorkout.plan(Engine.generateSession(state), state),
                      "counter ${state.counter} offers no short version")

    /** The slot that is neither the pull nor the anchor. */
    private fun laggard(state: EngineState): Pattern? {
        val anchor = Engine.rotationWindow(state.counter).first()
        return plan(state).firstOrNull { it !in Pattern.pullSide && it != anchor }
    }

    // MARK: - The three slots

    @Test
    fun threeOfTheSessionInItsOwnOrderWithThePullAndTheAnchor() {
        for (hasBar in listOf(false, true)) for (counter in 0 until 16) {
            val state = state(counter, hasBar)
            val trained = Engine.generateSession(state).exercises.map { it.pattern }
            val chosen = plan(state)
            assertEquals(3, chosen.size)
            assertEquals(trained.filter { it in chosen }, chosen, "the session's own order")
            // The branch the session took: with the bar on, the odd sessions
            // pull vertically.
            val pull = if (hasBar && counter % 2 == 1) Pattern.pullBar else Pattern.pull
            assertTrue(pull in chosen, "counter $counter, bar $hasBar: the pull is never left out")
            assertTrue(Engine.rotationWindow(counter).first() in chosen, "counter $counter: the anchor is always trained")
        }
    }

    /** Whoever has the fewest steps behind them, wherever they stand in the
     *  window — and never the one with the most. */
    @Test
    fun theLaggardIsTheMovementWithTheLeastProgress() {
        for (counter in 0 until 8) {
            for (behind in Engine.rotationWindow(counter).drop(1)) {
                val state = state(counter)
                for (pattern in Pattern.allCases) if (pattern != behind) state.vars[pattern] = 2
                assertEquals(behind, laggard(state), "counter $counter")
            }
        }
    }

    /** One step of the dose is enough: the measure is the growth events, not
     *  the variation alone. */
    @Test
    fun oneStepOfTheDoseDecidesTheLaggard() {
        for (counter in 0 until 8) {
            for (behind in Engine.rotationWindow(counter).drop(1)) {
                val dose = (Pattern.allCases - behind).associateWith {
                    val grid = Dose.grid(Library.unit(it, 1))
                    grid.min + grid.step
                }
                assertEquals(behind, laggard(state(counter, dose = dose)), "counter $counter")
            }
        }
    }

    @Test
    fun aTieGoesToTheOneTheRotationReachesFirst() {
        var differsFromSessionOrder = false
        for (counter in 0 until 8) {
            val window = Engine.rotationWindow(counter)
            assertEquals(window[1], laggard(state(counter)), "counter $counter: a clean start ties everywhere")
            val inSessionOrder = Pattern.ordered.first { it in window.drop(1) }
            if (inSessionOrder != window[1]) differsFromSessionOrder = true
        }
        assertTrue(differsFromSessionOrder, "or the two orders could not be told apart here")
    }

    @Test
    fun theChoiceIsAFunctionOfTheStateAlone() {
        val state = state(5, dose = mapOf(Pattern.squat to 9, Pattern.calf to 6))
        val first = plan(state)
        repeat(20) { assertEquals(first, plan(state)) }
    }

    @Test
    fun nothingToShortenInASessionOfThreeOrFewer() {
        val six = Engine.generateSession(EngineState.initial)
        // The very three a short version would pick, so nothing but the count
        // can refuse them.
        val three = plan(EngineState.initial)
        for (count in listOf(0, 1, 3)) {
            val small = six.copy(exercises = six.exercises.filter { it.pattern in three.take(count) })
            assertEquals(count, small.exercises.size)
            assertNull(ShortWorkout.plan(small, EngineState.initial), "$count movements")
        }
    }

    // MARK: - What the anchor is for

    /** Nothing but short workouts, completed and rated through the store,
     *  from every point of the rotation and from uneven ladders: any eight in
     *  a row train every movement. "Pull and the two lowest" fails exactly
     *  this. */
    @Test
    fun eightShortWorkoutsInARowTrainEveryMovement() {
        for (hasBar in listOf(false, true)) {
            val expected = (if (hasBar) Pattern.allCases else Pattern.ordered).toSet()
            for (start in 0 until 8) {
                val store = makeStore(tempDir.resolve("$hasBar-$start.json"))
                store.update { state ->
                    state.copy(engineState = state.engineState.copy().also {
                        it.counter = start
                        it.hasBar = hasBar
                        // Three strong movements, far enough ahead that sixteen
                        // sessions do not let the rest catch up with them.
                        for (strong in listOf(Pattern.squat, Pattern.pushH, Pattern.hinge)) it.vars[strong] = 4
                    })
                }
                val trained = mutableListOf<Set<Pattern>>()
                var day = Instant.ofEpochSecond(1_900_000_000)
                for (workout in 0 until 16) {
                    val session = store.nextSession
                    val plan = assertNotNull(ShortWorkout.plan(session, store.engineState))
                    store.completeWorkout(session = session,
                                          result = if (workout % 4 == 3) FeedbackResult.less else FeedbackResult.plan,
                                          skipped = ShortWorkout.omitted(session, plan).map { it.pattern }.toSet(),
                                          date = day)
                    trained += plan.toSet()
                    day = day.plus(Duration.ofDays(2))
                }
                assertEquals(start + 16, store.engineState.counter, "every one of them counted")
                for (first in 0..8) {
                    assertEquals(expected, trained.subList(first, first + 8).flatten().toSet(),
                                 "bar $hasBar, from counter $start, workouts $first…")
                }
            }
        }
    }

    // MARK: - The length on the button

    @Test
    fun theLengthIsTheEnginesEstimateOverTheThreeWithBothBlocks() {
        val session = Engine.generateSession(EngineState.initial)
        val chosen = plan(EngineState.initial)
        val three = session.exercises.filter { it.pattern in chosen }
        val minutes = ShortWorkout.minutes(session, chosen)
        val full = roundedAwayFromZero(session.estimatedTotalMin).toInt()
        assertEquals(roundedAwayFromZero(Engine.estimatedMin(exercises = three)).toInt(), minutes)
        assertTrue(minutes < full)
        assertEquals(full, ShortWorkout.minutes(session, null), "the same arithmetic as the plan's own number")
    }

    /** "About 16 minutes at its shortest" — "How it works", the Play listing
     *  and the site all say it. The sweep over the whole library is
     *  scripts/session_floor; the first workout is where it finds the
     *  minimum. */
    @Test
    fun theShortestShortWorkoutIsTheNumberTheTextsName() {
        var floored = EngineState.initial
        for (pattern in Pattern.allCases) {
            floored = Engine.setCut(state = floored, pattern = pattern,
                                    cut = Engine.cutMax(sets = floored.position(pattern).sets))
        }
        assertEquals(16, ShortWorkout.minutes(Engine.generateSession(floored), plan(EngineState.initial)))
    }

    // MARK: - The list off disk

    @Test
    fun aPlanOnlyEverPicksFromTheSession() {
        val session = Engine.generateSession(EngineState.initial)
        val all = session.exercises.map { it.pattern }
        fun walked(plan: List<Pattern>?) = ShortWorkout.exercises(session, plan).map { it.pattern }
        assertEquals(all, walked(null))
        assertEquals(all, walked(emptyList()), "an empty list is no short version")
        assertEquals(all, walked(listOf(Pattern.pullBar)), "nor is one made of movements this session does not have")
        assertEquals(all.filter { it == Pattern.pull || it == all[0] },
                     walked(listOf(Pattern.pull, Pattern.pull, Pattern.pullBar, all[0])),
                     "a duplicate and a stranger change nothing, and the session keeps its order")
        assertTrue(ShortWorkout.omitted(session, emptyList()).isEmpty())
        assertEquals(all.drop(3), ShortWorkout.omitted(session, all.take(3)).map { it.pattern })
    }
}
