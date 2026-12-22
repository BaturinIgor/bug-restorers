//
//  SoundEngine.swift
//  GameCore
//
//  Procedural sound effects: every effect is synthesized once into a PCM buffer at start-up and
//  played through a pool of 12 AVAudioPlayerNodes. The session category is .ambient (respects the
//  silent switch, mixes with other audio). Respects Settings > Sound / Music. Music is played from
//  the bundle (Resources/Audio/music_*.m4a, see Resources/Audio/CREDITS.txt); fanfares duck it.
//  Recorded samples (Resources/Audio/sfx_*.caf, mono 44.1 kHz) replace the synthesized buffer of the
//  same effect when bundled; a missing file keeps the synthesized version. The crunch stays synthesized.
//
//  Game feel (docs/08-game-feel.md section 8): the crunch of the k-th eaten cell plays the k-th note
//  of a major pentatonic over three octaves from G4 (3 noise variants rotate so long moves do not
//  sound like a machine gun); star chimes ascend E6 / G6 / C7; coin ticks rise a semitone per coin.
//  The same effect is never started twice within 30 ms.
//
//  Round 14 (heat): the AVAudioEngine no longer renders silence all session long. `AudioRig` owns the engine on
//  its own serial queue: it starts on the first sound, pauses a few seconds after the last one has ended
//  (`EngineIdle`), and stays paused while sound is off, during a full-screen ad and in the background. Nothing of
//  it runs on the main thread, so waking the engine never costs a frame.
//

import Foundation
import AVFoundation
import UIKit

/// When an idle sound engine may be paused: `idleSeconds` after the last scheduled sound has ended.
/// Pure bookkeeping (times in seconds of any monotonic clock), used by `AudioRig` on its queue.
struct EngineIdle {
    /// Silence after the last sound before the engine is paused.
    static let idleSeconds: TimeInterval = 4

    /// When the last scheduled sound ends.
    private(set) var quietAt: TimeInterval = 0

    /// A sound of `duration` seconds starts at `now` (0 = the engine was only woken up).
    mutating func noteSound(now: TimeInterval, duration: TimeInterval) {
        quietAt = max(quietAt, now + max(0, duration))
    }

    /// Seconds until the engine may pause; <= 0 means now.
    func pauseIn(now: TimeInterval) -> TimeInterval {
        quietAt + EngineIdle.idleSeconds - now
    }
}

/// The AVAudioEngine and its pool of player nodes, all touched on one private serial queue.
/// - Runs only while there is something to hear: started by the first sound (or `warm`), paused `EngineIdle`
///   seconds after the last sound has ended, and paused at once when effects are not allowed (sound off,
///   full-screen ad, background). An idle engine kept a real-time render thread awake about 43 times a second.
/// - `engine.start()` and `player.play()` never run on the main thread, so the first sound after a pause costs
///   no frame; the pause keeps the engine prepared, so starting again takes a few milliseconds. The engine is
///   only paused after its sounds have ended, so there is nothing to click.
final class AudioRig: @unchecked Sendable {
    private let queue = DispatchQueue(label: "bugrestorers.sound.rig", qos: .userInitiated)
    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var next = 0
    private var allowed = false
    private var idle = EngineIdle()
    private var idleCheckArmed = false
    private var probeOff = false

    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// Attaches `count` player nodes (mono `format`) and prepares the engine. Call once.
    func configure(format: AVAudioFormat, players count: Int) {
        queue.async {
            guard self.players.isEmpty else { return }
            for _ in 0..<count {
                let p = AVAudioPlayerNode()
                self.engine.attach(p)
                self.engine.connect(p, to: self.engine.mainMixerNode, format: format)
                self.players.append(p)
            }
            self.engine.mainMixerNode.outputVolume = 0.9
            self.engine.prepare()
        }
    }

    /// Perf probe (`-nosound`): the engine stops outright and stays off for the run.
    func probeStop() {
        queue.sync {
            self.allowed = false
            self.probeOff = true
            self.players.forEach { $0.stop() }
            self.engine.stop()
        }
    }

    var probeRunning: Bool { queue.sync { engine.isRunning } }

    /// Effects may play (sound on, no ad, foreground). false: every player stops and the engine pauses now.
    func setAllowed(_ on: Bool) {
        queue.async {
            self.allowed = on && !self.probeOff
            if !self.allowed { self.pauseNow() }
        }
    }

    /// Starts the engine ahead of the first sound; it pauses again after `EngineIdle.idleSeconds` of silence.
    func warm() {
        queue.async {
            guard self.allowed, self.startIfNeeded() else { return }
            self.idle.noteSound(now: AudioRig.now, duration: 0)
            self.armIdleCheck()
        }
    }

    /// Plays `buffer` (`seconds` long) on the next player node of the pool.
    func play(_ buffer: AVAudioPCMBuffer, volume: Float, seconds: Double) {
        queue.async {
            guard self.allowed, self.startIfNeeded() else { return }
            let p = self.players[self.next]
            self.next = (self.next + 1) % self.players.count
            p.volume = volume
            p.scheduleBuffer(buffer, at: nil, options: [.interrupts], completionHandler: nil)
            if !p.isPlaying { p.play() }
            self.idle.noteSound(now: AudioRig.now, duration: seconds)
            self.armIdleCheck()
        }
    }

    // MARK: On the queue

    private func startIfNeeded() -> Bool {
        guard !players.isEmpty else { return false }
        if engine.isRunning { return true }
        do {
            try engine.start()
        } catch {
            print("[SoundEngine] start failed: \(error)")
        }
        return engine.isRunning
    }

    private func pauseNow() {
        players.forEach { $0.stop() }
        if engine.isRunning { engine.pause() }
    }

    /// One pending check at a time: when it fires and the last sound ended long enough ago, the engine pauses;
    /// a later sound simply moves the deadline and the check sleeps again.
    private func armIdleCheck() {
        guard !idleCheckArmed else { return }
        idleCheckArmed = true
        let wait = max(0.1, idle.pauseIn(now: AudioRig.now))
        queue.asyncAfter(deadline: .now() + wait) {
            self.idleCheckArmed = false
            guard self.engine.isRunning else { return }
            if self.idle.pauseIn(now: AudioRig.now) > 0.05 {
                self.armIdleCheck()
            } else {
                self.pauseNow()
            }
        }
    }
}

@MainActor
final class SoundEngine {
    static let shared = SoundEngine()

    enum Sfx: String, CaseIterable {
        case click
        case crunch        // use playCrunch(step:) for the pentatonic pitch
        case win
        case fail
        case packOpen
        case coin
        case yum
        case cardFlip
        // game feel
        case chomp         // jaws snapping
        case sparkle       // three bell pings
        case whoosh        // short noise sweep
        case stamp         // low thump + slap ("Restoration complete")
        case fanfare       // brass arpeggio + chord + sparkle
        case glutton       // yum + C-E-G-C arpeggio (10+ cells)
        case feast         // yum + 5-note run + sparkle (15+ cells)
        case tick          // very soft click (press preview)
        case thud          // missed star
        case wake          // sleeper jumps out
        case charge        // pack charging (rising swell, 900 ms)
        case drumroll      // v2: skin reveal curtain (noise roll, 900 ms, rising)
    }

    private let sampleRate: Double = 44_100
    private let rig = AudioRig()
    private let format: AVAudioFormat?
    /// The app is in the background: nothing is scheduled, the engine is paused.
    private var inBackground = false
    private var buffers: [Sfx: AVAudioPCMBuffer] = [:]
    /// [variant][step]
    private var crunchBuffers: [[AVAudioPCMBuffer]] = []
    private var starBuffers: [AVAudioPCMBuffer] = []
    private var coinTickBuffers: [AVAudioPCMBuffer] = []
    private var comboBuffers: [AVAudioPCMBuffer] = []
    /// Update 1.1: the combo pop, one buffer per semitone 0...8 above A5.
    private var comboPopBuffers: [AVAudioPCMBuffer] = []
    private var lastPlayed: [String: TimeInterval] = [:]
    private var started = false
    private var suspended = false
    private var musicPlayer: AVAudioPlayer?
    private var observers: [NSObjectProtocol] = []
    private var duckToken = 0
    /// v2: rendered skin timbres (16 pentatonic notes each), built on first use.
    private var timbreBuffers: [SkinTimbre: [AVAudioPCMBuffer]] = [:]
    /// v2: current music theme (normal / hard / golden hall).
    private(set) var musicTheme: MusicTheme = .normal
    /// Event effects: bundled sample, else a synthesized stand-in (built on first use).
    private var eventBuffers: [EventSfx: AVAudioPCMBuffer] = [:]

    /// Bundled sample per effect (Resources/Audio/<name>.caf). Effects without an entry stay synthesized.
    static let sampleNames: [Sfx: String] = [
        .click: "sfx_click", .tick: "sfx_tick", .coin: "sfx_coin", .cardFlip: "sfx_card_flip",
        .packOpen: "sfx_pack_open", .win: "sfx_win", .fanfare: "sfx_fanfare", .fail: "sfx_fail",
        .sparkle: "sfx_sparkle", .whoosh: "sfx_whoosh", .stamp: "sfx_stamp", .thud: "sfx_thud",
    ]

    /// Major pentatonic, semitones above G4, one note per eaten cell (capped at the top note).
    static let pentatonic: [Int] = [0, 2, 4, 7, 9, 12, 14, 16, 19, 21, 24, 26, 28, 31, 33, 36]
    static let crunchBaseHz: Double = 392
    /// Number of crunch pitch steps (cell 0 ... cell 15+ of a move).
    var crunchSteps: Int { SoundEngine.pentatonic.count }
    private let crunchVariants = 3
    private let musicVolume: Float = 0.35

    private init() {
        format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)
    }

    var soundOn: Bool { SaveStore.shared.state.settings.soundOn }
    var musicOn: Bool { SaveStore.shared.state.settings.musicOn }

    // MARK: Lifecycle

    /// Configures the audio session, renders all buffers and starts the engine. Safe to call again.
    func start() {
        guard !started else { return }
        started = true
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
        renderAll()
        if let format { rig.configure(format: format, players: 12) }
        syncRig(warm: true)
        observe()
        updateMusic()
    }

    /// Pauses all audio while a full-screen ad plays.
    func setSuspended(_ value: Bool) {
        suspended = value
        if value { musicPlayer?.pause() }
        syncRig(warm: !value)
        if !value { updateMusic() }
    }

    /// Settings > Sound was toggled: with sound off the engine is paused at once (it used to keep rendering
    /// silence); switching it on wakes the engine ahead of the first effect.
    func soundSettingChanged() {
        syncRig(warm: true)
    }

    /// Effects may play: sound on, no full-screen ad, app in the foreground.
    private var effectsAllowed: Bool { started && soundOn && !suspended && !inBackground }

    /// Tells the rig whether effects may play (not allowed = players stopped, engine paused now). `warm` starts
    /// the engine ahead of the first sound, off the main thread; it pauses again by itself when nothing plays.
    private func syncRig(warm: Bool) {
        let on = effectsAllowed
        rig.setAllowed(on)
        if on && warm { rig.warm() }
    }

    // MARK: Playback

    /// Plays an effect if sound is on.
    func play(_ sfx: Sfx, volume: Float = 1) {
        if sfx == .crunch { playCrunch(step: 0); return }
        guard let b = buffers[sfx], notTooSoon(sfx.rawValue) else { return }
        schedule(b, volume: volume)
        switch sfx {
        case .fanfare, .feast, .win: duckMusic(seconds: max(1.4, Double(b.frameLength) / sampleRate - 0.3))
        default: break
        }
    }

    /// Crunch for the `step`-th eaten cell of a move: the k-th note of the pentatonic, noise variant k % 3.
    func playCrunch(step: Int, volume: Float = 0.8) {
        guard !crunchBuffers.isEmpty else { return }
        let variant = crunchBuffers[max(0, step) % crunchBuffers.count]
        guard !variant.isEmpty else { return }
        schedule(variant[max(0, min(variant.count - 1, step))], volume: volume)
    }

    /// Star chime of the win screen: index 0, 1, 2 = E6, G6, C7.
    func playStar(_ index: Int) {
        guard !starBuffers.isEmpty else { return }
        schedule(starBuffers[max(0, min(starBuffers.count - 1, index))], volume: 0.9)
    }

    /// Coin landing in the counter: rises a semitone per coin (0...12).
    func playCoinTick(_ index: Int) {
        guard !coinTickBuffers.isEmpty, notTooSoon("coinTick") else { return }
        schedule(coinTickBuffers[max(0, min(coinTickBuffers.count - 1, index))], volume: 0.6)
    }

    /// Combo multiplier went up (2...5): two rising notes, higher for a bigger multiplier.
    func playComboUp(_ multiplier: Int) {
        guard !comboBuffers.isEmpty else { return }
        schedule(comboBuffers[max(0, min(comboBuffers.count - 1, multiplier - 1))], volume: 0.8)
    }

    /// Update 1.1: every combo step (good move in a row) pops one semitone higher: step 1 = A5, step 9+ = F6 (+8).
    func playComboPop(step: Int) {
        guard !comboPopBuffers.isEmpty, notTooSoon("comboPop") else { return }
        let k = max(0, min(comboPopBuffers.count - 1, step - 1))
        schedule(comboPopBuffers[k], volume: 0.7)
    }

    /// Lowers the music to 25% for `seconds` (+0.3 s), then brings it back over 0.4 s.
    func duckMusic(seconds: Double) {
        guard let p = musicPlayer, p.isPlaying else { return }
        duckToken += 1
        let token = duckToken
        p.setVolume(musicVolume * 0.25, fadeDuration: 0.15)
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64((seconds + 0.3) * 1_000_000_000))
            guard let self, self.duckToken == token else { return }
            self.musicPlayer?.setVolume(self.musicVolume, fadeDuration: 0.4)
        }
    }

    /// Starts/stops music according to Settings > Music.
    func updateMusic() {
        guard musicOn, !suspended else {
            musicPlayer?.pause()
            return
        }
        if musicPlayer == nil {
            let url = musicURL(musicTheme.resourceName) ?? musicURL("music_main")
            if let url, let p = try? AVAudioPlayer(contentsOf: url) {
                p.numberOfLoops = -1
                p.volume = 0
                p.enableRate = true
                // Without a dedicated track the hard theme is the main one 10% slower (docs/10 2.5 D).
                p.rate = musicTheme == .hard && url.lastPathComponent.hasPrefix("music_main") ? 0.9 : 1
                p.prepareToPlay()
                musicPlayer = p
            }
        }
        if let p = musicPlayer, !p.isPlaying {
            p.play()
            p.setVolume(musicVolume, fadeDuration: 0.6)
        }
    }

    private func musicURL(_ name: String) -> URL? {
        for ext in ["m4a", "mp3"] {
            if let u = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Audio")
                ?? Bundle.main.url(forResource: name, withExtension: ext) { return u }
        }
        return nil
    }

    // MARK: v2: skin timbres and music themes (docs/10 4.4)

    /// Plays the `step`-th pentatonic note in a skin's timbre (the skin `sfx` slot).
    func playTimbre(_ t: SkinTimbre, step: Int, volume: Float = 0.8) {
        if timbreBuffers[t] == nil {
            timbreBuffers[t] = SoundEngine.pentatonic.compactMap { semis -> AVAudioPCMBuffer? in
                renderTimbre(t, hz: SoundEngine.crunchBaseHz * pow(2.0, Double(semis) / 12.0))
            }
        }
        guard let list = timbreBuffers[t], !list.isEmpty else { return }
        schedule(list[max(0, min(list.count - 1, step))], volume: volume)
    }

    /// The crunch of a skin: its timbre (skins.json `slots.sfx`), else the normal crunch.
    func playSkinCrunch(sfx: String?, step: Int) {
        guard let sfx, let t = SkinTimbre(sfxPreset: sfx) else { playCrunch(step: step); return }
        playTimbre(t, step: step)
    }

    /// Boss / hard levels: music_hard (else main -10% tempo); Golden Hall: music_golden;
    /// events: music_event_<theme>. Missing tracks fall back to music_main. Cross-fades ~0.4 s.
    func setMusicTheme(_ t: MusicTheme) {
        guard t != musicTheme else { return }
        musicTheme = t
        if let old = musicPlayer {
            old.setVolume(0, fadeDuration: 0.35)
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 400_000_000)
                old.stop()
            }
        }
        musicPlayer = nil
        updateMusic()
    }

    /// Event screens: plays music_event_<theme> (winter, dig, board, valentine, merge, spring ...);
    /// nil returns to the main theme. Call on appear / disappear of the event screen.
    func playEventMusic(theme: String?) {
        setMusicTheme(theme.map { MusicTheme.event($0) } ?? .normal)
    }

    /// Event effects (dig, dice board, merge, winter). Bundled sfx_<rawValue>.caf, else a synthesized stand-in.
    func play(event e: EventSfx, volume: Float = 1) {
        if eventBuffers[e] == nil {
            eventBuffers[e] = loadSample("sfx_" + e.rawValue) ?? buffers[e.fallback]
        }
        guard let b = eventBuffers[e], notTooSoon("event." + e.rawValue) else { return }
        schedule(b, volume: volume)
        if e == .digReveal { duckMusic(seconds: 0.8) }
    }

    private func renderTimbre(_ t: SkinTimbre, hz f: Double) -> AVAudioPCMBuffer? {
        var rng = CoreRNG(seed: 0x71B4E &+ RaceBots.fnv1a(t.rawValue))
        switch t {
        case .harp, .lute, .pizzicato:
            // Karplus-Strong pluck.
            let n = max(2, Int(sampleRate / f))
            var line = (0..<n).map { _ in rng.nextDouble() * 2 - 1 }
            var idx = 0
            let damp = t == .lute ? 0.985 : (t == .pizzicato ? 0.97 : 0.996)
            let length = t == .pizzicato ? 0.25 : 0.6
            return render(length) { _, _ in
                let next = (line[idx] + line[(idx + 1) % n]) * 0.5 * damp
                let out = line[idx]
                line[idx] = next
                idx = (idx + 1) % n
                return out
            }
        case .clock:
            return render(0.12) { tt, i in
                let click = (i % 2 == 0 ? 1.0 : -1.0) * exp(-tt * 120) * 0.3
                return sin(2 * Double.pi * (f * 3) * tt) * exp(-tt * 60) * 0.6 + click
            }
        case .glassHarmonica:
            return render(0.7) { tt, _ in
                let a = min(1, tt / 0.03)
                let d = 0.0035
                return (sin(2 * Double.pi * f * tt) + sin(2 * Double.pi * f * (1 + d) * tt) + sin(2 * Double.pi * f * (1 - d) * tt))
                    * a * exp(-tt * 3) / 3
            }
        case .crackle:
            return render(0.3) { tt, _ in
                let crack = rng.nextDouble() < 0.02 ? (rng.nextDouble() * 2 - 1) : 0
                return crack * exp(-tt * 8) + sin(2 * Double.pi * f * 0.5 * tt) * exp(-tt * 10) * 0.5
            }
        case .musicBox, .celesta:
            let decay = t == .musicBox ? 9.0 : 5.0
            return render(0.5) { tt, _ in
                (sin(2 * Double.pi * f * 2 * tt) + 0.3 * sin(2 * Double.pi * f * 6 * tt)) * exp(-tt * decay)
            }
        case .snare:
            return render(0.2) { tt, _ in
                (rng.nextDouble() * 2 - 1) * exp(-tt * 25) * 0.8 + sin(2 * Double.pi * 180 * tt) * exp(-tt * 30) * 0.4
            }
        case .harpsichord, .harpsichordHigh:
            let fh = t == .harpsichordHigh ? f * 2 : f
            return render(0.45) { tt, _ in
                let x = fh * tt - floor(fh * tt)
                return (2 * x - 1) * exp(-tt * 7) * 0.6
            }
        case .organ:
            return render(0.5) { tt, _ in
                let a = min(1, tt / 0.02) * (tt > 0.4 ? max(0, 1 - (tt - 0.4) / 0.1) : 1)
                return (sin(2 * Double.pi * f * tt) + 0.5 * sin(4 * Double.pi * f * tt) + 0.25 * sin(6 * Double.pi * f * tt)) * a / 1.75
            }
        case .gong:
            return render(1.0) { tt, _ in
                let g = f * 0.5
                return (sin(2 * Double.pi * g * tt) + 0.6 * sin(2 * Double.pi * g * 2.76 * tt) + 0.4 * sin(2 * Double.pi * g * 5.4 * tt))
                    * exp(-tt * 3) / 2
            }
        case .sistrum, .sleigh:
            return render(0.3) { tt, _ in
                let jingle = (rng.nextDouble() * 2 - 1) * exp(-tt * 14) * 0.4
                return jingle + sin(2 * Double.pi * f * 4 * tt) * exp(-tt * 12) * 0.5
            }
        case .trumpet:
            return render(0.35) { tt, _ in
                let a = min(1, tt / 0.03) * exp(-tt * 4)
                var v = 0.0
                for h in 1...6 { v += sin(2 * Double.pi * f * Double(h) * tt) / Double(h) }
                return v * a * 0.5
            }
        case .flute:
            return render(0.4) { tt, _ in
                let a = min(1, tt / 0.05) * exp(-tt * 4)
                return (sin(2 * Double.pi * f * 2 * tt) + (rng.nextDouble() * 2 - 1) * 0.05) * a
            }
        case .porcelainBell:
            // thin china "ting": two inharmonic partials, fast decay
            return render(0.45) { tt, _ in
                (sin(2 * Double.pi * f * 2 * tt) + 0.45 * sin(2 * Double.pi * f * 2 * 2.4 * tt)) * exp(-tt * 7) / 1.45
            }
        case .spacePad:
            // soft 80 ms attack, detuned pair plus a sub octave
            return render(0.8) { tt, _ in
                let a = min(1, tt / 0.08) * exp(-tt * 2.2)
                return (sin(2 * Double.pi * f * tt) + sin(2 * Double.pi * f * 1.006 * tt) + 0.5 * sin(Double.pi * f * tt)) * a / 2.5
            }
        case .wood:
            // pitched wood block knock
            return render(0.15) { tt, _ in
                (sin(2 * Double.pi * f * 2 * tt) * 0.7 + sin(2 * Double.pi * f * 5.4 * tt) * 0.3) * exp(-tt * 40)
            }
        case .bell:
            return render(0.8) { tt, _ in
                let a = min(1, tt / 0.004)
                return (sin(2 * Double.pi * f * tt) + 0.5 * sin(2 * Double.pi * f * 2.76 * tt) + 0.25 * sin(2 * Double.pi * f * 5.4 * tt))
                    * a * exp(-tt * 4) / 1.75
            }
        case .chip:
            // 8-bit square, 120 ms gate
            return render(0.18) { tt, _ in
                let x = f * tt - floor(f * tt)
                let gate = tt < 0.12 ? 1.0 : max(0, 1 - (tt - 0.12) / 0.06)
                return (x < 0.5 ? 0.5 : -0.5) * gate
            }
        case .paper:
            // rustle: low-passed noise burst with a faint pitched body
            var lp = 0.0
            return render(0.15) { tt, _ in
                lp += ((rng.nextDouble() * 2 - 1) - lp) * 0.3
                return lp * exp(-tt * 30) * 0.9 + sin(2 * Double.pi * f * tt) * exp(-tt * 25) * 0.25
            }
        }
    }

    private func renderDrumroll() -> AVAudioPCMBuffer? {
        var rng = CoreRNG(seed: 0xD2E1)
        return render(0.9) { t, _ in
            let hit = t * 28 - floor(t * 28)
            let env = exp(-hit * 9) * (0.3 + 0.7 * t / 0.9)
            return (rng.nextDouble() * 2 - 1) * env * 0.8
        }
    }

    // MARK: Private: playback

    /// False when the same effect started less than 30 ms ago.
    private func notTooSoon(_ key: String) -> Bool {
        let now = Date().timeIntervalSinceReferenceDate
        if let last = lastPlayed[key], now - last < 0.03 { return false }
        lastPlayed[key] = now
        return true
    }

    /// Hands the buffer to the rig (its own queue): the main thread never starts the engine or a player node.
    private func schedule(_ buffer: AVAudioPCMBuffer, volume: Float) {
        guard effectsAllowed else { return }
        rig.play(buffer, volume: volume, seconds: Double(buffer.frameLength) / sampleRate)
    }

    private func observe() {
        let nc = NotificationCenter.default
        // A route / format change stops the engine by itself; the rig starts it again with the next sound.
        observers.append(nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let ended = raw.flatMap { AVAudioSession.InterruptionType(rawValue: $0) } == .ended
            Task { @MainActor in
                if ended {
                    try? AVAudioSession.sharedInstance().setActive(true)
                    self?.syncRig(warm: true)
                    self?.updateMusic()
                }
            }
        })
        // Background: stop rendering at once. Foreground: wake the engine before the first tap needs it.
        observers.append(nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.inBackground = true
                self?.syncRig(warm: false)
            }
        })
        observers.append(nc.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.inBackground = false
                self?.syncRig(warm: true)
            }
        })
    }

    // MARK: Private: synthesis

    private func renderAll() {
        buffers[.click] = render(0.035) { t, _ in
            sin(2 * Double.pi * 1_400 * t) * exp(-t * 120) * 0.6
        }
        buffers[.tick] = render(0.025) { t, _ in
            sin(2 * Double.pi * 1_800 * t) * exp(-t * 160) * 0.25
        }
        buffers[.coin] = renderCoin()
        buffers[.win] = renderWin()
        buffers[.fail] = renderFail()
        buffers[.packOpen] = renderWhoosh(duration: 0.8, sparkle: true)
        buffers[.whoosh] = renderWhoosh(duration: 0.3, sparkle: false)
        buffers[.yum] = renderYum()
        buffers[.cardFlip] = renderFlip()
        buffers[.chomp] = renderChomp()
        buffers[.sparkle] = renderSparkle()
        buffers[.stamp] = renderStamp()
        buffers[.fanfare] = renderFanfare()
        buffers[.glutton] = renderArpeggioYum(notes: [523.25, 659.25, 783.99, 1_046.5], step: 0.06, length: 0.55)
        buffers[.feast] = renderArpeggioYum(notes: [523.25, 659.25, 783.99, 1_046.5, 1_318.5], step: 0.06, length: 1.0, sparkle: true)
        buffers[.thud] = render(0.18) { t, _ in
            let f: Double = 110 - 40 * t / 0.18
            return sin(2 * Double.pi * f * t) * exp(-t * 18) * 0.7
        }
        buffers[.wake] = render(0.3) { t, _ in
            let a: Double = self.bell(880, t, decay: 14)
            let b: Double = self.bell(1_318.5, t - 0.07, decay: 10)
            return (a + b) * 0.5
        }
        buffers[.charge] = renderCharge()
        buffers[.drumroll] = renderDrumroll()
        for (sfx, name) in SoundEngine.sampleNames {
            if let b = loadSample(name) { buffers[sfx] = b }
        }
        crunchBuffers = (0..<crunchVariants).map { variant -> [AVAudioPCMBuffer] in
            SoundEngine.pentatonic.compactMap { semis -> AVAudioPCMBuffer? in
                renderCrunch(noteHz: SoundEngine.crunchBaseHz * pow(2.0, Double(semis) / 12.0), variant: variant)
            }
        }
        starBuffers = [1_318.5, 1_567.98, 2_093.0].compactMap { (f: Double) -> AVAudioPCMBuffer? in
            render(0.75) { t, _ in
                let a: Double = self.bell(f, t, decay: 5) * 0.6
                let b: Double = self.bell(f * 1.5, t - 0.02, decay: 7) * 0.2
                let c: Double = self.bell(f * 2, t - 0.04, decay: 9) * 0.12
                return a + b + c
            }
        }
        coinTickBuffers = (0...12).compactMap { (k: Int) -> AVAudioPCMBuffer? in
            let f: Double = 1_567.98 * pow(2.0, Double(k) / 12.0)
            return render(0.16) { t, _ in
                let a: Double = self.bell(f, t, decay: 30) * 0.5
                let b: Double = self.bell(f * 1.5, t - 0.03, decay: 22) * 0.35
                return a + b
            }
        }
        // Bubble pop: a sine whose pitch drops fast from 1.6x to the note, 120 ms, plus a tiny click on the attack.
        comboPopBuffers = (0...8).compactMap { (k: Int) -> AVAudioPCMBuffer? in
            let f: Double = 880 * pow(2.0, Double(k) / 12.0)
            return render(0.12) { t, _ in
                // integral of f * (1 + 0.6 e^(-60 t))
                let phase: Double = 2 * Double.pi * f * (t + 0.01 * (1 - exp(-t * 60)))
                let body: Double = sin(phase) * exp(-t * 32) * min(1, t * 900)
                let click: Double = sin(2 * Double.pi * f * 3 * t) * exp(-t * 400) * 0.25
                return (body + click) * 0.55
            }
        }
        comboBuffers = [523.25, 659.25, 783.99, 1_046.5, 1_318.5].compactMap { (f: Double) -> AVAudioPCMBuffer? in
            render(0.22) { t, _ in
                let a: Double = t < 0.09 ? self.tri(f, t) * exp(-t * 18) : 0
                let t2: Double = t - 0.07
                let b: Double = t2 >= 0 ? self.tri(f * 1.25, t2) * exp(-t2 * 14) * min(1, t2 * 300) : 0
                return (a + b) * 0.5
            }
        }
    }

    /// Reads Resources/Audio/<name>.caf into a buffer in the players' format (mono 44.1 kHz float),
    /// converting when the file differs. Nil when the file is missing or unreadable.
    private func loadSample(_ name: String) -> AVAudioPCMBuffer? {
        guard let format,
              let url = Bundle.main.url(forResource: name, withExtension: "caf", subdirectory: "Audio")
                ?? Bundle.main.url(forResource: name, withExtension: "caf"),
              let file = try? AVAudioFile(forReading: url),
              file.length > 0 else { return nil }
        let src = file.processingFormat
        guard let raw = AVAudioPCMBuffer(pcmFormat: src, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: raw)) != nil, raw.frameLength > 0 else { return nil }
        if src.sampleRate == format.sampleRate, src.channelCount == format.channelCount,
           src.commonFormat == format.commonFormat, src.isInterleaved == format.isInterleaved {
            return raw
        }
        guard let converter = AVAudioConverter(from: src, to: format) else { return nil }
        let capacity = AVAudioFrameCount(Double(raw.frameLength) * format.sampleRate / src.sampleRate) + 1_024
        guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return nil }
        var fed = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if fed {
                status.pointee = .endOfStream
                return nil
            }
            fed = true
            status.pointee = .haveData
            return raw
        }
        return error == nil && out.frameLength > 0 ? out : nil
    }

    /// Generic renderer: `f(timeSeconds, sampleIndex)` -> sample. Normalized to 0.85 peak.
    private func render(_ duration: Double, _ f: (Double, Int) -> Double) -> AVAudioPCMBuffer? {
        guard let format else { return nil }
        let frames = AVAudioFrameCount(max(1, Int(duration * sampleRate)))
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frames
        var peak: Double = 0.0001
        var samples = [Double](repeating: 0, count: Int(frames))
        for i in 0..<Int(frames) {
            let v = f(Double(i) / sampleRate, i)
            samples[i] = v
            peak = max(peak, abs(v))
        }
        let gain = min(1.0, 0.85 / peak)
        // Short fade-in/out avoids clicks.
        let fade = min(64, Int(frames) / 4)
        for i in 0..<Int(frames) {
            var env = 1.0
            if fade > 0 {
                if i < fade { env = Double(i) / Double(fade) }
                if i > Int(frames) - fade { env = Double(Int(frames) - i) / Double(fade) }
            }
            channel[i] = Float(samples[i] * gain * env)
        }
        return buffer
    }

    /// Triangle wave, -1...1.
    private func tri(_ freq: Double, _ t: Double) -> Double {
        let x: Double = freq * t - floor(freq * t)
        return 4 * abs(x - 0.5) - 1
    }

    /// Crunchy bite + a plucked pentatonic note: filtered noise burst, two crackles, low body, triangle pluck.
    private func renderCrunch(noteHz: Double, variant: Int) -> AVAudioPCMBuffer? {
        var rng = CoreRNG(seed: 0xC0FFEE &+ UInt64(variant) &* 7_919)
        var lp = 0.0
        let brightness = noteHz / SoundEngine.crunchBaseHz
        let cutoff: Double = 1_600.0 * min(3, sqrt(brightness)) * (1 + 0.15 * Double(variant))
        let a: Double = 1 - exp(-2 * Double.pi * cutoff / sampleRate)
        let c1: Double = 0.016 + 0.004 * Double(variant)
        let bodyHz: Double = 150 + 12 * Double(variant)
        return render(0.12) { t, _ in
            let noise: Double = rng.nextDouble() * 2 - 1
            lp += a * (noise - lp)
            let crackle1: Double = t > c1 && t < c1 + 0.006 ? noise * 0.8 : 0
            let crackle2: Double = t > 0.042 && t < 0.047 ? noise * 0.6 : 0
            let body: Double = sin(2 * Double.pi * bodyHz * t) * exp(-t * 55) * 0.4
            let burst: Double = lp * exp(-t * 38)
            let tone: Double = self.tri(noteHz, t) * 0.7 + sin(2 * Double.pi * noteHz * 2 * t) * 0.25
            let pluck: Double = tone * exp(-t * 26) * min(1, t * 600) * 0.55
            let crackles: Double = (crackle1 + crackle2) * exp(-t * 20)
            return burst + body + pluck + crackles
        }
    }

    private func bell(_ freq: Double, _ t: Double, decay: Double) -> Double {
        guard t >= 0 else { return 0 }
        let w: Double = 2 * Double.pi * freq * t
        let h1: Double = sin(w)
        let h2: Double = 0.35 * sin(w * 2)
        let h3: Double = 0.12 * sin(w * 3.01)
        let attack: Double = min(1, t * 400)
        return (h1 + h2 + h3) * exp(-t * decay) * attack
    }

    /// Rising C-E-G-C arpeggio with a final chord.
    private func renderWin() -> AVAudioPCMBuffer? {
        let notes: [(Double, Double)] = [(523.25, 0.0), (659.25, 0.11), (783.99, 0.22), (1_046.5, 0.33)]
        return render(1.1) { t, _ in
            var v = 0.0
            for (f, start) in notes { v += bell(f, t - start, decay: 4.5) * 0.5 }
            let c1: Double = bell(523.25, t - 0.5, decay: 3)
            let c2: Double = bell(659.25, t - 0.5, decay: 3)
            let c3: Double = bell(783.99, t - 0.5, decay: 3)
            v += (c1 + c2 + c3) * 0.22
            return v
        }
    }

    /// Two descending soft tones with a slight wobble.
    private func renderFail() -> AVAudioPCMBuffer? {
        render(0.75) { t, _ in
            let wobble = 1 + 0.01 * sin(2 * Double.pi * 6 * t)
            let first = t < 0.32 ? sin(2 * Double.pi * 392 * wobble * t) * exp(-t * 4) : 0
            let t2 = t - 0.3
            let second = t2 >= 0 ? sin(2 * Double.pi * 311 * wobble * t2) * exp(-t2 * 3.5) * min(1, t2 * 200) : 0
            return (first + second) * 0.6
        }
    }

    /// Noise whoosh with a rising filter, optionally followed by a sparkle (pack opening).
    private func renderWhoosh(duration d: Double, sparkle: Bool) -> AVAudioPCMBuffer? {
        var rng = CoreRNG(seed: 0xBEEF)
        var lp = 0.0
        return render(d) { t, _ in
            let cutoff: Double = 250 + 3_800 * (t / d)
            let a: Double = 1 - exp(-2 * Double.pi * cutoff / sampleRate)
            let noise: Double = rng.nextDouble() * 2 - 1
            lp += a * (noise - lp)
            let swell: Double = pow(sin(Double.pi * min(1, t / (d * 0.75))), 2)
            var s = 0.0
            if sparkle {
                let sparkleT: Double = t - d * 0.69
                if sparkleT >= 0 { s = (bell(1_568, sparkleT, decay: 9) + bell(2_093, sparkleT - 0.05, decay: 9)) * 0.25 }
            }
            return lp * swell * 1.4 + s
        }
    }

    /// Pack charge: filtered noise and a low tone swelling over 0.9 s.
    private func renderCharge() -> AVAudioPCMBuffer? {
        var rng = CoreRNG(seed: 0xCAFE)
        var lp = 0.0
        let d = 0.9
        var phase = 0.0
        return render(d) { t, _ in
            let k: Double = t / d
            let cutoff: Double = 200 + 2_400 * k * k
            let a: Double = 1 - exp(-2 * Double.pi * cutoff / sampleRate)
            let noise: Double = rng.nextDouble() * 2 - 1
            lp += a * (noise - lp)
            phase += 2 * Double.pi * (90 + 260 * k * k) / sampleRate
            return (lp * 1.2 + sin(phase) * 0.35) * k * k
        }
    }

    private func renderCoin() -> AVAudioPCMBuffer? {
        render(0.35) { t, _ in
            t < 0.07 ? bell(988, t, decay: 20) * 0.6 : bell(1_319, t - 0.07, decay: 9) * 0.7
        }
    }

    /// "Nom": pitch sweeps down with two amplitude bumps.
    private func renderYum() -> AVAudioPCMBuffer? {
        var phase = 0.0
        return render(0.26) { t, _ in
            let f = 320 - 160 * (t / 0.26)
            phase += 2 * Double.pi * f / sampleRate
            let bumps = abs(sin(Double.pi * t / 0.13))
            return (sin(phase) + 0.3 * sin(phase * 2)) * bumps * 0.7
        }
    }

    /// "Nom" followed by a quick rising arpeggio (Glutton / Feast).
    private func renderArpeggioYum(notes: [Double], step: Double, length: Double, sparkle: Bool = false) -> AVAudioPCMBuffer? {
        var phase = 0.0
        return render(length) { t, _ in
            var v = 0.0
            if t < 0.26 {
                let f: Double = 320 - 160 * (t / 0.26)
                phase += 2 * Double.pi * f / sampleRate
                let bumps: Double = abs(sin(Double.pi * t / 0.13))
                v += (sin(phase) + 0.3 * sin(phase * 2)) * bumps * 0.5
            }
            for (i, f) in notes.enumerated() {
                let tn: Double = t - 0.12 - Double(i) * step
                if tn >= 0 { v += self.tri(f, tn) * exp(-tn * 9) * min(1, tn * 400) * 0.3 }
            }
            if sparkle {
                for (i, f) in [2_093.0, 2_637.0, 3_136.0].enumerated() {
                    v += self.bell(f, t - 0.45 - Double(i) * 0.035, decay: 10) * 0.12
                }
            }
            return v
        }
    }

    private func renderFlip() -> AVAudioPCMBuffer? {
        var rng = CoreRNG(seed: 0xF11F)
        var lp = 0.0
        let a = 1 - exp(-2 * Double.pi * 2_500 / sampleRate)
        return render(0.12) { t, _ in
            let noise = rng.nextDouble() * 2 - 1
            lp += a * (noise - lp)
            return lp * sin(Double.pi * t / 0.12) * 0.9
        }
    }

    /// Two jaw clicks (bright noise, 12 ms) and a low knock.
    private func renderChomp() -> AVAudioPCMBuffer? {
        var rng = CoreRNG(seed: 0xC40)
        var hp = 0.0
        var prev = 0.0
        return render(0.09) { t, _ in
            let noise: Double = rng.nextDouble() * 2 - 1
            hp = 0.85 * (hp + noise - prev)
            prev = noise
            let click1: Double = t < 0.012 ? hp * (1 - t / 0.012) : 0
            let t2: Double = t - 0.035
            let click2: Double = t2 >= 0 && t2 < 0.012 ? hp * (1 - t2 / 0.012) * 0.8 : 0
            let knock: Double = sin(2 * Double.pi * 120 * t) * exp(-t * 45) * 0.6
            return click1 + click2 + knock
        }
    }

    private func renderSparkle() -> AVAudioPCMBuffer? {
        render(0.42) { t, _ in
            let a: Double = bell(2_093, t, decay: 11) * 0.4
            let b: Double = bell(2_637, t - 0.035, decay: 11) * 0.35
            let c: Double = bell(3_136, t - 0.07, decay: 11) * 0.3
            return a + b + c
        }
    }

    /// Low thump, paper slap, short rattle.
    private func renderStamp() -> AVAudioPCMBuffer? {
        var rng = CoreRNG(seed: 0x57A)
        var lp = 0.0
        let a = 1 - exp(-2 * Double.pi * 1_100 / sampleRate)
        return render(0.45) { t, _ in
            let noise: Double = rng.nextDouble() * 2 - 1
            lp += a * (noise - lp)
            let f: Double = 70 - 25 * t
            let thump: Double = sin(2 * Double.pi * f * t) * exp(-t * 9) * 0.9
            let slap: Double = lp * exp(-t * 60) * 1.4
            let rattle: Double = t > 0.05 && t < 0.12 ? noise * 0.15 * exp(-(t - 0.05) * 40) : 0
            return thump + slap + rattle
        }
    }

    /// Brass-like C-E-G-C (band-limited saw), a chord and a sparkle.
    private func renderFanfare() -> AVAudioPCMBuffer? {
        let notes: [Double] = [523.25, 659.25, 783.99, 1_046.5]
        func brass(_ f: Double, _ t: Double) -> Double {
            guard t >= 0 else { return 0 }
            var v = 0.0
            for h in 1...6 { v += sin(2 * Double.pi * f * Double(h) * t) / Double(h) }
            return v * min(1, t * 60)
        }
        return render(1.4) { t, _ in
            var v = 0.0
            for (i, f) in notes.enumerated() {
                let tn: Double = t - Double(i) * 0.1
                if tn >= 0 && tn < 0.28 { v += brass(f, tn) * exp(-tn * 6) * 0.22 }
            }
            let tc: Double = t - 0.45
            if tc >= 0 { for f in notes { v += brass(f, tc) * exp(-tc * 2.6) * 0.1 } }
            for (i, f) in [2_093.0, 2_637.0, 3_136.0].enumerated() {
                v += bell(f, t - 0.5 - Double(i) * 0.04, decay: 8) * 0.12
            }
            return v
        }
    }

    // MARK: Perf probe (App/PerfProbe.swift)

    /// `-nosound`: stops the engine outright, so a run without it can be compared with a normal one.
    func probeStopEngine() {
        musicPlayer?.stop()
        rig.probeStop()
    }

    var probeEngineRunning: Bool { rig.probeRunning }
}

// MARK: - v2 types (docs/10 4.4)

/// Timbre of a skin's `sfx` slot (same pentatonic notes, another instrument).
enum SkinTimbre: String, CaseIterable {
    case harp, clock, glassHarmonica = "glass_harmonica", crackle, musicBox = "music_box", lute,
         snare, harpsichord, celesta, organ, gong, sistrum, pizzicato, sleigh, trumpet, flute
    /// Own timbres of the porcelain caterpillar, the astronomer and the royal empress (were aliases).
    case porcelainBell = "porcelain_bell", spacePad = "space_pad", harpsichordHigh = "harpsichord_high"
    /// docs/09 1.5 launch sound packs: wood, bell, 8-bit, paper (glass and drum are aliases below).
    case wood, bell, chip, paper

    /// skins.json `slots.sfx` preset -> timbre.
    init?(sfxPreset: String) {
        if let t = SkinTimbre(rawValue: sfxPreset) { self = t; return }
        switch sfxPreset {
        case "glass": self = .glassHarmonica
        case "drum": self = .snare
        case "8bit": self = .chip
        default: return nil
        }
    }
}

enum MusicTheme: Equatable {
    case normal
    /// Boss and hard levels: -10% tempo (a "music_hard" track is used when bundled).
    case hard
    /// Golden Hall: celesta ("music_golden" when bundled).
    case goldenHall
    /// Event screen: "music_event_<theme>" (winter, dig, board, valentine, merge, spring).
    case event(String)

    var resourceName: String {
        switch self {
        case .normal: return "music_main"
        case .hard: return "music_hard"
        case .goldenHall: return "music_golden"
        case .event(let theme): return "music_event_" + theme
        }
    }
}

/// Event sound effects (SoundEngine.play(event:)); file Resources/Audio/sfx_<rawValue>.caf.
enum EventSfx: String, CaseIterable {
    case digCrumble = "dig_crumble"    // brush / dust over a storage tile
    case digReveal = "dig_reveal"      // exhibit uncovered (chime)
    case diceRoll = "dice_roll"
    case diceLand = "dice_land"
    case boardHop = "board_hop"        // token steps one tile
    case mergePop = "merge_pop"        // two items merge
    case winterBells = "winter_bells"  // winter event reward / open

    /// Synthesized stand-in when no sample is bundled.
    var fallback: SoundEngine.Sfx {
        switch self {
        case .digCrumble: return .whoosh
        case .digReveal: return .sparkle
        case .diceRoll: return .drumroll
        case .diceLand: return .thud
        case .boardHop: return .tick
        case .mergePop: return .yum
        case .winterBells: return .sparkle
        }
    }
}
