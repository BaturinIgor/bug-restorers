//
//  PerfProbe.swift
//  App
//
//  Round 14, item 3: "no lag, no heat" was an assumption; this measures it.
//  Launch argument `-perf` (Debug builds and every simulator build; compiled out of the App Store archive):
//  - `PerfProbe`: a CADisplayLink counts frames and main-thread stalls (frame gaps > 30 ms = a dropped frame at
//    60 Hz, > 100 ms = a visible freeze, the longest gaps with the screen they happened on); once a second it
//    reads the CPU time of the process and of the main thread, the thread count (`task_threads`) and the memory
//    footprint (`phys_footprint`). Everything is accounted per screen ("segment"); the first 2 s of a screen
//    (its opening) are kept apart from the steady state.
//  - `PerfFixture`: a believable returning player (261 levels won, museum rooms repaired, Golden Hall open,
//    a first-try streak, two legendary frames, plants growing), applied after the splash work.
//  - The scenario (`runScenario`): home idle -> reward flight -> Golden Hall -> three levels played by the bot
//    along the stored solutions (a plain one, one with 201+ mechanics, a boss) with their win screens ->
//    pack screen -> album -> shop -> greenhouse -> events -> home again. Same steps and durations every run.
//  - Result: Documents/perf/perf.json (rewritten after every screen) and Documents/perf/done.txt at the end;
//    Documents/perf/now.txt holds the current screen for the CI job (.github/workflows/ios.yml, mode `perf`).
//  Variants: `-nojuice` (LiveJuice.off), `-mute` (sound and music off in Settings, the audio engine still runs),
//  `-nosound` (the same and the engine stopped), `-nodecor` (Perf.forceHot: decorative loops paused),
//  `-motion` (short idles, for the screen recording of CI mode `motion`).
//

import SwiftUI
import UIKit
import QuartzCore
import Darwin

// MARK: - Launch flags

/// Always compiled; constant `false` in the App Store build, so the hooks cost nothing there.
enum PerfFlags {
    #if DEBUG || targetEnvironment(simulator)
    static let enabled = CommandLine.arguments.contains("-perf")
    static func has(_ flag: String) -> Bool { enabled && CommandLine.arguments.contains(flag) }
    #else
    static let enabled = false
    static func has(_ flag: String) -> Bool { false }
    #endif

    static var noJuice: Bool { has("-nojuice") }
    static var mute: Bool { has("-mute") }
    static var noSound: Bool { has("-nosound") }
    static var noDecor: Bool { has("-nodecor") }
    static var motion: Bool { has("-motion") }
}

/// The three places the app calls the probe from (RootView after the splash work, GameController.start).
@MainActor
enum PerfHooks {
    static func afterBoot() {
        #if DEBUG || targetEnvironment(simulator)
        PerfProbe.shared.start()
        #endif
    }

    static func gameStarted(_ controller: GameController) {
        #if DEBUG || targetEnvironment(simulator)
        PerfProbe.shared.game = controller
        #endif
    }
}

#if DEBUG || targetEnvironment(simulator)

// MARK: - Frame statistics

/// Frames and CPU time of one stretch of time.
struct PerfWindow: Equatable {
    /// A gap above this is at least one dropped frame at 60 Hz (two frame intervals = 33 ms).
    static let hitchShort = 0.030
    /// A gap above this is a freeze the player sees.
    static let hitchLong = 0.100

    private(set) var wall: Double = 0
    private(set) var frames = 0
    private(set) var hitch33 = 0
    private(set) var hitch100 = 0
    private(set) var dropped = 0
    private(set) var maxFrame: Double = 0
    /// CPU seconds of the process / of the main thread.
    var cpu: Double = 0
    var cpuMain: Double = 0

    mutating func addFrame(_ dt: Double, frameDuration: Double) {
        guard dt > 0 else { return }
        frames += 1
        wall += dt
        if dt > PerfWindow.hitchShort { hitch33 += 1 }
        if dt > PerfWindow.hitchLong { hitch100 += 1 }
        if frameDuration > 0 { dropped += max(0, Int((dt / frameDuration).rounded()) - 1) }
        maxFrame = max(maxFrame, dt)
    }

    var fps: Double { wall > 0 ? Double(frames) / wall : 0 }
    /// 100 = one core busy all the time.
    var cpuPercent: Double { wall > 0 ? cpu / wall * 100 : 0 }
    var cpuMainPercent: Double { wall > 0 ? cpuMain / wall * 100 : 0 }

    static func + (a: PerfWindow, b: PerfWindow) -> PerfWindow {
        var r = a
        r.wall += b.wall
        r.frames += b.frames
        r.hitch33 += b.hitch33
        r.hitch100 += b.hitch100
        r.dropped += b.dropped
        r.maxFrame = max(a.maxFrame, b.maxFrame)
        r.cpu += b.cpu
        r.cpuMain += b.cpuMain
        return r
    }

    var json: [String: Any] {
        ["wall": PerfProbe.round(wall, 2), "frames": frames, "fps": PerfProbe.round(fps, 1),
         "hitch33": hitch33, "hitch100": hitch100, "dropped": dropped,
         "maxFrameMs": PerfProbe.round(maxFrame * 1_000, 1),
         "cpu": PerfProbe.round(cpuPercent, 1), "cpuMain": PerfProbe.round(cpuMainPercent, 1)]
    }
}

/// One screen of the scenario.
struct PerfSegment {
    /// The opening of a screen (transition, first layout, image decoding) is kept apart from its steady state.
    static let enterSeconds = 2.0

    let name: String
    /// Seconds since the probe started / wall clock (the screen recording is cut by it).
    let start: Double
    let epoch: Double
    var enter = PerfWindow()
    var steady = PerfWindow()
    var steadyStarted = false
    /// Highest one-second CPU sample, percent.
    var cpuPeak: Double = 0
    var memSum: Double = 0
    var memCount = 0
    var memMax: Double = 0
    var threads = 0
    var thermal = 0
    var audio = false

    mutating func addFrame(_ dt: Double, at t: Double, frameDuration: Double) {
        if t - start < PerfSegment.enterSeconds {
            enter.addFrame(dt, frameDuration: frameDuration)
        } else {
            steadyStarted = true
            steady.addFrame(dt, frameDuration: frameDuration)
        }
    }

    mutating func addCPU(process: Double, main: Double) {
        if steadyStarted {
            steady.cpu += process
            steady.cpuMain += main
        } else {
            enter.cpu += process
            enter.cpuMain += main
        }
    }

    var json: [String: Any] {
        let all = enter + steady
        var d = all.json
        d["name"] = name
        d["start"] = PerfProbe.round(start, 2)
        d["epoch"] = PerfProbe.round(epoch, 3)
        d["enter"] = enter.json
        d["steady"] = steady.json
        d["cpuPeak"] = PerfProbe.round(cpuPeak, 1)
        d["memMB"] = PerfProbe.round(memCount > 0 ? memSum / Double(memCount) : 0, 1)
        d["memMaxMB"] = PerfProbe.round(memMax, 1)
        d["threads"] = threads
        d["thermal"] = thermal
        d["audio"] = audio
        return d
    }
}

/// Step durations (seconds). The same numbers in every run of a mode: runs are only comparable step by step.
struct PerfScenario: Equatable {
    var home = 20.0
    var flight = 4.0
    var goldenHall = 20.0
    var win = 8.0
    var popup = 4.0
    var page = 12.0
    var homeEnd = 10.0
    /// Pause of the bot before each move.
    var think = 0.7

    /// Levels the bot plays: a plain 8x8, one with 201+ mechanics (locks, resin), a boss.
    static let levels: [(tag: String, level: Int)] = [("regular", 36), ("mech", 262), ("boss", 260)]

    static let perf = PerfScenario()
    /// Screen recording: the idle screens are short, the moments with motion keep their length.
    static let motion = PerfScenario(home: 5, flight: 4, goldenHall: 8, win: 9, popup: 5, page: 6, homeEnd: 3, think: 0.5)

    /// The bot's next move: the stored solution while the player is on it, nil once it is exhausted.
    static func scripted(_ solution: [(species: Species, pos: Pos)], move: Int) -> (species: Species, pos: Pos)? {
        move >= 0 && move < solution.count ? solution[move] : nil
    }
}

// MARK: - Fixture

@MainActor
enum PerfFixture {
    /// Levels the fixture player has won (the next one, 262, is played by the bot).
    static let wonLevels = 261

    /// Progress of a returning player. Pure: everything it needs comes in as arguments.
    nonisolated static func applyProgress(_ s: inout PlayerState, levels: [LevelDef], bosses: [Int], now: Date) {
        let won = levels.map(\.id).max() ?? 0
        s.tutorialDone = true
        s.maxLevel = max(s.maxLevel, won + 1)
        s.coins = 4_200
        s.gems = 180
        s.lives = max(s.lives, 5)
        s.firstInstallDate = now.addingTimeInterval(-45 * 86_400)
        s.sessionCount = max(s.sessionCount, 60)
        // Streak >= 3: the flames around "Play" are on, as for a player on a roll.
        s.firstTryStreak = 4
        s.failStreak = 0
        s.attAsked = true
        s.notificationsAsked = true
        for lv in levels {
            // 2 stars on a few levels (every 7th from 3, every 11th from 5), 3 stars elsewhere.
            let stars = (lv.id % 7 == 3 || lv.id % 11 == 5) ? 2 : 3
            s.levelStars[lv.id] = max(s.levelStars[lv.id] ?? 0, stars)
            var frags = Set(s.paintingFragments[lv.paintingId] ?? [])
            frags.insert(lv.fragment)
            s.paintingFragments[lv.paintingId] = frags.sorted()
            if frags.count >= 4 && !s.completedPaintings.contains(lv.paintingId) {
                s.completedPaintings.append(lv.paintingId)
            }
        }
        s.levelsCompletedTotal = max(s.levelsCompletedTotal, won + 20)
        s.museum.introDone = true
        s.museum.bossBonusLevels = bosses
        s.museum.earnedTotal = s.levelStars.values.reduce(0, +) + bosses.count
        s.goldenHall.opened = true
        s.goldenHall.openedAt = now.addingTimeInterval(-10 * 86_400)
        s.goldenHall.tasks = [0: 0, 1: 1, 2: 0]
        // No onboarding beats, tab fly-ins or system prompts in the middle of a measurement.
        s.onboarding.shownBeats = BeatID.allCases.map(\.rawValue)
        s.onboarding.queuedBeats = []
        s.onboarding.sessionNumber = max(s.onboarding.sessionNumber, 60)
        s.onboarding.firstSessionEnded = true
        s.onboarding.featuresAnnounced = Feature.allCases.map(\.rawValue)
        s.greenhouse.introSeen = true
        s.pendingPacks[PackType.rare.rawValue] = 1
        s.settings.language = AppLanguage.ru.rawValue
        s.settings.vibrationOn = false
    }

    /// The whole fixture on the shared save (after `AppBootstrap.launch`, before the home screen appears).
    static func apply() {
        let store = SaveStore.shared
        let now = Date()
        let paintingIds = PaintingStore.shared.paintings.map(\.id)
        let levels = (1...wonLevels).map { LevelStore.shared.level($0, paintingIds: paintingIds) }
        let bosses = (1...wonLevels).filter { Economy.shared.isBossLevel($0) }
        store.update { applyProgress(&$0, levels: levels, bosses: bosses, now: now) }
        CoreLocale.languageOverride = AppLanguage.ru.rawValue

        // Museum: every room behind the player is repaired, the current one is half done.
        let museum = Museum.shared
        let defs = museum.roomDefs
        let maxLevel = store.state.maxLevel
        store.update { s in
            var spent = 0
            for def in defs {
                guard def.id == defs.first?.id || maxLevel >= def.levels.lowerBound else { continue }
                let finished = maxLevel > def.levels.upperBound
                var room = s.museum.rooms[def.id] ?? MuseumRoomState(id: def.id)
                room.tasksDone = max(room.tasksDone, finished ? def.taskCosts.count : def.taskCosts.count / 2)
                for i in 0..<room.tasksDone where room.chosen[i] == nil {
                    room.chosen[i] = DecorVariant.free1.rawValue
                    room.owned.append("\(i):\(DecorVariant.free1.rawValue)")
                }
                if finished {
                    room.completed = true
                    room.completedAt = room.completedAt ?? now.addingTimeInterval(-86_400)
                }
                s.museum.rooms[def.id] = room
                spent += def.taskCosts.prefix(room.tasksDone).reduce(0, +)
            }
            s.museum.stars = max(0, s.museum.earnedTotal - spent)
        }

        // Two legendary frames (the "Golden family" frame the photo pack sells) on the latest gold paintings.
        let gold = store.state.completedPaintings.reversed().filter { museum.frameTier(paintingId: $0) == .gold }
        let frame = "frame_golden_family"
        store.update { s in
            if !s.showcase.ownedCosmetics.contains(frame) { s.showcase.ownedCosmetics.append(frame) }
            for id in gold.prefix(2) { s.showcase.paintingFrames[id] = frame }
        }

        // Greenhouse: two plants growing.
        let greenhouse = Greenhouse.shared
        let plants = greenhouse.availablePlants
        for (i, plant) in plants.prefix(2).enumerated() where i < greenhouse.plots.count {
            _ = greenhouse.plant(plant.id, in: i)
        }
        GameCenterService.shared.evaluateAchievements()
        // The system rating sheet would make the scene inactive (every decor loop pauses) mid-run.
        ReviewPrompter.shared.presenter = {}
    }
}

// MARK: - Probe

@MainActor
final class PerfProbe: NSObject {
    static let shared = PerfProbe()

    /// Controller of the level on screen (set by `GameController.start`).
    weak var game: GameController?

    private var link: CADisplayLink?
    private var started = false
    private var finished = false
    private var t0: CFTimeInterval = 0
    private var lastTick: CFTimeInterval = 0
    private var lastSample: CFTimeInterval = 0
    private var mainThread: thread_act_t = 0
    /// CPU clocks at the last reading (attributed to segments) and at the last one-second sample.
    private var lastCPU: Double = 0
    private var lastMain: Double = 0
    private var sampleCPU: Double = 0
    private var sampleMain: Double = 0

    private var segments: [PerfSegment] = []
    private var samples: [[Double]] = []
    private var worst: [(ms: Double, segment: String, t: Double)] = []
    private var levelResults: [[String: Any]] = []
    private var notes: [String] = []
    /// Motion mode: wall-clock times of the white sync frames (`syncFlash`).
    private var syncEpochs: [Double] = []
    private var inactiveSamples = 0
    private let startedEpoch = Date().timeIntervalSince1970
    private let ioQueue = DispatchQueue(label: "perf.probe.io", qos: .utility)

    private var scenario: PerfScenario { PerfFlags.motion ? .motion : .perf }

    nonisolated static func round(_ x: Double, _ digits: Int) -> Double {
        let k = pow(10, Double(digits))
        return (x * k).rounded() / k
    }

    // MARK: Start

    /// Fixture, variant switches, the display link and the scenario. Called once, after the splash work.
    func start() {
        guard PerfFlags.enabled, !started else { return }
        started = true
        PerfFixture.apply()
        if PerfFlags.noJuice { LiveJuice.off = true }
        if PerfFlags.noDecor { Perf.shared.forceHot(true) }
        if PerfFlags.mute || PerfFlags.noSound {
            SaveStore.shared.update { s in
                s.settings.soundOn = false
                s.settings.musicOn = false
            }
            SoundEngine.shared.updateMusic()
            if PerfFlags.noSound { SoundEngine.shared.probeStopEngine() }
        }
        try? FileManager.default.removeItem(at: PerfProbe.directory)
        try? FileManager.default.createDirectory(at: PerfProbe.directory, withIntermediateDirectories: true)

        mainThread = pthread_mach_thread_np(pthread_self())
        t0 = CACurrentMediaTime()
        lastSample = t0
        lastCPU = PerfProbe.processCPU()
        lastMain = PerfProbe.threadCPU(mainThread)
        sampleCPU = lastCPU
        sampleMain = lastMain
        let l = CADisplayLink(target: self, selector: #selector(tick(_:)))
        l.add(to: .main, forMode: .common)
        link = l

        begin("launch")
        Task { @MainActor in await self.runScenario() }
        // A stuck scenario must still hand a result to CI.
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 600 * 1_000_000_000)
            self.finish(error: "timeout")
        }
    }

    // MARK: Sampling

    @objc private func tick(_ link: CADisplayLink) {
        let ts = link.timestamp
        defer { lastTick = ts }
        guard lastTick > 0, !finished, let i = segments.indices.last else { return }
        let dt = ts - lastTick
        let t = ts - t0
        if !segments[i].steadyStarted && t - segments[i].start >= PerfSegment.enterSeconds {
            // CPU spent so far belongs to the opening of the screen.
            reading()
        }
        segments[i].addFrame(dt, at: t, frameDuration: link.duration)
        if dt > PerfWindow.hitchShort { noteWorst(dt, segment: segments[i].name, t: t) }
        if ts - lastSample >= 1 { sample(ts) }
    }

    /// Attributes the CPU time since the last reading to the current segment.
    private func reading() {
        let cpu = PerfProbe.processCPU()
        let main = PerfProbe.threadCPU(mainThread)
        if let i = segments.indices.last {
            segments[i].addCPU(process: max(0, cpu - lastCPU), main: max(0, main - lastMain))
        }
        lastCPU = cpu
        lastMain = main
    }

    /// Once a second: CPU of the last second, memory, thread count.
    private func sample(_ ts: CFTimeInterval) {
        let wall = ts - lastSample
        lastSample = ts
        let cpu = PerfProbe.processCPU()
        let main = PerfProbe.threadCPU(mainThread)
        let pct = wall > 0 ? (cpu - sampleCPU) / wall * 100 : 0
        let mainPct = wall > 0 ? (main - sampleMain) / wall * 100 : 0
        sampleCPU = cpu
        sampleMain = main
        let mem = Double(PerfProbe.footprint()) / 1_048_576
        if UIApplication.shared.applicationState != .active { inactiveSamples += 1 }
        samples.append([PerfProbe.round(ts - t0, 1), PerfProbe.round(pct, 1), PerfProbe.round(mainPct, 1),
                        PerfProbe.round(mem, 1)])
        guard let i = segments.indices.last else { return }
        if segments[i].steadyStarted { segments[i].cpuPeak = max(segments[i].cpuPeak, pct) }
        segments[i].memSum += mem
        segments[i].memCount += 1
        segments[i].memMax = max(segments[i].memMax, mem)
        segments[i].threads = PerfProbe.threadCount()
        segments[i].thermal = ProcessInfo.processInfo.thermalState.rawValue
        segments[i].audio = SoundEngine.shared.probeEngineRunning
        reading()
    }

    private func noteWorst(_ dt: Double, segment: String, t: Double) {
        worst.append((PerfProbe.round(dt * 1_000, 1), segment, PerfProbe.round(t, 2)))
        worst.sort { $0.ms > $1.ms }
        if worst.count > 12 { worst.removeLast(worst.count - 12) }
    }

    // MARK: Segments

    /// Starts the next screen of the scenario; the previous one ends here.
    func begin(_ name: String) {
        guard !finished else { return }
        reading()
        let now = CACurrentMediaTime()
        segments.append(PerfSegment(name: name, start: now - t0, epoch: Date().timeIntervalSince1970))
        save(now: name)
    }

    private func finish(error: String? = nil) {
        guard !finished else { return }
        reading()
        finished = true
        link?.invalidate()
        link = nil
        if let error { notes.append(error) }
        save(now: "done", done: true)
    }

    // MARK: Output

    static var directory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return docs.appendingPathComponent("perf", isDirectory: true)
    }

    private var variant: String {
        let names = ["-nojuice", "-mute", "-nosound", "-nodecor", "-motion"].filter { PerfFlags.has($0) }
            .map { String($0.dropFirst()) }
        return names.isEmpty ? "base" : names.joined(separator: "+")
    }

    private func report(done: Bool) -> [String: Any] {
        let screen = UIScreen.main
        var debug = false
        #if DEBUG
        debug = true
        #endif
        var simulator = false
        #if targetEnvironment(simulator)
        simulator = true
        #endif
        let env = ProcessInfo.processInfo.environment
        return [
            "schema": 1,
            "variant": variant,
            "finished": done,
            "debug": debug,
            "simulator": simulator,
            "device": env["SIMULATOR_MODEL_IDENTIFIER"] ?? UIDevice.current.model,
            "deviceName": env["SIMULATOR_DEVICE_NAME"] ?? UIDevice.current.name,
            "os": UIDevice.current.systemVersion,
            "screenHz": screen.maximumFramesPerSecond,
            "screen": "\(Int(screen.bounds.width))x\(Int(screen.bounds.height))@\(Int(screen.scale))x",
            "startedEpoch": PerfProbe.round(startedEpoch, 3),
            "totalSeconds": PerfProbe.round(CACurrentMediaTime() - t0, 1),
            "inactiveSamples": inactiveSamples,
            "notes": notes,
            "sync": syncEpochs.map { PerfProbe.round($0, 3) },
            "levels": levelResults,
            "segments": segments.map(\.json),
            "samples": samples,
            "worstFrames": worst.map { ["ms": $0.ms, "segment": $0.segment, "t": $0.t] as [String: Any] },
        ]
    }

    /// Writes perf.json (and done.txt at the end) off the main thread; now.txt tells CI which screen is up.
    private func save(now name: String, done: Bool = false) {
        let dict = report(done: done)
        let dir = PerfProbe.directory
        ioQueue.async {
            try? name.write(to: dir.appendingPathComponent("now.txt"), atomically: true, encoding: .utf8)
            guard let data = try? JSONSerialization.data(withJSONObject: dict, options: [.sortedKeys]) else { return }
            try? data.write(to: dir.appendingPathComponent("perf.json"), options: .atomic)
            if done { try? "done".write(to: dir.appendingPathComponent("done.txt"), atomically: true, encoding: .utf8) }
        }
    }

    // MARK: Mach readings

    /// CPU seconds of the whole process (all threads, finished ones included).
    nonisolated static func processCPU() -> Double {
        var ts = timespec()
        guard clock_gettime(CLOCK_PROCESS_CPUTIME_ID, &ts) == 0 else { return 0 }
        return Double(ts.tv_sec) + Double(ts.tv_nsec) / 1_000_000_000
    }

    /// CPU seconds (user + system) of one thread.
    nonisolated static func threadCPU(_ thread: thread_act_t) -> Double {
        var info = thread_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<thread_basic_info>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                thread_info(thread, thread_flavor_t(THREAD_BASIC_INFO), $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return 0 }
        return Double(info.user_time.seconds) + Double(info.user_time.microseconds) / 1_000_000
            + Double(info.system_time.seconds) + Double(info.system_time.microseconds) / 1_000_000
    }

    nonisolated static func threadCount() -> Int {
        var list: thread_act_array_t?
        var count: mach_msg_type_number_t = 0
        guard task_threads(mach_task_self_, &list, &count) == KERN_SUCCESS, let list else { return 0 }
        for i in 0..<Int(count) { mach_port_deallocate(mach_task_self_, list[i]) }
        vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: list)),
                      vm_size_t(Int(count) * MemoryLayout<thread_act_t>.stride))
        return Int(count)
    }

    /// Physical footprint in bytes (what jetsam counts).
    nonisolated static func footprint() -> UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return kr == KERN_SUCCESS ? info.phys_footprint : 0
    }

    // MARK: Scenario

    private var router: AppRouter { AppRouter.shared }

    private func pause(_ seconds: Double) async {
        guard seconds > 0 else { return }
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    /// Polls `condition` every 50 ms; false when `timeout` passed first.
    private func wait(_ timeout: Double, until condition: () -> Bool) async -> Bool {
        let end = CACurrentMediaTime() + timeout
        while !condition() {
            if CACurrentMediaTime() >= end { return false }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        return true
    }

    /// One measured screen: `name` for `seconds`.
    private func measure(_ name: String, _ seconds: Double) async {
        begin(name)
        await pause(seconds)
    }

    private func runScenario() async {
        let sc = scenario
        guard await wait(40, until: { self.router.route == .home }) else {
            // The splash decided otherwise (consent screen): go home ourselves rather than lose the run.
            notes.append("home not reached by itself")
            router.goHome()
            await pause(2)
            await afterHome(sc)
            return
        }
        await afterHome(sc)
    }

    private func afterHome(_ sc: PerfScenario) async {
        // Home fades in, the session-start popup (daily reward, offer) appears: close whatever came.
        await pause(2.5)
        await closePopups(tag: nil, dwell: 0)
        router.homeTab = .museum
        await syncFlash()

        await measure("home", sc.home)

        // Reward flight into the HUD: what a claimed daily reward does (LiveJuice.swift).
        begin("reward_flight")
        await pause(0.5)
        Economy.shared.earn(.coins, 250, source: .daily)
        Economy.shared.earn(.gems, 15, source: .daily)
        await pause(sc.flight - 0.5)

        router.push(.goldenHall)
        await measure("golden_hall", sc.goldenHall)
        router.popAll()
        await pause(0.8)
        await closePopups(tag: nil, dwell: 0)

        for item in PerfScenario.levels {
            await playLevel(tag: item.tag, level: item.level, sc)
        }

        if Economy.shared.totalPendingPacks > 0 {
            router.push(.packOpen)
            await measure("pack_open", sc.page)
            router.popAll()
            await pause(0.8)
            await closePopups(tag: nil, dwell: 0)
        }

        router.collectionsSegment = .album
        router.homeTab = .collections
        await measure("album", sc.page)

        router.homeTab = .shop
        await measure("shop", sc.page)

        router.homeTab = .museum
        await pause(1)
        await greenhouse(sc)

        router.homeTab = .events
        await measure("events", sc.page)

        router.homeTab = .museum
        await measure("home_end", sc.homeEnd)
        if PerfFlags.motion {
            begin("end")
            await syncFlash()
        }
        finish()
    }

    /// Motion mode: half a second of white over the whole window. The storyboard tool finds the two
    /// flashes in the recording, which gives the exact mapping between the app's clock and the video's
    /// (`simctl io recordVideo` starts and paces the file on its own).
    private func syncFlash() async {
        guard PerfFlags.motion else { return }
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }
        guard let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first else { return }
        let flash = UIView(frame: window.bounds)
        flash.backgroundColor = .white
        flash.isUserInteractionEnabled = false
        window.addSubview(flash)
        syncEpochs.append(Date().timeIntervalSince1970)
        await pause(0.5)
        flash.removeFromSuperview()
        await pause(0.35)
    }

    /// The greenhouse is a full-screen cover of a home medallion; presented the same way (the home screen stays
    /// alive under it, as in the app).
    private func greenhouse(_ sc: PerfScenario) async {
        guard Greenhouse.shared.isUnlocked, let top = CoreUI.topViewController() else {
            notes.append("greenhouse skipped")
            return
        }
        let view = GreenhouseView()
            .coversRewardFlight()
            .environment(\.locale, Locale(identifier: CoreLocale.language.rawValue))
            .environment(\.decorPaused, Perf.shared.hot)
        let host = UIHostingController(rootView: view)
        host.modalPresentationStyle = .fullScreen
        begin("greenhouse")
        top.present(host, animated: true)
        await pause(sc.page)
        host.dismiss(animated: true)
        await pause(0.8)
    }

    /// Popups on screen (after a win: painting complete, pack, offer...): each is measured for `dwell` seconds
    /// under `tag` and closed. With no tag they are just closed.
    private func closePopups(tag: String?, dwell: Double) async {
        var rounds = 0
        while rounds < 8 {
            rounds += 1
            guard let top = router.overlays.last else {
                // A queued screen is pushed 0.25 s after the stack empties.
                await pause(0.7)
                if router.overlays.isEmpty { return }
                continue
            }
            if let tag {
                begin("popup_\(tag)_\(PerfProbe.popupName(top.id))")
                await pause(dwell)
            }
            router.dismiss(top)
            await pause(0.5)
        }
        router.popAll()
        await pause(0.5)
    }

    /// "painting_complete_mona_lisa" -> "painting_complete": the same name whatever the painting / offer is.
    nonisolated static func popupName(_ id: String) -> String {
        for prefix in ["painting_complete", "painting_detail", "album_set", "card_detail", "event", "offer",
                       "museum_task", "beat", "story", "mechanic_intro", "room_opened", "showcase", "skin_reveal",
                       "photo_detail", "photo_complete"] where id.hasPrefix(prefix + "_") {
            return prefix
        }
        return id
    }

    /// The bot plays campaign level `level` along its stored solution (the hint when it leaves the script),
    /// stays on the win screen and leaves through the same door as the "Next" button, without the interstitial.
    private func playLevel(tag: String, level: Int, _ sc: PerfScenario) async {
        game = nil
        begin("level_\(tag)")
        let launched = CACurrentMediaTime()
        router.startLevel(.campaign(level), boosters: [])
        guard await wait(20, until: { self.game != nil && self.router.game != nil }), let c = game else {
            notes.append("level \(level) did not start")
            await closePopups(tag: nil, dwell: 0)
            return
        }
        let session = c.session
        let solution = session.level.solutionMoves
        var offScript = false
        // Screen transition, start plaque.
        await pause(1.5)
        var turns = 0
        while turns < 90 {
            turns += 1
            _ = await wait(15, until: { session.phase != .animating && c.anim == nil })
            guard session.phase == .playing else { break }
            await pause(sc.think)
            let before = session.moves
            if !offScript, let m = PerfScenario.scripted(solution, move: before) {
                if session.selectedSpecies != m.species { c.select(m.species) }
                c.tap(m.pos)
            }
            if session.moves == before {
                offScript = true
                if let h = session.hint() {
                    if session.selectedSpecies != h.species { c.select(h.species) }
                    c.tap(h.pos)
                }
            }
            if session.moves == before { break }
        }
        var won = false
        var stars = 0
        if case .won(let n) = session.phase {
            won = true
            stars = n
        }
        levelResults.append(["tag": tag, "level": level, "won": won, "stars": stars, "moves": session.moves,
                             "par": session.par, "offScript": offScript,
                             "seconds": PerfProbe.round(CACurrentMediaTime() - launched, 1)])
        if won {
            let shown = await wait(8, until: { c.showWin })
            if !shown { notes.append("win screen of \(level) not shown") }
            await measure("win_\(tag)", sc.win)
            router.endGame(completedPainting: c.bridge.completedPainting, won: true,
                           completedPhotoId: c.bridge.completedPhotoId)
        } else {
            notes.append("level \(level) not won: \(session.phase)")
            c.bridge.giveUp()
            router.endGame()
        }
        game = nil
        await pause(1)
        await closePopups(tag: tag, dwell: sc.popup)
    }
}

#endif
