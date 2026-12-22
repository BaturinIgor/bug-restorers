# App Store Connect: аккаунт, приложение, метаданные, Game Center, приватность

Версия 1.1 · 8 декабря 2026 (кристаллы, VIP-подписка, пропуски) · игра **«Жуки-реставраторы»** (*Bug Restorers*), bundle id `com.<name>.bugrestorers`. Связано с `01-common-requirements.md` (IAP 3.5, лутбоксы 5.1, Game Center 7, риск 1.4), `04-analytics-firebase.md`, `05-ads-admob-googleads.md`. Ссылки на источники даны прямо в тексте.

---

## 1. Apple Developer Program: что реально для жителя России (декабрь 2026)

### 1.1 Факты
| Факт | Источник |
|---|---|
| С 01.04.2026 в российском App Store не работают новые покупки, IAP и продления (только остаток на балансе Apple Account). Оплата через мобильного оператора отключена | [Apple Support 126891](https://support.apple.com/126891), [MacRumors](https://www.macrumors.com/2026/04/02/apple-turns-off-payments-in-russia/) |
| Оплатить членство $99 (8 990 ₽) с российского Apple Account в конце 2026 почти невозможно: веб-заказы отменяются без списания, карты не принимаются, баланс Apple Account для Developer Program не подходит. Поддержка Apple не помогает | [Apple Developer Forums 850823](https://developer.apple.com/forums/thread/850823), [826747](https://developer.apple.com/forums/thread/826747) |
| Членству «на базе РФ» поддержка Apple отвечает: платные приложения и IAP распространять нельзя «due to applicable sanctions», Paid Applications Agreement недоступен | [Forums 849726](https://developer.apple.com/forums/thread/849726) |
| Гражданин РФ, живущий вне РФ, с компанией в США (LLC + EIN) месяцами ждёт проверки (санкционный скрининг) | [Forums 813530](https://developer.apple.com/forums/thread/813530) |
| Аккаунты российских разработчиков блокируют после запроса документов о бенефициарах, иногда спустя долгую «паузу» | [iPhones.ru, 12.02.2026](https://www.iphones.ru/iNotes/blokirovki-akkauntov-razrabotchikov-iz-rossii-stali-normoy-chto-proishodit-s-app-store) |
| Для распространения в ЕС (Нидерланды на мягком запуске) нужен статус «trader» по DSA. Адрес, телефон и email продавца показываются в карточке приложения в ЕС | [Apple Developer News](https://developer.apple.com/news/?id=einwn76m), [MacRumors](https://www.macrumors.com/2024/10/17/developers-eu-app-store-trader-requirements) |

**Вывод:** наша модель (IAP + реклама) **не работает на аккаунте с российским резидентством**, даже если удастся оплатить $99.

### 1.2 Пути (от надёжного к рискованному)
| # | Путь | Что нужно | Плюсы | Минусы / риски |
|---|---|---|---|---|
| A | **Individual-аккаунт как законный резидент другой страны** (Казахстан, Армения, Грузия, Сербия и т.п.) | ВНЖ/резидентство, местный адрес, местная банковская карта и счёт, Apple Account с регионом этой страны, паспорт для проверки личности | $99/год, быстрее всего, выплаты на местный счёт | Нужен реальный переезд или резидентство. Возможна долгая проверка из-за гражданства РФ. В ЕС-карточке будет твой адрес (DSA) |
| B | **Organization-аккаунт на компанию вне РФ** (ИП/ТОО в Казахстане, ИП в Армении/Грузии, DOO в Сербии, LLC в США) | Юрлицо, D-U-N-S (бесплатно), сайт компании, рабочий email на домене, банк компании, документы о владельце | В ЕС показывается адрес компании, а не личный. Масштабируется | Регистрация и бухгалтерия $300–1500/год. Проверка бенефициара-гражданина РФ может занять месяцы ([813530](https://developer.apple.com/forums/thread/813530)) |
| C | **Издатель / партнёр** публикует игру со своего аккаунта | Договор: права на код и IP остаются у тебя, rev-share, доступ к App Store Connect (роль Developer/App Manager), отчёты | Старт без своей юрисдикции, можно за 1–2 недели | Делишь доход (обычно 30–50% у партнёра). Зависимость: игра и отзывы на чужом аккаунте. Нужен перенос (App Transfer) в договоре |
| D | Российский individual-аккаунт | — | Только для бесплатной игры без IAP и без AdMob | **Не подходит** для нашей модели |
| — | Чужой аккаунт «в аренду», подставной адрес, посредник оплачивает со своей карты | — | — | **Не делать:** нарушение Apple Developer Program License Agreement. Бан всех аккаунтов разработчика и удержание выплат |

**Рекомендация:** A или B, если ты уже живёшь или готов оформить резидентство за рубежом. Иначе C на мягкий запуск, с пунктом о переносе приложения на твой аккаунт позже. Деньги $99 тратить только когда есть иностранная карта и адрес той же страны.

### 1.3 Шаги регистрации (путь A/B)
1. Apple Account с регионом страны резидентства, 2FA, телефон.
2. (B) Получить D-U-N-S: https://developer.apple.com/enroll/duns-lookup/ (бесплатно, 5–14 дней).
3. Приложение **Apple Developer** на iPhone → Account → Enroll (Apple рекомендует именно его) или https://developer.apple.com/programs/enroll/.
4. Проверка личности/компании, оплата $99.
5. После одобрения: App Store Connect → Business → **Paid Applications Agreement** → банк (счёт в стране аккаунта), налоговые формы (W-8BEN для физлица / W-8BEN-E для компании), контакты.
6. Business → **Digital Services Act** → «I am a trader», ввести адрес, телефон, email (подтверждаются).

---

## 2. Certificates, Identifiers & Profiles
Подписание: Xcode → таргет → Signing & Capabilities → **Automatically manage signing**, Team = твоя команда. Xcode сам создаст сертификаты Apple Development / Apple Distribution и профили. Вручную ничего не нужно.

**Identifiers → + → App IDs → App:**
| Поле | Значение |
|---|---|
| Description | `Bug Restorers` |
| Bundle ID | Explicit: `com.<name>.bugrestorers` |

**Capabilities:**
| Capability | Включить | Где ещё |
|---|---|---|
| Game Center | Да | Xcode → + Capability → Game Center |
| In-App Purchase | Да (у explicit App ID включён по умолчанию) | Xcode → + Capability → In-App Purchase |
| iCloud | Да | Xcode → + Capability → iCloud → отметить только **Key-value storage** (контейнер CloudKit не нужен) |
| Push Notifications | **Нет** | Локальные уведомления (раздел 9.1 общего документа) работают без push |
| Sign in with Apple, Associated Domains, App Groups | Нет | Фаза 2 (Universal Links для обмена карточками) |

Info.plist: `ITSAppUsesNonExemptEncryption = NO` (только HTTPS через системные API), тогда не будет вопроса об экспортном контроле при каждой загрузке.

---

## 3. App Store Connect → Apps → «+» → New App
| Поле | Значение |
|---|---|
| Platforms | iOS |
| Name | `Bug Restorers: Art Puzzle` |
| Primary Language | English (U.S.) |
| Bundle ID | `com.<name>.bugrestorers` |
| SKU | `BUGRESTORERS001` |
| User Access | Full Access |

Затем App Information:
| Поле | Значение |
|---|---|
| Subtitle | см. 4 |
| Category | Primary: **Games → Puzzle**, Secondary: **Games → Casual** |
| Content Rights | «Does not contain, show, or access third-party content»: **No**, контент свой. Картины из public domain (автор умер > 70 лет назад) не считаются чужим контентом, но храни список источников (`content/paintings_sources.csv`) на случай вопроса ревью |
| Age Rating | см. 6 |
| License Agreement | Standard Apple EULA |
| Localizations | + Russian |

---

## 4. Метаданные (готово к вставке)

Лимиты: Name ≤ 30, Subtitle ≤ 30, Promotional text ≤ 170, Description ≤ 4000, Keywords ≤ 100 символов (через запятую, без пробелов, без слов из названия и подзаголовка). Длины ниже посчитаны.

### 4.1 English (U.S.)
| Поле | Текст | Длина |
|---|---|---|
| Name | Bug Restorers: Art Puzzle | 25 |
| Subtitle | Hungry bugs, hidden paintings | 29 |
| Promotional text | New: 50 famous paintings to restore. Pick the right bug, eat the grime in as few moves as possible and watch a masterpiece appear. | 130 |
| Keywords | `pixel,masterpiece,museum,restoration,cleaning,satisfying,logic,brain,gallery,famous,beetle,color` | 96 |

**Description:**
```
Hungry bugs. Hidden masterpieces.

Famous paintings are buried under moss, dust, soot and mold. Your team of tiny restorers is ready to eat it all. Pick a bug, tap the grime, and watch it munch a whole line in one satisfying crunch. Every cleared tile reveals a pixel of a real masterpiece.

EVERY BUG EATS ITS OWN WAY
- Ant: clears a row of one color
- Longhorn beetle: clears a column
- Bee: flies along the diagonals
- Caterpillar: devours a whole patch at once
- Scarab: eats in a cross
Charges are limited, so every move counts. Find the smartest order and earn 3 stars.

RESTORE A MUSEUM
- 50 world-famous paintings, 200 handcrafted levels
- Van Gogh, Vermeer, Hokusai, Monet, Rembrandt and more
- Fill 8 halls of your own gallery, from the Renaissance to Art Nouveau
- Learn a short story behind every painting

COLLECT BUG CARDS
- 108 bug cards in seasonal albums
- New looks and small bonuses for your squad
- Complete sets for big rewards

PLAY YOUR WAY
- Daily puzzle: same board for everyone, share your result
- Races, puzzle events and a seasonal pass
- Game Center leaderboards and achievements
- Short levels, perfect for a coffee break
- Works offline
- Color-blind mode with patterns on every grime type

Bug Restorers is free to play. It contains optional in-app purchases, including random card packs (the odds are shown in the game), and ads.

Privacy Policy: https://<username>.github.io/privacy.html
Terms of Use: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

**What's New (1.0):**
```
Welcome to Bug Restorers! 200 levels, 50 masterpieces and a squad of hungry bugs. Tell us what you think at <support email>.
```

### 4.2 Русский
| Поле | Текст | Длина |
|---|---|---|
| Name | Жуки-реставраторы: пазл | 23 |
| Subtitle | Голодные жуки, шедевры | 22 |
| Promotional text | 50 знаменитых картин ждут реставрации. Выбери жука, съешь грязь за минимум ходов и смотри, как проявляется шедевр. | 114 |
| Keywords | `пиксель,шедевр,музей,картина,реставрация,чистка,головоломка,логика,галерея,насекомые,релакс,арт` | 95 |

**Description:**
```
Голодные жуки. Спрятанные шедевры.

Знаменитые картины покрыты мхом, пылью, сажей и плесенью. Твоя команда крошечных реставраторов готова всё это съесть. Выбери жука, нажми на грязь и смотри, как он с хрустом съедает целый ряд. Каждая очищенная клетка открывает пиксель настоящего шедевра.

У КАЖДОГО ЖУКА СВОЙ СПОСОБ
- Муравей: съедает ряд одного цвета
- Усач: съедает столбец
- Пчела: летит по диагоналям
- Гусеница: съедает целое пятно сразу
- Скарабей: ест крестом
Зарядов мало, поэтому важен каждый ход. Найди лучший порядок и получи 3 звезды.

ОТРЕСТАВРИРУЙ МУЗЕЙ
- 50 знаменитых картин, 200 уровней
- Ван Гог, Вермеер, Хокусай, Моне, Рембрандт, Айвазовский, Шишкин и другие
- 8 залов собственной галереи: от Возрождения до модерна
- Короткая история о каждой картине

СОБИРАЙ КАРТОЧКИ ЖУКОВ
- 108 карточек в сезонных альбомах
- Новые облики и небольшие бонусы для отряда
- Большие награды за собранные сеты

ИГРАЙ ПО-СВОЕМУ
- Ежедневная головоломка: одно поле для всех, делись результатом
- Гонки, ивенты-мозаики и сезонная дорожка
- Таблицы рекордов и достижения Game Center
- Короткие уровни на 3–5 минут
- Работает без интернета
- Режим для дальтоников: у каждой грязи свой узор

Игра бесплатна. Есть необязательные встроенные покупки, в том числе паки со случайными карточками (шансы показаны в игре), и реклама.

Политика конфиденциальности: https://<username>.github.io/privacy.html
```

**Что нового (1.0):**
```
Добро пожаловать в «Жуков-реставраторов»! 200 уровней, 50 шедевров и отряд голодных жуков. Пиши нам: <email поддержки>.
```

### 4.3 URL
| Поле | Значение | Обязательно |
|---|---|---|
| Support URL | `https://<username>.github.io/support.html` (FAQ, email, «как удалить данные») | Да |
| Marketing URL | `https://<username>.github.io/` (**нужен для app-ads.txt**, см. `05`, A7) | Нет, но нам нужен |
| Privacy Policy URL | `https://<username>.github.io/privacy.html` (шаблон в разделе 14) | Да |
| Email поддержки | `dawnwell.app+bugrestorers@gmail.com` (общий ящик студии, игры различаются тегом после +) | — |
| Copyright | `2027 <Имя Фамилия или компания>` | Да |

---

## 5. Pricing and Availability
| Поле | Значение |
|---|---|
| Price | Free (Tier 0) |
| Availability (мягкий запуск) | Canada, Philippines, Netherlands |
| Availability (глобальный запуск) | Все страны, **кроме России** (IAP и AdMob там не работают, см. раздел 1 и `05`, раздел 0) и Беларуси. Русская локализация всё равно нужна: Казахстан, Армения, Грузия, Кыргызстан, Израиль, Германия, страны Балтии |
| Pre-orders | Можно включить за 2–4 недели до глобального запуска (дата релиза + страница для TikTok-ссылок) |
| App Distribution | Public, iPhone only. «Make available on Mac (Apple silicon)»: **выкл.** (UI под iPhone, без тестов). «Apple Vision Pro»: выкл. |
| Tax Category | App Store software (по умолчанию) |

---

## 6. Возрастной рейтинг (новая система 4+/9+/13+/16+/18+)
Apple перевела все приложения на новую систему. Ответы на новые вопросы обязательны с 31.01.2026 ([Apple: Age Rating Updates](https://developer.apple.com/support/upcoming-requirements/requirement-20260131a)). С 16.11.2026 добавлены вопросы «Shared Location» и «Dating and Relationships», обязательны с 12.01.2027 ([Apple Developer News](https://developer.apple.com/news/?id=yxkh08us)). Определения: [Age ratings values and definitions](https://developer.apple.com/help/app-store-connect/reference/age-ratings-values-and-definitions/).

| Раздел | Вопрос | Ответ |
|---|---|---|
| In-App Controls | Parental Controls | No |
| | Age Assurance | No |
| Capabilities | Unrestricted Web Access | No (политика открывается в `SFSafariViewController`, свободного браузера нет) |
| | User-Generated Content | No |
| | Social Media | No |
| | Messaging and Chat | No |
| | Shared Location | No |
| | Advertising | **Yes** (сам по себе оставляет 4+) |
| Mature Themes | Profanity or Crude Humor | None |
| | Horror/Fear Themes | None |
| | Alcohol, Tobacco, or Drug Use or References | None (проверь факты карточек и картин: «Завтрак гребцов» с вином. Если факт упоминает алкоголь, убери из текста) |
| | Dating and Relationships | No |
| Medical or Wellness | Medical or Treatment Information | None |
| | Health or Wellness Topics | No |
| Sexuality or Nudity | Mature or Suggestive Themes | None |
| | Sexual Content or Nudity | **None, при условии замены картин (см. ниже)**, иначе Infrequent → 13+ |
| | Graphic Sexual Content and Nudity | None |
| Violence | Cartoon or Fantasy Violence | None (жуки едят грязь) |
| | Realistic Violence | None (см. ниже про «Свободу, ведущую народ») |
| | Prolonged Graphic or Sadistic Violence | None |
| | Guns or Other Weapons | None |
| Chance-Based Activities | Gambling | No |
| | Simulated Gambling | No |
| | Contests | No (гонки с ботами без денежных призов) |
| | **Loot Boxes** | **Yes** (паки карточек продаются за IAP) |

**Итоговый рейтинг: 9+** (лутбоксы дают 9+; в Австралии **16+**) ([определения](https://developer.apple.com/help/app-store-connect/reference/age-ratings-values-and-definitions/)).

> **Риск по контенту (решить до ревью).** В стартовом списке картин (`02-bugs-requirements.md`, раздел 10) есть обнажённая натура: «Рождение Венеры», «Сад земных наслаждений», «Свобода, ведущая народ» (обнажённая грудь, тела убитых), «Купание красного коня» (обнажённый мальчик). Искусство здесь не исключение, ревью может засчитать «Sexual Content or Nudity: Infrequent» → **13+**, а «Свободу» ещё и как реалистичное насилие. Рекомендация: в версии 1.0 заменить эти 4 картины (например, на «Подсолнухи» второй вариант, «Мост Ватерлоо» Моне, «Аллея тополей» Ван Гога, «Грачи прилетели» Саврасова) и держать 9+. ЦА 25–55, поэтому 13+ допустим, если хочешь оставить оригиналы: тогда отвечай честно «Infrequent».

---

## 7. App Privacy (nutrition label)
App Store Connect → App Privacy → **Get Started** → «Do you or your third-party partners collect data from this app?» → **Yes**. Ниже ответы для Firebase Analytics + Crashlytics + Remote Config + AdMob + StoreKit 2 (без своего сервера, без логина). Основа: [AdMob data disclosure](https://developers.google.com/admob/ios/privacy/data-disclosure), [GA for Firebase disclosure](https://support.google.com/analytics/answer/10285841), [Firebase data collection](https://firebase.google.com/docs/ios/app-store-data-collection), [Apple: App privacy details](https://developer.apple.com/support/app-privacy-on-the-app-store).

Принцип: **консервативно**. Всё, что AdMob использует для рекламы при согласии ATT, отмечаем как Tracking. Лучше задекларировать больше, чем получить отказ.

| Категория → тип | Кто собирает | Purposes (отметить) | Linked to user | Used for tracking |
|---|---|---|---|---|
| **Identifiers → Device ID** | AdMob (IDFA при согласии ATT, IDFV), Firebase (app instance ID) | Third-Party Advertising, Analytics | **Yes** | **Yes** |
| Identifiers → User ID | — | — | не выбирать | — (своего ID нет; «ID игрока для поддержки» в настройках = случайный UUID, хранится только на устройстве. Если отправляешь его в Firebase как `setUserID`, выбери User ID: Analytics, Linked Yes, Tracking No) |
| **Purchases → Purchase History** | Firebase (`purchase`, StoreKit) | Analytics | No | No |
| **Location → Coarse Location** | AdMob (по IP), GA (по маскированному IP) | Third-Party Advertising, Analytics | No | **Yes** |
| **Usage Data → Product Interaction** | Firebase (события игры), AdMob (тапы, просмотры видео) | Analytics, Third-Party Advertising, App Functionality (Remote Config, A/B) | No | **Yes** |
| **Usage Data → Advertising Data** | AdMob (какие объявления видел) | Third-Party Advertising, Analytics | No | **Yes** |
| **Diagnostics → Crash Data** | Crashlytics, AdMob | App Functionality, Analytics | No | No |
| **Diagnostics → Performance Data** | Firebase, AdMob (время запуска, зависания) | App Functionality, Analytics | No | No |
| **Diagnostics → Other Diagnostic Data** | Crashlytics (логи-«хлебные крошки», custom keys) | App Functionality | No | No |
| Contact Info, Health, Financial Info, Contacts, User Content, Browsing/Search History, Sensitive Info | — | **не собираем** | — | — |

Итог в карточке: «Data Used to Track You»: Device ID, Coarse Location, Product Interaction, Advertising Data. «Data Not Linked to You»: остальное.

Связанные требования:
- `NSUserTrackingUsageDescription` в Info.plist, ATT-запрос до загрузки рекламы с IDFA (`05`, A4, A6). Если декларируешь Tracking, Apple требует ATT-запрос.
- `PrivacyInfo.xcprivacy` таргета: `NSPrivacyTracking = false` и **без** ключа `NSPrivacyTrackingDomains` (так прошло ревью Apple; `true` без доменов даёт ITMS-91064, а домены Google в манифесте iOS блокирует без согласия ATT, и ломается неперсонализированная реклама; наш код к трекинговым доменам не ходит). Трекинг при этом объявлен в карточке App Privacy и через ATT. `NSPrivacyCollectedDataTypes` = таблица выше, `NSPrivacyAccessedAPITypes`: `UserDefaults` (CA92.1), `FileTimestamp` (C617.1), если используются. Манифесты Firebase/AdMob идут внутри SPM-пакетов.
- Если включишь в GA4 «Google signals» или User-ID, пересмотри таблицу.

---

## 8. Встроенные покупки (IAP)
App Store Connect → приложение → Monetization → **In-App Purchases** (consumable / non-consumable) и **Subscriptions** (non-renewing отдельно не выделены: создаются в In-App Purchases, тип Non-Renewing Subscription). Product ID нельзя менять и переиспользовать после удаления.

Display name ≤ 30, description ≤ 45 символов. Review screenshot: скрин экрана `shop` с этим товаром (1320×2868 или любой iPhone-скрин), **Review notes** для каждого: «Available in Shop tab. No login required.»

| Reference name | Product ID | Тип | Цена (USD) | Name en / ru | Description en / ru |
|---|---|---|---|---|---|
| Starter Pack | `com.<name>.bugrestorers.starter_pack` | Consumable | 1.99 | Starter Pack / Стартовый набор | 2000 coins, 50 gems, boosters, rare pack / 2000 монет, 50 кристаллов, бустеры, пак |
| Coins S | `com.<name>.bugrestorers.coins_s` | Consumable | 0.99 | Handful of Coins / Горсть монет | 1,000 coins / 1000 монет |
| Near Miss | `com.<name>.bugrestorers.near_miss` | Consumable | 0.99 | So Close! / Почти! | Rescue + 1 ladybug / Спасение + 1 божья коровка (оффер после проигрыша, 1 раз в день) |
| Coins M | `com.<name>.bugrestorers.coins_m` | Consumable | 4.99 | Pouch of Coins / Мешочек монет | 6,000 coins / 6000 монет |
| Coins L | `com.<name>.bugrestorers.coins_l` | Consumable | 9.99 | Chest of Coins / Сундук монет | 14,000 coins / 14 000 монет |
| Coins XL | `com.<name>.bugrestorers.coins_xl` | Consumable | 19.99 | Treasury of Coins / Сокровищница | 32,000 coins / 32 000 монет |
| Rare Packs x3 | `com.<name>.bugrestorers.pack_rare` | Consumable | 2.99 | Rare Card Packs / Редкие паки | 3 rare packs of bug cards / 3 редких пака карточек жуков |
| No Ads | `com.<name>.bugrestorers.no_ads` | **Non-Consumable** | 4.99 | Remove Ads / Без рекламы | Removes interstitial ads forever / Навсегда убирает межуровневую рекламу |
| Event Pass | `com.<name>.bugrestorers.event_pass` | Consumable (1 сезон дорожки, 14 дней) | 4.99 | Golden Pass / Золотой пропуск | Gold track rewards for this season / Награды золотой дорожки сезона |
| Event Pass Platinum | `com.<name>.bugrestorers.event_pass_platinum` | Consumable (1 сезон) | 9.99 | Platinum Pass / Платиновый пропуск | Gold + platinum tracks, 5 tiers now / Золото + платина, сразу 5 ступеней |
| Event Pass Upgrade | `com.<name>.bugrestorers.event_pass_upgrade` | Consumable (1 сезон) | 4.99 | Platinum Upgrade / Улучшение до платины | Adds platinum track to Golden Pass / Платиновая дорожка к золотому |
| Monthly Pass | `com.<name>.bugrestorers.monthly_pass` | Consumable (1 цикл, 30 дней входа) | 4.99 | Monthly Pass Premium / Премиум месячного пропуска | Premium rewards for 30 login days / Премиум-награды на 30 дней входа |
| Gems XS | `com.<name>.bugrestorers.gems_xs` | Consumable | 0.99 | Gem Pinch / Щепотка кристаллов | 80 gems / 80 кристаллов |
| Gems S | `com.<name>.bugrestorers.gems_s` | Consumable | 4.99 | Gem Pouch / Мешочек кристаллов | 440 gems / 440 кристаллов |
| Gems M | `com.<name>.bugrestorers.gems_m` | Consumable | 9.99 | Gem Box / Шкатулка кристаллов | 930 gems / 930 кристаллов |
| Gems L | `com.<name>.bugrestorers.gems_l` | Consumable | 19.99 | Gem Chest / Сундук кристаллов | 1,950 gems / 1950 кристаллов |
| Gems XL | `com.<name>.bugrestorers.gems_xl` | Consumable | 49.99 | Gem Vault / Хранилище кристаллов | 5,000 gems / 5000 кристаллов |
| Gems XXL | `com.<name>.bugrestorers.gems_xxl` | Consumable | 99.99 | Gem Treasury / Сокровищница | 10,100 gems / 10 100 кристаллов |
| Lives 1h | `com.<name>.bugrestorers.lives_unlimited_1h` | Consumable | 0.99 | Unlimited Lives 1h / Безлимит жизней 1 ч | Play without losing lives for 1 hour / Играй 1 час без потери жизней |
| Greenhouse Kit | `com.<name>.bugrestorers.greenhouse_kit` | Consumable | 2.99 | Gardener's Kit / Набор садовника | 5 rare seeds and 90 nectar for the greenhouse / 5 редких семян и 90 нектара для теплицы (семена закрытых ярусов заменяются семенами лучшего открытого) |
| Board Rolls | `com.<name>.bugrestorers.board_rolls` | Consumable | 4.99 | Bag of Rolls / Мешок бросков | 100 dice rolls for the board event / 100 бросков кубика для игры на поле (продаётся только во время ивента-поля; без ивента начисляются 440 кристаллов) |
| Gem Piggy Bank | `com.<name>.bugrestorers.gem_piggy` | Consumable | 2.99 | Gem Piggy Bank / Копилка кристаллов | All the gems your level wins saved up / Все кристаллы, накопленные победами (каждая победа +2, за 3 звезды +3, максимум 120; покупка от 40; RC `gem_piggy`) |

Замечания:
- `event_pass`, `event_pass_platinum`, `event_pass_upgrade`, `monthly_pass`: **Consumable** «на текущий сезон / цикл» (решение 08.12, `01` раздел 15). Покупка сразу открывает линию в сохранении игрока; сохранение зеркалится в iCloud KVS, поэтому на другом устройстве с тем же Apple ID линия тоже открыта. Restore для consumable Apple не требует. Если сезона нет, покупка ждёт следующего; повторно купить уже открытую линию игра не даёт.
- Наборы кристаллов: в описании базовое количество; бонус «×2 за первую покупку» показывается только в игре (игрок получает не меньше описанного).
- `starter_pack` показывается 1 раз на 48 ч: это логика клиента, в ASC обычный consumable.
- Каждая покупка проходит ревью: первые IAP **отправлять вместе с версией 1.0** (Version → In-App Purchases → «+»).
- Restore Purchases: кнопка в `shop` (каждая вкладка), `settings` и на пейволле VIP обязательна (из-за `no_ads` и подписок).
- Цены: выбрать базовую страну United States, остальные страны пересчитаются автоматически.

### 8.1 Подписки: группа «Restorers Club»
App Store Connect → приложение → Monetization → **Subscriptions** → Subscription Groups → «+».

1. **Reference Name группы:** `Restorers Club`. **Localization группы** (App Store → Subscription Group Display Name, ≤ 75 симв.): en `Restorers Club`, ru `Клуб реставраторов`. App Name Display Options: «Use App Name».
2. Три подписки в **одной** группе (игрок может иметь только одну активную; переходы между ними: upgrade / downgrade / crossgrade):

| Уровень | Reference name | Product ID | Длительность | Цена (USD) | Name en / ru (≤ 30) | Description en / ru (≤ 45) |
|---|---|---|---|---|---|---|
| 1 | VIP Yearly | `com.<name>.bugrestorers.vip_yearly` | 1 Year | 49.99 | Restorers Club Yearly / Клуб реставраторов: год | VIP for a year: no ads, daily gems / VIP на год: без рекламы, кристаллы |
| 2 | VIP Monthly | `com.<name>.bugrestorers.vip_monthly` | 1 Month | 7.99 | Restorers Club Monthly / Клуб реставраторов: месяц | VIP for a month: no ads, daily gems / VIP на месяц: без рекламы, кристаллы |
| 3 | VIP Weekly | `com.<name>.bugrestorers.vip_weekly` | 1 Week | 2.99 | Restorers Club Weekly / Клуб реставраторов: неделя | VIP for a week: no ads, daily gems / VIP на неделю: без рекламы, кристаллы |

3. **Introductory Offer** только у `vip_yearly`: Subscription Prices → «+» → Create Introductory Offer → все страны → Start date сегодня, без конца → **Free**, Duration **3 Days**. У недельной и месячной триала нет (решение и причины: `01`, 14.1). Право на триал Apple проверяет один раз на группу; клиент показывает триал только при `isEligibleForIntroOffer`.
4. **Billing Grace Period** (App → Subscriptions → Billing Grace Period): **On, 16 days**, для всех продлений. Клиент считает grace period активным VIP.
5. **App Store Server Notifications**: App Information → App Store Server Notifications → Version 2; URL добавить в фазе 2 (Cloud Function). Сейчас можно оставить пустым.
6. **Subscription Review screenshot**: скрин `vip_paywall` (видны цены, срок, автопродление, ссылки). **Review notes** для каждой подписки: «Paywall: Shop tab > VIP. Terms, Privacy, Restore and Manage Subscription links are on the paywall. No login required.»
7. Страница App Store: в описание добавить абзац про подписку (ниже) и обязательно **ссылку на Terms of Use (EULA)** в поле описания или в App Information → License Agreement; Privacy Policy URL уже есть.
8. Sandbox: Users and Access → Sandbox → Testers. В sandbox 1 год = 1 час, 1 месяц = 5 минут, 1 неделя = 3 минуты; подписка продлевается до 12 раз. Для проверки grace period и billing retry: Settings → App Store → Sandbox Account → Manage → включить «Billing problem» (iOS 16+), а также StoreKit Configuration в Xcode (Editor → Subscription Renewal Rate, Billing Retry/Grace).

Абзац для описания (en / ru):
```
Restorers Club (optional auto-renewable subscription): no interstitial ads, 15 gems every day, +2 max lives and faster refills, an extra free undo in every level, an exclusive bug outfit each month, a VIP frame and doubled video-ladder rewards. Weekly $2.99, monthly $7.99 or yearly $49.99 (yearly may include a 3-day free trial for new subscribers). Payment is charged to your Apple Account at confirmation. The subscription renews automatically unless canceled at least 24 hours before the end of the current period. Manage or cancel in your App Store account settings.
Terms of Use: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```
```
Клуб реставраторов (необязательная автопродлеваемая подписка): без межуровневой рекламы, 15 кристаллов каждый день, +2 жизни и быстрое восстановление, дополнительная бесплатная отмена в каждом уровне, эксклюзивный наряд жука каждый месяц, VIP-рамка и двойные награды видео-лестницы. Неделя $2.99, месяц $7.99 или год $49.99 (для новых подписчиков годовой план может включать 3 дня бесплатно). Оплата списывается с Apple Account при подтверждении. Подписка продлевается автоматически, если её не отменить минимум за 24 часа до конца текущего периода. Управлять подпиской и отменить её можно в настройках учётной записи App Store.
Условия использования: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

---

## 9. Game Center
App Store Connect → приложение → Services → **Game Center**. В версии → Game Center → включить, добавить leaderboards и achievements в версию.

### 9.1 Лидерборды (3)
| Reference name | Leaderboard ID | Тип | Сортировка / формат | Name en / ru |
|---|---|---|---|---|
| Total Stars | `com.<name>.bugrestorers.lb.total_stars` | Classic | High to Low, Integer, «Best score» | Total Stars / Всего звёзд |
| Weekly Stars | `com.<name>.bugrestorers.lb.weekly_stars` | **Recurring**: start Monday 00:00 UTC, duration 1 week | High to Low, Integer, «Most recent score» | Stars This Week / Звёзды недели |
| Levels Completed | `com.<name>.bugrestorers.lb.levels_completed` | Classic | High to Low, Integer | Levels Restored / Пройдено уровней |
| Daily Puzzle | `com.<name>.bugrestorers.lb.daily_puzzle` | **Recurring**, длительность 1 день, старт 00:00 UTC | **Low to High** (меньше ходов лучше), Integer, суффикс « moves» / « ходов» | Daily Puzzle / Ежедневная головоломка |

### 9.2 Достижения (20, всего 870 из 1000 очков; 130 оставлено на обновления)
Для всех: Hidden = No (кроме #11 и #12: Yes), Achievable more than once = No. Картинка 512×512 или 1024×1024 (рисуется кодом и экспортируется).

| # | Achievement ID | Очки | Name en | Description en (pre / earned) | Name ru | Description ru |
|---|---|---|---|---|---|---|
| 1 | `ach.first_win` | 10 | First Bite | Complete your first level | Первый укус | Пройди первый уровень |
| 2 | `ach.levels_10` | 20 | Apprentice Restorer | Complete 10 levels | Ученик реставратора | Пройди 10 уровней |
| 3 | `ach.levels_50` | 40 | Skilled Restorer | Complete 50 levels | Опытный реставратор | Пройди 50 уровней |
| 4 | `ach.levels_100` | 60 | Expert Restorer | Complete 100 levels | Эксперт-реставратор | Пройди 100 уровней |
| 5 | `ach.levels_200` | 100 | Master Restorer | Complete 200 levels | Мастер-реставратор | Пройди 200 уровней |
| 6 | `ach.first_painting` | 20 | First Masterpiece | Fully restore your first painting | Первый шедевр | Полностью отреставрируй первую картину |
| 7 | `ach.paintings_10` | 40 | Gallery Opening | Restore 10 paintings | Открытие галереи | Отреставрируй 10 картин |
| 8 | `ach.paintings_50` | 100 | Full Museum | Restore 50 paintings | Полный музей | Отреставрируй 50 картин |
| 9 | `ach.hall_complete` | 40 | Hall Curator | Complete every painting in one hall | Хранитель зала | Заверши все картины одного зала |
| 10 | `ach.stars3_25` | 30 | Perfectionist | Earn 3 stars on 25 levels | Перфекционист | Получи 3 звезды на 25 уровнях |
| 11 | `ach.glutton` | 20 | Glutton | Clear 10 or more tiles in a single move | Обжора | Очисти 10 и больше клеток за один ход |
| 12 | `ach.hard_no_boost` | 40 | Bare Hands | Beat a very hard level without boosters | Голыми лапками | Пройди очень сложный уровень без бустеров |
| 13 | `ach.first_set` | 30 | Set Collector | Complete your first card set | Собиратель сетов | Собери первый сет карточек |
| 14 | `ach.album_complete` | 100 | Album Legend | Complete a full season album | Легенда альбома | Собери весь альбом сезона |
| 15 | `ach.streak_7` | 40 | Daily Habit | Play 7 days in a row | Ежедневная привычка | Играй 7 дней подряд |
| 16 | `ach.videos_25_day` | 20 | Film Buff | Claim every reward of the video ladder in one day | Киноман | Получи все награды видео-лестницы за день |
| 17 | `ach.race_win` | 30 | Fastest Beetle | Win a race event | Самый быстрый жук | Победи в гонке |
| 18 | `ach.daily_par` | 30 | Daily Genius | Solve the daily puzzle at par | Гений дня | Реши ежедневную головоломку за par |
| 19 | `ach.all_species` | 50 | Full Squad | Unlock all five bug species | Полный отряд | Открой все пять видов жуков |
| 20 | `ach.golden_bug` | 50 | Golden Bug | Raise any species to level 5 | Золотой жук | Подними любой вид до 5-го уровня |

Полный ID в ASC: `com.<name>.bugrestorers.ach.first_win` и т.д. (короткий суффикс в коде, префикс добавляет `GameCenterService`). #16 сформулировано через награды лестницы, а не «посмотри 25 видео», чтобы не выглядеть как стимул к просмотрам рекламы ради достижения.

---

## 10. Скриншоты и превью

### 10.1 Размеры (проверено 07.12.2026)
По [App Store Connect: Screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications): обязателен минимум 1 скриншот для **iPhone with Dynamic Island (medium display)**. Набор large display нужен из Dynamic Island (large) или Face ID (large). До 10 скриншотов на размер, `.png`/`.jpg`, **без альфа-канала**. Меньшие размеры App Store Connect масштабирует сам.

| Набор | Устройства | Размер (портрет) | Делаем |
|---|---|---|---|
| Dynamic Island, large | iPhone 16/17 Pro Max, Air | **1320×2868** (также 1290×2796, 1260×2736) | Да, основной |
| Dynamic Island, medium | iPhone 16/17, 17 Pro | **1206×2622** (также 1179×2556) | Да, обязательный |

Как снять: симулятор iPhone 17 Pro Max и iPhone 17 Pro, `Cmd+S`, затем подписи в Figma/Canva (кадр 1320×2868, экспорт PNG без прозрачности).

### 10.2 План 6 скриншотов
| # | Экран | Подпись en | Подпись ru |
|---|---|---|---|
| 1 | Поле: половина «Звёздной ночи» очищена, муравей посреди ряда, надпись «Ням!» | Hungry bugs. Hidden masterpieces. | Голодные жуки. Спрятанные шедевры. |
| 2 | До/после: фрагмент в грязи → чистый (сплит) | Eat the grime, reveal the art | Съешь грязь, открой картину |
| 3 | Панель отряда: 5 жуков с подсказками правил | Every bug eats its own way | У каждого жука свой способ |
| 4 | `painting_complete`: «Большая волна» целиком | Restore 50 famous paintings | Отреставрируй 50 знаменитых картин |
| 5 | Галерея: залы музея | Build your own museum | Собери свой музей |
| 6 | Альбом карточек + пак с «Шансы» | Collect 108 bug cards | Собери 108 карточек жуков |

Без эмодзи. Крупный шрифт SF Rounded Bold, подпись в верхней трети, 1–2 строки.

### 10.3 App Preview (видео в карточке)
По [App Store Connect: App preview specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/app-preview-specifications): **15–30 с**, ≤ 30 fps, `.mov`/`.m4v`/`.mp4` (H.264) или ProRes 422 HQ, ≤ 500 МБ, до 3 превью на размер и язык. Портрет для iPhone: **886×1920**.
- Только реальные кадры игры (запись экрана), без рук и устройств.
- Сценарий: сценарий 1 из `05` (B5) без финальной плашки стора. Первые 3 с проигрываются без звука в ленте: хук должен быть визуальным.
- Poster frame: кадр с почти открытой картиной.

---

## 11. Заметки для App Review
App Store Connect → версия → App Review Information:
| Поле | Значение |
|---|---|
| Sign-in required | **No** (аккаунтов нет, test account не нужен) |
| Contact | имя, телефон, email |
| Notes | см. ниже |

```
Bug Restorers is a single-player puzzle game. No account or login is required.

- Card packs (random rewards) can be bought with in-app purchases. Drop odds are disclosed in the game before purchase: open any pack screen (Shop tab > Rare Card Packs) and tap "Odds". Odds: 1-star 55%, 2-star 27%, 3-star 12%, 4-star 5%, 5-star 1%.
- Rewarded video ads are always optional and show the reward before watching. Interstitial ads appear only after level 25 and can be removed with the "Remove Ads" purchase or the Restorers Club subscription.
- Restorers Club (auto-renewable subscriptions vip_weekly / vip_monthly / vip_yearly, one group): paywall at Shop tab > VIP. It shows the price and period of every plan, the auto-renewal terms, Terms of Use (EULA) and Privacy Policy links, Restore Purchases and Manage Subscription. The 3-day free trial (yearly only) is shown only to eligible users. Benefits: no interstitials, 15 gems per day (claim on the VIP tab), +2 max lives, an extra free undo per level, a monthly bug outfit, doubled video-ladder rewards.
- Gems are a virtual currency with no real-world value; they cannot be cashed out or transferred. Gem packs: Shop tab > Gems. The first purchase of each gem pack shows an in-game x2 bonus (the player always receives at least the amount in the product description).
- Season Pass (Gold / Platinum / Upgrade) and Monthly Pass Premium are consumables valid for the current season / 30-login-day cycle: Shop tab > Passes.
- The App Tracking Transparency prompt appears after level 3, after an explanation screen.
- All paintings are in the public domain (artists died more than 70 years ago).
- To reach later features quickly in review builds: Settings > tap the version label 7 times > "Unlock levels 1-40" (only in builds where Remote Config "review_unlock" = true).
- Restore Purchases: Shop tab and Settings.
```
(Пункт про `review_unlock` добавь только если реализуешь его; иначе удали строку.)

---

## 12. TestFlight
1. Xcode → выбрать **Any iOS Device (arm64)** → Product → **Archive**.
2. Organizer → **Distribute App → App Store Connect → Upload** (автоматическое подписание). Version 1.0, Build 1 (каждая загрузка = новый Build number).
3. App Store Connect → TestFlight: сборка появится через 5–30 мин в статусе Processing. При `ITSAppUsesNonExemptEncryption = NO` вопрос о шифровании не задаётся.
4. **Internal Testing:** группа «Core», добавить себя (до 100 участников из команды App Store Connect, без ревью).
5. **External Testing:** группа «Playtest», заполнить «What to Test», Beta App Description, email для фидбэка → отправить на Beta App Review (обычно ≤ 1–2 дня) → включить **Public Link** (лимит, например, 30 человек) для плейтеста из `01`, раздел 11.
6. Покупки в TestFlight бесплатные (sandbox), реклама: тестовые блоки только в Debug, в TestFlight-сборке (Release) боевые: **не кликай**, добавь свои устройства как тестовые в AdMob (`05`, A5).
7. Сборки живут 90 дней. Crashlytics видит краши TestFlight, если dSYM загружаются (`04`, шаг 7).
8. После плейтеста: версия 1.0 → Build → выбрать сборку → Add for Review → Submit.

---

## 13. Чек-лист перед отправкой на ревью
- [ ] Paid Applications Agreement «Active», банк и налоги заполнены, DSA trader заполнен (иначе нет ЕС)
- [ ] Метаданные en + ru, 6 скриншотов × 2 размера × 2 языка, превью (опционально)
- [ ] Age rating ответы (раздел 6), включая Shared Location / Dating (с 12.01.2027 обязательно)
- [ ] App Privacy (раздел 7) опубликован, Privacy Policy URL открывается
- [ ] 18 IAP (consumable + no_ads) и 3 подписки группы «Restorers Club» в статусе «Ready to Submit», добавлены к версии, у каждого review screenshot; у группы есть локализация en/ru; Billing Grace Period включён; у `vip_yearly` создан introductory offer «3 дня бесплатно»
- [ ] Пейволл VIP: цена и период каждого плана, текст автопродления, ссылки Terms of Use и Privacy Policy, Restore, Manage Subscription; EULA-ссылка в описании App Store
- [ ] Game Center: 3 лидерборда и 20 достижений добавлены к версии
- [ ] Кнопка «Шансы» на экране пака, Restore Purchases, «Удалить данные» в настройках
- [ ] app-ads.txt на Marketing URL (проверка в AdMob после выхода)
- [ ] Availability: только страны мягкого запуска

---

## 14. Privacy Policy (шаблон, English)
Разместить как `privacy.html` на `https://<username>.github.io/`. Заменить `<…>`. Не юридическая консультация: при запуске в ЕС с доходом стоит показать юристу.

```
Privacy Policy for Bug Restorers
Last updated: <date>

<Developer or company name> ("we", "us") develops the mobile game Bug Restorers (the "App"). This policy explains what data is collected when you use the App and how you can control it.

1. Who we are
Contact: <support email>. Address: <address of the developer or company as shown on the App Store>.

2. Data we do not collect
We do not ask for your name, email, phone number, contacts, photos or precise location. The App has no user accounts and no chat. Your game progress is stored on your device and, if iCloud is enabled, in your private iCloud storage, which we cannot access.

3. Data collected by third-party services
The App uses the following Google services. They collect data automatically when you play:

a) Google Analytics for Firebase - gameplay events (for example, levels started and completed, items used, purchases made in the App), app instance ID, device model, OS version, language, approximate location derived from your IP address. Purpose: understand how the game is played, fix balance issues and measure our advertising campaigns.

b) Firebase Crashlytics - crash reports, stack traces, device and OS information, recent in-game events before a crash. Purpose: find and fix bugs.

c) Firebase Remote Config and A/B Testing - app instance ID and device information. Purpose: change game settings and test improvements without an app update.

d) Google AdMob - advertising identifier (IDFA) if you allow tracking, other device identifiers, approximate location from IP address, information about ads shown and your interaction with them, crash and performance data. Purpose: show ads, limit how often ads appear, measure ad performance and prevent fraud. If you allow tracking, ads may be personalized.

Google's privacy policy: https://policies.google.com/privacy
How Google uses data from apps that use its services: https://policies.google.com/technologies/partner-sites

4. In-app purchases
Payments are processed by Apple. We do not receive your payment card details. We receive a transaction record (product, price, date) from Apple to deliver your items and we log the purchase in analytics.

5. App Tracking Transparency (ATT)
On iOS we ask for your permission before accessing the advertising identifier (IDFA). If you choose "Ask App Not to Track", AdMob will show non-personalized or contextual ads and we will not access the IDFA. You can change this at any time in iOS Settings > Privacy & Security > Tracking.

6. Users in the EEA, UK and Switzerland
We ask for your consent through a consent message (Google User Messaging Platform) before personalized advertising and related data processing. Legal bases: consent (personalized ads, analytics where required) and legitimate interest (crash reporting, security, fraud prevention). You can change your choice at any time in the App: Settings > Privacy settings.

7. Users in the United States
We do not sell personal information for money. Sharing of identifiers with advertising partners may be considered "sharing" or "targeted advertising" under some state laws. You can opt out in the App: Settings > Privacy settings, and by disabling tracking in iOS Settings.

8. Data retention
Google Analytics event data is kept for up to 14 months. Crashlytics crash reports are kept for 90 days. Data on your device stays until you delete the App or use "Delete data".

9. Your rights and data deletion
You can delete all data with the "Delete data" button in Settings: it erases local progress and iCloud backup, resets the analytics ID (Analytics.resetAnalyticsData) and the consent status. To request deletion of analytics data already sent to Google, email <support email> with the Player ID shown in Settings; we will delete it within 30 days using Google's user deletion tools. You may also have the right to access, correct or object to processing and to complain to your local data protection authority.

10. Children
The App is not directed to children under 13 and we do not knowingly collect data from them. If you believe a child has provided data, contact us and we will delete it.

11. International transfers
Google processes data on servers in the United States and other countries under its standard contractual clauses.

12. Changes
We will post any changes on this page and update the date above.

13. Contact
<support email>
```
