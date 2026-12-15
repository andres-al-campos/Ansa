import XCTest

/// dev/features/get-around.md: Xcode's accessibility audit (labels, contrast, Dynamic Type,
/// hit areas, traits) on Home and on an open project.
@MainActor
final class AccessibilityTests: XCTestCase {
    private var project: String?

    override func tearDown() async throws {
        if let project { try await LocalAPI.remove(project) }
    }

    func testHomeAndProjectPassTheAudit() async throws {
        let word = String(UUID().uuidString.prefix(6)).lowercased()
        let name = "drive accessibility \(word)"
        let project = try await LocalAPI.makeProject(name, tasks: ["Parent", "Second"])
        self.project = project
        let parent = try await LocalAPI.child(of: project, text: "Parent")
        try await LocalAPI.add(["Child"], under: parent)

        let app = XCUIApplication()
        app.launch()
        app.buttons["Home"].tap()
        let card = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        try need(card.waitForExistence(timeout: 10),
            "Home doesn't show \"\(name)\". Check that the app reached the local Worker (ios/build/drive.log), then HomeCard in OutlineView.swift.")

        var found: [String] = []
        // Open in get-around.md's Gotchas, waiting on a design call. Each returns true, which tells
        // the audit it's handled; a new issue of the same kind elsewhere still fails.
        let waiting: (XCUIAccessibilityAuditIssue) -> Bool = { issue in
            let label = issue.element?.label ?? ""
            return (issue.auditType == .contrast && label.hasSuffix("%"))
                || (issue.auditType == .dynamicType && label == "Trash")
                || (issue.auditType == .textClipped && label == name)
        }
        let record: (XCUIAccessibilityAuditIssue) -> Bool = { issue in
            if waiting(issue) { return true }
            let what = issue.element.map { "\($0.elementType) \"\($0.label)\"" } ?? "the screen"
            found.append("\(issue.auditType): \(what). \(issue.compactDescription)")
            return true
        }
        try app.performAccessibilityAudit(for: .all, record)
        let home = found
        found = []

        card.tap()
        try need(app.buttons["Child"].waitForExistence(timeout: 5),
            "\"\(name)\" opened without Parent's Child showing. Check the row list in OutlineView.swift.")
        try app.performAccessibilityAudit(for: .all, record)
        let open = found

        try need(home.isEmpty && open.isEmpty, """
            Xcode's accessibility audit found these. Each names what to fix; Accessibility Inspector shows the element.
            Home:
            \((home.isEmpty ? ["nothing"] : home).joined(separator: "\n"))
            The project:
            \((open.isEmpty ? ["nothing"] : open).joined(separator: "\n"))
            """)
        print("✓ Xcode's accessibility audit finds nothing on Home or an open project")
    }
}
