import Testing
@testable import AnsaCore

struct HeldDeleteTests {
    /// Sends Deletes `gaps` apart to rows of these lengths, top to bottom, with
    /// the cursor at the end of the last. Returns what's left of each row.
    private func run(_ rows: [Int], _ gaps: [Double]) -> [Int] {
        var rows = rows, held = HeldDelete(), time = 100.0
        for gap in gaps {
            time += gap
            guard held.allows(at: time), let open = rows.last else { continue }
            if open > 0 { rows[rows.count - 1] -= 1 } else if rows.count > 1 {
                rows.removeLast()
                held.removedRow()
            }
        }
        return rows
    }
    private func hold(_ n: Int) -> [Double] { [5, 0.48] + Array(repeating: 0.12, count: n) }

    @Test("a hold clears a row, removes it, and leaves the row above alone", arguments: 0...12)
    func holdStops(length: Int) {
        #expect(run([20, 20, length], hold(80)) == [20, 20])
    }

    @Test("a new press after letting go deletes again")
    func newPress() {
        #expect(run([20, 2], hold(30) + [0.7]) == [19])
        #expect(run([20, 0], [5, 0.7, 0.7]) == [18])
    }

    @Test("a second hold clears the next row and stops there too")
    func secondHold() {
        #expect(run([20, 3, 3], hold(40) + hold(40)) == [20])
    }

    @Test("without a row going, nothing is held back")
    func typing() {
        #expect(run([30], [5] + Array(repeating: 0.08, count: 9)) == [20])
    }
}
