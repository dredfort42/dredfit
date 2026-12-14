//
//  The workout's timed screens at the largest font. Android's half of "The
//  largest text size" in ios/DredfitUITests/DredfitUITests+ShortWorkout.swift.
//  There a stack taller than the phone was centred and pushed the header off
//  the top; here a column hands its last children what room is left, so it
//  was the controls under Done that went — squeezed, under the navigation bar.
//
//  The font and the screen width are the PHONE's (font_scale, wm density),
//  set for the one test and put back after it: a 360 dp phone at the largest
//  font is where the work screen outgrows its room, and a 308 dp one is
//  where, in German, a running hold and the warm-up do. Where a screen
//  fits, its scroll is off — the drift tests at the default size.
//

package com.dredfit

import android.app.LocaleManager
import android.os.Build
import android.os.LocaleList
import android.os.ParcelFileDescriptor
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.toSize
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.dredfit.ui.theme.MinTarget
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import org.junit.runner.RunWith
import kotlin.math.ceil

@RunWith(AndroidJUnit4::class)
class LargeTextTest : DredfitUITest() {

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()

    private fun shell(command: String): String =
        ParcelFileDescriptor.AutoCloseInputStream(instrumentation.uiAutomation.executeShellCommand(command))
            .bufferedReader().use { it.readText() }

    /** The phone at the largest font and at `density`, for `body`; then as it was. */
    private fun atTheLargestFont(density: Int, body: () -> Unit) {
        val fontScale = shell("settings get system font_scale").trim()
        val overridden = Regex("Override density: (\\d+)").find(shell("wm density"))?.groupValues?.get(1)
        shell("settings put system font_scale 2.0")
        shell("wm density $density")
        try {
            body()
        } finally {
            shell(if (fontScale == "null") "settings delete system font_scale"
                  else "settings put system font_scale $fontScale")
            shell(if (overridden == null) "wm density reset" else "wm density $overridden")
        }
    }

    /** The app in `language`, for `body`; then in the languages it had. */
    private fun inLanguage(language: String, body: () -> Unit) {
        assumeTrue(Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU)
        val locales = instrumentation.targetContext.getSystemService(LocaleManager::class.java)
        val before = locales.applicationLocales
        instrumentation.runOnMainSync { locales.applicationLocales = LocaleList.forLanguageTags(language) }
        try {
            body()
        } finally {
            instrumentation.runOnMainSync { locales.applicationLocales = before }
        }
    }

    private fun node(tag: String): SemanticsNode =
        compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().first()

    /** OK's word, whatever the language calls it. */
    private fun okWord(): SemanticsNode =
        compose.onAllNodes(hasAnyAncestor(hasTestTag(AX.adjustConfirm)), useUnmergedTree = true)
            .fetchSemanticsNodes().single()

    /** Where a node is laid out, unclipped: one scrolled away keeps its place
     *  above the header, where `boundsInWindow` would clip it to the edge. */
    private fun frame(tag: String): Rect = node(tag).let { Rect(it.positionInWindow, it.size.toSize()) }

    private fun enabled(tag: String): Boolean = SemanticsProperties.Disabled !in node(tag).config

    /** The bottom of the room the flow draws in (its `safeDrawingPadding`):
     *  the window above the navigation bar. */
    private fun safeBottom(): Float {
        val view = mainActivities().first().window.decorView
        var bottom = 0f
        instrumentation.runOnMainSync {
            val safeDrawing = WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout() or
                WindowInsetsCompat.Type.ime()
            val insets = checkNotNull(ViewCompat.getRootWindowInsets(view)) { "no insets yet" }.getInsets(safeDrawing)
            bottom = (view.height - insets.bottom).toFloat()
        }
        return bottom
    }

    private fun scrollTo(tag: String) {
        // A node outside any scroll has nothing to scroll and stays where it is.
        runCatching { compose.onAllNodesWithTag(tag)[0].performScrollTo() }
        compose.waitForIdle()
    }

    private fun nameUnderTheHeader(): Boolean = frame(AX.exerciseName).top >= frame(AX.timeLeft).bottom - 1

    /** Whole in view where it is now: not cut off by the scroll it is in. */
    private fun inView(tag: String): Boolean = node(tag).boundsInWindow.height >= frame(tag).height - 1

    /**
     * Scrolled to, the control lies whole between the header's time line
     * (`under`; the warm-up's header has none) and the navigation bar, at its
     * full 44 dp target at least: a column with no room left hands its last
     * children what remains, down to nothing, and a control squeezed that way
     * still lies "between" the two.
     */
    private fun assertWithinReach(tag: String, under: String? = AX.timeLeft) {
        scrollTo(tag)
        val control = frame(tag)
        val target = with(compose.density) { MinTarget.toPx() }
        assertTrue("$tag must keep its target, not be squeezed: ${control.height} < $target",
                   control.height >= target - 1)
        assertTrue("$tag must be whole in view, not cut off by its scroll: $control shows ${node(tag).boundsInWindow}",
                   inView(tag))
        if (under != null) {
            assertTrue("$tag must not be laid out under the header: $control", control.top >= frame(under).bottom - 1)
        }
        assertTrue("$tag must be reachable above the navigation bar: ${control.bottom} > ${safeBottom()}",
                   control.bottom <= safeBottom() + 1)
    }

    /** A tap whose finger drifts 15 dp, past the touch slop, before it lifts.
     *  Retried, as every driver tap is: one inside a fresh screen's settle
     *  window does nothing. */
    private fun driftTapUntil(tag: String, took: () -> Boolean) {
        assertFalse("the premise: what $tag does has not happened before its tap", took())
        repeat(8) {
            if (!took() && exists(tag)) {
                compose.onAllNodesWithTag(tag)[0].performTouchInput {
                    down(center); moveBy(Offset(0f, 15.dp.toPx())); up()
                }
                runCatching { compose.waitUntil(1_500) { took() } }
            }
        }
    }

    /** Whether a text is laid out as wide as it reads on one line. Not the
     *  layout result's `hasVisualOverflow`: it said a whole "OK" overflowed —
     *  the paragraph takes the row's width, the text only the word's. */
    private fun whole(text: SemanticsNode): Boolean {
        val layouts = mutableListOf<TextLayoutResult>()
        text.config[SemanticsActions.GetTextLayoutResult].action?.invoke(layouts)
        return text.size.width >= ceil(layouts.single().multiParagraph.intrinsics.maxIntrinsicWidth) - 1
    }

    /** Through the skip question, as a person answers it. */
    private fun skip(driver: WorkoutDriver, tag: String) {
        driver.tapUntilGone(tag) { exists(AX.skipConfirm) }
        driver.tapUntilGone(AX.skipConfirm)
        compose.waitForIdle()
    }

    /** Exercise by exercise to the first hold's intro, each left by the
     *  escape it has, through `skipOne`. */
    private fun toTheFirstHold(skipOne: (escape: String) -> Unit) {
        repeat(6) {
            if (!exists(AX.holdStartExercise)) {
                skipOne(if (exists(AX.exerciseSkip)) AX.exerciseSkip else AX.exerciseSkipRest)
            }
        }
        assertTrue("the walk never reached a hold", exists(AX.holdStartExercise))
    }

    @Test
    fun atTheLargestFontEveryControlOfTheWorkAndRestScreensIsWithinReach() = atTheLargestFont(density = 480) {
        launch(Seed.Session2, fast = false)
        val driver = WorkoutDriver(this)
        driver.startWorkout()
        await(AX.exerciseDone)
        for (tag in listOf(AX.exerciseAdjust, AX.exerciseDone, AX.exerciseSkipSet, AX.exerciseSkip)) {
            assertWithinReach(tag)
        }
        assertFalse("the premise: the work screen outgrows its room — its last control is past the name",
                    nameUnderTheHeader())

        driver.tapUntilGone(AX.exerciseAdjust)
        assertWithinReach(AX.adjustConfirm)
        assertTrue("OK must be a whole word, not its first letter", whole(okWord()))
        driver.tapUntilGone(AX.adjustConfirm)

        // The rest fits here; the one that outgrows its room is the second test's.
        driver.tapUntilGone(AX.exerciseDone)
        await(AX.skipRest)
        for (tag in listOf(AX.extendRest, AX.skipRest)) assertWithinReach(tag)
        val ring = frame(AX.restRing)
        assertEquals("the rest ring must be round, not squeezed to the column", ring.width, ring.height, 1f)
    }

    /**
     * A screen that moves on in place keeps its scroll, and the controls that
     * move it on are at the bottom: the next set or exercise, and a hold
     * started from the bottom of its intro, must open with the name in view.
     */
    @Test
    fun atTheLargestFontAScreenThatMovesOnOpensAtItsTop() = atTheLargestFont(density = 560) { inLanguage("de") {
        launch(Seed.Session2, fast = false, keepLanguage = true)
        val driver = WorkoutDriver(this)
        driver.startWorkout()
        await(AX.exerciseDone)
        // The premise each time: the control is reached by scrolling the name away.
        fun reachFromTheBottom(tag: String) {
            scrollTo(tag)
            assertFalse("the premise: $tag is past the name", nameUnderTheHeader())
        }

        reachFromTheBottom(AX.exerciseSkipSet)
        skip(driver, AX.exerciseSkipSet)
        assertTrue("the premise: a set skip stays on the work screen", exists(AX.exerciseDone))
        assertTrue("the next set must open with the name in view", nameUnderTheHeader())
        toTheFirstHold { escape ->
            reachFromTheBottom(escape)
            skip(driver, escape)
            assertTrue("the next exercise must open with its name under the header", nameUnderTheHeader())
        }
        reachFromTheBottom(AX.holdStartExercise)
        driver.tapUntilGone(AX.holdStartExercise)
        compose.waitUntil(12_000) { exists(AX.holdStop) }
        assertTrue("the hold must run with its name under the header", nameUnderTheHeader())

        // The rest inside the run carries a pause as well, and outgrows the phone.
        compose.waitUntil(60_000) { exists(AX.blockPause) && exists(AX.skipRest) }
        for (tag in listOf(AX.blockPause, AX.extendRest, AX.skipRest)) assertWithinReach(tag)
    } }

    /**
     * The longest number the adjuster shows is a hold's, and Russian's unit is
     * the longest word: "90 сек", on a 360 dp phone at the largest font,
     * shrinks to the room OK leaves it — both whole.
     */
    @Test
    fun atTheLargestFontAHoldsNumberShrinksBesideAWholeOK() = atTheLargestFont(density = 480) { inLanguage("ru") {
        launch(Seed.Session2, fast = false, keepLanguage = true)
        val driver = WorkoutDriver(this)
        driver.startWorkout()
        await(AX.exerciseDone)
        toTheFirstHold { skip(driver, it) }
        driver.tapUntilGone(AX.holdSetTime)
        await(AX.adjustPlus)
        compose.onAllNodesWithTag(AX.adjustPlus, useUnmergedTree = true)[0].performTouchInput {
            down(center); advanceEventTime(6_000); up()
        }
        compose.waitForIdle()
        assertFalse("the premise: the hold as long as it goes", enabled(AX.adjustPlus))
        assertTrue("the premise: in Russian's unit",
                   node(AX.adjustValue).config[SemanticsProperties.Text].joinToString("").endsWith("сек"))
        assertTrue("the hold's number must be whole", whole(node(AX.adjustValue)))
        assertTrue("OK must be a whole word", whole(okWord()))
    } }

    /**
     * Where the screen fits, its scroll is off: a live one takes a finger that
     * drifts past the touch slop from the buttons under it. Such a press on
     * plus stopped dead, and such a tap on Done did not take.
     */
    @Test
    fun whereTheScreenFitsAFingerThatDriftsStillPressesAndTaps() {
        launch(Seed.Session2, fast = false)
        val driver = WorkoutDriver(this)
        driver.startWorkout()
        await(AX.exerciseDone)
        assertTrue("the premise: the work screen fits",
                   nameUnderTheHeader() && frame(AX.exerciseSkip).bottom <= safeBottom() + 1)
        driver.tapUntilGone(AX.exerciseAdjust)
        await(AX.adjustMinus)
        repeat(3) {
            if (enabled(AX.adjustMinus)) {
                compose.onAllNodesWithTag(AX.adjustMinus, useUnmergedTree = true)[0].performTouchInput {
                    down(center); advanceEventTime(4_000); up()
                }
                compose.waitForIdle()
            }
        }
        assertFalse("the premise: the number as low as it goes", enabled(AX.adjustMinus))
        compose.onAllNodesWithTag(AX.adjustPlus, useUnmergedTree = true)[0].performTouchInput {
            down(center); advanceEventTime(200)
            moveBy(Offset(0f, 15.dp.toPx())); advanceEventTime(800); up()
        }
        compose.waitForIdle()
        assertTrue("a press on plus that drifts must still count up", enabled(AX.adjustMinus))
        driver.tapUntilGone(AX.adjustConfirm)

        driftTapUntil(AX.exerciseDone) { !exists(AX.exerciseDone) }
        assertTrue("Done must take a tap whose finger drifted", exists(AX.skipRest))
    }

    /**
     * The warm-up's screens scroll at the largest font as well: on a 308 dp
     * phone in German its offer and the position's own skip are past the
     * fold. The cool-down's screens are the same two layouts.
     */
    @Test
    fun atTheLargestFontTheWarmUpsControlsAreWithinReach() = atTheLargestFont(density = 560) { inLanguage("de") {
        launch(Seed.Session2, fast = false, keepLanguage = true)
        val driver = WorkoutDriver(this)
        driver.tapUntilGone(AX.startWorkout)
        await(AX.warmupStart)
        assertFalse("the premise: the offer outgrows the phone", inView(AX.warmupStart))
        for (tag in listOf(AX.warmupStart, AX.warmupIntroSkip)) assertWithinReach(tag, under = null)

        driver.tapUntilGone(AX.warmupStart)
        // The checks need a transition, paused: the running screen has no slot
        // for "I'm ready" and fits. Not the first one — Start opens it on a
        // 4 s count-in, which a pause tap retried past the settle window can
        // miss — but the next, a full 8 s, reached by the running position's skip.
        compose.waitUntil(10_000) { !exists(AX.getReadyCountdown) }
        driver.tapUntilGone(AX.skipPosition) { exists(AX.getReadyCountdown) }
        driver.tapUntilGone(AX.blockPause)
        assertTrue("the premise: paused on Get ready", exists(AX.getReadyCountdown))
        assertFalse("the premise: the position's own skip is past the fold", inView(AX.skipPosition))
        for (tag in listOf(AX.technique, AX.blockResume, AX.skipPosition, AX.skipWarmup)) {
            assertWithinReach(tag, under = null)
        }
    } }

    /**
     * Where the warm-up's screens fit, a finger that drifts past the touch
     * slop still taps through them: a live scroll took it from Start and from
     * Pause. The cool-down's screens are the same two layouts.
     */
    @Test
    fun whereTheWarmUpFitsAFingerThatDriftsStillTaps() {
        launch(Seed.Session2, fast = false)
        WorkoutDriver(this).tapUntilGone(AX.startWorkout)
        await(AX.warmupStart)
        assertTrue("the premise: the offer fits", inView(AX.warmupIntroSkip))
        driftTapUntil(AX.warmupStart) { exists(AX.blockPause) }
        assertTrue("Start must take a tap whose finger drifted", exists(AX.blockPause))

        assertTrue("the premise: the position fits", inView(AX.skipPosition))
        driftTapUntil(AX.blockPause) { exists(AX.blockResume) }
        assertTrue("Pause must take a tap whose finger drifted", exists(AX.blockResume))
    }
}
