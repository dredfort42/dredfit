//
//  The plan of the workout under way: which movements are behind, which one is
//  now and what is still ahead. Port of
//  ios/Dredfit/Views/Workout/WorkoutPlanSheet.swift.
//
//  Read only, and on purpose: every act on the workout has its own place on
//  the screen underneath, where it is asked about before it happens. It reads
//  the live flow through `Observed`, so an ordinary rest running out
//  underneath moves the marks here; what the sheet holds still while it is up
//  is the flow's business (`openPlan`).
//

package com.dredfit.ui.workout

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.dredfit.core.SessionExercise
import com.dredfit.ui.Observed
import com.dredfit.ui.listFormatted
import com.dredfit.ui.theme.CheckCircleGlyph
import com.dredfit.ui.theme.CircleGlyph
import com.dredfit.ui.theme.DredfitSheet
import com.dredfit.ui.theme.PrimaryButton
import com.dredfit.ui.theme.Theme
import com.dredfit.ui.theme.TodayGlyph
import com.dredfit.ui.theme.Weight
import com.dredfit.ui.theme.dredfitFont
import com.dredfit.ui.today.ExerciseRow
import com.dredfit.ui.today.ExerciseRowView
import com.dredfit.ui.tr
import com.dredfit.workout.PlanStatus
import com.dredfit.workout.WorkoutSession
import com.dredfit.workout.planMinutesLeft
import com.dredfit.workout.planStatus

@Composable
fun WorkoutPlanSheet(observed: Observed<WorkoutSession>, onDismiss: () -> Unit) {
    val flow by observed
    val c = Theme.colors
    DredfitSheet(onDismiss) {
        Column(Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()).padding(horizontal = 24.dp)
                   .padding(bottom = 16.dp)) {
            Text(if (flow.omitted.isEmpty()) tr("Workout %lld", flow.session.sessionNumber) else tr("Short workout"),
                 style = dredfitFont(28f, Weight.heavy, tracking = -0.5f), color = c.ink,
                 modifier = Modifier.padding(top = 14.dp, bottom = 6.dp).semantics { heading() })
            flow.planMinutesLeft?.let {
                Text(tr("≈ %lld min left", it), style = dredfitFont(15f, monospacedDigit = true), color = c.ink2,
                     modifier = Modifier.testTag("workout-plan-time-left"))
            }
            Column(Modifier.padding(top = 14.dp)) {
                flow.exercises.forEachIndexed { index, exercise ->
                    PlanRow(exercise, flow.planStatus(index))
                    HorizontalDivider(color = c.hairline)
                }
            }
            if (flow.omitted.isNotEmpty()) {
                Text(tr("Not in today's short workout: %@", listFormatted(flow.omitted.map { tr(it.name) })),
                     style = dredfitFont(13.5f), color = c.ink2,
                     modifier = Modifier.padding(top = 16.dp).testTag("workout-plan-omitted"))
            }
        }
        PrimaryButton(tr("Got it"), tag = "workout-plan-done",
                      modifier = Modifier.padding(horizontal = 24.dp, vertical = 16.dp), onClick = onDismiss)
    }
}

/** The plan's own row, so the dose is spelled the way Today spelled it, with
 *  the status under it. One element to TalkBack: the status is the last thing
 *  said about a movement, never a stop of its own. */
@Composable
private fun PlanRow(exercise: SessionExercise, status: PlanStatus) {
    val c = Theme.colors
    Row(Modifier.padding(vertical = 10.dp).semantics(mergeDescendants = true) {}
            .testTag("workout-plan-row-${exercise.pattern.rawValue}"),
        horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        // Down to the middle of the name's first line.
        Box(Modifier.padding(top = 6.dp)) { StatusGlyph(status) }
        Column {
            ExerciseRowView(exercise, badge = null, notes = ExerciseRow.notes(exercise, setCameBack = false),
                            opensSheet = false)
            Text(statusTitle(status), style = dredfitFont(13f, Weight.semibold),
                 color = if (status == PlanStatus.now) c.accentText else c.ink2)
        }
    }
}

/** The header capsules' three colours, plus a shape each: colour alone would
 *  not tell "done" from "ahead" to everyone. */
@Composable
private fun StatusGlyph(status: PlanStatus) {
    val c = Theme.colors
    val size = scaledDot(15.dp)
    when (status) {
        PlanStatus.done -> CheckCircleGlyph(c.ink, check = c.bg, size)
        PlanStatus.now -> TodayGlyph(c.accent, size)
        PlanStatus.ahead -> CircleGlyph(c.ink2, minus = false, size)
        PlanStatus.skipped -> CircleGlyph(c.ink2, minus = true, size)
    }
}

@Composable
private fun statusTitle(status: PlanStatus): String = when (status) {
    PlanStatus.done -> tr("plan.status.done")
    PlanStatus.now -> tr("plan.status.now")
    PlanStatus.ahead -> tr("plan.status.ahead")
    PlanStatus.skipped -> tr("plan.status.skipped")
}
