//
//  What the plan sheet says about the workout under way: where each exercise
//  stands and how long is left, and what it holds still while it is up. Read
//  only: it changes nothing in the workout.
//

import Foundation
import DredfitCore

/// Where one exercise of the workout stands.
enum PlanStatus: Equatable {
    case done, now, ahead, skipped

    /// "Now" belongs to the exercise under way — its work screen or a rest
    /// between its sets — and to nothing else. The rest after a last set
    /// leads into the next movement, and the summary of a hold stands past its
    /// sets, so on both the movement in front of the flow is already done.
    static func of(_ index: Int, exIndex: Int, phase: WorkoutSession.Phase,
                   onLastSet: Bool, skipped: Bool) -> PlanStatus {
        if skipped { return .skipped }
        switch phase {
        case .warmupIntro, .warmup:
            return .ahead
        case .cooldownIntro, .cooldown, .feedback, .milestone:
            return .done
        case .work, .rest, .exerciseSummary:
            guard index == exIndex else { return index < exIndex ? .done : .ahead }
            if case .rest = phase { return onLastSet ? .done : .now }
            return phase == .work ? .now : .done
        }
    }
}

extension WorkoutSession {

    /// The sheet holds still what the technique sheets hold still, and
    /// nothing else: the rest that STARTS the next hold by itself, and the
    /// running stage of a warm-up or cool-down. Left running, that rest ran
    /// out under the sheet into a plank the clock then credited in full to
    /// someone still reading. Every other screen waits for a tap, or runs on
    /// as it does under the technique sheet — an ordinary rest hands the
    /// screen back and waits.
    ///
    /// And not at all while a hold is under way, where the technique button
    /// is gone too: the hold would run out under the sheet and be credited
    /// in full. The header dims the way in; a tap that gets here anyway — on
    /// the dimmed bar, or ahead of the redraw — stops here. So no hold, and
    /// no rest after one, begins under the sheet: the only moving things it
    /// can open over are the ones below.
    func openPlan() {
        guard !holdUnderWay else { return }
        planOpen = true
        switch phase {
        case .rest: freezeRestForTechnique()
        case .warmup, .cooldown: freezeForPositionTechnique()
        case .warmupIntro, .work, .exerciseSummary, .cooldownIntro, .feedback, .milestone: break
        }
    }

    /// …and hands back what it froze, the way the technique sheets do: the
    /// rest floored at the count-in, the stage from the second it stood on.
    /// Nothing that needs a tap moves under the sheet, so it closes on the
    /// phase it froze, or on the set an ordinary rest ran out into, which
    /// has nothing to hand back.
    func closePlan() {
        planOpen = false
        switch phase {
        case .rest: resumeRestCountdown()
        case .warmup, .cooldown: resumePositionCountdown()
        case .warmupIntro, .work, .exerciseSummary, .cooldownIntro, .feedback, .milestone: break
        }
    }

    func planStatus(at index: Int) -> PlanStatus {
        .of(index, exIndex: exIndex, phase: phase, onLastSet: isLastSet,
            skipped: skippedPatterns.contains(exercises[index].pattern))
    }

    /// The header's number, and on the three screens where the header leaves
    /// it out, the same arithmetic over what is still ahead there. Nil only
    /// past the work and the cool-down, where nothing is left.
    var planMinutesLeft: Int? {
        switch phase {
        case .warmupIntro:
            return SessionAhead.minutes(of: exercises,
                                        ends: session.warmupMin + session.cooldownMin)
        case .warmup:
            // The move on screen counts whole, as the cool-down's does
            // (`cooldownMinutesLeft`).
            let moves = Array(warmupMoves.dropFirst(warmup.index))
            return SessionAhead.minutes(of: exercises,
                                        ends: Warmup.introMinutes(moves) + session.cooldownMin)
        case .cooldownIntro:
            return cooldownIntroMinutes
        case .work, .rest, .exerciseSummary, .cooldown, .feedback, .milestone:
            return minutesLeft
        }
    }
}
