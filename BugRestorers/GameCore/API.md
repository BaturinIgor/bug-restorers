# GameCore API (for UI/ and Game/ authors)

Everything here is in the app module (no `import` needed). All services are
`@MainActor final class X: ObservableObject { static let shared }`. Inject with
`.environmentObject(Economy.shared)` etc. or use `@ObservedObject var economy = Economy.shared`.
Services forward `SaveStore` changes, so observing a service refreshes the view on any save change.

**Do not redefine** these names in UI/ or Game/: `Theme`, `Color(hex:)`, `ButtonKind`, `BulgeButtonStyle`,
`MuseumBackground`, `TopBar`, `PrimaryButton`, `IconButton`, `Popup`, `CoinIcon`, `CoinLabel`, `LivesLabel`,
`TimerLabel`, `TimeFormat`, `Badge`, `ProgressBar`, `RarityStars`, `ProceduralAvatar`, `PolygonShape`,
`GemIcon`, `GemLabel`, `GemShape`, `VIPBadge`, `SkinDef`, `SkinCatalog`, `VIPState`, `Passes`,
`ShieldShape`, `RewardRow`, `RewardItem`, `CoreRNG` (GameCore's SplitMix64; Game/ keeps its own `SplitMix64`),
`CardArt`, `CardDef`, `Reward*`, `PackType`, `BoosterID`, `Currency`, `AvatarParams`.
GameCore never uses the `Species` enum: species are plain strings (`Species.rawValue`).

Build notes: Swift 5 language mode (not Swift 6). Firebase / GoogleMobileAds / UMP are optional at compile time.

---

## App wiring (App/ target)

```swift
// AppDelegate.application(_:didFinishLaunchingWithOptions:)
AppBootstrap.configureFirebase()                         // nonisolated static
// RootView
.task { await AppBootstrap.shared.launch() }             // splash: RC fetch (3 s timeout), start services
.onChange(of: scenePhase) { AppBootstrap.shared.scenePhaseChanged($0) }
```
`AppBootstrap` (ObservableObject): `@Published isReady: Bool`, `@Published progress: Double` (0...1),
`func launch() async`, `func scenePhaseChanged(_ phase: ScenePhase)`,
`func setSetting(_ name: String, _ value: Bool)` — names: `"sound" "music" "vibration" "notifications" "color_blind"`,
`func setLanguage(_ code: String)` (`"system" "en" "ru"`), `func setPlayerName(_ name: String)`, `func deleteAllData()`.

`AppSession.shared`: `startedAt: Date`, `autoOfferShown: Bool`.
`CoreUI.topViewController() -> UIViewController?`.

Consent screen (first launch): `await ConsentService.shared.gatherConsent()` (UMP form if required, then starts ads).
After level 3: `await ConsentService.shared.requestTrackingIfNeeded()` (ATT, once).
Settings: `ConsentService.shared.privacyOptionsRequired: Bool`, `presentPrivacyOptions()`.

Routing rule: show `consent` when `!SaveStore.shared.state.tutorialDone` on first launch, then `tutorial`.

---

## Analytics (`Analytics.swift`)

```swift
Analytics.log(_ event: AnalyticsEvent)                 // adds common params
Analytics.screen(_ name: String, from: String? = nil, screenClass: String? = nil)   // screen_view; call in .onAppear
Analytics.setUserProperty(_ p: UserProperty, _ value: String?)
Analytics.refreshUserProperties()
Analytics.moveSamplingEnabled: Bool                    // log .levelMove only when true
Analytics.currentScreen: String
protocol AnalyticsLogger { func log(_ event: AnalyticsEvent) }   // @MainActor, AnyObject
FirebaseAnalyticsLogger.shared                          // default logger for GameSession
RecordingAnalyticsLogger()                              // tests: .events
```
Screen ids (use exactly): `splash consent tutorial home level_start game pause level_win level_fail pack_open album album_set card_detail collection events event_race event_puzzle event_stamp event_pass event_special event_dig event_board event_merge ad_ladder daily_reward daily_tasks daily_puzzle shop offer lives_empty star_chest settings profile painting_complete vip_paywall monthly_pass year_album`.

`AnalyticsEvent` cases (labels exactly as below; Bool params become 0/1):
- Lifecycle: `appOpenCustom(coldStart:loadMs:)`, `remoteConfigFetched(status:ms:)`, `consentShown`, `consentResult(status:)`, `attPromptShown`, `attResult(status:)`, `notificationPermission(granted:)`, `screenView(screenName:screenClass:fromScreen:)`, `settingsChanged(setting:value:)`, `errorShown(kind:code:)`
- Onboarding: `tutorialBegin`, `tutorialStep(step:stepName:durationSec:)`, `tutorialComplete(durationSec:)`, `level10Reached/level30Reached/level50Reached/level100Reached(daysSinceInstall:)` (logged by Economy)
- Levels (logged by GameSession/UI): `levelStart(level:attempt:isHard:boostersPreselected:source:)`, `levelMove(level:moveIndex:species:cellsEaten:result:)`, `boosterUsed(level:booster:moveIndex:source:)` (Economy.useBooster logs it), `levelComplete(level:attempt:stars:moves:par:durationSec:chargesLeft:boostersUsed:continuesUsed:coinsEarned:)`, `levelFail(level:attempt:moves:cellsLeft:durationSec:)`, `levelContinue(level:method:cost:)` (Economy logs), `levelQuit(level:moves:durationSec:reason:)`, `levelRestart(level:moves:)`, `hintUsed(level:moveIndex:)`, `undoUsed(level:moveIndex:free:)`, `paintingComplete(paintingId:hall:)`, `shareTap(content:itemId:)`, `shareComplete(content:target:)`; round 3 (UI): `starLostHintShown(level:moveIndex:par:)`, `whereLostTap(level:stars:moves:par:found:lostMove:)`, `replayForStars(level:stars:)`
- Economy (auto): `earnVirtualCurrency(currency:value:source:)`, `spendVirtualCurrency(currency:value:itemName:)`, `livesEmpty(level:minutesToNext:)`, `livesRefill(method:)`
- Purchases: `shopOpen(source:)` (UI), `offerShown/offerClick/offerClose` (StoreService), `iapInitiated`, `purchase`, `iapFailed`, `restorePurchases` (auto), `shopMoreTap(tab:)` (UI, round 3)
- Subscriptions (auto, StoreService): `subscriptionStart`, `subscriptionRenew`, `subscriptionCancelDetected`, `subscriptionExpired`, `trialStart`; paywall: `paywallShown/paywallClose` (call `StoreService.paywallShown(placement:)` / `paywallClosed(placement:)`; VIPView does it); `vipDailyClaim` (Economy)
- Passes: `passTierClaim(passType:passId:tier:track:)` (season / monthly / year_album, auto), `passTierSkip` (auto); `passStep` is legacy (no longer logged)
- Ads (auto except where noted): `adRequest`, `adLoadResult`, `adOfferShown(placement:)` (call `AdsService.rewardedOfferShown`), `adOfferClick`, `adShow`, `adRewardEarned`, `adClosed`, `adRevenuePaid` (every paid event), `adImpression` (only if RC `analytics_manual_ad_impression`), `adLadderReward`, `interstitialSkippedRule(rule:)`
- Meta: `packOpen`, `cardReceived`, `setComplete`, `albumComplete`, `starChestOpen`, `cardEquip` (auto), `albumOpen(setId:)`, `cardView(cardId:)`, `packOddsView(packType:)` (call Album helpers), `collectionOpen(tab:)` (UI)
- Events: `eventSeen`, `eventJoin`, `eventProgress`, `eventReward`, `eventComplete`, `raceResult`, `passStep`, `dailyRewardClaim`, `dailyTaskComplete`, `dailyPuzzleComplete`, `achievementUnlocked` (auto), `gcLeaderboardOpen` (GameCenterService.showLeaderboards)

---

## SaveStore / PlayerState

```swift
SaveStore.shared.state: PlayerState                    // read-only snapshot (@Published)
SaveStore.shared.update { (inout PlayerState) in ... } // mutate + save (prefer service methods)
SaveStore(fileURL: nil, cloudSync: false)              // in-memory store for tests/previews
```
Useful `PlayerState` fields: `playerId`, `maxLevel` (highest unlocked), `levelStars[level]`, `levelAttempts`,
`levelsCompletedTotal`, `tutorialDone`, `paintingFragments`, `completedPaintings`, `settings` (`soundOn musicOn
vibrationOn notificationsOn language colorBlindMode playerName`), `purchases.noAds`, `album`, `equippedSkins`,
`daily`, `events`, `race`, `firstTryStreak`, `failStreak`, `totalStars`, `isPayer`, `daysSinceInstall()`,
`gems`, `vip` (VIPState), `monthlyPass`, `yearAlbum`, `ownedSkins`, `gemContinuesThisAttempt`.
Every new field decodes with a default (old saves load unchanged).

---

## Economy (`Economy.shared`)

```swift
var coins: Int; var collectionStars: Int; var eventTokens: Int; var maxLevel: Int
var lives: Int; var maxLives: Int; var hasUnlimitedLives: Bool; var unlimitedLivesUntil: Date?
var nextLifeDate: Date?; var livesFullDate: Date?; func secondsToNextLife(now: Date = Date()) -> Int?
var boosters: [BoosterID: Int]; func boosterCount(_ b: BoosterID) -> Int
func pendingPackCount(_ p: PackType) -> Int; var totalPendingPacks: Int
func stars(forLevel: Int) -> Int
var continueCostCoins: Int; var livesRefillCostCoins: Int; var streakBoosterActive: Bool

func earn(_ c: Currency, _ amount: Int, source: EarnSource)
@discardableResult func spend(_ c: Currency, _ amount: Int, item: String) -> Bool
func canAfford(_ c: Currency, _ amount: Int) -> Bool
func grant(_ reward: RewardBundle, source: EarnSource)          // packs -> pending packs
func takePendingPack(_ p: PackType) -> Bool

// Level flow (GameSession)
func startLevel(_ level: Int) -> Int?                           // attempt #, nil = no lives (show lives_empty)
func completeLevel(level: Int, stars: Int, attempt: Int, durationSec: Int, hardness: Int) -> LevelWinResult
func grantWinDouble(levelCoins: Int)                            // "x2 for video" after the ad reward
func failLevel(level: Int)                                      // "Give up": -1 life, streak reset
func continueWithCoins(level: Int) -> Bool                      // 900 coins
func continueWithAd(level: Int)                                 // after AdsService reward
func consumeFreeUndo(level: Int) -> Bool                        // free undos per attempt: 3 up to level 60, then 1 (daily/event 1)
static func freeUndos(forLevel: Int) -> Int                    // = GameSession.defaultFreeUndos(levelId:)
@discardableResult func useBooster(_ b: BoosterID, level: Int, moveIndex: Int) -> Bool
func boosterPrice(_ b: BoosterID) -> Int                         // RC booster_price_* (270 / 180 / 180)
@discardableResult func buyAndUseBooster(_ b: BoosterID, level: Int, moveIndex: Int) -> Bool   // at boosterPrice(b)
@discardableResult func buyAndUseBooster(_ b: BoosterID, priceCoins: Int, level: Int, moveIndex: Int) -> Bool
func addCrumbCoins(_ n: Int); func markTutorialDone()
func levelRewardCoins(stars: Int, hardness: Int) -> Int; func chestReward(forLevel: Int) -> RewardBundle?
// Lives
func refreshLives(now: Date = Date()); func loseLife()           // quit from pause = loseLife()
func addLives(_ n: Int, method: LivesRefillMethod)              // .ad / .iap / .coins / .timer
func refillLivesWithCoins() -> Bool; func addUnlimitedLives(minutes: Int)
// Paintings / gallery
@discardableResult func recordPaintingFragment(paintingId: String, fragment: Int, totalFragments: Int = 4) -> Bool
func fragmentsDone(paintingId: String) -> [Int]; func isPaintingComplete(_ id: String) -> Bool
@discardableResult func completeHall(_ hallId: String) -> Bool   // grants a gold pack once
```
**Gems (hard currency, `Gems.swift`)**: `var gems: Int`; earn/spend via `earn(.gems, n, source:)` / `spend(.gems, n, item:)`
(logged as earn/spend_virtual_currency, `virtual_currency_name` = `gems`).
```swift
var gemContinuePrice: Int; func continueWithGems(level: Int) -> Bool      // 9 -> 19 -> 39 per attempt (RC); caller grants the extra charges
var livesRefillCostGems: Int; func refillLivesWithGems() -> Bool
func boosterPriceGems(_ b: BoosterID) -> Int; func buyBoosterWithGems(_ b: BoosterID, count: Int = 1) -> Bool
func buyAndUseBoosterWithGems(_ b: BoosterID, level: Int, moveIndex: Int) -> Bool
var goldPacks: [GoldPackDef]; func buyGoldPack(_ id: String) -> Bool      // coins for gems
var skinPriceGems: Int; func buySkinWithGems(_ id: String) -> Bool; func ownsSkin(_:) -> Bool; func unlockSkin(_:source:)
```
**VIP (`VIP.swift`)**: `var isVIP: Bool` (paid, trial or billing grace), `vipState: VIPState`, `vipExtraFreeUndos: Int`
(add to `GameSession.defaultFreeUndos` at launch), `freeUndosIncludingVIP(forLevel:)`, `adLadderMultiplier`,
`vipDailyGems`, `canClaimVIPDaily`, `claimVIPDaily(now:) -> RewardBundle?` (gems + the monthly VIP skin).
VIP also raises `maxLives` / speeds `lifeRegenSeconds` and blocks interstitials (`interstitialBlockReason` = `"vip"`).
`RewardBundle` has `gems` and `skins: [String]` (+ `.gems(n)`, `.skin(id)`, `multiplied(by:)`).
`EarnSource` adds `vip achievement pass exchange`. `CoreSignal` adds `setCompleted(seasonId:setId:)`, `vipChanged(active:)`.

`hardness`: 0 normal, 1 hard (every 5th), 2 very hard (every 20th, coins x2).
`LevelWinResult { level, stars, isFirstCompletion, isNewBestStars, levelCoins, reward: RewardBundle, chest: RewardBundle?, firstTryStreak }`.
After `completeLevel`, `LiveEvents.shared.lastWinUpdates: [EventUpdate]` holds the event progress to animate on `level_win`.

Types: `enum BoosterID: String { ladybug, magnifier, undo }` (+ `symbolName`),
`enum PackType: String { single, common, rare, gold }`,
`enum Currency { coins, lives, booster(BoosterID), stars, eventTokens }`,
`enum EarnSource: String { level, chest, ad, iap, event, daily, album, start, crumbs, refund, other }`,
`struct RewardBundle { coins, lives, unlimitedLivesMinutes, boosters: [String:Int], packs: [String:Int], stars, eventTokens, cards: [String], exclusiveCard; isEmpty; summary; displayItems: [RewardItem]; boosterCount(_:); packCount(_:); static coins(_:), pack(_:_:), booster(_:_:), tokens(_:); + }`.
`enum LivesRegen` (pure math), `enum LivesRefillMethod: String { timer, ad, coins, iap }`.

---

## Ads (`AdsService.shared`)

```swift
@Published rewardedReady: Bool; @Published interstitialReady: Bool; @Published isShowingAd: Bool
var rewardedLeftToday: Int; var canOfferRewarded: Bool
func rewardedOfferShown(_ placement: AdPlacement)               // when a "for video" button appears
func showRewarded(_ placement: AdPlacement, completion: @escaping @MainActor (Bool) -> Void)
func showRewardedAsync(_ placement: AdPlacement) async -> Bool
@discardableResult func showInterstitialIfAllowed(level: Int, afterFail: Bool, placement: AdPlacement = .levelWin,
                                                  completion: @escaping @MainActor () -> Void = {}) -> Bool
func interstitialBlockReason(level: Int, afterFail: Bool, now: Date = Date()) -> String?
```
`enum AdPlacement { continueAttempt, extraLife, doubleReward, secondPack, adLadder, levelWin, toMap, preload }`.
Every earned rewarded video counts toward the ad ladder automatically. Interstitial: call
`showInterstitialIfAllowed(level:afterFail:)` when leaving `level_win` ("Next") or returning to the map; navigate in `completion`.
`AdUnitIDs.rewarded / .interstitial` hold Google TEST ids.

---

## Store (`StoreService.shared`)

```swift
@Published products: [ProductID: Product]; @Published purchaseInProgress: ProductID?
func displayPrice(_ id: ProductID) -> String   // StoreKit displayPrice only; "…" until loaded (no USD fallback)
func priceValue(_:) -> Double; func currencyCode(_:) -> String; func loadProductsIfNeeded() async
var hasNoAds: Bool; var isPayer: Bool
func purchase(_ id: ProductID, placement: String) async -> PurchaseOutcome   // .success(RewardBundle) .cancelled .pending .failed(String)
@discardableResult func restore() async -> Int
// Offers (1 automatic offer per session)
func offer(for trigger: OfferTrigger, now: Date = Date()) -> OfferDef?   // .starter .failStreak .lowCoins .seasonEnd
func offerShown(_ o: OfferDef); func offerClicked(_ o: OfferDef); func offerClosed(_ o: OfferDef)
var starterOfferExpiresAt: Date?
```
`enum ProductID: String { starterPack, coinsS, coinsM, coinsL, coinsXL, packRare, noAds, livesUnlimited1h,
gemsXS, gemsS, gemsM, gemsL, gemsXL, gemsXXL, eventPass, eventPassPlatinum, eventPassUpgrade, monthlyPass,
vipWeekly, vipMonthly, vipYearly }` with `storeId`, `kind` (consumable / nonConsumable / autoRenewable), `contents`,
`fallbackPriceUSD`, `symbolName`, `gemsAmount`, `gemsBonusPercent`, `vipPeriod`, `static shopItems gemPacks vipPlans seasonPassProducts`.
```swift
// VIP subscription (one group "Restorers Club")
var vip: VIPState; func refreshSubscriptionStatus(placement:) async; func appBecameActive()
@Published introEligible: [ProductID: Bool]; func trialDaysIfEligible(_:) -> Int?; func freeTrialDays(_:) -> Int?
func pricePerWeek(_:) -> String?; func showManageSubscriptions() async; var canAutoShowPaywall: Bool
func paywallShown(placement:); func paywallClosed(placement:)
func canPurchase(_:) -> Bool            // false: owned no_ads, pass track already owned, same VIP plan active
func firstPurchaseBonusAvailable(_:) -> Bool; var gemsFirstPurchaseMultiplier: Int   // gem packs x2 once each
func buyOfferWithGems(_ o: OfferDef) -> RewardBundle?   // offers with product "gems"
```
Round 3 (progressive shop, `01` section 17):
```swift
struct ShopReveal: Codable, Equatable { packs = 10, gems = 25, vipPasses = 40 }   // RC shop_reveal_levels; missing keys -> defaults
  func packsOpen(maxLevel:) -> Bool; func gemsOpen(maxLevel:) -> Bool; func vipPassesOpen(maxLevel:) -> Bool
static func ProductID.paywallPlans(weeklyEnabled: Bool, currentPlan: ProductID? = nil) -> [ProductID]   // weekly only with RC vip_weekly_enabled (or active weekly)
static func ProductID.shopTabLimit(_ rcValue: Int) -> Int          // RC shop_tab_max_items, at least 3
nonisolated static func StoreService.autoPaywallCooldownOver(last: Date?, now: Date, days: Int) -> Bool   // AppRouter stores the last time
```
`canAutoShowPaywall` needs max level >= RC `vip_paywall_min_level` (40); the router adds the `vip_paywall_cooldown_days` (3) cooldown.
`OfferTrigger` adds `.lowGems`; `OfferDef` adds `gems`, `reward`, `isGemOffer`.
`ProductID.prefix = "com.bugrestorers."` (replace with the real bundle prefix).
`OfferDef { id, trigger, product, minLevel?, durationH?, threshold?, hours?, productId: ProductID? }`.
Pack products/rewards land in pending packs: open them with `Album.shared.openPendingPack(_:)`.
Every paid product whose contents include packs shows `PackOddsButton(reward:)` / `PackOddsButton(types:)` (UI/ShopView.swift) next to its buy button: loot box odds before purchase. Gem offers with packs are rejected (`StoreService.hasRandomContents`).

---

## Album (`Album.shared`)

```swift
var seasonName: String; var seasonId: String; var seasonEnd: Date?; var seasonStart: Date?
func daysSinceSeasonStart(now:) -> Int; func secondsLeftInSeason(now:) -> TimeInterval; func isGoldBlocked(now:) -> Bool
var sets: [CardSetDef]; var albumCards: [CardDef]; var exclusives: [CardDef]
func card(id: String) -> CardDef?; func cards(inSet: String) -> [CardDef]
func copies(of: String) -> Int; func isOwned(_:) -> Bool; func ownedCount(inSet:) -> Int; func isSetComplete(_:) -> Bool
var uniqueOwnedCount: Int; var totalCards: Int; var progress: Double; var isAlbumComplete: Bool
var unseenCount: Int; func isUnseen(_:) -> Bool; func markSeen(_:)
// Packs
var odds: PackOdds; func oddsTable(for: PackType, now: Date = Date()) -> [(rarity: Int, percent: Double)]
func cardsPerPack(_:) -> Int; func guaranteedRarity(_:) -> Int; func logOddsView(_:)
var nextPendingPack: PackType?
func openPendingPack(_ type: PackType, source: String = "pending") -> PackOpenResult?
@discardableResult func openPack(_ type: PackType, source: String, now: Date = Date()) -> PackOpenResult   // e.g. ad "second pack"
@discardableResult func grantCard(_ id: String, source: String) -> PackCardResult?
func weeklyExclusive(now:) -> CardDef?
// Star chest (300 small / 800 big, once per 24 h; packs go to pending)
var starChestAvailableAt: Date?; func canOpenStarChest(_ k: StarChestKind) -> Bool
func openStarChest(_ k: StarChestKind) -> RewardBundle?
// Species levels & looks (species = Species.rawValue)
func uniqueCards(ofSpecies: String) -> Int; func speciesLevel(_ species: String) -> Int
static func speciesLevel(forUniqueCount: Int) -> Int
func bonusChargeSpecies(among: [String]) -> String?     // +1 charge on a level (RC species_bonus_enabled)
func isGoldenLook(_ species: String) -> Bool
@discardableResult func equip(_ cardId: String) -> Bool  // "Take into squad"
func equippedCard(for species: String) -> CardDef?; func equippedArt(for species: String) -> CardArt?
func logAlbumOpen(setId: String = "all"); func logCardView(_ id: String)
```
`CardDef { id, setId, species, rarity 1...5, nameEn/nameRu, factEn/factRu, art: CardArt, exclusive, week?, name, fact }` (localized `name`/`fact`).
`CardArt { shell, shell2 (hex), pattern, eyes, accessory, glow; patternKind: CardPattern; eyesKind: CardEyes; accessoryKind: CardAccessory }`
— `CardPattern { none dots stripes spots zigzag stars }`, `CardEyes { round sleepy big }`, `CardAccessory { none crown hat bow glasses flower horn }`. Use `Color(hex: art.shell)`.
`CardSetDef { id, nameEn, nameRu, name, color (hex), symbol (SF Symbol), reward }`.
`PackOpenResult { packType, source, cards: [PackCardResult], completedSets: [String], albumCompleted, bonusReward }`,
`PackCardResult { id, card, isNew, starsGained }` ("NEW" / "duplicate +N stars").
`StarChestKind { small, big; cost; reward }`.

---

## Daily systems (`DailySystems.shared`)

```swift
var todayKey: String; var nextResetDate: Date; var loginStreak: Int
// 7-day reward
static let rewardCycle: [RewardBundle]; var rewardCycleDay: Int (0...6); var canClaimDailyReward: Bool
func shouldAutoShowDailyReward() -> Bool; func claimDailyReward() -> RewardBundle?
// Tasks (3 per day, reward: event tokens)
var tasks: [DailyTaskProgress]      // id, kind ("win_levels" "use_boosters" "watch_ad"), target, progress, claimed, rewardTokens, isDone
func claimTask(_ id: String) -> RewardBundle?; var unclaimedDoneTasks: Int
// Ad ladder
var adsWatchedToday: Int; var ladderSteps: [AdLadderStep]  // step, reward
func isLadderStepReached(_:) -> Bool; func isLadderStepClaimed(_:) -> Bool
var claimableLadderSteps: [AdLadderStep]; var nextLadderStep: AdLadderStep?
func claimLadderStep(_ step: Int) -> RewardBundle?
// Daily puzzle
static func dailyPuzzleSeed(for: Date = Date()) -> UInt64       // yyyymmdd (UTC)
var todayPuzzleResult: DailyPuzzleResult?; var dailyPuzzleStreak: Int
func recordDailyPuzzle(moves: Int, par: Int, stars: Int, moveLog: [String])
```
Watching a ladder video: `AdsService.shared.showRewarded(.adLadder) { ok in ... }`, then let the player claim steps.

---

## Live events (`LiveEvents.shared`)

```swift
@Published schedule: [LiveEventDef]; @Published lastWinUpdates: [EventUpdate]
var now: Date; var rewardsBlocked: Bool                    // clock-tamper guard (> 10 min off server time)
var activeEvents: [LiveEventDef]; func upcomingEvents(withinDays: Double = 7) -> [LiveEventDef]
func activeEvents(of: LiveEventType) -> [LiveEventDef]; var activePass: LiveEventDef?; var isDoubleCardsActive: Bool
func event(id:) -> LiveEventDef?; func timeLeft(_:) -> TimeInterval
func progress(for: LiveEventDef) -> EventProgress; func goal(for:) -> Int; func progressValue(for:) -> Int
func markSeen(_:); func isJoined(_:) -> Bool; func join(_:)               // race needs an explicit join
func tiers(for:) -> [EventTier]; func claimableTiers(for:) -> [EventTier]
func claimPassStep(_ e: LiveEventDef, step: Int, track: String) -> RewardBundle?   // "free" / "gold"
// dig / board token events (LiveEventsDigBoard.swift): wins give brushes / dice rolls (EventProgress.tokens)
func startTokenEvent(_:); func eventTokenCount(_:) -> Int; func buyTokenPack(_:) -> Bool   // gems, max 5 per event
func digTap(_:cell:) -> DigOutcome?; func digGolden(_:cell:) -> DigOutcome?; func digUseBellows(_:) -> Int?; func digUseMagnifier(_:) -> Int?
func digState(_:) -> DigProgress; func digLayout(_:floor:) -> DigFloorLayout; func rollBoardDice(_:) -> BoardMove?; func boardState(_:) -> DiceBoardProgress
@discardableResult func claimPending(_ e: LiveEventDef) -> RewardBundle
@discardableResult func activatePassGold() -> Bool; @discardableResult func activatePassPlatinum() -> Bool
func hasGoldTrack(_:) -> Bool; func hasPlatinumTrack(_:) -> Bool    // tracks: "free" "gold" "platinum" (tier ids "<track>_<k>")
var passSkipCostGems: Int; @discardableResult func skipPassTierWithGems(_ e: LiveEventDef) -> Bool
// Race
var race: RaceState?; func raceStandings() -> [RaceEntry]; func claimRaceReward() -> RewardBundle?; func dismissFinishedRace()
func addSpecialProgress(eventId: String, amount: Int = 1)   // "Masterpiece of the week" fragment done
func refresh()
```
`LiveEventType { race, puzzleEvent, stamp, pass, double, special }` with `screenId`, `symbolName`, `title`.
`LiveEventDef { id, type, start, end, params, kind; int(_:_:), double(_:_:), doubles(_:), string(_:) }`.
`EventTier { id, threshold, reward, track }`, `EventUpdate { eventId, type, before, after, goal, rewards }`.
`RaceState { eventId, joinedAt, endsAt, goal, bots, playerProgress, playerFinishedAt, finalPlace, rewardClaimed }`,
`RaceEntry { id, name, avatar: AvatarParams, isPlayer, progress, finishedAt, place }`.
`RaceBots.playerAvatar(playerId:name:) -> AvatarParams` (profile avatar).

---

## Passes (`Passes.shared`, `Passes.swift`)

```swift
// Monthly pass: 30 login days, free + premium (monthly_pass) reward per day
var monthly: MonthlyPassState; var monthlyConfig: MonthlyPassConfig; var monthlyDays: Int; var hasMonthlyPremium: Bool
func registerLogin(now:); func canClaimMonthly(day:premium:) -> Bool; func isMonthlyClaimed(day:premium:) -> Bool
func claimMonthly(day:premium:) -> RewardBundle?; var monthlyClaimableCount: Int; func activateMonthlyPremium(now:)
// Yearly album: sets across the 6 album seasons of the year
var yearConfig: YearAlbumConfig; var yearAlbum: YearAlbumState; var yearSetsDone: Int; var yearProgress: Double
func canClaimYearMilestone(_ sets: Int) -> Bool; func claimYearMilestone(_:) -> RewardBundle?
var canClaimYearFinal: Bool; func claimYearFinal() -> RewardBundle?; var yearClaimableCount: Int
```
Skins: `SkinCatalog.skin(id) -> SkinDef?`, `vipSkinId(for:)`, `passSkinId(eventId:)`, `legendSkinId(yearId:)`,
`shopSkinIds(now:)`; `Album.equipSkin(_:)`, `Album.equippedSkin(for:)`; `Album.equippedArt(for:)` resolves skins too.
Star chest: `Album.starChestSkipCostGems(now:) -> Int?`, `skipStarChestTimerWithGems() -> Bool`.

## Other services

- `NotificationsService.shared`: `authorized`, `shouldAskPermission` (legacy: from notifications_ask.fallback_level 20; beats use OnboardingDirector.shouldAskNotifications), RC window [9,21) and max_per_day 2, parcel_ready notification, `requestPermission() async -> Bool`, `reschedule() async`, `cancelAll()`.
- `GameCenterService.shared`: `isAuthenticated`, `authenticate()`, `showLeaderboards()`, `showAchievements()`, `submitDailyPuzzle(moves:)`, `submit(_:to:)`, `unlock(_:)`, `evaluateAchievements()`. Enums `Leaderboard`, `Achievement` (ids = prefix + "lb."/"ach." + raw).
- `Haptics.shared`: `prepare() tap() crunch(step:) light() medium() heavy() success() warning() error() selection()`.
- `SoundEngine.shared`: `play(_ sfx: Sfx, volume:)` with `Sfx { click crunch win fail packOpen coin yum cardFlip }`, `playCrunch(step: Int)` (pitch rises per cell), `updateMusic()`, `setSuspended(_:)`.
- `RemoteConfigService.shared`: `string/int/double/bool/date(_ key: RCKey)`, `json(_:as:)`, `levelOverride(level:) -> [String: Int]` (e.g. `["slack": 2]`), `needsForceUpdate`, `revision`.
- `CoreLocale.isRussian`, `CoreLocale.languageCode`.
- `DayKey.key(for:)`, `ISODate.parse(_:)`.

---

## Theme & components (`UIKitBits/`)

```swift
Theme.background backgroundDeep gold goldDark goldLight cream creamDark ink inkSoft textOnDark textOnDarkSoft
      accent accentDark green red blue purple heart coin dim hardLabel veryHardLabel
Theme.grimeColors: [Color] (6); Theme.rarityColor(_ r: Int); Theme.hueColor(_ h: Double, saturation:brightness:)
Theme.goldGradient goldFrameGradient creamGradient vignette
Theme.font(_ size: CGFloat, _ weight: Font.Weight = .bold) / Theme.font(_ style: Font.TextStyle, _ weight:)
Theme.titleFont headlineFont bodyFont captionFont numberFont; cornerRadius 18, panelCornerRadius, buttonDepth 4
Color(hex: "#RRGGBB", opacity: 1)
BulgeButtonStyle(kind: ButtonKind = .primary, cornerRadius:, fullWidth:, fontSize:)   // ButtonKind: primary secondary green red blue gold
View.goldFrame(cornerRadius:lineWidth:)  View.creamPanel(cornerRadius:padding:)  View.museumBackground()  View.bulgeStyle(_:fullWidth:fontSize:)
MuseumBackground()
PrimaryButton(_ title: String, systemImage: String? = nil, kind: .primary, fullWidth: false, fontSize: 20, action:)
IconButton(_ systemName: String, size: 44, kind: .gold, action:)
CoinIcon(size:)  CoinLabel(amount:size:onPlus:)  LivesLabel(size:onTap:)
TimerLabel(until: Date, prefix: String? = nil, font:, color:, systemImage: "clock.fill", onFinish:)
TimeFormat.short(_ seconds: Int) -> String
Badge(count: Int) / Badge(text: String)
TopBar(onCoinsTap:onLivesTap:onSettingsTap:onGemsTap:onVIPTap:)   // shows gems + VIP badge; onGemsTap defaults to onCoinsTap
GemIcon(size:)  GemLabel(amount:size:onPlus:)  VIPBadge(size:)
Popup(title: String, onClose: (() -> Void)?) { content }
ProgressBar(value: Double, height: 18, tint: Theme.green, label: String?)
RarityStars(rarity: Int, size: 12)
ProceduralAvatar(params: AvatarParams, size: 44)
RewardRow(reward: RewardBundle, iconSize: 22, textColor: Theme.ink)
```

---

## Typical flows

1. **Level start**: `guard let attempt = Economy.shared.startLevel(n) else { show lives_empty }`; preselected boosters → `useBooster` when applied; `Album.shared.bonusChargeSpecies(among:)` for the +1 charge.
2. **Win**: `let r = Economy.shared.completeLevel(...)`; log `.levelComplete(... coinsEarned: r.levelCoins)`; animate `r.reward` and `LiveEvents.shared.lastWinUpdates`; "x2 for video" → `AdsService.showRewarded(.doubleReward)` → `grantWinDouble(levelCoins:)`; "Next" → `showInterstitialIfAllowed(level:afterFail: false)` → if `Album.shared.nextPendingPack != nil` go to `pack_open`.
3. **Fail**: continue for coins (`continueWithCoins`) or ad (`showRewarded(.continueAttempt)` → `continueWithAd`), once per attempt; "Give up" → `failLevel(level:)`; offer check `StoreService.offer(for: .failStreak)`.
4. **Pack open**: `Album.shared.openPendingPack(type)` → show `result.cards` one by one; "Odds" → `oddsTable(for:)` + `logOddsView`.
5. **Painting**: after each fragment `Economy.recordPaintingFragment(...)`; `true` → `painting_complete` screen + `Analytics.log(.paintingComplete(...))`.

---

# v2 APIs (docs 09 + 10, agent A) — contract for UI/ and App/

Everything below is implemented in GameCore/ with real logic (no `fatalError`). Old APIs keep working; deprecated
ones are marked. Same module, no imports. RC keys of `09` §9 and `10` §5.6 live in `RCKey` (+ plist + JSON).

**Breaking enum growth (update exhaustive switches in UI/ and App/ — add the cases or a `default:`):**
`BoosterID` gains `net, anthill, xray, vacuum, rainbow`; `ProductID` gains `offerBossS, offerBossM, offerBossL,
jokerBundle, photoPack, collectorMonthly`; `OfferTrigger` gains `bossFail, rescueNoGems, setLastCard, livesOut,
passMid, lapsedReturn, collectorMonthly`; `EarnSource` gains `boss, museum, photo, joker, gift, parcel, raceTutorial`;
`AdPlacement` gains `adChest, adGoal` (`secondPack` stays, deprecated, never offered).
`Currency` gains `.blestki` (same balance as `.stars` = `collectionStars`), `.museumStars`.

## Boosters (`Economy`, `Boosters.swift`)
```swift
enum BoosterID { ladybug, magnifier, undo, net, anthill, xray, vacuum, rainbow }
  static let legacy: [BoosterID]          // ladybug, magnifier, undo (old 3-slot UIs)
  static let inLevel: [BoosterID]         // ladybug, magnifier, undo, xray, vacuum, rainbow
  static let preLevel: [BoosterID]        // net, anthill (chosen on level_start, max RC level_start_max_boosters = 2)
  var isPreLevel: Bool; var nameKey: String ("booster.<raw>.name"); var ruleKey: String ("booster.<raw>.rule")
  var symbolName: String                  // SF Symbols for all 8
Economy:
  func boosterUnlockLevel(_ b: BoosterID) -> Int            // RC booster_unlock_levels (doc 10 change 7: undo/magnifier 13)
  func isBoosterUnlocked(_ b: BoosterID) -> Bool            // maxLevel >= unlock level
  var unlockedBoosters: [BoosterID]
  func boosterPrice(_ b: BoosterID) -> Int                  // coins; 0 = not sold for coins (vacuum, rainbow)
  func canBuyWithCoins(_ b: BoosterID) -> Bool
  func boosterPriceGems(_ b: BoosterID) -> Int              // RC gems_booster_prices (all 8)
  var boosterInventoryCap: Int                              // 9
  @discardableResult func addBoosters(_ b: BoosterID, _ n: Int, source: EarnSource) -> BoosterAddResult
                                                            // cap 9, surplus -> 50 coins each (booster_overflow_coins)
  @Published var lastBoosterOverflow: BoosterAddResult?    // UI toast "Склад полон: +50 монет"; set nil after showing
  @discardableResult func buyBoosterWithCoins(_ b: BoosterID, count: Int = 1) -> Bool   // into stock
  func randomFreeBooster(seed: UInt64) -> BoosterID         // unlocked, never rainbow (free drops)
  var pendingBoosterGifts: [BoosterID]                      // unlocked but gift (2 each, booster_unlock_gift) not yet granted
  @discardableResult func grantBoosterUnlockGifts() -> [BoosterID]   // called by completeLevel; anthill gift on level 44
struct BoosterAddResult: Equatable { booster: BoosterID; added: Int; overflow: Int; overflowCoins: Int }
```
Pre-level boosters are taken at launch with `useBooster(_:level:moveIndex:)` — **except `net`**: arm it with
`LevelLaunchOptions.net = true` and call `Economy.consumeNet(level:)` only when `GameSession.netTriggered` is true
on the win (a win in `par` moves does not spend it). Pre-level purchase: `buyAndUseBooster` / `buyAndUseBoosterWithGems`
work for all 8 (coins only where `canBuyWithCoins`). Analytics `booster_pre` is logged by `Economy.logPreLevelBooster`.
Streak: 3 first-try wins in a row now give a free **Net** (`streakNetActive`, replaces the free ladybug; `streakBoosterActive` deprecated = same value).

## Level launch, bosses, win (`Economy`)
```swift
struct LevelLaunchOptions: Equatable { var tryOnSkinId: String? = nil; var freeAttempt = false; var bossMercy = false
                                       var net = false; var anthill = false; static let none }
func startLevel(_ level: Int) -> Int?                                   // unchanged (resets continue ladder)
func startLevel(_ level: Int, options: LevelLaunchOptions) -> Int?      // freeAttempt / tryOn: no lives needed
func isBossLevel(_ level: Int) -> Bool                                  // RC boss_levels (= LevelDef.isBoss of the JSON)
var bossLevels: BossLevelsConfig                                        // Game/ type, see Game/API.md
func bossFailStreak(level: Int) -> Int
func bossMercyAvailable(level: Int) -> Bool                             // >= boss_mercy_after_fails (4) fails in a row, once per boss
func consumeBossMercy(level: Int)                                       // when the launch uses it (+1 charge)
func isHardLevel(_ level: Int, difficulty: Int? = nil) -> Bool        // doc 10: 13 = first "hard restoration" (orange)
func consumeNet(level: Int)
func logPreLevelBooster(_ b: BoosterID, level: Int, source: String)    // inv / coins / gems / gift
completeLevel(level:stars:attempt:durationSec:hardness:)                // now also: museum stars, boss x3 coins /
                                                                        // +3 tokens / +1 museum star / +5 blestki (first win),
                                                                        // booster unlock gifts, chest from RC level_chest
LevelWinResult += isBoss: Bool, museumStarsGained: Int, blestkiGained: Int, boosterGifts: [BoosterID],
                  canDoubleForAd: Bool, isTryOn: Bool
func completeLevel(level:stars:attempt:durationSec:hardness:options: LevelLaunchOptions) -> LevelWinResult
func failLevel(level: Int, options: LevelLaunchOptions)                  // freeAttempt/tryOn: no life lost; boss fail streak
func levelRewardCoins(stars:hardness:) -> Int                           // 20 + 10/star (RC); x2 very hard; boss x3 in completeLevel
func comboBonusCoins(_ raw: Int) -> Int                                 // min(raw, combo_bonus_cap 20)
func chestReward(forLevel:) -> RewardBundle?                            // RC level_chest every 10: 50 coins, 1 booster, 1 common pack
```

## Continue = "Спасти попытку" (`Economy`, `Rescue.swift`)
```swift
struct ContinueOffer: Equatable { k: Int /*1...3*/; package: RescuePackage /*Game/*/; coinsPrice: Int? /*only k == 1*/
                                  gemsPrice: Int; adAllowed: Bool /*only k == 1*/; freeGift: Bool /*first rescue ever*/ }
func continueOffer(level: Int) -> ContinueOffer?        // nil after the 3rd continue of the attempt
var continuesThisAttempt: Int
var continuePackages: [RescuePackage]                   // RC continue_packages [[2,0],[2,1],[3,2]]
var firstRescueFreeAvailable: Bool; func consumeFirstRescue()
func continueWithGift(level: Int) -> Bool               // free first rescue; logs level_continue method "gift"
continueWithCoins(level:) / continueWithAd(level:) / continueWithGems(level:)   // now count k, respect caps, log k + package
var rescueNearCells: Int /*5*/; var rescueNearPct: Int /*10*/
func logRescueShown(level: Int, info: RescueInfo)       // rescue_shown
```
Apply the package with `GameSession.applyRescue(_:)` (Game/). Lives: a continue never takes a life; "Сдаться" → `failLevel`.

## Blestki (sparkles) = `collectionStars` (`Blestki.swift`)
```swift
var blestki: Int                                         // == collectionStars
func earnBlestki(_ n: Int, source: String)               // logs earn_virtual_currency name "blestki"; sources RC blestki_sources
@discardableResult func spendBlestki(_ n: Int, item: String) -> Bool
func blestkiSourceAmount(_ key: String) -> Int           // gold_frame 2, boss_first_win 5, room_done 10, masterpiece_done 10
var blestkiInflowPerDay7: Double                         // 7-day average inflow (min 1), for the Dream ETA
var blestkiBucket: String                                // 0-100 / 100-500 / 500-1500 / 1500+
```

## Feature reveal, badges, popups (`FeatureGate.swift`, `PopupQueue.swift`)
```swift
enum Feature: String, CaseIterable { topBar, museum, today, collections, skins, shop, adLadder, photo, events, gems,
    pass, vip, dailyPuzzle, masterpiece, goldenHallTeaser, museumCash, levelStartPopup }   // rawValue = RC key
    var rcKey: String                                    // "top_bar", "golden_hall_teaser", ...
typealias FeatureUnlocks = FeatureGate
@MainActor final class FeatureGate: ObservableObject {
    static let shared: FeatureGate
    func isRevealed(_ f: Feature) -> Bool                // maxLevel >= ui_reveal_levels[f]; onboarding.enabled=false -> doc 09 table
    func revealLevel(_ f: Feature) -> Int
    func revealed(atLevel level: Int) -> [Feature]       // features whose reveal level == level
    func newlyRevealed() -> [Feature]                    // revealed but not yet announced (UI shows, then markAnnounced)
    func markAnnounced(_ f: Feature)                     // logs feature_unlocked once
}
enum BadgePlace: String { today, museumTask, collections, events, shop, pass, album, skins, photo }
enum BadgeValue: Equatable { none, dot, count(Int) }
@MainActor final class Badges: ObservableObject {
    static let shared
    func badge(_ p: BadgePlace) -> BadgeValue            // count only for claimable things (09 §7.3)
    func homeBadges() -> [BadgePlace]                    // at most RC home_badges_max (2), "today" first
    func markVisited(_ p: BadgePlace)                    // count -> dot if something is still claimable
}
enum PopupKind: String { unclaimedPurchase, dailyReward, eventEnding, offer, pack, featureUnlock, museumTaskReady,
                         beat, boosterGift, parcel }
struct PopupRequest: Identifiable, Equatable { let id: String; let kind: PopupKind; let payload: String?; var priority: Int }
@MainActor final class PopupQueue: ObservableObject {
    static let shared
    @Published private(set) var pending: [PopupRequest]
    var sessionStartShown: Int                            // limit RC popup_session_start_max (1)
    func sessionStartPopup(candidates: [PopupRequest]) -> PopupRequest?   // highest priority (09 §7.4), counts the slot
    func enqueue(_ r: PopupRequest)                       // dedup by id
    func nextAfterWin() -> PopupRequest?                  // at most one per win; nil while rescueVisible / after a fail
    var rescueVisible: Bool                               // set by UI while level_rescue is on screen (blocks offers)
    func markShown(_ r: PopupRequest); func newSession()
    static func priority(_ k: PopupKind) -> Int
}
```

## Onboarding (`OnboardingDirector.swift`)
```swift
enum BeatID: String { topBar, museumIntro, att, tryOnOffer, today, firstPacks, raceTeaser, lobbyOpen, goldenDoors,
                      parcel, nextBug, adLadder, photoIntro, chest }
enum PreLevelScene: Equatable { case newSpecies(String), firstHard(gift: RewardBundle), tryOn(skinId: String) }
struct Beat: Identifiable, Equatable { let id: BeatID; let isScene: Bool; let isSystemPrompt: Bool; let byTime: Bool }
@MainActor final class OnboardingDirector: ObservableObject {
    static let shared
    var enabled: Bool                                    // RC onboarding.enabled
    var isFirstSession: Bool                             // until first background > session_gap_min or session_max_min
    var sessionNumber: Int; var sessionSeconds: Int; var secondsSinceInstall: Int
    func beatAfterWin(level: Int) -> Beat?               // at most one; others wait in the queue; time insurances (10 §2.6)
    func preLevelScene(level: Int) -> PreLevelScene?     // new species 11/21/31/121, first hard 13 (gift granted by markShown)
    func markShown(_ id: BeatID)                         // logs onboarding_beat / cliffhanger_shown, grants beat gifts
    func markPreLevelSceneShown(_ s: PreLevelScene)      // grants the 13th-level gift once
    func tryOnAccepted(_ accepted: Bool)                 // "Не сейчас" -> one retry after level 12
    var quickWinScreen: Bool                             // levels 1-3 (onboarding.quick_win_levels) -> short win screen
    func isQuickWin(level: Int) -> Bool
    var nextBugHint: (species: String, level: Int)?      // "Через 1 уровень: новый жук"
    var lastBeat: BeatID?
    func logMoment(_ beat: String, level: Int)           // first_glutton / first_visitor / new_species ... (onboarding_beat)
    func tutorialStep(_ step: Int, name: String)         // tutorial_step 1..8 (doc 10 change 21)
    func sessionDidBackground(); func sessionDidBecomeActive()   // AppBootstrap calls them (session_summary)
}
```

## Museum (`Museum.swift`, content `Resources/museum.json`)
```swift
enum DecorVariant: String, Codable, CaseIterable { free1, free2, luxury, premium }
enum FrameTier: String { none, wood, silver, gold }
struct MuseumTask: Equatable, Identifiable { let roomId: String; let index: Int; let titleKey: String; let stars: Int
    let isIntro: Bool; let hasPremium: Bool; let template: String; var id: String }
struct MuseumRoomDef: Equatable { id; nameKey; stars; taskCosts: [Int]; introFree: Bool; levels: ClosedRange<Int>; paintingHall: String? }
struct MuseumRoomState: Codable, Equatable { id; tasksDone: Int; chosen: [Int: String] /*task -> DecorVariant raw*/;
    owned: [String] /*"<task>:<variant>"*/; completed: Bool; completedAt: Date? }
struct DecorOption: Equatable { variant: DecorVariant; template: String; params: [String: String] }   // museum.json
@MainActor final class Museum: ObservableObject {
    static let shared
    var isUnlocked: Bool                                 // maxLevel >= museum_unlock_level (4) && museum_enabled
    var stars: Int                                       // museumStars balance
    var starsEarnedTotal: Int
    var roomDefs: [MuseumRoomDef]; var rooms: [MuseumRoomState]
    var currentRoom: MuseumRoomDef?; var currentTask: MuseumTask?
    func tasks(roomId: String) -> [MuseumTask]
    func isRoomOpen(_ roomId: String) -> Bool            // lobby from level 4, others from their first level
    var introTaskPending: Bool; func performIntro()      // free intro task: hangs painting 1 (logs tutorial_complete)
    func canPerform(_ t: MuseumTask) -> Bool
    @discardableResult func perform(_ t: MuseumTask, variant: DecorVariant) -> Bool   // stars + coins/gems taken here
    func options(for t: MuseumTask) -> [DecorOption]
    func ownedVariants(_ t: MuseumTask) -> [DecorVariant]; func chosenVariant(_ t: MuseumTask) -> DecorVariant?
    @discardableResult func choose(_ v: DecorVariant, for t: MuseumTask) -> Bool       // free switch among owned
    func buyVariant(_ v: DecorVariant, for t: MuseumTask) -> Bool                       // later upgrade (luxury / premium)
    func luxuryPrice() -> Int; func premiumPrice() -> Int // 250 + 3 x maxLevel; 59 gems
    var premiumUnlocked: Bool                            // gems revealed (25)
    func visitorsCount(roomId: String) -> Int            // min(8, 1 + tasks/2 + paintings/3)
    func paintings(inRoom roomId: String) -> [String]
    var featuredPaintingId: String?                      // "Новая реставрация": last completed painting
    func paintingStars(_ paintingId: String) -> Int      // sum of best stars of its 4 levels (0...12)
    func frameTier(paintingId: String) -> FrameTier      // 4-7 wood, 8-10 silver, 11-12 gold
    var goldFrameCount: Int
    var cash: Int; var cashCap: Int; var cashUnlocked: Bool; @discardableResult func collectCash() -> Int
    func grantStars(level: Int, stars: Int, previousStars: Int, isBoss: Bool) -> Int   // Economy.completeLevel calls it
    @Published var lastRoomDone: String?                 // room id completed just now (scene "Вестибюль открыт!")
    func roomTitle(_ roomId: String) -> String           // owns the key format: name_key ("museum.room.<id>"), wings -> "museum.room.wing"
    func taskTitle(_ task: MuseumTask) -> String         // title_key ("museum.task.<key>"), fallback readable template
}
```

## Golden Hall, Showcase, skins (`GoldenHall.swift`, `Showcase.swift`, `Skins.swift`, `Resources/skins.json`)
```swift
enum PayCurrency: String { gems, blestki }           // (Currency stays the economy enum)
struct GoldenTask: Equatable, Identifiable { index: Int; titleKey: String; blestki: Int; gems: Int; done: Bool; variant: Int?; id }
@MainActor final class GoldenHall: ObservableObject {
    static let shared
    var isTeaserVisible: Bool; var isUnlocked: Bool; var progress: (have: Int, need: Int)
    var tasks: [GoldenTask]; func buy(taskIndex: Int, variant: Int, currency: PayCurrency) -> Bool
    func setVariant(taskIndex: Int, variant: Int)
    var slots: [String]; func setSlot(_ i: Int, paintingId: String)
    var pedestalSkinId: String? { get set }; var isComplete: Bool; var specialVisitors: [String]
    var expansionPrices: (blestki: [Int], gems: [Int])
    func taskTitle(_ task: GoldenTask) -> String         // title_key ("golden.task.<key>"), fallback "Task N"
}
enum SkinRarity: String, Codable, CaseIterable { common, rare, epic, legendary, mythic }
struct SkinSlots: Codable, Equatable { var look: String; var run, bite, trail, sfx, feast, idle: String? }
SkinDef += rarity: SkinRarity, slots: SkinSlots, setId: String?, nameKey: String, allSpecies: [String] (mythic = 5),
           releaseMonth: Int?, palette: [String], fx: [String: [String: Double]] (per slot numeric params),
           sources: [String], priceGems: Int?, priceBlestki: Int?, priceCoins: Int?, sellable: Bool
           (`species` stays the primary species String; existing init still works)
struct SkinSetDef { id; nameKey; skinIds: [String]; bonus3: String; bonus5Feast: String?; bonus5Decor: String?; bonus5Frame: String? }
struct CosmeticDef { id; kind: ShowcaseKind; nameKey; rarity; priceGems; priceBlestki; palette; fx; sellable }
SkinCatalog.all: [SkinDef] (skins.json); SkinCatalog.sets; SkinCatalog.frames; SkinCatalog.pedestals; SkinCatalog.cosmetic(_:)
SkinCatalog.skin(_:) resolves skins.json ids first, then procedural vip_/pass_/legend_/shop_ ids (unchanged)
SkinCatalog.setBonus(_ setId: String) -> (visitorsCostume: Bool, feast: String?, decor: String?, frame: String?)
Economy: equipSkin via Album.equipSkin (unchanged; multi-species skins equip on every species) ; ownedSkins
enum ShowcaseKind: String { skin, frame, pedestal, goldenDecor, setRest }
struct ShowcaseItem: Identifiable, Equatable { id; kind; rarity: SkinRarity; priceGems: Int?; priceBlestki: Int?; isOwned: Bool; releasedAt: Date; setId: String? }
struct TryOnPlan: Equatable { skinId: String; level: Int; isReplay: Bool }   // B maps it to LevelStartRequest.campaign(level)
@MainActor final class Showcase: ObservableObject {
    static let shared
    var items: [ShowcaseItem]; var hero: ShowcaseItem?   // "Легенда недели" (hero_rotation_days 14)
    func items(kind: ShowcaseKind?) -> [ShowcaseItem]
    func showBlestkiPrice: Bool; var showGemsPrice: Bool  // levels 10 / 25 (properties)
    func buy(_ item: ShowcaseItem, currency: PayCurrency) -> Bool
    func setRestPriceGems(_ setId: String) -> Int?; func setRestPriceBlestki(_ setId: String) -> Int?
    func buySetRest(_ setId: String, currency: PayCurrency) -> Bool
    var dream: ShowcaseItem?; func setDream(_ id: String?)
    func etaDays(_ item: ShowcaseItem) -> Int?           // nil = already affordable
    var dreamReached: Bool                               // logs wishlist_reached once
    func canTryOn(_ skinId: String) -> Bool              // tryon_daily_max 3, tryon_per_item_hours 24
    func tryOnPlan(_ skinId: String) -> TryOnPlan?       // next campaign level, or last non-boss won level if next is a boss
    func startTryOn(_ plan: TryOnPlan, placement: String) // logs tryon_start, counts the limit
    func endTryOn(_ plan: TryOnPlan, won: Bool, stars: Int, nextAction: String, placement: String = "showcase")
    func applyFrame(_ frameId: String, paintingId: String) -> Bool   // gold-framed paintings only
    func frame(for paintingId: String) -> String?
    func setPedestal(_ pedestalId: String); var pedestalId: String?
    func isArchived(_ item: ShowcaseItem, now: Date) -> Bool          // seasonal items after archive_after_days
    func logView(placement: String)
}
```

## Ads v2 (`AdsService`, `DailySystems`, `AdRewards.swift`)
```swift
AdsService:
  var rewardedLeftToday: Int                    // hard cap ads_daily_cap 15
  var voluntaryLeftToday: Int                   // soft cap ads_soft_cap 12 (ladder ends)
  func canOfferRewarded(_ p: AdPlacement) -> Bool   // per placement: ladder/goal need soft cap; continue/life need hard cap
  func doubleAvailable(stars: Int, isBoss: Bool) -> Bool   // ads_double_daily_cap 2, rule "3stars_or_boss"
  func lifeAdAvailable: Bool                    // ads_life_daily_cap 3 (property)
  func interstitialBlockReason(level:afterFail:afterBoss:now:) -> String?   // + daily_cap, after_rewarded, min_wins,
                                                // after_boss, first_session (old 3-arg version still works)
  func showInterstitialIfAllowed(level:afterFail:afterBoss:placement:completion:) -> Bool
DailySystems:
  var rewardCycle: [RewardBundle]               // RC daily_reward_cycle (static rewardCycle deprecated)
  var adGoal: (watched: Int, target: Int, claimed: Bool); func claimAdGoal() -> RewardBundle?   // ad_goal_chest, step 3
  var adChestSeals: Int; var adChestTarget: Int; var canOpenAdChest: Bool; func openAdChest() -> RewardBundle?
  var weekSeals: Int; var weekSealsTarget: Int  // 3 seals per ISO week -> exclusive card
  ladder: step 3 reward {"chest":"ad_goal"} is claimed through claimLadderStep (grants the goal chest);
  task rewards: daily_tasks_reward (4 tokens + 20 coins)
```

## Store v2 (`StoreService`, `Products.swift`, `Offers.swift`)
```swift
enum PlayerSegment: String { nonpayer, lapsed, minnow, dolphin, whale }
StoreService: var segment: PlayerSegment; func refreshSegment()
  func offer(for trigger: OfferTrigger, now: Date = Date()) -> OfferDef?   // + offers_global coolers, first_session_quiet,
                                                                          //   min_session (starter from session 2), segments
  func offerClosed(_:) counts "3 closes in a row -> 7 days sleep"
  func isProductEnabled(_ id: ProductID) -> Bool   // RC products_enabled (soft launch: offer_boss_s + joker_bundle only)
OfferDef += segments: [String]?, maxRarityMissing: Int?, day: Int?, minSteps: Int?, minSession: Int?
ProductID new: offerBossS 1.99, offerBossM 4.99, offerBossL 9.99, jokerBundle 4.99, photoPack 2.99, collectorMonthly 19.99
RewardBundle += jokers: [String: Int] ("silver"/"gold"), photos: Int, frames: [String]
ProductID new (Dec 11): greenhouseKit 2.99 (seeds + nectar), boardRolls 4.99 (100 rolls; gems_s gems without a board event)
RewardBundle += seeds: [String: Int] (greenhouse pouch), nectar: Int, boardRolls: Int (applied by StoreService via
  LiveEvents.grantPurchasedBoardRolls, not by Economy.grant)
StoreService.isOnSale(_:) -> Bool   // loaded from the App Store && enabled && canPurchase (UI gate for the two above)
Greenhouse.kitSeeds(_:) -> [String: Int]   // locked-tier seeds -> best open tier
ProductID.gemPiggy 2.99 (gem piggy bank, GemPiggy.swift): RC gem_piggy {enabled, per_win 5, three_star_bonus 2, cap 360,
  min_open 250}; PurchaseState.gemPiggy; Economy.gemPiggyConfig / gemPiggyGems / gemPiggyIsFull / gemPiggyCanOpen /
  addWinToGemPiggy(stars:) -> Int (called by the v2 completeLevel, LevelWinResult.piggyGemsAdded) / gemPiggyPayout
  (StoreService.grant pays it and empties the piggy with the tx id); UI: GemPiggyCard (Gems tab top), win gift tile
```

## Jokers (`Jokers.swift`, an `Economy` extension, not `Album`)
```swift
enum JokerKind: String, Codable { silver, gold }
Economy/Album: func jokerCount(_ k: JokerKind) -> Int; var jokersUsedThisSeason: Int
  func canUseJoker(_ k: JokerKind, cardId: String) -> Bool   // set >= 7/9, <= 3 per season, silver: rarity <= 3
  @discardableResult func useJoker(_ k: JokerKind, cardId: String) -> PackCardResult?
  func buySilverJoker() -> Bool                               // joker_silver_gems 150
  var jokerExpiryReminderDue: Bool                           // < 24 h to season end with unused jokers
  func burnJokersIfSeasonEnded()
```

## Photo studio (`PhotoStudio.swift`; pixelizer and link codec in Game/)
```swift
@MainActor final class PhotoStudio: ObservableObject {
    static let shared
    var isRevealed: Bool                                  // FeatureGate .photo (22)
    var freeLeftThisWeek: Int; var extraPriceGems: Int    // 1 / week (VIP 3), 90 gems
    func create(_ photo: PhotoPainting, source: String) -> SavedPhoto?   // free / vip / gems / pack (consumes allowance)
    var photos: [SavedPhoto]                              // <= 30 (oldest dropped)
    func levels(for photo: SavedPhoto) -> [LevelDef]
    func recordFragment(photoId: String, fragment: Int, moves: Int) -> Bool   // true = all 4 done
    func challengeURL(photoId: String, senderName: String) -> URL?
    func openChallenge(url: URL) -> PhotoChallenge?       // respects settings "accept challenges"
    var acceptChallenges: Bool { get set }
    func hide(photoId: String)
}
struct SavedPhoto: Codable, Identifiable, Equatable { id; createdAt; difficulty: Int; palette: [String]; pixels: [UInt8];
    seed: UInt64; fragmentsDone: [Int]; moves: [Int]; fromChallenge: Bool; senderName: String?; senderMoves: [Int]?; hidden: Bool }
```

## Parcel, tutorial race, year album mythic
```swift
enum ParcelState: Equatable { none, waiting(readyAt: Date), ready, claimed }
@MainActor final class Parcel: ObservableObject { static let shared; var state: ParcelState; func announce(); func claim() -> RewardBundle? }
LiveEvents: func scheduleTutorialRace(); var tutorialRace: RaceState?; var tutorialRaceStartsAt: Date?
            var tutorialRaceReady: Bool; func startTutorialRace()        // race_tutorial: 4 wins in 60 min, 4 easy bots
Passes: var uniqueCardsThisYear: Int; var mythicTarget: Int; var mythicProgress: Double; func checkMythic() -> Bool
```

## Analytics v2 (`AnalyticsV2.swift`)
`Analytics.log(_ e: AnalyticsEventV2)` (overload; `.rescueShown(...)` etc. resolve to it). Cases:
`rescueShown(level:cellsLeft:pctCleared:k:near:)`, `levelContinueV2(level:method:cost:k:package:)`,
`rescueGemSheet(packShown:bought:)`, `bossStart/bossWin/bossFail(level:attempt:boosters:mercy:)`,
`boosterPre(booster:level:source:)`, `museumTask(room:task:stars:variant:price:)`, `museumRoomDone(room:daysSinceInstall:)`,
`photoCreated/photoCompleted/photoShared(difficulty:source:)`, `challengeOpened(installedBefore:)`, `challengeCompleted(beatSender:)`,
`jokerUsed(type:rarity:set:daysLeftSeason:)`, `skinEquipped(skin:rarity:)`, `skinBought(skin:rarity:currency:)`,
`adGoalDone/adChestOpen/adWeekSeal(viewsToday:)`, `offerShownV2(offerId:trigger:price:segment:)`,
`onboardingBeat(beat:level:tSec:sessionNumber:)`, `featureUnlocked(feature:level:tSec:)`,
`sessionSummary(sessionNumber:durationSec:levelFrom:levelTo:levelsWon:beatsSeen:)`, `cliffhangerShown(kind:level:tSec:byTime:)`,
`notificationPreprompt(placement:accepted:)`, `day2GiftClaim(hoursSinceInstall:)`, `tryonStart(skin:level:placement:)`,
`tryonEnd(skin:level:placement:won:stars:nextAction:)`, `showcaseView(placement:heroItem:)`, `wishlistSet(item:priceBlestki:etaDays:)`,
`wishlistReached(item:priceBlestki:daysSinceSet:)`, `cosmeticBought(item:kind:rarity:currency:price:)`,
`revealSeen(item:rarity:skipped:durationMs:)`, `goldenHallOpen(daysSinceInstall:goldFrames:)`, `goldenHallTask(task:currency:price:)`,
`mythicProgress(uniqueCards:target:seasons:)`, `mythicAwarded(uniqueCards:target:seasons:)`.
User properties added: `segment coins_bucket museum_room onboarding_last_beat wishlist_item blestki_bucket`.

## Sound v2 (`SoundEngine`)
```swift
enum SkinTimbre: String, CaseIterable { harp, clock, glassHarmonica = "glass_harmonica", crackle, musicBox = "music_box", lute,
    snare, harpsichord, celesta, organ, gong, sistrum, pizzicato, sleigh, trumpet, flute }
SoundEngine.playTimbre(_ t: SkinTimbre, step: Int, volume: Float = 0.8)   // pentatonic note `step`, skin sfx slot
SoundEngine.playSkinCrunch(sfx: String?, step: Int)                         // nil / unknown -> playCrunch(step:)
enum MusicTheme { normal, hard /* boss & hard: -2 semitones, -10% tempo */, goldenHall /* celesta */ }
SoundEngine.setMusicTheme(_ t: MusicTheme); SoundEngine.play(.drumroll) (new Sfx case `drumroll`)
```

## Sound v3: bundled audio (`Resources/Audio`, folder resource "Audio")
```swift
// Music: music_main / music_hard / music_golden / music_event_<theme>.m4a (AAC, loops, ~-18 LUFS). Cross-fade 0.4 s.
enum MusicTheme { ..., event(String) }                 // resourceName "music_event_" + theme; missing -> music_main
SoundEngine.playEventMusic(theme: String?)             // "winter" | "dig" | "board" | "valentine" | "merge" | "spring"; nil -> main
// Recorded SFX (mono 44.1 kHz CAF) override the synthesized buffer when bundled: SoundEngine.sampleNames
//   click tick coin cardFlip packOpen win fanfare fail sparkle whoosh stamp thud -> sfx_<name>.caf; crunch/star/coinTick/combo stay synthesized.
enum EventSfx: String { digCrumble, digReveal, diceRoll, diceLand, boardHop, mergePop, winterBells }
SoundEngine.play(event: EventSfx, volume: Float = 1)  // sfx_<rawValue>.caf, else synthesized stand-in (EventSfx.fallback)
```
Event screens should call `playEventMusic(theme:)` on appear and `playEventMusic(theme: nil)` on disappear.
Licenses / attribution: `Resources/Audio/CREDITS.txt` (CC-BY music must stay credited).

## Economy pass Dec 9 (retention)
```swift
Economy.failLifeCost(level:) -> Int          // boss: 2 when lives >= 2, else 1 (fail, quit, kill mid-level)
Economy.loseLives(forFailOf:)                // used by failLevelCore, settlePendingAttemptOnLaunch, GameSessionBridge.quit
Economy.vipFreeContinueAvailable / consumeVIPFreeContinue()   // VIP: first continue of the day free
ContinueOffer.vipFree                        // freeGift came from VIP (UI may show L("rescue.vip_free"))
DailySystems.streakMilestone(forDay:)        // 14/28 repeating every 28 days (42, 56, ...)
DailySystems.canFreezeStreak / freezeStreak() // missed exactly 1 day, 20 gems (streakFreezeGems)
AdsService.interSkipAfterRewardedToday = 3   // block reason "rewarded_viewer"
LiveEvents.almostDoneEvent / markAlmostDoneOffered(_:) / missingToFinish(_:) / finishAlmostDoneEvent()
OfferTrigger.eventAlmostDone ("event_almost_done"), ProductID.eventFinish ("event_finish", $1.99, v2-gated)
MuseumFame.prestige / levelLabel ("50+N") / claimablePrestige; claimAll() grants a gold pack per 500 fame past 50
Album.ensureIncompleteSetCard(_:now:)        // common packs: >= 1 card of an unfinished set
Album.displayTheme                           // first season (id "spring", ends 2027-02-08) shown as Winter
EventCalendar: weekday race "auto_race_<week>_mid" Tue 10:00 .. Thu 22:00 UTC; pass tokens_per_step 6
```
