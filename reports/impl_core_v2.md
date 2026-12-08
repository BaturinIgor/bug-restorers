# impl_core_v2: agent A audit + fixes (docs 09/10, doc 10 §5.3)

Status: done (audit, content keys, small fixes). Previous agent A finished almost everything; no truncated code found.

## 1. Audit of doc 10 §5.3 (agent A)

Truncation scan: brace/paren balance and stub scan over GameCore/, Game/, Tests/, UI/, App/. No truncated or half-written files. The imbalances the script flagged were false positives (`//` inside URL strings). No `fatalError`/TODO stubs.

| Area | Status | Notes |
|---|---|---|
| RC in 3 places | done | plist / tools/remote_config_defaults.json / RCKey+RCFallbacks: 136 keys each, same set, same values after JSON normalisation. All doc 10 §5.6 values match. |
| PlayerState migration | done | PlayerStateV2.swift; test `testV1SaveDecodesWithV2Defaults`. |
| Economy (level reward, combo cap, start, level_chest, continues, first rescue free, 5 boosters, cap 9, Net streak, blestki, lives refill) | done | Economy/LevelFlowV2/Gems/Boosters/Blestki/Lives. |
| Museum (stars, rooms, wings +50, variants/prices, frames, featured, visitors, cash, room reward) | done | museum_decor.json content lives in museum.json instead of a separate file (15 rooms, 3 premium tasks each). |
| Golden Hall, Showcase, try-on, dream, set bonus | done | `setBonus` in SkinsV2; dream notification in NotificationsService. |
| skins.json | done | 29 skins, 11 cosmetics, 1 set (royal). Seasonal sets are not in the file yet (calendar content, later). |
| VIP epic of the month / pass epic at step 30 | partial | Procedural `vip_*` / `pass_*_epic` ids default to rarity epic, but slots are look-only (no run/bite/sfx presets). |
| Year album mythic, jokers | done | PassesV2 / Jokers. |
| Onboarding, FeatureGate, tutorial race, Parcel, ATT, offers quiet | done | Parcel is in OnboardingDirector.swift, not a separate Parcel.swift. |
| Notifications `notifications_ask` | partial, fixed now | See §3. |
| Ads (caps, ladder, chest, seals, inter rules + skip reasons, x2, life; second pack removed) | done | |
| Store SKUs, segments, offers, spend_virtual_currency | done | Product/offer strings were missing (fixed, §2). |
| Bosses | done | levels_bugs.json: 500 levels, 26 `isBoss` (30,45,75,...,500), matches tools/boss_levels.json; mercy; rewards. Retune: boss_levels.json p1 for 30 = 0.98 (still easy), 375 = 0.0. Needs a design check, not changed. |
| Booster rules in level, rescue package | done | Game/BoostersV2, Rules, GameSession. |
| Photo (pixelize port, FNV seed, payload, name filter 6 languages) | done | Game/Photo.swift. |
| Sound timbres / boss / golden themes / drumroll | done | SoundEngine. |
| Analytics events, user props, tutorial_step, session_summary | done | Analytics/AnalyticsV2. |
| Content strings | done (with §2 additions) | |
| Tests | done | V2Tests.swift (32 tests) + OnboardingShowcaseTests.swift instead of separate Museum/Showcase test files. Not run (no Swift toolchain). |
| sim_economy blestki | done | tools/sim_economy.py part 3. |

## 2. Content string keys (impl_ui_v2_requests §1, §4)
- Already present before this pass: all `museum.room.<id>`, `museum.task.*`, `golden.task.*`, `skin.<id>.name`, `cosmetic.<id>.name`, `skinset.royal.name` (en+ru). Keys follow museum.json/skins.json `name_key`/`title_key`. Rooms use `museum.room.<id>` (no `.title` suffix); wing rooms use `museum.room.wing`.
- Helpers already exist and UI already uses them: `Museum.roomTitle(_:)`, `Museum.taskTitle(_:)`, `GoldenHall.taskTitle(_:)` (MuseumView, OnboardingScenes, GoldenHallView). Now listed in GameCore/API.md.
- Check: all 490 literal `L/LF` keys in UI/App exist; all keys have en+ru.
- Added 18 missing keys (en+ru) used dynamically by ShopView/OfferPopup: `product.{offer_boss_s,offer_boss_m,offer_boss_l,joker_bundle,photo_pack,collector_monthly}` + `.desc`, and `offer.{boss_fail,set_last_card,lives_out,pass_mid,lapsed_return,collector_monthly}`.

## 3. Small fixes made
- NotificationsService: the v1 "after level 5" rule is replaced. `shouldAskPermission` now uses `notifications_ask.fallback_level` (legacy; no UI caller). The window `[9, 21)` and `max_per_day` now come from RC `notifications_ask` (the old night cut-off was 22:00). The window now applies to every notification: race start and season end could fire at night before. Added a `parcel_ready` notification for the day-2 parcel (doc 10 2.5 Z).
- GameCore/API.md: added the title helpers. Fixed the `isHardLevel(_:difficulty:)` and `endTryOn(..., placement:)` signatures. Jokers are noted as an `Economy` extension (requests §3).

## 4. Remaining (not done here; bigger or need a decision)
- VIP/pass epic skins: give the procedural `vip_*`/`pass_*_epic` skins run/bite/sfx slot presets (needs preset ids agreed with UI).
- Boss retune check: level 30 p1 0.98, 375 p1 0.0 in tools/boss_levels.json. Re-run `gen_levels.py --tune --boss` / sim_players to confirm.
- Seasonal sets and months 5-12 legendaries in skins.json (calendar 4.10).
- requests §2: a separate `logPhotoShared` from share completion (needs a UIActivityViewController bridge in UI).
- requests §3: deprecate static `DailySystems.rewardCycle` once the legacy DailyRewardView moves to the instance.
- requests §4: PopupQueue hook for a challenge link arriving mid-level.
- Swift not compiled; Tests/ not run.
