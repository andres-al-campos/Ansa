import AnsaCore
import AnsaSync
import SwiftUI

/// A scroll takes the keyboard down, through the same focus change a tap
/// makes. Left to `.scrollDismissesKeyboard`, the List resigns the field
/// itself: the keys slide down but the field snaps to Home's line in one
/// frame, ahead of them. Recorded on the simulator, next to a tap that rode
/// down with the keys.
private struct DismissKeysOnScroll: ViewModifier {
    let dismiss: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 18, *) {
            content
                .scrollDismissesKeyboard(.never)
                .onScrollPhaseChange { _, phase in
                    if phase == .interacting { dismiss() }
                }
        } else {
            content.scrollDismissesKeyboard(.immediately)
        }
    }
}

/// Where a scroll view's content starts, in the window's space: the list's
/// top less how far it has scrolled. The list runs up under the header, so
/// its frame alone can't say where the rows begin.
private struct ContentStart: ViewModifier {
    @Binding var start: CGFloat
    @State private var top: CGFloat = 0
    @State private var offset: CGFloat = 0

    func body(content: Content) -> some View {
        if #available(iOS 18, *) {
            content
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: {
                    top = $0
                    start = top - offset
                }
                .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y } action: {
                    offset = $1
                    start = top - offset
                }
        } else {
            content
        }
    }
}

/// Search. Before anything is typed, the places you were in last, newest
/// first; after, what matches, on Home's cards either way. The field is the
/// slab's bottom inset rather than part of this, so it can ride the keyboard.
struct SearchPage: View {
    let tree: Tree
    /// A page of the trash, from a cursor.
    let fetchTrash: @MainActor (Int?) async throws -> TrashPage
    let query: String
    /// The place Search was opened from. Left off Recently visited, since you
    /// are in it, and its project's matches are listed first.
    let from: NodeId?
    /// A place in Recently visited, opened as itself.
    let onOpen: (NodeId) -> Void
    /// A match, opened where it sits.
    let onFind: (NodeId) -> Void
    let onOpenTrash: () -> Void
    /// A tap on the list, which takes the keyboard down.
    let onTapAway: () -> Void
    /// A tap on the bare frost below the list, which closes Search.
    let onTapBare: () -> Void

    /// The trash, read once when Search opens. Deleted nodes are not in the
    /// tree, so this is the only way to know a match is in there.
    @State private var trash: [TrashEntry] = []
    /// Where the list's last row ends, in the window's space. Below it is
    /// bare frost. Infinite while the end is scrolled out of sight, when
    /// there is none.
    @State private var end: CGFloat = .infinity
    /// Where the list's first row starts, in the window's space. Above it,
    /// over the header, is bare frost too while nothing has scrolled there.
    @State private var start: CGFloat = -.infinity

    var body: some View {
        List {
            if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                recent
            } else {
                results
            }
        }
        .listStyle(.plain)
        // Clear: the frost under it is the ground.
        .scrollContentBackground(.hidden)
        .modifier(DismissKeysOnScroll(dismiss: onTapAway))
        .modifier(ContentStart(start: $start))
        .simultaneousGesture(
            // Global, as `end` is. Measured in a space named on the List, the
            // row's end came out about 106pt below the tap's frame, so taps
            // just under the last card read as taps on a row.
            SpatialTapGesture(coordinateSpace: .global).onEnded { tap in
                if tap.location.y > end || tap.location.y < start { onTapBare() }
                else { onTapAway() }
            })
        .task { await loadTrash() }
    }

    @ViewBuilder private var recent: some View {
        let places = TreeOps.recentlyVisited(tree, excluding: from)
        // The heading alone when there is nothing yet: an empty state
        // explaining visits would be longer than the list it stands for.
        heading("Recently visited", last: places.isEmpty)
        ForEach(Array(places.enumerated()), id: \.element.id) { i, node in
            PlaceRow(
                name: Text(node.text.isEmpty ? "Untitled" : node.text),
                trail: trail(of: node), finished: finished(node), struck: false,
                onOpen: { onOpen(node.id) })
                .modifier(EndMark(on: i == places.count - 1, end: $end))
                .modifier(SearchCard(i: i, of: places.count))
        }
    }

    @ViewBuilder private var results: some View {
        let found = TreeOps.search(tree, query, from: from)
        let binned = trash.filter { !TreeOps.matchRanges($0.text, query).isEmpty }.count
        if found.here.isEmpty && found.elsewhere.isEmpty {
            Text("Nothing matches \u{201C}\(query.trimmingCharacters(in: .whitespaces))\u{201D}")
                .foregroundStyle(Color.quiet)
                .modifier(EndMark(on: true, end: $end))
                .listRowInsets(EdgeInsets(top: Space.inner, leading: Space.gutter, bottom: Space.inner, trailing: Space.gutter))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
        }
        if !found.here.isEmpty {
            group(
                found.here, finished: found.finished, title: "In \(projectName)",
                last: found.elsewhere.isEmpty && binned == 0)
        }
        if !found.elsewhere.isEmpty {
            // "Other projects" only means something after an "In" group. Opened
            // from Home there is one list, and it is just the results.
            group(
                found.elsewhere, finished: found.finished,
                title: from == nil ? "Results" : "Other projects", last: binned == 0)
        }
        if binned > 0 {
            // One line rather than the deleted tasks themselves: they cannot
            // be opened where they were, and mixed in with live ones they
            // would read as still there.
            Button(action: onOpenTrash) {
                HStack(spacing: Space.row) {
                    Image(systemName: "trash")
                    Text("\(binned) in Trash")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                }
                .foregroundStyle(Color.quiet)
                .frame(minHeight: Space.tap)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .modifier(EndMark(on: true, end: $end))
            .listRowInsets(EdgeInsets(top: 0, leading: Space.gutter + Space.inner, bottom: 0, trailing: Space.gutter + Space.inner))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
    }

    /// `last`: whether this group ends the list.
    @ViewBuilder
    private func group(_ nodes: [Node], finished: Set<NodeId>, title: String, last: Bool) -> some View {
        heading(title)
        ForEach(Array(nodes.enumerated()), id: \.element.id) { i, node in
            let done = finished.contains(node.id)
            PlaceRow(
                name: Text(FoundPalette.marked(node.text.isEmpty ? "Untitled" : node.text, query, dim: done)),
                trail: trail(of: node), finished: false, struck: done, matched: true,
                onOpen: { onFind(node.id) })
                .modifier(EndMark(on: last && i == nodes.count - 1, end: $end))
                .modifier(SearchCard(i: i, of: nodes.count))
        }
    }

    /// On the list's last row, keeps `end` at its foot, for telling a tap on
    /// a row from a tap on the frost below them. Goes inside the row's
    /// listRowBackground: outside it, the row loses its clear ground and
    /// draws black.
    private struct EndMark: ViewModifier {
        let on: Bool
        @Binding var end: CGFloat
        func body(content: Content) -> some View {
            if on {
                content
                    .onGeometryChange(for: CGFloat.self) {
                        $0.frame(in: .global).maxY
                    } action: { end = $0 }
                    .onDisappear { end = .infinity }
            } else {
                content
            }
        }
    }

    /// A group's heading, as a row rather than the Section's header, so it
    /// scrolls with the list and needs no ground of its own: a pinned one's
    /// cut a black stripe through the frost.
    private func heading(_ title: String, last: Bool = false) -> some View {
        SectionHeader(title: title, pinned: false)
            .modifier(EndMark(on: last, end: $end))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }

    private var projectName: String {
        guard let from, let root = TreeOps.lineageOf(tree, from).first else { return "" }
        return root.text.isEmpty ? "Untitled" : root.text
    }

    /// Where the place is, above it: "Lisbon trip › Itinerary", or "Project"
    /// for a project, which has nothing above it to name.
    private func trail(of node: Node) -> String {
        let above = TreeOps.lineageOf(tree, node.id).dropLast()
        guard !above.isEmpty else { return "Project" }
        return above.map { $0.text.isEmpty ? "Untitled" : $0.text }.joined(separator: " › ")
    }

    /// `recentlyVisited`'s own test for what sinks to the bottom.
    private func finished(_ node: Node) -> Bool {
        let p = TreeOps.progressOf(tree, node.id)
        return p.total > 0 && p.done == p.total
    }

    /// Every page, up to a bound. Offline, or on any failure, the list simply
    /// has no trash line: search still works on everything that is live.
    private func loadTrash() async {
        var entries: [TrashEntry] = []
        var cursor: Int?
        for _ in 0..<20 {
            guard let page = try? await fetchTrash(cursor) else { break }
            entries += page.entries
            guard let next = page.nextCursor else { break }
            cursor = next
        }
        trash = entries
    }
}

/// Home's card treatment for one row of a Search list.
private struct SearchCard: ViewModifier {
    let i: Int
    let of: Int

    func body(content: Content) -> some View {
        content
            .listRowInsets(
                EdgeInsets(top: Space.inner, leading: Space.gutter, bottom: Space.inner, trailing: Space.gutter))
            .modifier(HomeCard(slot: CardSlot.at(i, of: of), lifted: false, separator: i < of - 1))
    }
}

/// A row in Search: a name, and the trail above it.
private struct PlaceRow: View {
    let name: Text
    let trail: String
    /// Recently visited's check: this place has nothing left in it.
    let finished: Bool
    /// A done match, dimmed and struck through at the end of its group.
    let struck: Bool
    /// A match rather than a place in Recently visited.
    var matched = false
    let onOpen: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // `PinnedTaskRow`'s two lines, so a place reads the same here as a
        // pin does on Home.
        Button(action: onOpen) {
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    name
                        .font(.body.weight(.medium))
                        .foregroundStyle(finished || struck ? Color.quiet : .primary)
                        .strikethrough(struck)
                        // Two lines for a match, so the matched word is not
                        // cut off the end of a long task.
                        .lineLimit(struck || matched || typeSize.isAccessibilitySize ? 2 : 1)
                    Text(trail)
                        .font(.caption)
                        .foregroundStyle(Color.quiet)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                if finished {
                    Image(systemName: "checkmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.done)
                        .accessibilityLabel("Finished")
                }
            }
            .frame(minHeight: Space.tap, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(struck ? "Done" : "")
    }
}
