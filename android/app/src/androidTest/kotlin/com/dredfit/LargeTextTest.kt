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
import android.os.SystemClock
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.unit.toSize
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.dredfit.ui.theme.MinTarget
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Assume.assumeTrue
import org.junit.Test
import org.junit.runner.RunWith
import kotlin.math.abs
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
        val wm = shell("wm density")
        val overridden = Regex("Override density: (\\d+)").find(wm)?.groupValues?.get(1)
        val from = checkNotNull(Regex("(?:Override|Physical) density: (\\d+)").findAll(wm).lastOrNull()) { wm }
            .groupValues[1].toInt()
        val bars = systemBars()
        check(bars.all { it > 0 }) { "the window dump names no status or navigation bar: $bars" }
        shell("settings put system font_scale 2.0")
        shell("wm density $density")
        try {
            awaitSystemBars(bars.map { Math.round(it * density / from.toFloat()) })
            body()
        } finally {
            shell(if (fontScale == "null") "settings delete system font_scale"
                  else "settings put system font_scale $fontScale")
            shell(if (overridden == null) "wm density reset" else "wm density $overridden")
            // Caught: a timeout here must not hide the body's own failure.
            runCatching { awaitSystemBars(bars) }
        }
    }

    /** The status and navigation bars' heights, in px, as the window manager
     *  has them now. Both are 24 dp on the test AVD, so they follow the density. */
    private fun systemBars(): List<Int> {
        val dump = shell("dumpsys window displays")
        return listOf("statusBars", "navigationBars").map { type ->
            Regex("type=$type frame=\\[\\d+,(\\d+)]\\[\\d+,(\\d+)]").find(dump)
                ?.let { it.groupValues[2].toInt() - it.groupValues[1].toInt() } ?: -1
        }
    }

    /**
     * Until the bars are `heights` and stay so for 3 s. The window manager
     * takes a new density at once; the status bar and the launcher's
     * navigation bar got to it 5 to 36 s later (logcat), so an app launched
     * in between got the old bars, and the new ones under a running test.
     * One run read a control just scrolled whole into view as cut off, a
     * second after the status bar grew by the 21 px it missed by. Held,
     * because the launcher relaunches for the new font as well and its
     * navigation bar goes and comes back once more.
     */
    private fun awaitSystemBars(heights: List<Int>) {
        val deadline = SystemClock.uptimeMillis() + 90_000
        var since: Long? = null
        var now = systemBars()
        while (SystemClock.uptimeMillis() < deadline) {
            if (now.zip(heights).all { (bar, want) -> abs(bar - want) <= 1 }) {
                val start = since ?: SystemClock.uptimeMillis().also { since = it }
                if (SystemClock.uptimeMillis() - start >= 3_000) return
            } else {
                since = null
            }
            Thread.sleep(250)
            now = systemBars()
        }
        fail("the system bars never settled at $heights: $now")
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

    /** The screen's scroll has nothing to scroll: all of it is in view. */
    private fun fits(): Boolean {
        val scrolls = compose.onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.VerticalScrollAxisRange))
            .fetchSemanticsNodes()
        return scrolls.isNotEmpty() &&
            scrolls.all { it.config[SemanticsProperties.VerticalScrollAxisRange].maxValue() == 0f }
    }

    /** The premise of a screen that outgrows the phone: `tag` lies past the
     *  fold until something scrolls it into view. */
    private fun assertPastTheFold(tag: String) =
        assertFalse("the premise: $tag lies past the fold: ${frame(tag)} shows ${node(tag).boundsInWindow}",
                    inView(tag))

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
    private fun whole(text: SemanticsNode): Boolean =
        text.size.width >= ceil(layout(text).multiParagraph.intrinsics.maxIntrinsicWidth) - 1

    /** How wide an autoSized text is laid out, how wide it would be at the
     *  size it asks for (its layout carries that style, not the size autoSize
     *  chose), and how much width one of autoSize's 0.25 sp steps takes off. */
    private fun widths(text: SemanticsNode): Triple<Float, Float, Float> {
        val shown = layout(text)
        val input = shown.layoutInput
        val full = TextMeasurer(input.fontFamilyResolver, input.density, input.layoutDirection)
            .measure(input.text, input.style, softWrap = false, maxLines = 1).multiParagraph.intrinsics.maxIntrinsicWidth
        val step = with(input.density) { full * 0.25.sp.toPx() / input.style.fontSize.toPx() }
        return Triple(shown.multiParagraph.intrinsics.maxIntrinsicWidth, full, step)
    }

    private fun okUnderTheNumber(): Boolean = frame(AX.adjustConfirm).top >= frame(AX.adjustValue).bottom - 1

    /** Where the adjuster's controls are, in the window. */
    private fun adjusterControls(): List<Offset> =
        listOf(AX.adjustMinus, AX.adjustPlus, AX.adjustConfirm).map { frame(it).topLeft }

    /** Pressed and held until the stepper stops at its end of the range. */
    private fun holdDown(tag: String) {
        compose.onAllNodesWithTag(tag, useUnmergedTree = true)[0].performTouchInput {
            down(center); advanceEventTime(6_000); up()
        }
        compose.waitForIdle()
        assertFalse("the premise: $tag held to the end of the range", enabled(tag))
    }

    private fun layout(text: SemanticsNode): TextLayoutResult {
        val layouts = mutableListOf<TextLayoutResult>()
        text.config[SemanticsActions.GetTextLayoutResult].action?.invoke(layouts)
        return layouts.single()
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
        // A rep count has room beside OK even here; OK goes under the number
        // only where the number would shrink past its floor (the hold tests).
        assertFalse("OK must stand beside a rep count: ${frame(AX.adjustConfirm)} vs ${frame(AX.adjustValue)}",
                    okUnderTheNumber())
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
     * the longest word: "90 сек" at the largest font. Beside OK it shrank to
     * half its size on a 360 dp phone and was cut to "90" on a 320 dp one; it
     * is to shrink no further than iOS lets it, 0.6 of its size, and OK goes
     * under the row where it would. Decided for the widest number of the
     * range, so nothing moves under a finger going from 5 s to 90. The number
     * as drawn and at its full size.
     */
    private fun aHoldsLongestNumberStaysWholeAndReadable(unit: String): Pair<Float, Float> {
        launch(Seed.Session2, fast = false, keepLanguage = true)
        val driver = WorkoutDriver(this)
        driver.startWorkout()
        await(AX.exerciseDone)
        toTheFirstHold { skip(driver, it) }
        driver.tapUntilGone(AX.holdSetTime)
        await(AX.adjustPlus)
        holdDown(AX.adjustMinus)
        val atTheShortest = adjusterControls()
        holdDown(AX.adjustPlus)
        val number = node(AX.adjustValue)
        assertTrue("the premise: in the unit \"$unit\"",
                   number.config[SemanticsProperties.Text].joinToString("").endsWith(unit))
        assertTrue("the hold's number must be whole", whole(number))
        val (shown, full, step) = widths(number)
        assertTrue("the hold's number must not shrink past 0.6 of its size, give or take one autoSize step " +
                   "($step px): $shown px of $full px", shown >= 0.6f * full - step - 1)
        assertTrue("OK must be a whole word", whole(okWord()))
        adjusterControls().zip(atTheShortest).forEach { (now, before) ->
            assertTrue("the steppers and OK must not move as the number grows: $before → $now",
                       (now - before).getDistance() <= 1f)
        }
        assertWithinReach(AX.adjustConfirm)
        return shown to full
    }

    /** A 360 dp phone: beside OK, "90 сек" would shrink to half its size, and
     *  "5 сек" would still fit above the floor. */
    @Test
    fun atTheLargestFontAHoldsNumberShrinksNoFurtherThanIOSLetsIt() = atTheLargestFont(density = 480) { inLanguage("ru") {
        aHoldsLongestNumberStaysWholeAndReadable("сек")
        assertTrue("OK must go under the row", okUnderTheNumber())
    } }

    /** A 351 dp phone in English: "90 s" fits beside OK above the floor — it shrinks, and OK stays. */
    @Test
    fun atTheLargestFontAShorterHoldNumberShrinksBesideOK() = atTheLargestFont(density = 492) { inLanguage("en") {
        val (shown, full) = aHoldsLongestNumberStaysWholeAndReadable(" s")
        assertTrue("the premise: the number had to shrink: $shown px of $full px", shown < full - 1)
        assertFalse("OK must stay beside a number that fits above the floor: $shown px of $full px",
                    okUnderTheNumber())
    } }

    /** A 320 dp phone: the one where "90 сек" was cut to "90". */
    @Test
    fun atTheLargestFontOnASmallPhoneAHoldsNumberStaysWhole() =
        atTheLargestFont(density = 540) { inLanguage("ru") { aHoldsLongestNumberStaysWholeAndReadable("сек") } }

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

    /** The first hold, run through to its summary; the number of its last
     *  set, the one a tap there corrects. */
    private fun toTheFirstHoldsSummary(): Int {
        val driver = WorkoutDriver(this)
        driver.startWorkout()
        await(AX.exerciseDone)
        toTheFirstHold { skip(driver, it) }
        driver.tapUntilGone(AX.holdStartExercise)
        val deadline = SystemClock.uptimeMillis() + 180_000
        while (!exists(AX.summaryHeld)) {
            check(SystemClock.uptimeMillis() < deadline) { "the hold never reached its summary" }
            if (!driver.tapIfThere(AX.holdStart)) Thread.sleep(300)
        }
        return generateSequence(1) { it + 1 }.takeWhile { exists(AX.summarySet(it)) }.last()
    }

    /** The same for a hold's summary: its last set. */
    @Test
    fun whereAHoldsSummaryFitsAFingerThatDriftsStillOpensItsLastSet() {
        launch(Seed.Session2, fast = true)
        val last = toTheFirstHoldsSummary()
        assertTrue("the premise: the summary fits", fits())
        driftTapUntil(AX.summarySet(last)) { exists(AX.summaryPanelLine) }
        assertTrue("the last set must take a tap whose finger drifted", exists(AX.summaryPanelLine))
    }

    /** And for the rating, whose cards are the workout's last tap. */
    @Test
    fun whereTheRatingFitsAFingerThatDriftsStillRates() {
        launch(Seed.SixthAtRating, fast = true)
        WorkoutDriver(this).tapUntilGone(AX.resumeContinue) { exists(AX.ratingPlan) }
        assertTrue("the premise: the rating fits", fits())
        driftTapUntil(AX.ratingPlan) { exists(AX.nextWorkout) }
        assertTrue("the rating must take a tap whose finger drifted", exists(AX.nextWorkout))
    }

    /** Where they outgrow the phone, the two still scroll to every control. */
    @Test
    fun atTheLargestFontAHoldsSummaryScrollsToItsLastSet() = atTheLargestFont(density = 560) { inLanguage("de") {
        launch(Seed.Session2, fast = true, keepLanguage = true)
        val last = toTheFirstHoldsSummary()
        assertPastTheFold(AX.summarySet(last))
        assertWithinReach(AX.summarySet(last), under = null)
    } }

    /** Reached by finishing early: on this phone Today's own way to a waiting
     *  rating is squeezed to nothing. */
    @Test
    fun atTheLargestFontTheRatingScrollsToEachCard() = atTheLargestFont(density = 560) { inLanguage("de") {
        launch(Seed.Session2, fast = true, keepLanguage = true)
        val driver = WorkoutDriver(this)
        driver.startWorkout()
        driver.tapUntilGone(AX.exerciseDone)
        driver.tapUntilGone(AX.workoutExit) { exists(AX.exitFinishNow) }
        driver.tapUntilGone(AX.exitFinishNow)
        await(AX.ratingPlan)
        assertPastTheFold(AX.ratingMore)
        for (tag in listOf(AX.ratingLess, AX.ratingPlan, AX.ratingMore)) assertWithinReach(tag, under = null)
    } }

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
