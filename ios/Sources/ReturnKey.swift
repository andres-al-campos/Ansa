import ObjectiveC
import UIKit

/// One press of Return in a text view. Whoever handles it sets `taken`, and
/// then no line break is typed.
@MainActor
final class ReturnPress {
    static let pressed = Notification.Name("ansa.returnPressed")
    let view: UITextView
    var taken = false
    init(_ view: UITextView) { self.view = view }
}

/// Reports Return as it is pressed, before it becomes text.
///
/// A vertical-axis `TextField` only shows Return as a line break in its text,
/// which SwiftUI hands over a moment later. A second Return in that moment was
/// overwritten by the next row's text, so a quick double Return left the
/// keyboard up on an empty row. This wraps `insertText` for every text view, as
/// `EmptyBackspace` does `deleteBackward`. A press nobody takes types as before.
enum ReturnKey {
    static func install() { _ = installed }

    private static let installed: Void = {
        let selector = #selector(UITextView.insertText(_:))
        guard let method = class_getInstanceMethod(UITextView.self, selector) else { return }
        typealias Original = @convention(c) (UITextView, Selector, NSString) -> Void
        let original = unsafeBitCast(method_getImplementation(method), to: Original.self)
        let wrapped: @convention(block) (UITextView, NSString) -> Void = { view, text in
            // UIKit only calls this on the main thread.
            let isReturn = text == "\n"
            let taken = MainActor.assumeIsolated {
                guard isReturn else { return false }
                let press = ReturnPress(view)
                NotificationCenter.default.post(name: ReturnPress.pressed, object: press)
                return press.taken
            }
            if !taken { original(view, selector, text) }
        }
        let replacement = imp_implementationWithBlock(wrapped)
        if !class_addMethod(
            UITextView.self, selector, replacement, method_getTypeEncoding(method))
        {
            method_setImplementation(method, replacement)
        }
    }()
}
