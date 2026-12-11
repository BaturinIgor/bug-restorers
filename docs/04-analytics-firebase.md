# Аналитика: Firebase. Подключение и полный план событий

Версия 1.1 · 8 декабря 2026 (кристаллы, VIP-подписка, пропуски). В коде все события идут через один класс `Analytics` (`GameCore/Analytics.swift`), поэтому имена ниже и в коде совпадают.

## 1. Подключение Firebase (пошагово)

1. Зайди на https://console.firebase.google.com → **Add project** → имя `bug-restorers`. Google Analytics: **Enable**, аккаунт Analytics: создать новый, регион: твоя страна (не Россия, см. риск в общих требованиях), галочки согласия.
2. В проекте: **Add app → iOS**. Apple bundle ID: `com.<твоёимя>.bugrestorers` (должен совпадать с Xcode и App Store Connect). App nickname: `Bug Restorers iOS`. App Store ID: пока пусто (добавишь после создания приложения в App Store Connect).
3. Скачай `GoogleService-Info.plist` и перетащи в Xcode в таргет игры (галочка **Copy items if needed**, таргет отмечен). Файл не коммить в публичный репозиторий.
4. Xcode → **File → Add Package Dependencies…** → `https://github.com/firebase/firebase-ios-sdk` → версия «Up to Next Major» от последней. Отметь продукты: `FirebaseAnalytics`, `FirebaseCrashlytics`, `FirebaseRemoteConfig`, `FirebaseABTesting` (для A/B). Добавь в таргет игры.
5. Там же пакет AdMob: `https://github.com/googleads/swift-package-manager-google-mobile-ads` → продукт `GoogleMobileAds`. И UMP: `https://github.com/googleads/swift-package-manager-google-user-messaging-platform` → `GoogleUserMessagingPlatform`.
6. Код уже вызывает `FirebaseApp.configure()` в `AppDelegate` (файл `GameCore/AppBootstrap.swift`). Ничего добавлять не нужно.
7. **Crashlytics:** таргет → Build Phases → **+ New Run Script Phase**, вставь:
   `"${BUILD_DIR%/Build/*}/SourcePackages/checkouts/firebase-ios-sdk/Crashlytics/run"`
   Input Files: `${DWARF_DSYM_FOLDER_PATH}/${DWARF_DSYM_FILE_NAME}/Contents/Resources/DWARF/${TARGET_NAME}` и `$(SRCROOT)/$(BUILT_PRODUCTS_DIR)/$(INFOPLIST_PATH)`. Build Settings → **Debug Information Format** = `DWARF with dSYM File` для Release.
8. **Отладка событий:** Product → Scheme → Edit Scheme → Run → Arguments → добавь `-FIRDebugEnabled`. В консоли Firebase → **Analytics → DebugView** события появятся через ~10 секунд. Для выключения: `-FIRDebugDisabled`.
9. **Remote Config:** консоль → Remote Config → **Create configuration** → добавь параметры из раздела 4 (или импортируй файл `remote_config_defaults.json` из папки кода: меню ⋮ → Publish from file). Нажми **Publish changes**.
10. **Пользовательские параметры (custom definitions):** Analytics → Custom definitions → **Create custom dimension** для каждого параметра, который хочешь видеть в отчётах: `level` (event scope, Number → это metric), `species`, `result`, `placement`, `event_id`, `card_rarity`, `screen_name`. Без регистрации параметр пишется, но в стандартных отчётах не виден (виден в BigQuery и Explorations после регистрации). Лимит: 50 event-scoped dimensions, 50 metrics, 25 user properties.
11. **User properties:** Custom definitions → User scope: `payer_type`, `level_band`, `ads_watched_bucket`, `album_progress`, `install_cohort_week`, `ab_group`, `vip_status`. Event-scoped для монетизации: `period`, `pass_type`, `track`, `placement`, `reason`.
12. **Ключевые события (conversions):** Analytics → Admin → Events → отметь как key event: `level_complete` (с `level`=10 через аудиторию), `tutorial_complete`, `purchase`, `ad_reward_earned`, `level_10_reached`, `level_30_reached`. Они нужны для Google Ads (раздел 5 документа по рекламе).
13. **BigQuery export (бесплатно до 10 ГБ/1 ТБ запросов в месяц):** Project settings → Integrations → BigQuery → Link. Ежедневный экспорт. Нужен, чтобы строить воронки по уровням (раздел 6).
14. **Аудитории:** Analytics → Audiences: «Плательщики», «Смотрят ≥ 10 видео в день», «Застряли на уровне > 1 дня», «Ушедшие (нет сессии 3 дня)». Используются в Remote Config для персональных офферов и в Google Ads.
15. **Привязка к AdMob и Google Ads:** Project settings → Integrations → AdMob → Link; Google Ads → Link (раздел в документе по рекламе).

## 2. Общие правила событий
- Имена: `snake_case`, ≤ 40 символов, без префикса `firebase_`/`google_`. Параметры: ≤ 25 на событие, строковые значения ≤ 100 символов.
- Каждое событие автоматически получает общие параметры (добавляет класс `Analytics`): `game` (`bugs`), `app_version`, `session_number`, `level_max` (максимальный открытый уровень), `coins_balance`, `gems_balance`, `lives`, `is_payer` (0/1), `no_ads` (0/1), `vip` (0/1, клуб активен).
- Деньги: `value` + `currency` (ISO), чтобы Firebase считал выручку.
- Время в секундах (`duration_sec`), целые.

## 3. Полный список событий

### 3.1 Жизненный цикл и техника
| Событие | Когда | Параметры |
|---|---|---|
| `app_open_custom` | Каждый запуск / возврат из фона > 30 с | `cold_start` (0/1), `load_ms` |
| `remote_config_fetched` | Ответ RC | `status` (success/timeout/fail), `ms` |
| `consent_shown` / `consent_result` | Форма UMP | `status` (obtained/not_required/denied) |
| `att_prompt_shown` / `att_result` | Запрос ATT | `status` (authorized/denied/restricted) |
| `notification_permission` | Ответ на системный запрос | `granted` (0/1) |
| `screen_view` | Каждый экран (стандартное, вызываем вручную) | `screen_name`, `screen_class`, `from_screen` |
| `settings_changed` | Изменение настройки | `setting`, `value` |
| `error_shown` | Ошибка покупки/рекламы/сети показана игроку | `kind`, `code` |

### 3.2 Онбординг
| Событие | Параметры |
|---|---|
| `tutorial_begin` (стандартное) | |
| `tutorial_step` | `step` (1..N), `step_name`, `duration_sec` |
| `tutorial_complete` (стандартное) | `duration_sec` |
| `level_10_reached`, `level_30_reached`, `level_50_reached`, `level_100_reached` | `days_since_install` |

### 3.3 Уровни (главное для баланса)
| Событие | Когда | Параметры |
|---|---|---|
| `level_start` (стандартное) | Нажата «Играть» | `level`, `attempt` (номер попытки этого уровня), `is_hard` (0/1/2), `boosters_preselected` (строка через запятую), `source` (map/daily/event) |
| `level_move` | Каждый ход (**сэмплируется**: только для 10% игроков, RC `analytics_move_sampling`) | `level`, `move_index`, `species`/`action`, `cells_eaten`, `result` (ok/wasted) |
| `booster_used` | Использован бустер | `level`, `booster`, `move_index`, `source` (owned/bought) |
| `level_complete` | Победа | `level`, `attempt`, `stars`, `moves`, `par`, `duration_sec`, `charges_left`, `boosters_used`, `continues_used`, `coins_earned` |
| `level_fail` | Проигрыш (кончились ходы/заряды) | `level`, `attempt`, `moves`, `cells_left`, `duration_sec` |
| `level_continue` | Взяли «ещё попытку» | `level`, `method` (coins/ad), `cost` |
| `level_quit` | Вышли с поля | `level`, `moves`, `duration_sec`, `reason` (pause_exit/app_background) |
| `level_restart` | Кнопка «Заново» | `level`, `moves` |
| `hint_used` | Подсказка | `level`, `move_index` |
| `undo_used` | Отмена | `level`, `move_index`, `free` (0/1) |
| `star_lost_hint_shown` | Ход сделал 3★ недостижимыми, показан тост «Звезда ускользает» (не больше 3 за попытку) | `level`, `move_index`, `par` |
| `where_lost_tap` | На экране победы с < 3★ нажата «Где я потерял ход?» | `level`, `stars`, `moves`, `par`, `found` (0/1), `lost_move` (номер хода с 1; 0, если не найден) |
| `replay_for_stars` | Нажата «Переиграть на 3★» (попытка без траты жизни, `level_start.source` = `replay_3stars`) | `level`, `stars` |
| `painting_complete` (Жуки) | Все 4 фрагмента | `painting_id`, `hall` |
| `share_tap` | Нажата «Поделиться» | `content` (painting/daily/album), `item_id` |
| `share_complete` | Системный лист вернул успех | `content`, `target` (activityType) |

### 3.4 Экономика
| Событие | Параметры |
|---|---|
| `earn_virtual_currency` (стандартное) | `virtual_currency_name` (coins/**gems**/lives/booster_x/stars/event_tokens/unlimited_lives_min/skin_vip/skin_pass/skin_legend/skin_shop), `value`, `source` (level/chest/ad/iap/event/daily/album/start/crumbs/**vip/achievement/pass/exchange**/other) |
| `spend_virtual_currency` (стандартное) | `virtual_currency_name` (coins/**gems**/…), `value`, `item_name` (continue/booster_x/lives/gold_<pack>/skin/star_chest_skip/pass_skip/offer_<id>/star_chest_x) |
| `lives_empty` | `level`, `minutes_to_next` |
| `lives_refill` | `method` (timer/ad/coins/iap/gems) |

Кристаллы (твёрдая валюта, `01`, раздел 13) отдельных событий не имеют: только стандартные `earn_virtual_currency` / `spend_virtual_currency` с `virtual_currency_name` = `gems`. Так их видно в стандартном отчёте GA4 «Virtual currency». `level_continue.method` получает значение `gems`, `booster_used.source` значение `bought_gems`.

### 3.5 Монетизация: покупки
| Событие | Параметры |
|---|---|
| `shop_open` | `source` (topbar/offer/lives_empty/fail/pass) |
| `offer_shown` | `offer_id`, `trigger`, `price` |
| `offer_click` / `offer_close` | `offer_id` |
| `iap_initiated` | `product_id`, `price`, `currency`, `placement` |
| `purchase` (стандартное, **вызываем сами**, т.к. StoreKit 2) | `transaction_id`, `value`, `currency`, `items` = [`item_id`=product_id] , `placement` |
| `iap_failed` | `product_id`, `reason` (cancelled/pending/failed/unverified) |
| `restore_purchases` | `count` (включая активную подписку) |
| `shop_more_tap` | `tab` (gems/coins/packs/vip/passes): нажата «Ещё» во вкладке магазина, где больше 8 товаров |

Покупки подписок тоже логируют `iap_initiated` и `purchase` (на каждый оплаченный период один раз по `transaction_id`; бесплатный триал не логируется как `purchase`).

### 3.5.1 Подписка VIP и пейволл
| Событие | Когда | Параметры |
|---|---|---|
| `paywall_shown` | Открыт пейволл VIP (экран или вкладка магазина) | `placement` (shop_tab/shop_topbar/home_banner/auto/…), `default_plan`, `trial_eligible` (0/1) |
| `paywall_close` | Пейволл закрыт | `placement`, `purchased` (0/1), `duration_sec` |
| `subscription_start` | Новая подписка или возобновление после истечения | `product_id`, `period` (week/month/year), `is_trial` (0/1), `resubscribe` (0/1), `value` (0 для триала), `currency`, `placement` |
| `trial_start` | Старт бесплатного пробного периода | `product_id`, `trial_days` |
| `subscription_renew` | Новый оплаченный период той же подписки (в т.ч. конверсия триала и смена плана) | `product_id`, `period`, `renewal_count`, `from_trial` (0/1, конверсия триала), `plan_change` (0/1), `value`, `currency` |
| `subscription_cancel_detected` | Игрок выключил автопродление (видно по `RenewalInfo.willAutoRenew`), клуб ещё активен | `product_id`, `days_left` |
| `subscription_expired` | Клуб перестал действовать | `product_id`, `reason` (cancelled/billing/billing_retry/revoked) |
| `vip_daily_claim` | Забран ежедневный подарок клуба | `gems`, `skin` (id наряда месяца или none) |

События считаются на устройстве при обновлении статуса (запуск, возврат в игру, `Transaction.updates`), поэтому продление, случившееся пока игра закрыта, логируется при следующем запуске. Ключевые события (key events): `subscription_start`, `trial_start`, `subscription_renew` с `from_trial` = 1.

Воронка пейволла: `paywall_shown` → `iap_initiated` (product_id = vip_*) → `subscription_start` → `subscription_renew` (from_trial = 1) → `subscription_renew` (renewal_count ≥ 2). Отток: доля `subscription_cancel_detected` в первые 3 дня после `trial_start`.

### 3.6 Монетизация: реклама
| Событие | Параметры |
|---|---|
| `ad_request` | `format` (rewarded/interstitial), `placement` |
| `ad_load_result` | `format`, `placement`, `status` (loaded/failed), `ms`, `error_code` |
| `ad_offer_shown` | Кнопка «за видео» показана. `placement` |
| `ad_offer_click` | `placement` |
| `ad_show` | `format`, `placement` |
| `ad_reward_earned` | `placement`, `ladder_count` (сколько видео сегодня) |
| `ad_closed` | `format`, `placement`, `watched_full` (0/1) |
| `ad_impression` (стандартное) | **Не логируем вручную по умолчанию.** После привязки AdMob ↔ Firebase (п. 15 раздела 1) AdMob сам отправляет `ad_impression` с доходом; ручной лог задвоил бы выручку и сломал ROAS в Google Ads. Ручной `ad_impression` из `paidEventHandler` включается только флагом RC `analytics_manual_ad_impression` = `true` (по умолчанию `false`; включать, только если AdMob не привязан к Firebase). Параметры при включении: `ad_platform`=admob, `ad_source`, `ad_format`, `ad_unit_name`, `value` (в валюте; на iOS `AdValue.value` уже в валюте, деление на 1 000 000 нужно только для micros на Android), `currency`. **Нужно для ROAS в Google Ads** |
| `ad_revenue_paid` | Каждый `paidEventHandler` AdMob, всегда (своё событие, не стандартное, GA4 не считает его выручкой): `ad_platform`=admob, `ad_source`, `ad_format`, `ad_unit_name`, `value`, `currency`, `precision` (precise/estimated/publisher_provided/unknown). Для своих расчётов в BigQuery. Проверка в DebugView: на один показ ровно один `ad_impression` (от AdMob) и один `ad_revenue_paid` |
| `ad_ladder_reward` | `step` (1/3/5/10/25), `reward` |
| `interstitial_skipped_rule` | `rule` (min_level/cooldown/no_ads/vip/after_fail/session_start/recent_purchase/not_ready) — видим, сколько показов теряем из-за правил |

### 3.7 Мета: карточки, альбом, коллекция
| Событие | Параметры |
|---|---|
| `pack_open` | `pack_type` (common/rare/gold), `source` |
| `card_received` | `card_id`, `set_id`, `rarity`, `is_new` (0/1), `source` |
| `set_complete` | `set_id`, `days_since_season_start` |
| `album_complete` | `season_id`, `days_since_season_start` |
| `star_chest_open` | `chest` (small/big), `stars_spent` |
| `card_equip` | `card_id`, `species` |
| `album_open` / `card_view` | `set_id` / `card_id` |
| `collection_open` | `tab` |
| `pack_odds_view` | `pack_type` |

### 3.8 Ивенты и соревнования
| Событие | Параметры |
|---|---|
| `event_seen` | `event_id`, `event_type` |
| `event_join` | `event_id`, `event_type` |
| `event_progress` | `event_id`, `progress`, `goal` |
| `event_reward` | `event_id`, `tier`, `reward` |
| `event_complete` | `event_id`, `event_type`, `place` (для гонок) |
| `race_result` | `event_id`, `place`, `levels_done`, `duration_min` |
| `pass_tier_claim` | `pass_type` (season/monthly/year_album), `pass_id` (id ивента / `monthly_<цикл>` / `year_album_<год>`), `tier` (ступень / день / число сетов), `track` (free/gold/platinum/premium/legendary/auto). Заменяет `pass_step` (больше не логируется) |
| `pass_tier_skip` | `pass_id`, `tier` (новая ступень), `gems` (цена) |
| `daily_reward_claim` | `day` (1..7), `streak` |
| `daily_task_complete` | `task_id` |
| `daily_puzzle_complete` | `date`, `moves`, `par`, `stars` |
| `gc_leaderboard_open` | |
| `achievement_unlocked` | `achievement_id` |

### 3.9 User properties (обновлять при изменении)
| Свойство | Значения |
|---|---|
| `payer_type` | non_payer / minnow (< $5) / dolphin ($5–50) / whale (> $50) |
| `level_band` | 1-10, 11-30, 31-60, 61-100, 101-200, 200+ |
| `ads_watched_bucket` | 0, 1-5, 6-15, 16+ (среднее в день за 7 дней) |
| `album_progress` | 0-25, 25-50, 50-75, 75-100 (%) |
| `install_cohort_week` | `2027-W05` |
| `ab_group` | строка из RC `ab_group_label` |
| `notifications` | on / off |
| `vip_status` | none / trial / week / month / year / grace / expired |
| `segment` | nonpayer / minnow / dolphin / whale / lapsed (RC `segments`) |
| `coins_bucket` | 0-500, 500-2000, 2000-5000, 5000+ |
| `museum_room` | id первого неотремонтированного зала, `all_done` |
| `onboarding_last_beat` | id последнего бита первой сессии, `none` |
| `wishlist_item` | id «Мечты», `none` |
| `blestki_bucket` | 0-100, 100-500, 500-1500, 1500+ |

### 3.10 События v2 (документы `09` §8 и `10` §3.5)

Код: `GameCore/AnalyticsV2.swift` (`Analytics.log(_: AnalyticsEventV2)`), к каждому событию добавляются общие параметры §2.

| Событие | Параметры | Когда |
|---|---|---|
| `rescue_shown` | `level`, `cells_left`, `pct_cleared`, `k`, `near` | Экран «Спасти попытку» (вместо `level_fail`, `09` §1.1); `near` = «почти» |
| `level_continue` | `level`, `method`, `cost`, `k`, `package` | Продолжение куплено/взято; `method` = gift / ad / coins / gems / ladybug, `package` = номер пакета |
| `rescue_gem_sheet` | `pack_shown`, `bought` | Нижний лист «Кристаллы» на экране спасения |
| `boss_start` | `level`, `attempt`, `boosters`, `mercy` | Старт уровня-босса (`09` §3); `mercy` = милосердие +1 заряд |
| `boss_win` | `level`, `attempt`, `boosters`, `mercy` | Победа на боссе |
| `boss_fail` | `level`, `attempt`, `boosters`, `mercy` | Поражение на боссе |
| `booster_pre` | `booster`, `level`, `source` | Бустер взят перед уровнем; `source` = stock / coins / gems / gift |
| `museum_task` | `room`, `task`, `stars`, `variant`, `price` | Задание музея выполнено; `variant` = free1 / free2 / luxury / premium |
| `museum_room_done` | `room`, `days_since_install` | Зал музея отремонтирован |
| `photo_created` | `difficulty`, `source` | Создано фото-уровень |
| `photo_completed` | `difficulty`, `source` | Фото собрано целиком |
| `photo_shared` | `difficulty`, `source` | Ссылка-вызов отправлена (только при завершённом шаринге, не по тапу) |
| `challenge_opened` | `installed_before` | Открыта ссылка-вызов |
| `challenge_completed` | `beat_sender` | Вызов пройден; `beat_sender` = меньше ходов, чем у друга |
| `joker_used` | `type`, `rarity`, `set`, `days_left_season` | Джокер применён (`09` §1.4) |
| `skin_equipped` | `skin`, `rarity` | Наряд надет |
| `skin_bought` | `skin`, `rarity`, `currency` | Наряд куплен; `currency` = gems / blestki / coins |
| `ad_goal_done` | `views_today` | «Ежедневная цель» по рекламе выполнена |
| `ad_chest_open` | `views_today` | «Копилка мецената» открыта |
| `ad_week_seal` | `views_today` | Печать недели получена |
| `offer_shown` | `offer_id`, `trigger`, `price`, `segment` | Оффер показан (v2: + `segment`) |
| `onboarding_beat` | `beat`, `level`, `t_sec`, `session_number` | Бит первой сессии показан (`10` §1.1) |
| `feature_unlocked` | `feature`, `level`, `t_sec` | Открылась функция по `ui_reveal_levels` |
| `session_summary` | `session_number`, `duration_sec`, `level_from`, `level_to`, `levels_won`, `beats_seen` | Сессия закончилась (фон > 30 с; после падения — досылка при следующем запуске) |
| `cliffhanger_shown` | `kind`, `level`, `t_sec`, `by_time` | Клиффхэнгер показан; `by_time` = по страховке времени (`10` §2.6) |
| `notification_preprompt` | `placement`, `accepted` | Экран-пояснение уведомлений |
| `day2_gift_claim` | `hours_since_install` | Посылка 2-го дня забрана |
| `tryon_start` | `skin`, `level`, `placement` | Примерка наряда началась |
| `tryon_end` | `skin`, `level`, `placement`, `won`, `stars`, `next_action` | Примерка закончилась; `next_action` = buy / dream / close |
| `showcase_view` | `placement`, `hero_item` | Открыта «Витрина легенд» |
| `wishlist_set` | `item`, `price_blestki`, `eta_days` | Предмет сделан «Мечтой» |
| `wishlist_reached` | `item`, `price_blestki`, `days_since_set` | «Мечта сбылась» (хватает блёсток) |
| `cosmetic_bought` | `item`, `kind`, `rarity`, `currency`, `price` | Куплена рама / постамент / декор / остаток сета |
| `reveal_seen` | `item`, `rarity`, `skipped`, `duration_ms` | Сцена вручения (`SkinRevealView`) показана |
| `golden_hall_open` | `days_since_install`, `gold_frames` | Золотой зал открылся |
| `golden_hall_task` | `task`, `currency`, `price` | Задание Золотого зала выполнено |
| `mythic_progress` | `unique_cards`, `target`, `seasons` | Прогресс к мифическому наряду в конце сезона |
| `mythic_awarded` | `unique_cards`, `target`, `seasons` | Мифический наряд вручён |

Изменения существующих событий: `tutorial_complete` — по вводному заданию музея (`10` изм. 21); `tutorial_step` 1–8 (старт 1-го, победы 1–3, первая «Обжора», победа 4, сцена картины, картина повешена); `virtual_currency_name` получает значения `blestki` и `museum_stars` (изм. 23); `level_fail` на кампании заменён `rescue_shown`.

## 4. Remote Config: список параметров
Все ключи и значения по умолчанию лежат в коде в `RemoteConfigDefaults.plist`. Основные:
`economy_start`, `reward_level_coins_base`, `reward_level_coins_per_star`, `lives_max`, `lives_regen_min`, `continue_cost_coins` (600 с версии 1.3 `02`), `ads_inter_min_level`, `ads_inter_cooldown_sec`, `ads_daily_cap`, `ad_ladder` (JSON), `pack_odds` (JSON), `gold_block_last_days`, `album_season_id`, `album_season_end`, `events_schedule` (JSON), `offers` (JSON), `species_bonus_enabled`, `level_overrides` (JSON: `{"37":{"slack":2}}`), `analytics_move_sampling`, `analytics_manual_ad_impression` (false: `ad_impression` шлёт сам AdMob, см. 3.6), `ab_group_label`, `min_supported_version`, `force_update_message`.

Кристаллы, VIP и пропуски (`01`, разделы 13–15):
| Ключ | По умолчанию | Смысл |
|---|---|---|
| `gems_first_purchase_multiplier` | 2 | Множитель первой покупки каждого набора кристаллов |
| `gems_continue_prices` | `[15,25,39]` | Цена 1-го/2-го/3-го+ продолжения за кристаллы в одной попытке |
| `gems_lives_refill` | 30 | Жизни до максимума |
| `gems_booster_prices` | `{"ladybug":25,"magnifier":19,"undo":19}` | Бустер за кристаллы |
| `gems_gold_packs` | `[{"id":"gold_s","gems":60,"coins":800},…]` | Монеты за кристаллы |
| `gems_star_chest_skip_per_hour` | 4 | Пропуск таймера звёздного сундука (за начатый час, минимум 5) |
| `gems_skin_price` | 250 | Наряд недели |
| `gems_pass_skip_tier` | 30 | Ступень сезонного пропуска |
| `gems_album_set` / `gems_album_complete` | 10 / 100 | Кристаллы за сет / весь альбом |
| `gems_achievement` | 5 | За достижение Game Center |
| `gems_race_places` | `[10,5,0]` | За 1/2/3 место в гонке |
| `vip_enabled` | true | Показывать пейволл и вкладку VIP (права подписчиков действуют всегда) |
| `vip_daily_gems` | 15 | Ежедневный подарок клуба |
| `vip_extra_lives` / `vip_regen_min` | 2 / 20 | Жизни VIP |
| `vip_extra_free_undos` | 0 | Доп. бесплатная отмена в уровне (с 1.2 `01` выключено: выглядело как «плати за отмену»; строка в пейволле скрыта при 0) |
| `vip_ad_ladder_multiplier` | 2 | Множитель наград видео-лестницы |
| `vip_default_plan` | `vip_yearly` | Предвыбранный план (A/B) |
| `vip_paywall_min_level` | 40 | Авто-показ пейволла не раньше этого уровня |
| `vip_paywall_cooldown_days` | 3 | Авто-пейволл не чаще раза в N дней |
| `vip_weekly_enabled` | true | Показывать недельный VIP (`vip_weekly`) в пейволле и магазине; активная недельная подписка видна всегда |
| `shop_reveal_levels` | `{"packs":10,"gems":25,"vip_passes":40}` | Ступени магазина по максимальному пройденному уровню: 1–9 монеты и стартовый набор, с `packs` наборы, с `gems` вкладка кристаллов, с `vip_passes` VIP и пропуски |
| `shop_tab_max_items` | 8 | Товаров во вкладке до кнопки «Ещё» (минимум 3) |
| `pass_platinum_enabled` | false | Платина сезонного пропуска и апгрейд в продаже (купленная платина действует всегда) |
| `monthly_pass_enabled` | true (с 11.12, решение Игоря) | Месячный пропуск в магазине (купленный виден всегда) |
| `year_album_enabled` | false | Годовой альбом в магазине (купленный или с наградами виден всегда) |
| `star_slip_hint_enabled` | true | Тост «Звезда ускользает — отменить ход?» и пульс отмены (`02`, раздел 5) |
| `dusty_glass_enabled` | true | Очищенные клетки «под пыльным стеклом» до победы |
| `season_pass_platinum_skip` | 5 | Ступеней сразу при покупке платины |
| `monthly_pass_rewards` | JSON 30+30 наград | Месячный пропуск |
| `year_album` | JSON (год, сезоны, вехи, финал) | Годовой альбом |
`ad_ladder` (шаг 25 теперь + 5 кристаллов) и `offers` (офферы за кристаллы `fail_streak_gems`, `low_coins_gems`, новый триггер `low_gems`) обновлены.

## 5. Дашборды и решения: что смотреть и что делать
| Вопрос | Где смотреть | Действие |
|---|---|---|
| На каком уровне уходят? | BigQuery: доля игроков, начавших уровень N и не начавших N+1 через 3 дня (запрос `funnel_levels.sql` в папке кода) | Уровни с оттоком > 2× соседних: увеличить slack через `level_overrides` |
| Слишком сложно/легко? | `level_complete` / `level_start` по уровням, `attempt` медиана | Цели раздела 6 «Жуков» |
| Работают ли бустеры? | `booster_used` на уровень, `spend_virtual_currency` | Если бустеры не тратят: дать больше дефицита |
| Сколько стоит игрок и сколько приносит? | Firebase → Analytics → Monetization (purchase + ad_impression), Google Ads ROAS | Масштабировать кампанию, если ROAS D7 ≥ 30% |
| Хорошо ли ивенты? | `event_join` / `event_seen`, `event_complete` / `event_join`, выручка в дни ивента | Убрать ивенты с join < 30% |
| Видео-лестница не каннибализирует покупки? | A/B: `ad_ladder` включена vs выключена, ARPDAU | |
| Работает ли пейволл? | `paywall_shown` → `subscription_start` по `placement`, `trial_start` → `subscription_renew` (from_trial=1) | Конверсия триала < 30%: усилить ценность клуба; A/B `vip_default_plan` |
| Хватает ли кристаллов (инфляция)? | `earn_virtual_currency` vs `spend_virtual_currency` по `gems`, медиана `gems_balance` у не платящих | Баланс растёт > 300 у не платящих: снизить бесплатные источники или поднять цены в RC |
| Покупают ли пропуски? | `purchase` по `event_pass*`, `monthly_pass`; `pass_tier_claim` по `track` | Доля платины < 20% от золота: пересобрать платиновую линию |
| Альбом мотивирует? | `set_complete` по дням, D7 у собравших ≥ 1 сет vs нет | |
| Где ломается обучение? | `tutorial_step` воронка | Переписать шаг |

Ключевые метрики: D1/D7/D30 retention (Analytics → Retention), сессий на DAU, средняя длительность, ARPDAU, ARPPU, конверсия в плательщика, доля дохода IAP/реклама, eCPM rewarded, rewarded/DAU, crash-free.
