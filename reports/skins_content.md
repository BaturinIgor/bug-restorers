# Skins content: epic/legendary slots + seasonal sets (year 1)

Date: 2026-12-08. Scope: `Resources/skins.json`, `Resources/Localizable.xcstrings`, minimal code in `GameCore/SoundEngine.swift` and `UI/BoardCanvas.swift` (`UI/BugShape.swift` untouched: it only draws the base bug, slots are drawn by `UI/SkinFX.swift`).

## 1. What was wrong

- VIP (`vip_yyyy_MM`) and pass (`pass_<eventId>_epic`) skins exist only as procedural ids in `GameCore/Skins.swift`: `SkinDef.slots` defaults to `SkinSlots(look: "card")`, so no run/bite/trail/sfx.
- No seasonal sets in `skins.json` (only `royal`).
- Several existing legendary/mythic/royal presets did not hit any renderer branch (`SkinFX` matches substrings), so they silently fell back to the plain walk, the default star bite or dot trail. Examples: `sun_rise` (teleport needs `sunrise`), `planetarium`, `dragon_snake`, `bow`, `curtsy`, `train_entrance`, `chip`, `claw`, `hieroglyph`, `lily_dab`, `ripples`, `constellations`, `sketch_in`, `silverpoint`, `codex`.
- Sound aliases made different skins sound identical: `harpsichord_high` = `harpsichord` (royal chancellor = royal empress), `porcelain_bell` = `celesta` (porcelain legendary = royal lady), `space_pad` = `organ` (astronomer = stained glass bee). The doc 09 1.5 launch sound packs (wood, glass, bell, 8-bit, paper, drum) had no timbre.
- `"march"` contains `"arc"`, and `BoardRenderer.drawBug` checked `arc` before `jerky`, so the royal guard's march flew in on an arc.
- The trail renderer reads `fx.trail.life` (seconds), but the file only had `life_ms`, so every trail used 0.9 s.

## 2. How skin params are consumed (what values are "supported")

| Slot | Consumer | Supported values (substring match, first match wins) |
|---|---|---|
| run | `RunStyle` (`UI/SkinFX.swift`) -> `BoardRenderer.drawBug` (`UI/BoardCanvas.swift`), showcase mini preview | `arc` (arc/comet/hover/flight/fly/parade), `comet`, `jerky` (windup/march/jerk), `hop` (hop/jump/reverence), `spin` (tumble/roll), `teleport` (teleport/flash/sunrise), `flames` (blaze/fire), `egg`, `glide` (slide/glide/skate/ice). Primary move on the board: jerky > arc > hop > teleport (after this fix); comet/flames/spin/egg/glide combine |
| bite | `SkinFX.drawBite` | brush; ratchet/gear; shard/crystal/glass; ember/**ash**; jewel/diamond/spark; laser/beam; bubble; petal/fan/seal; hammer/drum/scepter/baton; else default star |
| trail | `SkinFX.drawTrail` (life = `fx.trail.life`, s) | swirl; gear; prism/light; feather/ember; leaf/gold; note; snow/frost; star; bubble; lily/fleur/petal/rose; else palette dots (dust, confetti, ink, neon) |
| sfx | `SoundEngine.playSkinCrunch` -> `SkinTimbre(sfxPreset:)` | harp, clock, glass_harmonica, crackle, music_box, lute, snare, harpsichord, celesta, organ, gong, sistrum, pizzicato, sleigh, trumpet, flute, **porcelain_bell, space_pad, harpsichord_high, wood, bell, chip, paper** (new), aliases glass, drum, 8bit |
| feast (set bonus) | `SkinFX.drawFeast` | vortex/starry, clock, refraction/prism, rebirth/phoenix, surprise/egg, coronation/crown, rose/window, else generic fireworks |
| other fx keys | none | only `fx.trail.life` is read; all other fx numbers are spec/documentation |

Traps found: `flash` contains `ash` (bite -> ember), `march` contains `arc`, `seashell` contains `ash`, `december`/`november` contain `ember` (look -> phoenix), any `ice` in a look/run (`spice`, `lattice`). The validator below checks every preset against these rules.

## 3. Code changes (minimal)

- `GameCore/SoundEngine.swift`: `SkinTimbre` gets 7 real cases: `porcelainBell`, `spacePad`, `harpsichordHigh` (were aliases) and `wood`, `bell`, `chip`, `paper` (doc 09 1.5 launch packs); aliases `glass` -> glass_harmonica, `drum` -> snare, `8bit` -> chip. `renderTimbre` renders each (harpsichord_high = harpsichord one octave up; wood block knock; inharmonic bell; 8-bit square with a 120 ms gate; low-passed noise rustle; china "ting"; soft detuned pad). Same pentatonic notes, only the timbre changes (doc 10 4.4). The switch stays exhaustive; no other `SkinTimbre` switch exists in the project.
- `UI/BoardCanvas.swift` (`drawBug`): `jerky` is checked before `arc`, so `march` walks in 6 jerks as specified (windup unaffected).

Swift was checked by hand (no compiler in this environment): only iOS 16-safe Foundation/AVFoundation math, non-escaping closures capturing local `var`s as the existing Karplus-Strong case already does.

## 4. skins.json changes

### 4.1 Existing skins: presets that now hit a real branch

| Skin | Slot: old -> new |
|---|---|
| leg_stained_bee | run `light_beam` -> `light_beam_flash` (teleport in a flash of light) |
| leg_porcelain_caterpillar | bite `chip` -> `chip_shard` |
| leg_conductor_ant | run `bow` -> `bow_reverence` (hop) |
| leg_astronomer_scarab | run `planetarium` -> `planetarium_arc`; bite `star_flash` -> `nova_spark`; trail `constellations` -> `constellation_stars` |
| leg_ice_longhorn | bite `freeze_chip` -> `freeze_glass` |
| leg_jade_dragon | run `dragon_snake` -> `dragon_snake_glide`; bite `claw` -> `claw_hammer` |
| leg_pharaoh_scarab | run `sun_rise` -> `sunrise`; bite `hieroglyph` -> `hieroglyph_beam`; trail `sand` -> `sand_gold` |
| leg_monet_bee | bite `lily_dab` -> `lily_brush_dab`; trail `ripples` -> `ripple_bubbles` |
| myth_leonardo_2027 | run `sketch_in` -> `sketch_in_flash`; bite `silverpoint` -> `silverpoint_brush`; trail `codex` -> `codex_gears` (doc: gear/wing sketches) |
| set_royal_chancellor / empress / lady / king | run `stately` -> `stately_glide`; bite `bee_emblem` -> `bee_emblem_spark`; run `curtsy` -> `curtsy_reverence`; run `train_entrance` -> `train_comet` |

All skins with `fx.trail.life_ms` also get `fx.trail.life` (seconds) so the renderer honours it.

### 4.2 New content (48 skins, 4 sets, 4 statues)

- **Seasonal sets** follow doc 09 1.5 / doc 10 4.5: 5 epic skins, one per species, cosmetic bonus only (3/5 visitors' costumes; 5/5 own feast + statue decor + profile frame). They release on the album-season Monday (8-week seasons from 2027-02-01, `album_season_end` 2027-03-29), which is also a pass start in `events_schedule` (biweekly Mondays from `pass_2027_01` 2027-02-01). Spring = the first exhibition (launch week 4, doc 09 6), winter = doc 10 4.10 "Зимний бал".
- **Sources per set**: 2 gold-track pass epics (ids exactly as `LiveEvents` grants them: `pass_` + eventId + `_epic`, `sellable: false`), 1 exhibition final (`event_id` = the `puzzle_2027wNN` starting that Monday, 14 days, `sellable: false`), 2 showcase skins (400 gems / 600 blestki).
- **Standalone gold-track pass epics** for every other 2027 pass (`pass_2027_01..24`) and **VIP skins** `vip_2027_03..vip_2028_02` (launch year). `vip_2027_02` stays procedural: pre-launch month, and `MonetizationTests.testSkinCatalogIsDeterministic` expects `kind == "vip"` for it.
- Same-season reuse of legendary timbres follows doc 10 4.3 (spring: clock, glass_harmonica; summer: crackle, music_box; autumn: pizzicato, space_pad; winter: sleigh, gong). Other epics use the non-legendary timbres.
- Extra JSON fields (`release_date`, `event_id`, `season`, `vip_month`, set `season_end` / `exhibition_end` / `archive_date`) are ignored by the current `Codable` decoder; they carry exact dates for code that needs them.
- Statues `statue_spring_flora`, `statue_summer_helios`, `statue_autumn_pomona`, `statue_winter_boreas`: cosmetics `kind: golden_decor`, not for sale (like `pedestal_throne` for royal).

#### Цветущая весна / Spring Blossom (`spring_2027`)

Release 2027-03-29, album season to 2027-05-24, exhibition to 2027-04-12, showcase archive ~2027-05-28, release_month 1. Bonus: 3/5 `visitors_flower_wreaths`; 5/5 feast `rose_bloom` (rose branch), decor `statue_spring_flora`, profile frame `profile_spring_2027`.

| id | ru / en | species | source | run | bite | trail | sfx | release | month |
|---|---|---|---|---|---|---|---|---|---|
| `pass_pass_2027_05_epic` | Муравей-садовник / Gardener Ant | ant | pass_gold | `sprout_hop` (hop) | `trowel_hammer` (hammer) | `dew_bubbles` (bubble) | `wood` | 2027-03-29 | 1 |
| `season_spring_lilac` | Сиреневый усач / Lilac Longhorn | longhorn | showcase | `lilac_glide` (walk+glide) | `blossom_fan` (petal) | `lilac_petals` (petal) | `celesta` | 2027-03-29 | 1 |
| `season_spring_cherry` | Пчела-сакура / Cherry Blossom Bee | bee | exhibition_spring_2027 | `blossom_flight` (arc) | `pollen_spark` (spark) | `pollen_swirl` (swirl) | `glass_harmonica` | 2027-03-29 | 1 |
| `season_spring_tulip` | Тюльпанная гусеница / Tulip Caterpillar | caterpillar | showcase | `tulip_roll` (walk+spin) | `tulip_brush` (brush) | `birdsong_notes` (note) | `bell` | 2027-03-29 | 1 |
| `pass_pass_2027_06_epic` | Майский жук / May Beetle | scarab | pass_gold | `thunder_flash` (teleport) | `raindrop_bubble` (bubble) | `rainbow_prism` (prism) | `clock` | 2027-04-12 | 2 |

#### Солнечное лето / Sunny Summer (`summer_2027`)

Release 2027-05-24, album season to 2027-07-19, exhibition to 2027-06-07, showcase archive ~2027-07-23, release_month 3. Bonus: 3/5 `visitors_sun_hats`; 5/5 feast `sunbeam_refraction` (refraction branch), decor `statue_summer_helios`, profile frame `profile_summer_2027`.

| id | ru / en | species | source | run | bite | trail | sfx | release | month |
|---|---|---|---|---|---|---|---|---|---|
| `pass_pass_2027_09_epic` | Муравей-сёрфер / Surfer Ant | ant | pass_gold | `surf_glide` (walk+glide) | `shell_shard` (shard) | `sea_foam_bubbles` (bubble) | `drum` | 2027-05-24 | 3 |
| `season_summer_kite` | Усач-воздушный змей / Kite Longhorn | longhorn | showcase | `kite_flight` (arc) | `sunbeam` (beam) | `sun_stars` (star) | `trumpet` | 2027-05-24 | 3 |
| `season_summer_firefly` | Пчела-светлячок / Firefly Bee | bee | exhibition_summer_2027 | `firefly_glow` (arc+flames) | `glow_spark` (spark) | `glow_swirl` (swirl) | `music_box` | 2027-05-24 | 3 |
| `season_summer_campfire` | Гусеница у костра / Campfire Caterpillar | caterpillar | showcase | `campfire_blaze` (walk+flames) | `campfire_ember` (ember) | `marshmallow_dust` (dots) | `crackle` | 2027-05-24 | 3 |
| `pass_pass_2027_10_epic` | Пляжный скарабей / Beach Scarab | scarab | pass_gold | `beachball_roll` (walk+spin) | `sandcastle_hammer` (hammer) | `seagull_feather` (feather) | `chip` | 2027-06-07 | 4 |

#### Золотая осень / Golden Autumn (`autumn_2027`)

Release 2027-09-13, album season to 2027-11-08, exhibition to 2027-09-27, showcase archive ~2027-11-12, release_month 7. Bonus: 3/5 `visitors_scarves`; 5/5 feast `gold_rain` (generic_fireworks branch), decor `statue_autumn_pomona`, profile frame `profile_autumn_2027`.

| id | ru / en | species | source | run | bite | trail | sfx | release | month |
|---|---|---|---|---|---|---|---|---|---|
| `pass_pass_2027_17_epic` | Муравей-жёлудь / Acorn Ant | ant | pass_gold | `acorn_hop` (hop) | `nutcrack_hammer` (hammer) | `maple_leaf` (gold) | `wood` | 2027-09-13 | 7 |
| `season_autumn_harvest` | Усач-урожай / Harvest Longhorn | longhorn | showcase | `harvest_march` (jerky) | `grape_bubble` (bubble) | `wheat_dust` (dots) | `harpsichord` | 2027-09-13 | 7 |
| `season_autumn_honey` | Осенняя медовая пчела / Honey Bee of Autumn | bee | exhibition_autumn_2027 | `autumn_wind_glide` (walk+glide) | `honey_brush` (brush) | `leaf_swirl` (swirl) | `pizzicato` | 2027-09-13 | 7 |
| `season_autumn_mushroom` | Гусеница-грибница / Mushroom Caterpillar | caterpillar | showcase | `fog_flash` (teleport) | `chestnut_shard` (shard) | `harvest_moon_stars` (star) | `space_pad` | 2027-09-13 | 7 |
| `pass_pass_2027_18_epic` | Скарабей-сова / Night Owl Scarab | scarab | pass_gold | `owl_night_flight` (arc) | `lantern_spark` (spark) | `paper_lantern_light` (prism) | `paper` | 2027-09-27 | 7 |

#### Зимний бал / Winter Ball (`winter_2027`)

Release 2027-11-08, album season to 2028-01-03, exhibition to 2027-11-22, showcase archive ~2028-01-07, release_month 9. Bonus: 3/5 `visitors_ball_masks`; 5/5 feast `snow_vortex` (vortex branch), decor `statue_winter_boreas`, profile frame `profile_winter_2027`.

| id | ru / en | species | source | run | bite | trail | sfx | release | month |
|---|---|---|---|---|---|---|---|---|---|
| `pass_pass_2027_21_epic` | Муравей-конькобежец / Skater Ant | ant | pass_gold | `skate_glide` (walk+glide) | `snowball_hammer` (hammer) | `skate_snow` (snow) | `sleigh` | 2027-11-08 | 9 |
| `season_winter_waltz` | Усач-вальсирующий / Waltzing Longhorn | longhorn | showcase | `waltz_roll` (walk+spin) | `ball_fan` (petal) | `tinsel_stars` (star) | `harpsichord_high` | 2027-11-08 | 9 |
| `season_winter_aurora` | Пчела северного сияния / Aurora Bee | bee | exhibition_winter_2027 | `aurora_flight` (arc) | `icicle_glass` (shard) | `aurora_light` (prism) | `celesta` | 2027-11-08 | 9 |
| `season_winter_sled` | Гусеница на санках / Sled Caterpillar | caterpillar | showcase | `sled_jump` (hop) | `cocoa_bubble` (bubble) | `garland_gold` (gold) | `bell` | 2027-11-08 | 9 |
| `pass_pass_2027_22_epic` | Новогодний скарабей / New Year Scarab | scarab | pass_gold | `firework_comet` (arc+comet+flames) | `firecracker_spark` (spark) | `new_year_confetti` (dots) | `gong` | 2027-11-22 | 9 |

#### Standalone pass epics and VIP skins

| id | ru / en | species | source | run | bite | trail | sfx | release | month |
|---|---|---|---|---|---|---|---|---|---|
| `pass_pass_2027_01_epic` | Мозаичный муравей / Mosaic Ant | ant | pass_gold | `tile_hop` (hop) | `tile_shard` (shard) | `mosaic_confetti` (dots) | `chip` | 2027-02-01 | 0 |
| `pass_pass_2027_02_epic` | Акварельный усач / Watercolor Longhorn | longhorn | pass_gold | `wash_glide` (walk+glide) | `watercolor_brush` (brush) | `paint_bubbles` (bubble) | `bell` | 2027-02-15 | 0 |
| `pass_pass_2027_03_epic` | Пчела-фреска / Fresco Bee | bee | pass_gold | `fresco_flight` (arc) | `plaster_hammer` (hammer) | `fresco_dust` (dots) | `celesta` | 2027-03-01 | 0 |
| `pass_pass_2027_04_epic` | Гусеница-гобелен / Tapestry Caterpillar | caterpillar | pass_gold | `weave_roll` (walk+spin) | `needle_beam` (beam) | `thread_swirl` (swirl) | `harpsichord` | 2027-03-15 | 1 |
| `pass_pass_2027_07_epic` | Мраморный скарабей / Marble Scarab | scarab | pass_gold | `statue_flash` (teleport) | `chisel_hammer` (hammer) | `marble_dust` (dots) | `wood` | 2027-04-26 | 2 |
| `pass_pass_2027_08_epic` | Муравей-оригами / Origami Ant | ant | pass_gold | `paper_plane_flight` (arc) | `fold_fan` (petal) | `origami_petals` (petal) | `paper` | 2027-05-10 | 3 |
| `pass_pass_2027_11_epic` | Терракотовый усач / Terracotta Longhorn | longhorn | pass_gold | `clay_march` (jerky) | `pottery_shard` (shard) | `clay_dust` (dots) | `drum` | 2027-06-21 | 4 |
| `pass_pass_2027_12_epic` | Пчела поп-арт / Pop Art Bee | bee | pass_gold | `pop_hop` (hop) | `halftone_bubble` (bubble) | `comic_stars` (star) | `chip` | 2027-07-05 | 5 |
| `pass_pass_2027_13_epic` | Гусеница-батик / Batik Caterpillar | caterpillar | pass_gold | `dye_glide` (walk+glide) | `wax_drop_brush` (brush) | `batik_petals` (petal) | `celesta` | 2027-07-19 | 5 |
| `pass_pass_2027_14_epic` | Скарабей-граффити / Graffiti Scarab | scarab | pass_gold | `spray_comet` (arc+comet) | `spray_beam` (beam) | `neon_confetti` (dots) | `drum` | 2027-08-02 | 6 |
| `pass_pass_2027_15_epic` | Муравей-пуантилист / Pointillist Ant | ant | pass_gold | `dot_jump` (hop) | `dot_brush` (brush) | `pointillist_dots` (dots) | `bell` | 2027-08-16 | 6 |
| `pass_pass_2027_16_epic` | Усач-кубист / Cubist Longhorn | longhorn | pass_gold | `cube_roll` (walk+spin) | `cubist_shard` (shard) | `facet_prism` (prism) | `trumpet` | 2027-08-30 | 7 |
| `pass_pass_2027_19_epic` | Пчела-гравюра / Engraving Bee | bee | pass_gold | `burin_flight` (arc) | `etch_beam` (beam) | `ink_dust` (dots) | `harpsichord` | 2027-10-11 | 8 |
| `pass_pass_2027_20_epic` | Лаковая гусеница / Lacquer Caterpillar | caterpillar | pass_gold | `lacquer_glide` (walk+glide) | `gloss_spark` (spark) | `lacquer_gold` (gold) | `bell` | 2027-10-25 | 8 |
| `pass_pass_2027_23_epic` | Малахитовый скарабей / Malachite Scarab | scarab | pass_gold | `stone_flash` (teleport) | `malachite_shard` (shard) | `green_swirl` (swirl) | `celesta` | 2027-12-06 | 10 |
| `pass_pass_2027_24_epic` | Муравей-щелкунчик / Nutcracker Ant | ant | pass_gold | `toy_march` (jerky) | `nut_hammer` (hammer) | `sugar_snow` (snow) | `drum` | 2027-12-20 | 10 |
| `vip_2027_03` | Усач-куратор / Curator Longhorn | longhorn | vip_monthly | `curator_march` (jerky) | `magnifier_beam` (beam) | `catalog_notes` (note) | `harpsichord` | 2027-03-01 | 0 |
| `vip_2027_04` | Пчела-импрессионистка / Impressionist Bee | bee | vip_monthly | `breeze_flight` (arc) | `dab_brush` (brush) | `sunlit_prism` (prism) | `celesta` | 2027-04-01 | 2 |
| `vip_2027_05` | Шёлковая гусеница / Silk Caterpillar | caterpillar | vip_monthly | `silk_glide` (walk+glide) | `silk_fan` (petal) | `silk_swirl` (swirl) | `bell` | 2027-05-01 | 3 |
| `vip_2027_06` | Бронзовый скарабей / Bronze Scarab | scarab | vip_monthly | `bronze_roll` (walk+spin) | `bronze_hammer` (hammer) | `patina_dust` (dots) | `bell` | 2027-06-01 | 4 |
| `vip_2027_07` | Муравей-гондольер / Gondolier Ant | ant | vip_monthly | `gondola_glide` (walk+glide) | `oar_bubble` (bubble) | `serenade_notes` (note) | `harpsichord_high` | 2027-07-01 | 5 |
| `vip_2027_08` | Усач-сюрреалист / Surrealist Longhorn | longhorn | vip_monthly | `melting_flash` (teleport) | `dream_bubble` (bubble) | `dream_stars` (star) | `chip` | 2027-08-01 | 6 |
| `vip_2027_09` | Пчела ар-нуво / Art Nouveau Bee | bee | vip_monthly | `nouveau_flight` (arc) | `iris_fan` (petal) | `vine_petals` (petal) | `celesta` | 2027-09-01 | 7 |
| `vip_2027_10` | Гусеница-маскарад / Masquerade Caterpillar | caterpillar | vip_monthly | `mask_roll` (walk+spin) | `mask_spark` (spark) | `masquerade_confetti` (dots) | `harpsichord` | 2027-10-01 | 8 |
| `vip_2027_11` | Скарабей ар-деко / Art Deco Scarab | scarab | vip_monthly | `deco_comet` (arc+comet) | `deco_jewel` (spark) | `deco_gold` (gold) | `trumpet` | 2027-11-01 | 9 |
| `vip_2027_12` | Муравей-колядовщик / Caroler Ant | ant | vip_monthly | `caroler_hop` (hop) | `bell_hammer` (hammer) | `carol_notes` (note) | `bell` | 2027-12-01 | 10 |
| `vip_2028_01` | Усач-фейерверк / Firework Longhorn | longhorn | vip_monthly | `rocket_fire_arc` (arc+flames) | `firework_spark` (spark) | `firework_stars` (star) | `drum` | 2028-01-01 | 11 |
| `vip_2028_02` | Пчела-камея / Cameo Bee | bee | vip_monthly | `cameo_flash` (teleport) | `cameo_jewel` (spark) | `pearl_bubbles` (bubble) | `celesta` | 2028-02-01 | 12 |

## 5. Localization

56 keys added to `Localizable.xcstrings` (en + ru, `translated`, `extractionState: manual`): 48 `skin.<id>.name`, 4 `skinset.<id>.name`, 4 `cosmetic.statue_*.name`. Merge only (0 lines removed), keys kept sorted, file format unchanged (2-space JSON). Every `name_key` in skins.json resolves to en and ru.

## 6. Validation

- Both files parse as JSON; skins.json written in the generator's format (indent 1, sorted keys).
- Swift decode compatibility: all required `SkinsFile` fields present with correct types, every `fx` value numeric (a non-number would make `SkinsFile.bundled` nil and empty the whole catalog), rarity and species valid, cosmetics unchanged except 4 appended.
- A Python port of the `SkinFX` / `RunStyle` / `SkinTimbre` matching checks every epic, legendary and mythic skin (67): run has a style, bite is not the default, sfx resolves to a timbre, egg run only on Fabergé, epics have no feast; the effective (run, bite, trail, sfx) tuple is unique across all 67; run/bite/trail preset names are unique; inside each set the 5 sfx timbres and the 5 run styles differ; all set members exist and cover the 5 species; each set feast hits a feast branch. Result: 0 errors.
- Scripts: `/tmp/skingen/gen.py`, `validate.py`, `classify.py` (scratch, not in the project).

## 7. Open issues and risks (not fixed: outside the files I was allowed to edit)

1. **Generator drift.** `tools/skins_content.py` writes skins.json; running it again would remove this content. Port sections 4.1-4.2 into it (the rules are in `/tmp/skingen/gen.py`).
2. **Release dates are coarse in the showcase.** `Showcase.releaseDate` = launch + 30 d x `release_month`. I used the first month not earlier than the set start, so shop skins never leak early, but they can come late: spring +2 d, summer +6 d, autumn +14 d, winter +18 d. Better: let `Showcase` read `release_date`.
3. **Pass and exhibition skins can be bought through "Докупить остаток сета".** `Showcase.setRestPrice*` prices missing members by RC rarity price and ignores `sellable`. Doc 10 4.9 allows buying them from the archive after 60 days, not on day 1. Fix: filter unsellable members until `archive_after_days`.
4. **Exhibition rewards are not wired.** `events_schedule` has no exhibition type. The `event_id` points at the `puzzle_2027wNN` of that Monday, but puzzle tiers grant no skin. `LiveEvents` needs a final tier with `.skin(id)`.
5. **The schedule is extrapolated.** RC `events_schedule` ends at `pass_2027_03` (2027-03-15). `pass_2027_04..24` and `puzzle_2027w13/21/37/45` assume the biweekly numbering continues. A different id just leaves an entry unused (lookup is by id). Passes from 2028 are not included because their numbering is unknown.
6. **The look slot of new skins is generic.** `SkinPainter.drawLook` has branches only for the legendary/royal looks. New skins get their palette, a `dots` pattern and the default centre overlay. `myth_leonardo_2027`'s look `codex_sketch` also hits no branch (the branch keys are `leonardo`/`parchment`). Needs `SkinFX.swift`.
7. **The renderer vocabulary is small.** About 10 run styles, 9 bites and 11 trails, so many epics share a visual class. Distinctness comes from the unique tuple, palette colours and timbre. Adding real variants needs `SkinFX.swift` (`RunStyle`, `drawBite`, `drawTrail`), which was out of scope. Idle `nod`/`blink` draw nothing (`drawIdle` has no branch), as before.
8. **Doc conflict.** Doc 10 4.10 plans themed sets every 8 weeks (Night Museum m0, Porcelain m2, Neon m4, Samurai m6, Space m8, Winter Ball m10, Oriental Garden m12; 8 sets/year in doc 09 6). The 4 calendar-season sets take 4 of the 6 album-season slots (spring 03-29, summer 05-24, autumn 09-13, winter 11-08 = Winter Ball). The themed sets would move to 07-19 and 2028-01-03, or the counts in doc 09 6 / 10 4.10 change. The owner should decide and the docs should be updated.
9. Platinum pass skins (`pass_<eventId>`, platinum is off) and `vip_2027_02` remain procedural, look only.
10. Visitor costume ids (`visitors_*`) and profile frames (`profile_<set>`) have no renderer or loc keys, same as `royal`.
