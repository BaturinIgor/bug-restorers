//
//  BossPresence.swift
//  UI
//
//  Round 14, item 5 (step 1, display only - the rules do not change): on a boss level the villain of the
//  hall's chapter (Story.bossVillain) is seen at the board.
//  - `BossPerchRow` takes the place of "Cells left" (same height, so the board keeps its size on iPhone SE)
//    and sits above the board: the villain's name, a seat left free in the middle, and the villain's
//    "health" - the grime cells still on the board - as the painted bar draining to zero.
//  - `BossOnBoard` is an overlay of the board: the villain sits on the top edge of the frame (ready sprites
//    villain_*_{master,hit,defeat}), says one short line when the level opens, takes the `hit` pose after a
//    move that cleaned 6+ cells and the `defeat` pose on the win. Poses only cross-fade (three stacked
//    images, one visible) with a soft scale; nothing loops: a short breathing series with long rests runs
//    only when the painted frame replaced the pulsing code frame (one pulsing element per screen), through
//    `decorLoop` (decorPaused, Reduce Motion, scenePhase).
//  - Frame art: when `boss_frame_{mold,rust,soot,king}.png` appears in Resources/UIArt it is drawn around
//    the board by itself (9-slice, the flat top centre is the seat) and the code-drawn red frame steps aside.
//  - `BossFailTaunt`: the villain's one line on the rescue screen of a lost boss level.
//  RC `boss_presence` (default true) switches all of it off.
//

import SwiftUI

enum BossPresence {
    enum Pose: String, CaseIterable { case master, hit, defeat }

    /// A move that cleans this many cells or more makes the villain flinch.
    static let hitCells = 6
    static let villainSize: CGFloat = 56
    static let seatWidth: CGFloat = 64
    static let rowHeight: CGFloat = 40
    /// How far the painted frame reaches outside the board (its band is ~5 % of the frame's width).
    static let frameOutset: CGFloat = 8

    @MainActor private static var memo: (level: Int, villain: String?)?

    /// The villain on the board of this launch: campaign boss levels only (one lookup per level).
    @MainActor static func villain(for launch: GameLaunch) -> String? {
        guard launch.isBoss else { return nil }
        let level = launch.level.id
        if let m = memo, m.level == level { return m.villain }
        let v = Story.bossVillain(level: level)
        memo = (level, v)
        return v
    }

    /// `boss_frame_<mold|rust|soot|king>` when the art is bundled (art 453-456), nil until then.
    static func frameArt(_ villain: String) -> String? {
        let short = villain == StoryChapters.king ? "king" : villain.replacingOccurrences(of: "villain_", with: "")
        let name = "boss_frame_\(short)"
        return UIKitArt.has(name) ? name : nil
    }

    /// The code-drawn red frame of a boss level is replaced by the painted one when it exists.
    @MainActor static func hasFrameArt(for launch: GameLaunch) -> Bool {
        guard let v = villain(for: launch) else { return false }
        return frameArt(v) != nil
    }

    /// Empty strip under the feet in the villain's master frame, as a share of the frame's height.
    static func feetInset(_ villain: String) -> CGFloat {
        switch villain {
        case StoryChapters.mold: return 0.17
        case StoryChapters.rust: return 0.085
        case StoryChapters.soot: return 0.047
        default: return 0.10
        }
    }
}

/// The row above a boss board: who holds the hall, the seat, and the villain's health (cells left).
struct BossPerchRow: View {
    let villain: String
    let left: Int
    let total: Int

    private var health: Double {
        guard total > 0 else { return 0 }
        return Double(max(0, min(total, left))) / Double(total)
    }

    var body: some View {
        HStack(spacing: 0) {
            Text(L("story.name.\(villain)"))
                .font(Theme.font(14, .heavy))
                .foregroundColor(Theme.textOnDark)
                .lineLimit(2)
                .minimumScaleFactor(0.86)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: BossPresence.seatWidth, height: 1)
            HStack(spacing: 6) {
                GrimeBadgeIcon(size: 22)
                Text("\(left)")
                    .font(Theme.display(20))
                    .foregroundColor(Theme.textOnDark)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                    .contentTransition(.numericText())
                KitProgressBar(value: health, fill: .purple, height: 14)
                    .frame(minWidth: 40, maxWidth: .infinity)
                    // Like the board, the bar never flips in RTL.
                    .environment(\.layoutDirection, .leftToRight)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 14)
        .frame(height: BossPresence.rowHeight)
        .background(
            Capsule().fill(Color.black.opacity(0.35))
                .overlay(Capsule().strokeBorder(Theme.gold.opacity(0.7), lineWidth: 1.5))
        )
        .animation(.easeOut(duration: 0.3), value: left)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(L("story.name.\(villain)") + ". " + L("game.cells_left")))
        .accessibilityValue(Text("\(left)"))
    }
}

/// The villain on the board frame, the painted frame (when bundled) and the entry line. An overlay of the
/// board: it never takes touches and never changes the layout.
struct BossOnBoard: View {
    let villain: String
    let level: Int
    @ObservedObject var session: GameSession
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var pose: BossPresence.Pose = .master
    @State private var shown = false
    @State private var bark: String?
    @State private var breath = false
    @State private var lastLeft = -1
    @State private var burst = 0
    @State private var entryTask: Task<Void, Never>?
    @State private var hitTask: Task<Void, Never>?
    @State private var breathTask: Task<Void, Never>?

    var body: some View {
        let art = BossPresence.frameArt(villain)
        let size = BossPresence.villainSize
        // The feet stand 3 pt inside the frame's top edge (the painted frame's edge is `frameOutset` higher).
        let seat = -size + size * BossPresence.feetInset(villain) + 3 - (art == nil ? 0 : BossPresence.frameOutset)
        ZStack(alignment: .top) {
            Color.clear
            if let art {
                // Square art, band ~5 % of the width: the corners keep their shape, the sides stretch.
                SlicedArt(name: art, caps: EdgeInsets(top: 132, leading: 132, bottom: 132, trailing: 132), scale: 3)
                    .padding(-BossPresence.frameOutset)
            }
            sprite(size: size)
                .offset(y: seat)
            if let bark {
                bubble(bark)
                    .padding(.top, 12)
                    .transition(.opacity)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { start() }
        .onDisappear { stop() }
        .onChange(of: session.board.grimeLeft) { cellsChanged($0) }
        .onChange(of: session.phase) { phaseChanged($0) }
        .decorLoop(enabled: art != nil, start: { startBreathing() }, stop: { stopBreathing() })
    }

    // MARK: Pieces

    /// One image per mood, stacked; only the opacity changes (cross-fade), never the frame in place.
    private func sprite(size: CGFloat) -> some View {
        ZStack {
            ForEach(BossPresence.Pose.allCases, id: \.self) { p in
                if let img = BugSprites.image(villain, pose: p.rawValue) {
                    img.resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .opacity(pose == p ? 1 : 0)
                }
            }
        }
        .frame(width: size, height: size)
        .scaleEffect(pose == .hit ? 0.93 : (breath ? 1.03 : 1), anchor: .bottom)
        .scaleEffect(shown || reduceMotion ? 1 : 0.9, anchor: .bottom)
        .opacity(shown ? 1 : 0)
    }

    private func bubble(_ text: String) -> some View {
        Text(text)
            .font(Theme.font(14, .heavy))
            .foregroundColor(Theme.ink)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.cream))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.red.opacity(0.7), lineWidth: 2))
            .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
            .frame(maxWidth: 260)
            .padding(.horizontal, 16)
    }

    // MARK: Flow

    private func start() {
        lastLeft = session.board.grimeLeft
        if case .won = session.phase { pose = .defeat }
        guard !SnapshotMode.isActive else {
            shown = true
            return
        }
        guard !shown, entryTask == nil else { return }
        entryTask = Task { @MainActor in
            // After the level's own opening (the board drops in first).
            try? await Task.sleep(nanoseconds: 450_000_000)
            if Task.isCancelled { return }
            withAnimation(.easeOut(duration: 0.4)) { shown = true }
            SoundEngine.shared.play(.thud, volume: 0.7)
            guard let text = Story.bossBark(level: level, villain: villain) else { return }
            withAnimation(.easeOut(duration: 0.25)) { bark = text }
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if Task.isCancelled { return }
            withAnimation(.easeIn(duration: 0.3)) { bark = nil }
        }
    }

    private func stop() {
        entryTask?.cancel()
        hitTask?.cancel()
        breathTask?.cancel()
        entryTask = nil
        hitTask = nil
        breathTask = nil
    }

    private func cellsChanged(_ left: Int) {
        let before = lastLeft
        lastLeft = left
        guard before >= 0 else { return }
        if bark != nil { withAnimation(.easeIn(duration: 0.2)) { bark = nil } }
        if left > before {
            // Undo or a restart: the villain sits up again.
            burst = 0
            hitTask?.cancel()
            if pose != .master { withAnimation(.easeInOut(duration: 0.35)) { pose = .master } }
            return
        }
        // A move may land in one board change or in several: the cells of one move are summed up.
        burst += before - left
        hitTask?.cancel()
        hitTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 350_000_000)
            if Task.isCancelled { return }
            let cleaned = burst
            burst = 0
            if cleaned >= BossPresence.hitCells, pose == .master {
                withAnimation(.easeInOut(duration: 0.3)) { pose = .hit }
            }
            // Also ends a flinch whose own timer was cut short by this move.
            guard pose == .hit else { return }
            try? await Task.sleep(nanoseconds: 900_000_000)
            if Task.isCancelled { return }
            if pose == .hit { withAnimation(.easeInOut(duration: 0.4)) { pose = .master } }
        }
    }

    private func phaseChanged(_ phase: GameSession.Phase) {
        switch phase {
        case .won:
            hitTask?.cancel()
            burst = 0
            withAnimation(.easeInOut(duration: 0.45)) { pose = .defeat }
        case .playing:
            if pose == .defeat { withAnimation(.easeInOut(duration: 0.35)) { pose = .master } }
        default:
            break
        }
    }

    /// Two slow breaths, then eight seconds still; twelve series at most, and only while `decorLoop` allows.
    private func startBreathing() {
        breathTask?.cancel()
        breathTask = Task { @MainActor in
            for _ in 0..<12 {
                try? await Task.sleep(nanoseconds: 8_000_000_000)
                if Task.isCancelled { return }
                guard pose == .master, shown else { continue }
                for _ in 0..<2 {
                    withAnimation(.easeInOut(duration: 0.9)) { breath = true }
                    try? await Task.sleep(nanoseconds: 900_000_000)
                    if Task.isCancelled { return }
                    withAnimation(.easeInOut(duration: 0.9)) { breath = false }
                    try? await Task.sleep(nanoseconds: 900_000_000)
                    if Task.isCancelled { return }
                }
            }
        }
    }

    private func stopBreathing() {
        breathTask?.cancel()
        breathTask = nil
        breath = false
    }
}

/// The boss's one line on the rescue screen of a lost boss level (FailView). The line is picked once, so it
/// does not change while the screen is open. Still art: the screen already has its own moving parts.
struct BossFailTaunt: View {
    @State private var line: StoryLine?

    init(level: Int) {
        _line = State(initialValue: Story.bossFailTaunt(level: level))
    }

    var body: some View {
        if let line, let img = BugSprites.image(line.speaker, pose: line.pose) {
            HStack(spacing: 8) {
                img.resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 52, height: 52)
                    .accessibilityHidden(true)
                Text(L(line.key))
                    .font(Theme.font(14, .bold))
                    .foregroundColor(Theme.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.creamDark))
            }
        }
    }
}
