import XCTest

/// dev/features/reorganize.md: long-press a row's bullet and drag it, and the row
/// moves there. Three goes above One; the order is read back from the Worker.
@MainActor
final class ReorganizeTests: XCTestCase {
    private var project: String?

    override func tearDown() async throws {
        if let project { try await LocalAPI.remove(project) }
    }

    func testDraggingABulletMovesItsRow() async throws {
        let (app, project) = try await open(["One", "Two", "Three"])
        let one = try await LocalAPI.child(of: project, text: "One")
        let three = try await LocalAPI.child(of: project, text: "Three")
        // The top edge of One's row, at the same depth.
        try drag(app, three, to: one, at: 0.1, hold: 0.4)

        let want = ["Three", "One", "Two"]
        var order: [String] = []
        for _ in 0..<20 where order != want {
            order = try await LocalAPI.children(of: project)
            if order != want { try await Task.sleep(for: .milliseconds(250)) }
        }
        try need(order == want,
            "After dragging Three's bullet to the top, the Worker's order is \(order), not \(want). Check armGesture and the carry in ReorderDrag.swift, then the move op.")

        print("✓ dragged Three's bullet above One; the order is now \(want.joined(separator: ", "))")
    }

    /// Dropped where its own children were, a task goes back. Then, held over
    /// a folded task, it opens that and lands inside.
    func testPuttingBackAndOpeningAFold() async throws {
        let (app, project) = try await open(["Rooms", "Trips"])
        let rooms = try await LocalAPI.child(of: project, text: "Rooms")
        let trips = try await LocalAPI.child(of: project, text: "Trips")
        try await LocalAPI.add(["Kitchen", "Attic"], under: rooms)
        try await LocalAPI.add(["Lisbon"], under: trips)
        let lisbon = try await LocalAPI.child(of: trips, text: "Lisbon")
        try need(app.buttons["checkbox \(lisbon)"].waitForExistence(timeout: 10),
            "Lisbon, added from another device, never showed. Check sync, then the rows in OutlineView.swift.")

        try drag(app, trips, to: lisbon, at: 0.5, hold: 0.8)
        try await Task.sleep(for: .seconds(1))
        let kept = try await LocalAPI.children(of: project)
        try need(kept == ["Rooms", "Trips"],
            "Dropping Trips on its own child moved it: \(kept). Check the lifted rows in DropTarget.swift.")

        let kitchen = try await LocalAPI.child(of: rooms, text: "Kitchen")
        let box = app.buttons["checkbox \(rooms)"]
        bullet(box, at: 0.5).tap()
        try need(app.buttons["checkbox \(kitchen)"].waitForNonExistence(timeout: 5),
            "Tapping Rooms' bullet didn't fold it. Check the bullet's tap in OutlineView.swift.")
        try drag(app, trips, to: rooms, at: 0.5, hold: 1.8)
        try need(app.buttons["checkbox \(kitchen)"].waitForExistence(timeout: 3),
            "Holding over folded Rooms didn't open it. Check heldFold in OutlineView.swift.")
        var inside: [String] = []
        for _ in 0..<20 where inside.first != "Trips" {
            inside = try await LocalAPI.children(of: rooms)
            if inside.first != "Trips" { try await Task.sleep(for: .milliseconds(250)) }
        }
        try need(inside == ["Trips", "Kitchen", "Attic"],
            "Dropped into Rooms, the Worker has \(inside). Check dropOp in DropTarget.swift.")
        print("✓ dropping on its own child puts a task back; holding over a fold opens it and drops inside")
    }

    /// Over a childless task a drop goes inside it. Under its row, the finger
    /// sliding left past the group's line takes the task out of the group.
    func testIntoAChildlessTaskAndOutOfAGroup() async throws {
        let (app, project) = try await open(["Trips", "Later"])
        let trips = try await LocalAPI.child(of: project, text: "Trips")
        try await LocalAPI.add(["Lisbon", "Porto", "Faro"], under: trips)
        let lisbon = try await LocalAPI.child(of: trips, text: "Lisbon")
        let porto = try await LocalAPI.child(of: trips, text: "Porto")
        let faro = try await LocalAPI.child(of: trips, text: "Faro")
        try need(app.buttons["checkbox \(faro)"].waitForExistence(timeout: 10),
            "Faro, added from another device, never showed. Check sync, then the rows in OutlineView.swift.")

        try drag(app, faro, to: lisbon, at: 0.95, dx: -50, hold: 1.5)
        try await expect(["Trips", "Faro", "Later"], in: project,
            "Sliding left under Lisbon should put Faro after all of Trips. Check laneAt in TreeMoves.swift.")
        // Its own bottom edge is a gap: slid left there, it leaves the group.
        try drag(app, porto, to: porto, at: 1.2, dx: -50, hold: 1.5)
        try await expect(["Trips", "Porto", "Faro", "Later"], in: project,
            "Sliding left at Porto's own bottom edge should put it after all of Trips. Check the lifted row in DropTarget.swift.")
        // The empty space under the list, whatever the level.
        let later = try await LocalAPI.child(of: project, text: "Later")
        try drag(app, porto, to: later, at: 5, dx: 80, hold: 1.5)
        try await expect(["Trips", "Faro", "Later", "Porto"], in: project,
            "Dropped under the list, Porto should be its last task. Check the space past the last row in DropTarget.swift.")
        try drag(app, porto, to: lisbon, at: 0.5, hold: 1.5)
        try await expect(["Porto"], in: lisbon,
            "Porto dropped on childless Lisbon should be its child. Check dropTargetAt in DropTarget.swift.")
        print("✓ sliding left leaves the group, from its own edge too; dropping on a childless task goes inside it")
    }

    /// The Worker's order for `parent`, once it is `want` or five seconds pass.
    private func expect(_ want: [String], in parent: String, _ why: String) async throws {
        var got: [String] = []
        for _ in 0..<20 where got != want {
            got = try await LocalAPI.children(of: parent)
            if got != want { try await Task.sleep(for: .milliseconds(250)) }
        }
        try need(got == want, "\(why) The Worker has \(got).")
    }

    /// A new project with these tasks, opened from Home.
    private func open(_ tasks: [String]) async throws -> (XCUIApplication, String) {
        let name = "drive reorganize " + String(UUID().uuidString.prefix(6)).lowercased()
        let project = try await LocalAPI.makeProject(name, tasks: tasks)
        self.project = project
        let app = XCUIApplication()
        app.launch()
        app.buttons["Home"].tap()
        let card = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        try need(card.waitForExistence(timeout: 10),
            "Home doesn't show \"\(name)\". Check that the app reached the local Worker (ios/build/drive.log), then HomeCard in OutlineView.swift.")
        card.tap()
        return (app, project)
    }

    /// Picks a row up by its bullet and lets go over another's, `at` down its
    /// checkbox and `dx` across from it.
    private func drag(
        _ app: XCUIApplication, _ from: String, to: String, at: Double, dx: Double = 0,
        hold: Double
    ) throws {
        let fromBox = app.buttons["checkbox \(from)"]
        let toBox = app.buttons["checkbox \(to)"]
        try need(fromBox.waitForExistence(timeout: 5) && toBox.exists,
            "The project opened without its rows' checkboxes. Check .accessibilityIdentifier(\"checkbox <id>\") in OutlineView.swift.")
        bullet(fromBox, at: 0.5).press(
            forDuration: 0.6, thenDragTo: bullet(toBox, at: at).withOffset(CGVector(dx: dx, dy: 0)),
            withVelocity: .slow, thenHoldForDuration: hold)
    }

    /// A leaf's bullet isn't an accessibility element, so it's found as the
    /// column just left of the checkbox: the box's frame starts 9.5pt into the
    /// bullet's 32pt column.
    private func bullet(_ box: XCUIElement, at: Double) -> XCUICoordinate {
        box.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: at))
            .withOffset(CGVector(dx: -12, dy: 0))
    }
}
