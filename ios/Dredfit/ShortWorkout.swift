//
//  The short workout (issue #27, back in 2.7.0): three of the session's six
//  movements are performed, the other three reach the engine as ordinary
//  skips.
//
//  The session is never regenerated: the short version is a subset of the very
//  list Today shows, so the snapshot's fingerprint still matches and the engine
//  never learns that the workout was short.
//
//  "Pull + anchor + laggard" rather than "pull + the two lowest": the naive
//  rule starves the strong movements completely, while the anchor visits every
//  rotating movement within any eight sessions.
//

import Foundation
import DredfitCore

nonisolated enum ShortWorkout {

    /// How many of the session's movements the short version performs.
    static let exerciseCount = 3

    /// The movements the short version performs, in the session's order, or nil
    /// when there is nothing to shorten: a "short" plan that is the whole
    /// session must never be offered.
    ///
    /// The laggard is the movement with the fewest growth events behind it
    /// (`Engine.progress`) — the measure the engine itself compares ladders by
    /// when an unnamed "tough" has to land on one of them. A tie goes to the
    /// movement that comes first in the rotation window: on a clean start all
    /// of them tie, and session order would hand the slot to the squat whenever
    /// it is there.
    static func plan(for session: Session, state: EngineState) -> [Pattern]? {
        let patterns = session.exercises.map(\.pattern)
        guard patterns.count > exerciseCount else { return nil }
        let window = Engine.rotationWindow(counter: state.counter).filter(patterns.contains)
        let laggard = window.dropFirst().enumerated()
            .map { (steps: Engine.progress(state, $0.element), turn: $0.offset, pattern: $0.element) }
            .min { ($0.steps, $0.turn) < ($1.steps, $1.turn) }
        guard let pull = patterns.first(where: Pattern.pullSide.contains),
              let anchor = window.first, let laggard else { return nil }
        let chosen: Set<Pattern> = [pull, anchor, laggard.pattern]
        return patterns.filter(chosen.contains)
    }

    /// The movements a workout on `plan` walks, in the session's order; with no
    /// plan, the whole session. The plan also comes back off disk inside a
    /// snapshot, so it only ever picks FROM the session: a movement the
    /// session does not have, or one named twice, changes nothing, and a plan
    /// that picks nothing is no plan.
    static func exercises(of session: Session, plan: [Pattern]?) -> [SessionExercise] {
        guard let plan else { return session.exercises }
        let walked = session.exercises.filter { plan.contains($0.pattern) }
        return walked.isEmpty ? session.exercises : walked
    }

    /// What the short version leaves out; empty for the full workout.
    static func omitted(from session: Session, plan: [Pattern]?) -> [SessionExercise] {
        let walked = exercises(of: session, plan: plan).map(\.pattern)
        return session.exercises.filter { !walked.contains($0.pattern) }
    }

    /// The length the button announces: the engine's estimate over the
    /// movements walked, both blocks included, so it reads against the plan's
    /// own "≈ N min" above it.
    static func minutes(of session: Session, plan: [Pattern]?) -> Int {
        SessionAhead.minutes(of: exercises(of: session, plan: plan),
                             ends: session.warmupMin + session.cooldownMin)
    }
}
