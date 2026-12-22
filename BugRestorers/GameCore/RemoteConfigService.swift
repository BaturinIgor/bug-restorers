//
//  RemoteConfigService.swift
//  GameCore
//
//  Typed wrapper around Firebase Remote Config. Values come from (in order):
//  1) fetched Firebase values, 2) RemoteConfigDefaults.plist in the bundle,
//  3) the in-code fallbacks in `RCKey.fallback`. The project compiles and runs
//  without the Firebase package (then only 2 and 3 are used).
//

import Foundation
import Combine
#if canImport(FirebaseCore)
import FirebaseCore
#endif
#if canImport(FirebaseRemoteConfig)
import FirebaseRemoteConfig
#endif

/// Every Remote Config key used by the game.
enum RCKey: String, CaseIterable {
    // Treats.swift (docs/09 §13)
    case luckyWheel = "lucky_wheel"
    case surpriseChest = "surprise_chest"
    case foilCards = "foil_cards"
    case nearMissOffer = "near_miss_offer"
    case storyEnabled = "story_enabled"
    case storyChapters = "story_chapters"
    case bossPresence = "boss_presence"
    case reviewPrompt = "review_prompt"
    case lbWeeklyReward = "lb_weekly_reward"
    case boardMilestones = "board_milestones"
    case greenhouse = "greenhouse"
    case league = "league"
    case economyStart = "economy_start"
    case rewardLevelCoinsBase = "reward_level_coins_base"
    case rewardLevelCoinsPerStar = "reward_level_coins_per_star"
    case livesMax = "lives_max"
    case livesRegenMin = "lives_regen_min"
    case livesRefillCostCoins = "lives_refill_cost_coins"
    case continueCostCoins = "continue_cost_coins"
    case boosterPriceLadybug = "booster_price_ladybug"
    case boosterPriceMagnifier = "booster_price_magnifier"
    case boosterPriceUndo = "booster_price_undo"
    case adsInterMinLevel = "ads_inter_min_level"
    case adsInterCooldownSec = "ads_inter_cooldown_sec"
    case adsInterSessionGraceSec = "ads_inter_session_grace_sec"
    case adsInterPurchaseGraceDays = "ads_inter_purchase_grace_days"
    case adsDailyCap = "ads_daily_cap"
    case adLadder = "ad_ladder"
    case packOdds = "pack_odds"
    case goldBlockLastDays = "gold_block_last_days"
    case albumSeasonId = "album_season_id"
    case albumSeasonEnd = "album_season_end"
    case albumSeasonWeeks = "album_season_weeks"
    case eventsSchedule = "events_schedule"
    case offers = "offers"
    case speciesBonusEnabled = "species_bonus_enabled"
    case levelOverrides = "level_overrides"
    case analyticsMoveSampling = "analytics_move_sampling"
    /// Log AdMob paid events as the standard `ad_impression` too. Keep false while AdMob is
    /// linked to Firebase (AdMob already reports ad_impression with revenue; a manual one doubles it).
    case analyticsManualAdImpression = "analytics_manual_ad_impression"
    case abGroupLabel = "ab_group_label"
    case minSupportedVersion = "min_supported_version"
    case forceUpdateMessage = "force_update_message"
    // Gems, VIP, passes (docs/01, sections 13-15)
    case gemsFirstPurchaseMultiplier = "gems_first_purchase_multiplier"
    case gemsContinuePrices = "gems_continue_prices"
    case gemsLivesRefill = "gems_lives_refill"
    case gemsBoosterPrices = "gems_booster_prices"
    case gemsGoldPacks = "gems_gold_packs"
    case gemsStarChestSkipPerHour = "gems_star_chest_skip_per_hour"
    case gemsSkinPrice = "gems_skin_price"
    case gemsPassSkipTier = "gems_pass_skip_tier"
    case gemsAlbumSet = "gems_album_set"
    case gemsAlbumComplete = "gems_album_complete"
    case gemsAchievement = "gems_achievement"
    case gemsRacePlaces = "gems_race_places"
    case vipEnabled = "vip_enabled"
    case vipDailyGems = "vip_daily_gems"
    case vipExtraLives = "vip_extra_lives"
    case vipRegenMin = "vip_regen_min"
    case vipExtraFreeUndos = "vip_extra_free_undos"
    case vipAdLadderMultiplier = "vip_ad_ladder_multiplier"
    case vipDefaultPlan = "vip_default_plan"
    case vipPaywallMinLevel = "vip_paywall_min_level"
    case seasonPassPlatinumSkip = "season_pass_platinum_skip"
    case monthlyPassRewards = "monthly_pass_rewards"
    case yearAlbum = "year_album"
    // Round-3 playtest fixes (reports/fix_round3.md)
    /// Live "the star is slipping - undo?" toast after the move that puts 3 stars out of reach.
    case starSlipHintEnabled = "star_slip_hint_enabled"
    /// Cleared pixels under "dusty glass" (30% saturation, 20% veil) until the fragment is complete.
    case dustyGlassEnabled = "dusty_glass_enabled"
    /// Weekly VIP plan on the paywall (hidden by default; owners keep it).
    case vipWeeklyEnabled = "vip_weekly_enabled"
    /// Days between two automatic VIP paywalls.
    case vipPaywallCooldownDays = "vip_paywall_cooldown_days"
    /// Progressive shop: {"packs":10,"gems":25,"vip_passes":40} = first level (max level reached) of each tab.
    case shopRevealLevels = "shop_reveal_levels"
    /// Products shown per shop tab before "More".
    case shopTabMaxItems = "shop_tab_max_items"
    /// Season pass platinum track + gold -> platinum upgrade on sale.
    case passPlatinumEnabled = "pass_platinum_enabled"
    /// Monthly pass card (shop "Passes" tab).
    case monthlyPassEnabled = "monthly_pass_enabled"
    /// Yearly album card (shop "Passes" tab).
    case yearAlbumEnabled = "year_album_enabled"

    // v2: docs/09 section 9 and docs/10 section 5.6 (values: RCFallbacks.swift, generated by tools/rc_sync.py)
    case comboBonusCap = "combo_bonus_cap"
    case levelChest = "level_chest"
    case dailyRewardCycle = "daily_reward_cycle"
    case dailyTasksReward = "daily_tasks_reward"
    case passUnlockLevel = "pass_unlock_level"
    case passTracks = "pass_tracks"
    case continuePackages = "continue_packages"
    case continueCoinsMaxPerAttempt = "continue_coins_max_per_attempt"
    case adsContinuePerAttempt = "ads_continue_per_attempt"
    case adsContinueFirstAttemptOnly = "ads_continue_first_attempt_only"
    case rescueNearCells = "rescue_near_cells"
    case rescueNearPct = "rescue_near_pct"
    case boosterPriceNet = "booster_price_net"
    case boosterPriceAnthill = "booster_price_anthill"
    case boosterPriceXray = "booster_price_xray"
    case boosterUnlockLevels = "booster_unlock_levels"
    case boosterUnlockGift = "booster_unlock_gift"
    case boosterInventoryCap = "booster_inventory_cap"
    case boosterOverflowCoins = "booster_overflow_coins"
    case levelStartMaxBoosters = "level_start_max_boosters"
    case xrayMoves = "xray_moves"
    case xrayNodeLimit = "xray_node_limit"
    case anthillCharges = "anthill_charges"
    case bossLevels = "boss_levels"
    case bossCoinsMult = "boss_coins_mult"
    case bossBonusStars = "boss_bonus_stars"
    case bossTokens = "boss_tokens"
    case bossMercyAfterFails = "boss_mercy_after_fails"
    /// Round 14 balance pass: {"45":1} = on boss 45 the mercy charge comes after 1 fail in a row and stays on
    /// every further attempt until the boss is beaten (`Economy.bossMercyEarlyFails`).
    case bossMercyLevels = "boss_mercy_levels"
    case adsSoftCap = "ads_soft_cap"
    case adsLifeDailyCap = "ads_life_daily_cap"
    case adsDoubleDailyCap = "ads_double_daily_cap"
    case adsDoubleRule = "ads_double_rule"
    case adsInterDailyCap = "ads_inter_daily_cap"
    case adsInterAfterRewardedSec = "ads_inter_after_rewarded_sec"
    case adsInterMinWinsInSession = "ads_inter_min_wins_in_session"
    case adsInterAfterBoss = "ads_inter_after_boss"
    case adGoalChest = "ad_goal_chest"
    case adChest = "ad_chest"
    case adWeekSealsForExclusive = "ad_week_seals_for_exclusive"
    case museumEnabled = "museum_enabled"
    case museumUnlockLevel = "museum_unlock_level"
    case museumRooms = "museum_rooms"
    case museumTaskWeights = "museum_task_weights"
    case decorLuxuryCoins = "decor_luxury_coins"
    case decorPremiumGems = "decor_premium_gems"
    case museumCash = "museum_cash"
    case photoEnabled = "photo_enabled"
    case photoUnlockLevel = "photo_unlock_level"
    case photoFreePerWeek = "photo_free_per_week"
    case vipPhotoPerWeek = "vip_photo_per_week"
    case photoExtraGems = "photo_extra_gems"
    case photoLinkBase = "photo_link_base"
    case jokerSilverGems = "joker_silver_gems"
    case jokerMinSetCards = "joker_min_set_cards"
    case jokerMaxPerSeason = "joker_max_per_season"
    case skinPrices = "skin_prices"
    case skinShopRotation = "skin_shop_rotation"
    case masterpieceArchiveAfterDays = "masterpiece_archive_after_days"
    case masterpieceArchiveGems = "masterpiece_archive_gems"
    case vipArchivePerMonth = "vip_archive_per_month"
    case offersGlobal = "offers_global"
    case segments = "segments"
    case uiRevealLevels = "ui_reveal_levels"
    case popupSessionStartMax = "popup_session_start_max"
    case homeBadgesMax = "home_badges_max"
    case onboarding = "onboarding"
    case day2Gift = "day2_gift"
    case raceTutorial = "race_tutorial"
    case notificationsAsk = "notifications_ask"
    case adsInterMinSession = "ads_inter_min_session"
    case blestkiSources = "blestki_sources"
    case museumRoomDoneReward = "museum_room_done_reward"
    case showcase = "showcase"
    case goldenHall = "golden_hall"
    case productsV2Enabled = "products_v2_enabled"
    case eventTokensToCoins = "event_tokens_to_coins"
    /// Paid gem piggy bank (gem_piggy IAP): per_win, three_star_bonus, cap, min_open, enabled.
    case gemPiggy = "gem_piggy"
    /// Update 1.1 idle nudge (review round 13): kill switch, last level, delay in seconds.
    case idleHintEnabled = "idle_hint_enabled"
    case idleHintMaxLevel = "idle_hint_max_level"
    case idleHintDelaySec = "idle_hint_delay_s"
    /// Round 14: gold track not sold when the grand prize is out of reach (PassSaleGuard.swift).
    case passSaleGuard = "pass_sale_guard"
    /// Round 14: unlimited lives not sold while the lives are full.
    case livesFullSaleGuard = "lives_full_sale_guard"
    // Round 14, LiveOps stream
    /// Daily tasks pool: kinds, weights, rotation and the bonus "watch a video" task (DailyTaskPool.swift).
    case dailyTasksPool = "daily_tasks_pool"
    /// Level coins growth per 100 levels (Economy.levelCoinsGrowth).
    case rewardLevelCoinsGrowth = "reward_level_coins_growth"
    /// Museum Fame plain steps that grow with the fame level (MuseumFame.reward).
    case fameStepCoins = "fame_step_coins"
    /// Museum wings: levels per wing and stars per room (MuseumContent.wings).
    case museumWing = "museum_wing"
    /// Generated calendar rules (EventCalendar.passInSeasonalWeeks).
    case eventsCalendar = "events_calendar"
    /// Round 14: kill switch of the update 1.1 "living game" effects (`LiveJuice`): flights, hops, wave, idle nudge.
    case juiceV11 = "juice_v11"

    /// In-code fallback, identical to RemoteConfigDefaults.plist (except events_schedule,
    /// whose full calendar lives only in the plist / JSON defaults).
    var fallback: String {
        // v2: the generated table (tools/rc_sync.py) equals the plist; the switch below is the legacy copy.
        if let v = RCFallbacks.values[rawValue] { return v }
        return legacyFallback
    }

    /// Pre-v2 in-code fallbacks (kept for keys missing from `RCFallbacks`, which should never happen).
    var legacyFallback: String {
        switch self {
        case .economyStart:
            return #"{"coins":300,"lives":5,"boosters":{"ladybug":2,"magnifier":2,"undo":2},"packs":{"common":1}}"#
        case .rewardLevelCoinsBase: return "20"
        case .rewardLevelCoinsPerStar: return "10"
        case .livesMax: return "4"
        case .livesRegenMin: return "30"
        case .livesRefillCostCoins: return "600"
        case .continueCostCoins: return "600"
        case .boosterPriceLadybug: return "270"
        case .boosterPriceMagnifier: return "180"
        case .boosterPriceUndo: return "180"
        case .adsInterMinLevel: return "25"
        case .adsInterCooldownSec: return "240"
        case .adsInterSessionGraceSec: return "60"
        case .adsInterPurchaseGraceDays: return "7"
        case .adsDailyCap: return "30"
        case .adLadder:
            return #"[{"step":1,"reward":{"coins":50}},{"step":3,"reward":{"packs":{"single":1}}},{"step":5,"reward":{"boosters":{"ladybug":2}}},{"step":10,"reward":{"packs":{"rare":1}}},{"step":25,"reward":{"exclusive_card":true,"gems":5}}]"#
        case .packOdds:
            return #"{"rarity_weights":[55,27,12,5,1],"packs":{"single":{"cards":1,"min_rarity":1},"common":{"cards":2,"min_rarity":1},"rare":{"cards":4,"min_rarity":3},"gold":{"cards":6,"min_rarity":4}}}"#
        case .goldBlockLastDays: return "7"
        case .albumSeasonId: return "spring"
        case .albumSeasonEnd: return "2027-02-08T00:00:00Z"
        case .albumSeasonWeeks: return "8"
        case .eventsSchedule: return "[]"
        case .offers:
            return #"[{"id":"starter","trigger":"starter","product":"starter_pack","min_level":5,"duration_h":48},{"id":"fail_streak_gems","trigger":"fail_streak","product":"gems","gems":49,"reward":{"boosters":{"ladybug":3,"magnifier":1}},"threshold":3},{"id":"fail_streak","trigger":"fail_streak","product":"coins_m","threshold":3},{"id":"low_coins_gems","trigger":"low_coins","product":"gems","gems":60,"reward":{"coins":900}},{"id":"low_coins","trigger":"low_coins","product":"coins_s"},{"id":"low_gems","trigger":"low_gems","product":"gems_s"},{"id":"season_end","trigger":"season_end","product":"pack_rare","hours":24}]"#
        case .speciesBonusEnabled: return "true"
        case .levelOverrides: return "{}"
        case .analyticsMoveSampling: return "0.1"
        case .analyticsManualAdImpression: return "false"
        case .abGroupLabel: return "control"
        case .minSupportedVersion: return "1.0.0"
        case .forceUpdateMessage: return ""
        case .gemsFirstPurchaseMultiplier: return "2"
        case .gemsContinuePrices:
            return #"[15,25,39]"#
        case .gemsLivesRefill: return "30"
        case .gemsBoosterPrices:
            return #"{"ladybug":25,"magnifier":19,"undo":19}"#
        case .gemsGoldPacks:
            return #"[{"id":"gold_s","gems":60,"coins":800},{"id":"gold_m","gems":300,"coins":4500},{"id":"gold_l","gems":1200,"coins":20000}]"#
        case .gemsStarChestSkipPerHour: return "4"
        case .gemsSkinPrice: return "250"
        case .gemsPassSkipTier: return "30"
        case .gemsAlbumSet: return "10"
        case .gemsAlbumComplete: return "100"
        case .gemsAchievement: return "5"
        case .gemsRacePlaces:
            return #"[30,10,0]"#
        case .vipEnabled: return "true"
        case .vipDailyGems: return "8"
        case .vipExtraLives: return "2"
        case .vipRegenMin: return "20"
        case .vipExtraFreeUndos: return "0"
        case .vipAdLadderMultiplier: return "2"
        case .vipDefaultPlan: return "vip_yearly"
        case .vipPaywallMinLevel: return "40"
        case .seasonPassPlatinumSkip: return "5"
        case .monthlyPassRewards:
            return #"{"days":30,"free":[{"coins":100},{"coins":100},{"boosters":{"magnifier":1}},{"coins":100},{"packs":{"common":1}},{"boosters":{"undo":1}},{"gems":5},{"coins":100},{"boosters":{"ladybug":1}},{"packs":{"common":1}},{"coins":100},{"boosters":{"magnifier":1}},{"coins":100},{"gems":5},{"packs":{"common":1}},{"coins":100},{"coins":100},{"boosters":{"ladybug":1}},{"coins":100},{"packs":{"common":1}},{"gems":5},{"coins":100},{"coins":100},{"boosters":{"undo":1}},{"packs":{"common":1}},{"coins":100},{"boosters":{"ladybug":1}},{"gems":5},{"coins":100},{"packs":{"rare":1}}],"premium":[{"coins":300},{"gems":10},{"coins":300},{"gems":10},{"gems":30},{"gems":10},{"coins":300},{"gems":10},{"coins":300},{"packs":{"gold":1}},{"coins":300},{"gems":10},{"coins":300},{"gems":10},{"gems":30},{"gems":10},{"coins":300},{"gems":10},{"coins":300},{"packs":{"gold":1}},{"coins":300},{"gems":10},{"coins":300},{"gems":10},{"gems":30},{"gems":10},{"coins":300},{"gems":10},{"coins":300},{"gems":100,"packs":{"gold":1}}]}"#
        case .starSlipHintEnabled: return "true"
        case .dustyGlassEnabled: return "true"
        case .vipWeeklyEnabled: return "true"
        case .vipPaywallCooldownDays: return "3"
        case .shopRevealLevels: return #"{"packs":10,"gems":25,"vip_passes":40}"#
        case .shopTabMaxItems: return "8"
        case .passPlatinumEnabled: return "false"
        case .monthlyPassEnabled: return "true"
        case .yearAlbumEnabled: return "false"
        case .yearAlbum:
            return #"{"year_id":"2027","seasons":["spring","summer","autumn","winter","bloom","harvest"],"sets_per_season":12,"milestones":[{"sets":12,"reward":{"gems":50,"packs":{"rare":2}}},{"sets":24,"reward":{"gems":75,"packs":{"gold":1}}},{"sets":36,"reward":{"gems":100,"packs":{"gold":1},"coins":5000}},{"sets":48,"reward":{"gems":125,"packs":{"gold":2}}},{"sets":60,"reward":{"gems":150,"packs":{"gold":2},"coins":10000}}],"final":{"sets":72,"reward":{"gems":500,"packs":{"gold":5},"skins":["legend_2027"]}}}"#
        default: return ""
        }
    }
}

/// Result of a fetch, used for the `remote_config_fetched` event.
enum RCFetchStatus: String {
    case success, timeout, fail
}

@MainActor
final class RemoteConfigService: ObservableObject {
    static let shared = RemoteConfigService()

    /// Increments every time new values are activated; observe it to reload parsed JSON.
    @Published private(set) var revision: Int = 0
    @Published private(set) var lastStatus: RCFetchStatus? = nil
    /// Device time of the last successful fetch.
    @Published private(set) var lastFetchDate: Date? = nil

    /// Test / debug overrides (take priority over everything).
    var overrides: [String: String] = [:]

    private let plistDefaults: [String: String]
    private let useFirebase: Bool

    /// - Parameter useFirebase: `false` in unit tests.
    init(useFirebase: Bool = true) {
        self.useFirebase = useFirebase
        self.plistDefaults = RemoteConfigService.loadPlistDefaults()
        configureFirebaseIfNeeded()
    }

    /// Applies settings + plist defaults once FirebaseApp exists. Also called before every fetch,
    /// in case this singleton was created before `FirebaseApp.configure()`.
    private var firebaseConfigured = false
    private func configureFirebaseIfNeeded() {
        #if canImport(FirebaseRemoteConfig) && canImport(FirebaseCore)
        guard useFirebase, !firebaseConfigured, FirebaseApp.app() != nil else { return }
        firebaseConfigured = true
        let rc = RemoteConfig.remoteConfig()
        let settings = RemoteConfigSettings()
        #if DEBUG
        settings.minimumFetchInterval = 0
        #else
        settings.minimumFetchInterval = 3_600
        #endif
        rc.configSettings = settings
        rc.setDefaults(fromPlist: "RemoteConfigDefaults")
        #endif
    }

    /// Fetches and activates with a timeout (splash: 3 s), logs `remote_config_fetched`.
    @discardableResult
    func fetch(timeout: TimeInterval = 3) async -> RCFetchStatus {
        configureFirebaseIfNeeded()
        let started = Date()
        let status = await fetchWithTimeout(timeout)
        let ms = Int(Date().timeIntervalSince(started) * 1_000)
        lastStatus = status
        if status == .success {
            lastFetchDate = Date()
        }
        revision += 1
        Analytics.log(.remoteConfigFetched(status: status.rawValue, ms: ms))
        if status == .success {
            Task { await ServerClock.shared.sync() }
        }
        return status
    }

    // MARK: - Typed getters

    /// Raw string value for a key.
    func string(_ key: RCKey) -> String {
        if let o = overrides[key.rawValue] { return o }
        #if canImport(FirebaseRemoteConfig) && canImport(FirebaseCore)
        if useFirebase, FirebaseApp.app() != nil {
            let value = RemoteConfig.remoteConfig().configValue(forKey: key.rawValue)
            if value.source != .static {
                // `stringValue` is optional in some SDK versions; this works with both.
                let s: String? = value.stringValue
                if let s, !s.isEmpty || key == .forceUpdateMessage { return s }
            }
        }
        #endif
        if let p = plistDefaults[key.rawValue] { return p }
        return key.fallback
    }

    func int(_ key: RCKey) -> Int {
        let s = string(key).trimmingCharacters(in: .whitespaces)
        if let i = Int(s) { return i }
        if let d = Double(s) { return Int(d) }
        return Int(key.fallback) ?? 0
    }

    func double(_ key: RCKey) -> Double {
        Double(string(key).trimmingCharacters(in: .whitespaces)) ?? Double(key.fallback) ?? 0
    }

    func bool(_ key: RCKey) -> Bool {
        switch string(key).lowercased().trimmingCharacters(in: .whitespaces) {
        case "true", "1", "yes": return true
        case "false", "0", "no": return false
        default: return key.fallback == "true"
        }
    }

    /// ISO-8601 date ("2027-03-29T00:00:00Z").
    func date(_ key: RCKey) -> Date? {
        ISODate.parse(string(key)) ?? ISODate.parse(key.fallback)
    }

    /// Decodes a JSON value; falls back to the plist/in-code default if the fetched JSON is broken.
    func json<T: Decodable>(_ key: RCKey, as type: T.Type) -> T? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom(ISODate.decodingStrategy)
        if let data = string(key).data(using: .utf8), let v = try? decoder.decode(T.self, from: data) {
            return v
        }
        if let p = plistDefaults[key.rawValue], let data = p.data(using: .utf8),
           let v = try? decoder.decode(T.self, from: data) {
            return v
        }
        if let data = key.fallback.data(using: .utf8), let v = try? decoder.decode(T.self, from: data) {
            return v
        }
        return nil
    }

    /// `level_overrides`: {"37":{"slack":2}} -> per-level dictionary of Int tweaks.
    func levelOverride(level: Int) -> [String: Int] {
        let all = json(.levelOverrides, as: [String: [String: Int]].self) ?? [:]
        return all[String(level)] ?? [:]
    }

    /// True when the running app version is lower than `min_supported_version`.
    var needsForceUpdate: Bool {
        let current = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"
        return RemoteConfigService.compareVersions(current, string(.minSupportedVersion)) < 0
    }

    // MARK: - Private

    private final class OnceFlag { var done = false }

    private func fetchWithTimeout(_ timeout: TimeInterval) async -> RCFetchStatus {
        await withCheckedContinuation { (cont: CheckedContinuation<RCFetchStatus, Never>) in
            let flag = OnceFlag()
            let finish: @MainActor (RCFetchStatus) -> Void = { status in
                if flag.done { return }
                flag.done = true
                cont.resume(returning: status)
            }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: UInt64(max(0.1, timeout) * 1_000_000_000))
                finish(.timeout)
            }
            #if canImport(FirebaseRemoteConfig) && canImport(FirebaseCore)
            if useFirebase, FirebaseApp.app() != nil {
                RemoteConfig.remoteConfig().fetchAndActivate { status, error in
                    let ok = error == nil && status != .error
                    Task { @MainActor in finish(ok ? .success : .fail) }
                }
            } else {
                finish(.fail)
            }
            #else
            // No Firebase package: defaults are used.
            finish(.fail)
            #endif
        }
    }

    private static func loadPlistDefaults() -> [String: String] {
        guard let url = Bundle.main.url(forResource: "RemoteConfigDefaults", withExtension: "plist"),
              let dict = NSDictionary(contentsOf: url) as? [String: Any] else { return [:] }
        var out: [String: String] = [:]
        for (k, v) in dict {
            if let s = v as? String {
                out[k] = s
            } else if let n = v as? NSNumber {
                // Bool NSNumbers come from <true/>/<false/>.
                if CFGetTypeID(n) == CFBooleanGetTypeID() {
                    out[k] = n.boolValue ? "true" : "false"
                } else {
                    out[k] = n.stringValue
                }
            }
        }
        return out
    }

    /// Compares "1.2.3"-style versions. Returns -1, 0, 1.
    nonisolated static func compareVersions(_ a: String, _ b: String) -> Int {
        let pa = a.split(separator: ".").map { Int($0) ?? 0 }
        let pb = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0
            let y = i < pb.count ? pb[i] : 0
            if x != y { return x < y ? -1 : 1 }
        }
        return 0
    }
}

// MARK: - ISO dates

/// ISO-8601 helpers shared by Remote Config, events and album.
enum ISODate {
    static func parse(_ s: String) -> Date? {
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        if let d = plain.date(from: s) { return d }
        let frac = ISO8601DateFormatter()
        frac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = frac.date(from: s) { return d }
        let dayOnly = ISO8601DateFormatter()
        dayOnly.formatOptions = [.withFullDate]
        return dayOnly.date(from: s)
    }

    static func string(_ d: Date) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f.string(from: d)
    }

    /// For `JSONDecoder.dateDecodingStrategy = .custom(ISODate.decodingStrategy)`.
    static func decodingStrategy(_ decoder: Decoder) throws -> Date {
        let c = try decoder.singleValueContainer()
        if let s = try? c.decode(String.self), let d = parse(s) { return d }
        if let t = try? c.decode(Double.self) { return Date(timeIntervalSince1970: t) }
        throw DecodingError.dataCorruptedError(in: c, debugDescription: "Bad ISO-8601 date")
    }
}
