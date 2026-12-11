//
//  StoryDialogView.swift
//  UI
//
//  Story beat (GameCore/Story.swift): the speaker (painted curator / villain, art 173-191) slides in from
//  their side and breathes, the line types itself, tap = finish the line / next line, "Skip" from 1 s.
//  Villains stand on the right (mirrored to face the curator), the curator on the left.
//  Cheap: one image + text; the breathing is a repeatForever scale (Core Animation), typing is a Task.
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
            VStack(spacing: 0) {
                speaker
                    .id(line.speaker + line.pose)
                    .transition(.asymmetric(insertion: .move(edge: line.isVillain ? .trailing : .leading).combined(with: .opacity),
                                            removal: .opacity))
                bubble
                    // Build 66: the skip link sat in the top corner over the coin counter; now a pill just above the bubble.
                    .overlay(alignment: .topTrailing) {
                        if canSkip {
                            Button(L("common.skip")) { finish() }
                                .font(Theme.display(15))
                                .foregroundColor(.white)
                                .lineLimit(1)
                                .padding(.horizontal, 14).padding(.vertical, 7)
                                .background(Capsule().fill(Color.black.opacity(0.55)))
                                .overlay(Capsule().stroke(Theme.goldLight.opacity(0.7), lineWidth: 1.5))
                                .offset(y: -44)
                                .transition(.opacity)
                        }
                    }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 28)
            .offset(y: appear ? 0 : 400)
            .onTapGesture { advance() }
        }
        .onAppear {
            Analytics.screen("story_\(beat.id)")
            withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) { appear = true }
            if !reduceMotion {
                withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { breathe = true }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { withAnimation { canSkip = true } }
            startTyping()
        }
        .onDisappear { typing?.cancel() }
    }

    // MARK: Pieces

    private var speaker: some View {
        HStack {
            if line.isVillain { Spacer(minLength: 0) }
            ZStack(alignment: .bottom) {
                Ellipse().fill(Color.black.opacity(0.3)).frame(width: 130, height: 18).offset(y: 6)
                if let img = BugSprites.image(line.speaker, pose: line.pose) {
                    img.resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 190, height: 190)
                        .scaleEffect(x: line.isVillain ? -1 : 1, y: 1)
                        .scaleEffect(y: breathe ? 1.025 : 1, anchor: .bottom)
                } else {
                    Image(systemName: line.isVillain ? "cloud.fill" : "person.fill")
                        .font(.system(size: 90))
                        .foregroundColor(Theme.cream)
                        .frame(width: 190, height: 190)
                }
            }
            if !line.isVillain { Spacer(minLength: 0) }
        }
        .padding(.horizontal, 6)
    }

    private var bubble: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L(line.nameKey))
                .font(Theme.font(14, .heavy))
                .foregroundColor(line.isVillain ? Theme.red : Theme.accentDark)
            Text(String(text.prefix(shownChars)))
                .font(Theme.font(19, .bold))
                .foregroundColor(Theme.ink)
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .topLeading)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Image(systemName: index + 1 < beat.lines.count ? "chevron.right.circle.fill" : "checkmark.circle.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(Theme.gold)
                    .opacity(shownChars >= text.count ? 1 : 0)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.cream))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .strokeBorder(line.isVillain ? Theme.red.opacity(0.7) : Theme.goldDark, lineWidth: 3))
        .shadow(color: .black.opacity(0.4), radius: 10, y: 4)
    }

    // MARK: Flow

    private func startTyping() {
        typing?.cancel()
        shownChars = reduceMotion ? text.count : 0
        guard !reduceMotion else { return }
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
        Story.markSeen(beat)
        withAnimation(.easeIn(duration: 0.2)) { appear = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { onDone() }
    }
}
