//
//  The skip that happens DURING the workout: one set, the rest of the sets,
//  or the movement.
//

import Foundation
import DredfitCore

extension WorkoutSession {

    /// Everything of the session this workout does not train: the movements
    /// skipped on the way and the ones a short workout never had. To the
    /// engine, the rating screen and the journal they are one kind of skip.
    var notTrained: Set<Pattern> { skippedPatterns.union(omitted.map(\.pattern)) }

    /// Whether a skip still leaves a trained movement behind, asked of the
    /// plan in front of us — the arithmetic itself is `SetFacts.skipFits`,
    /// where it can be tested without a screen.
    func skipsLeaveAMovement(_ count: Int) -> Bool {
        SetFacts.skipFits(count, of: exercise.sets,
                          alreadySkipped: setsSkipped[exercise.pattern] ?? 0)
    }

    /// Sets of this exercise already behind and actually performed.
    var setsPerformedHere: Int {
        setIndex - (setsSkipped[exercise.pattern] ?? 0)
    }

    /// The person entered a number for the set in front of them ("Went
    /// differently" → OK), which a skip of it keeps (`skippedWithNumber`).
    /// Read here, at the skip, because later it cannot be: a set recorded
    /// after the gap fills it with what was in force (`SetFacts.leftOut`).
    /// The OK says so (`numbersEntered`); a record at this index says so too,
    /// and is what is left of an OK after a process death.
    private var setInFrontHasANumber: Bool {
        numbersEntered[exercise.pattern]?.contains(setIndex) == true
            || (actuals[exercise.pattern]?.count ?? 0) > setIndex
    }

    /// "Skip this set": the set is not performed and the next one is up.
    ///
    /// No rest on the way out — there is nothing to recover from, and the
    /// minutes are the whole point of the tap.
    func skipSet() {
        guard phase == .work else { return }
        // Skipping the PROBE takes no volume off anything: it was never a set
        // of the planned movement. The outcome is "unresolved" — the probe
        // simply comes back next time — and the appearance is spent
        // exactly as it would have been.
        if onProbeSet {
            editing = nil
            probeActuals.removeValue(forKey: exercise.pattern)
            // A hold's working sets are still owed their summary — where a
            // thumb's estimate is put right and next time is set — and the
            // skip promises they lose nothing. So the movement ends as it
            // does after a probe done: the summary, and its Done into the
            // rest between movements. A movement in reps has no summary.
            if exercise.unit == .hold {
                resetHoldSides()   // as a probe done leaves them: no side left over
                startExerciseSummary()
                return
            }
            advancePastExercise()
            return
        }
        guard skipsLeaveAMovement(1) else { leaveExercise(); return }
        editing = nil
        setsSkipped[exercise.pattern, default: 0] += 1
        skippedSetIndices[exercise.pattern, default: []].insert(setIndex)
        if setInFrontHasANumber { skippedWithNumber[exercise.pattern, default: []].insert(setIndex) }
        if isLastSet {
            advancePastExercise()
        } else {
            resetHoldSides()   // see `resetHoldSides`: this path skips it otherwise
            setIndex += 1
            phase = .work
            liveActivity.update(activityWorkState())
            persistProgress()
        }
    }

    /// "Skip the remaining sets": one tap for the whole movement. Sixteen
    /// separate taps to fit a session into 45 minutes is a thing nobody does;
    /// three to six is.
    func skipRestOfExercise() {
        guard phase == .work else { return }
        // Only the WORKING sets can be taken off; on the probe set there are
        // none left, and the probe itself is not volume.
        let left = max(0, exercise.sets - setIndex)
        guard skipsLeaveAMovement(left) else { leaveExercise(); return }
        editing = nil
        setsSkipped[exercise.pattern, default: 0] += left
        if left > 0 {
            skippedSetIndices[exercise.pattern, default: []].formUnion(setIndex..<exercise.sets)
            if setInFrontHasANumber { skippedWithNumber[exercise.pattern, default: []].insert(setIndex) }
        }
        advancePastExercise()
    }
}
