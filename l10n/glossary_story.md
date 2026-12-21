# Story glossary for translators (round 14, chapters by halls)

Source: `l10n/pending/story.json` (keys `story.chapter`, `story.ch.<hall>.<beat>.<n>`, `story.bark.<villain>.<enter|fail>.<n>`).
English and Russian are written by the author and are equal sources: translate from the one you know
better and check the other when a line is unclear. Add your language to the same file, next to `en` and `ru`,
then run `python3 tools/l10n_apply.py`.

## What the player sees

A museum is being cleaned by restorer bugs. Four charming pests have moved in, one per hall. Every hall is a
chapter with five short dialogs (beats):

| Beat | When | Who speaks (line 1, line 2) |
|---|---|---|
| `enter` | first level of the hall, with a "Chapter N" card | villain, then curator |
| `mid` | half way through the hall | villain teases one painting, curator answers with a true fact |
| `boss` | before the hall's last boss level | villain, then curator |
| `defeat` | right after that boss is won | villain gives up, then curator |
| `open` | the hall's repairs are finished | curator, then the villain grumbles and leaves |

The Golden Hall `open` beat has five lines (curator, king, curator, king, curator): it is the finale.
`story.bark.*` are one-liners of the villain sitting on the board frame of a boss level (`enter`) and on the
"out of bugs" screen (`fail`). `story.chapter` is the card label: "Chapter %ld".

## Hard rules

1. Length: a chapter line is at most **90 characters** (it must fit the dialog box on iPhone SE in three
   lines); a bark is at most **45 characters**. Shorter is better. If a line does not fit, simplify it,
   never abbreviate.
2. Audience 9+. Warm and funny. The villains are pests, not monsters: nobody threatens, nobody is hurt,
   nobody dies. They are washed, dried, oiled, vacuumed and aired out, and they complain about it.
3. The curator speaks to the player informally (Russian "ты", German "du", French "tu", Spanish "tú").
   Villains also speak informally to the player.
4. No puns that only work in one language. If a joke leans on a word (see example 5), keep the meaning and
   find your own short twist, or translate it plainly.
5. Facts in the `mid` and `boss` lines are real (dates, numbers, names). Do not change numbers and do not
   add facts.
6. Painting titles must be the same as in the game's catalog: key `painting.<id>.title` of your language in
   `Localizable.xcstrings`. Use your language's usual quotation marks for titles (ru «…», de „…“, fr « … »,
   ja 『…』); English uses no quotation marks.
7. Placeholders: only `story.chapter` has one (`%ld`); keep it.
8. Do not use an ellipsis as a sign of cut text. A pause inside a line ("Oh... you again") is fine, as three
   dots.

## Names

Character names are already in the catalog for all 20 languages (`story.name.*`). Use exactly those; do not
invent new ones.

| Key | English | Russian | How to treat it |
|---|---|---|---|
| `story.name.curator` | Curator Beetle | Куратор Жук | Translated ("Kurator Käfer"). A kind old beetle, the head of the museum. |
| `story.name.villain_mold` | Sir Mold | Сэр Плесень | Keep the title "Sir" (or your local noble title, as the catalog does: ja カビ男爵), translate "Mold". |
| `story.name.villain_rust` | Rusty | Ржавчина | A nickname made from the word "rust" (de "Rosti"). Use the catalog name. |
| `story.name.villain_soot` | Soot | Копоть | Translated, or a nickname from "soot" (de "Rußi"). Use the catalog name. |
| `story.name.villain_dust_king` | The Dust King | Пыльный Король | Translated. In dialogs the curator often says just "the King". |
| (the player) | restorer | реставратор | Lower case, translated. |
| (the helpers) | bugs | жуки | The player's team. "Bugs, to work!" is the curator's usual call. |
| (the four together) | the gang | банда | "the Dust King's gang". |

Gender: Sir Mold and the Dust King are "he". Rusty and Soot are written so that their gender never shows in
Russian (no past-tense verbs about themselves in the masculine or feminine). If your language forces a
choice, use the gender of the catalog name in your language and stay consistent everywhere.

## Halls

Hall names come from the catalog (`museum.room.<id>`, `golden.title`). Inside a line the name may be
declined or shortened in a natural way ("the Russian hall", "the poster hall"), but the "… is open!" lines
should use the catalog name.

| Chapter | Hall id | English | Russian | Villain |
|---|---|---|---|---|
| 1 | `lobby` | Lobby | Вестибюль | The Dust King |
| 2 | `renaissance` | Renaissance | Возрождение | Sir Mold |
| 3 | `post_impressionism` | Post-Impressionism | Постимпрессионизм | Rusty |
| 4 | `dutch_golden_age` | Dutch Golden Age | Золотой век Нидерландов | Soot |
| 5 | `ukiyo_e` | Japan (ukiyo-e) | Япония (укиё-э) | Sir Mold |
| 6 | `modern` | Modern | Модерн | Rusty |
| 7 | `impressionism` | Impressionism | Импрессионизм | Soot |
| 8 | `romanticism` | Romanticism | Романтизм | Rusty |
| 9 | `baroque` | Baroque | Барокко | Sir Mold |
| 10 | `russian_classics` | Russian Classics | Русская классика | Soot |
| 11 | `islamic_art` | Islamic Art | Искусство исламского мира | The Dust King |
| 12 | `chinese_painting` | Chinese Painting | Китайская живопись | Sir Mold |
| 13 | `art_nouveau` | Art Nouveau | Ар-нуво | Soot |
| 14 | `sculpture_garden` | Sculpture Garden | Сад скульптур | Rusty |
| 15 | `masterpieces` | Masterpieces | Шедевры | The Dust King |
| 16 | `winter_garden` | Winter Garden | Зимний сад | Soot |
| 17 | `clock_room` | Clock Room | Зал часов | Rusty |
| 18 | `greenhouse` | Greenhouse | Оранжерея | Sir Mold |
| 19 | `golden_hall` | Golden Hall | Золотой зал | The Dust King |

## Voices

**Curator Beetle.** Warm, lively, a little old-fashioned, always on the player's side. Short cheerful calls
("Bugs, to work!"), and in the `mid` beat one true fact about the painting, told simply, as to a child of
nine. Never scolds the player, never is afraid of the villains: treats them like naughty guests. Calls
Sir Mold "sir" with gentle irony.

**Sir Mold** (green blob in a crown and a red cape). A pompous aristocrat. Loves damp, old walls, velvet;
calls his mess "exquisite" and "refined". Long polite words, offended dignity: "What rudeness!",
"Unheard of!", "How humiliating!". Sometimes speaks of himself in the third person. Never rude, never
slangy. His weakness: dry cloths, fresh air, draughts.

**Rusty** (a rusty beetle). A grumpy old mechanic. Short, dry sentences; talks about nails, hinges, gears,
pipes, valves. Hates everything new and shiny. Verbal tic: the sound of a creaking hinge, **"Creak"** /
**«Скрип»**, as a separate word or doubled ("Creak-creak"). Translate it with your language's sound for a
creaking door. His weakness: oil, fresh paint, polish.

**Soot** (a black soot cloud in a red cape). A snide little chimney sweep. Teasing, quick, cheeky; loves the
dark, stoves, candles, gas lamps. Verbal tic: a small smoky cough, **"Cough-cough!"** / **«Кхе-кхе!»**.
Translate it with your language's sound for a light cough (not a sick one). Weakness: soap, light, clean
glass.

**The Dust King** (a grey dust bunny in a crown and a cobweb cape). A tired monarch. He is not angry, he is
weary: sighs ("Oh...", «Ох...»), wants silence and a nap, finds cleaning "tiresome". Royal manner: sometimes
"the King retires to his chambers". Verbal tic: he sneezes from his own dust, **"Achoo!"** / **«Апчхи!»**.
By the finale he is almost a friend: he keeps the crown and is invited back as a guest. Keep that warmth.

The existing 46 lines (`story.intro.*`, `story.<villain>.taunt.*`, `story.<villain>.defeat.*`,
`story.curator.*`, `story.taunt.near.*`) stay as they are; the new lines continue the same voices.

## Five examples with notes

1. `story.ch.renaissance.mid.1` / `.2` (Sir Mold, then the curator)
   - en: `The Mona Lisa is painted on wood. Wood! My favourite breakfast.` / `True, a poplar panel. That's why we keep it away from damp.`
   - ru: `«Мона Лиза» написана на доске. Дерево! Мой любимый завтрак.` / `Верно, на доске из тополя. Потому мы и бережём её от сырости.`
   - Tone: the villain is a gourmet, not a threat. The curator calmly agrees with the fact (it is true: a
     poplar panel) and turns it against him. This "tease, then a true fact" pair is the model for every
     `mid` beat.

2. `story.ch.post_impressionism.defeat.1` (Rusty)
   - en: `They oiled me... What a disgrace for rust.`
   - ru: `Меня смазали маслом... Какой позор для ржавчины.`
   - Tone: defeat is always a comic household mishap (oiled, dried, vacuumed, aired out), said with hurt
     pride. Never pain, never "I will be back to destroy you".

3. `story.ch.modern.open.1` / `.2` (the curator, then Rusty)
   - en: `The Modern hall is open! Klimt's gold shines like new.` / `"Like new". The worst words in the world.`
   - ru: `Зал модерна открыт! Золото Климта сияет как новое.` / `«Как новое». Худшие слова на свете.`
   - Tone: in `open` the villain repeats the curator's happy words with disgust and leaves. Keep the echo:
     the second line must quote two or three words of the first one exactly.

4. `story.ch.masterpieces.boss.1` (the Dust King)
   - en: `Oh, you again. I'm so tired. Can't we just let the dust rest?`
   - ru: `Ох, опять ты. Я так устал. Давай просто оставим пыль в покое?`
   - Tone: the final boss of the levels does not roar, he sighs. Tired, a little sad, still funny. Do not
     make him menacing.

5. `story.ch.russian_classics.boss.1` (Soot)
   - en: `Unknown Woman? She's about to become the Invisible Woman. Cough-cough-cough!`
   - ru: `«Неизвестная»? Сейчас станет «Невидимой». Кхе-кхе-кхе!`
   - Tone: a cheeky tease built on the painting's title (Kramskoi, "Portrait of an Unknown Woman"): unknown
     -> invisible, because soot will cover her. It works by meaning, not by sound, so translate the meaning
     with your catalog's title of this painting. If the two words cannot be made close in your language, say
     it plainly: "Soon nobody will see her at all."

## Sounds and small words

| Russian | English | Meaning |
|---|---|---|
| Скрип / Скрип-скрип | Creak / Creak-creak | Rusty's creaking hinge |
| Кхе / Кхе-кхе | Cough / Cough-cough | Soot's smoky cough |
| Апчхи! | Achoo! | the Dust King sneezes from dust |
| Ох... | Oh... / Sigh. | the Dust King's weary sigh |
| сэр | sir | the curator's ironic address to Sir Mold |
| Жуки, за дело! / вперёд! | Bugs, to work! / go! | the curator's call to the player's team |
