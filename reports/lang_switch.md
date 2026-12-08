# BugRestorers: 20-language switch

No Swift compiler was available. I checked the code by hand and grepped every new or changed symbol.

## What changed
| File | Change |
|---|---|
| `GameCore/Album.swift` | New `AppLanguage` enum: `system` plus the 20 xcstrings codes. Swift names that differ from the code: `ptBR`="pt-BR", `zhHans`, `zhHant`, `indonesian`="id" (a case named `id` would clash with `Identifiable.id`). It has `nativeName`, `isRightToLeft`, `supported`, `match(_:)` and `bestSystemMatch()`. In `match`, zh with Hant or TW/HK/MO gives zh-Hant and other zh gives zh-Hans; any `pt-*` gives pt-BR; legacy `in` gives id. When nothing matches, the result is en. `CoreLocale` was rewritten with `language`, `languageCode` (now any of the 20), `locale`, `isRightToLeft`, `lprojBundle(for:)` (cached, locked), `bundle`, `lookup(key)` (chosen .lproj → en.lproj → main) and `content(key:en:ru:)`. `isRussian` still works but is now `@available(deprecated)`. `CardDef.name/fact`, `CardSetDef.name` and `Album.seasonName` now go through `content()`. |
| `UI/Bridges.swift` | `Loc`/`L`/`LF` delegate to `CoreLocale.lookup`/`locale`. `Painting.localizedTitle/Author/Fact` go through `content()`. New RTL helpers `directionalOffset(x:y:)` and `directionalRotation(degrees:)`. Back button changed from `chevron.left` to `chevron.backward`. |
| `GameCore/SkinsV2.swift` | `CoreLocale.text(_:fallback:)` now uses `lookup`, so it also falls back to en. |
| `UI/Juice.swift` | `LP` plural forms: ru/uk use Slavic rules, pl uses Polish rules, every other language uses one/many. |
| `GameCore/AppBootstrap.swift` | `setLanguage` sanitises unknown codes to "system" and sets `CoreLocale.languageOverride` *before* the save, so views that re-render read the new value. |
| `GameCore/PlayerState.swift` | Doc comment only. The stored value is still a String, so existing saves stay compatible. |
| `UI/SettingsView.swift` | Language picker is now a scrollable list, 240 pt tall: System plus 20 native names, with a checkmark and the `.isSelected` trait on the chosen one. |
| `App/RootView.swift` | Root sets `.environment(\.layoutDirection, ar ? .rightToLeft : .leftToRight)` and `.environment(\.locale, …)` from `CoreLocale.language`. It reads `store.state.settings.language` so it updates when the setting changes. |
| RTL fixes (from `l10n/ar_rtl_notes.md`) | Badge offsets now use `directionalOffset`: HomeView tab badge, side-button badge, current-level ant (offset and rotation), SquadBar charge counter and bonus star, Shop passes dot, gem-card "+N%" and first-purchase badges. Arrows: `chevron.right` → `chevron.forward` (Shop ×2, Settings, Today ×2), `arrow.right` → `arrow.forward` (Win, PackOpen). The undo booster was already `arrow.uturn.backward`. `BoardView` is pinned with `.leftToRight`. |
| `README.md` §7 | Covers all 20 languages under Project → Info → Localizations (exact codes pt-BR/zh-Hans/zh-Hant), how System matching works, RTL testing, and the optional content keys. |

## Content text rule
The order is:
1. The xcstrings key in the chosen language.
2. The `ru` field, only when the language is Russian.
3. The xcstrings key in en.
4. The `en` field.

Keys looked up: `card.<id>.name|fact`, `cardset.<id>.name`, `season.<season>.name`, `painting.<id>.title|author|fact`. None of these exist yet, so cards and paintings show in English for the 18 languages other than en and ru. Skins, cosmetics, museum rooms/tasks and golden tasks already used `name_key`/`title_key` and are now translated in all 20.

## Remaining (not done, flagged)
- The deprecated `isRussian` still has 11 uses: a hard-coded ru/en string in each spot, so other languages see English. Each use now shows a deprecation warning:
  - `LiveEvents.swift` (event titles, "You")
  - `LiveEventsV2.swift` ("You")
  - `NotificationsService.swift` (all local notification texts)
  - `Skins.swift` (vip/pass/legend skin names)
  - `GoldenHall.swift` (fallback title)
  - `UIKitBits/Components.swift` (d/h/m time units, gems/club a11y labels, "Full")
  
  The fix is to move them into xcstrings keys.
- `fullScreenCover`/`sheet` in ShopView and PhotoViews: check that RTL carries into them on device. If not, add the same `.environment(\.layoutDirection, …)` to the presented view.
- Arabic plurals use only one/many. The catalog has no Arabic two/few forms.
- Product Display Names in App Store Connect are still en/ru only (README §9).
