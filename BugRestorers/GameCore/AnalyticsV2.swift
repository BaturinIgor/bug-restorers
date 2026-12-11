//
//  AnalyticsV2.swift
//  GameCore
//
//  Events of docs/09 section 8 and docs/10 section 3.5 (also listed in docs/04). Logged through the
//  overload `Analytics.log(_: AnalyticsEventV2)`, which adds the common parameters like v1 events.
//

import Foundation

enum AnalyticsEventV2: Equatable {
    // docs/09 8
    case rescueShown(level: Int, cellsLeft: Int, pctCleared: Int, k: Int, near: Bool)
    case levelContinueV2(level: Int, method: String, cost: Int, k: Int, package: String)
    case rescueGemSheet(packShown: String, bought: Bool)
    case bossStart(level: Int, attempt: Int, boosters: String, mercy: Bool)
    case bossWin(level: Int, attempt: Int, boosters: String, mercy: Bool)
    case bossFail(level: Int, attempt: Int, boosters: String, mercy: Bool)
    case boosterPre(booster: String, level: Int, source: String)
    case museumTask(room: String, task: Int, stars: Int, variant: String, price: Int)
    case museumRoomDone(room: String, daysSinceInstall: Int)
    case photoCreated(difficulty: String, source: String)
    case photoCompleted(difficulty: String, source: String)
    case photoShared(difficulty: String, source: String)
    case challengeOpened(installedBefore: Bool)
    case challengeCompleted(beatSender: Bool)
    case jokerUsed(type: String, rarity: Int, set: String, daysLeftSeason: Int)
    case skinEquipped(skin: String, rarity: String)
    case skinBought(skin: String, rarity: String, currency: String)
    case adGoalDone(viewsToday: Int)
    case adChestOpen(viewsToday: Int)
    case adWeekSeal(viewsToday: Int)
    case offerShownV2(offerId: String, trigger: String, price: Double, segment: String)
    // docs/10 3.5
    case onboardingBeat(beat: String, level: Int, tSec: Int, sessionNumber: Int)
    case featureUnlocked(feature: String, level: Int, tSec: Int)
    case sessionSummary(sessionNumber: Int, durationSec: Int, levelFrom: Int, levelTo: Int, levelsWon: Int, beatsSeen: Int)
    case cliffhangerShown(kind: String, level: Int, tSec: Int, byTime: Bool)
    case notificationPreprompt(placement: String, accepted: Bool)
    case day2GiftClaim(hoursSinceInstall: Int)
    case tryonStart(skin: String, level: Int, placement: String)
    case tryonEnd(skin: String, level: Int, placement: String, won: Bool, stars: Int, nextAction: String)
    case showcaseView(placement: String, heroItem: String)
    case wishlistSet(item: String, priceBlestki: Int, etaDays: Int)
    case wishlistReached(item: String, priceBlestki: Int, daysSinceSet: Int)
    case cosmeticBought(item: String, kind: String, rarity: String, currency: String, price: Int)
    case revealSeen(item: String, rarity: String, skipped: Bool, durationMs: Int)
    case goldenHallOpen(daysSinceInstall: Int, goldFrames: Int)
    case goldenHallTask(task: Int, currency: String, price: Int)
    case mythicProgress(uniqueCards: Int, target: Int, seasons: Int)
    case mythicAwarded(uniqueCards: Int, target: Int, seasons: Int)
    // Token events (board / dig / merge), greenhouse, photo studio: every player decision in these features.
    /// One dice roll of the board event: tile landed on, tile reward (after the multiplier), laps crossed.
    case boardRoll(eventId: String, roll: Int, multiplier: Int, tile: String, reward: String, coinsLost: Int,
                   lapsCompleted: Int, laps: Int, extraRoll: Bool, rollsLeft: Int)
    /// Brushes / rolls / gears bought for gems (event_type: dig / board / merge; pack_number: 1-based).
    case eventTokenPack(eventId: String, eventType: String, gems: Int, size: Int, packNumber: Int)
    /// Dig tool used: golden (3x3 brush) / bellows (outline) / magnifier (free hint).
    case digToolUsed(eventId: String, tool: String, floor: Int)
    /// A dig floor cleared (floor: 1-based; brushes_left: brushes in hand after the floor's tool reward).
    case digFloorComplete(eventId: String, floor: Int, floors: Int, brushesLeft: Int)
    /// A merge order delivered (order_index: running order number, items: number of items in it).
    case mergeOrderDelivered(eventId: String, orderIndex: Int, items: Int, coins: Int, points: Int)
    /// A greenhouse plant sped up: method gems / nectar (ad skips are greenhouse_ad_skip).
    case greenhouseSpeedup(plant: String, method: String, cost: Int, minutesLeft: Int)
    /// Nectar exchanged for a life.
    case greenhouseNectarLife(cost: Int)
    /// A photo-studio fragment finished (fragment: 1-based; is_new: first clear of that fragment).
    case photoFragment(difficulty: String, source: String, fragment: Int, fragments: Int, done: Int, moves: Int,
                       isNew: Bool, challenge: Bool)

    var name: String {
        switch self {
        case .rescueShown: return "rescue_shown"
        case .levelContinueV2: return "level_continue"
        case .rescueGemSheet: return "rescue_gem_sheet"
        case .bossStart: return "boss_start"
        case .bossWin: return "boss_win"
        case .bossFail: return "boss_fail"
        case .boosterPre: return "booster_pre"
        case .museumTask: return "museum_task"
        case .museumRoomDone: return "museum_room_done"
        case .photoCreated: return "photo_created"
        case .photoCompleted: return "photo_completed"
        case .photoShared: return "photo_shared"
        case .challengeOpened: return "challenge_opened"
        case .challengeCompleted: return "challenge_completed"
        case .jokerUsed: return "joker_used"
        case .skinEquipped: return "skin_equipped"
        case .skinBought: return "skin_bought"
        case .adGoalDone: return "ad_goal_done"
        case .adChestOpen: return "ad_chest_open"
        case .adWeekSeal: return "ad_week_seal"
        case .offerShownV2: return "offer_shown"
        case .onboardingBeat: return "onboarding_beat"
        case .featureUnlocked: return "feature_unlocked"
        case .sessionSummary: return "session_summary"
        case .cliffhangerShown: return "cliffhanger_shown"
        case .notificationPreprompt: return "notification_preprompt"
        case .day2GiftClaim: return "day2_gift_claim"
        case .tryonStart: return "tryon_start"
        case .tryonEnd: return "tryon_end"
        case .showcaseView: return "showcase_view"
        case .wishlistSet: return "wishlist_set"
        case .wishlistReached: return "wishlist_reached"
        case .cosmeticBought: return "cosmetic_bought"
        case .revealSeen: return "reveal_seen"
        case .goldenHallOpen: return "golden_hall_open"
        case .goldenHallTask: return "golden_hall_task"
        case .mythicProgress: return "mythic_progress"
        case .mythicAwarded: return "mythic_awarded"
        case .boardRoll: return "board_roll"
        case .eventTokenPack: return "event_token_pack"
        case .digToolUsed: return "dig_tool_used"
        case .digFloorComplete: return "dig_floor_complete"
        case .mergeOrderDelivered: return "merge_order_delivered"
        case .greenhouseSpeedup: return "greenhouse_speedup"
        case .greenhouseNectarLife: return "greenhouse_nectar_life"
        case .photoFragment: return "photo_fragment"
        }
    }

    var params: [String: Any] {
        func b(_ v: Bool) -> Int { v ? 1 : 0 }
        switch self {
        case let .rescueShown(level, cellsLeft, pctCleared, k, near):
            return ["level": level, "cells_left": cellsLeft, "pct_cleared": pctCleared, "k": k, "near": b(near)]
        case let .levelContinueV2(level, method, cost, k, package):
            return ["level": level, "method": method, "cost": cost, "k": k, "package": package]
        case let .rescueGemSheet(packShown, bought):
            return ["pack_shown": packShown, "bought": b(bought)]
        case let .bossStart(level, attempt, boosters, mercy), let .bossWin(level, attempt, boosters, mercy),
             let .bossFail(level, attempt, boosters, mercy):
            return ["level": level, "attempt": attempt, "boosters": boosters, "mercy": b(mercy)]
        case let .boosterPre(booster, level, source):
            return ["booster": booster, "level": level, "source": source]
        case let .museumTask(room, task, stars, variant, price):
            return ["room": room, "task": task, "stars": stars, "variant": variant, "price": price]
        case let .museumRoomDone(room, days):
            return ["room": room, "days_since_install": days]
        case let .photoCreated(d, s), let .photoCompleted(d, s), let .photoShared(d, s):
            return ["difficulty": d, "source": s]
        case let .challengeOpened(installedBefore):
            return ["installed_before": b(installedBefore)]
        case let .challengeCompleted(beatSender):
            return ["beat_sender": b(beatSender)]
        case let .jokerUsed(type, rarity, set, daysLeft):
            return ["type": type, "rarity": rarity, "set": set, "days_left_season": daysLeft]
        case let .skinEquipped(skin, rarity):
            return ["skin": skin, "rarity": rarity]
        case let .skinBought(skin, rarity, currency):
            return ["skin": skin, "rarity": rarity, "currency": currency]
        case let .adGoalDone(v), let .adChestOpen(v), let .adWeekSeal(v):
            return ["views_today": v]
        case let .offerShownV2(offerId, trigger, price, segment):
            return ["offer_id": offerId, "trigger": trigger, "price": price, "segment": segment]
        case let .onboardingBeat(beat, level, tSec, sessionNumber):
            return ["beat": beat, "level": level, "t_sec": tSec, "session_number": sessionNumber]
        case let .featureUnlocked(feature, level, tSec):
            return ["feature": feature, "level": level, "t_sec": tSec]
        case let .sessionSummary(n, duration, from, to, won, beats):
            return ["session_number": n, "duration_sec": duration, "level_from": from, "level_to": to,
                    "levels_won": won, "beats_seen": beats]
        case let .cliffhangerShown(kind, level, tSec, byTime):
            return ["kind": kind, "level": level, "t_sec": tSec, "by_time": b(byTime)]
        case let .notificationPreprompt(placement, accepted):
            return ["placement": placement, "accepted": b(accepted)]
        case let .day2GiftClaim(hours):
            return ["hours_since_install": hours]
        case let .tryonStart(skin, level, placement):
            return ["skin": skin, "level": level, "placement": placement]
        case let .tryonEnd(skin, level, placement, won, stars, next):
            return ["skin": skin, "level": level, "placement": placement, "won": b(won), "stars": stars, "next_action": next]
        case let .showcaseView(placement, hero):
            return ["placement": placement, "hero_item": hero]
        case let .wishlistSet(item, price, eta):
            return ["item": item, "price_blestki": price, "eta_days": eta]
        case let .wishlistReached(item, price, days):
            return ["item": item, "price_blestki": price, "days_since_set": days]
        case let .cosmeticBought(item, kind, rarity, currency, price):
            return ["item": item, "kind": kind, "rarity": rarity, "currency": currency, "price": price]
        case let .revealSeen(item, rarity, skipped, ms):
            return ["item": item, "rarity": rarity, "skipped": b(skipped), "duration_ms": ms]
        case let .goldenHallOpen(days, frames):
            return ["days_since_install": days, "gold_frames": frames]
        case let .goldenHallTask(task, currency, price):
            return ["task": task, "currency": currency, "price": price]
        case let .mythicProgress(u, t, s), let .mythicAwarded(u, t, s):
            return ["unique_cards": u, "target": t, "seasons": s]
        case let .boardRoll(eventId, roll, multiplier, tile, reward, coinsLost, lapsCompleted, laps, extraRoll, rollsLeft):
            return ["event_id": eventId, "roll": roll, "multiplier": multiplier, "tile": tile, "reward": reward,
                    "coins_lost": coinsLost, "laps_completed": lapsCompleted, "laps": laps,
                    "extra_roll": b(extraRoll), "rolls_left": rollsLeft]
        case let .eventTokenPack(eventId, eventType, gems, size, packNumber):
            return ["event_id": eventId, "event_type": eventType, "gems": gems, "size": size, "pack_number": packNumber]
        case let .digToolUsed(eventId, tool, floor):
            return ["event_id": eventId, "tool": tool, "floor": floor]
        case let .digFloorComplete(eventId, floor, floors, brushesLeft):
            return ["event_id": eventId, "floor": floor, "floors": floors, "brushes_left": brushesLeft]
        case let .mergeOrderDelivered(eventId, orderIndex, items, coins, points):
            return ["event_id": eventId, "order_index": orderIndex, "items": items, "coins": coins, "points": points]
        case let .greenhouseSpeedup(plant, method, cost, minutesLeft):
            return ["plant": plant, "method": method, "cost": cost, "minutes_left": minutesLeft]
        case let .greenhouseNectarLife(cost):
            return ["cost": cost]
        case let .photoFragment(difficulty, source, fragment, fragments, done, moves, isNew, challenge):
            return ["difficulty": difficulty, "source": source, "fragment": fragment, "fragments": fragments,
                    "done": done, "moves": moves, "is_new": b(isNew), "challenge": b(challenge)]
        }
    }
}

/// v2 user properties (docs/09 8, docs/10 3.5).
enum UserPropertyV2: String, CaseIterable {
    case segment
    case coinsBucket = "coins_bucket"
    case museumRoom = "museum_room"
    case onboardingLastBeat = "onboarding_last_beat"
    case wishlistItem = "wishlist_item"
    case blestkiBucket = "blestki_bucket"
}

extension Analytics {
    /// Logs a v2 event with the common parameters.
    static func log(_ event: AnalyticsEventV2) {
        guard isEnabled else { return }
        var params = commonParams()
        for (k, v) in event.params { params[k] = v }
        send(name: event.name, params: params)
        lastV2Events.append(event)
        if lastV2Events.count > 200 { lastV2Events.removeFirst(lastV2Events.count - 200) }
    }

    /// The last v2 events (tests, debug overlay).
    static var lastV2Events: [AnalyticsEventV2] {
        get { AnalyticsV2Buffer.events }
        set { AnalyticsV2Buffer.events = newValue }
    }

    /// Logs a feature event declared by name (greenhouse, fame, league, treats...) with the common parameters,
    /// like the typed events. Use instead of `send(name:params:)`, which sends the parameters as they are.
    static func log(name: String, params: [String: Any]) {
        guard isEnabled else { return }
        var all = commonParams()
        for (k, v) in params { all[k] = v }
        send(name: name, params: all)
    }

    static func setUserProperty(_ property: UserPropertyV2, _ value: String?) {
        setUserProperty(value, forName: property.rawValue)
    }

    /// Called by `refreshUserProperties`.
    static func refreshUserPropertiesV2(_ s: PlayerState) {
        setUserProperty(.segment, s.segment)
        setUserProperty(.coinsBucket, coinsBucket(s.coins))
        setUserProperty(.museumRoom, museumRoomProperty(s))
        setUserProperty(.onboardingLastBeat, s.onboarding.lastBeat ?? "none")
        setUserProperty(.wishlistItem, s.showcase.dream ?? "none")
        setUserProperty(.blestkiBucket, blestkiBucket(s.collectionStars))
    }

    nonisolated static func coinsBucket(_ coins: Int) -> String {
        switch coins {
        case ..<500: return "0-500"
        case ..<2_000: return "500-2000"
        case ..<5_000: return "2000-5000"
        default: return "5000+"
        }
    }

    nonisolated static func blestkiBucket(_ n: Int) -> String {
        switch n {
        case ..<100: return "0-100"
        case ..<500: return "100-500"
        case ..<1_500: return "500-1500"
        default: return "1500+"
        }
    }

    /// The first room not completed yet ("none" before the museum).
    static func museumRoomProperty(_ s: PlayerState) -> String {
        let order = MuseumContent.shared.rooms.map(\.id)
        return order.first { !(s.museum.rooms[$0]?.completed ?? false) } ?? "all_done"
    }
}

@MainActor
enum AnalyticsV2Buffer {
    static var events: [AnalyticsEventV2] = []
}
