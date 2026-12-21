# Ревью, раунд 14: платформа (perf, аудио, локализация, доступность, App Review)

**Что проверено.** Код `BugRestorers/` на ветке main (HEAD 147a34f): `GameCore/Perf.swift` и все места, где используются `decorPaused`/`decorFPSScale`; все 43 `repeatForever` и 37 `TimelineView`; таймеры; `SoundEngine.swift`; `Resources/Audio` + `CREDITS.txt`; `Localizable.xcstrings` (скриптом: 1973 ключа × 20 языков, спецификаторы формата, ключи из кода); `l10n/*.json`, `ar_rtl_notes.md`; `PrivacyInfo.xcprivacy`, `project.yml`, `docs/06-app-store-connect.md`. Скриншоты из /tmp/r13b: settings, pack_open, onboarding_att, vip, album, game, rating (SE). На устройстве ничего не запускалось, Instruments тоже нет: оценки нагрузки ниже получены из кода.

## Оценки

| Роль | Оценка |
|---|---|
| iOS performance engineer (CPU / нагрев / память) | **7.5** |
| Аудиодиректор | **6.5** |
| Localization QA | **7.5** |
| Доступность (a11y) | **6.0** |
| Apple App Reviewer | **8.0** |
| **Среднее по группе** | **7.1** |

---

## 1. iOS performance engineer — 7.5

**Что хорошо.** Система «тепловой губернатор» сделана всерьёз:
- `Perf` (тепловое состояние `.serious`/`.critical` или Low Power → `hot`; `.fair` → `eco`, частота кадров ×0.5);
- `DecorLoop` останавливает `repeatForever`, когда view не на экране, приложение не активно, экран перекрыт или включён Reduce Motion;
- `RootView.swift:650-665` ставит паузу на Home под игрой и под оверлеями, `MuseumView.swift:1755` — на соседних страницах пейджера;
- поле в покое — один статичный кадр (`BoardCanvas.swift:990`);
- кэши картинок — `NSCache` с лимитом по cost (`UIKitArt.swift:13-22`).

Внутри уровня в покое почти ничего не крутится. Это главное.

**Проблемы**

1. **MAJOR · CODE — посетители в Golden Hall: Canvas на 30 fps, на каждого жука фильтр hueRotation в каждом кадре.**
   - Где: `MuseumScene.swift:323` (TimelineView 30 fps, в eco не ниже 20). `VisitorModel.art` (`:290-297`) даёт каждому посетителю свой цвет панциря, поэтому `BugSprites.draw` (`BugSprites.swift:241`) вызывает `ctx.addFilter(.hueRotation)` до 8 раз за кадр. Фильтр в GraphicsContext рендерится в отдельный слой. На iPhone 16 при 3× это 8 offscreen-проходов 30 раз в секунду, пока игрок просто смотрит на зал.
   - Оценка: самый дорогой непрерывный декор в приложении. По опыту похожих сцен это 8–15 % CPU main + GPU.
   - Исправить: перекрашивать спрайты один раз — `UIImage` с hue-сдвигом в `NSCache` по ключу (species, pose, hue) — и рисовать без фильтра. `drawingGroup()` на слое переносит растеризацию на Metal.
2. **MAJOR · CODE+ART — легендарные рамки нарисованы кодом и анимируются на 15 fps каждая.**
   - Где: `MuseumScene.swift:522` и `LegendaryFramePainter` (`:536+`): страз-«камни» — это эллипсы, обводки — `stroke`, плюс бегущий градиент.
   - Нарушены два правила: «нет арта в коде» и «только один пульсирующий элемент на экране». Если на стене 3–4 легендарные рамки, работают 3–4 независимых TimelineView.
   - Исправить: PNG-рамка от Gemini плюс одна общая искра-глинт (`GlintModifier`) — одна на экран, а не на каждую рамку. Промт ниже.
3. **MEDIUM · CODE — `StreakFlames` (Home, серия ≥3): Canvas на 24 fps с 9 языками пламени, нарисованными кодом. Работает всё время, пока открыт Home.**
   - Где: `Juice.swift:557-570`, используется в `HomeView.swift:457`. Это также «арт в коде».
   - Исправить: огненное кольцо — PNG, и одна `repeatForever`-пульсация масштаба/opacity через `decorLoop` (это анимация Core Animation, а не перерисовка Canvas). Промт ниже.
4. **MEDIUM · CODE — `AVAudioEngine` с 12 player node работает постоянно, даже при выключенном звуке.**
   - Где: `SoundEngine.swift:100-118` (`start()` без проверки `soundOn`), `:422`.
   - Аудиопоток рендерит тишину ~43 раза в секунду (по буферу каждые 23 мс) и не даёт ядру уснуть: это 1–3 % CPU фоном.
   - Исправить: `engine.pause()` через 3–5 с без звуков и при `soundOn == false`, перезапуск в `schedule()` (задержка ~20 мс незаметна для UI-кликов).
5. **MINOR · CODE — `ExitWatch`: таймер раз в 1 с, каждый тик — два `UserDefaults.set`, то есть IPC к cfprefsd.**
   - Где: `ExitWatch.swift:84-97`.
   - Исправить: интервал 5 с; писать, только если footprint изменился ≥ 5 МБ; на `memoryWarning` писать сразу.
6. **MINOR · CODE — несколько циклов без `decorPaused`:**
   - `MechanicIntroView.swift:179` (30 fps, пауза только по Reduce Motion);
   - `TutorialHand` (`TutorialOverlay.swift:72-74`): `repeatForever` + `shadow` без `decorLoop`;
   - `SmallGroupPulse` (`BoardCanvas.swift:1264`): в конце уровня 30 раз в секунду пересобирает ForEach из SwiftUI-прямоугольников. Это стоит заменить одной CA-пульсацией через `decorLoop`.
   - Плюс 376 вызовов `.shadow(` — на прокручиваемых списках (магазин, альбом) это offscreen-проходы. Стоит выборочно заменить тени на запечённые в PNG.

**Нет доказательств на устройстве.** Нужен один прогон Instruments (Time Profiler + Energy Log, 10 минут: Home → Golden Hall → уровень → альбом) на iPhone SE 2 и iPhone 16. Без этого «без нагрева» остаётся предположением.

**Top-5 (по влиянию на оценку):** 1) спрайты посетителей с запечённым hue; 2) легендарные рамки → PNG + один глинт; 3) пауза аудиодвижка в простое; 4) огонь серии → PNG + CA-пульс; 5) прогон Instruments с цифрами в отчёте.

---

## 2. Аудиодиректор — 6.5

**Что хорошо.** Ducking музыки на `fanfare/feast/win/digReveal` (`SoundEngine.swift:142,181-191,273`). Сессия `.ambient` + `mixWithOthers`: не глушит музыку игрока. На время рекламы звук приостанавливается (`AdsService.swift:240,276`). Лицензии корректны: CC BY 4.0/3.0 с атрибуцией, CC0; экран «Благодарности и лицензии» есть в настройках (`SettingsView.swift:95,442-451`), тексты OFL шрифтов приложены. Комбо поднимается по пентатонике, у скинов свои тембры.

**Проблемы**

1. **MAJOR · DESIGN/IGOR — 7 треков по ~90 с, и основной `music_main` звучит почти всю игру** (оценка по размеру: 727 КБ при 64 кбит/с ≈ 91 с).
   - Музей, теплица, уровни, альбом и магазин — один и тот же луп. Через 20 минут он надоедает, и игроки выключают музыку.
   - Темы `valentine`/`spring` из `MusicTheme` (`SoundEngine.swift:835`) не включены в бандл и молча падают на `music_main`.
   - Исправить: минимум 3 трека для «главного» состояния (музей / уровень / теплица) с ротацией. Источник — тот же пак YannZ (CC BY 4.0): там 10 треков, используется 6. Ещё отдельный тихий трек для теплицы.
2. **MEDIUM · CODE — однообразие SFX:** `click` вызывается 77 раз, `coin` 34, `sparkle` 23. Например, раскрытие куска зала за звёзды (`MuseumView.swift:178`) — это ключевой момент меты, а звучит там тот же `sparkle`, что и на мелочах.
   - Исправить: отдельный «реставрационный» звук для раскрытия зала — шорох кисти + колокольчик. Подойдут Kenney CC0 «Impact/Interface». Ещё 2–3 варианта `click` со случайным питчем ±3 %.
3. **MEDIUM · CODE — многие ключевые звуки синтезированы синусами** (`crunch, yum, chomp, wake, charge, drumroll`; «All other sounds are synthesized», `CREDITS.txt`). Игроки r13 отмечали, что они «пластмассовые».
   - Исправить: заменить хотя бы укус/хруст жука (самый частый звук в уровне) на сэмплы CC0 с 3–4 вариациями.
4. **MINOR · DESIGN — нет фонового эмбиента залов** (тихий гул музея, часы в часовом зале, птицы в теплице). Это дёшево (один луп на зал, громкость 0.15) и сильно добавляет уюта.
5. **MINOR · CODE — у диалога злодея и у старта босс-уровня нет стингера.** В `StoryDialogView` всего 1 вызов звука. Нужен короткий «тревожный» аккорд при появлении злодея.

**Top-5:** 1) ротация 3+ фоновых треков и трек теплицы; 2) свой звук раскрытия зала; 3) сэмплы укуса/хруста вместо синусов; 4) эмбиент залов; 5) стингер злодея и босса.

---

## 3. Localization QA — 7.5

**Что хорошо.** Скрипт по `Localizable.xcstrings` показал:
- 1973 ключа, все 20 языков заполнены на 100 %;
- 0 расхождений по числу `%`-спецификаторов;
- все 715 ключей из `L()/LF()` в коде существуют.

Одинаковые с английским строки (de 151, nl 164) — это имена художников, бренды и когнаты («Album», «Premium»), это нормально. Шрифты Nunito/Yeseva для ar/th/CJK падают на SF Rounded (`Theme.swift:114-116`). Замечания по RTL из `ar_rtl_notes.md` в основном исправлены (`directionalOffset` в `HomeView.swift:567,577`).

**Проблемы**

1. **MAJOR · CODE — имена карт сжимаются до 3.6–5 pt.**
   - Где: `CardView.swift:47,50`: `font(max(9, width*0.105))` + `labelLines(minScale: 0.4)`. На SE в альбоме карта шириной ~83 pt (album__ru__se.jpg), то есть шрифт 9 pt × 0.4 = 3.6 pt.
   - В нидерландском и немецком есть длинные составные слова без пробелов: «Regenbooglieveheersbeestje» (26 символов, `card.sp_weekly_6.name`), «Eikenlieveheersbeestje», «Fata-Morgana-Ameise». Это нарушает правило «текст ≥12 pt на SE».
   - Исправить: на сетке альбома не показывать имя — только звёзды; имя показывать в детальном просмотре. Либо дать `minScale ≥ 0.75` и разрешить перенос по дефисам: вставить U+00AD (мягкий перенос) в длинные nl/de-имена.
2. **MEDIUM · CODE — 3 ключа с мусорной «локалью» `comment` внутри `localizations`:** `vip.cta_trial_sub`, `vip.link.terms`, `vip.link.privacy`. Комментарий для переводчика положили как язык. xcstringstool может сгенерировать `comment.lproj` и предупреждения сборки.
   - Исправить: перенести в поле `"comment"` верхнего уровня ключа.
3. **MEDIUM · CODE — `l10n/*.json` устарели:** в `_source.json` 2523 ключа, в языковых файлах по 841, в `xcstrings` 1973. Непонятно, где источник правды; следующий импорт может перезатереть переводы.
   - Исправить: объявить `xcstrings` единственным источником, а `l10n/*.json` перенести в архив или генерировать из него.
4. **MINOR · CODE — RTL-остатки:** `ShopView.swift:962` `Badge(...).offset(x: 4, y: -6)` и `ShopView.swift:592` `.offset(x: 18, y: 18)` — без `directionalOffset`.
5. **MINOR · DESIGN — нет скриншотов de / ar / uk на SE.** Все прогоны ревью идут на ru. Риск переполнения кнопок с длинными строками: `win.where_lost` (id 36 символов), `wheel.spin_ad` (ru 31), `pack.second_video` (fr/id 32).
   - Исправить: добавить в `ScreenshotTests` прогон de + ar на SE для 8 ключевых экранов (game, win, pack_open, shop, vip, wheel, album, settings).

**Top-5:** 1) имена карт ≥12 pt (скрыть на сетке или мягкие переносы); 2) скриншоты de/ar на SE в CI; 3) починить 3 ключа с `comment`; 4) единый источник строк; 5) RTL-офсеты в магазине.

---

## 4. Доступность — 6.0

**Что хорошо.** Reduce Motion соблюдается почти везде: `DecorLoop`, TimelineView, `Juice.reduceMotion`, нет тряски и конфетти (`Juice.swift:9`). Переключатель вибрации работает для всех паттернов (`Haptics.swift:40,77`). Режим для дальтоников есть: узоры на грязи 0.62 вместо 0.35 (`BoardCanvas.swift:485,496,1362`), к тому же у разных цветов грязи разная фактура — камни, мох, пузыри (game__ru__se.jpg). У настроек есть пояснение.

**Проблемы**

1. **MAJOR · CODE — Dynamic Type не поддерживается вообще:** 0 вызовов `Theme.font(.textStyle)` при 677 фиксированных размерах. Метод для Dynamic Type есть (`Theme.swift:111`), но не используется. Игроки 45+ (это ядро ЦА пазлов) с крупным шрифтом в iOS видят мелкий текст. В Accessibility Nutrition Label App Store придётся ответить «Larger Text: No».
   - Исправить: на текстовых экранах (настройки, диалоги, описания картин, правила) включить `relativeTo:` / `@ScaledMetric` с потолком `.dynamicTypeSize(...DynamicTypeSize.xxLarge)`.
2. **MAJOR · CODE — VoiceOver: всего 93 `accessibilityLabel` на ~90 UI-файлов.** Поле (Canvas) для VoiceOver — пустая картинка.
   - Исправить, как минимум: метки для кнопок отряда и бустеров с числами, для HUD ходов и клеток, для валют. Поле — через `accessibilityChildren` по строкам («ряд 3: 4 мха, 2 камня»).
3. **MEDIUM · CODE — текст меньше 12 pt:**
   - имена карт (см. Локализация №1);
   - `GreenhouseView.swift:775` и `MetaScreensFix.swift:360` (глифы 9 pt);
   - `minimumScaleFactor` 0.4–0.55 в `EventsView.swift:484,515`, `PurchaseRewardView.swift:232`, `ShopFix.swift:264`, `CollectionsParts.swift:66`.
4. **MEDIUM · DESIGN — нет внутриигрового переключателя «Меньше эффектов / Экономия батареи».** Сейчас снизить эффекты можно только через системный Reduce Motion или Low Power Mode. Это заодно ответ на главную боль Игоря (нагрев): `Perf.hot` можно включать вручную.
   - Исправить: тумблер в настройках (рядом с вибрацией), который ставит `decorPaused = true` на весь декор.
5. **MINOR · CODE — режим для дальтоников не дублирует узор на чипах цветов в HUD.** `ColorChips` его рисует (`StarReviewView.swift:219`), а иконки жуков в отряде — нет. Для жука-«цвета» связь «жук ↔ грязь» держится на цвете и имени. Стоит добавить мини-узор в угол слота отряда в CB-режиме.

**Top-5:** 1) Dynamic Type на текстовых экранах; 2) VoiceOver-метки на HUD, отряд, бустеры, валюты; 3) тумблер «Меньше эффектов»; 4) всё ≥12 pt; 5) узор в слотах отряда в CB-режиме.

---

## 5. Apple App Reviewer — 8.0

**Что хорошо.**
- Шансы на самом случайном предмете: кнопка «Шансы» на экране пака (pack_open__ru__se.jpg), чип «%» в магазине и офферах (`ShopFix.swift:277-298`, `OfferPopup.swift:81,165`). Таблица учитывает блок золотых карт (`Album.swift:374,641-647`).
- Age rating: Loot Boxes = Yes (`docs/06:245`).
- ATT pre-prompt нейтральный, одна кнопка «Продолжить», без стимула (onboarding_att__ru__se.jpg).
- Пейволл VIP: цена и период у каждого плана, «затем %@, отмена в любой момент», условия, ссылки Terms/Privacy, Manage (`VIPView.swift:437-522`).
- В настройках есть Restore, «Удалить мои данные», кредиты.
- Рейтинг-промпт — только системный `SKStoreReviewController` (`Feedback.swift:153`).
- Колесо удачи — только бесплатно или за рекламу, без IAP.

**Проблемы**

1. **MEDIUM · CODE — Privacy manifest противоречит сам себе.** `PrivacyInfo.xcprivacy`: `NSPrivacyTracking = false` и нет `NSPrivacyTrackingDomains`, но DeviceID и AdvertisingData помечены `Tracking = true`. Сам `docs/06:275` требует `true` + домены. Это риск предупреждения при загрузке и расхождения с App Privacy в ASC.
   - Исправить: `NSPrivacyTracking = true`, домены взять из манифеста Google Mobile Ads.
2. **MEDIUM · CODE/IGOR — золотой пропуск продаётся, когда его уже нельзя пройти до конца события** (r13 business, `PassView.purchaseButtons`: «До конца 1д 08ч», ступень 0/20, кнопка $4.99 активна). Это не прямой отказ по 3.1.1, но прямой путь к возвратам, жалобам и претензиям по защите потребителей в ЕС.
   - Исправить: если `оставшееся время × макс. ключей/день < нужно`, кнопку покупки делать серой с текстом «Не успеть до конца события» или давать скидку и заранее открытые ступени.
3. **MEDIUM · IGOR — соперники в лиге и гонке — боты с человеческими именами** (rating__ru__se.jpg: Lukas, Sonya, Hana; `RaceBots.swift`). Нигде не сказано, что это не живые люди. Ревьюеры такое обычно пропускают, но жалоба «фейковые игроки» ведёт к 5.6 / отзывам 1★.
   - Исправить: одна строка в «Правилах лиги»: «Соперники — музейные команды-соперники» (или «смотрители других музеев»).
4. **MINOR · CODE — «JACKPOT!» на колесе удачи** (`wheel.jackpot`, `LuckyWheelView.swift:135`) при ответе «Simulated Gambling: No» (`docs/06:243`). Казино-лексика в игре 9+ с лутбоксами даёт ревьюеру повод для вопроса.
   - Исправить: «Главный приз!» / «Grand prize!».
5. **INFO · IGOR — 8 легендарных скинов закрыты для продажи до готовности арта.** Это верно: нельзя продавать то, что выглядит как заглушка. Перед открытием продажи проверить, что превью в магазине совпадает с тем, что получит игрок (2.3.1 / 3.1.1).

**Top-5:** 1) `NSPrivacyTracking = true` + домены; 2) не продавать непроходимый золотой пропуск; 3) «JACKPOT» → «Главный приз»; 4) пометка о соперниках-командах; 5) Accessibility Nutrition Labels в ASC честно (Larger Text / VoiceOver: пока «No»).

---

## Промты Gemini (ART)

**Легендарная рамка картины (на замену `LegendaryFramePainter`, по одной на frame id; пример — «фаберже»):**
```
Cute cozy painted mobile-game art, a single ornate legendary picture frame for a museum painting, Fabergé-egg style: gold filigree band with small inset jewels (ruby red, emerald green, pearl white) evenly spaced around the frame, soft enamel blue inner border, warm museum palette, thick dark-brown outline #3A1F0E, gentle painted highlights, front view, perfectly rectangular 4:3 portrait frame, the inner opening is empty flat magenta #FF00FF, the background outside the frame is flat magenta #FF00FF, no text, no shadows outside the frame.
```
(Те же условия для «aurora» — переливающаяся северным сиянием эмаль — и для «stained» — витражные цветные стёкла в свинцовой оплётке.)

**Глинт-искра для рамки (одна на экран):**
```
A single soft four-pointed sparkle star glint with a warm golden-white core and gentle glow halo, painted mobile-game style, centered, on pure black background #000000, no other objects.
```

**Огненное кольцо серии (на замену `StreakFlames`):**
```
Cute cozy painted mobile-game art, a ring of friendly cartoon flames forming a circle (like a crown of fire around a round button), warm orange and yellow tongues with a red base, nine flame tongues of varied height, thick dark-brown outline #3A1F0E, the center of the ring is empty, centered, on flat magenta #FF00FF background, no text.
```

---

## Топ-10 группы (сводно, по влиянию на оценку)

1. **CODE (perf)** — посетители Golden Hall: hue-сдвиг запечь в кэш спрайтов, убрать `addFilter` из кадра (`MuseumScene.swift:323`, `BugSprites.swift:241`).
2. **ART+CODE (perf / правила)** — легендарные рамки и огонь серии перевести на PNG от Gemini + одна CA-пульсация через `decorLoop`; убрать 15/24-fps Canvas (`MuseumScene.swift:522,536`, `Juice.swift:557`).
3. **CODE (perf)** — ставить `AVAudioEngine` на паузу в простое и при выключенном звуке (`SoundEngine.swift:100-118,422`).
4. **DESIGN (a11y / perf)** — тумблер «Меньше эффектов / экономия батареи» в настройках → `decorPaused`.
5. **CODE (l10n / a11y)** — имена карт ≥12 pt: скрыть на сетке альбома или поставить `minScale ≥ 0.75` + мягкие переносы для nl/de (`CardView.swift:47-50`).
6. **CODE (a11y)** — Dynamic Type на текстовых экранах + VoiceOver-метки на HUD, отряд, бустеры, валюты.
7. **CODE (App Review)** — `NSPrivacyTracking = true` + tracking domains в `PrivacyInfo.xcprivacy`.
8. **CODE/IGOR (App Review / бизнес)** — не продавать золотой пропуск, который нельзя пройти до конца события.
9. **DESIGN/IGOR (аудио)** — ротация 3+ фоновых треков (ещё треки пака YannZ, CC BY 4.0), свой трек теплицы, свой звук раскрытия зала, сэмплы укуса вместо синусов.
10. **CODE (QA / l10n)** — скриншоты de + ar на SE в `ScreenshotTests`; починить 3 ключа с `comment` в xcstrings; один прогон Instruments (Energy Log) на SE 2 и iPhone 16 с цифрами в отчёте.

Мелочи вне топа: `ExitWatch` — 5 с вместо 1 с; `decorPaused` для `MechanicIntroView` и `TutorialHand`; «JACKPOT!» → «Главный приз!»; пометка, что соперники в лиге — команды других музеев; RTL-офсеты `ShopView.swift:592,962`; эмбиент залов; стингер злодея.
