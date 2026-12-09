# 13. Секреты, сборка и App Store: что делаешь ты, что делаю я

Версия 1.0 · 9 декабря 2026. Сборка идёт в GitHub Actions на облачном Mac (`.github/workflows/ios.yml`), проект Xcode генерируется из `BugRestorers/project.yml` (XcodeGen), поэтому `.xcodeproj` в репозитории не нужен. Bundle ID: **`com.dawnwell.bugrestorers`**.

**Кто что делает**

- **Ты** (один раз, примерно 1 час): аккаунт разработчика Apple, договоры и банк в App Store Connect, карточка приложения, ключ API, проект Firebase и секреты в GitHub. Это всё то, где нужен вход в твои аккаунты, пароли и подписи.
- **Я** (дальше всегда): сборки, загрузка в TestFlight, покупки и Game Center через API, Remote Config, события аналитики, тексты и скриншоты в карточке. Отправку на ревью делаю только после твоего «да».
- **Реклама** (ты): AdMob и Google Ads, раздел 7.

Ключи и файлы с секретами **никогда не присылай в чат**: только в секреты GitHub (раздел 5). Если ключ всё-таки утёк, отзови его там же, где создавал, и создай новый.

---

## 1. Apple Developer Program ($99 в год)

1. Зайди на https://developer.apple.com/programs/enroll/ под своим Apple ID (включи двухфакторную защиту).
2. Тип: **Individual** (как физлицо). Продавцом в App Store будет твоё имя. Название студии «dawnwell» можно ставить в карточке и на сайте, но юрлицом оно не будет.
3. Оплата. Карты российских банков Apple не принимает, нужна карта зарубежного банка. Одобрение занимает от 1 до 2 дней.
4. После одобрения: https://developer.apple.com/account → **Membership details** → скопируй **Team ID** (10 символов, например `AB12CD34EF`). Он пойдёт в секрет `APPLE_TEAM_ID`.

## 2. App Store Connect: договоры и карточка

1. https://appstoreconnect.apple.com → **Business** (Agreements, Tax, and Banking):
   - прими **Free Apps Agreement** (действует сразу);
   - заполни **Paid Apps Agreement**: банковский счёт и налоговые формы (W-8BEN для нерезидента США). Без него покупки внутри игры не работают даже в TestFlight-песочнице. Выплаты на счета в российских банках Apple не делает, поэтому нужен счёт вне РФ.
2. Bundle ID **сделаю я через API**, как только появится ключ (раздел 3). Можно и самому: developer.apple.com → Identifiers → + → App IDs → App → Explicit `com.dawnwell.bugrestorers`, отметь **Game Center** и **iCloud**.
3. Карточку приложения через API создать нельзя, поэтому её делаешь ты: **Apps → + → New App**.
   - Platform: iOS.
   - Name: `Bug Restorers` (если имя занято, то `Bug Restorers: Museum Puzzle`; остальные языки я заполню из docs/11).
   - Primary Language: English (U.S.).
   - Bundle ID: `com.dawnwell.bugrestorers` (появится в списке после шага 2).
   - SKU: `bugrestorers`.
   - User Access: Full Access.
4. Больше в карточке ничего заполнять не нужно: тексты, цены, покупки, Game Center, возрастной рейтинг и анкету приватности делаю я. Ссылки на политику приватности и поддержку тоже на мне (раздел 6).

## 3. Ключ App Store Connect API (главный ключ для меня)

1. App Store Connect → **Users and Access** → вкладка **Integrations** → **App Store Connect API** → **Team Keys**. В первый раз нажми **Request Access** и прими условия.
2. **Generate API Key** (+).
   - Name: `Claude CI`.
   - Access: **Admin**. Admin нужен, чтобы сборка сама создала сертификат и профиль подписи, и чтобы я мог заводить покупки и рейтинги Game Center.
3. **Download** файл `AuthKey_XXXXXXXXXX.p8`. Его можно скачать **только один раз**, сохрани его.
4. На той же странице скопируй:
   - **Key ID** (10 символов) → секрет `ASC_KEY_ID`;
   - **Issuer ID** (UUID над таблицей) → секрет `ASC_ISSUER_ID`.
5. Открой `.p8` в TextEdit и скопируй **весь текст**, вместе со строками `-----BEGIN PRIVATE KEY-----` и `-----END PRIVATE KEY-----`, в секрет `ASC_KEY_P8`.

Сертификаты, профили и пароли от `.p12` не нужны: подпись автоматическая, по этому ключу.

## 4. Firebase (аналитика, Crashlytics, Remote Config)

Создание проекта требует входа в твой Google-аккаунт, поэтому эти 5–10 минут за тобой. Всё остальное делаю я: события уже есть в коде (docs/04), шаблон Remote Config я публикую сам. Если консоль не открывается, зайди через VPN, как в Gemini.

1. https://console.firebase.google.com → **Create a project** → имя `Bug Restorers`.
   - Google Analytics: **включить**, создать новый аккаунт Analytics, страна Россия или та, где будет счёт.
2. В проекте: **Add app → iOS**.
   - Apple bundle ID: `com.dawnwell.bugrestorers`.
   - Nickname: `Bug Restorers iOS`.
   - App Store ID пока пусто.
   - Скачай **GoogleService-Info.plist**. Шаги «Add SDK» и «Add initialization code» пропусти (Next, Next): это уже сделано в коде.
3. Сделай из плиста строку для секрета. В Терминале на Mac:
   ```
   base64 -i ~/Downloads/GoogleService-Info.plist | pbcopy
   ```
   Строка окажется в буфере. Вставь её в секрет `GOOGLE_SERVICE_INFO_PLIST_B64`.
4. Слева **Crashlytics** → **Enable Crashlytics**.
5. Ключ для Remote Config:
   - ⚙ Project settings → **Service accounts** → **Generate new private key** → скачается JSON;
   - весь текст JSON положи в секрет `FIREBASE_SA_JSON`;
   - по нему я публикую параметры Remote Config (143 ключа из `tools/remote_config_defaults.json`) и потом меняю цены, награды и ивенты без обновления игры.
6. По желанию: ⚙ Project settings → Users and permissions → добавь себе второй адрес. Мне доступ в консоль не нужен.

## 5. Секреты в GitHub

Репозиторий **BaturinIgor/bug-restorers** → **Settings** → **Secrets and variables** → **Actions**.

**Вкладка Secrets** (кнопка *New repository secret*):

| Имя | Что вставить | Откуда |
|---|---|---|
| `APPLE_TEAM_ID` | `AB12CD34EF` | раздел 1, шаг 4 |
| `ASC_KEY_ID` | Key ID | раздел 3 |
| `ASC_ISSUER_ID` | Issuer ID | раздел 3 |
| `ASC_KEY_P8` | весь текст `.p8` | раздел 3 |
| `GOOGLE_SERVICE_INFO_PLIST_B64` | base64-строка плиста | раздел 4, шаг 3 |
| `FIREBASE_SA_JSON` | весь текст JSON | раздел 4, шаг 5 |

**Вкладка Variables** (не секретно, можно потом):

| Имя | Значение |
|---|---|
| `BUNDLE_ID` | `com.dawnwell.bugrestorers` (уже стоит по умолчанию) |
| `ADMOB_APP_ID` | App ID из AdMob, вида `ca-app-pub-…~…` (пока стоит тестовый Google) |

Когда закончишь, напиши «секреты готовы», а ID рекламных блоков можно прислать прямо в чат: они не секретные.

## 6. Что я делаю после этого

1. Регистрирую Bundle ID с Game Center и iCloud (если ты не сделал это вручную).
2. Собираю и заливаю первую сборку в **TestFlight**: Actions → iOS build → mode `testflight`. Номер сборки ставится автоматически.
3. Через API завожу:
   - все покупки из docs/06: кристаллы, VIP, пропуски, `near_miss` и прочие, с ценами и описаниями на 20 языках;
   - рейтинги Game Center (включая недельный `lb.weekly_stars`) и 20 достижений с картинками медалей.
4. Публикую шаблон **Remote Config**, проверяю, что события доходят в Firebase DebugView, и настраиваю ключевые события (покупка, уровень 10, удержание).
5. Заполняю карточку на 20 языках из docs/11, загружаю скриншоты (снимаю с симулятора в CI), возрастной рейтинг и анкету приватности (данные: аналитика, реклама/IDFA, крэши).
6. Ссылки на политику приватности и поддержку: страница на GitHub Pages. Для неё нужен отдельный **публичный** репозиторий `dawnwell-site`, я сделаю его по твоему «да». Там же будет `app-ads.txt` для AdMob.
7. Внутреннее тестирование TestFlight: добавлю тебя тестером, ставишь через приложение TestFlight на iPhone.
8. **Отправка на ревью и выпуск**: только после твоего явного «отправляй».

## 7. Реклама (ты)

1. https://admob.google.com → Apps → Add app → iOS. Когда приложение будет в App Store, привяжи его; до тех пор «not listed».
2. Создай рекламные блоки:
   - **Rewarded** (видео за награду);
   - **Interstitial**, если будешь включать межстраничную рекламу (по docs/05 она редкая).
3. Пришли мне App ID и ID блоков, я впишу их в `ADMOB_APP_ID` и `AdUnitIDs`.
4. Привяжи AdMob к Firebase: AdMob → Apps → App settings → Link to Firebase. Тогда доход от рекламы будет виден в аналитике.
5. В AdMob → Privacy & messaging создай сообщение **GDPR** и **IDFA explainer**. UMP уже подключён в коде.
6. Кампании Google Ads (App campaigns) запускай после релиза (docs/05).

## 8. Стоимость сборок

- GitHub Free для приватного репозитория даёт около 250 минут macOS в месяц: 2000 минут Linux, а минута Mac стоит в 8–10 раз дороже. Дальше Mac стоит $0.062 за минуту (https://docs.github.com/en/billing/reference/actions-runner-pricing).
- Одна сборка занимает 15–25 минут, то есть около $1–1.5. Бесплатных минут хватит примерно на 10 сборок в месяц.
- Лимит трат: Settings → Billing → Budgets. По умолчанию $0: когда минуты кончатся, сборки просто остановятся, и с карты ничего не спишется.
- Бесплатная запасная дорожка: **Xcode Cloud** (25 часов в месяц входят в программу Apple). Нужна разовая настройка из Xcode на Mac.
- Требование Apple: с 28 апреля 2026 сборки принимаются только из Xcode 26 / iOS 26 SDK. Сборщик берёт самый новый Xcode 26 на `macos-26`.

## 9. Как запустить сборку самому

GitHub → Actions → **iOS build** → Run workflow → режим:

- `compile`: проверка, что код собирается. Секреты не нужны.
- `test`: сборка и юнит-тесты.
- `testflight`: подписанная сборка, загрузка в App Store Connect. Через 10–30 минут после окончания она появится в TestFlight.

Логи лежат в артефакте `logs-N` у каждого запуска.
