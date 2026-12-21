# Ревью, круг 14: арт, UI, анимация, ощущения, дофамин (main после a8c7e6d / 147a34f)

Что посмотрел:
- все 32 экрана iPhone 16, 33 экрана SE и 33 экрана iPad в `/tmp/r13b`. Это сборка 1.1.0 (168), в настройках номер версии теперь верный;
- кропы 1:1 и ×2 сохранены в `/tmp/r14/crops/`: `vip_week.png`, `offer_price.png`, `tasks_se_right.png`, `dig_exhibits.png`, `win_se_tiles.png`, `events_cal.png` и сводные листы `sheet_*`, `se_*`, `ipad_*`;
- код: `UI/LiveJuice.swift`, `UI/Juice.swift`, `UI/SkinFX.swift`, `UI/BoardCanvas.swift`, `GameView.swift` (комбо), `FailView.swift`, `PassTrackParts.swift`, `DailyTasksView.swift`, `MuseumScene.swift`, `MuseumView.swift`, `Resources/skins.json`.

**Чего нет в наборе (это уже третий круг подряд):**
- `win__ru.jpg` для iPhone 16: есть только SE и iPad;
- витрина скинов, Золотой зал, открытие легендарки, легендарка на поле.

Главное в 1.1, скины, по-прежнему ни разу не снято на экране.

## Что исправлено после круга 13 (проверено)
- Альбом: «Зимняя сказка» целиком внутри рамки. Карты 2×2 на iPhone и SE.
- Версия в настройках: 1.1.0 (168).
- Под попапами больше нет второго «живого» элемента: в `PeriodicBurst` есть `decorPaused`, `onScreen` и eco (`Juice.swift:384+`).
- В Золотом зале и витрине жив только один жук.
- Монеты на поле и в конфетти — рисованная `it_coin`. Пылесос использует рисованные искры.
- Кадры ходьбы и укуса подогнаны под bbox мастер-кадра (`BugSprites`).
- Ауры легендарок под радиальной маской.
- В теплице «+» теперь рисованный (`GreenhouseView.swift:302`, `ui_round_plus`), а не кодовый.
- «Слава музея»: «Уровень 9/10/11» больше не лежит на орнаменте (на iPhone 16).
- Календарь ивентов: «19 Сб» больше не срезан.

## Оценки

| Роль | Балл | Коротко |
|---|---|---|
| 1. Арт-директор | 7.5 | Стиль единый, музейная палитра держится. Но 4 легендарные косметики на продаже (рамки «Витраж» и «Лоза», постаменты «Шкатулка» и «Облако») и рамка «Золотая семья» из IAP рисуются кодом: градиент и обводки `LegendaryFramePainter`. Для легендарки за 300 💎 это дёшево. |
| 2. Арт-QA (кропы 1:1) | 7.5 | Крупных дефектов нет. Остались: «+1» срезан рамкой на SE, экспонаты в «Тайнах запасника» почти не видны, в недельном тарифе VIP пустая рамка-иконка, зачёркнутая цена в офере не читается. Нет снимка win на iPhone 16. |
| 3. UI-дизайнер | 7.5 | Хвосты кругов 12–13 почти не тронуты: серые «Открыть $2.99» и «Настройки», серая «Следующая ступень», «Шансы» жёлтым по кремовому, «$0.96 в / неделю» в 2 строки, одиночная плитка в достижениях. На SE кнопка триала VIP и строка с ценой ниже сгиба. |
| 4. Анимация и «сочность» | 8 | Нагрев в целом закрыт хорошо. Нарушается правило «одна пульсация на экран»: на экране проигрыша 4 живых элемента, в заданиях дня пульсирует каждая готовая кнопка, на дорожках — каждая готовая плитка. `SmallGroupPulse` и `BoosterModeHighlight` не учитывают `onScreen` и `scenePhase`. |
| 5. Отклик на тап (game feel) | 8 | Поле хорошее: комбо с повышением тона на полутон, тряска, удар зумом, вспышка, вибрация, «пир» в конце (`GameView.swift:270–485`). Слабее вне поля: получение награды на полноэкранных страницах сопровождается только звуком и вибрацией. |
| 6. Дофамин | 7.5 | На экране победы 7 плиток наград, есть сундук 7/10, копилка, комбо-монеты. Но на дорожках, в месячном пропуске, достижениях и ивентах награда приходит без визуального пэй-оффа: полёт подавлен «обложкой» (`LiveJuice.swift:544`), а плитка просто темнеет. Нет эскалации, когда игрок забирает подряд несколько ступеней. |

**Среднее: 46 / 6 = 7.67** (в круге 13 было 7.33).

## 1. Арт-директор — 7.5

1. **MAJOR · ART — легендарные рамки и постаменты на продаже нарисованы кодом.**
   - В `Resources/skins.json` у `frame_stained` и `frame_vine` (legendary, `sellable`, 300 💎 / 500 блёсток), а также у `pedestal_musicbox` и `pedestal_cloud` (250 💎) нет PNG.
   - `ShowcaseArt.frame/pedestal` (`MuseumScene.swift:487–508`) знает только faberge, cherubs, aurora, malachite, throne и crystal. Остальное уходит в `codeFrame`: градиент, `LegendaryFramePainter` из `strokes` и `ellipse` (`MuseumScene.swift:463–600`) и `codePedestal` (`MuseumView.swift:1244`).
   - `frame_golden_family` выдаётся в IAP `photoPack` (`Products.swift:193`) и тоже рисуется кодом.
   - Release months 2/8/9/12 от `launch_date` 2027-03-01: первая такая вещь (`pedestal_musicbox`) появится в витрине примерно в мае 2027.
   - Временно (CODE): `sellable=false`, пока нет арта, как сделали для 8 легендарных скинов.
   - Промпты ниже (группа A1–A5).
2. **MINOR · DESIGN — «+» в теплице.** Теперь он рисованный (`ui_round_plus`), но это та же кнопка, что «+» у валюты в HUD, и читается как «купить», а не «посадить». Пакетик семян из круга 13 (промпт там же) по-прежнему лучше.
3. **MINOR · CODE — серые кнопки выглядят дешёво.** «Открыть $2.99» у копилки (`shop__ru.jpg`), «Настройки» (`profile__ru.jpg`), «Смотреть видео» без видео (`ad_ladder__ru.jpg`). Серый градиент без текстуры выпадает из рисованного набора. Для неактивных лучше та же кнопка с `saturation(0.25)` и `opacity(0.8)`, а «Настройки» — это вторичная кремовая кнопка, а не серая.
4. **MINOR · ART — пустые сцены.** Нижние ~40 % `race__ru.jpg` — голый пол. У `event_merge__ru.jpg` сетка 7×8 почти пуста на старте. Это видно, но на оценку влияет слабо.

## 2. Арт-QA (кропы 1:1) — 7.5

1. **MAJOR · CODE — «+1» срезан рамкой на SE** (`daily_tasks__ru__se.jpg`, кроп `tasks_se_right.png`). Награда `+1` (билет пропуска) выходит под правый орнамент плитки во всех трёх строках. На iPhone 16 впритык. Это хвост круга 13 (п. 10).
   - Исправление: наградам `fixedSize` и сжатие заголовка задания, а не награды; правый внутренний отступ = орнамент + 8 pt.
2. **MAJOR · CODE/ART — «Тайны запасника»: цели не видны** (`event_dig__ru.jpg`, `dig_exhibits.png`). Силуэты «Амфора» и «Шлем» почти чёрные на тёмно-коричневой плашке: игрок не видит, что ищет.
   - CODE: под каждой иконкой светлый кремовый медальон и силуэт цветом `Theme.cream` с opacity 0.55, или цветная иконка в 40 % saturation. Подписи выровнять по центру иконки.
3. **MINOR · ART/CODE — пустая рамка-иконка в VIP** (`vip__ru.jpg`, кроп `vip_week.png`; `vip__ru__se.jpg`). У недели «💎+20 ❤️+2 ▯»: тонкая золотая рамка размером 16 pt читается как пустой слот или битая картинка. То же у «Золотой VIP-рамки» в списке выгод.
   - CODE: убрать иконку из строки тарифа (рамка и так есть в выгодах).
   - ART: значок «рамка с портретом жука» (промпт A6).
4. **MINOR · CODE — зачёркнутая цена в офере** (`offer__ru.jpg`, кроп `offer_price.png`). «$7.99» светло-серая ~11 pt, красная черта съедает её целиком. Хвост круга 12 (п. 8) и 13 (п. 7). Лента «+300% ценности» по-прежнему лежит на сундуке.
5. **MINOR · процесс — неполный набор снимков.** Нет `win__ru.jpg` (iPhone 16). Нет экранов скинов.
   - На iPad-рендерах фон у достижений, «Прогулки», «Пака», «Реставрации завершена» покрывает только часть экрана, остальное чёрное. Это рендер `ImageRenderer` 820×1180, а в продакшене iPhone-only compat. Но это значит, что фоны растягиваются по фиксированному кадру, а не через `.ignoresSafeArea().scaledToFill`. Проверить на Pro Max (`SCREENSHOT_SIZES=promax`).
6. **MINOR · CODE — заголовок «Зимний · Сезонная дорожка» в 2 строки** (`pass__ru.jpg`, `pass__ru__se.jpg`) наезжает на гирлянду, таймер прижат. Хвост круга 13.
   - Исправление: «Сезонная дорожка» крупно, «Зимний» мелкой подписью сверху; либо `labelLines` с `minScale 0.75`.

## 3. UI-дизайнер — 7.5

1. **MAJOR · CODE — VIP на SE: кнопка триала и строка с ценой ниже сгиба** (`vip__ru__se.jpg`). «Попробовать бесплатно: 3 дн.» обрезана низом экрана, «затем $49.99 / год…» не видна без прокрутки.
   - Для Apple 3.1.2 цена после триала должна быть рядом с кнопкой и на виду.
   - Исправление: на compact height уменьшить шапку (корона 56 → 40 pt, отступы), сетку выгод сделать в 2 колонки по 2 строки высотой 44, а CTA с ценой закрепить снизу (`safeAreaInset(edge: .bottom)`).
2. **MAJOR · CODE — хвосты серых кнопок и цен.**
   - Серые «Открыть $2.99» (`shop`) и «Настройки» (`profile`).
   - «Следующая ступень 💎30» (`pass`) серая и выглядит выключенной, хотя её можно купить.
   - «Шансы» жёлтым по кремовому (`pass`, `monthly_pass`), контраст ~1.6:1.
   - Исправление: «Следующая ступень» — синяя кнопка-валюта, как «💎19» в `level_start`. «Шансы» — `Theme.inkSoft` 13 pt с подчёркиванием.
3. **MINOR · CODE — VIP-тарифы.**
   - «$0.96 в / неделю» в 2 строки на всех трёх устройствах.
   - На SE «3 дн. бесплатно» зелёным по золоту.
   - Юридический текст лежит на сундуках без плашки (`vip__ru.jpg`, низ).
   - Исправление: «≈$0.96/нед.» одной строкой с `minScale 0.8`; под юридический текст тёмная плашка 60 %.
4. **MINOR · CODE — достижения** (`achievements__ru.jpg`).
   - У полученных плиток пустая нижняя половина: `Color.clear.frame(height: 17)`, без награды (`AchievementsView.swift:191`).
   - Одиночная плитка «Первый шедевр» в последнем ряду.
   - Исправление: у полученных плиток медаль крупнее (58 → 72) и подпись «Получено ✓» на плашке; сортировать «готовые → в процессе → закрытые», чтобы ряды заполнялись.
5. **MINOR · CODE — «Слава музея» на SE**: «Уровень 9» налезает на верхний орнамент плитки (`fame__ru__se.jpg`). На iPhone 16 исправлено, на SE нет.

## 4. Анимация и «сочность» — 8

1. **MAJOR · CODE — экран проигрыша: 4 одновременных цикла** (`FailView.swift`):
   - `:140` пульсация текста near-miss;
   - `:146` покачивание жука-дразнилки;
   - `:323` блик кнопки за монеты;
   - `:477–478` блик и пульсация красной IAP-кнопки.

   Нарушено правило «одна пульсация на экран», глаз не знает, куда смотреть. Это экран с деньгами, и шум снижает CTR главной кнопки.
   - Исправление: живой только один главный CTA («Продолжить» за монеты при near-miss, иначе IAP). Текст статичный, жук делает одно покачивание при появлении (`.onAppear`, без цикла).
2. **MAJOR · CODE — несколько пульсаций в списках.**
   - `DailyTasksView.swift:101, 139, 221`: пульсирует каждая готовая кнопка и сундук.
   - `PassTrackParts.swift:68`: пульсирует каждая готовая плитка дорожки. Если готовы 3–4 ступени, весь экран «дышит».
   - Исправление: пульсирует только первый готовый элемент (`isFirstClaimable`), остальные получают статичную подсветку `glossyTile(highlight:)`.
3. **MINOR · CODE — нагрев: таймеры без `onScreen` и `scenePhase`.**
   - `BoardCanvas.swift:1264` (`SmallGroupPulse`, 30 fps): крутится всё время, пока игрок думает в эндшпиле.
   - `BoosterUI.swift:310` (`BoosterModeHighlight`, 20 fps).
   - `MuseumView.swift:1245` (`codePedestal`, 15 fps).
   - Исправление: добавить `scenePhase != .active` в `paused`. `SmallGroupPulse` после 3 циклов переводить в статичную подсветку и будить следующим тапом.
4. **MINOR · CODE — кодовые рамки анимируются на 15 fps** (`LegendaryFrameOverlay`, `MuseumScene.swift:521`): мерцающие точки-«камни» по 6 px. С рисованной рамкой (п. 1 арт-директора) это уйдёт; блик лучше давать одним `juiceGlint` раз в 6 с.
5. **Хорошо:** `MenuHop`/`HUDHop` сделаны одноразовыми пружинами без `TimelineView`. Полёт наград с удержанием счётчика и группировкой по валютам корректен. Поле на 60 fps только во время хода, в покое пауза.

## 5. Отклик на тап (game feel) — 8

1. **MAJOR · CODE — награда на полноэкранных страницах «немая».** В `PassView.swift:174`, `MonthlyPassView.swift:92`, `FameView.swift:255` и на дорожках ивентов при нажатии «Забрать» звучит `.coin` и срабатывает `success`-вибрация, а плитка просто темнеет (`PassTrackParts.swift:45`). Полёт отключён: `coversRewardFlight == true` (`LiveJuice.swift:544`).
   - Исправление: локальный `RewardBurst` из центра плитки (6–8 рисованных `it_coin`/`ui_gem` разлетаются и гаснут за 0.5 с), плитка «подпрыгивает» на 1.12 → 1, галочка появляется с пружиной. На странице с шапкой валют полёт должен идти в шапку страницы, а не подавляться.
2. **MINOR · CODE — у тайлов витрины, достижений и ивентов нет press-state.** `AchievementsView.cell` даёт только `.click`, без `scaleEffect` на нажатие (там `Button` со стилем по умолчанию). Нужен `BulgeButtonStyle`/`PressScale(0.96)` на всех кликабельных плитках.
3. **Хорошо:** на поле комбо повышает тон на полутон за шаг (`GameView.swift:371`), растёт тряска, есть удар зумом, при срыве комбо — `comboBreak`. Предпросмотр нажатия на 15 fps. Отклик ощущается весомым.

## 6. Дофамин — 7.5

1. **MAJOR · CODE/DESIGN — нет эскалации при сборе пачкой.** На дорожке с 3–5 готовыми ступенями игрок жмёт 5 раз и получает 5 одинаковых `.coin`.
   - Исправление: кнопка «Забрать всё (N)» над дорожкой. Каждая следующая награда на полутон выше (как `playComboPop`), в конце общий итог «+1 200 🪙 +30 💎» плашкой на 1.2 с.
2. **MAJOR · DESIGN — «ещё разок» на экране победы.** Победа богатая (7 плиток, `win__ru__se.jpg`), но сундук «7/10» серым шрифтом без шкалы не тянет. Это должен быть самый сильный крючок экрана.
   - Исправление: заполняющаяся полоса 7/10 под сундуком; когда до сундука ≤ 2 победы, приписка «ещё 2 уровня — сундук!» на кнопке «Дальше».
3. **MINOR · DESIGN — первые секунды ивентов.** У «Тайн запасника» цель не видна (см. Арт-QA п. 2). У «Мастерской» пустая сетка. За первые 10 с нет «вау». Нужен стартовый бонус (первый бросок или раскоп гарантированно с наградой) и анимация появления предметов.
4. **Хорошо:** награды каждые ~10 с на поле (комбо, монеты-крошки, бустеры). На главной есть «Сегодня», копилка, «Мечта», «Слава». Есть цели на день и неделю.

## Промпты для Gemini (ART)

Общий стиль: cute cozy painted mobile-game art, thick dark-brown outline #3A1F0E, warm museum palette.

- **A1 — рамка «Витраж» (`sc_stained`):** `An ornate legendary picture frame for a cozy painted storybook mobile puzzle game about bug restorers in a museum: a gothic arched wooden frame inlaid with small stained-glass panes in ruby, sapphire, emerald and amber, thin lead lines between the panes, warm light glowing through the glass, gilded corner rosettes. Hand-painted gouache texture, thick dark-brown outline #3A1F0E, warm museum palette. Front view, perfectly symmetric, the inner opening is a clean empty rectangle with rounded top (fully transparent area, filled with the background colour). Solid flat magenta background #FF00FF everywhere outside the frame and inside the opening, no magenta tones in the frame, crisp edges for chroma-key, no text, no shadow. 1024x1024.`
- **A2 — рамка «Лоза» (`sc_vine`):** `An ornate legendary picture frame for a cozy painted storybook mobile puzzle game: a carved golden frame wrapped by a living green grapevine with curling tendrils, a few small leaves, two tiny bunches of purple grapes and one little ladybug sitting on a leaf at the top corner. Hand-painted gouache texture, thick dark-brown outline #3A1F0E, warm museum palette. Front view, symmetric overall shape, the inner opening is a clean empty rectangle (filled with the background colour). Solid flat magenta background #FF00FF outside the frame and inside the opening, no magenta tones in the object, crisp edges, no text, no shadow. 1024x1024.`
- **A3 — постамент «Музыкальная шкатулка» (`sc_musicbox`):** `A legendary display pedestal for a cozy painted storybook mobile game: a small antique wooden music box used as a plinth, lid closed and flat on top so a bug figurine can stand on it, brass corners, a little brass wind-up key on the side, a carved golden musical note on the front panel. Hand-painted gouache texture, thick dark-brown outline #3A1F0E, warm museum palette, soft warm highlight from top-left. Three-quarter front view, centered, the top surface clearly flat and empty. Solid flat magenta background #FF00FF, no magenta tones in the object, crisp edges, no text, no ground shadow. 1024x1024.`
- **A4 — постамент «Облако» (`sc_cloud`):** `A legendary display pedestal for a cozy painted storybook mobile game: a soft fluffy cream-white cloud shaped like a round plinth with a flat top where a bug figurine can stand, a thin golden ring with tiny stars around its middle, faint warm pink and gold sunset tint on the underside. Hand-painted gouache texture, thick dark-brown outline #3A1F0E, warm museum palette. Three-quarter front view, centered, flat empty top surface. Solid flat magenta background #FF00FF, no magenta tones in the object, crisp edges, no text, no ground shadow. 1024x1024.`
- **A5 — рамка «Золотая семья» (`sc_golden_family`), выдаётся в IAP:** `A rare picture frame for a cozy painted storybook mobile game: a warm polished gold frame with soft rounded moulding, a small carved family crest at the top center showing three little beetles (big, medium, small) under a tiny crown, delicate leaf garlands along the sides. Hand-painted gouache texture, thick dark-brown outline #3A1F0E, warm museum palette. Front view, symmetric, the inner opening is a clean empty rectangle filled with the background colour. Solid flat magenta background #FF00FF outside the frame and inside the opening, no magenta tones in the object, crisp edges, no text, no shadow. 1024x1024.`
- **A6 — иконка «VIP-рамка» (`ui_vip_frame`), для строки выгод VIP:** `A small icon for a cozy painted mobile game UI: a tiny golden portrait frame holding a cute painted portrait of a smiling ant wearing a little crown, the frame has a red velvet ribbon bow at the top. Hand-painted gouache texture, thick dark-brown outline #3A1F0E, warm museum palette, bold readable silhouette at 32 px. Front view, centered. Solid flat magenta background #FF00FF, no magenta tones in the object, crisp edges, no text, no shadow. 1024x1024.`

После генерации в `ShowcaseArt.frame/pedestal` (`MuseumScene.swift:487–508`) добавить ветки для stained, vine, golden_family, musicbox, cloud с замером opening по альфе (как у faberge).

## Топ-5 по ролям (по влиянию на оценку)

- **Арт-директор:**
  1. Арт A1–A5, а до него `sellable=false` для косметики без PNG.
  2. Серые кнопки → неактивный стиль той же кнопки.
  3. Пакетик семян вместо «+» в теплице.
  4. Иконка A6.
  5. Заполнить низ «Гонки».
- **Арт-QA:**
  1. «+1» на SE.
  2. Видимость экспонатов в «Тайнах запасника».
  3. Зачёркнутая цена в офере.
  4. Снять `win` на iPhone 16 и экраны скинов.
  5. Заголовок сезонной дорожки в одну строку.
- **UI:**
  1. VIP на SE: CTA и цена на виду.
  2. «Следующая ступень», «Шансы», серые кнопки.
  3. VIP-тарифы в одну строку, плашка под юридический текст.
  4. Плитки достижений.
  5. «Слава» на SE.
- **Анимация:**
  1. Экран проигрыша: один живой элемент.
  2. Одна пульсация в списках заданий и дорожек.
  3. `scenePhase` и `onScreen` для `SmallGroupPulse`, `BoosterModeHighlight`, `codePedestal`.
  4. Убрать кодовое мерцание рамок.
  5. Проверить фоны на Pro Max.
- **Game feel:**
  1. `RewardBurst` и прыжок плитки при «Забрать» на полноэкранных страницах.
  2. Press-state на всех плитках.
  3. Полёт в шапку страницы вместо подавления.
  4. Пружинная галочка.
  5. Звук по полутонам при серии.
- **Дофамин:**
  1. «Забрать всё (N)» с эскалацией и итоговой плашкой.
  2. Полоса сундука 7/10 и «ещё 2 уровня — сундук!».
  3. Гарантированная награда в первое действие ивента.
  4. Видимые цели в раскопках.
  5. Галочка «получено» с пружиной в достижениях.

## Общий топ-10 группы

1. **MAJOR · CODE** — VIP на SE: кнопка триала и цена после триала на виду, без прокрутки (риск 3.1.2).
2. **MAJOR · ART + CODE** — 4 легендарные рамки и постамента на продаже и «Золотая семья» из IAP рисуются кодом. Сейчас `sellable=false`, потом арт A1–A5.
3. **MAJOR · CODE** — «Забрать» на дорожках, в месячном пропуске, «Славе», достижениях: локальный выброс наград, прыжок плитки, полёт в шапку страницы.
4. **MAJOR · CODE/DESIGN** — «Забрать всё (N)» с эскалацией тона и итоговой плашкой.
5. **MAJOR · CODE** — экран проигрыша: один живой CTA вместо 4 циклов. В списках пульсирует только первый готовый элемент.
6. **MAJOR · CODE** — «+1» срезан рамкой на SE в заданиях дня. «Уровень 9» на орнаменте в «Славе» на SE.
7. **MAJOR · CODE** — «Тайны запасника»: цели видимы (светлый медальон, силуэт светлым).
8. **MINOR · CODE** — хвосты UI:
   - зачёркнутая цена в офере;
   - серые «Открыть $2.99», «Настройки» и «Следующая ступень»;
   - «Шансы»;
   - «$0.96 в / неделю»;
   - пустая рамка-иконка у недели VIP.
9. **MINOR · DESIGN** — экран победы: полоса сундука 7/10 и «ещё N уровней — сундук!».
10. **MINOR · CODE/процесс** — `scenePhase`/`onScreen` для `SmallGroupPulse`, `BoosterModeHighlight`, `codePedestal`. Переснять набор с `win` (iPhone 16), витриной, Золотым залом, открытием легендарки и Pro Max.
