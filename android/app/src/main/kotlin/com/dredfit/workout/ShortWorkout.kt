//
//  The short workout: three of the session's six movements are performed, the
//  other three reach the engine as ordinary skips. Port of
//  ios/Dredfit/ShortWorkout.swift.
//
//  The session is never regenerated: the short version is a subset of the very
//  list Today shows, so the snapshot's fingerprint still matches and the engine
//  never learns that the workout was short.
//
//  "Pull + anchor + laggard" rather than "pull + the two lowest": the naive
//  rule starves the strong movements completely, while the anchor visits every
//  rotating movement within any eight sessions.
//

package com.dredfit.workout

import com.dredfit.core.Engine
import com.dredfit.core.EngineState
import com.dredfit.core.Pattern
import com.dredfit.core.Session
import com.dredfit.core.SessionExercise
import com.dredfit.core.rotationWindow

object ShortWorkout {

    /** How many of the session's movements the short version performs. */
    const val exerciseCount = 3

    /**
     * The movements the short version performs, in the session's order, or
     * null when there is nothing to shorten: a "short" plan that is the whole
     * session must never be offered.
     *
     * The laggard is the movement with the fewest growth events behind it
     * (`Engine.progress`) — the measure the engine itself compares ladders by
     * when an unnamed "tough" has to land on one of them. A tie goes to the
     * movement that comes first in the rotation window: on a clean start all
     * of them tie, and session order would hand the slot to the squat
     * whenever it is there.
     */
    fun plan(session: Session, state: EngineState): List<Pattern>? {
        val patterns = session.exercises.map { it.pattern }
        if (patterns.size <= exerciseCount) return null
        val window = Engine.rotationWindow(state.counter).filter { it in patterns }
        val pull = patterns.firstOrNull { it in Pattern.pullSide } ?: return null
        val anchor = window.firstOrNull() ?: return null
        // `minByOrNull` keeps the FIRST of equals, which is the tie rule.
        val laggard = window.drop(1).minByOrNull { Engine.progress(state, it) } ?: return null
        return patterns.filter { it == pull || it == anchor || it == laggard }
    }

    /** The movements a workout on `plan` walks, in the session's order; with
     *  no plan, the whole session. The plan also comes back off disk inside a
     *  snapshot, so it only ever picks FROM the session: a movement the
     *  session does not have, or one named twice, changes nothing, and a plan
     *  that picks nothing is no plan. */
    fun exercises(session: Session, plan: List<Pattern>?): List<SessionExercise> {
        if (plan == null) return session.exercises
        return session.exercises.filter { it.pattern in plan }.ifEmpty { session.exercises }
    }

    /** What the short version leaves out; empty for the full workout. */
    fun omitted(session: Session, plan: List<Pattern>?): List<SessionExercise> {
        val walked = exercises(session, plan).map { it.pattern }
        return session.exercises.filter { it.pattern !in walked }
    }

    /** The length the button announces: the engine's estimate over the
     *  movements walked, both blocks included, so it reads against the plan's
     *  own "≈ N min" above it. */
    fun minutes(session: Session, plan: List<Pattern>?): Int =
        SessionAhead.minutes(exercises(session, plan), ends = session.warmupMin + session.cooldownMin)
}
