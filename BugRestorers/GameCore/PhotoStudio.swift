//
//  PhotoStudio.swift
//  GameCore
//
//  docs/09 1.3: saved photo paintings (<= 30), weekly allowance (1 free per ISO week, VIP 3), extra photos for
//  90 gems or photo credits (photo_pack), challenge links (Game/Photo.swift codec) and the "accept challenges"
//  setting. Pixelizing and the level generation are in Game/Photo.swift.
//

import Foundation
import Combine

@MainActor
final class PhotoStudio: ObservableObject {
    static let shared = PhotoStudio()
    static let maxPhotos = 30

    private let store: SaveStore
    private let rc: RemoteConfigService
    private let economyRef: Economy?
    private var economy: Economy { economyRef ?? Economy.shared }
    private var cancellables = Set<AnyCancellable>()
    var nowOverride: Date? = nil
    private var now: Date { nowOverride ?? Date() }

    init(store: SaveStore? = nil, rc: RemoteConfigService? = nil, economy: Economy? = nil) {
        self.store = store ?? SaveStore.shared
        self.rc = rc ?? RemoteConfigService.shared
        self.economyRef = economy
        self.store.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }

    var isRevealed: Bool { FeatureGate.shared.isRevealed(.photo) }

    private var weekKey: String { DayKey.weekKey(for: now) }

    var weeklyAllowance: Int { max(0, economy.isVIP ? rc.int(.vipPhotoPerWeek) : rc.int(.photoFreePerWeek)) }

    var freeLeftThisWeek: Int {
        let p = store.state.photos
        let used = p.weekKey == weekKey ? p.usedThisWeek : 0
        return max(0, weeklyAllowance - used)
    }

    var extraPriceGems: Int { max(1, rc.int(.photoExtraGems)) }
    var credits: Int { store.state.photos.credits }

    var photos: [SavedPhoto] { store.state.photos.photos.filter { !$0.hidden } }

    /// Saves a new photo painting. `source`: free / vip (weekly allowance), gems (90), pack (credit), challenge.
    /// Nil when the allowance / credits / gems do not cover it.
    func create(_ photo: PhotoPainting, source: String) -> SavedPhoto? {
        switch source {
        case "free", "vip":
            guard freeLeftThisWeek > 0 else { return nil }
            let wk = weekKey
            store.update { s in
                if s.photos.weekKey != wk { s.photos.weekKey = wk; s.photos.usedThisWeek = 0 }
                s.photos.usedThisWeek += 1
            }
        case "pack":
            guard credits > 0 else { return nil }
            store.update { $0.photos.credits -= 1 }
        case "gems":
            guard economy.spend(.gems, extraPriceGems, item: "photo") else { return nil }
        case "challenge":
            break
        default:
            return nil
        }
        let saved = SavedPhoto(id: UUID().uuidString, createdAt: now, difficulty: photo.difficulty.rawValue,
                               palette: photo.paletteHex, pixels: photo.pixels, seed: photo.seed, source: source)
        append(saved)
        if source != "challenge" {
            Analytics.log(.photoCreated(difficulty: photo.difficulty.analyticsName, source: source))
        }
        return saved
    }

    private func append(_ p: SavedPhoto) {
        store.update { s in
            s.photos.photos.append(p)
            if s.photos.photos.count > PhotoStudio.maxPhotos {
                s.photos.photos.removeFirst(s.photos.photos.count - PhotoStudio.maxPhotos)
            }
        }
    }

    func painting(of p: SavedPhoto) -> PhotoPainting {
        let diff = PhotoDifficulty(rawValue: p.difficulty) ?? .easy
        return PhotoPainting(width: diff.size, height: diff.size, palette: p.palette.map { RGB(hex: $0) }, pixels: p.pixels,
                             difficulty: diff, seed: p.seed)
    }

    func levels(for photo: SavedPhoto) -> [LevelDef] {
        PhotoPixelizer.levels(for: painting(of: photo), paintingId: "photo_\(photo.id)")
    }

    /// Number of fragment levels of a saved photo (9 now, 4 for old 2x2 saves).
    func fragmentCount(_ p: SavedPhoto) -> Int { painting(of: p).fragmentCount }

    /// Records a finished fragment. Returns true when all fragments are done (photo_completed / challenge_completed).
    @discardableResult
    func recordFragment(photoId: String, fragment: Int, moves: Int) -> Bool {
        guard let i = store.state.photos.photos.firstIndex(where: { $0.id == photoId }) else { return false }
        let n = fragmentCount(store.state.photos.photos[i])
        guard (0..<n).contains(fragment) else { return false }
        var completedNow = false
        let isNew = !store.state.photos.photos[i].fragmentsDone.contains(fragment)
        store.update { s in
            var p = s.photos.photos[i]
            let was = Set(p.fragmentsDone).count >= n
            if !p.fragmentsDone.contains(fragment) { p.fragmentsDone.append(fragment) }
            if p.moves.count < n { p.moves += Array(repeating: 0, count: n - p.moves.count) }
            p.moves[fragment] = p.moves[fragment] == 0 ? moves : min(p.moves[fragment], moves)
            completedNow = !was && Set(p.fragmentsDone).count >= n
            s.photos.photos[i] = p
        }
        let saved = store.state.photos.photos[i]
        Analytics.log(.photoFragment(difficulty: (PhotoDifficulty(rawValue: saved.difficulty) ?? .easy).analyticsName,
                                     source: saved.source, fragment: fragment + 1, fragments: n,
                                     done: Set(saved.fragmentsDone).count, moves: moves, isNew: isNew,
                                     challenge: saved.fromChallenge))
        guard completedNow else { return false }
        let p = store.state.photos.photos[i]
        let diff = (PhotoDifficulty(rawValue: p.difficulty) ?? .easy).analyticsName
        if p.fromChallenge {
            let mine = p.moves.reduce(0, +)
            let theirs = (p.senderMoves ?? []).reduce(0, +)
            Analytics.log(.challengeCompleted(beatSender: theirs > 0 && mine < theirs))
        } else {
            Analytics.log(.photoCompleted(difficulty: diff, source: p.source))
        }
        return true
    }

    /// Link for a friend (needs a finished photo for the sender's moves; 0 moves otherwise).
    /// Building the link logs nothing: the UI calls `logPhotoShared` when the share sheet reports a completed share.
    func challengeURL(photoId: String, senderName: String) -> URL? {
        guard let p = store.state.photos.photos.first(where: { $0.id == photoId }) else { return nil }
        let challenge = PhotoChallenge(photo: painting(of: p), senderName: senderName, senderMoves: p.moves)
        return challenge.url(base: rc.string(.photoLinkBase))
    }

    /// photo_shared: call from the share sheet's completion when the user actually shared (not on cancel).
    func logPhotoShared(photoId: String) {
        guard let p = store.state.photos.photos.first(where: { $0.id == photoId }) else { return }
        Analytics.log(.photoShared(difficulty: (PhotoDifficulty(rawValue: p.difficulty) ?? .easy).analyticsName, source: p.source))
    }

    /// Opens a challenge link: saves it as a free photo. Nil if challenges are off or the link is invalid.
    func openChallenge(url: URL) -> PhotoChallenge? {
        guard acceptChallenges, let c = PhotoChallenge.from(url: url) else { return nil }
        let installedBefore = store.state.levelsCompletedTotal > 0
        let photo = c.painting
        var saved = SavedPhoto(id: UUID().uuidString, createdAt: now, difficulty: photo.difficulty.rawValue,
                               palette: photo.paletteHex, pixels: photo.pixels, seed: photo.seed, source: "challenge")
        saved.fromChallenge = true
        saved.senderName = c.senderName
        saved.senderMoves = c.senderMoves
        append(saved)
        Analytics.log(.challengeOpened(installedBefore: installedBefore))
        return c
    }

    var acceptChallenges: Bool {
        get { store.state.photos.acceptChallenges }
        set { store.update { $0.photos.acceptChallenges = newValue } }
    }

    /// "Фото остаётся на телефоне..." note before the first photo.
    var needsConsentNote: Bool { !store.state.photos.shownConsentNote }
    func markConsentNoteShown() { store.update { $0.photos.shownConsentNote = true } }

    func hide(photoId: String) {
        store.update { s in
            if let i = s.photos.photos.firstIndex(where: { $0.id == photoId }) { s.photos.photos[i].hidden = true }
        }
    }
}
