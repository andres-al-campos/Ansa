import XCTest

extension XCUIElement {
    /// A full swipe to the far edge, held there, the way a thumb commits a
    /// row's action. XCUITest's own swipeLeft/Right stop short of committing.
    func fullSwipe(left: Bool, in app: XCUIApplication) {
        // A right swipe starts clear of the screen's left 64pt, which the
        // back swipe keeps to itself (`TouchOwner.rowFreeStrip`).
        let start = coordinate(withNormalizedOffset: CGVector(dx: left ? 0.9 : 0.3, dy: 0.5))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: left ? 0.02 : 0.98, dy: 0))
            .withOffset(CGVector(dx: 0, dy: start.screenPoint.y))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .default, thenHoldForDuration: 0.1)
    }
}

extension XCUIApplication {
    /// Presses the on-screen keys, as a thumb does. Not `typeText`: that makes
    /// the keyboard leave and come back on its own, which blinks it and lets
    /// the list fall behind it, and the app gets the blame.
    func press(_ keys: String...) {
        for k in keys {
            // A letter's key is named by the case it would type.
            let key = [keyboards.keys[k], keyboards.keys[k.uppercased()], keyboards.keys[k.lowercased()], keyboards.buttons[k]]
                .first { $0.exists }
            guard let key else {
                XCTFail("No \"\(k)\" key on screen. Check that the keyboard is up and shows letters.")
                continue
            }
            key.tap()
        }
    }
}
