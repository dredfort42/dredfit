//
//  The small pieces every timed block of the workout flow shares: the header,
//  the big countdown number, the set dots and the "ⓘ technique" affordance.
//  Port of ios/Dredfit/Views/Workout/FlowChrome.swift — one look, defined
//  once; the escapes and the rest ring are FlowChromeControls.kt and
//  FlowChromeRest.kt.
//

package com.dredfit.ui.workout

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.hideFromAccessibility
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.dredfit.ui.theme.InfoGlyph
import com.dredfit.ui.theme.MinTarget
import com.dredfit.ui.theme.Theme
import com.dredfit.ui.theme.Weight
import com.dredfit.ui.theme.dredfitFont
import com.dredfit.ui.tr

/**
 * The bar every timed phase wears: the way out on the left, what the screen
 * is in the middle, the plan on the right, the per-exercise capsules under
 * them. `steps` 0 hides the
 * capsules (the warm-up is not an exercise yet); `doneIndex` is how many
 * exercises are BEHIND — `steps` itself on the cool-down, where none is under
 * way (FlowChrome.swift says why). `planEnabled` is false while a hold is
 * under way: the plan stands down with the technique button, for the same
 * reason.
 */
@Composable
fun FlowHeader(title: String, steps: Int, doneIndex: Int, minutesLeft: Int?, planEnabled: Boolean,
               onPlan: () -> Unit, onExit: () -> Unit) {
    val c = Theme.colors
    val exit = tr("Exit")
    val plan = tr("flow.plan")
    Column(Modifier.fillMaxWidth().padding(top = 12.dp), horizontalAlignment = Alignment.CenterHorizontally,
           verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            EndButton(exit, balancing = plan, Alignment.CenterStart, "workout-exit", enabled = true, onExit)
            // One line at any text size: "Short workout · 1 / 3" wrapped to
            // three pushes the work screen's own buttons off it.
            Text(title, style = dredfitFont(13f, Weight.semibold, tracking = 0.5f), color = c.ink2,
                 textAlign = TextAlign.Center, maxLines = 1, overflow = TextOverflow.Ellipsis,
                 autoSize = TextAutoSize.StepBased(minFontSize = 4.5.sp, maxFontSize = 13.sp),
                 modifier = Modifier.weight(1f).padding(horizontal = 4.dp))
            EndButton(plan, balancing = exit, Alignment.CenterEnd, "workout-plan", enabled = planEnabled, onPlan)
        }
        if (steps > 0) {
            // The bar IS the plan, so a tap on it opens the plan. 4 dp to the
            // layout and 48 to the finger: Compose stretches a clickable's
            // touch area to the platform's minimum, and nothing around the bar
            // takes touches. Hidden from TalkBack, where the button above
            // already does this and the capsules say nothing. Dimmed with the
            // button it stands for; a tap on it then reaches `openPlan`,
            // which turns it away.
            Row(Modifier.width(200.dp)
                    .alpha(if (planEnabled) 1f else 0.3f)
                    .clickable(interactionSource = null, indication = null, onClick = onPlan)
                    .semantics { hideFromAccessibility() },
                horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                for (i in 0 until steps) {
                    // Three states: done, under way, ahead — ahead in ink2,
                    // since hairline is not on the light screen at all.
                    val fill = when {
                        i < doneIndex -> c.ink
                        i == doneIndex -> c.accent
                        else -> c.ink2
                    }
                    Box(Modifier.weight(1f).height(4.dp).background(fill, CircleShape))
                }
            }
        }
        if (minutesLeft != null) {
            // An answer to "how much longer", not a deadline.
            Text(tr("≈ %lld min left", minutesLeft), style = dredfitFont(12f, monospacedDigit = true),
                 color = c.ink2, modifier = Modifier.testTag("time-left"))
        }
    }
}

/** One end of the top row. The title is centred by two equal ends, so each
 *  lays the other's word out invisibly under its own and both come out as wide
 *  as the wider of the two, in any language and at any text size. "Exit" is
 *  the control someone reaches for when a set has gone wrong, hence the
 *  floor. Dimmed AND disabled when it cannot act, as the adjuster's ends at a
 *  bound: the place stays, the tap goes nowhere, TalkBack says "disabled". */
@Composable
private fun EndButton(title: String, balancing: String, alignment: Alignment, tag: String, enabled: Boolean,
                      onClick: () -> Unit) {
    Box(
        Modifier
            .defaultMinSize(minWidth = MinTarget, minHeight = MinTarget)
            .alpha(if (enabled) 1f else 0.3f)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .testTag(tag),
        contentAlignment = alignment,
    ) {
        Text(title, style = dredfitFont(14f), color = Theme.colors.ink2, maxLines = 1)
        Text(balancing, style = dredfitFont(14f), maxLines = 1,
             modifier = Modifier.alpha(0f).clearAndSetSemantics {})
    }
}

/**
 * A timed screen laid out in the room under the header, and scrolled once it
 * outgrows it. At the largest text size on a 360 dp phone the work screen came
 * out taller than that room, and a column with no room left hands its last
 * children what remains: the skips under Done were squeezed below their 44 dp
 * and drawn under the navigation bar, out of reach.
 *
 * The blocks' scroll (`BlockLayout`), without their footer: given at least the
 * whole room, the screen's spacers share it exactly as they did without one.
 * Off while the screen fits, as on iOS (`verticalScrollWhenTall`).
 *
 * Back at its top when `scrollsUpOn` changes and when `scrollsUpWhen` turns
 * true: a screen that moves on in place keeps its scroll, and the controls
 * that move it on are at the bottom (FlowChrome.swift says what that hid).
 */
@Composable
fun ScrollsWhenTall(scrollsUpOn: Any? = null, scrollsUpWhen: Boolean = false,
                    content: @Composable ColumnScope.() -> Unit) {
    val scroll = rememberScrollState()
    LaunchedEffect(scrollsUpOn) { scroll.scrollTo(0) }
    LaunchedEffect(scrollsUpWhen) { if (scrollsUpWhen) scroll.scrollTo(0) }
    BoxWithConstraints(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxWidth().verticalScrollWhenTall(scroll).heightIn(min = maxHeight),
               horizontalAlignment = Alignment.CenterHorizontally, content = content)
    }
}

/**
 * A vertical scroll that is live only while its content outgrows the room. A
 * live one takes a finger that drifts past the touch slop away from the
 * buttons under it, with nothing to scroll: a press on plus stopped
 * repeating, and Done, a block's Start and its Pause did not take. Live until
 * the first measurement (`maxValue` starts at Int.MAX_VALUE), so a tall
 * screen is never left without.
 */
fun Modifier.verticalScrollWhenTall(state: ScrollState): Modifier = verticalScroll(state, enabled = state.maxValue > 0)

/** A dot that follows the reader's text size, as `@ScaledMetric(relativeTo:
 *  .caption)` does: 10 dp at the default size. */
@Composable
fun scaledDot(base: Dp = 10.dp): Dp = base * LocalDensity.current.fontScale

/**
 * The big number with the word under it: the unit while a position simply
 * runs itself down, or the STATE when the same digit is doing something
 * else. Paused outranks the caption: a frozen "Get ready" would say what the
 * screen is FOR while hiding that it is not doing it.
 */
@Composable
fun CountdownNumber(value: Int, tag: String, paused: Boolean = false, caption: String? = null) {
    val c = Theme.colors
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text("$value", style = dredfitFont(112f, Weight.heavy, cap = 150f, tracking = -4f, monospacedDigit = true),
             color = if (paused) c.ink2 else c.ink, modifier = Modifier.testTag(tag))
        when {
            paused -> Text(tr("Paused"), style = dredfitFont(15f, Weight.semibold), color = c.accentText)
            // Hidden from TalkBack: the position's name already speaks it.
            caption != null -> Text(caption, style = dredfitFont(15f, Weight.semibold), color = c.accentText,
                                    modifier = Modifier.semantics { hideFromAccessibility() })
            else -> Text(tr("sec"), style = dredfitFont(15f), color = c.ink2)
        }
    }
}

/** One definition for the warm-up, the cool-down and the transition.
 *  `upcoming`: on the transition the dot at `current` has not begun, and is
 *  outlined rather than filled. */
@Composable
fun BlockDots(count: Int, current: Int, upcoming: Boolean = false) {
    val c = Theme.colors
    val dot = scaledDot()
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        for (i in 0 until count) {
            val m = Modifier.size(dot)
            if (upcoming && i == current) {
                Box(m.border(2.dp, c.accent, CircleShape))
            } else {
                val fill = when {
                    i < current -> c.ink
                    i == current -> c.accent
                    else -> c.ink2
                }
                Box(m.background(fill, CircleShape))
            }
        }
    }
}

/** "ⓘ technique" — offered on five screens, three of them mid-effort, where
 *  the hand that reaches for it just did the set: 44 dp. */
@Composable
fun TechniqueButton(modifier: Modifier = Modifier, enabled: Boolean = true, onClick: () -> Unit) {
    val c = Theme.colors
    Row(
        modifier
            .heightIn(min = MinTarget)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .testTag("technique")
            .padding(horizontal = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        InfoGlyph(c.ink2, 15.dp)
        Text(tr("technique"), style = dredfitFont(14f, Weight.medium), color = c.ink2)
    }
}

/** Where the flow's spoken announcements go: a polite live region, read by
 *  TalkBack without taking the focus — `AccessibilityNotification
 *  .Announcement` on iOS. Drawn at no size. */
@Composable
fun Announcer(text: String?) {
    if (text == null) return
    Box(Modifier.size(1.dp).semantics { liveRegion = LiveRegionMode.Polite }) {
        Text(text, style = dredfitFont(1f), color = Theme.colors.bg.copy(alpha = 0f))
    }
    Spacer(Modifier.height(0.dp))
}

/** A clipped rounded rectangle every flow card shares. */
internal val CardShape = RoundedCornerShape(16.dp)
