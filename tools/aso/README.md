# ASO research (all of Igor's App Store apps)

Workflow `.github/workflows/aso.yml` runs `tools/aso/$(cat RUN).py` in `SHARDS` parallel jobs on every push to this
branch that touches `tools/aso/`, and saves output to branch `aso-data` (previous data is checked out into `aso_in/`).

- `collect.py`: per country (176) search hints (popularity-ordered autocomplete), top-25 search results, top-100 charts in 8 genres, own apps' ratings.
- `softness.py`: per-country rating count + age of every charted app (how hard a top-100 is).
- `asc_meta.py`: read-only dump of current store texts of every app on the ASC account.
- Local analysis (run after `git --work-tree=aso_in checkout origin/aso-data -- .`): `build.py` (keywords per app x locale), `comp.py`, `analyze_soft.py`, `summary.py`.
- `seeds.json`: seed terms per concept in 24 languages; `storefronts.py`: storefront ids; `idx.py`: which locales Apple indexes per country + market weights.
