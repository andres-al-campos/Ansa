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
        light: Color(red: 0.612, green: 0.435, blue: 0.157),
        dark: Color(red: 0.827, green: 0.643, blue: 0.361))

    /// The lit group's fill and outline: the web's `--drop-fill`, `--drop-edge`.
    static let group = nest.opacity(0.14)
    /// The childless task a drop would go under: the web's `--drop-row`.
    static let leaf = nest.opacity(0.22)
    /// Solid, so it covers the guide it runs down.
    static let groupEdge = Color(
        light: Color(red: 0.709, green: 0.576, blue: 0.368),
        dark: Color(red: 0.620, green: 0.482, blue: 0.271))

    /// How every light in a drag comes and goes: the web's `--light-in` and
    /// `--light-out`. In starts slowly, so a task the finger only passes barely
    /// lights. Out is longer, so leaving is the quieter half.
    static let lightIn = Animation.timingCurve(0.4, 0, 0.6, 1, duration: 0.14)
    static let lightOut = Animation.easeOut(duration: 0.22)
    static func light(_ on: Bool) -> Animation { on ? lightIn : lightOut }

    /// The old place, the same while it's about to be put back, and the same
    /// inside a lit group. The last is picked, not blended: grey over the gold
    /// fill turns muddy. The web's `--lifted`, `--lifted-back`, `--lifted-lit`.
    static let lifted = grey.opacity(0.2)
    static let liftedBack = grey.opacity(0.3)
    static let liftedLit = Color(
        light: Color(red: 0.898, green: 0.882, blue: 0.855),
        dark: Color(red: 0.200, green: 0.188, blue: 0.169))
    private static let grey = Color(
        light: Color(red: 0.424, green: 0.463, blue: 0.525),
        dark: Color(red: 0.596, green: 0.631, blue: 0.690))

    /// "It goes in this gap." The insertion line and its dot.
    static let insert = Color(
        light: Color(red: 0.290, green: 0.482, blue: 0.710),
        dark: Color(red: 0.435, green: 0.624, blue: 0.847))
}

/// Found: the matched words in Search, and the flash on the row a result
/// opens onto.
///
/// `DropPalette.nest`'s brass as a light fill, without the ring that makes a
/// drop target read as "drop here". A drag and an arrival never share the
/// screen, so the shared hue is not read as the same thing.
enum FoundPalette {
    static let mark = Color(
        light: Color(red: 0.612, green: 0.435, blue: 0.157).opacity(0.17),
        dark: Color(red: 0.827, green: 0.643, blue: 0.361).opacity(0.24))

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
        light: Color(red: 0.173, green: 0.455, blue: 0.341),
        dark: Color(red: 0.392, green: 0.718, blue: 0.584))

    /// Done, but the group it sits in is not finished.
    static let task = Color(
        light: Color(red: 0.290, green: 0.482, blue: 0.710),
        dark: Color(red: 0.435, green: 0.624, blue: 0.847))
}

extension Color {
    /// "Done", dark enough to read on white. `Color.green` is tuned for a dark
    /// ground and lands near 2.3:1 on white, under the 4.5:1 this size needs.
    static let done = Color(
        light: Color(red: 0.10, green: 0.45, blue: 0.20), dark: .green)

    /// A colour that follows the interface style. SwiftUI has no literal for
    /// this, so the pair goes through UIKit's dynamic provider.
    init(light: Color, dark: Color) {
        self = Color(UIColor { traits in
            UIColor(traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}
