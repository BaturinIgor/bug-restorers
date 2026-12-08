# Реклама: AdMob (монетизация) и Google Ads (закупка трафика)

Версия 1.0 · 7 декабря 2026 · игра **«Жуки-реставраторы»** (*Bug Restorers*), bundle id `com.<name>.bugrestorers`. Правила показа рекламы в игре описаны в `01-common-requirements.md` (раздел 4), события в `04-analytics-firebase.md`. Факты, которые могли измениться, проверены по источникам на дату документа. Ссылки даны прямо в тексте.

---

## 0. Сначала юридический вопрос: Россия, AdMob и Google Ads

| Факт | Что значит для нас | Источник |
|---|---|---|
| С 10.03.2022 Google не создаёт новые аккаунты AdSense/AdMob/Ad Manager для России | Аккаунт AdMob с платёжным профилем «Россия» открыть нельзя | [Google Publisher Policies: Regional Monetization Pause](https://support.google.com/publisherpolicies/answer/15766875) |
| С 12.08.2024 издатели из России не могут монетизироваться через AdSense, AdMob, Ad Manager | Существующий российский аккаунт тоже не принесёт денег | там же |
| С 22.01.2025 AdMob не показывает свою рекламу пользователям в России. Сторонние сети медиации в этом регионе настраиваются отдельно | Российские игроки рекламного дохода через AdMob не дадут | там же |
| С 01.04.2026 App Store в России не проводит новые покупки и IAP (только остаток на балансе Apple Account) | Российские игроки не принесут и IAP | [MacRumors](https://www.macrumors.com/2026/04/02/apple-turns-off-payments-in-russia/), [Apple Support 126891](https://support.apple.com/126891) |

**Что реально можно сделать (честно):**
1. **Платёжный профиль AdMob в стране, где у тебя законное резидентство или бизнес** (ВНЖ/ИП/компания в Казахстане, Армении, Грузии, Сербии и т.п.), с банковским счётом в той же стране. Страну профиля после создания поменять нельзя, поэтому выбирать её один раз.
2. **Публикация через издателя или партнёра** с аккаунтами AdMob и Apple в другой юрисдикции: договор на доходы (rev-share). Это легально и быстро, но ты делишь доход и зависишь от партнёра.
3. **Чего не делать:** указывать чужой адрес, «арендовать» аккаунт, платить за адрес у посредника. Google проверяет адрес PIN-кодом по почте и личность документами. При несоответствии аккаунт закрывают, а накопленный доход не выплачивают.

Тот же вопрос с **Google Ads (оплата закупки)**: нужна карта и страна выставления счетов вне РФ. Российские карты не принимаются.

Минимальная механика выплат AdMob (по справке AdMob, проверь в своём аккаунте): PIN-верификация адреса после $10 дохода, выплата раз в месяц при балансе ≥ порога (обычно $100), банковским переводом. В разделе Payments → Settings заполни налоговую информацию США (W-8BEN для физлица, W-8BEN-E для компании), иначе удержат до 30% с дохода от рекламодателей из США.

---

# Часть A. Монетизация в AdMob

## A1. Чек-лист создания аккаунта
- [ ] Отдельный Google-аккаунт для бизнеса (не личная почта), включена 2FA.
- [ ] https://admob.google.com → Sign up → страна и часовой пояс **твоей законной юрисдикции** (раздел 0), валюта USD.
- [ ] Payments → создать платёжный профиль (Individual/Business), указать адрес для PIN.
- [ ] Payments → Manage settings → налоговая информация США.
- [ ] Settings → Account access: при необходимости добавить второго пользователя (не обязательно).

## A2. Регистрация приложения
1. Apps → **Add app** → Platform **iOS** → «Is the app listed on a supported app store?» → **No** (пока не опубликовано).
2. App name: `Bug Restorers`. User metrics: **On**.
3. Получишь **App ID** вида `ca-app-pub-XXXXXXXXXXXXXXXX~YYYYYYYYYY`.
4. После публикации в App Store: App settings → **Link to app store** → найти по названию или App Store ID. Без привязки не заработают app-ads.txt и полный спрос рекламодателей.
5. App settings → **Link to Firebase**: выбрать проект `bug-restorers` (тот же, что в `04-analytics-firebase.md`). После привязки Firebase сам логирует `ad_impression` с доходом ([Firebase: Measure ad revenue](https://firebase.google.com/docs/analytics/measure-ad-revenue)).

> **Важно о дублях.** В `04-analytics-firebase.md` `ad_impression` логируется вручную из `paidEventHandler`. После привязки AdMob ↔ Firebase то же событие придёт автоматически, и доход посчитается дважды (это сломает ROAS в Google Ads). Решение: в `AdsService` отключить ручной `ad_impression` для AdMob (оставить ручной лог под именем `ad_revenue_paid` для своей отладки). Проверка: в DebugView на один показ должен приходить ровно один `ad_impression`.

## A3. Рекламные блоки (Ad units)
Apps → Bug Restorers → **Ad units → Add ad unit**.

| Параметр | Rewarded | Interstitial |
|---|---|---|
| Формат | Rewarded | Interstitial |
| Ad unit name | `rewarded_main` | `inter_main` |
| Reward settings | Amount `1`, Item `reward` (реальная награда задаётся в игре по `placement`). Включить **Server-side verification**: не нужно (нет сервера) | — |
| Ad type | Video + Interactive + Display (все) | Video + Display (все) |
| Frequency capping | выкл. (частоту держим в коде через RC) | выкл. (кулдаун 240 с в коде) |
| eCPM floor (Advanced settings) | **Google optimized → All prices** на мягком запуске | то же |

Один блок на формат достаточно. Плейсменты (`continue`, `life`, `double_reward`, `ladder`, `second_pack`) различаем параметром `placement` в аналитике, а не отдельными блоками. Это проще для медиации позже.

## A4. Куда вставить ID в коде

**Info.plist** (таргет `BugRestorers`):

```xml
<key>GADApplicationIdentifier</key>
<string>ca-app-pub-XXXXXXXXXXXXXXXX~YYYYYYYYYY</string>

<key>NSUserTrackingUsageDescription</key>
<string>Your data will be used to show you more relevant ads and keep the game free.</string>

<key>SKAdNetworkItems</key>
<array>
  <dict><key>SKAdNetworkIdentifier</key><string>cstr6suwn9.skadnetwork</string></dict>
  <!-- + полный список сторонних покупателей Google -->
</array>
```

- `NSUserTrackingUsageDescription` переводится в `InfoPlist.xcstrings` (ru: «Данные помогут показывать более подходящую рекламу, а игра останется бесплатной.»).
- `SKAdNetworkItems`: `cstr6suwn9.skadnetwork` (Google) обязателен. Полный актуальный список сторонних покупателей скопируй с [AdMob: 3p SKAdNetwork IDs](https://developers.google.com/admob/ios/3p-skadnetworks) (кнопка Copy XML). При подключении медиации добавь ID каждой сети из её документации ([AdMob: iOS privacy strategies](https://developers.google.com/admob/ios/ios14)).

**`GameCore/AdsService.swift`**:

```swift
struct AdUnitIDs {
    #if DEBUG
    // Тестовые блоки Google: можно кликать, денег нет, бана нет
    static let rewarded     = "ca-app-pub-3940256099942544/1712485313"
    static let interstitial = "ca-app-pub-3940256099942544/4411468910"
    #else
    static let rewarded     = "ca-app-pub-XXXXXXXXXXXXXXXX/RRRRRRRRRR" // rewarded_main
    static let interstitial = "ca-app-pub-XXXXXXXXXXXXXXXX/IIIIIIIIII" // inter_main
    #endif
}
```

В Debug-сборке `GADApplicationIdentifier` можно оставить боевым: при тестовых блоках трафик не засчитывается. Для полностью тестовой сборки есть тестовый App ID `ca-app-pub-3940256099942544~1458002511`.

## A5. Тестовые устройства
- **Никогда** не кликай по боевой рекламе на своём телефоне: это главная причина блокировки новых аккаунтов.
- AdMob → Settings → **Test devices → Add test device**: платформа iOS, IDFA устройства (виден в логе SDK при первом запросе: `To get test ads on this device, set: ... testDeviceIdentifiers = @[ @"..." ]`).
- В коде для Debug: `MobileAds.shared.requestConfiguration.testDeviceIdentifiers = ["<hash>"]`. Симулятор считается тестовым автоматически.
- На тестовом устройстве на боевых блоках показывается метка «Test Ad». Если метки нет, клики запрещены.

## A6. Privacy & messaging (UMP)
AdMob → **Privacy & messaging**.

| Сообщение | Зачем | Настройки |
|---|---|---|
| **European regulations (GDPR)** | Обязательно для ЕЭЗ/UK/Швейцарии (Нидерланды на мягком запуске!) | Languages: English, Russian. Privacy policy URL (раздел 06). Кнопки: Consent, Do not consent, Manage options. «Close (do not consent)» включить. Партнёры: Commonly used ad partners |
| **US state regulations** | Законы штатов США (CCPA и др.) | Включить, стандартный текст. Даёт кнопку «Do not sell or share» в Privacy options |
| **IDFA explainer** | Экран-пояснение перед системным ATT | См. ниже, выбери вариант |

**IDFA explainer: два варианта.**
- **(а) Через UMP.** Создать сообщение IDFA explainer. Оно покажется в `ConsentForm.loadAndPresentIfRequired` **при первом запуске**, сразу за ним системный ATT. Google предупреждает, что такое сообщение получают все пользователи приложения ([AdMob: iOS privacy strategies](https://developers.google.com/admob/ios/ios14)).
- **(б) Свой экран после 3-го уровня (по нашему требованию из раздела 9 общего документа).** UMP-сообщение IDFA не создаём. После 3-го уровня показываем свой экран «Почему мы спрашиваем» и вызываем `ATTrackingManager.requestTrackingAuthorization`. **Рекомендую (б):** игрок сначала видит ценность игры, и процент согласий выше.

**Порядок вызовов в `ConsentService`** ([AdMob: Set up UMP SDK](https://developers.google.com/admob/ios/privacy)):
1. Каждый запуск: `ConsentInformation.shared.requestConsentInfoUpdate(with:)`.
2. `try await ConsentForm.loadAndPresentIfRequired(from:)`.
3. Только если `ConsentInformation.shared.canRequestAds == true`: `MobileAds.shared.start()` и загрузка рекламы.
4. В `settings` показывать кнопку «Настройки конфиденциальности», если `privacyOptionsRequirementStatus == .required`, по нажатию `ConsentForm.presentPrivacyOptionsForm(from:)`.
5. Передать согласие в Firebase (Consent Mode v2): `Analytics.setConsent([.adStorage:…, .analyticsStorage:…, .adUserData:…, .adPersonalization:…])`. Без этого конверсии из Нидерландов в Google Ads будут неполными.
6. Тест: `DebugSettings.testDeviceIdentifiers = ["<hash>"]`, `geography = .EEA`; сброс `ConsentInformation.shared.reset()`. Обе вещи только в `#if DEBUG`.

## A7. app-ads.txt на GitHub Pages (бесплатно)
AdMob проверяет файл **в корне домена**, указанного в поле **Marketing URL** карточки App Store ([AdMob: app-ads.txt](https://support.google.com/admob/answer/9363762)). Поддомен проверяется на один уровень вверх, `www.` отбрасывается.

1. GitHub → новый репозиторий **`<username>.github.io`** (именно так, это даёт корень домена `https://<username>.github.io/`).
2. Положить в корень:
   - `index.html`: лендинг игры (название, 3 скриншота, ссылка на App Store, email поддержки).
   - `privacy.html`: политика конфиденциальности (шаблон в `06-app-store-connect.md`).
   - `support.html`: FAQ и email.
   - `app-ads.txt`: одна строка (точный текст возьми в AdMob → Apps → View all apps → **app-ads.txt → How to set up**):
     ```
     google.com, pub-XXXXXXXXXXXXXXXX, DIRECT, f08c47fec0942fa0
     ```
     `pub-…` = твой Publisher ID (Account → Settings), `f08c47fec0942fa0` = ID Google в реестре TAG. Строчные буквы, без пробелов в начале, кодировка UTF-8, обычный `.txt`.
3. Settings → Pages → Deploy from branch `main` / root. Проверить в браузере: `https://<username>.github.io/app-ads.txt` открывается как текст.
4. В App Store Connect → Marketing URL = `https://<username>.github.io/`.
5. После публикации и привязки приложения в AdMob: app-ads.txt → **Check for updates**. Статус обновляется до 24 ч.
6. При добавлении медиации дописать строки каждой сети (их даёт кабинет сети).

> Проектный сайт вида `<username>.github.io/bugrestorers/` тоже сработает только если `app-ads.txt` лежит в корне `<username>.github.io`. Поэтому сразу делаем user-site. Альтернатива: свой домен (~$10/год) или Firebase Hosting.

## A8. Медиация: когда подключать
**На мягком запуске не подключаем.** AdMob с Google bidding даёт достаточный fill, а каждая сеть добавляет SDK (+3–10 МБ), SKAdNetwork ID, строки app-ads.txt и пункты в privacy label.

| Сигнал | Действие |
|---|---|
| Рекламный доход ≥ $50/день **или** ≥ 20 тыс. показов rewarded в день | Подключить через **AdMob Mediation → bidding**: 1) AppLovin, 2) Liftoff Monetize (Vungle), 3) Unity Ads. По одной сети за раз, A/B через AdMob Mediation groups (A/B test) 14 дней |
| Fill rewarded < 90% в tier-1 | Добавить сеть, даже если доход ниже порога |
| eCPM rewarded US < $8 при fill > 95% | Тестировать floors (ниже) |

Ориентиры из общего документа: eCPM rewarded по рынку ~$3 (средний мир), US намного выше. Свои цифры смотри в AdMob → Reports → Country × Format.

**eCPM floors.** Ad unit → Advanced settings → eCPM floor:
- Старт: **Google optimized: All prices** (максимум fill).
- Через 4 недели при fill > 95%: A/B через **Mediation groups → A/B test** с **Google optimized: Medium** на группе tier-1. Решение по ARPDAU (не по eCPM!).
- Ручной floor не ставить без медиации: падение fill съест прирост eCPM.

**Fill rate и match rate.** Reports → Ad unit: смотреть `Match rate` (≥ 90% норма), `Show rate` (показали / загрузили). Низкий show rate = грузим рекламу и не показываем: снизить предзагрузку interstitial (грузить после уровня 14, а не на старте).

## A9. Политики: как не получить бан
| Правило | Как у нас |
|---|---|
| Нельзя поощрять клики («нажми на рекламу») | Тексты кнопок: «Смотреть видео: +1 жизнь». Никаких «кликни» |
| Rewarded только по выбору игрока, награда названа **до** просмотра | Кнопки с иконкой видео и наградой. Никаких автозапусков. Отказ без штрафа |
| Нельзя вызывать rewarded как обязательный шаг прогресса | Обучение и уровни проходятся без видео |
| Interstitial не при запуске/выходе из приложения, не во время игры, не неожиданно | Только после победы и при переходе на карту, кулдаун 240 с, с уровня 25 |
| Нельзя размещать рекламу рядом с кнопками, провоцировать случайные нажатия | Interstitial полноэкранный, кнопка «Дальше» появляется после закрытия |
| Не накручивать собственные показы/клики | Тестовые устройства + тестовые блоки в Debug |
| Ограничение контента рекламы | Blocking controls → Content → **Max ad content rating: PG** (игра 9+). Блокировать категории «Gambling», «Dating», «Get rich quick» |
| Детская аудитория | Игра **не** для детей: в AdMob не включать «child-directed treatment». В App Store не выбирать категорию Kids |

---

# Часть B. Закупка трафика: Google Ads App campaign

## B1. Предусловия (до первого доллара)
- [ ] Приложение опубликовано в App Store (мягкий запуск: Канада, Филиппины, Нидерланды).
- [ ] Аккаунт Google Ads: страна и валюта плательщика вне РФ (раздел 0). Режим **Expert mode** (не Smart).
- [ ] Firebase/GA4 ↔ Google Ads: Firebase → Project settings → Integrations → Google Ads → Link. В Google Ads: Tools → Data manager → Google Analytics (GA4) & Firebase → Link ([Google Ads: GA4 для App campaigns](https://support.google.com/google-ads/answer/13812987)).
- [ ] Firebase SDK свежий: Google рекомендует для iOS **v12.12.1+** ([Google Ads: iOS best practices](https://support.google.com/google-ads/answer/10384955)). On-device conversion measurement (вариант «event data») включается по умолчанию в свежем SDK после привязки GA4 к Google Ads. Вариант «first-party data» нам не подходит (нет логина/email). Event data **не работает в ЕЭЗ, UK, Швейцарии** ([Google Ads: on-device measurement](https://support.google.com/google-ads/answer/12119136)).
- [ ] В GA4 отмечены key events (из `04-analytics-firebase.md`): `tutorial_complete`, `level_10_reached`, `purchase`. `ad_impression` для ROAS по рекламному доходу.
- [ ] Google Ads → Goals → Conversions → **+ New conversion action → App → Google Analytics 4 properties (Firebase)** → импорт: `first_open` (установка), `tutorial_complete`, `level_10_reached`, `purchase`, `ad_impression`.
- [ ] Для `purchase` и `ad_impression`: Value = «Use the value from the event». Для остальных: без ценности. Конверсионное окно 7 дней (ROAS D7).
- [ ] SKAdNetwork: в GA4 → Admin → Data streams → iOS → **SKAdNetwork conversion value schema** включить, внести наши key events ([Google Ads: GA4 для App campaigns](https://support.google.com/google-ads/answer/13812987)).
- [ ] ATT-запрос и UMP работают (A6), согласие передаётся в Firebase (Consent Mode).
- [ ] Ассеты готовы (B5).

## B2. Тип кампании и прогрессия ставок
**Сейчас: App promotion → App installs (ACi).** App engagement (ACe) позже: она для возврата уже установивших и требует deep links (Universal Links), а их в MVP нет.

Не больше **8 iOS App campaigns** в аккаунте ([Google Ads: iOS best practices](https://support.google.com/google-ads/answer/10384955)). Мы делаем по одной кампании на страну, итого 3.

| Этап | Цель / стратегия | Когда переходить дальше | Комментарий |
|---|---|---|---|
| 1 | **Install volume** («Maximize conversions», без tCPI) | ~100 установок в кампании и прошло 7 дней | Учимся, собираем CPI-базу |
| 2 | **tCPI** = фактический CPI этапа 1 × 1.0–1.2 | ≥ 30 событий `level_10_reached` в неделю | Google советует бюджет ≥ 50× tCPI ([Best practices](https://support.google.com/google-ads/answer/14104492)): при tCPI $1.5 это $75/день. Нам это не по карману, поэтому этап 2 можно пропустить |
| 3 | **In-app actions → tCPA на `level_10_reached`** | ≥ 10 покупок/день или стабильный доход от рекламы | Бюджет ≥ 10× tCPA. Ставка для iOS ≈ на 20% выше наблюдаемого CPA ([Google Ads: bid strategies](https://support.google.com/google-ads/answer/12073727)). Это главный рабочий режим для нас |
| 4 | **tROAS** (purchase + ad_impression) | Только при масштабировании | Требует объёма покупок, недостижимого на мягком запуске. Стартовый tROAS = фактический ROAS D7 сравнимой кампании |

Правила обучения: не менять ставку и бюджет чаще раза в 5–7 дней и не больше чем на 20% за раз. Изменения до первых 100 конверсий сбивают обучение ([Best practices](https://support.google.com/google-ads/answer/14104492)).

## B3. Бюджет и гео (мягкий запуск)
Общий лимит мягкого запуска по `01-common-requirements.md`: **$300–500**.

| Кампания | Гео | Язык | Бюджет/день | Зачем | Ориентир CPI iOS (наша оценка, не источник) |
|---|---|---|---|---|---|
| `BR_iOS_CA_installs` | Канада | English, French | $20 | tier-1 прокси США: IAP, ROAS | $2–4 |
| `BR_iOS_PH_installs` | Филиппины | English | $10 | дёшево: retention, воронка уровней | $0.3–0.8 |
| `BR_iOS_NL_installs` | Нидерланды | English, Dutch | $10 | ЕС: проверка UMP/consent, eCPM Европы | $1.5–3 |

Итого $40/день ≈ 10–12 дней = ~$450. Филиппины запускаем первыми (3 дня, проверка аналитики), затем CA и NL.

## B4. iOS-специфика: что видно и что нет
| Источник данных | Что даёт | Ограничение |
|---|---|---|
| **ATT-согласие** (обычно 20–40% согласий) | Точная атрибуция по IDFA для согласившихся | Без согласия IDFA нет |
| **SKAdNetwork** | Установки и (по схеме значений) ранние события, без привязки к пользователю | Задержка 24–72 ч, агрегировано. Видно в Google Ads в колонках «SKAdNetwork conversions» |
| **On-device conversion measurement** (event data) | Дополнительно атрибутирует конверсии без IDFA | Не работает в ЕЭЗ/UK/CH ([источник](https://support.google.com/google-ads/answer/12119136)): Нидерланды измеряются хуже |
| **Моделирование Google** | Дорисовывает часть конверсий | Цифры «Conversions» в Google Ads всегда немного оптимистичнее Firebase |

Вывод: **решения принимаем по Firebase/BigQuery** (когорта по `install_cohort_week` × страна), Google Ads используем для CPI и CTR.

## B5. Ассеты

### Текст (English)
| # | Headline (≤ 30) | Длина |
|---|---|---|
| 1 | Hungry Bugs, Hidden Art | 23 |
| 2 | Restore Famous Paintings | 24 |
| 3 | Feed the Bugs, Reveal Art | 25 |
| 4 | A Satisfying Art Puzzle | 23 |
| 5 | Clean the Grime, Find the Art | 29 |

| # | Description (≤ 90) | Длина |
|---|---|---|
| 1 | Tap the grime and watch hungry bugs munch it away to uncover a hidden masterpiece. | 82 |
| 2 | Each bug eats its own way: rows, columns, diagonals. Plan smart and save your moves. | 84 |
| 3 | 200 levels, 50 famous paintings and collectible bug cards. Free to play, works offline. | 87 |
| 4 | Satisfying crunch, clean pixels and a whole museum to fill. Relax or chase 3 stars. | 83 |
| 5 | From Van Gogh to Hokusai: restore each painting fragment by fragment, then share it. | 84 |

Лимиты: до 5 headlines ≤ 30 символов, до 5 descriptions ≤ 90 ([Google Ads: asset types](https://support.google.com/google-ads/answer/9948381)).

### Изображения
| Соотношение | Рекомендуемый размер | Минимум | Что на картинке |
|---|---|---|---|
| 1:1 | 1200×1200 | 200×200 | Поле: половина «Звёздной ночи» под грязью, жук посередине ряда |
| 1.91:1 | 1200×628 | 600×314 | До/после: грязная и чистая «Большая волна» + лого |
| 4:5 | 1200×1500 | 320×400 | Экран игры с панелью отряда и надписью «Ням!» |

JPG/PNG, ≤ 5 МБ ([источник](https://support.google.com/google-ads/answer/9948381)). Сделай 2–3 варианта каждого соотношения. Без мелкого текста, без эмодзи.

### Видео
Видео загружаются на YouTube (можно «по ссылке», unlisted), ориентации landscape, portrait, square ([источник](https://support.google.com/google-ads/answer/9948381)). План: **3 портретных 9:16 (1080×1920), 15–30 с**, + 1 квадратная 1:1 и 1 горизонтальная 16:9 нарезка из лучшего. Звук: хруст + музыка CC0, субтитры вшиты. Первые 2 секунды без логотипа.

**Сценарий 1. «Под грязью… Мона Лиза?» (20 с)**
| Время | Кадр | Текст на экране |
|---|---|---|
| 0–2 | Крупно: поле полностью в мху и саже. Палец тапает | «What's under the grime?» |
| 2–8 | Муравей пробегает ряд, хруст с растущим тоном, пиксели проступают. Ещё 2 хода (усач, пчела) | — |
| 8–12 | Гусеница съедает огромное пятно, надпись в игре «Обжора!», вибрация-тряска | «One bug. 14 tiles.» |
| 12–16 | Последняя клетка, камера отъезжает: Мона Лиза в раме | «Restored.» |
| 16–20 | Экран стора: иконка, «Free» | «Bug Restorers. Hungry bugs. Hidden masterpieces.» |

**Сценарий 2. «Только 3 хода» (fail-хук, 25 с)**
| Время | Кадр | Текст |
|---|---|---|
| 0–3 | Поле 7×7, счётчик «Moves: 3». Палец «ошибается»: выбирает не тот цвет, жук съедает 2 клетки | «Only 3 moves left…» |
| 3–8 | Пауза, грязи много, игрок «думает» (стрелки-подсказки) | «Which bug would you pick?» |
| 8–18 | Правильная последовательность: пчела по диагонали → гусеница → муравей. Каждый ход большой кусок. Проступает «Звёздная ночь» | — |
| 18–25 | Полная картина, 3 звезды, CTA | «Can you do it in 3? Play free.» |

**Сценарий 3. «Таймлапс музея» (30 с, ASMR)**
| Время | Кадр | Текст |
|---|---|---|
| 0–2 | Звук хруста в тишине, чёрный экран, затем ряд грязи исчезает | «Turn the sound on» |
| 2–20 | Ускоренная склейка 4 фрагментов «Большой волны», 2–3 хода на фрагмент, каждый фрагмент с новым жуком | Названия жуков: «Ant», «Bee», «Caterpillar» |
| 20–26 | Галерея: зал «Japan» заполняется картинами | «50 masterpieces to restore» |
| 26–30 | Иконка + CTA | «Bug Restorers. Free on the App Store» |

Видео делаем записью экрана реальной игры (TestFlight-сборка, Xcode → запись симулятора 60 fps → монтаж в CapCut). Нельзя показывать то, чего в игре нет: это нарушение правил Google Ads о вводящей в заблуждение рекламе.

## B6. Как читать результаты
Ежедневно (5 мин) в Google Ads: Impressions, CTR, Installs, CPI, Cost/conv. (`level_10_reached`). Раз в неделю в Firebase/BigQuery по когорте установок с кампаний (UTM недоступен на iOS, смотри страну + неделю + `first_open` source `google`):

| Метрика | Формула | Где |
|---|---|---|
| CPI | Spend / Installs | Google Ads |
| D1 / D7 | Retention cohort | Firebase → Retention, фильтр по стране |
| ROAS D7 | (IAP net 70% + ad revenue) за 7 дней когорты / Spend когорты | BigQuery (`purchase.value` × 0.7 + `ad_impression.value`) |
| CPA L10 | Spend / `level_10_reached` | Google Ads + Firebase |
| CTR | Clicks / Impressions | Google Ads, по ассетам (Asset report: Low/Good/Best) |

## B7. Правила kill / scale
Решения принимаем, когда в кампании **≥ 100 установок или 7 дней**, смотря что раньше.

| Условие | Действие |
|---|---|
| CTR < 1% после 5000 показов | Заменить худшие видео (Asset report: «Low»). Перезапуск ассетов, не кампании |
| CPI > 2× ориентира B3 и D1 < 30% | **Kill** кампанию в этой стране |
| D1 < 30% во всех странах | Стоп всех кампаний: проблема в продукте (обучение, уровни 1–10), а не в трафике |
| D1 ≥ 35%, D7 ≥ 12%, ROAS D7 < 15% | Не масштабировать. Работать над монетизацией (офферы, лестница, interstitial-уровень через A/B) |
| ROAS D7 15–30% | Держать бюджет, перейти на tCPA `level_10_reached` |
| **ROAS D7 ≥ 30%** и D7 ≥ 12% | **Scale**: +20% бюджета раз в 4–5 дней, добавить США/UK/AU отдельными кампаниями |
| ROAS D7 ≥ 30% две недели подряд на $100+/день | Переход на tROAS |

## B8. Органика: TikTok / YouTube Shorts / Reels
**Ритм:** 3 ролика в день, 6 недель до релиза и 6 после (из `01-common-requirements.md`). Один и тот же ролик заливаем на все 3 площадки. 9:16, 7–20 с, хук в первую секунду, без логотипа в начале, звук хруста громко.

**Конвейер:** раз в неделю записать 30–40 «чистых» прохождений (симулятор), за 1 вечер смонтировать 21 ролик по шаблонам ниже. Хэштеги: `#satisfying #puzzle #art #asmr #mobilegame #oddlysatisfying`. Метрики: досмотр ≥ 60%, сохранения, комментарии «название?».

**10 хуков:**
1. «Guess the painting before the bugs finish.» (угадайка, ответ в конце)
2. «This museum hired bugs to clean its paintings.»
3. «Only 1 move left. Which bug?» (опрос в комментариях)
4. «The most satisfying 10 seconds of your day» + полный ASMR без музыки
5. «Van Gogh, but covered in 200 years of grime»
6. «Ranking bugs by how much they eat» (муравей → гусеница)
7. «I failed this level 6 times. Here's the trick.»
8. «POV: you're an art restorer with tiny helpers»
9. «Before / after in 15 seconds»: сплит-экран, слева грязный фрагмент, справа он же чистый, жуки «доедают» середину
10. «Daily puzzle: can you beat par 7?» (ежедневная головоломка, ответ завтра)

## B9. Тест CTR до продакшена ($100)
App campaign для iOS невозможна без приложения в сторе, а «предрегистрация» (pre-registration) в Google Ads есть **только для Android** ([Google Ads: bid strategies](https://support.google.com/google-ads/answer/12073727)). Поэтому тест делаем так:

| Шаг | Что |
|---|---|
| 1 | Лендинг на GitHub Pages: видео, 1 кнопка «Notify me at launch» (форма Google Forms, только email) |
| 2 | 3 видео (сценарии B5) из HTML-прототипа или ранней сборки |
| 3 | Google Ads → **Demand Gen** (или YouTube Video, цель Website traffic) → гео США+Канада, iOS-устройства, 18–55 → $100 на 5–7 дней ($15–20/день). Альтернатива: TikTok Ads, цель Traffic |
| 4 | Каждое видео отдельной группой/объявлением, равный бюджет |
| 5 | Метрики: CTR, CPC, % досмотра 50%, конверсия лендинга в email |

**Критерий успеха** (адаптированный к трафику на сайт, т.к. ориентир CTR 1.5% из общего документа для App campaign): CTR лучшего видео ≥ 1.0% в Demand Gen / ≥ 1.5% в TikTok, CPC ≤ $0.40, конверсия в email ≥ 10%. Победивший креатив идёт первым в App campaign на мягком запуске.
