//
// One line of a plan: the movement, its number, and the sentences that say why
// the number is what it is — including the one that says the number does not
// count the last set at all, because that set is a probe. Shared by Today, the
// next-workout sheet and the plan inside the workout, so all three draw the
// same card and cannot drift into different explanations of the same plan.
//

import SwiftUI
import DredfitCore

struct ExerciseRow: View {
    let exercise: SessionExercise
    /// The pill rides INLINE at the end of the name and wraps with it as a
    /// unit: the longest catalog name is wider than the content column by
    /// itself, so a sibling HStack pill would push the load off screen. Not
    /// an ellipsis either — sibling variations differ at the END of the name.
    var badge: String?
    /// Lines under the number, saying why it is the number it is. Under the
    /// number and not beside it — the sentence is longer than the column, and
    /// the load must keep its place.
    ///
    /// A LIST because several can be true at once: an easier variation is
    /// about the name on the left, a set that came back or an addition of the
    /// person's own is about the number on the right, and a probe is about a
    /// set the number does not count at all. Joined into one sentence they
    /// would read as one fact in several halves.
    var notes: [String] = []
    /// False where the row is only read: a chevron promises a screen behind
    /// the tap.
    var opensSheet = true
    @Environment(\.displayScale) private var displayScale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Both feed the cache key: the pill is a bitmap, so what the palette
    /// resolved to when it was rendered is baked in.
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                nameWithBadge
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(shortLoad)
                    .dredfitFont(15.5)
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink2)
                if opensSheet {
                    Image(systemName: "chevron.right")
                        .dredfitFont(12, weight: .semibold)
                        .foregroundStyle(Theme.ink3.opacity(0.7))
                }
            }
            ForEach(notes, id: \.self) { note in
                Text(note)
                    .dredfitFont(12.5)
                    .foregroundStyle(Theme.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.vertical, 4)
    }

    /// The words for a set that came back. Static and here rather than in
    /// either screen: Today and the next-workout sheet draw the same card and
    /// must not drift into two different explanations.
    ///
    /// The store answers whether there is anything to say
    /// (`AppStore.aSetJustCameBack(in:)`); the sentence for it lives on this
    /// side of the line, with the view that draws it.
    ///
    /// It says what happened to the number and nothing about the body:
    /// nothing here measures one. The set comes back by the plan's own rule —
    /// a rise hands a cut set back once the hold has run out — and the same
    /// words reach somebody who took sets off last time because they were ill.
    static func note(setCameBack: Bool) -> String? {
        guard setCameBack else { return nil }
        return String(localized: "A set is back.")
    }

    /// The probe's note: `sets` on an exercise that carries a probe is already
    /// one LOWER — the probe replaces the last of them — so a plan of three
    /// sets where the third is a probe renders as "2 × 15" and would say
    /// nothing about the third at all. The announced duration counts that set,
    /// so the row says it too.
    ///
    /// It names the movement, because the whole point of the probe is that the
    /// last set is a DIFFERENT exercise — the next variation up.
    static func probeNote(_ exercise: SessionExercise) -> String? {
        guard let probe = exercise.probe else { return nil }
        return String(localized: "plan.probeNote",
                      defaultValue: "Then a probe: one set of \(probe.name) · \(probe.display)")
    }

    /// About the NAME rather than the number: a movement standing on an
    /// easier variation than the last workout left it on has changed under a
    /// name the person recognises, and a row that got easier by itself reads
    /// as a bug exactly the way one that got harder does.
    ///
    /// Two sentences, because in one of the two cases the app knows the cause
    /// and saying it is the whole answer: the athlete pulled "make it easier"
    /// themselves. That case stands ALONE rather than narrowing the other —
    /// it comes from the stamp the handle writes, while
    /// `aVariationJustDropped` needs a last record that carries positions.
    /// The other movers (among them the blind-zone decay, an accepted
    /// comeback and a fresh start) are not named, because a note that guessed
    /// at one of them would be wrong about the rest.
    static func variationNote(easedByHand: Bool, dropped: Bool) -> String? {
        if easedByHand {
            return String(localized: "plan.easedByHand",
                          defaultValue: "You made this one easier.")
        }
        guard dropped else { return nil }
        return String(localized: "plan.variationDropped",
                      defaultValue: "An easier variation than last time.")
    }

    /// The part of this plan the person asked for themselves on the last
    /// workout's summary. Said in the plan's own row, where the number
    /// stands: a rise that was your decision must not read as the app's — the
    /// step-down note above exists for exactly the mirror case.
    static func raisedNote(steps: Int, unit: LoadUnit) -> String? {
        guard steps > 0 else { return nil }
        return String(localized: "plan.raised",
                      defaultValue: "\(RaiseLabel.text(steps: steps, unit: unit)) — your addition")
    }

    /// The words for a push the pull slot's cap took sets from
    /// (`AppStore.setsJustHeldBackByThePulls(in:)`). A push never shows more
    /// sets than the weaker pull branch stands on, so a pull set skipped
    /// shows up on the push rows. With the bar on, the branch that caps is
    /// usually not in today's plan — so the line names the pulls, never a row
    /// on screen — and "fewer" rather than a count: the cap can take more
    /// than one set at once. "For now" because the set comes back with the
    /// pull's, and the row then says so.
    static func pullsNote(heldBack: Bool) -> String? {
        guard heldBack else { return nil }
        return String(localized: "plan.heldBackByPulls",
                      defaultValue: "Fewer sets for now — pushes keep pace with your pulls.")
    }

    /// All of them, in the order they are read: what happened to the name on
    /// the left, then to the number on the right, then what stands after
    /// both. One place, so Today and the next-workout sheet cannot drift into
    /// two explanations of one plan.
    ///
    /// The last four carry a default because `false` (or zero) here means
    /// "no claim", never "did not happen" — a caller with nothing to say says
    /// nothing. Both screens pass all six explicitly; the defaults keep the
    /// two-argument form the tests pin readable.
    static func notes(_ exercise: SessionExercise, setCameBack: Bool,
                      easedByHand: Bool = false,
                      variationDropped: Bool = false,
                      raisedSteps: Int = 0,
                      heldBackByPulls: Bool = false) -> [String] {
        [variationNote(easedByHand: easedByHand, dropped: variationDropped),
         raisedNote(steps: raisedSteps, unit: exercise.unit),
         note(setCameBack: setCameBack),
         pullsNote(heldBack: heldBackByPulls),
         probeNote(exercise)].compactMap { $0 }
    }

    /// Text concatenation is the only SwiftUI flow that lets the pill follow
    /// the last word and wrap with it, so it travels as an inline image.
    private var nameWithBadge: some View {
        var name = Text(exercise.name)
        if let badge,
           let pill = BadgePill.image(text: badge, scale: displayScale,
                                      typeSize: dynamicTypeSize,
                                      colorScheme: colorScheme,
                                      contrast: colorSchemeContrast) {
            name = name + Text(verbatim: " ")
                + Text(Image(uiImage: pill)).baselineOffset(-4)
        }
        return name
            .dredfitFont(16.5, weight: .medium)
            .foregroundStyle(Theme.ink)
            .accessibilityLabel(badge.map { Text(verbatim: "\(exercise.name), \($0)") }
                ?? Text(verbatim: exercise.name))
    }

    private var shortLoad: String {
        let side = exercise.perSide ? String(localized: " /side") : ""
        // An uneven plan spells its sets out — "9-8-8". This is where the
        // sub-step becomes visible: a session that moved only the sub-step
        // would otherwise read as "nothing changed". Explicit keys, not the
        // bare "%@%@" a plain interpolation would mint.
        if let loads = exercise.loads {
            let spelled = loads.map(String.init).joined(separator: "-")
            switch exercise.unit {
            case .reps: return String(localized: "plan.perSet",
                                      defaultValue: "\(spelled)\(side)")
            case .hold: return String(localized: "plan.perSetHold",
                                      defaultValue: "\(spelled) s\(side)")
            }
        }
        switch exercise.unit {
        case .reps: return String(localized: "\(exercise.sets) × \(exercise.load)\(side)")
        case .hold: return String(localized: "\(exercise.sets) × \(exercise.load) s\(side)")
        }
    }
}

/// Cached per text, display scale, Dynamic Type size AND appearance.
/// `ink` on accentSoft — accentText on that fill is 4.20:1 in the dark
/// scheme and accent itself 2.91:1 in the light one, so neither carries an
/// 11 pt pill (I-21; the pair is gated in `BrandPaletteTests`).
///
/// The appearance is part of the key because the product here is a BITMAP:
/// `ImageRenderer` resolves the two tokens once, at render time, and both
/// have four values in the asset catalog. Keyed on the text alone, a pill
/// drawn on a light Today would survive into dark mode — light accentSoft on
/// the dark card.
///
/// The key alone would only guarantee a re-render; the render also has to
/// land on the appearance it is keyed for, and inside `ImageRenderer` a
/// `Theme` token would resolve against whatever the renderer inherits. So
/// the two colours arrive already resolved, from `Theme.badgePillColors`.
///
/// Nothing invalidates the cache, and nothing needs to: a stale entry is
/// unreachable rather than wrong, and one badge text costs at most four
/// entries per display scale and Dynamic Type size.
///
/// Not file-private: `BadgePillTests` tells two appearances of one bitmap
/// apart, and it needs the entry point.
@MainActor
enum BadgePill {
    private static var cache: [String: UIImage] = [:]

    static func image(text: String, scale: CGFloat,
                      typeSize: DynamicTypeSize,
                      colorScheme: ColorScheme,
                      contrast: ColorSchemeContrast) -> UIImage? {
        let key = "\(text)|\(scale)|\(typeSize)|\(colorScheme)|\(contrast)"
        if let hit = cache[key] { return hit }
        let palette = Theme.badgePillColors(colorScheme: colorScheme, contrast: contrast)
        let renderer = ImageRenderer(content:
            Text(text)
                .dredfitFont(11, weight: .semibold)
                .foregroundStyle(palette.text)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(palette.fill, in: Capsule())
                .environment(\.dynamicTypeSize, typeSize)
        )
        renderer.scale = scale
        guard let image = renderer.uiImage else { return nil }
        cache[key] = image
        return image
    }
}
