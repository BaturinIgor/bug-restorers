# Heat audit, Dec 11 (phone still gets hot)

Before this pass, the governor (`Perf`, env `decorPaused`) switched on only at thermal `.serious`/`.critical` or in Low Power Mode, which is too late. Decorative loops also kept running in places the player could not see them.

## Governor tiers (GameCore/Perf.swift, App/BugRestorersApp.swift)
- New **eco** tier: thermal `.fair` (and not hot) sets `Perf.eco`. The App injects env `decorFPSScale` (1.0 normally, 0.5 in eco).
- Decorative `TimelineView(.animation(minimumInterval: 1.0 / (fps * decorFPSScale)))`, so eco halves their rate. Sites: Juice (pulse 20, glint 30, shimmer 24, BurstRays 30), SkinFX (2), MuseumScene (visitors 15, legendary frame 15), MuseumView (premium decor 10, code pedestal 15), HomeView ring pulse, GoldenHallView dust, BugSprites idle, SquadBar, BoosterUI highlight, BoardCanvas:1168 decor, PackOpenView idle float (only while not charging).
- Gameplay timelines are untouched: board move at 60, particles at 60, the pack tear charge, and the feast overlay.
- New `DecorLoop` modifier (`.decorLoop(enabled:start:stop:)`) for SwiftUI `repeatForever` loops. A loop runs only while the view is on screen, the scene is active, `!decorPaused`, Reduce Motion is off and snapshot mode is off. Otherwise its state is reset inside a `disablesAnimations` transaction. SwiftUI interpolates these loops on the main thread every display frame, so each one left running was a continuous cost.

## Views kept alive under other screens (App/RootView.swift, UI/MuseumView.swift)
- **HomeView stayed alive under GameView and under every overlay.** Being covered fires no `onDisappear`, so the museum visitors, glints, pulses, decor, foil and greenhouse sway kept running during the whole game. This was the biggest leak. Fix: HomeView gets `decorPaused = hot || game != nil || !overlays.isEmpty`.
- GameView gets `decorPaused` while any overlay is on top. Its board decor timelines and the boss frame pause.
- Overlay stack: only the top overlay animates its decor. Each lower one gets `decorPaused = index < count - 1`.
- HallPager keeps the neighbour halls' `.content` pages alive off screen at opacity 0. Their decor timelines now run only while a finger drags (`i != idx && dragX == 0` → paused).
- Tabs are a `switch`, so only the current tab is alive and nothing more was needed there.

## repeatForever loops moved to `decorLoop`
CardView foil (see below), GHSway (every growing plant), GHReadySparkle, GHVisitorBug, WinStarGleam (x3, with shadows), WinView sun fan (plusLighter), ShowcaseFix rays (40 s spin), BoardCanvas hint pulse (can stay up during long idle), HardLevelFrame (boss / hard frame), EventMinigamesFix epic token rim spin and blurred button halo (`enabled: glowing`), MuseumHallFix squad hop and twinkle (explicit `onChange(decorPaused)` and `onDisappear` stop), OnboardingScenes golden-door glint, HomeView current level node pulse, StoryDialog breathe, HandPointer (MuseumView), HallReveal glint.

Left as they were:
- RootView splash: brief.
- TutorialOverlay hand: instructional and short-lived.
- ShowcaseView reveal: it already gates with `idleOn`, and the seam pulse lasts only during stage 0.

## Expensive modifiers
- **HardLevelFrame** (full-screen strokeBorder): the shadow (radius 10) sat under an animated opacity for the whole boss level. It is now `.shadow` then `.opacity`, so the breathing fades the finished layer, and the loop pauses via `decorLoop`.
- **CardView foil**: a grid of foil cards ran one display-rate sweep per card. Only cards with `width >= 160` (detail / featured) animate. Small cards show a still shine (`phase = 0.1`).
- PackOpenView: the sealed pack (art + glow shadow radius 18 + 3D rotation) is rebuilt inside a 30 fps TimelineView while it waits for a tap. The idle float now uses the eco rate and pauses when hot or covered.
- The `.blur` sites (PhotoFix, GalleryView Canvas filter, LeagueView / EventsParts avatar halos, FameView, PaintingCompleteView light cone) are static. They are not inside a timeline and not under a loop, so I left them. The one animated blur, the EventMinigamesFix halo, is now gated.
- `drawingGroup()` appears once (LuckyWheel disc, rotated as one layer). That is fine.
- TimelineView closures checked: Museum / GoldenHall / Juice / SkinFX bodies are Canvas draws or a single modifier on `content`. No large `scaledToFill` background is inside a timeline closure. The `MuseumBackground` image sits at the root, outside any timeline.

## Particle and one-shot timelines (checked, OK)
- ParticleLayer pauses on `!field.active`.
- GreenhouseParts petals and Juice coin flight set `finished`, also on `onDisappear`.
- Juice burst pauses on `burstStart == nil`.
- SkinFeastOverlay is dropped by GameView when it ends.
- FailView ghost pauses without a ghost.
- MechanicIntro demo loops only while that overlay is up.

## Frame rate cap
`CADisableMinimumFrameDurationOnPhone` is set nowhere (I checked BugRestorers/project.yml and the repo), so iPhones keep the 60 Hz Core Animation cap. Left absent.

## Not changed / follow-ups
- BoardCanvas:968 board timeline ticks at 15 fps while idle (60 during moves). It is gameplay, so I left it untouched. If heat persists, pause it when the board is idle.
- LeagueView / RaceView / Components periodic timers (1 s to 30 s) are negligible.
