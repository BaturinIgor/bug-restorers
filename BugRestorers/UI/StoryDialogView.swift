//
//  StoryDialogView.swift
//  UI
//
//  Story beat (GameCore/Story.swift): the speaker (painted curator / villain, art 173-191) slides in from
//  their side and breathes, the line types itself, tap = finish the line / next line, "Skip" from 1 s.
//  Villains stand on the right (mirrored to face the curator), the curator on the left.
//  Cheap: one image + text; the breathing is a repeatForever scale (Core Animation), typing is a Task.
//  Round 14: a hall-entry beat (`beat.card`) opens a chapter: "Chapter N", the hall's own painted background
//  and its name on the ribbon fade in above the dialog (StoryChapterCard, ready art only).
//

import SwiftUI

struct StoryDialogView: View {
    let beat: StoryBeat
    let onDone: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var index = 0
    @State private var shownChars = 0
    @State private var appear = false
    @State private var breathe = false
    @State private var canSkip = false
    @State private var typing: Task<Void, Never>?
    @State private var finished = false

    private var line: StoryLine { beat.lines[min(index, beat.lines.count - 1)] }
    private var text: String { L(line.key) }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.55).ignoresSafeArea()
                .onTapGesture { advance() }
            if let card = beat.card {
                // The chapter card takes the free space above the dialog and shrinks with it (iPhone SE).
                VStack(spacing: 0) {
                    StoryChapterCard(card: card)
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                    Spacer(minLength: 0)
                }
                .padding(.bottom, 324)
                .opacity(appear ? 1 : 0)
                .animation(.easeOut(duration: 0.5), value: appear)
                .allowsHitTesting(false)
            }
            // Build 89 feedback: the curator floated over the home UI and «Пропустить» hovered over everything.
            // Now the speaker sits on the bubble's top edge (feet tucked behind the frame) and skip lives inside the box.
            VStack(spacing: -30) {
                speaker
                    .id(line.speaker + line.pose)
                    .transition(.asymmetric(insertion: .move(edge: line.isVillain ? .trailing : .leading).combined(with: .opacity),
                                            removal: .opacity))
                    .zIndex(0)
                bubble.zIndex(1)
            }
            .frame(maxWidth: 560)
            .padding(.horizontal, 16)
            .padding(.bottom, 28)
            .offset(y: appear ? 0 : 400)
            .onTapGesture { advance() }
        }
        .onAppear {
            Analytics.screen("story_\(beat.id)")
            withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) { appear = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { withAnimation { canSkip = true } }
            startTyping()
        }
        .onDisappear { typing?.cancel() }
        .decorLoop(enabled: !finished, start: { breathe = true }, stop: { breathe = false })
    }

    // MARK: Pieces

    private var speaker: some View {
        HStack {
            if line.isVillain { Spacer(minLength: 0) }
            ZStack(alignment: .bottom) {
                if let img = BugSprites.image(line.speaker, pose: line.pose) {
                    img.resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 136, height: 136)
                        .scaleEffect(x: line.isVillain ? -1 : 1, y: 1)
                        .scaleEffect(y: breathe ? 1.025 : 1, anchor: .bottom)
                        // Villain lag fix: the endless breathing is scoped to this one sprite (was a root-level
                        // withAnimation(repeatForever) whose transaction could catch the slide-in, the line swap and
                        // the overlay removal + level_start insert that follow the dialog).
                        .animation(breathe ? .easeInOut(duration: 1.4).repeatForever(autoreverses: true) : nil,
                                   value: breathe)
                } else if UIKitArt.has("ui_avatar_unknown") {
                    KitImage(name: "ui_avatar_unknown")
                        .frame(width: 120, height: 120)
                        .frame(width: 136, height: 136)
                } else {
                    Image(systemName: line.isVillain ? "cloud.fill" : "person.fill")
                        .font(.system(size: 64))
                        .foregroundColor(Theme.cream)
                        .frame(width: 136, height: 136)
                }
            }
            if !line.isVillain { Spacer(minLength: 0) }
        }
        .padding(.horizontal, 22)
    }

    private var bubble: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L(line.nameKey))
                .font(Theme.font(14, .heavy))
                .foregroundColor(line.isVillain ? Theme.red : Theme.accentDark)
            // Invisible full line reserves the final height, so the box never grows while typing.
            ZStack(alignment: .topLeading) {
                Text(text).font(Theme.font(18, .bold)).opacity(0)
                Text(String(text.prefix(shownChars))).font(Theme.font(18, .bold)).foregroundColor(Theme.ink)
            }
            .frame(maxWidth: .infinity, minHeight: 50, alignment: .topLeading)
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                if canSkip {
                    Button { finish() } label: {
                        Text(L("common.skip"))
                            .font(Theme.font(14, .heavy))
                            .foregroundColor(Theme.accentDark.opacity(0.85))
                            .lineLimit(1).minimumScaleFactor(0.8)
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(Capsule().fill(Theme.goldDark.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                    .transition(.opacity)
                }
                Spacer()
                PaintedGlyph(systemName: index + 1 < beat.lines.count ? "chevron.right.circle.fill" : "checkmark.circle.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(Theme.gold)
                    .opacity(shownChars >= text.count ? 1 : 0)
            }
        }
        .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 12)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.cream))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .strokeBorder(line.isVillain ? Theme.red.opacity(0.7) : Theme.goldDark, lineWidth: 3))
        .shadow(color: .black.opacity(0.4), radius: 10, y: 4)
    }

    // MARK: Flow

    private func startTyping() {
        typing?.cancel()
        // Screenshot tests: the whole line and "Skip" at once (typing runs on a Task a capture does not wait for).
        let instant = reduceMotion || SnapshotMode.isActive
        if SnapshotMode.isActive { canSkip = true }
        shownChars = instant ? text.count : 0
        guard !instant else { return }
        let total = text.count
        SoundEngine.shared.play(.tick)
        typing = Task { @MainActor in
            while shownChars < total {
                try? await Task.sleep(nanoseconds: 28_000_000)
                if Task.isCancelled { return }
                shownChars += 1
            }
        }
    }

    private func advance() {
        if shownChars < text.count {
            typing?.cancel()
            shownChars = text.count
            return
        }
        Haptics.shared.light()
        guard index + 1 < beat.lines.count else { finish(); return }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { index += 1 }
        startTyping()
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        typing?.cancel()
        // Villain lag fix: stop the endless breathing before the fade-out, so no repeatForever animation is
        // still alive when the overlay is removed and the next screen (level_start / the level) comes in.
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) { breathe = false }
        Story.markSeen(beat)
        withAnimation(.easeIn(duration: 0.2)) { appear = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { onDone() }
    }
}

/// Chapter card of a hall-entry beat: "Chapter N", the hall as the villain left it (the hall's dusty
/// background, art that ships with every hall) and the hall's name on the title ribbon. No new art.
struct StoryChapterCard: View {
    let card: StoryCard

    private var art: UIImage? {
        if card.roomId == StoryChapters.goldenHall {
            return UIKitArt.image("golden_fresco") ?? UIKitArt.image("hall_masterpieces_restored")
        }
        return UIKitArt.image("hall_\(card.roomId)_dusty") ?? UIKitArt.image("hall_\(card.roomId)_restored")
    }

    private var title: String {
        card.roomId == StoryChapters.goldenHall ? L("golden.title") : Museum.shared.roomTitle(card.roomId)
    }

    var body: some View {
        VStack(spacing: 6) {
            Text(LF("story.chapter", card.chapter))
                .font(Theme.font(16, .heavy))
                .foregroundColor(Theme.cream)
                .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
                .lineLimit(1)
                .fixedSize()
                // A plaque: the label sits at the height of the dimmed HUD and was read through its numbers.
                .padding(.horizontal, 14)
                .padding(.vertical, 4)
                .background(Capsule().fill(Theme.ink.opacity(0.92)))
                .overlay(Capsule().strokeBorder(Theme.goldDark, lineWidth: 1.5))
            Color.clear
                .aspectRatio(1.5, contentMode: .fit)
                .overlay {
                    if let art {
                        Image(uiImage: art)
                            .resizable()
                            .interpolation(.medium)
                            .aspectRatio(contentMode: .fill)
                    } else {
                        Theme.ink.opacity(0.6)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.goldDark, lineWidth: 3))
                .shadow(color: .black.opacity(0.45), radius: 8, y: 3)
                .overlay(alignment: .bottom) {
                    KitRibbon(title: title, fontSize: 20)
                        .fixedSize()
                        .offset(y: 16)
                }
                .padding(.bottom, 16)
        }
        .frame(maxWidth: 380)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(LF("story.chapter", card.chapter) + ". " + title))
    }
}
