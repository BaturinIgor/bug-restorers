//
//  LiveEventsV2.swift
//  GameCore
//
//  docs/10 2.5: the tutorial race (RC race_tutorial) created on the device after the race teaser (level 17):
//  4 wins in 60 minutes against 4 easy bots; it starts `delay_min` after the teaser and waits up to
//  `wait_hours` for the player. Also the season-pass summary used by the `pass_mid` offer.
//

import Foundation

/// Season pass numbers for offers (pass_mid: day 7, >= 12 steps, no gold track).
struct PassInfo: Equatable {
    var eventId: String
    var day: Int
    var steps: Int
    var gold: Bool
}

extension LiveEvents {
    var activePassInfo: PassInfo? {
        guard let pass = activePass else { return nil }
        let day = max(1, DayKey.daysBetween(pass.start, now) + 1)
        return PassInfo(eventId: pass.id, day: day, steps: progressValue(for: pass), gold: hasGoldTrack(pass))
    }

    // MARK: Tutorial race

    private var tutorialConfig: RCObject { rc.object(.raceTutorial) }

    /// Schedules the tutorial race (called by the race-teaser beat). Once per install.
    func scheduleTutorialRace() {
        guard store.state.tutorialRace.scheduledAt == nil else { return }
        let delay = Double(tutorialConfig.int("delay_min", 10)) * 60
        let t = now
        store.update { s in
            s.tutorialRace.scheduledAt = t
            s.tutorialRace.startsAt = t.addingTimeInterval(delay)
        }
    }

    var tutorialRace: RaceState? { store.state.tutorialRace.race }
    var tutorialRaceStartsAt: Date? { store.state.tutorialRace.startsAt }

    /// The race can be started now (after the delay, before `wait_hours` passed, not started yet).
    var tutorialRaceReady: Bool {
        let tr = store.state.tutorialRace
        guard tr.race == nil, !tr.expired, let starts = tr.startsAt else { return false }
        let wait = Double(tutorialConfig.int("wait_hours", 24)) * 3_600
        return now >= starts && now < starts.addingTimeInterval(wait)
    }

    /// Starts the 60-minute race with 4 easy bots (RC bot_skill).
    func startTutorialRace() {
        guard tutorialRaceReady else { return }
        let cfg = tutorialConfig
        let goal = max(1, cfg.int("goal", 4))
        let minutes = Double(max(1, cfg.int("duration_min", 60)))
        let skills = cfg.doubles("bot_skill")
        let pace = RaceBots.averagePace(durations: store.state.recentLevelDurations)
        let id = "race_tutorial_\(store.state.playerId.prefix(8))"
        let bots = RaceBots.makeBots(eventId: id, count: max(1, skills.count), skills: skills.isEmpty ? [0.45, 0.55, 0.65, 0.75] : skills,
                                     basePaceSec: pace, goal: goal)
        let t = now
        store.update { s in
            s.tutorialRace.race = RaceState(eventId: id, joinedAt: t, endsAt: t.addingTimeInterval(minutes * 60), goal: goal,
                                            basePaceSec: pace, bots: bots)
        }
        Analytics.log(.eventJoin(eventId: id, eventType: "race_tutorial"))
    }

    func tutorialRaceStandings() -> [RaceEntry] {
        guard let r = tutorialRace else { return [] }
        let name = store.state.settings.playerName.isEmpty ? CoreLocale.text("race.you", fallback: "You") : store.state.settings.playerName
        return RaceBots.standings(r, playerName: name, playerAvatar: RaceBots.playerAvatar(playerId: store.state.playerId, name: name),
                                  now: now)
    }

    /// Reward of the final place (RC race_tutorial.rewards[place - 1]). Nil if not finished or claimed.
    func claimTutorialRaceReward() -> RewardBundle? {
        guard let r = tutorialRace, let place = r.finalPlace, !store.state.tutorialRace.rewardClaimed else { return nil }
        let list: [RewardBundle] = tutorialConfig.decode("rewards", as: [RewardBundle].self) ?? []
        let reward = place - 1 < list.count ? list[place - 1] : .coins(50)
        store.update { $0.tutorialRace.rewardClaimed = true }
        economy.grant(reward, source: .raceTutorial)
        return reward
    }

    func onTutorialRaceWin() {
        guard var r = tutorialRace, r.finalPlace == nil, now < r.endsAt else { return }
        r.playerProgress = min(r.goal, r.playerProgress + 1)
        if r.playerProgress >= r.goal && r.playerFinishedAt == nil { r.playerFinishedAt = now }
        let updated = r
        store.update { $0.tutorialRace.race = updated }
        if let finished = updated.playerFinishedAt { finalizeTutorialRace(at: finished) }
    }

    func refreshTutorialRace() {
        let tr = store.state.tutorialRace
        if let r = tr.race, r.finalPlace == nil, now >= r.endsAt { finalizeTutorialRace(at: r.endsAt) }
        if tr.race == nil, !tr.expired, let starts = tr.startsAt,
           now >= starts.addingTimeInterval(Double(tutorialConfig.int("wait_hours", 24)) * 3_600) {
            store.update { $0.tutorialRace.expired = true }
        }
    }

    private func finalizeTutorialRace(at time: Date) {
        guard var r = tutorialRace, r.finalPlace == nil else { return }
        let place = RaceBots.playerPlace(r, now: time)
        r.finalPlace = place
        r.resultLogged = true
        let done = r
        store.update { $0.tutorialRace.race = done }
        Analytics.log(.raceResult(eventId: r.eventId, place: place, levelsDone: r.playerProgress,
                                  durationMin: Int(time.timeIntervalSince(r.joinedAt) / 60)))
    }
}
