//
//  The plan of the workout under way: which movements are behind, which one is
//  now and what is still ahead.
//
//  Read only, and on purpose: every act on the workout has its own place on
//  the screen underneath, where it is asked about before it happens. It reads
//  the live flow, so an ordinary rest running out underneath moves the marks
//  here; what the sheet holds still while it is up is the flow's business
//  (`openPlan`).
//

import SwiftUI
import DredfitCore

struct WorkoutPlanSheet: View {
    let flow: WorkoutSession
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(flow.omitted.isEmpty
                         ? String(localized: "Workout \(flow.session.sessionNumber)")
                         : String(localized: "Short workout"))
                        .dredfitFont(28, weight: .heavy)
                        .tracking(-0.5)
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, 30)
                    if let minutes = flow.planMinutesLeft {
                        Text("≈ \(minutes) min left")
                            .dredfitFont(15)
                            .monospacedDigit()
                            .foregroundStyle(Theme.ink2)
                            .padding(.top, 6)
                            .accessibilityIdentifier("workout-plan-time-left")
                    }

                    ForEach(Array(flow.exercises.enumerated()), id: \.element.id) { index, exercise in
                        row(exercise, status: flow.planStatus(at: index))
                        Divider().overlay(Theme.hairline)
                    }
                    .padding(.top, 14)

                    if !flow.omitted.isEmpty {
                        let names = flow.omitted.map(\.name).formatted(.list(type: .and))
                        Text("Not in today's short workout: \(names)",
                             comment: "Under the plan of a short workout; the argument is a list of exercises. A plain fact, no reproach.")
                            .dredfitFont(13.5)
                            .foregroundStyle(Theme.ink2)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 16)
                            .accessibilityIdentifier("workout-plan-omitted")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
            }

            PrimaryButton(title: String(localized: "Got it")) { dismiss() }
                .accessibilityIdentifier("workout-plan-done")
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.bg)
    }

    /// The plan's own row, so the dose is spelled the way Today spelled it,
    /// with the status under it. One element to VoiceOver: the status is the
    /// last thing said about a movement, never a stop of its own.
    private func row(_ exercise: SessionExercise, status: PlanStatus) -> some View {
        let mark = Image(systemName: status.symbol)
            .dredfitFont(15, weight: .semibold)
            .foregroundStyle(status.color)
            .accessibilityHidden(true)
        let line = ExerciseRow(exercise: exercise,
                               notes: ExerciseRow.notes(exercise, setCameBack: false),
                               opensSheet: false)
        let word = Text(status.title)
            .dredfitFont(13, weight: .semibold)
            .foregroundStyle(status == .now ? Theme.accentText : Theme.ink2)
        return Group {
            // At the accessibility sizes the mark goes down beside its word: a
            // column of its own took the width the names need, and they broke
            // in the middle of a word.
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) {
                    line
                    HStack(alignment: .firstTextBaseline, spacing: 8) { mark; word }
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    mark
                    VStack(alignment: .leading, spacing: 0) { line; word }
                }
            }
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("workout-plan-row-\(exercise.pattern.rawValue)")
    }
}

/// The header capsules' three colours, plus a shape each: colour alone would
/// not tell "done" from "ahead" to everyone.
private extension PlanStatus {
    var symbol: String {
        switch self {
        case .done: "checkmark.circle.fill"
        case .now: "circle.inset.filled"
        case .ahead: "circle"
        case .skipped: "minus.circle"
        }
    }

    var color: Color {
        switch self {
        case .done: Theme.ink
        case .now: Theme.accent
        case .ahead, .skipped: Theme.ink2
        }
    }

    var title: String {
        switch self {
        case .done:
            String(localized: "plan.status.done", defaultValue: "Done",
                   comment: "Status of one exercise in the plan of the workout under way: all its sets are behind. Not a button.")
        case .now:
            String(localized: "plan.status.now", defaultValue: "Now",
                   comment: "Status of one exercise in the plan of the workout under way: the one being done.")
        case .ahead:
            String(localized: "plan.status.ahead", defaultValue: "Ahead",
                   comment: "Status of one exercise in the plan of the workout under way: not started yet.")
        case .skipped:
            String(localized: "plan.status.skipped", defaultValue: "Skipped",
                   comment: "Status of one exercise in the plan of the workout under way: left by “Skip exercise”.")
        }
    }
}
