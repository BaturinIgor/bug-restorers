New or changed strings go here, one file per workstream: `{ "key": { "en": "…", "ru": "…", … 20 languages } }`.
Apply with `python3 tools/l10n_apply.py` (it writes them into `BugRestorers/Resources/Localizable.xcstrings`).
After a merge conflict in the catalog, take either side and run the tool again.
