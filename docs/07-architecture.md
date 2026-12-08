# Архитектура кода «Жуков-реставраторов» (контракт между модулями)

Цель: код, который Игорь открывает в Xcode 16, добавляет SPM-пакеты Firebase/AdMob и запускает. Swift 5.9, iOS 16+, SwiftUI, без сторонних зависимостей кроме Firebase, GoogleMobileAds, UMP. Без эмодзи в UI. Без ассет-картинок: всё рисуется кодом (SwiftUI Shapes / Canvas).

## Структура папок (`/mnt/project-files/ios-games/BugRestorers/`)
```
BugRestorers/
  README.md                      — как создать Xcode-проект и собрать
  App/
    BugRestorersApp.swift        — @main, AppDelegate (FirebaseApp.configure, Ads start), корневой RootView
    RootView.swift               — роутер экранов (enum Route), splash → consent → tutorial/home
  GameCore/                      — переиспользуемый слой (не знает про жуков)
    Persistence.swift            — SaveStore: Codable PlayerState, атомарная запись JSON + iCloud KVS
    PlayerState.swift            — struct PlayerState: Codable (все поля прогресса)
    Economy.swift                — @MainActor final class Economy: ObservableObject (coins, lives, boosters, stars, награды)
    Lives.swift                  — регенерация жизней, бесконечные жизни
    RemoteConfigService.swift    — обёртка Firebase RC, типизированные геттеры, дефолты из RemoteConfigDefaults.plist
    Analytics.swift              — enum AnalyticsEvent + Analytics.log(...), общие параметры, user properties
    AdsService.swift             — AdMob rewarded/interstitial, правила показа, лестница видео, ad_impression
    ConsentService.swift         — UMP + ATT
    StoreService.swift           — StoreKit 2: продукты, покупка, восстановление, выдача наград
    Products.swift               — product IDs и содержимое
    LiveEvents.swift             — парсинг events_schedule, активные ивенты, прогресс
    RaceBots.swift               — симуляция ботов гонки
    Album.swift                  — сезон, сеты, паки, шансы, дубликаты → звёзды, звёздный сундук
    DailySystems.swift           — ежедневная награда, задания, видео-лестница (счётчики), сброс по дню
    NotificationsService.swift   — локальные уведомления
    GameCenterService.swift      — авторизация, лидерборды, достижения
    Haptics.swift, SoundEngine.swift — процедурный звук (AVAudioEngine), вибрация
    UIKitBits/Theme.swift        — цвета, шрифты (SF Rounded), кнопки, панели
    UIKitBits/Components.swift   — TopBar, PrimaryButton, Popup, CoinLabel, TimerLabel, Badge
  Game/                          — логика жуков, без UI (чистый Swift, тестируемый)
    Species.swift                — enum Species: ant, longhorn, bee, caterpillar, scarab, ladybug
    Board.swift                  — struct Board (W,H, cells), Cell, Grime, SpecialCell
    Rules.swift                  — func cellsToEat(board:species:at:) -> [Pos] (порядок обхода), apply(move)
    LevelModel.swift             — struct LevelDef: Codable (как в levels_bugs.json), загрузка из бандла
    Generator.swift              — детерминированный генератор (SplitMix64 RNG) — тот же алгоритм, что tools/gen_levels.py
    Solver.swift                 — точный решатель (минимум ходов, проверка тупика) — тот же, что в tools/gen_levels.py
    Hint.swift                   — подсказка: сохранённое решение, решатель или жадная эвристика
    GameSession.swift            — @MainActor ObservableObject: состояние уровня, ходы, заряды, undo-стек, победа/проигрыш, звёзды, события аналитики
    Paintings.swift              — struct Painting: Codable (id, title, author, year, hall, fact, w,h, palette, pixels), загрузка paintings.json
  UI/
    HomeView.swift (карта уровней), LevelStartPopup.swift, GameView.swift, BoardCanvas.swift, BugShape.swift (векторный жук по параметрам CardArt),
    SquadBar.swift, WinView.swift, FailView.swift, PauseView.swift, PaintingCompleteView.swift,
    PackOpenView.swift, AlbumView.swift, CardView.swift, GalleryView.swift, EventsView.swift, RaceView.swift,
    PuzzleEventView.swift, PassView.swift, StampView.swift, MasterpieceView.swift, AdLadderView.swift,
    DailyRewardView.swift, DailyTasksView.swift, ShopView.swift, OfferPopup.swift, LivesEmptyView.swift,
    SettingsView.swift, ProfileView.swift, TutorialOverlay.swift, ShareRenderer.swift (ImageRenderer → 1080×1920)
  Resources/
    levels_bugs.json, paintings.json, cards_bugs.json, RemoteConfigDefaults.plist,
    Localizable.xcstrings (en, ru), PrivacyInfo.xcprivacy, Info-additions.md (ключи Info.plist)
  Tests/
    RulesTests.swift, GeneratorTests.swift, EconomyTests.swift, AlbumTests.swift (XCTest)
tools/
  gen_levels.py   — генерирует Resources/levels_bugs.json (200 уровней по таблице сложности)
  pixelize.py     — картина (jpg/png) → запись в paintings.json (20×20, палитра ≤16)
  placeholder_paintings.py — 50 процедурных картин-заглушек, пока нет настоящих
  sim_players.py  — боты-игроки (random / greedy / smart / optimal) прогоняют все уровни, отчёт о кривой сложности
  remote_config_defaults.json — то же, что plist, для импорта в консоль Firebase
  funnel_levels.sql — BigQuery-запрос воронки по уровням
```

## Ключевые типы (обязательные сигнатуры)
```swift
// Game/Species.swift
enum Species: String, Codable, CaseIterable { case ant, longhorn, bee, caterpillar, scarab, ladybug }

// Game/Board.swift
struct Pos: Hashable, Codable { var r: Int; var c: Int }
enum SpecialCell: String, Codable { case none, sleeper, crumb, frame, varnish }
struct Cell: Codable, Equatable {
  var grime: Int?          // индекс цвета грязи 0..5, nil = чисто
  var layers: Int          // 0, 1, 2
  var special: SpecialCell
  var sleeperSpecies: Species?
}
struct Board: Codable, Equatable { let width: Int; let height: Int; var cells: [Cell] /* row-major */ 
  subscript(_ p: Pos) -> Cell; func inBounds(_ p: Pos) -> Bool; var grimeLeft: Int }

// Game/Rules.swift
enum Rules {
  static func cellsToEat(board: Board, species: Species, at: Pos) -> [Pos]  // пусто, если нельзя
  static func apply(board: inout Board, cells: [Pos]) -> MoveOutcome
}
struct MoveOutcome { var eaten: [Pos]; var cleared: [Pos]; var freedSleepers: [Species]; var crumbs: Int }

// Game/LevelModel.swift — формат JSON-уровня
struct LevelDef: Codable {
  let id: Int; let paintingId: String; let fragment: Int  // 0..3 (2×2)
  let width: Int; let height: Int
  let grime: [Int]          // -1 = нет, иначе цвет; row-major
  let layers: [Int]
  let special: [String]     // "none"/"sleeper:ant"/"crumb"/"frame"/"varnish"
  let charges: [String: Int]// species.rawValue → заряды (без ladybug)
  let par: Int
  let solution: [[Int]]     // [speciesIndex, r, c] — оптимальный порядок
  let difficulty: Int       // 0 обычный, 1 сложный, 2 очень сложный
  let newMechanic: String?  // для обучения
}
```
Правила поедания, генератор, таблица сложности, звёзды: **строго** по `02-bugs-requirements.md` разделы 3–6. Python-генератор и Swift-генератор используют одинаковый RNG SplitMix64 и одинаковый алгоритм, поэтому при одном seed дают одинаковые уровни (проверяется тестом на 3 эталонных seed).

```swift
// SplitMix64 (одинаково в Python)
struct SplitMix64 { var state: UInt64
  mutating func next() -> UInt64 { state &+= 0x9E3779B97F4A7C15; var z = state
    z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) }
  mutating func int(_ n: Int) -> Int { Int(next() % UInt64(n)) } }
```

## Связи
- `GameSession` получает `LevelDef`, `Economy`, `Album` (для бонусного заряда), `AnalyticsLogger`. Сообщает о победе/проигрыше через `@Published var phase: Phase { playing, animating, won(stars), failed }`.
- Все сервисы GameCore — синглтоны `@MainActor final class X: ObservableObject { static let shared }`, внедряются в SwiftUI через `.environmentObject`.
- Аналитика: `Analytics.log(.levelComplete(level:..., ...))` — enum с associated values, каждое событие из `04-analytics-firebase.md` ровно одним case.
- Firebase/AdMob импортируются только в `Analytics.swift`, `RemoteConfigService.swift`, `AdsService.swift`, `ConsentService.swift`, `BugRestorersApp.swift` и обёрнуты `#if canImport(FirebaseAnalytics)` и т.п., чтобы проект собирался и без пакетов (лог в консоль вместо отправки).
- Цвета/шрифты только через `Theme`.

## Визуальный стиль
Тёплый «музейный»: фон тёмно-бордовый `#2B1D1A` с мягким виньетированием, золотые рамки `#D9A441`→`#8C5A1E` градиент, кремовые панели `#F5EAD8`, акцент оранжево-золотой. Кнопки: скруглённые 18 pt, «выпуклые» (градиент + нижняя тень 4 pt). Шрифт SF Rounded Bold. Жуки: мультяшные, большие глаза (белок + зрачок с бликом), блестящий панцирь (градиент + блик), 6 ножек (линии с анимацией шага).
