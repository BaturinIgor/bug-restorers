//
//  CollectionsView.swift
//  UI
//
//  "Collections" tab (doc 09 7.1): segments Album · Paintings · Outfits · Photo, each shown once its feature
//  is revealed (collections 10, skins 10, photo 22). The blestki counter lives here (and in the showcase),
//  not in the top bar: blestki are shown only where they can be spent or are earned.
//

import SwiftUI

struct CollectionsView: View {
    @ObservedObject private var router = AppRouter.shared
    @ObservedObject private var gate = FeatureGate.shared
    @ObservedObject private var economy = Economy.shared
    @ObservedObject private var badges = Badges.shared

    private var segments: [CollectionsSegment] {
        CollectionsSegment.allCases.filter { gate.isRevealed($0.feature) }
    }

    var body: some View {
        VStack(spacing: 8) {
            header
            if segments.count > 1 {
                segmentBar
            }
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Same full-screen, screen-pinned picture as the album / painting screens opened from here, so the
        // background does not change size between the list and one album (owner build 49).
        .museumBackground("bg_collections")
        .onAppear {
            if !segments.contains(router.collectionsSegment), let first = segments.first {
                router.collectionsSegment = first
            }
        }
    }

    private var header: some View {
        HStack {
            Text(L("tab.collections"))
                .font(Theme.heading(24))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .foregroundColor(Theme.textOnDark)
            Spacer()
            BlestkiPill(amount: economy.blestki)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var segmentBar: some View {
        HStack(spacing: 4) {
            ForEach(segments) { seg in
                segmentButton(seg)
            }
        }
        .padding(4)
        .background(Capsule().fill(Color.black.opacity(0.35)))
        .padding(.horizontal, 16)
    }

    private func badge(_ seg: CollectionsSegment) -> BadgeValue {
        switch seg {
        case .album: return badges.badge(.album)
        case .paintings: return .none
        case .outfits: return badges.badge(.skins)
        case .photo: return badges.badge(.photo)
        }
    }

    private func segmentButton(_ seg: CollectionsSegment) -> some View {
        let on = router.collectionsSegment == seg
        return Button {
            Haptics.shared.selection()
            withAnimation(.easeInOut(duration: 0.2)) { router.collectionsSegment = seg }
            switch seg {
            case .album: badges.markVisited(.album)
            case .outfits: badges.markVisited(.skins)
            case .photo: badges.markVisited(.photo)
            case .paintings: break
            }
            Analytics.log(.collectionOpen(tab: seg.rawValue))
        } label: {
            // The badge sits beside the title, inside the capsule (it used to float over the word: «Альбо(15)»).
            HStack(spacing: 4) {
                // Round 14: 13 pt at full size; the capsule takes the width its word needs (was shrinking to 8 pt).
                Text(seg.title)
                    .font(Theme.font(13, .heavy))
                    .foregroundColor(on ? Theme.ink : Theme.textOnDarkSoft)
                    .lineLimit(1)
                    .fixedSize()
                    .allowsTightening(true)
                BadgeMark(value: badge(seg))
                    .scaleEffect(0.9)
                    .fixedSize()
            }
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(Capsule().fill(on ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.clear)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var content: some View {
        switch router.collectionsSegment {
        case .album: AlbumView()
        case .paintings: GalleryView()
        case .outfits: OutfitsView()
        case .photo: PhotoStudioView()
        }
    }
}

/// Blestki balance (sparkles), with a short explanation on tap.
struct BlestkiPill: View {
    let amount: Int
    @State private var explain = false

    var body: some View {
        Button {
            explain.toggle()
        } label: {
            InfoPill(systemImage: "sparkles", text: "\(amount)", tint: Theme.purple, art: BlestkiIcon.artName)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(LF("blestki.a11y", amount)))
        .popoverTip(isPresented: $explain, text: L("blestki.explain"))
    }
}

extension View {
    /// iOS 16-safe small explanation bubble under a control (no popover on iPhone).
    func popoverTip(isPresented: Binding<Bool>, text: String) -> some View {
        overlay(alignment: .bottomTrailing) {
            if isPresented.wrappedValue {
                Text(text)
                    .font(Theme.font(12, .semibold))
                    .foregroundColor(Theme.ink)
                    .frame(width: 220, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Theme.cream))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.gold, lineWidth: 1.5))
                    .offset(y: 60)
                    .onTapGesture { isPresented.wrappedValue = false }
                    .zIndex(5)
            }
        }
    }
}
