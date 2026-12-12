//
//  The plan inside the workout: opened by its button and by the step bar,
//  over a block, the work and the rest — and an ordinary rest runs on under
//  it (what the sheet holds still is WorkoutSessionTestPlan's); not over a
//  hold under way.
//  Port of the second half of ios/DredfitUITests/DredfitUITests+
//  ShortWorkout.swift; `theWorkoutGoesOnBehindThePlan` is Android's own,
//  because the sheet here is a window over an activity whose beat is told
//  when to stand still (WorkoutBeat.kt), and because the system back exists.
//

package com.dredfit

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.click
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.dredfit.signals.CountdownSounds.Tone
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.time.Instant

@RunWith(AndroidJUnit4::class)
class WorkoutPlanSheetTest : OngoingTestCase() {

    /** The status of every row, top to bottom: the LAST thing each one says. */
    private fun statuses(): List<String> =
        compose.onAllNodes(SemanticsMatcher("a plan row") {
            it.config.getOrNull(SemanticsProperties.TestTag)?.startsWith(AX.workoutPlanRowPrefix) == true
        }).fetchSemanticsNodes().map(::lastWords)

    private fun lastWords(row: SemanticsNode): String =
        row.config.getOrNull(SemanticsProperties.Text)?.lastOrNull()?.text ?: ""

    private val driver get() = WorkoutDriver(this)

    private fun openPlan() = driver.tapUntilGone(AX.workoutPlan) { exists(AX.workoutPlanDone) }

    /** The bar is not a stop of TalkBack's — the button is — so it is found
     *  from the line under it: 10 dp of gap and 4 of bar, and then 6 more,
     *  which only a finger-sized target reaches. */
    private fun tapBar() =
        compose.onAllNodesWithTag(AX.timeLeft)[0].performTouchInput { click(Offset(centerX, -20.dp.toPx())) }

    private fun readPlan(open: () -> Unit = ::openPlan, read: () -> Unit) {
        open()
        compose.waitForIdle()
        read()
        driver.tapUntilGone(AX.workoutPlanDone)
    }

    /** By the button and by the bar, over a block and over the work. */
    @Test
    fun thePlanOpensFromTheWarmUpTheWorkAndTheRest() {
        launch(Seed.Clean, fast = false)
        driver.tapUntilGone(AX.startWorkout)
        await(AX.warmupStart)
        val nothingYet = List(6) { "Ahead" }
        readPlan {
            assertEquals("nothing has started on the warm-up's offer", nothingYet, statuses())
            assertTrue(exists(AX.workoutPlanTimeLeft))
            assertFalse("a full workout leaves nothing out", exists(AX.workoutPlanOmitted))
        }
        driver.tapUntilGone(AX.warmupStart)
        await(AX.skipWarmup)
        readPlan {
            assertEquals("the warm-up is not an exercise", nothingYet, statuses())
            assertTrue(exists(AX.workoutPlanTimeLeft))
        }
        driver.tapUntilGone(AX.skipWarmup) { exists(AX.skipConfirm) }
        driver.tapUntilGone(AX.skipConfirm)

        await(AX.exerciseDone)
        val onTheFirst = listOf("Now") + List(5) { "Ahead" }
        readPlan(open = {
            // `waitUntil` and not a poll of our own: the settle window runs on
            // the test's clock, which a sleeping thread does not move.
            val opened = (1..8).any {
                tapBar()
                runCatching { compose.waitUntil(1_500) { exists(AX.workoutPlanDone) } }.isSuccess
            }
            assertTrue("the step bar did not open the plan", opened)
        }) {
            assertEquals(onTheFirst, statuses())
        }

        driver.tapUntilGone(AX.exerciseDone)
        await(AX.skipRest)
        readPlan { assertEquals("between its sets an exercise is still the one under way", onTheFirst, statuses()) }
        assertTrue("and the rest is where it was", exists(AX.skipRest))
    }

    /** The plan of a short workout is its three, and one line about the others. */
    @Test
    fun thePlanOfAShortWorkoutIsItsThree() {
        launch(Seed.Clean, fast = false)
        driver.startWorkout(short = true)
        await(AX.exerciseDone)
        readPlan {
            assertEquals(listOf("Now", "Ahead", "Ahead"), statuses())
            assertTrue(exists(AX.workoutPlanOmitted))
        }
    }

    /**
     * The rest before the second movement runs out under the open sheet: its
     * 3-2-1 and its go sound, the notification moves on to the set, and the
     * marks on the sheet move with it. Then the system back closes the sheet
     * and leaves the workout alone; only the next one is Exit.
     */
    @Test
    fun theWorkoutGoesOnBehindThePlan() {
        launch(Seed.Clean, fast = false)
        driver.startWorkout()
        repeat(2) {
            driver.tapUntilGone(AX.exerciseDone)
            driver.tapUntilGone(AX.skipRest)
        }
        driver.tapUntilGone(AX.exerciseDone)
        await(AX.skipRest)
        // The rest itself, cut short: a minute of waiting proves no more.
        instrumentation.runOnMainSync {
            checkNotNull(app.flows.active).flow.act { restClock.start(15, Instant.now()) }
        }
        openPlan()
        listen()
        assertEquals("the rest after its last set leads into the next", listOf("Done", "Ahead"), statuses().take(2))

        compose.waitUntil(20_000) { statuses().take(2) == listOf("Done", "Now") }
        assertTrue("the sheet is still the one on screen", exists(AX.workoutPlanDone))
        assertEquals(listOf(Tone.Tick, Tone.Tick, Tone.Tick, Tone.Go), synchronized(fired) { fired.map { it.tone } })
        awaitOngoing { it.text?.startsWith("set 1 of") == true }

        shell("input keyevent KEYCODE_BACK")
        compose.waitUntil(5_000) { !exists(AX.workoutPlanDone) }
        assertTrue("back over the sheet is the sheet's", exists(AX.exerciseDone))
        assertFalse("and asks nothing about leaving", exists(AX.exitFinishLater))
        shell("input keyevent KEYCODE_BACK")
        await(AX.exitFinishLater)
    }

    /** Not while a hold is under way, by the button or by the bar: the sheet
     *  would cover a clock that is on the person, as the technique sheet
     *  would, and the technique button is gone for the same reason. */
    @Test
    fun thePlanStandsDownWhileAHoldIsUnderWay() {
        launch(Seed.Session2, fast = false)
        driver.startWorkout()
        // Through the sets before the plank, as a person would: Done, and the
        // rest cut short.
        val started = System.currentTimeMillis()
        while (!exists(AX.holdStartExercise)) {
            check(System.currentTimeMillis() - started < 120_000) { "workout 2 reached no hold" }
            when {
                exists(AX.exerciseDone) -> driver.tapIfThere(AX.exerciseDone)
                exists(AX.skipRest) -> driver.tapIfThere(AX.skipRest)
                else -> Thread.sleep(300)
            }
        }
        compose.onNodeWithTag(AX.workoutPlan).assertIsEnabled()
        driver.tapUntilGone(AX.holdStartExercise)
        await(AX.holdStop, timeoutMs = 12_000)
        compose.onNodeWithTag(AX.workoutPlan).assertIsNotEnabled()
        compose.onNodeWithTag(AX.workoutPlan).performClick()
        tapBar()
        assertFalse("the plan opened over a running hold",
                    runCatching { compose.waitUntil(2_000) { exists(AX.workoutPlanDone) } }.isSuccess)
        assertTrue("and the hold runs on", exists(AX.holdStop))
    }
}
