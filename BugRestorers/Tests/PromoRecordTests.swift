//
//  PromoRecordTests.swift
//  CI mode `promo`: plays real campaign levels with the hint solver in a full-screen window on the simulator
//  while the workflow records the screen (`simctl io recordVideo`). Nothing here ships in the app.
//  Skipped unless PROMO_DIR is set (TEST_RUNNER_PROMO_DIR). PROMO_PAINTINGS = comma-separated painting ids
//  (default starry_night,great_wave,the_scream); each painting's 4 levels are played in order, then the
//  painting-complete screen is shown. Every event is logged to $PROMO_DIR/events.jsonl with wall-clock time
//  so the editor (tools/promo/edit.py) can cut the recording and lay the game's sounds on the moves.
//

import XCTest
import SwiftUI
@testable import BugRestorers

@MainActor
final class PromoRecordTests: XCTestCase {

    private var log: FileHandle?
    private var window: UIWindow?
    /// Sync marker for the editor: a small square in the top band (masked in every edit). Magenta when a level
    /// appears, then cyan / yellow alternating on every tap, so video and event log line up exactly.
    private var marker: UIWindow?
    private var tapFlip = false

    private func mark(_ c: UIColor) {
        if marker == nil, let scene = window?.windowScene {
            let w = UIWindow(windowScene: scene)
            w.frame = CGRect(x: 8, y: 60, width: 40, height: 40)
            w.windowLevel = .alert + 20
            w.isUserInteractionEnabled = false
            w.rootViewController = UIViewController()
            w.isHidden = false
            marker = w
        }
        marker?.rootViewController?.view.backgroundColor = c
    }

    private func emit(_ fields: [String: Any]) {
        var f = fields
        f["t"] = Date().timeIntervalSince1970
        guard let data = try? JSONSerialization.data(withJSONObject: f), let log else { return }
        log.write(data)
        log.write("\n".data(using: .utf8)!)
    }

    private func wait(_ s: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000))
    }

    private func show<V: View>(_ view: V) {
        if window == nil {
            let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
            let w = scene.map { UIWindow(windowScene: $0) } ?? UIWindow(frame: UIScreen.main.bounds)
            w.windowLevel = .alert + 10
            window = w
        }
        // Ambient decor off so the CI simulator (no GPU) spends every frame on the board.
        let host = UIHostingController(rootView: AnyView(view.ignoresSafeArea(.keyboard).environment(\.decorPaused, true)))
        window?.rootViewController = host
        window?.makeKeyAndVisible()
        // Hide the app's own windows underneath: they keep animating the home screen otherwise.
        for w in window?.windowScene?.windows ?? [] where w !== window && w !== marker { w.isHidden = true }
    }

    func testRecordPromo() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["PROMO_DIR"], !dir.isEmpty else { throw XCTSkip("PROMO_DIR not set") }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let path = (dir as NSString).appendingPathComponent("events.jsonl")
        FileManager.default.createFile(atPath: path, contents: nil)
        log = FileHandle(forWritingAtPath: path)

        let wanted = (env["PROMO_PAINTINGS"].flatMap { $0.isEmpty ? nil : $0 } ?? "starry_night,great_wave,the_scream")
            .split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }
        let ids = PaintingStore.shared.paintings.map(\.id)

        // Slow animation clock: the GPU-less simulator drops frames at real speed (editor speeds it back up).
        let scale = Double(env["PROMO_SCALE"] ?? "") ?? 3
        PromoClock.scale = scale
        defer { PromoClock.scale = 1 }
        // Clean state: tutorial done, every level open (sounds are re-laid in the edit: the recording has no audio).
        SaveStore.shared.update { s in
            s.tutorialDone = true
            s.maxLevel = max(s.maxLevel, 200)
        }

        // Dark start frame while the recorder spins up.
        show(Color.black)
        await wait(3)
        emit(["ev": "start", "scale": scale])

        for pid in wanted {
            // Campaign levels of this painting, in order (painting k holds levels 4k+1...4k+4).
            var levels: [Int] = []
            for n in 1...500 where levels.count < 4 {
                if LevelStore.shared.level(n, paintingIds: ids).paintingId == pid { levels.append(n) }
            }
            guard !levels.isEmpty else { emit(["ev": "missing", "painting": pid]); continue }

            for n in levels {
                SaveStore.shared.update { s in
                    s.lives = 5
                    s.maxLevel = max(s.maxLevel, n)
                }
                guard let launch = GameLauncher.launch(.campaign(n)) else {
                    emit(["ev": "launch_failed", "level": n]); continue
                }
                let c = GameController(launch: launch)
                show(GameScreen(controller: c, session: c.session, bridge: c.bridge))
                mark(.magenta)
                emit(["ev": "level_start", "level": n, "painting": pid,
                      "w": launch.level.width, "h": launch.level.height])
                await wait(1.6)

                var moves = 0
                while c.session.phase == .playing, moves < 40 {
                    guard let h = c.session.hint() else { break }
                    c.select(h.species)
                    emit(["ev": "select", "level": n, "species": "\(h.species)"])
                    await wait(0.45 * scale)
                    c.tap(h.pos)
                    tapFlip.toggle(); mark(tapFlip ? .cyan : .yellow)
                    moves += 1
                    if let a = c.anim {
                        let eats = a.cells.indices.map { a.eatTime($0) }
                        emit(["ev": "move", "level": n, "species": "\(h.species)", "cells": a.cells.count,
                              "eat": eats, "eat_done": a.eatDone, "final": a.isFinal])
                    } else {
                        emit(["ev": "move", "level": n, "species": "\(h.species)", "cells": 0])
                    }
                    // Let the bug finish (no ghost overlap: cleaner for the video).
                    var guardTicks = 0
                    while c.session.phase == .animating || c.anim != nil, guardTicks < Int(80 * scale) {
                        await wait(0.1); guardTicks += 1
                    }
                    await wait(0.2)
                }
                if case .won(let stars) = c.session.phase {
                    emit(["ev": "won", "level": n, "stars": stars, "moves": moves])
                } else {
                    emit(["ev": "not_won", "level": n, "phase": "\(c.session.phase)", "moves": moves])
                }
                // Win screen with the restored fragment.
                await wait(4.0 * scale)
            }

            show(PaintingCompleteView(paintingId: pid, onClose: {}))
            emit(["ev": "painting_complete", "painting": pid])
            await wait(7.0)
        }

        emit(["ev": "end"])
        show(Color.black)
        await wait(1.0)
        try? log?.close()
    }
}
