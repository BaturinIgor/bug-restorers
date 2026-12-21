# События аналитики (Firebase) — «Жуки-реставраторы»

Источник: `BugRestorers/GameCore/Analytics.swift` (v1), `AnalyticsV2.swift` (v2) и события по имени
(`Analytics.log(name:params:)` — теплица, слава, лига, рейтинг, угощения). Все события получают **общие параметры**:
`game, app_version, session_number, level_max, coins_balance, gems_balance, vip, lives, is_payer, no_ads`.
Поэтому любое событие можно резать по уровню, балансу, платящим и VIP.

Изменения 11.12.2026 (помечены **NEW**): добавлены события доски с кубиком, раскопок, мастерской (merge), ускорения
в теплице, фрагментов фото; события по имени (теплица, слава, лига, рейтинг и др.) раньше уходили **без** общих
параметров — теперь с ними; у `league_result` появился `move` (promoted / demoted / stayed); экраны `greenhouse`
и `fame` теперь пишут `screen_view`.

## Свойства пользователя

| Свойство | Значения | Когда обновляется |
|---|---|---|
| payer_type | non_payer / minnow / dolphin / whale | запуск, покупка, смена дня |
| level_band | 1-10 … 200+ | запуск, победа, смена дня |
| ads_watched_bucket | 0 / 1-5 / 6-15 / 16+ (в среднем за 7 дней) | запуск, смена дня |
| install_cohort_week | 2026-W49 | запуск |
| ab_group | из Remote Config | запуск |
| notifications | on / off | запуск, смена настройки |
| vip_status | none / trial / week / month / year / grace / expired | запуск, покупка/продление подписки |
| album_progress | 0-25 … 75-100 | новая карточка |
| segment | сегмент игрока для офферов | запуск, смена сегмента |
| coins_bucket, blestki_bucket | корзины баланса | запуск |
| museum_room | первый незавершённый зал | запуск, зал завершён |
| onboarding_last_beat | последний бит онбординга | бит показан |
| wishlist_item | вещь-мечта в витрине | выбор мечты |

## Запуск, техника, онбординг

| Событие | Когда | Ключевые параметры |
|---|---|---|
| app_open_custom | холодный/тёплый старт | cold_start, load_ms |
| remote_config_fetched | загружен RC | status, ms |
| consent_shown / consent_result | GDPR-форма | status |
| att_prompt_shown / att_result | запрос ATT | status |
| notification_permission | системный ответ на пуши | granted |
| notification_preprompt | наш предзапрос пушей | placement, accepted |
| screen_view | открыт экран | screen_name, from_screen |
| settings_changed | смена настройки | setting, value |
| error_shown | ошибка (реклама, покупка, часы) | kind, code |
| perf_throttle | перегрев: включено упрощение графики | on, thermal |
| **save_field_fallback** NEW | поле сейва было в файле, но не прочиталось: взято значение по умолчанию (кусок прогресса сброшен). Шлётся при запуске и при слиянии с iCloud, по одному событию на поле, не больше 10 на сейв | field (путь поля через точку, индексы и числовые ключи = `#`, например `museum.rooms.lobby.chosen`; `_file` = файл не прочитался целиком), reason (type_mismatch / key_missing / value_missing / corrupted / unreadable / other), source (local / cloud), save_schema (версия схемы в файле, 0 = нечитаемый), fields_total (сколько полей сброшено в этом сейве) |
| tutorial_begin / tutorial_step / tutorial_complete | обучение | step, step_name, duration_sec |
| onboarding_beat | бит онбординга | beat, level, t_sec, session_number |
| cliffhanger_shown | «клиффхэнгер» в конце сессии | kind, level, by_time |
| feature_unlocked | открылась функция | feature, level, t_sec |
| session_summary | итог сессии | duration_sec, level_from, level_to, levels_won |
| day2_gift_claim | подарок второго дня | hours_since_install |
| level_10/30/50/100_reached | достигнут уровень | days_since_install |
| story_beat | сюжетная реплика | id |
| mechanic_intro | показ новой механики | mechanic |

## Уровни

| Событие | Когда | Ключевые параметры |
|---|---|---|
| level_start | старт уровня | level, attempt, is_hard, boosters_preselected, source |
| level_move | ход (сэмплирование по RC) | level, move_index, species, cells_eaten |
| level_complete | победа | level, attempt, stars, moves, par, duration_sec, boosters_used, continues_used, coins_earned |
| level_fail | поражение | level, attempt, moves, cells_left |
| level_continue | продолжение (монеты/реклама/гемы) | level, method, cost, k, package |
| rescue_shown / rescue_gem_sheet | окно спасения / лист гемов | cells_left, pct_cleared, near / pack_shown, bought |
| level_quit / level_restart | выход / рестарт | level, moves, reason |
| booster_used / booster_pre | бустер в игре / до старта | booster, level, source |
| hint_used / undo_used | подсказка / отмена | level, move_index, free |
| star_lost_hint_shown, where_lost_tap, replay_for_stars | помощь за 3 звезды | level, stars, par |
| boss_start / boss_win / boss_fail | босс-уровни | level, attempt, boosters, mercy |
| painting_complete | картина отреставрирована | painting_id, hall |
| tryon_start / tryon_end | примерка скина на уровне | skin, won, stars, next_action |
| near_miss_offer_shown / near_miss_offer_bought | оффер «почти прошёл» | level |

## Экономика и покупки

| Событие | Когда | Ключевые параметры |
|---|---|---|
| earn_virtual_currency | получение валюты/ресурса | virtual_currency_name, value, source |
| spend_virtual_currency | трата (item_name = на что) | virtual_currency_name, value, item_name |
| lives_empty / lives_refill | жизни кончились / пополнены | minutes_to_next / method |
| shop_open, shop_more_tap | магазин | source / tab |
| offer_shown / offer_click / offer_close | спецпредложения | offer_id, trigger, price, segment |
| iap_initiated / purchase / iap_failed | покупка в App Store | product_id, value, currency, placement, reason |
| purchase_fail_banner | баннер о неудачной покупке | product, reason |
| restore_purchases | восстановление | count |
| paywall_shown / paywall_close | пейвол VIP | placement, default_plan, purchased, duration_sec |
| subscription_start / _renew / _cancel_detected / _expired, trial_start | подписка | product_id, period, is_trial, renewal_count, reason |
| vip_daily_claim | ежедневный VIP-подарок | gems, skin |
| skin_bought, skin_equipped, cosmetic_bought, card_equip | скины/косметика | skin/item, rarity, currency, price |
| reveal_seen | анимация открытия вещи | item, rarity, skipped |

## Реклама

| Событие | Когда | Ключевые параметры |
|---|---|---|
| ad_request / ad_load_result | загрузка | format, placement, status, ms |
| ad_offer_shown / ad_offer_click | кнопка «за рекламу» | placement |
| ad_show / ad_closed | показ / закрытие | format, placement, watched_full |
| ad_reward_earned | награда | placement, ladder_count |
| ad_impression / ad_revenue_paid | доход с показа | ad_source, ad_format, value, currency |
| ad_ladder_reward, ad_goal_done, ad_chest_open, ad_week_seal | лестница/цели рекламы | step, reward, views_today |
| interstitial_skipped_rule | межстраничная не показана | rule |

## Коллекции, альбом, витрина

| Событие | Когда | Ключевые параметры |
|---|---|---|
| pack_open, pack_odds_view | открыт пак / шансы | pack_type, source |
| card_received | карточка | card_id, set_id, rarity, is_new, source |
| set_complete / album_complete | сет / альбом | set_id, days_since_season_start |
| star_chest_open | сундук за звёзды | chest, stars_spent |
| album_open, card_view, collection_open | просмотры | set_id, card_id, tab |
| joker_used | джокер | type, rarity, set |
| foil_card | фольгированная карточка | card_id, rarity |
| showcase_view | витрина | placement, hero_item |
| wishlist_set / wishlist_reached | мечта выбрана / накоплено | item, price_blestki, eta_days |
| mythic_progress / mythic_awarded | мифическая награда года | unique_cards, target |

## Музей, слава, золотой зал, фото

| Событие | Когда | Ключевые параметры |
|---|---|---|
| museum_task | задание зала (с выбором декора) | room, task, stars, variant, price |
| museum_room_done | зал завершён | room, days_since_install |
| golden_hall_open / golden_hall_task | золотой зал | gold_frames / task, currency, price |
| fame_open | открыта «Слава» | fame_level |
| fame_earn | очки славы | amount, source, fame_level |
| fame_level_up | новый уровень славы | fame_level, points |
| fame_reward_claim | награда уровня славы | fame_level, reward |
| photo_created / photo_completed / photo_shared | фото-реставрация | difficulty, source |
| **photo_fragment** NEW | фрагмент фото пройден | difficulty, source, fragment, fragments, done, moves, is_new, challenge |
| challenge_opened / challenge_completed | вызов от друга | installed_before / beat_sender |
| share_tap / share_complete | шеринг | content, target |

## Теплица

| Событие | Когда | Ключевые параметры |
|---|---|---|
| greenhouse_open (+ screen_view greenhouse NEW) | открыта теплица | ready |
| greenhouse_plot | куплена грядка (цена — spend_virtual_currency) | plots |
| greenhouse_plant | посажено семя (free=0 — куплено за монеты) | plant, tier, free |
| greenhouse_water | полив | plant |
| greenhouse_ad_skip | ускорение за рекламу | plant |
| **greenhouse_speedup** NEW | ускорение за гемы / нектар | plant, method, cost, minutes_left |
| greenhouse_harvest | урожай (page=1 — страница гербария готова) | plant, tier, page, visitor, nectar NEW, petals NEW, pages_done NEW |
| greenhouse_milestone | награда за страницы гербария | pages |
| greenhouse_petals | лепестки обменяны на пак | pack |
| **greenhouse_nectar_life** NEW | нектар обменян на жизнь | cost |
| greenhouse_daily_gift | бесплатное семя дня | plant |

## Ивенты и соревнования

| Событие | Когда | Ключевые параметры |
|---|---|---|
| event_seen / event_join | ивент увиден / вступил | event_id, event_type |
| event_progress | прогресс | event_id, progress, goal |
| event_reward | награда (тир, этаж, экспонат, веха доски, шедевр merge) | event_id, tier, reward |
| event_complete | ивент завершён | event_id, event_type, place |
| race_result | итог гонки | place, levels_done, duration_min |
| **board_roll** NEW | бросок кубика | event_id, roll, multiplier, tile, reward, coins_lost, laps_completed, laps, extra_roll, rolls_left |
| **event_token_pack** NEW | купил броски/кисти/шестерёнки за гемы | event_id, event_type, gems, size, pack_number |
| **dig_tool_used** NEW | раскопки: золотая кисть / мехи / лупа | event_id, tool, floor |
| **dig_floor_complete** NEW | этаж раскопок пройден | event_id, floor, floors, brushes_left |
| **merge_order_delivered** NEW | заказ мастерской сдан | event_id, order_index, items, coins, points |
| pass_tier_claim / pass_tier_skip | пропуск (сезон/месяц/год) | pass_type, pass_id, tier, track, gems |
| daily_reward_claim, daily_task_complete, daily_puzzle_complete | ежедневки | day, streak, task_id, stars |
| wheel_spin, surprise_chest_open | колесо / сундук-сюрприз | kind, sector, big |
| league_join | вступил в лигу недели | tier, ref |
| league_skip | неделя без звёзд | tier |
| league_result | итог недели лиги | tier, new_tier, place, stars, move NEW (promoted/demoted/stayed) |
| league_result_view / league_claim | окно итога / награда | place, moved, reward |
| lb_view, lb_weekly_reward, gc_leaderboard_open | рейтинги | board, scope, rank |
| achievement_unlocked | достижение | achievement_id |
| support_open, review_prompt | поддержка / запрос оценки | topic, reason |

Объявлены, но не отправляются: `pass_step` (устарело, заменено `pass_tier_claim`).

## Как отвечать на вопросы

1. **Где игроки застревают и уходят?** `level_fail` / `level_complete` по `level` (доля побед, `attempt`), затем
   последний `level_start` у тех, кто не вернулся (воронка по `level_max`), плюс `level_quit.reason`.
2. **Окупается ли множитель кубика x2…x10 и не ломает ли он экономику доски?** `board_roll` по `multiplier`:
   средний `reward`, `coins_lost`, `laps_completed`; рядом `event_token_pack` (покупают ли броски после больших
   множителей) и `spend_virtual_currency` с `item_name=board_rolls`.
3. **Какой ивент (доска / раскопки / мастерская) лучше держит и монетизирует?** `event_join` → `event_progress` →
   `event_complete` по `event_type`; гемы на токены — `event_token_pack.gems`; глубина — `dig_floor_complete.floor`,
   `merge_order_delivered.order_index`, `board_roll.laps`.
4. **Не слишком ли долго растут растения в теплице?** `greenhouse_speedup` (`method`, `minutes_left`) и
   `greenhouse_ad_skip` против `greenhouse_plant`: если ускоряют больше половины посадок — сокращать время роста.
   Темп гербария — `greenhouse_harvest.pages_done` по дням с установки.
5. **Работает ли недельная лига как мотиватор?** `league_result.move` и `place` → вернулся ли игрок через неделю
   (`league_join` следующей недели), доля `league_skip`. Если после `demoted` уходят чаще — смягчить понижение.
6. **Какие награды «Славы» и задания зала мотивируют?** `fame_level_up` по дням, `fame_reward_claim`, `museum_task`
   (`stars`, `variant` — какой декор выбирают), `museum_room_done.days_since_install`.
7. **Где ставить рекламу и сколько показов на игрока?** `ad_offer_shown` → `ad_offer_click` → `ad_reward_earned`
   по `placement`, доход `ad_revenue_paid.value`, свойство `ads_watched_bucket` для сегментации.
8. **Какой оффер / тариф VIP продаётся?** `offer_shown` → `offer_click` → `purchase` по `offer_id` и `segment`;
   `paywall_shown` → `subscription_start` по `placement` и `default_plan`; отток — `subscription_expired.reason`.
9. **Не ломает ли новая версия сейвы игроков?** `save_field_fallback` по `app_version` и `field`: в норме событий
   нет совсем. Любое поле с десятками игроков после релиза — поломка формата сейва: чинить декодер, оригинал файла
   лежит на устройстве рядом с сейвом (`save.fallback.json`, при `field=_file` — `save.corrupt.json`).
