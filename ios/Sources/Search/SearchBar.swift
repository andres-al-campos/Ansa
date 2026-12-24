import SwiftUI

/// Search's field, beside Home at the bottom.
///
/// It opens as exactly Search's circle and grows from there to the
/// full width just above the keys; closing runs that backwards. With the
/// keyboard down it drops to Home's line and slots in beside
/// `searchHome`, which never moves — so the way home is where it always
/// is, and the field stays one tap from typing again.
struct SearchBar: View {
    @Bindable var model: SearchModel
    /// What the copy behind a swipe shows, having no field of its own.
    let shown: String
    let interactive: Bool
    let focus: FocusState<Bool>.Binding
    /// The ✕ on an empty field.
    let onClose: () -> Void
    /// Search was left for a new page, which this bar has just appeared over.
    let onLeft: () -> Void

    private var navSize: CGFloat { OutlineView.navSize }

    var body: some View {
        let spot = interactive ? model.spot : .low
        // Tucked and keyboard down, beside Home where Search's circle is.
        // Keyboard up: the gutter, clear of the keys.
        let leading: CGFloat = switch spot {
            case .tucked, .low: Space.corner + navSize + OutlineView.navGap
            case .up: Space.gutter
        }
        let bottom: CGFloat = switch spot {
            case .tucked, .low: Space.corner - OutlineView.homeIndicator
            case .up: Space.row
        }
        field(spot: spot)
            .frame(maxWidth: spot == .tucked ? navSize : .infinity)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, leading)
            .padding(.trailing, spot == .up ? Space.gutter : Space.corner)
            .padding(.bottom, bottom)
            .animation(SearchModel.searchMotion, value: spot)
            .onAppear {
                guard interactive else { return }
                // Going Home from Search: drawn grown over the new page first,
                // so there is somewhere to shrink from.
                if model.leaving {
                    model.leaving = false
                    onLeft()
                    return
                }
                // Drawn tucked first, so there is somewhere to grow from.
                guard model.spot == .tucked else { return }
                withAnimation(SearchModel.searchMotion) { model.spot = .up }
            }
    }

    /// The field itself: a glass capsule with the one ✕.
    ///
    /// The ✕ clears the text, and on an empty field closes Search. It stays
    /// with the keyboard down and nothing typed, where it is the plain way
    /// out: Home beside it also closes Search, but goes Home as well.
    ///
    /// Tucked, it is drawn as Search's circle: the same glass, the same
    /// magnifying glass, and no text. The words and the ✕ come in over
    /// the second half of the grow. On the shrink the words go over its
    /// first half and the ✕ at once, so neither squeezes through the narrow
    /// field.
    @ViewBuilder private func field(spot: SearchSpot) -> some View {
        let tucked = spot == .tucked
        let half = SearchModel.searchGrow / 2
        let words = Animation.linear(duration: half).delay(tucked ? 0 : half)
        let height: CGFloat = switch spot {
            case .tucked, .low: navSize
            case .up: 48
        }
        HStack(spacing: 0) {
            HStack(spacing: Space.row) {
                // The circle's glyph when tucked, the field's when grown.
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(tucked ? Color(.label) : Color(.secondaryLabel))
                    .scaleEffect(tucked ? OutlineView.navGlyph / 17 : 1)
                // Only the live copy is a field. Two fields on one focus
                // binding would each claim the keyboard; the copy behind a
                // swipe just shows what was typed.
                Group {
                    if interactive {
                        TextField("Search", text: $model.query)
                            .focused(focus)
                            .submitLabel(.search)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                    } else {
                        Text(shown.isEmpty ? "Search" : shown)
                            .foregroundStyle(shown.isEmpty ? .secondary : .primary)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .animation(words) { $0.opacity(tucked ? 0 : 1) }
            }
            // Tucked, the glyph sits centred, as the circle's own does.
            .padding(.leading, tucked ? (navSize - 20) / 2 : 14)
            .frame(maxHeight: .infinity)
            // All of it opens the keyboard, not just the text's width. Not
            // the ✕, whose clear should leave the keyboard where it was.
            .contentShape(Rectangle())
            .simultaneousGesture(
                TapGesture().onEnded { focus.wrappedValue = true },
                including: interactive && !tucked ? .all : .none)
            Image(systemName: "xmark.circle.fill")
                .foregroundStyle(.secondary)
                // Under the frame, and at once on the shrink: fading it out
                // left it riding the narrowing field. Scoped, not by value:
                // by value it showed on the narrow field as it grew.
                .animation(tucked ? nil : words) { $0.opacity(tucked ? 0 : 1) }
                // No width tucked, or it would push the glyph off centre.
                .frame(width: tucked ? 0 : 36, height: 44)
                .contentShape(Rectangle())
                .highPriorityGesture(
                    TapGesture().onEnded {
                        if model.query.isEmpty { onClose() } else { model.query = "" }
                    },
                    including: interactive && !tucked ? .all : .none)
                .accessibilityLabel(shown.isEmpty ? "Close search" : "Clear")
                .accessibilityHidden(tucked)
        }
        .padding(.trailing, tucked ? 0 : Space.inner)
        .frame(height: height)
        .modifier(FieldSurface())
    }
}

/// Search's field: `CaptureButtonSurface` in a capsule. Tucked, the capsule is
/// a circle, so it stands in for Search's own.
private struct FieldSurface: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.glassEffect(.regular.interactive(), in: .capsule)
        } else {
            content
                .background(Capsule().fill(.regularMaterial))
                .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
        }
    }
}
