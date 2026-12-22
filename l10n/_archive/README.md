Archive (round 14). These per-language JSON files and `_source.json` were the first translation hand-off;
nothing reads them (checked: no script, workflow or Swift file opens `l10n/<lang>.json`).
The only source of app strings is `BugRestorers/Resources/Localizable.xcstrings`; new or changed strings go
through `l10n/pending/<stream>.json` and `python3 tools/l10n_apply.py`. Do not edit the files here.
