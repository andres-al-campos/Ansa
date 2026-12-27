#if DEBUG
import SwiftUI

/// Counts each time the keyboard starts to leave, for KeyboardTests. A drop
/// that comes straight back is a stutter you can see and a UI test can't: by the
/// time it looks, the keyboard is up again.
///
/// Drawn only when launched with `-countKeyboardDrops YES`.
struct KeyboardDrops: View {
    @State private var count = 0

    var body: some View {
        if UserDefaults.standard.bool(forKey: "countKeyboardDrops") {
            Text(verbatim: "\(count)")
                .font(.system(size: 6))
                .allowsHitTesting(false)
                .accessibilityIdentifier("keyboard-drops")
                .onReceive(NotificationCenter.default.publisher(
                    for: UIResponder.keyboardWillHideNotification)) { _ in count += 1 }
        }
    }
}
#endif
