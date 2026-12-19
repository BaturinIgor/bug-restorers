//
//  SquadBar.swift
//  UI
//
//  Squad panel (up to 5 species + ladybug when it has charges): look, name, charges.
//  Tapping a species selects it and shows its eating rule for 2 s. Below: boosters
//  (ladybug, magnifier, undo) with stock or coin price.
//  Game feel (docs/08-game-feel.md 7): squad bugs blink and wiggle their antennae at rest (15 fps),
//  the selected bug does a happy hop; both off with Reduce Motion.
//

import SwiftUI

struct SquadBar: View {
    @ObservedObject var controller: GameController
    @ObservedObject var session: GameSession
    @ObservedObject private var album = Album.shared
    /// Update 1.1: one shared breathing clock for the whole squad (each bug offsets it by its own phase).
    @State private var breathe = false
    @Environment(\.decorFPSScale) private var decorFPSScale

    /// Idle life only while the level runs and nothing covers it (pause, buy prompt); breathing also off in eco.
    private var levelLive: Bool {
        (session.phase == .playing || session.phase == .animating) && !controller.showPause && controller.buyPrompt == nil
    }

    var body: some View {
        HStack(spacing: 8) {
            ForEach(session.squad) { s in
                SquadSlot(species: s,
                          breathe: breathe,
                          charges: session.chargeCount(s),
                          selected: session.selectedSpecies == s,
                          bonus: session.bonusSpecies == s,
                          bouncing: controller.bounce == s,
                          enabled: session.phase == .playing,
                          // Idle life only while the level runs (it ran at 15 fps x 5 bugs under the win / fail screens).
                          idle: levelLive,
                          skin: s == .ladybug ? nil : controller.skin(for: s)) {
                    controller.select(s)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .decorLoop(enabled: levelLive && decorFPSScale >= 1,
                   start: { breathe = true }, stop: { breathe = false })
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.black.opacity(0.35))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Theme.gold.opacity(0.6), lineWidth: 1.5))
        )
        // The rule tip floats above the squad (over the board's bottom edge) instead of pushing the column:
        // selecting a bug must never change the board size (device report).
        .overlay(alignment: .top) {
            ZStack {
                if let tip = controller.ruleTip {
                    HStack(spacing: 8) {
                        PaintedGlyph(systemName: "info.circle.fill")
                        Text(tip.ruleText)
                            .font(Theme.font(14, .bold))
                            .foregroundColor(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    // Full squad width: a narrower bubble left the ends of the strip under it peeking out (build 103).
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.creamGradient))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.gold, lineWidth: 1.5))
                    .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .allowsHitTesting(false)
                }
            }
            .alignmentGuide(.top) { d in d[.bottom] + 6 }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: controller.ruleTip)
    }
}

struct SquadSlot: View {
    let species: Species
    /// Shared breathing state of the squad (SquadBar); this bug breathes 1.5 % with its own phase and tempo.
    var breathe: Bool = false
    let charges: Int
    let selected: Bool
    let bonus: Bool
    let bouncing: Bool
    let enabled: Bool
    var idle: Bool = true
    /// v2: try-on / equipped skin of the species.
    var skin: SkinDef? = nil
    let action: () -> Void
    @State private var hop = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 1.1-1.4 s per breath and a 0-1.2 s start offset from the species name, so the squad never breathes in sync.
    private var breathAnimation: Animation {
        let sum = species.rawValue.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        let k = Double(sum % 31) / 31
        return .easeInOut(duration: 1.1 + 0.3 * k).repeatForever(autoreverses: true).delay(1.2 * k)
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                IdleSquadBug(species: species, skin: skin, animated: idle)
                    .frame(width: 46, height: 46)
                    .scaleEffect(x: breathe ? 1.012 : 1, y: breathe ? 1.015 : 1, anchor: .bottom)
                    .animation(breathe ? breathAnimation : .linear(duration: 0), value: breathe)
                    .scaleEffect(x: hop ? 0.88 : 1, y: hop ? 1.12 : 1, anchor: .bottom)
                    .offset(y: hop ? -12 : 0)
                    .scaleEffect(bouncing ? 1.3 : (selected ? 1.08 : 1))
                    .offset(y: bouncing ? -10 : 0)
                    .animation(.spring(response: 0.3, dampingFraction: 0.45), value: bouncing)
                    .onChange(of: selected) { isOn in
                        guard isOn, !reduceMotion else { return }
                        withAnimation(.easeOut(duration: 0.12)) { hop = true }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.5)) { hop = false }
                        }
                    }
                Text(species.displayName)
                    .font(Theme.font(12, .heavy))
                    .foregroundColor(selected ? Theme.ink : Theme.textOnDark)
                    // Review 8: >= 12 pt; long names ("Kumbang Sungut") take 2 lines instead of shrinking.
                    .labelLines(species.displayName)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: 70)
            .padding(.vertical, 6)
            .padding(.horizontal, 4)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(selected ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.backgroundLift))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(selected ? Theme.goldLight : Theme.goldDark.opacity(0.6), lineWidth: selected ? 3 : 1)
            )
            .overlay(alignment: .topTrailing) {
                Text("\(charges)")
                    .font(Theme.font(14, .heavy))
                    .foregroundColor(.white)
                    .frame(minWidth: 24, minHeight: 24)
                    .background(Circle().fill(charges > 0 ? Theme.green : Theme.red))
                    .overlay(Circle().strokeBorder(Color.white, lineWidth: 1.5))
                    .directionalOffset(x: 6, y: -6)
                    .contentTransition(.numericText())
            }
            .overlay(alignment: .topLeading) {
                if bonus {
                    PaintedGlyph(systemName: "star.circle.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(Theme.coin)
                        .background(Circle().fill(Theme.ink))
                        .directionalOffset(x: -5, y: -5)
                }
            }
            .opacity(charges > 0 ? 1 : 0.5)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(Text("\(species.displayName) \(charges)"))
    }
}

struct BoosterBar: View {
    @ObservedObject var controller: GameController
    @ObservedObject var session: GameSession
    @ObservedObject private var economy = Economy.shared

    var body: some View {
        HStack(spacing: 14) {
            boosterButton(.ladybug, enabled: session.phase == .playing && (session.level.id >= 6 || session.level.id == 0)) {
                controller.useLadybug()
            }
            boosterButton(.magnifier, enabled: session.phase == .playing) {
                controller.useHint()
            }
            boosterButton(.undo, enabled: session.canUndo, free: session.freeUndosLeft > 0 && session.canUndo) {
                controller.useUndo()
            }
        }
    }

    private func boosterButton(_ b: BoosterID, enabled: Bool, free: Bool = false, action: @escaping () -> Void) -> some View {
        let count = economy.boosterCount(b)
        return Button {
            SoundEngine.shared.play(.click)
            Haptics.shared.tap()
            action()
        } label: {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [ButtonKind.secondary.top, ButtonKind.secondary.bottom], startPoint: .top, endPoint: .bottom))
                    .background(Circle().fill(ButtonKind.secondary.shadow).offset(y: 3))
                    .overlay(Circle().strokeBorder(Theme.gold, lineWidth: 2))
                SymbolArt(b.symbolName, art: b.artName, size: 24, color: b == .ladybug ? Theme.red : Theme.ink, weight: .bold)
            }
            .frame(width: 58, height: 58)
            .overlay(alignment: .bottom) {
                Group {
                    if free {
                        Text(L("game.free"))
                    } else if count > 0 {
                        Text("x\(count)")
                    } else {
                        HStack(spacing: 2) {
                            CoinIcon(size: 12)
                            Text(CoinLabel.grouped(b.priceCoins))
                        }
                    }
                }
                .font(Theme.font(12, .heavy))
                .foregroundColor(.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(free ? Theme.green : (count > 0 ? Theme.accentDark : Theme.ink)))
                .offset(y: 10)
            }
            .opacity(enabled ? 1 : 0.45)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        // Round 3: after the move that cost the 3rd star the undo button pulses (with the star-slip toast).
        .juicePulse(b == .undo && enabled && controller.undoPulse, amount: 0.12, period: 0.9)
        .overlay {
            if b == .undo && enabled && controller.undoPulse {
                Circle()
                    .strokeBorder(Theme.goldLight, lineWidth: 3)
                    .frame(width: 66, height: 66)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityLabel(Text(b.displayName))
    }
}

/// Squad bug: the painted sprite at rest (Dec 19: no blink frame swap, it jerked; no per-frame redraw). Life comes
/// from the slot's breathing (SquadSlot, repeatForever scale) and, for a worn skin, a soft halo in its palette
/// and an occasional shine sweep over the shell (epic+).
struct IdleSquadBug: View {
    @Environment(\.decorPaused) private var decorPaused
    @Environment(\.decorFPSScale) private var decorFPSScale
    @Environment(\.scenePhase) private var scenePhase
    let species: Species
    /// v2: the worn skin (try-on or equipped).
    var skin: SkinDef? = nil
    /// False: drawn at rest (no shine).
    var animated: Bool = true
    @ObservedObject private var album = Album.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(species: Species, skin: SkinDef? = nil, animated: Bool = true) {
        self.species = species
        self.skin = skin
        self.animated = animated
    }

    private var phase: Double {
        let sum = species.rawValue.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return Double(sum % 97) / 97
    }

    /// Painted sprite of the worn skin, only when the art is of this species (a multi-species skin such as
    /// myth_leonardo_2027 has ant art only). Nil: the species sprite tinted to the skin's shell (BugShape).
    static func spriteId(species: Species, skin: SkinDef?) -> String? {
        guard let skin, skin.species == species.rawValue else { return nil }
        guard let id = BugSprites.id(species: species, skin: skin), id != species.rawValue else { return nil }
        return id
    }

    private var shine: Bool {
        animated && !reduceMotion && !decorPaused && decorFPSScale >= 1 && scenePhase == .active
            && !SnapshotMode.isActive && (skin?.rarity ?? .common) >= .epic
    }

    var body: some View {
        ZStack {
            if let skin {
                SoftGlow(color: SkinFX.glowColor(skin))
                    .opacity(skin.rarity >= .legendary ? 0.5 : 0.35)
                    .scaleEffect(0.9)
            }
            if let sid = Self.spriteId(species: species, skin: skin), let img = BugSprites.image(sid, pose: "master") {
                // Build 76 (Igor): a skin with painted art shows its sprite (not the vector bug + drawn overlay).
                // 8% inset: tall skin antennae (starry ant) stay inside the slot (Igor, build 103).
                GeometryReader { geo in
                    img.resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .goldenTint(species.isGolden)
                        .padding(min(geo.size.width, geo.size.height) * 0.08)
                        .frame(width: geo.size.width, height: geo.size.height)
                }
                .aspectRatio(1, contentMode: .fit)
                .juiceGlint(shine, period: 3.4 + phase * 1.8, opacity: 0.5)
            } else {
                BugShape(species: species, art: skin?.art ?? species.currentArt, golden: species.isGolden)
                    .juiceGlint(shine, period: 3.4 + phase * 1.8, opacity: 0.45)
            }
        }
    }
}

private extension View {
    /// The golden-bug look of BugSprites.draw(golden:) for a SwiftUI sprite image.
    @ViewBuilder func goldenTint(_ on: Bool) -> some View {
        if on { self.saturation(0.35).colorMultiply(Theme.goldLight) } else { self }
    }
}
