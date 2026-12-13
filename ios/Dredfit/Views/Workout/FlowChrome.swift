//
//  The small pieces every timed block of the workout flow shares: the header,
//  the big rolling countdown number, the set dots and the "ⓘ technique"
//  affordance. One look, defined once — the warm-up, rest and cool-down
//  screens assemble these instead of restating them. The escapes and the rest
//  ring are the same idea and live beside this, in FlowChrome+Controls and
//  FlowChrome+Rest.
//

import SwiftUI

/// The bar every timed phase wears: the way out on the left, what the screen
/// is in the middle, the plan on the right, and the per-exercise capsules
/// underneath. The rating and milestone screens carry no header at all, so
/// this view never knows about them.
struct FlowHeader: View {
    let title: String
    /// 0 hides the capsule row — the warm-up is not an exercise yet.
    let steps: Int
    /// How many exercises are BEHIND: the capsules before this index are
    /// done, the one AT it is the movement under way, and the rest are ahead.
    /// "The movement under way" is only what it means while one IS under way.
    ///
    /// So `steps` itself is the honest value for a phase where none is —
    /// every capsule then reads done. The cool-down is that phase: `exIndex`
    /// stays on the last exercise on the way into it, so a caller passing
    /// `exIndex` there would paint the last capsule accent — the colour used
    /// for the movement running now — for the whole cool-down.
    let doneIndex: Int
    /// What is left of the session, or nil on the screens that carry a
    /// countdown of their own. The decision about the length of the workout is
    /// taken inside it, so the number has to follow the decision: it drops
    /// the moment a set is skipped.
    var minutesLeft: Int?
    /// False while a hold is under way (`holdUnderWay`): the plan stands down
    /// with the technique button, for the same reason — a sheet over a clock
    /// that is on the person would let the hold run out under it and be
    /// credited in full.
    let planEnabled: Bool
    var onPlan: () -> Void
    var onExit: () -> Void

    var body: some View {
        let exit = String(localized: "Exit")
        let plan = String(localized: "flow.plan", defaultValue: "Plan",
                          comment: "Button in the workout's header: the list of its exercises. One short word, like “Exit” opposite.")
        VStack(spacing: 10) {
            HStack {
                endButton(exit, balancing: plan, alignment: .leading,
                          identifier: "workout-exit", enabled: true, action: onExit)
                Spacer()
                Text(title)
                    .dredfitFont(13, weight: .semibold)
                    .kerning(0.5)
                    // ink2, not ink3: this is information, not decoration.
                    .foregroundStyle(Theme.ink2)
                    // One line at any text size: "Short workout · 1 / 3"
                    // wrapped to three pushes the work screen's own buttons
                    // off it. Shrunk this far it is still no smaller than at
                    // the default size.
                    .lineLimit(1)
                    .minimumScaleFactor(0.35)
                Spacer()
                endButton(plan, balancing: exit, alignment: .trailing,
                          identifier: "workout-plan", enabled: planEnabled, action: onPlan)
            }
            if steps > 0 {
                HStack(spacing: 5) {
                    ForEach(0..<steps, id: \.self) { i in
                        // Three states, as `BlockDots` below draws the
                        // warm-up and the cool-down. Filling the CURRENT
                        // exercise as done would overstate the bar by a whole
                        // movement: the first set would open with a capsule
                        // already filled, and "nearly there" would be a state
                        // the row could not show.
                        //
                        // The capsules still AHEAD take ink2, not hairline.
                        // hairline is 1.17:1 on `bg` in the light scheme, so
                        // the track the finished capsules are measured against
                        // would not be on the screen at all. ink2 is the
                        // quietest neutral clearing the 3:1 graphics floor in
                        // both schemes (4.96 / 6.97) and still reads a long
                        // way lighter than the ink of a finished exercise
                        // (18.7), so the three states stay three.
                        Capsule()
                            .fill(i < doneIndex
                                  ? Theme.ink
                                  : (i == doneIndex ? Theme.accent : Theme.ink2))
                            .frame(height: 4)
                    }
                }
                .frame(width: 200)
                // Dimmed with the button it stands for; a tap on it then
                // reaches `openPlan`, which turns it away.
                .opacity(planEnabled ? 1 : 0.3)
                // The bar IS the plan, so a tap on it opens the plan. 44 pt to
                // the finger and 4 to the layout: the padding is taken back,
                // and `zIndex` keeps the reach over the texts beside it.
                // Hidden from VoiceOver, where the button above already does
                // this and the capsules say nothing.
                .padding(.vertical, 20)
                .contentShape(Rectangle())
                .onTapGesture(perform: onPlan)
                .padding(.vertical, -20)
                .zIndex(1)
                .accessibilityHidden(true)
            }
            if let minutesLeft {
                // ink2 and 12 pt: an answer to "how much longer", not a
                // deadline. It is deliberately not a countdown — the clock is
                // nobody's business here, and what moves this number is what
                // the person decides to do.
                Text("≈ \(minutesLeft) min left")
                    .dredfitFont(12)
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink2)
                    .accessibilityIdentifier("time-left")
            }
        }
        .padding(.top, 12)
    }

    /// One end of the top row. The title is centred by two equal ends, so each
    /// lays the other's word out invisibly under its own and both come out as
    /// wide as the wider of the two, in any language and at any text size.
    /// 44 pt: a bare 14 pt label is about 17, and "Exit" is the control
    /// someone reaches for when a set has gone wrong.
    private func endButton(_ title: String, balancing other: String, // swiftlint:disable:this function_parameter_count
                           alignment: Alignment, identifier: String, enabled: Bool,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack(alignment: alignment) {
                Text(title)
                Text(other).hidden().accessibilityHidden(true)
            }
            .dredfitFont(14)
            // ink2, not ink3: ink3 (~2.4:1) fails contrast for
            // interactive text.
            .foregroundStyle(Theme.ink2)
            .frame(minWidth: 44, minHeight: 44, alignment: alignment)
            .contentShape(Rectangle())
        }
        // Dimmed AND disabled, as the adjuster's ends at a bound: the place
        // stays, the tap goes nowhere, and VoiceOver hears "dimmed".
        .opacity(enabled ? 1 : 0.3)
        .disabled(!enabled)
        // Ahead of the title, which shrinks to one line: at the largest text
        // sizes the ends were narrowed first and "Exit" broke mid-word.
        .layoutPriority(1)
        .accessibilityIdentifier(identifier)
    }
}

/// A timed screen laid out in the room under the header, and scrolled once it
/// outgrows it. At the accessibility sizes the work and rest screens come out
/// taller than the phone, and a stack taller than its room is centred on it:
/// the header went up under the status bar and past the top edge, Exit out of
/// reach, and the screen's own button down past the bottom.
///
/// The blocks' scroll (`BlockLayout`), without their footer: given at least
/// the whole room, the screen's spacers spread it exactly as they did without
/// a scroll, and `basedOnSize` leaves a screen that fits nothing to scroll.
/// Not `ViewThatFits`: SwiftUI measured its candidates on its render thread,
/// where the set dots' `ForEach` failed the main-actor check and took the app
/// down while a hold ran.
///
/// The scroll spans the margins and gives them back inside: a scroll clips
/// to its bounds, and the rest ring, 330 pt and its stroke on a 327 pt column
/// of a 375 pt phone, was cut flat on both sides where it used to reach into
/// the margin.
///
/// Switched off while the screen fits: a live scroll holds a touch back
/// before it lets a button see it, and the adjuster's press-and-hold, which
/// starts counting from the touch, made three or four steps in a one-second
/// press instead of five. Until the first measurement it stays on, so a tall
/// screen is never left without one.
///
/// Back at its top when `scrollsUpOn` changes and when `scrollsUpWhen` turns
/// true. A screen that moves on in place kept the scroll the last one was left
/// at, and the controls that move it on are at the bottom: a skip opened the
/// next exercise with its name above the header, and a hold started from the
/// bottom of its intro ran with its name up there — on a small phone its count
/// too — while the person was on the floor, holding it. Not when a hold stops:
/// whoever scrolled down to Stop is left there, by what follows it.
struct ScrollsWhenTall<Content: View>: View {
    let margin: CGFloat
    var scrollsUpOn: [Int] = []
    var scrollsUpWhen = false
    @ViewBuilder var content: Content

    @State private var contentHeight: CGFloat = .infinity
    private static var top: String { "top" }

    var body: some View {
        GeometryReader { geometry in
            ScrollViewReader { scroll in
                ScrollView {
                    content
                        .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
                        .padding(.horizontal, margin)
                        .id(Self.top)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDisabled(contentHeight <= geometry.size.height + 0.5)
                .onChange(of: scrollsUpOn) { scroll.scrollTo(Self.top, anchor: .top) }
                .onChange(of: scrollsUpWhen) { _, now in if now { scroll.scrollTo(Self.top, anchor: .top) } }
            }
        }
        .padding(.horizontal, -margin)
    }
}

/// The big rolling number with the word under it: the unit while a position
/// is simply running itself down, or the STATE when the screen is doing
/// something else with the same 112 pt digit.
struct CountdownNumber: View {
    let value: Int
    let identifier: String
    /// Paused (issue #61) the number dims and the unit gives way to the
    /// state, so a glance says why nothing is moving.
    var paused = false
    /// What the number IS, when that is not seconds of the position itself —
    /// already localized by the caller, which is why it prints verbatim.
    ///
    /// nil is the ordinary case. The transition passes "Get ready", because
    /// it shares the name and the big number with a running move, and it is
    /// read by someone on the way into a position. The word goes under the
    /// digit, where the eye is, as the work screen's own caption does
    /// (`WorkoutFlowView.loadCaption`).
    var caption: String?

    var body: some View {
        VStack(spacing: 4) {
            Text("\(value)")
                .dredfitFont(112, weight: .heavy, cap: 150)
                .tracking(-4)
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: true))
                .foregroundStyle(paused ? Theme.ink2 : Theme.ink)
                .accessibilityIdentifier(identifier)
                // Same trait, same reason as the rest ring: a figure that
                // moves once a second must not make the reader talk over
                // itself while somebody is trying to hear where it is.
                .accessibilityAddTraits(.updatesFrequently)
            // Paused outranks the caption: a frozen "Get ready" would say what
            // the screen is FOR while hiding that it is not doing it.
            if paused {
                Text("Paused")
                    .dredfitFont(15, weight: .semibold)
                    .foregroundStyle(Theme.accentText)
            } else if let caption {
                // Accented like "Paused" above, and never ink3: this is the
                // screen saying something beyond the ordinary.
                Text(verbatim: caption)
                    .dredfitFont(15, weight: .semibold)
                    .foregroundStyle(Theme.accentText)
                    // On the block screens the position's name already
                    // speaks the phrase ("Get ready: <name>"), so without this
                    // VoiceOver says "Get ready" twice in a row. Hiding the
                    // CAPTION and not the number keeps `getready-countdown` in
                    // the tree, which the UI tests query by identifier.
                    .accessibilityHidden(true)
            } else {
                Text("sec")
                    .dredfitFont(15)
                    .foregroundStyle(Theme.ink2)
            }
        }
    }
}

/// One definition for the warm-up, the cool-down and the transition — three
/// copies would drift.
struct BlockDots: View {
    let count: Int
    let current: Int
    /// True on the transition, where the dot at `current` is the position
    /// ABOUT to run rather than the one under way.
    var upcoming = false

    /// 10 pt at the default text size, and it grows with the text. The dots
    /// are the whole of what this row says, and somebody who has turned text
    /// up has already told the phone they cannot read what it draws at 10.
    @ScaledMetric(relativeTo: .caption) private var dotSize: CGFloat = 10

    var body: some View {
        HStack(spacing: 10) {
            ForEach(0..<count, id: \.self) { i in
                dot(i).frame(width: dotSize, height: dotSize)
            }
        }
    }

    @ViewBuilder
    private func dot(_ i: Int) -> some View {
        if upcoming && i == current {
            // Outlined rather than filled, and only here: on the transition
            // this position has not started, and a solid accent dot would say
            // it had.
            Circle().strokeBorder(Theme.accent, lineWidth: 2)
        } else {
            // The dots still ahead take ink2 for the reason the header
            // capsules do: hairline is 1.17:1 on `bg` in the light scheme, so
            // "three of nine" would be drawn as three dots and nothing.
            Circle().fill(i < current
                          ? Theme.ink
                          : (i == current ? Theme.accent : Theme.ink2))
        }
    }
}

/// The "ⓘ technique" affordance — one look shared by the work screen, the
/// rest screen and the warm-up/cool-down positions (issue #34).
struct TechniqueButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(String(localized: "technique"), systemImage: "info.circle")
                .dredfitFont(14, weight: .medium)
                .foregroundStyle(Theme.ink2)
                // 44 pt, like the two escapes in FlowChrome+Controls — and
                // for a harder reason. This one is offered on five screens,
                // three of them mid-effort, where the hand that reaches for it
                // is the hand that just did the set. The bare label is about
                // 17 pt tall.
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        // Without an identifier the button answers only to its English
        // label, and a localized run cannot open the sheet at all.
        .accessibilityIdentifier("technique")
    }
}
