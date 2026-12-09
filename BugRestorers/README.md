# Жуки-реставраторы (Bug Restorers): сборка в Xcode

Исходники лежат в папках:

| Папка | Что внутри |
|---|---|
| `App/` | точка входа, роутер, мост между игровой сессией и сервисами |
| `GameCore/` | сервисы: экономика, сохранения, магазин, реклама, аналитика, Game Center |
| `Game/` | правила, генератор уровней, игровая сессия |
| `UI/` | все экраны SwiftUI |
| `Resources/` | JSON с данными, `Localizable.xcstrings`, `RemoteConfigDefaults.plist`, `PrivacyInfo.xcprivacy`, `Info-additions.md` |
| `Tests/` | юнит-тесты |

Файла проекта `.xcodeproj` в репозитории нет. Быстрый путь: `brew install xcodegen`, затем `cd BugRestorers && DEVELOPMENT_TEAM=<team> BUNDLE_ID=com.dawnwell.bugrestorers MARKETING_VERSION=1.0.0 ADMOB_APP_ID=ca-app-pub-3940256099942544~1458002511 xcodegen generate` (спека `project.yml`; CI делает так же, см. docs/13). Ручной путь — по шагам ниже. Нужен Xcode 16 или новее (с Xcode 15 вызовы `@MainActor`-синглтонов из `init` и вспомогательных свойств View дают ошибки main actor).

---

## 1. Создание проекта

1. Xcode, затем File > New > Project... > iOS > **App** > Next.
2. Заполните поля:
   - Product Name: `BugRestorers`
   - Team: ваша команда (для симулятора подходит None)
   - Organization Identifier: например `com.yourname`
   - Bundle Identifier получится `com.yourname.BugRestorers`
   - Interface: **SwiftUI**
   - Language: **Swift**
   - Storage: **None**
   - Include Tests: **включено**; тесты UI можно не создавать
3. Сохраните проект **рядом** с папками исходников, например в `ios-games/BugRestorers/`, чтобы `BugRestorers.xcodeproj` лежал рядом с `App/`, `GameCore/` и т. д. Xcode создаст вложенную папку `BugRestorers/` с шаблонами.
4. Удалите шаблонные файлы (правый клик > Delete > **Move to Trash**):
   - `BugRestorersApp.swift`
   - `ContentView.swift`
   - в тестовом таргете шаблонный `BugRestorersTests.swift`

   Папку `Assets.xcassets` оставьте: в ней иконка приложения и AccentColor.

## 2. Добавление исходников

1. Перетащите из Finder в навигатор проекта папки `App`, `GameCore`, `Game`, `UI` и `Resources`.
2. В диалоге выберите:
   - **Copy items if needed**: выключено, если папки уже лежат рядом с проектом
   - **Create groups**, не folder references
   - Add to targets: **BugRestorers** (только приложение, без тестового таргета)
3. Проверьте `Resources/`: все `.json`, `Localizable.xcstrings`, `RemoteConfigDefaults.plist` и `PrivacyInfo.xcprivacy` должны быть в таргете BugRestorers. Это видно в File Inspector > Target Membership. JSON-файлы должны попасть в Build Phases > **Copy Bundle Resources**.
   Папки `Resources/Sprites` (нарисованные жуки, `sprites.json`) и `Resources/UIArt` (колесо, сундуки, паки) добавьте как **folder reference** (синяя папка: «Create folder references»). Если спрайтов нет в бандле, игра рисует векторных жуков, так что ошибки не будет, но и картинок не будет.
4. Файлы `Resources/Info-additions.md`, `Game/API.md` и `GameCore/API.md` в таргет **не** добавляйте: это только документация (два `API.md` в Copy Bundle Resources дают `Multiple commands produce '.../API.md'`). Если он попал в Copy Bundle Resources, уберите его оттуда.

## 3. Тестовый таргет

1. Если тестовый таргет не создался: File > New > Target... > **Unit Testing Bundle**, имя `BugRestorersTests`, Target to be Tested: `BugRestorers`.
2. Перетащите файлы из `Tests/` (`AlbumTests.swift`, `EconomyTests.swift`, `GeneratorTests.swift`, `MonetizationTests.swift`, `OnboardingShowcaseTests.swift`, `RulesTests.swift`, `V2Tests.swift`) и отметьте в Target Membership **только BugRestorersTests**.
3. Тесты используют `@testable import BugRestorers`. Имя модуля приложения должно быть именно `BugRestorers` (Build Settings > Product Module Name). Для схемы Debug должно стоять Enable Testability = Yes; так стоит по умолчанию.
4. Запуск тестов: Product > Test (Cmd+U).

## 4. Настройки сборки

Выберите проект, затем таргет **BugRestorers** > Build Settings (режим All). Те же значения поставьте у тестового таргета.

| Настройка | Значение |
|---|---|
| Swift Language Version | **Swift 5** |
| iOS Deployment Target (вкладка General > Minimum Deployments) | **16.0** |
| Strict Concurrency Checking | Minimal (по умолчанию) |
| Default Actor Isolation (Xcode 26+) | **nonisolated** (новый шаблон Xcode 26 ставит MainActor) |
| Approachable Concurrency (Xcode 26+) | **No** |
| Supported Destinations | iPhone; iPad и Mac можно убрать |

На вкладке General > Deployment Info оставьте только **Portrait** и включите Requires full screen.

Если вы работаете в Xcode 16 или новее, проверьте, что Swift Language Version стоит Swift 5, а не Swift 6: в режиме Swift 6 код не соберётся из-за строгих проверок параллелизма.

## 5. Пакеты Swift Package Manager

File > Add Package Dependencies...; для каждого пакета Add to Target: **BugRestorers**.

| Пакет (URL) | Версия | Продукты |
|---|---|---|
| `https://github.com/firebase/firebase-ios-sdk` | Up to Next Major, от 10.x или 11.x | **FirebaseAnalytics**, **FirebaseCrashlytics**, **FirebaseRemoteConfig** (FirebaseCore подтягивается сам) |
| `https://github.com/googleads/swift-package-manager-google-mobile-ads` | Up to Next Major, 11.x | **GoogleMobileAds** |
| `https://github.com/googleads/swift-package-manager-google-user-messaging-platform` | Up to Next Major, 2.x | **GoogleUserMessagingPlatform** |

Дальше настройте Firebase:

1. В [консоли Firebase](https://console.firebase.google.com) создайте проект и добавьте iOS-приложение с вашим bundle id.
2. Скачайте `GoogleService-Info.plist` и перетащите его в корень группы проекта с отметкой таргета BugRestorers.
3. Без этого файла приложение работает, но Firebase не инициализируется: так задумано в `AppBootstrap.configureFirebase()`.
4. Для Crashlytics добавьте в таргет Build Phases > + > New Run Script Phase:

   ```
   "${BUILD_DIR%/Build/*}/SourcePackages/checkouts/firebase-ios-sdk/Crashlytics/run"
   ```

   Также поставьте Debug Information Format = DWARF with dSYM File для Release.

Код GameCore обёрнут в `#if canImport(...)`, поэтому без пакетов проект тоже соберётся. Реклама, аналитика и Remote Config тогда работают как заглушки.

## 6. Info.plist

Ключи и значения подробно описаны в `Resources/Info-additions.md`. В Xcode они добавляются на вкладке таргета **Info**: Custom iOS Target Properties, кнопка +. Можно открыть Info.plist как Source Code и вставить XML-фрагмент из того же файла.

Обязательный минимум:

| Ключ | Значение |
|---|---|
| `GADApplicationIdentifier` | `ca-app-pub-3940256099942544~1458002511` (тестовый id Google; без этого ключа SDK рекламы падает при запуске) |
| `NSUserTrackingUsageDescription` | `Your data will be used to show you more relevant ads and keep the game free.` |
| `SKAdNetworkItems` | весь список из `Info-additions.md` |
| `ITSAppUsesNonExemptEncryption` | `NO` |
| `UIRequiresFullScreen` | `YES` |
| `UISupportedInterfaceOrientations` | только `UIInterfaceOrientationPortrait` |

Перед релизом замените тестовый AdMob id на свой. Id рекламных блоков меняются в `GameCore/AdsService.swift`, в `AdUnitIDs`.

## 7. Локализация (20 языков)

1. Выберите проект (синяя иконка), затем Info > Localizations > + и добавьте **все 19 языков** кроме English (Development Language):
   Russian (ru), German (de), French (fr), Spanish (es), Italian (it), Portuguese (Brazil) (pt-BR), Dutch (nl), Japanese (ja), Korean (ko), Chinese, Simplified (zh-Hans), Chinese, Traditional (zh-Hant), Turkish (tr), Polish (pl), Swedish (sv), Indonesian (id), Thai (th), Vietnamese (vi), Ukrainian (uk), Arabic (ar).
   Итого в списке 20 языков: en + 19. Коды должны совпадать с кодами в `Localizable.xcstrings` (именно `pt-BR`, `zh-Hans`, `zh-Hant`, не `pt`/`zh`).
   В диалоге «Choose files and reference language» оставьте отмеченным `Localizable.xcstrings`.
2. `Resources/Localizable.xcstrings` уже содержит все строки на всех 20 языках. После добавления языков Xcode покажет их колонки заполненными (100%).
3. Для текста запроса ATT: File > New > File... > **String Catalog**, имя `InfoPlist`. Соберите проект один раз, и ключ `NSUserTrackingUsageDescription` появится в каталоге. Впишите переводы (русский есть в `Info-additions.md`; для остальных языков без перевода iOS покажет английский).
4. Язык внутри игры переключается в Настройках (список из 20 языков с названиями на родном языке + «Системный»). Строки берутся из `<код>.lproj` в бандле, поэтому **все** языки обязательно должны быть в списке Localizations проекта: язык, которого там нет, тихо покажет английский.
5. «Системный» выбирает первый подходящий язык из настроек устройства (`pt-PT` → pt-BR, `zh-HK`/`zh-TW` → zh-Hant, `zh-CN` → zh-Hans), иначе английский.
6. Арабский включает RTL-раскладку для всего интерфейса; игровое поле не зеркалится. Проверка: схема > Run > Options > App Language = Arabic или **Right-to-Left Pseudolanguage**.
7. Тексты карточек и картин (`cards_bugs.json`, `paintings.json`) есть только на en/ru: на остальных языках они показываются по-английски, пока в каталог не добавлены ключи `card.<id>.name|fact`, `cardset.<id>.name`, `season.<id>.name`, `painting.<id>.title|author|fact` (код подхватит их автоматически).

## 8. Capabilities

Таргет BugRestorers > **Signing & Capabilities** > + Capability:

| Capability | Что настроить |
|---|---|
| **Game Center** | Ничего. Таблицы лидеров и достижения создаются в App Store Connect с id из `GameCore/GameCenterService.swift`. |
| **In-App Purchase** | Ничего. |
| **iCloud** | Включите галочку **Key-value storage**. CloudKit и iCloud Documents не нужны: сохранения синхронизируются через `NSUbiquitousKeyValueStore`. |

Для запуска на устройстве нужна команда разработчика (Team) в Signing. Game Center и iCloud на симуляторе работают, только если в симуляторе выполнен вход в Apple ID. Без входа игра просто сохраняет прогресс локально.

## 9. StoreKit Configuration (локальное тестирование покупок)

1. File > New > File... > **StoreKit Configuration File**, имя `Products.storekit`. Галочку Sync with App Store Connect не ставьте. Таргет не отмечайте: файл нужен только схеме.
2. Откройте файл, нажмите + внизу и добавьте продукты.

Id в коде формируются как `ProductID.prefix + rawValue`, префикс по умолчанию `com.bugrestorers.`. Если вы меняете префикс в `GameCore/Products.swift`, поменяйте id и здесь.

| Тип | Reference Name | Product ID | Цена (USD) |
|---|---|---|---|
| Consumable | Starter Pack | `com.bugrestorers.starter_pack` | 1.99 |
| Consumable | Coins S | `com.bugrestorers.coins_s` | 0.99 |
| Consumable | Coins M | `com.bugrestorers.coins_m` | 4.99 |
| Consumable | Coins L | `com.bugrestorers.coins_l` | 9.99 |
| Consumable | Coins XL | `com.bugrestorers.coins_xl` | 19.99 |
| Consumable | Rare Packs | `com.bugrestorers.pack_rare` | 2.99 |
| **Non-Consumable** | No Ads | `com.bugrestorers.no_ads` | 4.99 |
| Consumable | Event Pass | `com.bugrestorers.event_pass` | 4.99 |
| Consumable | Unlimited Lives 1h | `com.bugrestorers.lives_unlimited_1h` | 0.99 |

Для каждого продукта добавьте Localization (en и ru) с Display Name и Description: этот текст StoreKit вернёт в `displayName`.

3. Product > Scheme > Edit Scheme... > Run > Options > **StoreKit Configuration**: выберите `Products.storekit`.
4. Во время запуска покупки проходят без реального платежа. Историю транзакций можно посмотреть и очистить через Debug > StoreKit > Manage Transactions. Восстановление покупок проверяется на `no_ads`.

## 10. Запуск на симуляторе

1. Выберите схему **BugRestorers** и симулятор iPhone (например, iPhone 15) с iOS 16 или новее.
2. Нажмите Product > Run (Cmd+R).
3. При первом запуске появится сплэш, затем экран согласия (UMP; на симуляторе с тестовыми id форма может не показаться), затем обучающий уровень.
4. Если нужно сбросить прогресс, удалите приложение с симулятора (долгое нажатие по иконке > Remove App). Если включён iCloud, также очистите Key-Value Store: Settings > Apple ID > iCloud.
5. Реклама на симуляторе показывается тестовая, с пометкой Test Ad.

## 11. Частые ошибки сборки

| Ошибка | Причина и решение |
|---|---|
| `Invalid redeclaration of 'BugRestorersApp'` или `ContentView` | Не удалены шаблонные файлы. Удалите `BugRestorersApp.swift` и `ContentView.swift` из группы, созданной Xcode. |
| `'main' attribute can only apply to one type` | То же: два `@main`. Оставьте только `App/BugRestorersApp.swift`. |
| `No such module 'FirebaseCore'` / `'GoogleMobileAds'` | Пакет не добавлен в таргет. Откройте General > Frameworks, Libraries, and Embedded Content > + и выберите продукт пакета. Если не помогло, выполните File > Packages > Reset Package Caches. |
| `Multiple commands produce '.../Info.plist'` | Файл `Info.plist` попал в Copy Bundle Resources. Уберите его из этой фазы. |
| `Multiple commands produce '.../README.md'` или `Info-additions.md` | Markdown-файлы попали в ресурсы. Снимите галочку таргета у `.md`. |
| `Cannot find 'X' in scope` для типов из GameCore или Game | Файл не отмечен в Target Membership таргета BugRestorers. Проверьте все `.swift` в папках App, GameCore, Game, UI. |
| В тестах: `No such module 'BugRestorers'` | Тестовый таргет не связан с приложением. Укажите в General > Host Application значение BugRestorers; Product Module Name должно быть `BugRestorers`. |
| В тестах: `Cannot find type in scope` при `@testable import` | Файлы Tests случайно добавлены в таргет приложения или файлы приложения в таргет тестов. У каждого файла должна быть ровно одна галочка. |
| Ошибки `Sendable`, `actor-isolated` или `main actor` | Включён Swift 6 или Strict Concurrency = Complete. Поставьте Swift 5 и Minimal. |
| `'xxx' is only available in iOS 17.0 or newer` | Deployment Target ниже 16 или выше, чем нужно. Поставьте 16.0. Код использует только API iOS 16. |
| При старте падение `GADInvalidInitializationException` | В Info.plist нет `GADApplicationIdentifier` (см. раздел 6). |
| Уровни не загружаются, пустая карта | JSON-файлы из `Resources/` не попали в Copy Bundle Resources. |
| Строки показываются ключами (`home.play` и т. п.) | `Localizable.xcstrings` не в таргете или в проекте не добавлены языки (раздел 7). |
| Покупки: `Product not found` | Не выбран StoreKit Configuration в схеме (раздел 9) или id не совпадают с `ProductID.prefix`. |
| Crashlytics: `Could not find dSYM` | Debug Information Format для Release должен быть DWARF with dSYM File. Run Script фазы стоит последней. |

## 12. Перед релизом

- Замените `ProductID.prefix` в `GameCore/Products.swift` и создайте те же продукты в App Store Connect.
- Замените тестовые AdMob id: `GADApplicationIdentifier` и `AdUnitIDs`.
- Подставьте реальные ссылки на политику конфиденциальности, условия и адрес поддержки в `UI/Bridges.swift` (`AppLinks`).
- Создайте таблицы лидеров и достижения Game Center с id из `GameCenterService.swift`.
- Добавьте иконку приложения (1024x1024) в `Assets.xcassets/AppIcon`.
