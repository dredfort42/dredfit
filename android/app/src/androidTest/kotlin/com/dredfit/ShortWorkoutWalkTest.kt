//
//  The short workout from its button to its rating, and back into one that
//  died. Port of the first half of ios/DredfitUITests/DredfitUITests+
//  ShortWorkout.swift; the plan inside the workout is WorkoutPlanSheetTest.
//

package com.dredfit

import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.onAllNodesWithText
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.time.LocalDate
import java.time.ZoneId

@RunWith(AndroidJUnit4::class)
class ShortWorkoutWalkTest : DredfitUITest() {

    private fun shows(text: String, substring: Boolean = false) =
        compose.onAllNodesWithText(text, substring = substring).fetchSemanticsNodes().isNotEmpty()

    @Test
    fun aShortWorkoutRunsThreeExercisesToTheRating() {
        launch(Seed.Clean, fast = true)
        val seen = WorkoutDriver(this).completeWorkout(short = true) { screen ->
            when (screen) {
                WorkoutDriver.Screen.Set ->
                    assertTrue("the work screen must say which workout this is", shows("Short workout · 1 / 3"))
                WorkoutDriver.Screen.Rating -> {
                    val skipped = compose.onAllNodes(SemanticsMatcher("a skipped movement") { node ->
                        node.config.getOrNull(SemanticsProperties.ContentDescription)
                            ?.any { it.endsWith(", skipped") } == true
                    }).fetchSemanticsNodes()
                    assertEquals("the rating must list the three left out as skipped", 3, skipped.size)
                }
                else -> Unit
            }
        }
        assertTrue("the walk saw the first set and the rating: $seen",
                   seen.containsAll(listOf(WorkoutDriver.Screen.Set, WorkoutDriver.Screen.Rating)))
    }

    /** Killed on its first rest: the file alone says that it was short. */
    @Test
    fun aShortWorkoutComesBackShortAfterTheAppDies() {
        launch(Seed.Clean, fast = false)
        val driver = WorkoutDriver(this)
        driver.startWorkout(short = true)
        driver.tapUntilGone(AX.exerciseDone)
        await(AX.skipRest)

        relaunchFromDisk()
        await(AX.resumeContinue)
        assertTrue("the card must count the workout that was interrupted, not the session",
                   shows("exercise 1 of 3", substring = true))
        assertFalse("there is one question up already: continue, or not", exists(AX.startShort))
        driver.tapUntilGone(AX.resumeContinue)
        driver.tapUntilGone(AX.skipRest)
        await(AX.exerciseDone)
        assertTrue("continuing must not turn it into the full one", shows("Short workout · 1 / 3"))
    }

    /** Beside Start on a training day, and gone with it on a rest day — which
     *  still offers training anyway, the full plan alone. */
    @Test
    fun aRestDayOffersNoShortVersion() {
        launch(Seed.Session2, fast = true)
        await(AX.startWorkout)
        assertTrue("Today must offer the short version under Start", exists(AX.startShort))
        tap(AX.settings)
        tap(AX.weekday(LocalDate.now(ZoneId.systemDefault()).dayOfWeek.value % 7 + 1))
        tap(AX.settingsDone)
        await(AX.trainAnyway)
        assertFalse(exists(AX.startWorkout))
        assertFalse("nor a short one", exists(AX.startShort))
    }
}
