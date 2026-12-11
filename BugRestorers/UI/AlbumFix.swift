//
//  AlbumFix.swift
//  UI
//
//  Review round 9 (build 76): the album's set covers are grouped into tabs (each tab one page that fits the
//  screen) instead of a pager with arrows and dots. A tab shows its sets as small round scene thumbnails with
//  the cards owned in the group (no new strings); the Winter Tale exclusives get their own tab.
//

import SwiftUI

struct AlbumGroupTabs: View {
    let groups: [[CardSetDef]]
    /// A Winter Tale tab comes first (page 0) when true.
    let winter: Bool
    let current: Int
    let select: (Int) -> Void
    @ObservedObject private var album = Album.shared

    var body: some View {
        ShopTabsLayout(spacing: 6) {
            if winter {
                let cards = album.winterExclusives
                let owned = cards.filter { album.isOwned($0.id) }.count
                tab(index: 0, label: CoreLocale.text("event.winter_tale.title", fallback: "Winter Tale")) {
                    SymbolArt("snowflake", art: "ev_winter", size: 30, color: Color(hex: "#7FC8FF"))
                } count: {
                    "\(owned)/\(cards.count)"
                }
            }
            ForEach(Array(groups.enumerated()), id: \.offset) { i, sets in
                let owned = sets.reduce(0) { $0 + album.ownedCount(inSet: $1.id) }
                let total = sets.reduce(0) { $0 + album.cards(inSet: $1.id).count }
                let names = [sets.first?.name, sets.last?.name].compactMap { $0 }.joined(separator: " – ")
                tab(index: i + (winter ? 1 : 0), label: names) {
                    thumbs(Array(sets.prefix(3)))
                } count: {
                    "\(owned)/\(total)"
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func tab<Icon: View>(index: Int, label: String, @ViewBuilder icon: () -> Icon,
                                 count: () -> String) -> some View {
        let on = index == current
        let text = count()
        return Button {
            guard !on else { return }
            select(index)
        } label: {
            HStack(spacing: 6) {
                icon()
                Text(text)
                    .font(Theme.display(15))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .fixedSize()
            }
            .foregroundColor(on ? Theme.ink : Theme.textOnDark)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .modifier(ShopTabFace(selected: on))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(label), \(text)"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Up to three overlapping round scene thumbnails (card_bg_<set>); sepia for a set with no card yet.
    private func thumbs(_ sets: [CardSetDef]) -> some View {
        HStack(spacing: -10) {
            ForEach(sets) { set in
                let unowned = album.ownedCount(inSet: set.id) == 0
                ZStack {
                    if let ui = UIKitArt.image("card_bg_\(set.id)") {
                        Image(uiImage: ui).resizable().interpolation(.medium).aspectRatio(contentMode: .fill)
                            .grayscale(unowned ? 1 : 0)
                            .colorMultiply(unowned ? Color(hex: "#E9C99A") : .white)
                    } else {
                        Circle().fill(Color(hex: set.color))
                    }
                }
                .frame(width: 28, height: 28)
                .clipShape(Circle())
                .contentShape(Circle()) // overflow of the .fill art must not catch taps (Igor, build 76)
                .overlay(Circle().strokeBorder(Theme.goldLight, lineWidth: 1.5))
                .shadow(color: .black.opacity(0.3), radius: 1, y: 1)
            }
        }
    }
}
