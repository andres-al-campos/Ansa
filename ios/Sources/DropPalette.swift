/// The colours a drag speaks in: brass is the group the row would join, blue is
/// the exact spot, grey is where it came from.
///
/// The web's `--brass` and `--bar` (`src/index.css`) rather than the system
/// accent, so the same drop reads the same on both screens.

import AnsaCore
import SwiftUI

enum DropPalette {

    /// "This becomes the parent." Warm, and the only warm thing on the screen.
    static let nest = Color(
        light: Color(l: 0.575, c: 0.103, h: 75),
        dark: Color(l: 0.747, c: 0.106, h: 77))

    /// The same gold as words, dark enough to read on white: the web's `--brass-ink`.
    static let nestText = Color(light: Color(l: 0.489, c: 0.086, h: 74), dark: nest)

    /// The lit group's fill and outline: the web's `--drop-fill`, `--drop-edge`.
    static let group = nest.opacity(0.14)
    /// The childless task a drop would go under: the web's `--drop-row`.
    static let leaf = nest.opacity(0.22)
    /// Solid, so it covers the guide it runs down.
    static let groupEdge = Color(
        light: Color(l: 0.682, c: 0.081, h: 78),
        dark: Color(l: 0.605, c: 0.084, h: 77))

    /// How every light in a drag comes and goes: the web's `--light-in` and
    /// `--light-out`. In starts slowly, so a task the finger only passes barely
    /// lights. Out is longer, so leaving is the quieter half.
    static let lightIn = Animation.timingCurve(0.4, 0, 0.6, 1, duration: 0.14)
    static let lightOut = Animation.easeOut(duration: 0.2)
    static func light(_ on: Bool) -> Animation { on ? lightIn : lightOut }

    /// The old place, the same while it's about to be put back, and the same
    /// inside a lit group. The last is picked, not blended: grey over the gold
    /// fill turns muddy. The web's `--lifted`, `--lifted-back`, `--lifted-lit`.
    static let lifted = grey.opacity(0.2)
    static let liftedBack = grey.opacity(0.3)
    static let liftedLit = Color(
        light: Color(l: 0.911, c: 0.010, h: 81),
        dark: Color(l: 0.310, c: 0.010, h: 79))
    private static let grey = Color(
        light: Color(l: 0.563, c: 0.027, h: 260),
        dark: Color(l: 0.706, c: 0.024, h: 261))

    /// "It goes in this gap." The insertion line and its dot.
    static let insert = Color(
        light: Color(l: 0.574, c: 0.105, h: 254),
        dark: Color(l: 0.691, c: 0.099, h: 253))
}

/// Found: the matched words in Search, and the flash on the row a result
/// opens onto.
///
/// `DropPalette.nest`'s brass as a light fill, without the ring that makes a
/// drop target read as "drop here". A drag and an arrival never share the
/// screen, so the shared hue is not read as the same thing.
enum FoundPalette {
    static let mark = Color(
        light: Color(l: 0.575, c: 0.103, h: 75).opacity(0.17),
        dark: Color(l: 0.747, c: 0.106, h: 77).opacity(0.24))

    /// The name with every match on brass, or on grey when the task is done
    /// and the rest of the row is dimmed with it.
    static func marked(_ text: String, _ query: String, dim: Bool = false) -> AttributedString {
        var out = AttributedString(text)
        for r in TreeOps.matchRanges(text, query) {
            guard let lo = AttributedString.Index(r.lowerBound, within: out),
                  let hi = AttributedString.Index(r.upperBound, within: out) else { continue }
            out[lo..<hi].backgroundColor = dim ? Color(.systemFill) : mark
        }
        return out
    }
}

/// The two colours a ticked box speaks in: green when the group is finished
/// too, blue when the task is done but the group is not.
///
/// Kept separate from `DropPalette` despite sharing the blue — that one means
/// "what this drop will do", and one enum for two vocabularies is how a colour
/// acquires a second meaning.
enum DonePalette {

    /// Done, and so is everything around it.
    static let group = Color(
        light: Color(l: 0.505, c: 0.086, h: 164),
        dark: Color(l: 0.717, c: 0.097, h: 165))

    /// Done, but the group it sits in is not finished.
    static let task = Color(
        light: Color(l: 0.574, c: 0.105, h: 254),
        dark: Color(l: 0.691, c: 0.099, h: 253))
}

extension Color {
    /// "Done", dark enough to read on white. `Color.green` is tuned for a dark
    /// ground and lands near 2.3:1 on white, under the 4.5:1 this size needs.
    static let done = Color(
        light: Color(l: 0.489, c: 0.128, h: 148), dark: .green)

    /// Text that steps back: section names, counts, a done task. The system's
    /// own secondary grey is 3.4:1 on white and 3.3:1 on the grouped ground,
    /// under the 4.5:1 text needs; this is 6.0 and 5.4. Dark mode's passes.
    static let quiet = Color(
        light: Color(l: 0.50, c: 0.012, h: 275), dark: Color(.secondaryLabel))

    /// OKLCH, as CSS writes it. Its lightness matches how light a colour looks,
    /// so a step in `l` is the same step in contrast whatever the hue.
    init(l: Double, c: Double, h: Double) {
        let a = c * cos(h * .pi / 180), b = c * sin(h * .pi / 180)
        let x = pow(l + 0.3963377774 * a + 0.2158037573 * b, 3)
        let y = pow(l - 0.1055613458 * a - 0.0638541728 * b, 3)
        let z = pow(l - 0.0894841775 * a - 1.2914855480 * b, 3)
        self.init(
            .sRGBLinear,
            red: 4.0767416621 * x - 3.3077115913 * y + 0.2309699292 * z,
            green: -1.2684380046 * x + 2.6097574011 * y - 0.3413193965 * z,
            blue: -0.0041960863 * x - 0.7034186147 * y + 1.7076147010 * z)
    }

    /// A colour that follows the interface style. SwiftUI has no literal for
    /// this, so the pair goes through UIKit's dynamic provider.
    init(light: Color, dark: Color) {
        self = Color(UIColor { traits in
            UIColor(traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}
