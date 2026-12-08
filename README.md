# Жуки-реставраторы / Bug Restorers

Casual iOS puzzle (Swift 5.9 / SwiftUI, iOS 16+): cute bugs eat grime off famous paintings, each species eats its own pattern. 500 levels, museum meta, cards/albums, Firebase, AdMob, StoreKit 2.

| Folder | What |
|---|---|
| `BugRestorers/` | Xcode sources, resources, tests (see `BugRestorers/README.md` for setup) |
| `docs/` | Requirements & guides (`00-README.md` is the index; `12-gemini-art-prompts.md` = art prompts) |
| `art/raw/` | Accepted Gemini originals (magenta background) |
| `art/sprites/`, `art/ui/`, `art/tiles/`, `art/halls/` | Cut, game-ready assets |
| `tools/` | Level generator, simulators, `key_magenta.py`, `cut_grid.py`, `make_walk_gif.py` |
| `l10n/`, `logo/`, `reports/`, `web-playtest/` | Localization sources, logo, QA/sim reports, browser playtest |

`GoogleService-Info.plist` is not committed — add your own from Firebase.
