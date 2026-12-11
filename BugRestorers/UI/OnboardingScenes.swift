//
//  OnboardingScenes.swift
//  UI
//
//  First-30-minutes scenes (doc 10 2.2-2.6): one beat at a time after a win (`OnboardingDirector.beatAfterWin`)
//  and the pre-level scenes (`preLevelScene`). Every scene is skippable after 1.5 s, lasts <= 15 s, keeps
//  its text short and has one clear button. Reduce Motion: no flights or confetti, just fades.
//  - museumIntro "Your museum" -> the museum becomes home (AppRouter.goHome)
//  - tryOnOffer "Special guest" -> try-on of the Starry Ant on the next level ("Not now" -> one retry later)
//  - today "Today" (7-day strip, tomorrow highlighted) -> the daily reward
//  - firstPacks / chest "Chest and first cards" -> pack opening; Collections flies into the tab bar
//  - raceTeaser "Training race" + our own notification pre-prompt -> system prompt only on "Remind me"
//  - lobbyOpen -> RoomOpenedScene; goldenDoors -> GoldenDoorsTeaserScene; photoIntro "Photo studio"
//  - pre-level: newSpecies "New bug!", firstHard "Hard restoration" + gift, tryOn (the retry)
//

import SwiftUI

// MARK: - Stage

/// Dark stage with a vignette, the content, and a "Skip" corner button from 1.5 s.
struct SceneStage<Content: View>: View {
    var skippable = true
    let onSkip: () -> Void
    @ViewBuilder let content: () -> Content
    @State private var canSkip = false

    var body: some View {
        ZStack {
            Theme.vignette.ignoresSafeArea()
            Color.black.opacity(0.35).ignoresSafeArea()
            content()
                .padding(.horizontal, 24)
            if skippable && canSkip {
                VStack {
                    HStack {
                        Spacer()
                        Button(L("common.skip")) { onSkip() }
                            .font(Theme.font(14, .bold))
                            .foregroundColor(Theme.textOnDarkSoft)
                            .padding(12)
                    }
                    Spacer()
                }
                .transition(.opacity)
            }
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { withAnimation { canSkip = true } }
        }
    }
}

/// The curator's speech bubble (short lines only).
struct CuratorBubble: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "person.crop.circle.fill")
                .font(.system(size: 36))
                .foregroundColor(Theme.goldLight)
            Text(text)
                .font(Theme.font(17, .heavy))
                .foregroundColor(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.creamGradient))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.gold, lineWidth: 2))
        }
    }
}

/// Title that drops in (a fade with Reduce Motion).
struct SceneTitle: View {
    let text: String
    var color: Color = Theme.goldLight
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Text(text)
            .font(Theme.heading(32))
            .lineLimit(2)
            .minimumScaleFactor(0.6)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundColor(color)
            .multilineTextAlignment(.center)
            .shadow(color: Theme.accentDark, radius: 0, x: 0, y: 3)
            .offset(y: shown || reduceMotion ? 0 : -60)
            .opacity(shown ? 1 : 0)
            .onAppear { withAnimation(.spring(response: 0.5, dampingFraction: 0.65)) { shown = true } }
    }
}

// MARK: - Beats after a win

struct BeatSceneView: View {
    let beat: BeatID
    let onClose: () -> Void

    var body: some View {
        switch beat {
        case .museumIntro: MuseumIntroScene(onClose: onClose)
        case .tryOnOffer: TryOnOfferScene(skinId: OnboardingSkins.tryOnSkinId, retry: false, onDone: onClose)
        case .today: TodayIntroScene(onClose: onClose)
        case .firstPacks, .chest: FirstPacksScene(beat: beat, onClose: onClose)
        case .raceTeaser: RaceTeaserScene(onClose: onClose)
        case .lobbyOpen: RoomOpenedScene(roomId: Museum.shared.roomDefs.first?.id ?? "lobby", onClose: onClose)
        case .goldenDoors: GoldenDoorsTeaserScene(onClose: onClose)
        case .photoIntro: PhotoIntroScene(onClose: onClose)
        case .att: AttPrePromptScene(onClose: onClose)
        default:
            Color.clear.onAppear {
                OnboardingDirector.shared.markShown(beat)
                onClose()
            }
        }
    }
}

enum OnboardingSkins {
    /// doc 10 4.4.1: the first-session try-on skin.
    static let tryOnSkinId = "leg_starry_ant"
}

/// "Your museum" (12 s): dust, film and scaffolding in the lobby, the curator's line, then home.
struct MuseumIntroScene: View {
    let onClose: () -> Void
    @State private var zoom: CGFloat = 1.4
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        SceneStage(onSkip: finish) {
            VStack(spacing: 20) {
                SceneTitle(text: L("onb.museum.title"))
                ZStack {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Theme.backgroundLift)
                        .frame(height: 220)
                    ScaffoldingOverlay(startsAtLevel: nil)
                        .frame(height: 220)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    Image(systemName: "building.columns.fill")
                        .font(.system(size: 90, weight: .bold))
                        .foregroundColor(Theme.goldLight.opacity(0.8))
                }
                .scaleEffect(zoom)
                .clipped()
                CuratorBubble(text: L("onb.museum.curator"))
                PrimaryButton(L("onb.museum.go"), systemImage: "building.columns.fill", kind: .green, fullWidth: true) {
                    finish()
                }
            }
        }
        .onAppear {
            SoundEngine.shared.play(.whoosh)
            withAnimation(reduceMotion ? nil : .easeOut(duration: 1.6)) { zoom = 1 }
        }
    }

    private func finish() {
        OnboardingDirector.shared.markShown(.museumIntro)
        AppRouter.shared.goHome()
        onClose()
    }
}

/// "Special guest" (10 s): the legendary on a velvet cushion runs over a mini field; try it on for one level.
struct TryOnOfferScene: View {
    let skinId: String
    /// The pre-level retry after level 12 (then the level number comes from the plan).
    let retry: Bool
    let onDone: () -> Void

    private var skin: SkinDef? { SkinCatalog.skin(skinId) }

    var body: some View {
        SceneStage(onSkip: { decide(false) }) {
            VStack(spacing: 16) {
                SceneTitle(text: L("onb.guest.title"))
                ZStack {
                    Ellipse()
                        .fill(LinearGradient(colors: [Theme.red, Theme.redDark], startPoint: .top, endPoint: .bottom))
                        .frame(width: 200, height: 60)
                        .offset(y: 60)
                    if let skin {
                        SkinPreviewField(skin: skin)
                            .frame(width: 170, height: 170)
                    } else {
                        SkinBugView(skin: nil, species: .ant)
                            .frame(width: 120, height: 120)
                    }
                }
                Text(skin?.name ?? "")
                    .font(Theme.display(20))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundColor(Theme.goldLight)
                Text(L("onb.guest.text"))
                    .font(Theme.font(16, .semibold))
                    .foregroundColor(Theme.textOnDark)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                PrimaryButton(L("onb.guest.accept"), systemImage: "sparkles", kind: .green, fullWidth: true) {
                    decide(true)
                }
                Button(L("onb.guest.later")) { decide(false) }
                    .font(Theme.font(16, .bold))
                    .foregroundColor(Theme.textOnDarkSoft)
            }
        }
        .onAppear { SoundEngine.shared.play(.fanfare, volume: 0.6) }
    }

    private func decide(_ yes: Bool) {
        let director = OnboardingDirector.shared
        director.tryOnAccepted(yes)
        if !retry { director.markShown(.tryOnOffer) }
        if retry {
            // Pre-level scene: the level goes on, with or without the skin.
            let scene = PreLevelScene.tryOn(skinId: skinId)
            director.markPreLevelSceneShown(scene)
            let plan = yes ? Showcase.shared.tryOnPlan(skinId) : nil
            let n = plan?.level ?? max(1, Economy.shared.maxLevel)
            AppRouter.shared.finishPreLevel(n, tryOn: plan)
            return
        }
        onDone()
        if yes { AppRouter.shared.startTryOn(skinId: skinId) }
    }
}

/// "Today" (8 s): the 7-day strip, day 1 now, tomorrow highlighted -> the daily reward window.
struct TodayIntroScene: View {
    let onClose: () -> Void
    @ObservedObject private var daily = DailySystems.shared

    var body: some View {
        SceneStage(onSkip: finish) {
            VStack(spacing: 18) {
                SceneTitle(text: L("onb.today.title"))
                Image(systemName: "calendar")
                    .font(.system(size: 64, weight: .bold))
                    .foregroundColor(Theme.goldLight)
                HStack(spacing: 4) {
                    ForEach(0..<min(7, daily.rewardCycle.count), id: \.self) { i in
                        dayTile(i)
                    }
                }
                Text(L("onb.today.text"))
                    .font(Theme.font(15, .semibold))
                    .foregroundColor(Theme.textOnDark)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                PrimaryButton(L("onb.today.claim"), systemImage: "gift.fill", kind: .green, fullWidth: true) {
                    finish()
                }
            }
        }
    }

    private func dayTile(_ i: Int) -> some View {
        VStack(spacing: 3) {
            Text(LF("daily.day", i + 1))
                .font(Theme.font(12, .heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundColor(i == 1 ? Theme.ink : Theme.textOnDarkSoft)
            RewardRow(reward: daily.rewardCycle[i], iconSize: 12)
                .scaleEffect(0.8)
        }
        .frame(maxWidth: 44, minHeight: 64, maxHeight: 64)
        .background(RoundedRectangle(cornerRadius: 10).fill(i == 1 ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.black.opacity(0.35))))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(i == 0 ? Theme.green : Theme.gold.opacity(0.5), lineWidth: i == 0 ? 2 : 1))
        .juicePulse(i == 1, amount: 0.06, period: 1.2)
    }

    private func finish() {
        OnboardingDirector.shared.markShown(.today)
        onClose()
        AppRouter.shared.enqueue(.dailyReward)
    }
}

/// "Chest and first cards": the chest of level 10 opens, then the packs one after another.
struct FirstPacksScene: View {
    let beat: BeatID
    let onClose: () -> Void
    @State private var open = false
    @State private var burst = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        SceneStage(onSkip: finish) {
            VStack(spacing: 20) {
                SceneTitle(text: L(beat == .chest ? "onb.chest.title" : "onb.packs.title"))
                Image(systemName: open ? "shippingbox.and.arrow.backward.fill" : "shippingbox.fill")
                    .font(.system(size: 96, weight: .bold))
                    .foregroundColor(Theme.gold)
                    .rotationEffect(.degrees(open || reduceMotion ? 0 : -6))
                    .overlay(SparkBurst(trigger: burst, count: 18, color: Theme.goldLight, speed: 220, confetti: true))
                Text(L("onb.packs.text"))
                    .font(Theme.font(15, .semibold))
                    .foregroundColor(Theme.textOnDark)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                PrimaryButton(L("onb.packs.open"), systemImage: "rectangle.stack.fill", kind: .green, fullWidth: true) {
                    SoundEngine.shared.play(.packOpen)
                    Haptics.shared.success()
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { open = true }
                    burst += 1
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { finish() }
                }
            }
        }
    }

    private func finish() {
        OnboardingDirector.shared.markShown(beat)
        onClose()
        if Economy.shared.totalPendingPacks > 0 { AppRouter.shared.enqueue(.packOpen) }
    }
}

/// "Training race" (10 s) with our own notification pre-prompt; the system prompt only after "Remind me".
struct RaceTeaserScene: View {
    let onClose: () -> Void
    @State private var asked = false

    var body: some View {
        SceneStage(onSkip: { finish(remind: false) }) {
            VStack(spacing: 16) {
                SceneTitle(text: L("onb.race.title"))
                HStack(spacing: 10) {
                    ForEach(0..<4, id: \.self) { i in
                        ProceduralAvatar(params: AvatarParams(hue: Double(i) * 0.23, accentHue: Double(i) * 0.31 + 0.1,
                                                              pattern: i + 1, shape: i % 4, initials: ""), size: 52)
                    }
                }
                Text(L("onb.race.text"))
                    .font(Theme.font(16, .semibold))
                    .foregroundColor(Theme.textOnDark)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "bell.badge.fill").foregroundColor(Theme.accent)
                        Text(L("onb.race.notify"))
                            .font(Theme.font(14, .bold))
                            .foregroundColor(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: 10) {
                        Button(L("onb.race.no")) { finish(remind: false) }
                            .buttonStyle(BulgeButtonStyle(kind: .secondary, fullWidth: true, fontSize: 16))
                        Button(L("onb.race.remind")) { finish(remind: true) }
                            .buttonStyle(BulgeButtonStyle(kind: .green, fullWidth: true, fontSize: 16))
                    }
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 16).fill(Theme.creamGradient))
            }
        }
        .onAppear { LiveEvents.shared.scheduleTutorialRace() }
    }

    private func finish(remind: Bool) {
        guard !asked else { return }
        asked = true
        OnboardingDirector.shared.markShown(.raceTeaser)
        Analytics.log(.notificationPreprompt(placement: "race_tutorial", accepted: remind))
        if remind {
            Task { @MainActor in _ = await NotificationsService.shared.requestPermission() }
        }
        onClose()
    }
}

/// Our own friendly pre-prompt before the system ATT dialog (audit 1.2 / #12): session >= 2, level >= 22, after a win.
/// One honest "Continue" button that always leads to the system prompt (no fake Allow / Don't allow, no reward for
/// either answer: App Review 5.1.1(iv)); not skippable for the same reason.
struct AttPrePromptScene: View {
    let onClose: () -> Void
    @State private var done = false

    var body: some View {
        SceneStage(skippable: false, onSkip: finish) {
            VStack(spacing: 18) {
                SceneTitle(text: L("att.pre.title"))
                Group {
                    if UIKitArt.has("ic_museum") {
                        KitImage(name: "ic_museum")
                    } else {
                        Image(systemName: "building.columns.fill")
                            .font(.system(size: 72, weight: .bold))
                            .foregroundColor(Theme.goldLight)
                    }
                }
                .frame(width: 120, height: 120)
                Text(L("att.pre.text"))
                    .font(Theme.font(16, .semibold))
                    .foregroundColor(Theme.textOnDark)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                PrimaryButton(L("consent.continue"), kind: .green, fullWidth: true) { finish() }
            }
        }
    }

    private func finish() {
        guard !done else { return }
        done = true
        OnboardingDirector.shared.markShown(.att)
        onClose()
        // The system dialog only shows while the app is active and no sheet is animating: a short delay.
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 450_000_000)
            await ConsentService.shared.requestTrackingIfNeeded()
        }
    }
}

/// "Photo studio": restore your own photo (doc 09 1.3).
struct PhotoIntroScene: View {
    let onClose: () -> Void

    var body: some View {
        SceneStage(onSkip: { finish(open: false) }) {
            VStack(spacing: 18) {
                SceneTitle(text: L("onb.photo.title"))
                Image(systemName: "camera.macro")
                    .font(.system(size: 80, weight: .bold))
                    .foregroundColor(Theme.goldLight)
                Text(L("onb.photo.text"))
                    .font(Theme.font(16, .semibold))
                    .foregroundColor(Theme.textOnDark)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                PrimaryButton(L("onb.photo.try"), systemImage: "photo.on.rectangle", kind: .green, fullWidth: true) {
                    finish(open: true)
                }
                Button(L("common.later")) { finish(open: false) }
                    .font(Theme.font(16, .bold))
                    .foregroundColor(Theme.textOnDarkSoft)
            }
        }
    }

    private func finish(open: Bool) {
        OnboardingDirector.shared.markShown(.photoIntro)
        onClose()
        guard open else { return }
        let router = AppRouter.shared
        router.collectionsSegment = .photo
        router.homeTab = .collections
        router.enqueue(.photoNew)
    }
}

// MARK: - Pre-level scenes

struct PreLevelSceneView: View {
    let scene: PreLevelScene
    let request: LevelStartRequest
    let onClose: () -> Void

    private var level: Int { request.campaignLevel ?? max(1, Economy.shared.maxLevel) }

    var body: some View {
        switch scene {
        case .newSpecies(let raw):
            NewSpeciesScene(species: Species(rawValue: raw) ?? .longhorn) { go() }
        case .firstHard(let gift):
            FirstHardScene(gift: gift) { go() }
        case .tryOn(let skinId):
            TryOnOfferScene(skinId: skinId, retry: true, onDone: onClose)
        }
    }

    private func go() {
        OnboardingDirector.shared.markPreLevelSceneShown(scene)
        AppRouter.shared.finishPreLevel(level)
    }
}

/// "New bug!" (3 s): the bug runs in, its card flips.
struct NewSpeciesScene: View {
    let species: Species
    let onGo: () -> Void
    @State private var run = false
    @State private var flipped = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        SceneStage(onSkip: onGo) {
            VStack(spacing: 18) {
                SceneTitle(text: L("onb.new_bug.title"))
                SkinBugView(skin: Album.shared.equippedSkin(for: species.rawValue), species: species)
                    .frame(width: 140, height: 140)
                    .offset(x: run || reduceMotion ? 0 : -320)
                    .rotation3DEffect(.degrees(flipped ? 0 : (reduceMotion ? 0 : 90)), axis: (x: 0, y: 1, z: 0))
                Text(species.displayName)
                    .font(Theme.heading(26))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundColor(Theme.goldLight)
                Text(L(species.ruleKey))
                    .font(Theme.font(15, .semibold))
                    .foregroundColor(Theme.textOnDark)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                PrimaryButton(L("common.play"), systemImage: "play.fill", kind: .green, fullWidth: true) { onGo() }
            }
        }
        .onAppear {
            SoundEngine.shared.play(.wake)
            withAnimation(.easeOut(duration: 0.7)) { run = true }
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7).delay(0.7)) { flipped = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { SoundEngine.shared.play(.cardFlip) }
        }
    }
}

/// "Hard restoration" gift: a centred framed popup (panel art + ribbon title) with a red / purple "hard"
/// accent, the booster gift as item tiles that pop in one by one, and Play. TF49: no more half-empty dark
/// screen and no breathing edge frame (it read as a stray bar at the screen edge).
struct FirstHardScene: View {
    let gift: RewardBundle
    let onGo: () -> Void
    @State private var shown = false
    @State private var tilesIn = 0
    @State private var flash = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let hardRed = Color(hex: "#C8323A")
    private static let hardPurple = Color(hex: "#6E2A8C")

    private var boosterGifts: [(id: BoosterID, n: Int)] {
        BoosterID.allCases.compactMap { b in
            let n = gift.boosters[b.rawValue] ?? 0
            return n > 0 ? (b, n) : nil
        }
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: "#2B0F22"), Color(hex: "#170814")], startPoint: .top, endPoint: .bottom)
                .opacity(0.96)
                .overlay(RadialGradient(colors: [Self.hardRed.opacity(0.35), .clear], center: .center,
                                        startRadius: 0, endRadius: 380))
                .ignoresSafeArea()

            VStack(spacing: 14) {
                emblem
                Text(L("onb.hard.text"))
                    .font(Theme.font(16, .heavy))
                    .foregroundColor(Theme.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if boosterGifts.isEmpty {
                    RewardRow(reward: gift, iconSize: 26)
                } else {
                    HStack(spacing: 12) {
                        ForEach(Array(boosterGifts.enumerated()), id: \.offset) { k, g in
                            tile(g.id, g.n)
                                .scaleEffect(tilesIn > k || reduceMotion ? 1 : 0.2)
                                .opacity(tilesIn > k || reduceMotion ? 1 : 0)
                        }
                    }
                    .environment(\.layoutDirection, .leftToRight)
                }
                PrimaryButton(L("common.play"), systemImage: "play.fill", kind: .green, fullWidth: true, fontSize: 24) { onGo() }
                    .padding(.top, 4)
            }
            .padding(.top, 34)
            .frame(maxWidth: 360)
            .kitPanel(.popup)
            .overlay(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [Self.hardRed, Self.hardPurple], startPoint: .topLeading,
                                                 endPoint: .bottomTrailing), lineWidth: 3)
                    .padding(4)
                    .shadow(color: Self.hardRed.opacity(0.6), radius: 8)
                    .allowsHitTesting(false)
            )
            .overlay(alignment: .top) {
                KitRibbon(title: L("level.hard_restoration"))
                    .offset(y: -24)
            }
            .padding(.horizontal, 22)
            .scaleEffect(shown || reduceMotion ? 1 : 0.85)
            .opacity(shown ? 1 : 0)
        }
        .onAppear {
            SoundEngine.shared.setMusicTheme(.hard)
            withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) { shown = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { flash += 1 }
            let n = max(1, boosterGifts.count)
            for k in 0..<n {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.55 + 0.2 * Double(k)) {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.5)) { tilesIn = k + 1 }
                    SoundEngine.shared.play(.coin, volume: 0.7)
                    Haptics.shared.light()
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6 + 0.2 * Double(n)) { Haptics.shared.success() }
        }
    }

    /// Red / purple seal with a flame: the "hard" accent.
    private var emblem: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color(hex: "#FF6A4D"), Self.hardRed, Self.hardPurple],
                                     center: UnitPoint(x: 0.4, y: 0.35), startRadius: 2, endRadius: 40))
            Circle().strokeBorder(Theme.goldFrameGradient, lineWidth: 3)
            Image(systemName: "flame.fill")
                .font(.system(size: 30, weight: .heavy))
                .foregroundStyle(LinearGradient(colors: [Color(hex: "#FFF1B8"), Theme.coin], startPoint: .top, endPoint: .bottom))
                .shadow(color: Self.hardRed, radius: 0, x: 0, y: 2)
        }
        .frame(width: 66, height: 66)
        .background(RingFlash(trigger: flash, color: Self.hardRed).frame(width: 110, height: 110))
        .overlay(SparkBurst(trigger: flash, count: 14, color: Color(hex: "#FF8A5C"), speed: 150))
        .shadow(color: Self.hardRed.opacity(0.5), radius: 8)
        .accessibilityHidden(true)
    }

    private func tile(_ b: BoosterID, _ n: Int) -> some View {
        VStack(spacing: 4) {
            SymbolArt(b.symbolName, art: b.artName, size: 42, color: Self.hardPurple, weight: .heavy)
                .frame(width: 66, height: 66)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(LinearGradient(colors: [Color(hex: "#FFF6EA"), Color(hex: "#EBD3F2")], startPoint: .top, endPoint: .bottom))
                )
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Self.hardPurple.opacity(0.55), lineWidth: 2))
                .overlay(alignment: .bottomTrailing) {
                    Text("×\(n)")
                        .font(Theme.display(16))
                        .foregroundColor(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Self.hardRed))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.8), lineWidth: 1.5))
                        .offset(x: 8, y: 6)
                }
            Text(b.displayName)
                .font(Theme.font(12, .heavy))
                .foregroundColor(Theme.inkSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: 80)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Museum scenes

/// "The lobby is open!" (<= 12 s): ribbon cut, visitors, confetti, fanfare, the room reward.
struct RoomOpenedScene: View {
    let roomId: String
    let onClose: () -> Void
    @State private var cut = false
    @State private var burst = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var def: MuseumRoomDef? { Museum.shared.roomDefs.first(where: { $0.id == roomId }) }

    var body: some View {
        SceneStage(onSkip: finish) {
            VStack(spacing: 16) {
                SceneTitle(text: LF("museum.room_open", def.map { Museum.shared.roomTitle($0.id) } ?? ""))
                ZStack {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Theme.backgroundLift)
                    VisitorsLayer(count: 8, stops: [0.15, 0.3, 0.45, 0.6, 0.75, 0.9], goldStops: [], benchStop: nil,
                                  exclaimAt: Date())
                    ribbon
                }
                .frame(height: 200)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(SparkBurst(trigger: burst, count: 30, color: Theme.goldLight, speed: 260, confetti: true))
                HStack(spacing: 8) {
                    BlestkiIcon(size: 16)
                    Text(L("museum.room_reward"))
                        .font(Theme.font(15, .heavy))
                        .foregroundColor(Theme.textOnDark)
                        .fixedSize(horizontal: false, vertical: true)
                }
                PrimaryButton(L("museum.room_hooray"), systemImage: "party.popper.fill", kind: .green, fullWidth: true) {
                    finish()
                }
            }
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { cut = true }
                burst += 1
                SoundEngine.shared.play(.fanfare)
                Haptics.shared.play(.win)
            }
        }
    }

    private var ribbon: some View {
        HStack(spacing: 0) {
            Rectangle().fill(Theme.red).frame(height: 14)
                .rotationEffect(.degrees(cut && !reduceMotion ? 25 : 0), anchor: .leading)
            Rectangle().fill(Theme.red).frame(height: 14)
                .rotationEffect(.degrees(cut && !reduceMotion ? -25 : 0), anchor: .trailing)
        }
        .opacity(cut ? 0.4 : 1)
    }

    private func finish() {
        OnboardingDirector.shared.markShown(.lobbyOpen)
        onClose()
        let isLobby = Museum.shared.roomDefs.first?.id == roomId
        if isLobby && GoldenHall.shared.isTeaserVisible {
            AppRouter.shared.enqueue(.goldenDoors)
        }
    }
}

/// Cliffhanger: the golden doors (N/12 gold frames), then the Renaissance hall under scaffolding.
struct GoldenDoorsTeaserScene: View {
    let onClose: () -> Void
    @ObservedObject private var hall = GoldenHall.shared
    @State private var glint = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        SceneStage(onSkip: finish) {
            VStack(spacing: 16) {
                SceneTitle(text: L("golden.title"))
                doors
                Text(LF("golden.teaser", hall.progress.have, hall.progress.need))
                    .font(Theme.font(16, .semibold))
                    .foregroundColor(Theme.textOnDark)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if let next = Museum.shared.roomDefs.dropFirst().first {
                    HStack(spacing: 8) {
                        Image(systemName: "hammer.fill").foregroundColor(Theme.goldLight)
                        Text(LF("golden.next_room", Museum.shared.roomTitle(next.id), next.levels.lowerBound))
                            .font(Theme.font(14, .bold))
                            .foregroundColor(Theme.textOnDarkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                PrimaryButton(L("golden.wait"), systemImage: "hourglass", kind: .gold, fullWidth: true) { finish() }
            }
        }
        .onAppear {
            Analytics.log(.cliffhangerShown(kind: "golden_doors", level: Economy.shared.maxLevel,
                                            tSec: OnboardingDirector.shared.sessionSeconds, byTime: false))
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) { glint = true }
        }
    }

    private var doors: some View {
        HStack(spacing: 4) {
            ForEach(0..<2, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.goldFrameGradient)
                    .frame(width: 80, height: 170)
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.goldDark, lineWidth: 3))
                    .overlay(Image(systemName: "crown.fill").foregroundColor(Theme.goldDark).padding(.top, 20), alignment: .top)
            }
        }
        .shadow(color: Theme.goldLight.opacity(glint ? 0.9 : 0.3), radius: glint ? 24 : 8)
    }

    private func finish() {
        OnboardingDirector.shared.markShown(.goldenDoors)
        onClose()
    }
}
