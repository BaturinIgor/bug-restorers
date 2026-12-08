//
//  RaceBots.swift
//  GameCore
//
//  Client-side race opponents. Everything about a bot (name, avatar, skill,
//  per-level timing noise) is derived deterministically from the event id, so
//  the same race looks the same after a restart. Pace: a bot finishes a level
//  every T = playerAveragePace / bot_skill seconds, with +-30% noise per level.
//  Player pace = average of the last 10 level durations (+30 s between levels).
//

import Foundation

// MARK: - Deterministic RNG

/// SplitMix64 random generator (same algorithm as the level generator; separate type
/// so GameCore does not depend on Game/).
struct CoreRNG: RandomNumberGenerator {
    var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    /// Uniform Int in 0..<n (n > 0).
    mutating func int(_ n: Int) -> Int {
        guard n > 0 else { return 0 }
        return Int(next() % UInt64(n))
    }

    /// Uniform Double in [0, 1).
    mutating func nextDouble() -> Double {
        Double(next() >> 11) * (1.0 / 9_007_199_254_740_992.0)
    }
}

// MARK: - Standings

struct RaceEntry: Identifiable, Equatable {
    /// "player" or "bot_<n>".
    var id: String
    var name: String
    var avatar: AvatarParams
    var isPlayer: Bool
    var progress: Int
    var finishedAt: Date?
    /// 1-based place in the current standings.
    var place: Int
}

enum RaceBots {
    /// 200 bot names: English, Russian, German, Spanish, Portuguese, Japanese (romanized).
    static let names: [String] = [
        "Emma", "Olivia", "Liam", "Noah", "Ava", "Mia", "James", "Lucas", "Harper", "Ella",
        "Jack", "Chloe", "Henry", "Grace", "Leo", "Lily", "Oscar", "Ruby", "Max", "Zoe",
        "Ethan", "Nora", "Sam", "Ivy", "Theo", "Alice", "Ben", "Daisy", "Finn", "Hazel",
        "Owen", "Rose", "Kate", "Luke", "Masha", "Dasha", "Sasha", "Ivan", "Olga", "Pavel",
        "Anya", "Dima", "Katya", "Misha", "Lena", "Artyom", "Nastya", "Kirill", "Polina", "Egor",
        "Vera", "Denis", "Sonya", "Gleb", "Alina", "Roman", "Yulia", "Timur", "Lera", "Nikita",
        "Ksenia", "Maxim", "Tanya", "Oleg", "Zhenya", "Ilya", "Vika", "Stepan", "Lukas", "Hannah",
        "Felix", "Svenja", "Jonas", "Mila", "Paul", "Emilia", "Moritz", "Lea", "Niklas", "Clara",
        "Tobias", "Ida", "Jan", "Frieda", "Elias", "Greta", "Fynn", "Lotte", "Anton", "Marie",
        "Matthias", "Johanna", "Leon", "Ulrike", "Konrad", "Romy", "Till", "Wiebke", "Hendrik", "Anke",
        "Jannik", "Sofia", "Mateo", "Lucia", "Diego", "Valeria", "Pablo", "Carmen", "Alvaro", "Martina",
        "Hugo", "Elena", "Javier", "Paula", "Sergio", "Irene", "Adrian", "Alba", "Marcos", "Noa",
        "Ruben", "Lola", "Dani", "Ines", "Carlos", "Nerea", "Iker", "Julia", "Raul", "Rocio",
        "Gonzalo", "Marta", "Pepe", "Ainhoa", "Joao", "Beatriz", "Pedro", "Mariana", "Gabriel", "Larissa",
        "Rafael", "Camila", "Thiago", "Leticia", "Bruno", "Fernanda", "Gustavo", "Isabela", "Felipe", "Juliana",
        "Rodrigo", "Bianca", "Vinicius", "Amanda", "Caio", "Luiza", "Diogo", "Rita", "Tiago", "Bruna",
        "Andre", "Carolina", "Murilo", "Yasmin", "Renato", "Livia", "Otavio", "Haruto", "Yui", "Sota",
        "Hina", "Ren", "Aoi", "Yuto", "Sakura", "Riku", "Mei", "Kaito", "Yuna", "Hayato",
        "Rin", "Daiki", "Mio", "Takumi", "Akari", "Kenta", "Saki", "Shota", "Nanami", "Yuki",
        "Kaede", "Ryo", "Emi", "Daichi", "Hana", "Kosuke", "Miku", "Sora", "Asuka", "Taiga"
    ]

    /// Stable 64-bit FNV-1a hash (String.hashValue is randomized per launch, never use it for seeds).
    static func fnv1a(_ s: String) -> UInt64 {
        var h: UInt64 = 0xcbf29ce484222325
        for b in s.utf8 {
            h ^= UInt64(b)
            h = h &* 0x100000001b3
        }
        return h
    }

    /// Player's average seconds per level: mean of the last 10 durations + 30 s overhead,
    /// clamped to 60...900 s. 150 s when there is no history yet.
    static func averagePace(durations: [Double]) -> Double {
        let recent = Array(durations.suffix(10))
        guard !recent.isEmpty else { return 150 }
        let avg = recent.reduce(0, +) / Double(recent.count)
        return min(900, max(60, avg + 30))
    }

    /// Creates `count` bots for an event. Deterministic for the same (eventId, basePaceSec, goal).
    static func makeBots(eventId: String, count: Int, skills: [Double], basePaceSec: Double, goal: Int) -> [RaceBot] {
        var rng = CoreRNG(seed: fnv1a(eventId))
        var used = Set<Int>()
        var bots: [RaceBot] = []
        let safeGoal = max(1, goal)
        for i in 0..<max(0, count) {
            var nameIndex = rng.int(names.count)
            while used.contains(nameIndex) { nameIndex = (nameIndex + 1) % names.count }
            used.insert(nameIndex)
            let name = names[nameIndex]
            let skill = skills.isEmpty ? 1.0 : max(0.1, skills[i % skills.count])
            let base = basePaceSec / skill
            var intervals: [Double] = []
            for level in 0..<safeGoal {
                let noise = 1.0 + (rng.nextDouble() * 0.6 - 0.3)   // +-30%
                var t = base * noise
                if level == 0 { t += rng.nextDouble() * base * 0.5 } // stagger the start
                intervals.append(t)
            }
            let hue = rng.nextDouble()
            let accent = (hue + 0.3 + rng.nextDouble() * 0.4).truncatingRemainder(dividingBy: 1)
            let avatar = AvatarParams(hue: hue, accentHue: accent, pattern: rng.int(6), shape: rng.int(4),
                                      initials: String(name.prefix(1)).uppercased())
            bots.append(RaceBot(id: i, name: name, avatar: avatar, skill: skill, intervals: intervals))
        }
        return bots
    }

    /// Levels a bot has completed at `now` and when it finished (nil if not yet).
    static func progress(of bot: RaceBot, joinedAt: Date, at now: Date, goal: Int) -> (levels: Int, finishedAt: Date?) {
        var t = joinedAt
        var done = 0
        for interval in bot.intervals.prefix(max(0, goal)) {
            t = t.addingTimeInterval(interval)
            if t <= now { done += 1 } else { break }
        }
        return (done, done >= goal ? t : nil)
    }

    /// Current standings (player + bots), sorted: finished first by finish time, then by progress.
    /// On equal progress the player is ranked ahead of bots.
    static func standings(_ race: RaceState, playerName: String, playerAvatar: AvatarParams, now: Date) -> [RaceEntry] {
        let t = min(now, race.endsAt)
        var entries: [RaceEntry] = [
            RaceEntry(id: "player", name: playerName, avatar: playerAvatar, isPlayer: true,
                      progress: min(race.goal, race.playerProgress), finishedAt: race.playerFinishedAt, place: 0)
        ]
        for bot in race.bots {
            let p = progress(of: bot, joinedAt: race.joinedAt, at: t, goal: race.goal)
            entries.append(RaceEntry(id: "bot_\(bot.id)", name: bot.name, avatar: bot.avatar, isPlayer: false,
                                     progress: p.levels, finishedAt: p.finishedAt, place: 0))
        }
        entries.sort { a, b in
            switch (a.finishedAt, b.finishedAt) {
            case let (fa?, fb?): return fa == fb ? a.isPlayer : fa < fb
            case (.some, .none): return true
            case (.none, .some): return false
            case (.none, .none):
                if a.progress != b.progress { return a.progress > b.progress }
                return a.isPlayer && !b.isPlayer
            }
        }
        for i in entries.indices { entries[i].place = i + 1 }
        return entries
    }

    /// Player's place at `now` (1-based).
    static func playerPlace(_ race: RaceState, now: Date) -> Int {
        let s = standings(race, playerName: "", playerAvatar: defaultAvatar, now: now)
        return s.first(where: { $0.isPlayer })?.place ?? s.count
    }

    /// Procedural avatar for the player derived from the player id.
    static func playerAvatar(playerId: String, name: String) -> AvatarParams {
        var rng = CoreRNG(seed: fnv1a(playerId))
        let hue = rng.nextDouble()
        let initials = name.isEmpty ? "Y" : String(name.prefix(1)).uppercased()
        return AvatarParams(hue: hue, accentHue: (hue + 0.5).truncatingRemainder(dividingBy: 1),
                            pattern: rng.int(6), shape: rng.int(4), initials: initials)
    }

    static let defaultAvatar = AvatarParams(hue: 0.08, accentHue: 0.12, pattern: 0, shape: 0, initials: "Y")
}
