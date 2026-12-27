import XCTest

/// dev/features/outline.md: from the first tap on a row, the keyboard stays up
/// through every edit until Done, or Return on an empty row.
@MainActor
final class KeyboardTests: XCTestCase {
    private var project: String?

    override func tearDown() async throws {
        if let project { try await LocalAPI.remove(project) }
    }

    func testTheKeyboardStaysUntilDone() async throws {
        let name = "drive keys " + String(UUID().uuidString.prefix(6)).lowercased()
        let project = try await LocalAPI.makeProject(name, tasks: ["One", "Two", "Three", "Four", "Five"])
        self.project = project
        var ids: [String: String] = [:]
        for t in ["One", "Two", "Three", "Four", "Five"] {
            ids[t] = try await LocalAPI.child(of: project, text: t)
        }

        let app = XCUIApplication()
        app.launchArguments = ["-countKeyboardDrops", "YES"]
        app.launch()
        app.buttons["Home"].tap()
        let card = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        try need(card.waitForExistence(timeout: 10), "Home doesn't show \"\(name)\". Check that the app reached the local Worker.")
        card.tap()

        let keyboard = app.keyboards.firstMatch
        let counter = app.staticTexts["keyboard-drops"]
        var seen = 0
        var dropped: [String] = []
        var covered: [String] = []
        /// Does one thing, then says whether the keyboard left, even for a moment.
        func step(_ what: String, _ act: () -> Void) async throws {
            act()
            try await Task.sleep(for: .milliseconds(700))
            let now = Int(counter.label) ?? -1
            let up = keyboard.exists && keyboard.frame.minY < app.frame.height
            print("KEYS \(now == seen && up ? "stayed " : "DROPPED") \(what)\(up ? "" : ", and stayed down")")
            if now != seen || !up { dropped.append(what) }
            if up {
                let row = app.descendants(matching: .any)
                    .matching(NSPredicate(format: "hasKeyboardFocus == 1")).firstMatch.frame
                let strip = app.buttons["Indent"].frame
                if row.height < 10 || row.maxY > strip.minY {
                    print("KEYS COVERED \(what): row \(Int(row.minY))…\(Int(row.maxY)), strip \(Int(strip.minY))")
                    covered.append(what)
                }
            }
            seen = now
            if !up, app.buttons["Five"].exists {
                app.buttons["Five"].tap()
                try await Task.sleep(for: .milliseconds(700))
                seen = Int(counter.label) ?? -1
            }
        }
        func box(_ t: String) -> XCUIElement { app.buttons["checkbox \(ids[t]!)"] }

        try need(app.buttons["Two"].waitForExistence(timeout: 5), "\"\(name)\" opened without its rows.")
        app.buttons["Two"].tap()
        try need(keyboard.waitForExistence(timeout: 5),
            "No keyboard. Untick Device → Keyboard → Simulate Hardware Keyboard in Device Hub.")
        try await Task.sleep(for: .milliseconds(700))
        seen = Int(counter.label) ?? -1

        try await step("typing") { app.press("x") }
        try await step("tapping another row") { app.buttons["Three"].tap() }
        try await step("Indent") { app.buttons["Indent"].tap() }
        try await step("Outdent") { app.buttons["Outdent"].tap() }
        try await step("Return on an existing row") { app.press("next") }
        try await step("typing in the new row") { app.press("N", "e", "w") }
        try await step("Return on a new row") { app.press("next") }
        try await step("Indent on an empty new row") { app.buttons["Indent"].tap() }
        try await step("leaving an empty new row for another") { app.buttons["Four"].tap() }
        try await step("ticking another row") { box("One").tap() }
        try await step("ticking the row being typed") { box("Four").tap() }
        try await step("dragging another row") {
            let from = box("Five").coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
                .withOffset(CGVector(dx: -12, dy: 0))
            let to = box("One").coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.1))
                .withOffset(CGVector(dx: -12, dy: 0))
            from.press(forDuration: 0.6, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.4)
        }
        try await step("scrolling") { app.swipeUp(velocity: .slow) }
        try await step("deleting another row") { app.buttons["One"].fullSwipe(left: true, in: app) }
        try await step("dragging the row being typed") {
            let from = box("Four").coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
                .withOffset(CGVector(dx: -12, dy: 0))
            let to = box("Five").coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.1))
                .withOffset(CGVector(dx: -12, dy: 0))
            from.press(forDuration: 0.6, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.4)
        }
        try await step("Backspace on an emptied row") { for _ in 0..<6 { app.press("delete") } }
        try await step("Return on an existing row again") { app.press("next") }
        try await step("Backspace on an empty new row") { app.press("delete") }
        try await step("deleting the row being typed") {
            app.descendants(matching: .any).matching(NSPredicate(format: "hasKeyboardFocus == 1"))
                .firstMatch.fullSwipe(left: true, in: app)
        }

        // Return on an empty row says you're finished, as Done does.
        app.press("next")
        try await Task.sleep(for: .milliseconds(700))
        app.press("next")
        try await Task.sleep(for: .milliseconds(900))
        try need(!keyboard.exists, "Return on an empty new row didn't put the keyboard down. Check submitAdding in OutlineView.swift.")
        app.buttons["Three"].tap()
        try await Task.sleep(for: .milliseconds(900))
        seen = Int(counter.label) ?? -1

        // Under Indent, so there is a parent to fold over it.
        try await step("folding over the row being typed") {
            app.press("next"); app.press("K", "i", "d")
            app.buttons["Indent"].tap()
            app.press("next")
            app.buttons["Kid"].tap()
            app.buttons["Collapse"].firstMatch.tap()
        }

        let up = keyboard.exists
        app.buttons.matching(NSPredicate(format: "label == 'Done' AND NOT identifier BEGINSWITH 'checkbox'")).firstMatch.tap()
        try await Task.sleep(for: .milliseconds(900))
        try need(up && !keyboard.exists, "Done didn't put the keyboard down (or it was already down).")
        try need(dropped.isEmpty, "The keyboard left during: \(dropped.joined(separator: "; ")).")
        try need(covered.isEmpty, "The row being typed was covered after: \(covered.joined(separator: "; ")).")
        print("✓ the keyboard stayed up through every edit until Done")
    }

    /// Return twice ends the session, and leaves no empty task behind.
    func testReturnTwiceLeavesNoEmptyTask() async throws {
        let name = "drive keys " + String(UUID().uuidString.prefix(6)).lowercased()
        let project = try await LocalAPI.makeProject(name, tasks: ["One", "Two"])
        self.project = project
        let app = XCUIApplication()
        app.launch()
        app.buttons["Home"].tap()
        let card = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        try need(card.waitForExistence(timeout: 10), "Home doesn't show \"\(name)\". Check that the app reached the local Worker.")
        card.tap()
        let keyboard = app.keyboards.firstMatch
        let boxes = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'checkbox'"))
        var wrong: [String] = []

        /// Ends a session some way, then looks for an empty task on screen and
        /// on the Worker.
        func ending(_ how: String, _ act: () async throws -> Void) async throws {
            try await act()
            try await Task.sleep(for: .milliseconds(1500))
            let kids = try await LocalAPI.children(of: project)
            print("EMPTY? \(how): keyboard \(keyboard.exists ? "UP" : "down"), \(boxes.count) rows drawn, Worker has \(kids)")
            if keyboard.exists || boxes.count != kids.count || kids.contains(where: { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                wrong.append(how)
            }
            if keyboard.exists { app.buttons.matching(NSPredicate(format: "label == 'Done' AND NOT identifier BEGINSWITH 'checkbox'")).firstMatch.tap() }
        }
        func doubleTapReturn() {
            let next = keyboard.buttons["next"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            next.doubleTap()
        }
        let plus = app.descendants(matching: .any)["Add a task"].firstMatch

        try await ending("tapped row, Return, a word, Return, a word, double-tap Return") {
            app.buttons["Two"].tap(); _ = keyboard.waitForExistence(timeout: 5)
            app.press("next", "g", "o", "next", "u", "p"); doubleTapReturn()
        }
        let names = try await LocalAPI.children(of: project)
        try need(names.count == 4 && names.allSatisfy { $0.first?.isUppercase == true },
                 "Typed two tasks with Return between them and got \(names). Each should be one task starting with a capital: see ReturnPress in OutlineView.swift.")
        try await ending("tapped row, Return, wait, Return") {
            app.buttons["Two"].tap(); _ = keyboard.waitForExistence(timeout: 5)
            app.press("next"); try await Task.sleep(for: .milliseconds(800)); app.press("next")
        }
        try await ending("tapped row, double-tap Return") {
            app.buttons["Two"].tap(); _ = keyboard.waitForExistence(timeout: 5); doubleTapReturn()
        }
        try await ending("plus, Return") {
            plus.tap(); _ = keyboard.waitForExistence(timeout: 5); app.press("next")
        }
        try await ending("plus, a word, double-tap Return") {
            plus.tap(); _ = keyboard.waitForExistence(timeout: 5); app.press("a", "b"); doubleTapReturn()
        }
        try await ending("plus, a word, Return, wait, Return") {
            plus.tap(); _ = keyboard.waitForExistence(timeout: 5); app.press("c", "d", "next")
            try await Task.sleep(for: .milliseconds(800)); app.press("next")
        }
        try await ending("plus, a word, Return, wait, double-tap Return") {
            plus.tap(); _ = keyboard.waitForExistence(timeout: 5); app.press("e", "f", "next")
            try await Task.sleep(for: .milliseconds(800)); doubleTapReturn()
        }
        try need(wrong.isEmpty, "Left an empty task, or the keyboard up, after: \(wrong.joined(separator: "; ")).")
        print("✓ Return twice ended the session each way and left no empty task")
    }

    /// Holding Backspace on an empty row removes it and leaves the row above
    /// alone. The simulator stops repeating when a row empties, so a hold that
    /// starts in text is covered by HeldDeleteTests instead.
    func testAHeldBackspaceStopsAtOneRow() async throws {
        let name = "drive keys " + String(UUID().uuidString.prefix(6)).lowercased()
        let project = try await LocalAPI.makeProject(name, tasks: ["One", "Row above to keep"])
        self.project = project
        let app = XCUIApplication()
        app.launch()
        app.buttons["Home"].tap()
        let card = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        try need(card.waitForExistence(timeout: 10), "Home doesn't show \"\(name)\". Check that the app reached the local Worker.")
        card.tap()
        let keyboard = app.keyboards.firstMatch
        let field = app.descendants(matching: .any).matching(NSPredicate(format: "hasKeyboardFocus == 1")).firstMatch
        func text() -> String { field.value as? String ?? "nothing" }

        app.buttons["Row above to keep"].tap(); _ = keyboard.waitForExistence(timeout: 5)
        app.press("next"); try await Task.sleep(for: .milliseconds(800))
        keyboard.keys["delete"].press(forDuration: 2.5)
        try await Task.sleep(for: .milliseconds(600))
        let held = text()
        print("HELD \(held)")
        try need(held == "Row above to keep", "A held Backspace ran on into the row above and left \"\(held)\". Check HeldDelete.swift.")
        app.press("delete"); try await Task.sleep(for: .milliseconds(600))
        try need(text() == "Row above to kee", "A new press after letting go should delete one letter, and left \"\(text())\". Check HeldDelete.swift.")
        print("✓ a held Backspace removes one row and stops")
    }
}
