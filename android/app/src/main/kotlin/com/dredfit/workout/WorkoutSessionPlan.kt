//
//  What the plan sheet says about the workout under way: where each exercise
//  stands and how long is left, and what it holds still while it is up. Read
//  only: it changes nothing in the workout. Port of
//  ios/Dredfit/WorkoutSession+Plan.swift.
//

package com.dredfit.workout

import com.dredfit.workout.WorkoutSession.Phase

/** Where one exercise of the workout stands. */
@Suppress("EnumEntryName")
enum class PlanStatus {
    done, now, ahead, skipped;

    companion object {
        /** "Now" belongs to the exercise under way — its work screen or a
         *  rest between its sets — and to nothing else. The rest after a last
         *  set leads into the next movement, and the summary of a hold stands
         *  past its sets, so on both the movement in front of the flow is
         *  already done. */
        fun of(index: Int, exIndex: Int, phase: Phase, onLastSet: Boolean, skipped: Boolean): PlanStatus {
            if (skipped) return PlanStatus.skipped
            return when (phase) {
                Phase.WarmupIntro, Phase.Warmup -> ahead
                Phase.CooldownIntro, Phase.Cooldown, Phase.Feedback, is Phase.Milestone -> done
                Phase.Work, is Phase.Rest, Phase.ExerciseSummary -> when {
                    index < exIndex -> done
                    index > exIndex -> ahead
                    phase is Phase.Rest -> if (onLastSet) done else now
                    phase == Phase.Work -> now
                    else -> done
                }
            }
        }
    }
}

/** The sheet holds still what the technique sheets hold still, and nothing
 *  else: the rest that STARTS the next hold by itself, and the running stage
 *  of a warm-up or cool-down. Left running, that rest ran out under the sheet
 *  into a plank the clock then credited in full to someone still reading.
 *  Every other screen waits for a tap, or runs on as it does under the
 *  technique sheet — an ordinary rest hands the screen back and waits.
 *
 *  And not at all while a hold is under way, where the technique button is
 *  gone too: the hold would run out under the sheet and be credited in full.
 *  The header dims the way in; a tap that gets here anyway — on the dimmed
 *  bar, or ahead of the redraw — stops here. So no hold, and no rest after
 *  one, begins under the sheet: the only moving things it can open over are
 *  the ones below. */
fun WorkoutSession.openPlan() {
    if (holdUnderWay) return
    planOpen = true
    when (phase) {
        is Phase.Rest -> freezeRestForTechnique()
        Phase.Warmup, Phase.Cooldown -> freezeForPositionTechnique()
        Phase.WarmupIntro, Phase.Work, Phase.ExerciseSummary, Phase.CooldownIntro, Phase.Feedback,
        is Phase.Milestone -> Unit
    }
}

/** …and hands back what it froze, the way the technique sheets do: the rest
 *  floored at the count-in, the stage from the second it stood on. Nothing
 *  that needs a tap moves under the sheet, so it closes on the phase it froze,
 *  or on the set an ordinary rest ran out into, which has nothing to hand
 *  back. */
fun WorkoutSession.closePlan() {
    planOpen = false
    when (phase) {
        is Phase.Rest -> resumeRestCountdown()
        Phase.Warmup, Phase.Cooldown -> resumePositionCountdown()
        Phase.WarmupIntro, Phase.Work, Phase.ExerciseSummary, Phase.CooldownIntro, Phase.Feedback,
        is Phase.Milestone -> Unit
    }
}

fun WorkoutSession.planStatus(index: Int): PlanStatus =
    PlanStatus.of(index, exIndex = exIndex, phase = phase, onLastSet = isLastSet,
                  skipped = exercises[index].pattern in skippedPatterns)

/** The header's number, and on the three screens where the header leaves it
 *  out, the same arithmetic over what is still ahead there. Null only past the
 *  work and the cool-down, where nothing is left. */
val WorkoutSession.planMinutesLeft: Int?
    get() = when (phase) {
        Phase.WarmupIntro -> SessionAhead.minutes(exercises, ends = session.warmupMin + session.cooldownMin)
        // The move on screen counts whole, as the cool-down's does
        // (`cooldownMinutesLeft`).
        Phase.Warmup -> SessionAhead.minutes(
            exercises, ends = Warmup.introMinutes(warmupMoves.drop(warmup.index)) + session.cooldownMin)
        Phase.CooldownIntro -> cooldownIntroMinutes
        else -> minutesLeft
    }
