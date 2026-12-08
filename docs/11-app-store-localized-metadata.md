# App Store Connect: метаданные на 21 локаль

Версия 1.0 · 8 декабря 2026. Дополняет `06-app-store-connect.md` (раздел 4: en/ru) и заменяет его тексты: в них обновлены цифры и добавлены музей, наряды и фото. Машиночитаемая копия: `l10n/appstore_metadata.json` (те же тексты и посчитанные длины).

## 0. Правила и допущения

- **Лимиты Apple:** Name ≤ 30, Subtitle ≤ 30, Promotional text ≤ 170, Description ≤ 4000 символов. Keywords ≤ 100 **байт UTF-8** (кириллица, арабский и диакритика = 2 байта, кандзи, хангыль и тайский = 3 байта). Подписи скриншотов — наше правило ≤ 40 символов.
- **Ключевые слова:** через запятую без пробелов, без слов из названия и подзаголовка локали (Apple индексирует их и так), без повторов, без чужих брендов. Только во вьетнамском есть пробелы внутри фраз (слоги пишутся раздельно).
- **Проверка:** скрипт сверил все длины (символы для текста, байты для ключей), повторы слов из name/subtitle и число подписей. Нарушений нет.
- **Цифры взяты из ресурсов сборки:** 500 уровней (`levels_bugs.json`), 125 картин кампании в 12 залах + 4 «Шедевра недели» (`paintings.json`), 108 карточек за сезон. **Все картины пока заглушки** (`placeholder: true`, см. `00-README.md`). Если в 1.0 выйдет меньше настоящих картин или уровней, поменять числа 125 и 500 во всех описаниях, What's New и подписи 3.
- **Чего не обещаем:** «ручной работы» нет (уровни строит генератор), «без рекламы» нет. В каждом описании честно указаны необязательные покупки, паки со случайными карточками (шансы в игре) и реклама.
- **Язык интерфейса:** в игре сейчас только en и ru. Apple показывает языки приложения по локализациям сборки, а не по метаданным: в 19 других локалях карточка будет на языке страны, а игра на английском. До перевода интерфейса можно оставить метаданные как есть или включать локали по мере перевода.
- **Название:** бренд «Bug Restorers» латиницей везде, кроме ru (так игра называется в интерфейсе), плюс локализованный дескриптор жанра для поиска.
- **Кросс-локализация:** US Store индексирует en-US и es-MX, поэтому ключи es-MX не повторяют en-US.
- **Заглушки:** `<username>` в ссылках и локализованная `<support email>` в What's New заменить перед отправкой.

## 1. План скриншотов (одинаковый для всех локалей)

| # | Экран | Подпись en-US |
|---|---|---|
| 1 | Поле: половина «Звёздной ночи» очищена, муравей посреди ряда, надпись «Ням!» | Hungry bugs. Hidden masterpieces. |
| 2 | Панель отряда: 5 жуков с подсказками правил | Every bug eats its own way |
| 3 | `painting_complete`: «Большая волна в Канагаве» целиком | Restore 125 famous paintings |
| 4 | Музей: залы с повешенными картинами и посетителями | Build your own art museum |
| 5 | Витрина легенд: «Звёздный муравей» со следом и «Пиром» | Collect bugs with unique animations |
| 6 | Фотостудия: фото-мозаика до/после (своё фото с правами, не чужое лицо) | Turn your photo into a puzzle |

Без эмодзи, подпись в верхней трети, 1–2 строки (`06` §10.2). Для ar-SA подпись выравнивается по правому краю. Кадр 4 заменил прежний «до/после», кадры 5 и 6 показывают наряды и своё фото.

## 2. Локали

### en-US · English (U.S.)

| Поле | Текст | Длина |
|---|---|---|
| Name | Bug Restorers: Art Puzzle | 25 |
| Subtitle | Hungry bugs, hidden paintings | 29 |
| Promotional text | Restore famous paintings with a squad of hungry bugs. Build your own museum, collect bugs with unique animations and turn your own photo into a puzzle. | 151 |
| Keywords | `masterpiece,museum,restoration,logic,brain,gallery,famous,beetle,satisfying,relaxing,pixel,collect` | 98 байт |
| Description | ниже | 1901 |
| What's New (1.0) | Welcome to Bug Restorers! 500 levels, 125 famous paintings, your own museum and a squad of hungry bugs. Tell us what you think: <support email>. | 144 |

ASO: Ядро: museum, masterpiece, restoration, logic, brain. Слова из name/subtitle (bug, art, puzzle, hidden, paintings) индексируются и так.

**Description:**
```
Hungry bugs. Hidden masterpieces.

Famous paintings are buried under moss, dust, soot and mold. Your squad of tiny restorers is ready to eat it all. Pick a bug, tap the grime and watch it munch a whole line in one satisfying crunch. Every cleared tile reveals a pixel of a real masterpiece.

EVERY BUG EATS ITS OWN WAY
- Ant: eats along a row of one color
- Longhorn beetle: eats along a column
- Bee: flies along the diagonals
- Caterpillar: devours a whole patch at once
- Scarab: eats in a cross
Charges are limited, so every move counts. Find the smartest order and earn 3 stars.

RESTORE FAMOUS PAINTINGS
- 125 paintings and 500 levels
- Van Gogh, Vermeer, Hokusai, Monet, Klimt, Rembrandt and more
- A short story behind every painting

BUILD YOUR OWN MUSEUM
- Every restored painting hangs in your museum
- 12 halls, from the Renaissance and Japanese prints to Art Nouveau
- Renovate the halls and welcome visitors

COLLECT BUGS
- 108 bug cards in seasonal albums
- Outfits with their own animations, trails and crunch sounds
- Legendary outfits with their own feast celebration
- Complete sets for big rewards

RESTORE YOUR OWN PHOTO
- Turn a photo into a 4-level puzzle
- The photo stays on your phone
- Send a friend a link and challenge them to beat your score

EVENTS EVERY WEEK
- Masterpiece of the Week: a new fragment every day
- Daily puzzle: the same board for everyone, share your result
- Races and a seasonal pass
- Game Center leaderboards and achievements

PLAY YOUR WAY
- Short levels, perfect for a coffee break
- Levels can be played offline
- Color-blind mode with a pattern on every grime type

Bug Restorers is free to play. It contains optional in-app purchases, including random card packs (the odds are shown in the game), and ads.

Privacy Policy: https://<username>.github.io/privacy.html
Terms of Use: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

**Подписи скриншотов:**

1. Hungry bugs. Hidden masterpieces. (33)
2. Every bug eats its own way (26)
3. Restore 125 famous paintings (28)
4. Build your own art museum (25)
5. Collect bugs with unique animations (35)
6. Turn your photo into a puzzle (29)

### ru · Русский

| Поле | Текст | Длина |
|---|---|---|
| Name | Жуки-реставраторы: пазл | 23 |
| Subtitle | Голодные жуки, шедевры | 22 |
| Promotional text | Реставрируй знаменитые картины с отрядом голодных жуков. Собери свой музей, коллекционируй жуков с уникальными анимациями и преврати своё фото в головоломку. | 157 |
| Keywords | `картина,музей,головоломка,логика,галерея,арт,релакс` | 96 байт |
| Description | ниже | 1876 |
| What's New (1.0) | Добро пожаловать в «Жуков-реставраторов»! 500 уровней, 125 знаменитых картин, свой музей и отряд голодных жуков. Пиши нам: <email поддержки>. | 141 |

ASO: Байтов мало (кириллица = 2 байта): только самые частотные — картина, музей, головоломка, логика, галерея.

**Description:**
```
Голодные жуки. Спрятанные шедевры.

Знаменитые картины покрыты мхом, пылью, сажей и плесенью. Твоя команда крошечных реставраторов готова всё это съесть. Выбери жука, нажми на грязь и смотри, как он с хрустом съедает целый ряд. Каждая очищенная клетка открывает пиксель настоящего шедевра.

У КАЖДОГО ЖУКА СВОЙ СПОСОБ
- Муравей: съедает ряд одного цвета
- Усач: съедает столбец
- Пчела: летит по диагоналям
- Гусеница: съедает целое пятно сразу
- Скарабей: ест крестом
Зарядов мало, поэтому важен каждый ход. Найди лучший порядок и получи 3 звезды.

РЕСТАВРИРУЙ ЗНАМЕНИТЫЕ КАРТИНЫ
- 125 картин и 500 уровней
- Ван Гог, Вермеер, Хокусай, Моне, Климт, Айвазовский, Шишкин и другие
- Короткая история о каждой картине

СОБЕРИ СВОЙ МУЗЕЙ
- Каждая отреставрированная картина висит в твоём музее
- 12 залов: от Возрождения и японской гравюры до ар-нуво
- Ремонтируй залы и встречай посетителей

КОЛЛЕКЦИОНИРУЙ ЖУКОВ
- 108 карточек жуков в сезонных альбомах
- Наряды со своими анимациями, следами и звуками хруста
- Легендарные наряды со своим праздничным «Пиром»
- Большие награды за собранные сеты

ОТРЕСТАВРИРУЙ СВОЁ ФОТО
- Преврати фото в головоломку из 4 уровней
- Фото остаётся на телефоне
- Отправь другу ссылку-вызов и сравните результаты

ИВЕНТЫ КАЖДУЮ НЕДЕЛЮ
- «Шедевр недели»: новый фрагмент каждый день
- Ежедневная головоломка: одно поле для всех, делись результатом
- Гонки и сезонная дорожка
- Таблицы рекордов и достижения Game Center

ИГРАЙ ПО-СВОЕМУ
- Короткие уровни на 3–5 минут
- Уровни можно проходить без интернета
- Режим для дальтоников: у каждой грязи свой узор

Игра бесплатна. Есть необязательные встроенные покупки, в том числе паки со случайными карточками (шансы показаны в игре), и реклама.

Политика конфиденциальности: https://<username>.github.io/privacy.html
Условия использования: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

**Подписи скриншотов:**

1. Голодные жуки. Спрятанные шедевры. (34)
2. У каждого жука свой способ (26)
3. Отреставрируй 125 знаменитых картин (35)
4. Собери свой музей (17)
5. Жуки с уникальными анимациями (29)
6. Преврати своё фото в головоломку (32)

### de-DE · Deutsch

| Поле | Текст | Длина |
|---|---|---|
| Name | Bug Restorers: Kunst-Puzzle | 27 |
| Subtitle | Hungrige Käfer, große Gemälde | 29 |
| Promotional text | Restauriere berühmte Gemälde mit hungrigen Käfern. Baue dein eigenes Museum, sammle Käfer mit einzigartigen Animationen und mach aus deinem Foto ein Rätsel. | 156 |
| Keywords | `museum,meisterwerk,restaurieren,logik,denkspiel,galerie,bilder,malerei,insekten,rätsel,sammeln` | 95 байт |
| Description | ниже | 2088 |
| What's New (1.0) | Willkommen bei Bug Restorers! 500 Level, 125 berühmte Gemälde, dein eigenes Museum und ein Team hungriger Käfer. Schreib uns: <Support-E-Mail>. | 143 |

ASO: Denkspiel, Rätsel, Malerei, Meisterwerk — типичные запросы в DE для логических и арт-игр.

**Description:**
```
Hungrige Käfer. Verborgene Meisterwerke.

Berühmte Gemälde liegen unter Moos, Staub, Ruß und Schimmel. Dein Team winziger Restauratoren frisst alles weg. Wähle einen Käfer, tippe auf den Schmutz und sieh zu, wie er mit einem herrlichen Knuspern eine ganze Reihe verputzt. Jedes saubere Feld enthüllt einen Pixel eines echten Meisterwerks.

JEDER KÄFER FRISST ANDERS
- Ameise: frisst eine Reihe einer Farbe
- Bockkäfer: frisst eine Spalte
- Biene: fliegt die Diagonalen entlang
- Raupe: verschlingt einen ganzen Fleck auf einmal
- Skarabäus: frisst über Kreuz
Die Ladungen sind begrenzt, also zählt jeder Zug. Finde die klügste Reihenfolge und hol dir 3 Sterne.

BERÜHMTE GEMÄLDE RESTAURIEREN
- 125 Gemälde und 500 Level
- Van Gogh, Vermeer, Hokusai, Monet, Klimt, Dürer und viele mehr
- Zu jedem Bild eine kurze Geschichte

DEIN EIGENES MUSEUM
- Jedes restaurierte Gemälde hängt in deinem Museum
- 12 Säle, von der Renaissance über japanische Holzschnitte bis zum Jugendstil
- Renoviere die Säle und empfange Besucher

KÄFER SAMMELN
- 108 Käferkarten in saisonalen Alben
- Outfits mit eigenen Animationen, Spuren und Knuspergeräuschen
- Legendäre Outfits mit eigenem Festmahl-Effekt
- Komplette Sets bringen große Belohnungen

DEIN EIGENES FOTO RESTAURIEREN
- Mach aus einem Foto ein Rätsel mit 4 Leveln
- Das Foto bleibt auf deinem Handy
- Schick Freunden einen Link und fordere sie heraus

EVENTS JEDE WOCHE
- Meisterwerk der Woche: jeden Tag ein neues Fragment
- Tägliches Rätsel: das gleiche Feld für alle, teile dein Ergebnis
- Rennen und ein Saisonpass
- Game Center-Bestenlisten und -Erfolge

SPIEL, WIE DU WILLST
- Kurze Level für die Kaffeepause
- Level auch offline spielbar
- Farbenblind-Modus mit eigenem Muster für jede Schmutzart

Bug Restorers ist kostenlos spielbar. Das Spiel enthält optionale In-App-Käufe, darunter Kartenpacks mit zufälligem Inhalt (die Wahrscheinlichkeiten werden im Spiel angezeigt), sowie Werbung.

Datenschutzerklärung: https://<username>.github.io/privacy.html
Nutzungsbedingungen: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

**Подписи скриншотов:**

1. Hungrige Käfer. Verborgene Meisterwerke. (40)
2. Jeder Käfer frisst anders (25)
3. Restauriere 125 berühmte Gemälde (32)
4. Baue dein eigenes Kunstmuseum (29)
5. Sammle Käfer mit eigenen Animationen (36)
6. Mach aus deinem Foto ein Rätsel (31)

### fr-FR · Français

| Поле | Текст | Длина |
|---|---|---|
| Name | Bug Restorers : Puzzle d'art | 28 |
| Subtitle | Petites bêtes, grands tableaux | 30 |
| Promotional text | Restaurez des tableaux célèbres avec des insectes gourmands. Créez votre musée, collectionnez des insectes aux animations uniques et transformez votre photo en puzzle. | 167 |
| Keywords | `musée,peinture,chef-d'œuvre,restauration,logique,réflexion,galerie,insectes,énigme,casse-tête` | 98 байт |
| Description | ниже | 2208 |
| What's New (1.0) | Bienvenue dans Bug Restorers ! 500 niveaux, 125 tableaux célèbres, votre propre musée et une équipe d'insectes gourmands. Écrivez-nous : <e-mail d'assistance>. | 159 |

ASO: Casse-tête и réflexion — основные запросы жанра; chef-d'œuvre и musée — тема.

**Description:**
```
Insectes gourmands. Chefs-d'œuvre cachés.

Des tableaux célèbres sont recouverts de mousse, de poussière, de suie et de moisissure. Votre équipe de minuscules restaurateurs est prête à tout dévorer. Choisissez un insecte, touchez la saleté et regardez-le croquer toute une ligne d'un coup. Chaque case nettoyée révèle un pixel d'un vrai chef-d'œuvre.

CHAQUE INSECTE MANGE À SA FAÇON
- Fourmi : mange une ligne d'une seule couleur
- Longicorne : mange une colonne
- Abeille : vole le long des diagonales
- Chenille : dévore toute une tache d'un coup
- Scarabée : mange en croix
Les charges sont limitées : chaque coup compte. Trouvez le meilleur ordre et gagnez 3 étoiles.

RESTAUREZ DES TABLEAUX CÉLÈBRES
- 125 tableaux et 500 niveaux
- Van Gogh, Vermeer, Hokusai, Monet, Klimt, Rembrandt et bien d'autres
- Une petite histoire pour chaque tableau

CRÉEZ VOTRE PROPRE MUSÉE
- Chaque tableau restauré rejoint votre musée
- 12 salles, de la Renaissance et des estampes japonaises à l'Art nouveau
- Rénovez les salles et accueillez des visiteurs

COLLECTIONNEZ LES INSECTES
- 108 cartes d'insectes dans des albums de saison
- Des tenues avec leurs propres animations, traînées et bruits de croque
- Des tenues légendaires avec leur propre festin
- De grandes récompenses pour chaque série complète

RESTAUREZ VOTRE PROPRE PHOTO
- Transformez une photo en puzzle de 4 niveaux
- La photo reste sur votre téléphone
- Envoyez un lien à un ami et défiez-le de faire mieux

DES ÉVÉNEMENTS CHAQUE SEMAINE
- Chef-d'œuvre de la semaine : un nouveau fragment chaque jour
- Puzzle du jour : la même grille pour tous, partagez votre résultat
- Courses et passe de saison
- Classements et succès Game Center

JOUEZ À VOTRE RYTHME
- Des niveaux courts, parfaits pour une pause café
- Niveaux jouables hors ligne
- Mode daltonien avec un motif pour chaque type de saleté

Bug Restorers est gratuit. Le jeu contient des achats intégrés facultatifs, dont des paquets de cartes aléatoires (les probabilités sont affichées dans le jeu), ainsi que des publicités.

Politique de confidentialité : https://<username>.github.io/privacy.html
Conditions d'utilisation : https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

**Подписи скриншотов:**

1. Petites bêtes. Chefs-d'œuvre cachés. (36)
2. Chaque insecte mange à sa façon (31)
3. Restaurez 125 tableaux célèbres (31)
4. Créez votre propre musée d'art (30)
5. Des insectes aux animations uniques (35)
6. Transformez votre photo en puzzle (33)

### es-ES · Español (España)

| Поле | Текст | Длина |
|---|---|---|
| Name | Bug Restorers: Puzle de arte | 28 |
| Subtitle | Bichos glotones, arte oculto | 28 |
| Promotional text | Restaura cuadros famosos con un equipo de bichos glotones. Crea tu propio museo, colecciona bichos con animaciones únicas y convierte tu foto en un puzle. | 154 |
| Keywords | `museo,cuadros,pintura,restauración,lógica,galería,insectos,rompecabezas,mente,relajante,píxel` | 97 байт |
| Description | ниже | 2056 |
| What's New (1.0) | ¡Bienvenido a Bug Restorers! 500 niveles, 125 cuadros famosos, tu propio museo y un equipo de bichos glotones. Escríbenos: <correo de soporte>. | 143 |

ASO: Rompecabezas в ключах, puzle в названии: покрываем оба варианта запроса.

**Description:**
```
Bichos glotones. Obras maestras ocultas.

Cuadros famosos están cubiertos de musgo, polvo, hollín y moho. Tu equipo de diminutos restauradores está listo para comérselo todo. Elige un bicho, toca la suciedad y míralo devorar una fila entera de un bocado. Cada casilla limpia descubre un píxel de una obra maestra real.

CADA BICHO COME A SU MANERA
- Hormiga: se come una fila de un color
- Escarabajo longicornio: se come una columna
- Abeja: vuela por las diagonales
- Oruga: devora una mancha entera de golpe
- Escarabajo pelotero: come en cruz
Las cargas son limitadas, así que cada movimiento cuenta. Encuentra el mejor orden y consigue 3 estrellas.

RESTAURA CUADROS FAMOSOS
- 125 cuadros y 500 niveles
- Van Gogh, Vermeer, Velázquez, Goya, Hokusai, Monet y muchos más
- Una breve historia detrás de cada cuadro

CREA TU PROPIO MUSEO
- Cada cuadro restaurado se expone en tu museo
- 12 salas, del Renacimiento y la estampa japonesa al Art Nouveau
- Reforma las salas y recibe visitantes

COLECCIONA BICHOS
- 108 cartas de bichos en álbumes de temporada
- Trajes con sus propias animaciones, estelas y sonidos al masticar
- Trajes legendarios con su propio festín
- Grandes premios por completar colecciones

RESTAURA TU PROPIA FOTO
- Convierte una foto en un puzle de 4 niveles
- La foto se queda en tu móvil
- Envía un enlace a un amigo y rétalo a superarte

EVENTOS CADA SEMANA
- Obra maestra de la semana: un fragmento nuevo cada día
- Puzle diario: el mismo tablero para todos, comparte tu resultado
- Carreras y pase de temporada
- Clasificaciones y logros de Game Center

JUEGA A TU MANERA
- Niveles cortos, perfectos para un descanso
- Niveles jugables sin conexión
- Modo para daltónicos con un patrón para cada tipo de suciedad

Bug Restorers es gratis. Incluye compras opcionales dentro de la app, como sobres de cartas aleatorias (las probabilidades se muestran en el juego), y anuncios.

Política de privacidad: https://<username>.github.io/privacy.html
Condiciones de uso: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

**Подписи скриншотов:**

1. Bichos glotones. Obras maestras ocultas. (40)
2. Cada bicho come a su manera (27)
3. Restaura 125 cuadros famosos (28)
4. Crea tu propio museo de arte (28)
5. Bichos con animaciones únicas (29)
6. Convierte tu foto en un puzle (29)

### es-MX · Español (México)

| Поле | Текст | Длина |
|---|---|---|
| Name | Bug Restorers: Rompecabezas | 27 |
| Subtitle | Insectos glotones, arte oculto | 30 |
| Promotional text | Restaura pinturas famosas con un equipo de insectos glotones. Arma tu propio museo, colecciona insectos con animaciones únicas y convierte tu foto en un acertijo. | 162 |
| Keywords | `museo,pinturas,cuadros,restaurar,lógica,galería,bichos,acertijo,mente,relajante,obra,maestra` | 94 байт |
| Description | ниже | 2095 |
| What's New (1.0) | ¡Bienvenido a Bug Restorers! 500 niveles, 125 pinturas famosas, tu propio museo y un equipo de insectos glotones. Escríbenos: <correo de soporte>. | 146 |

ASO: Локаль es-MX индексируется и в US Store: ключи не дублируют en-US и es-ES, добавлены acertijo, bichos, obra, maestra.

**Description:**
```
Insectos glotones. Obras maestras ocultas.

Pinturas famosas están cubiertas de musgo, polvo, hollín y moho. Tu equipo de pequeños restauradores está listo para comérselo todo. Elige un insecto, toca la suciedad y míralo devorar una fila completa de un solo bocado. Cada casilla limpia revela un pixel de una obra maestra real.

CADA INSECTO COME A SU MANERA
- Hormiga: se come una fila de un color
- Escarabajo longicornio: se come una columna
- Abeja: vuela por las diagonales
- Oruga: devora una mancha completa de una vez
- Escarabajo pelotero: come en cruz
Las cargas son limitadas, así que cada movimiento cuenta. Encuentra el mejor orden y gana 3 estrellas.

RESTAURA PINTURAS FAMOSAS
- 125 pinturas y 500 niveles
- Van Gogh, Vermeer, Velázquez, Hokusai, Monet, Klimt y muchos más
- Una breve historia detrás de cada pintura

ARMA TU PROPIO MUSEO
- Cada pintura restaurada se exhibe en tu museo
- 12 salas, del Renacimiento y la estampa japonesa al Art Nouveau
- Remodela las salas y recibe visitantes

COLECCIONA INSECTOS
- 108 tarjetas de insectos en álbumes de temporada
- Trajes con sus propias animaciones, estelas y sonidos al masticar
- Trajes legendarios con su propio festín
- Grandes premios por completar colecciones

RESTAURA TU PROPIA FOTO
- Convierte una foto en un acertijo de 4 niveles
- La foto se queda en tu celular
- Envía un enlace a un amigo y rétalo a superarte

EVENTOS CADA SEMANA
- Obra maestra de la semana: un fragmento nuevo cada día
- Acertijo diario: el mismo tablero para todos, comparte tu resultado
- Carreras y pase de temporada
- Clasificaciones y logros de Game Center

JUEGA A TU MANERA
- Niveles cortos, ideales para un descanso
- Niveles que se pueden jugar sin conexión
- Modo para daltónicos con un patrón para cada tipo de suciedad

Bug Restorers es gratis. Incluye compras opcionales dentro de la app, como sobres de tarjetas aleatorias (las probabilidades se muestran en el juego), y anuncios.

Aviso de privacidad: https://<username>.github.io/privacy.html
Condiciones de uso: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

**Подписи скриншотов:**

1. Insectos glotones. Obras ocultas. (33)
2. Cada insecto come a su manera (29)
3. Restaura 125 pinturas famosas (29)
4. Arma tu propio museo de arte (28)
5. Insectos con animaciones únicas (31)
6. Convierte tu foto en un acertijo (32)

### it · Italiano

| Поле | Текст | Длина |
|---|---|---|
| Name | Bug Restorers: Puzzle d'arte | 28 |
| Subtitle | Insetti golosi, opere nascoste | 30 |
| Promotional text | Restaura dipinti famosi con una squadra di insetti golosi. Costruisci il tuo museo, colleziona insetti con animazioni uniche e trasforma la tua foto in un rompicapo. | 165 |
| Keywords | `museo,dipinti,quadri,capolavoro,restauro,logica,galleria,pittura,rompicapo,rilassante,pixel` | 91 байт |
| Description | ниже | 2043 |
| What's New (1.0) | Benvenuto in Bug Restorers! 500 livelli, 125 dipinti famosi, il tuo museo e una squadra di insetti golosi. Scrivici: <e-mail di supporto>. | 138 |

ASO: Rompicapo, capolavoro, restauro — ядро; quadri и dipinti — оба варианта «картины».

**Description:**
```
Insetti golosi. Capolavori nascosti.

Dipinti famosi sono coperti di muschio, polvere, fuliggine e muffa. La tua squadra di minuscoli restauratori è pronta a mangiare tutto. Scegli un insetto, tocca lo sporco e guardalo divorare un'intera fila con un croccante morso. Ogni casella pulita rivela un pixel di un vero capolavoro.

OGNI INSETTO MANGIA A MODO SUO
- Formica: mangia una fila di un solo colore
- Cerambice: mangia una colonna
- Ape: vola lungo le diagonali
- Bruco: divora un'intera macchia in un colpo
- Scarabeo: mangia a croce
Le cariche sono limitate, quindi ogni mossa conta. Trova l'ordine migliore e conquista 3 stelle.

RESTAURA DIPINTI FAMOSI
- 125 dipinti e 500 livelli
- Leonardo, Raffaello, Caravaggio, Van Gogh, Vermeer, Monet e molti altri
- Una breve storia dietro ogni dipinto

COSTRUISCI IL TUO MUSEO
- Ogni dipinto restaurato è esposto nel tuo museo
- 12 sale, dal Rinascimento e dalle stampe giapponesi all'Art Nouveau
- Ristruttura le sale e accogli i visitatori

COLLEZIONA INSETTI
- 108 carte insetto in album stagionali
- Costumi con animazioni, scie e suoni del morso tutti loro
- Costumi leggendari con un banchetto speciale
- Grandi premi per ogni set completato

RESTAURA LA TUA FOTO
- Trasforma una foto in un rompicapo di 4 livelli
- La foto resta sul tuo telefono
- Invia un link a un amico e sfidalo a batterti

EVENTI OGNI SETTIMANA
- Capolavoro della settimana: un nuovo frammento ogni giorno
- Rompicapo del giorno: lo stesso tabellone per tutti, condividi il risultato
- Gare e pass stagionale
- Classifiche e obiettivi di Game Center

GIOCA COME VUOI
- Livelli brevi, perfetti per una pausa caffè
- Livelli giocabili offline
- Modalità per daltonici con un motivo per ogni tipo di sporco

Bug Restorers è gratuito. Contiene acquisti in-app facoltativi, tra cui pacchetti di carte casuali (le probabilità sono indicate nel gioco), e pubblicità.

Informativa sulla privacy: https://<username>.github.io/privacy.html
Condizioni d'uso: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

**Подписи скриншотов:**

1. Insetti golosi. Capolavori nascosti. (36)
2. Ogni insetto mangia a modo suo (30)
3. Restaura 125 dipinti famosi (27)
4. Costruisci il tuo museo d'arte (30)
5. Insetti con animazioni uniche (29)
6. Trasforma la tua foto in un rompicapo (37)

### pt-BR · Português (Brasil)

| Поле | Текст | Длина |
|---|---|---|
| Name | Bug Restorers: Quebra-cabeça | 28 |
| Subtitle | Insetos famintos, arte oculta | 29 |
| Promotional text | Restaure pinturas famosas com uma equipe de insetos famintos. Monte seu próprio museu, colecione insetos com animações únicas e transforme sua foto em um desafio. | 162 |
| Keywords | `museu,pintura,quadros,obra-prima,restauração,lógica,galeria,besouro,relaxante,enigma,pixel` | 93 байт |
| Description | ниже | 2036 |
| What's New (1.0) | Boas-vindas ao Bug Restorers! 500 fases, 125 pinturas famosas, seu próprio museu e uma equipe de insetos famintos. Fale com a gente: <e-mail de suporte>. | 153 |

ASO: Quebra-cabeça в названии; enigma, lógica, obra-prima — в ключах.

**Description:**
```
Insetos famintos. Obras-primas escondidas.

Pinturas famosas estão cobertas de musgo, poeira, fuligem e mofo. Sua equipe de pequenos restauradores está pronta para comer tudo. Escolha um inseto, toque na sujeira e veja ele devorar uma fileira inteira numa mordida crocante. Cada casa limpa revela um pixel de uma obra-prima de verdade.

CADA INSETO COME DO SEU JEITO
- Formiga: come uma fileira de uma cor
- Besouro-serra-pau: come uma coluna
- Abelha: voa pelas diagonais
- Lagarta: devora uma mancha inteira de uma vez
- Escaravelho: come em cruz
As cargas são limitadas, então cada jogada conta. Encontre a melhor ordem e ganhe 3 estrelas.

RESTAURE PINTURAS FAMOSAS
- 125 pinturas e 500 fases
- Van Gogh, Vermeer, Hokusai, Monet, Klimt, Rembrandt e muito mais
- Uma pequena história por trás de cada pintura

MONTE SEU PRÓPRIO MUSEU
- Cada pintura restaurada vai para o seu museu
- 12 salas, do Renascimento e das gravuras japonesas ao Art Nouveau
- Reforme as salas e receba visitantes

COLECIONE INSETOS
- 108 cartas de insetos em álbuns de temporada
- Visuais com animações, rastros e sons de mordida próprios
- Visuais lendários com seu próprio banquete
- Grandes prêmios por completar coleções

RESTAURE SUA PRÓPRIA FOTO
- Transforme uma foto em um desafio de 4 fases
- A foto fica no seu celular
- Mande um link para um amigo e desafie ele a bater seu resultado

EVENTOS TODA SEMANA
- Obra-prima da semana: um novo fragmento por dia
- Desafio diário: o mesmo tabuleiro para todos, compartilhe seu resultado
- Corridas e passe de temporada
- Rankings e conquistas do Game Center

JOGUE DO SEU JEITO
- Fases curtas, perfeitas para uma pausa
- Fases jogáveis offline
- Modo para daltônicos com um padrão para cada tipo de sujeira

Bug Restorers é gratuito. O jogo tem compras opcionais no app, incluindo pacotes de cartas aleatórias (as chances são mostradas no jogo), e anúncios.

Política de Privacidade: https://<username>.github.io/privacy.html
Termos de Uso: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

**Подписи скриншотов:**

1. Insetos famintos. Obras-primas ocultas. (39)
2. Cada inseto come do seu jeito (29)
3. Restaure 125 pinturas famosas (29)
4. Monte seu próprio museu de arte (31)
5. Insetos com animações únicas (28)
6. Transforme sua foto em um desafio (33)

### ja · 日本語

| Поле | Текст | Длина |
|---|---|---|
| Name | Bug Restorers: 名画パズル | 20 |
| Subtitle | 腹ぺこ虫たちが名画をよみがえらせる | 17 |
| Promotional text | 腹ぺこ虫たちと世界の名画を修復しよう。自分だけの美術館を作り、個性的なアニメーションの虫を集め、自分の写真もパズルにできます。 | 63 |
| Keywords | `美術館,絵画,修復,脳トレ,ロジック,ゴッホ,ドット絵,癒し,ギャラリー` | 92 байт |
| Description | ниже | 944 |
| What's New (1.0) | Bug Restorers へようこそ！500ステージ、名画125点、自分だけの美術館、そして腹ぺこ虫たちが待っています。ご意見はこちらへ：<サポートメール> | 79 |

ASO: 名画パズル в названии; 脳トレ, ドット絵, 癒し — частые жанровые запросы. Кандзи = 3 байта.

**Description:**
```
腹ぺこ虫たち。隠れた名画。

世界の名画が、コケ、ほこり、すす、カビにおおわれています。小さな修復家チームが全部食べてくれます。虫を選んで汚れをタップすると、サクサクと一列まるごと食べてしまいます。きれいになったマスごとに、本物の名画のピクセルが現れます。

虫ごとに食べ方がちがう
- アリ：同じ色の横一列を食べる
- カミキリムシ：縦一列を食べる
- ハチ：斜めに飛びながら食べる
- イモムシ：ひとつながりの汚れを一気に食べる
- スカラベ：十字に食べる
回数には限りがあるので、一手一手が大切。いちばん賢い順番を見つけて星3つを目指そう。

世界の名画を修復
- 名画125点、500ステージ
- ゴッホ、フェルメール、北斎、広重、モネ、クリムトなど
- 一枚ごとに短いエピソード付き

自分だけの美術館
- 修復した絵はあなたの美術館に飾られます
- ルネサンスから浮世絵、アール・ヌーヴォーまで全12の展示室
- 展示室を改装して、来館者をお迎えしよう

虫を集めよう
- シーズンアルバムに108枚の虫カード
- 専用のアニメーション、軌跡、食べる音を持つ衣装
- 専用の「ごちそう」演出がある伝説の衣装
- セットをそろえると豪華な報酬

自分の写真を修復
- 写真を4ステージのパズルに変身
- 写真は端末の中に残ります
- リンクを送って友だちに挑戦

毎週のイベント
- 今週の名画：毎日新しいピースが登場
- デイリーパズル：全員が同じ盤面、結果をシェア
- レースとシーズンパス
- Game Center のランキングと実績

自分のペースで
- 休憩時間にぴったりの短いステージ
- ステージはオフラインでも遊べます
- 汚れの種類ごとに模様がつく色覚サポートモード

Bug Restorers は基本プレイ無料です。ランダムなカードパック（確率はゲーム内に表示）を含む任意のアプリ内課金と広告があります。

プライバシーポリシー：https://<username>.github.io/privacy.html
利用規約：https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

**Подписи скриншотов:**

1. 腹ぺこ虫たち。隠れた名画。 (13)
2. 虫ごとに食べ方がちがう (11)
3. 世界の名画125点を修復 (12)
4. 自分だけの美術館を作ろう (12)
5. 個性的なアニメーションの虫を集めよう (18)
6. あなたの写真もパズルに (11)

### ko · 한국어

| Поле | Текст | Длина |
|---|---|---|
| Name | Bug Restorers: 명화 퍼즐 | 20 |
| Subtitle | 배고픈 벌레들의 명화 복원 | 14 |
| Promotional text | 배고픈 벌레들과 함께 세계 명화를 복원하세요. 나만의 미술관을 꾸미고, 개성 넘치는 애니메이션의 벌레를 모으고, 내 사진으로 퍼즐도 만들어 보세요. | 82 |
| Keywords | `미술관,그림,두뇌,논리,고흐,픽셀,곤충,힐링,갤러리,수집,색칠` | 82 байт |
| Description | ниже | 1026 |
| What's New (1.0) | Bug Restorers에 오신 것을 환영합니다! 500개 레벨, 명화 125점, 나만의 미술관, 그리고 배고픈 벌레들이 기다려요. 의견 보내기: <지원 이메일> | 90 |

ASO: 명화 퍼즐 в названии; 두뇌, 힐링, 색칠 — популярные запросы казуальных пазлов.

**Description:**
```
배고픈 벌레들. 숨겨진 명작.

세계적인 명화가 이끼, 먼지, 그을음, 곰팡이로 덮여 있어요. 작은 복원가 팀이 전부 먹어 치울 준비가 되어 있습니다. 벌레를 고르고 얼룩을 탭하면 한 줄을 통째로 바삭하게 먹어 치워요. 깨끗해진 칸마다 진짜 명작의 픽셀이 드러납니다.

벌레마다 먹는 방법이 달라요
- 개미: 같은 색 가로줄을 먹어요
- 하늘소: 세로줄을 먹어요
- 꿀벌: 대각선으로 날아가며 먹어요
- 애벌레: 이어진 얼룩을 한 번에 먹어요
- 쇠똥구리: 십자 모양으로 먹어요
횟수가 제한되어 있어 한 수 한 수가 중요해요. 가장 똑똑한 순서를 찾아 별 3개에 도전하세요.

세계 명화 복원
- 명화 125점, 500개 레벨
- 고흐, 페르메이르, 호쿠사이, 모네, 클림트, 렘브란트 등
- 그림마다 짧은 이야기

나만의 미술관
- 복원한 그림은 내 미술관에 걸려요
- 르네상스와 우키요에부터 아르누보까지 12개 전시실
- 전시실을 꾸미고 관람객을 맞이하세요

벌레 수집
- 시즌 앨범 속 108장의 벌레 카드
- 고유한 애니메이션, 발자취, 먹는 소리를 가진 의상
- 전용 '만찬' 연출이 있는 전설 의상
- 세트를 완성하면 큰 보상

내 사진 복원
- 사진을 4단계 퍼즐로 바꿔 보세요
- 사진은 내 휴대폰에만 남아요
- 친구에게 링크를 보내 도전해 보세요

매주 이벤트
- 이번 주의 명작: 매일 새로운 조각
- 데일리 퍼즐: 모두 같은 판, 결과 공유
- 레이스와 시즌 패스
- Game Center 순위표와 업적

내 방식대로
- 잠깐 쉬는 시간에 딱 맞는 짧은 레벨
- 레벨은 오프라인으로도 플레이 가능
- 얼룩마다 무늬가 있는 색각 이상 지원 모드

Bug Restorers는 무료로 플레이할 수 있습니다. 무작위 카드 팩(확률은 게임 내 표시)을 포함한 선택적 인앱 구매와 광고가 있습니다.

개인정보 처리방침: https://<username>.github.io/privacy.html
이용 약관: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

**Подписи скриншотов:**

1. 배고픈 벌레들. 숨겨진 명작. (16)
2. 벌레마다 먹는 방법이 달라요 (15)
3. 세계 명화 125점을 복원하세요 (17)
4. 나만의 미술관을 꾸며요 (12)
5. 개성 넘치는 애니메이션의 벌레 수집 (19)
6. 내 사진으로 퍼즐을 만들어요 (15)

### zh-Hans · 简体中文

| Поле | Текст | Длина |
|---|---|---|
| Name | Bug Restorers：名画拼图 | 18 |
| Subtitle | 贪吃小甲虫，修复世界名画 | 12 |
| Promotional text | 和一群贪吃的小甲虫一起修复世界名画。打造你自己的美术馆，收集拥有独特动画的小甲虫，还能把自己的照片变成谜题。 | 54 |
| Keywords | `美术馆,油画,益智,解谜,烧脑,梵高,像素,艺术,休闲,收集,消除` | 79 байт |
| Description | ниже | 764 |
| What's New (1.0) | 欢迎来到 Bug Restorers！500 个关卡、125 幅名画、你自己的美术馆，还有一群贪吃的小虫。欢迎反馈：<支持邮箱> | 64 |

ASO: 益智, 解谜, 烧脑, 消除 — жанровые запросы КНР; 梵高 — самый узнаваемый художник.

**Description:**
```
贪吃的小虫，隐藏的名作。

世界名画被苔藓、灰尘、煤灰和霉斑覆盖。你的迷你修复小队准备把它们统统吃掉。选一只虫子，点一下污渍，看它咔嚓咔嚓吃掉整整一行。每清理一格，就会露出真正名作的一个像素。

每只虫子吃法不同
- 蚂蚁：吃掉同色的一整行
- 天牛：吃掉一整列
- 蜜蜂：沿对角线飞行
- 毛毛虫：一口吞下整片污渍
- 圣甲虫：十字形吃
次数有限，每一步都很关键。找出最聪明的顺序，拿下 3 星。

修复世界名画
- 125 幅名画，500 个关卡
- 梵高、维米尔、葛饰北斋、莫奈、克里姆特、伦勃朗等
- 每幅画都附有一个小故事

打造你的美术馆
- 修复好的每幅画都会挂进你的美术馆
- 12 个展厅：从文艺复兴、浮世绘、中国绘画到新艺术运动
- 翻新展厅，迎接访客

收集小虫
- 季节图鉴中的 108 张虫子卡牌
- 拥有专属动画、足迹和咀嚼音效的服装
- 带专属“盛宴”特效的传说服装
- 集齐套组可得丰厚奖励

修复你自己的照片
- 把照片变成 4 关谜题
- 照片只保存在你的手机上
- 发送链接，挑战好友

每周活动
- 本周名作：每天解锁新碎片
- 每日谜题：所有人同一棋盘，分享你的成绩
- 竞速赛和赛季通行证
- Game Center 排行榜和成就

随心畅玩
- 关卡短小，适合休息时玩
- 关卡支持离线游玩
- 色盲模式：每种污渍都有专属图案

Bug Restorers 可免费游玩。游戏包含可选的 App 内购买（包括随机卡包，概率在游戏内公示）以及广告。

隐私政策：https://<username>.github.io/privacy.html
使用条款：https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

**Подписи скриншотов:**

1. 贪吃的小虫，隐藏的名作 (11)
2. 每只虫子吃法不同 (8)
3. 修复 125 幅世界名画 (12)
4. 打造你自己的美术馆 (9)
5. 收集拥有独特动画的小虫 (11)
6. 把你的照片变成谜题 (9)

### zh-Hant · 繁體中文

| Поле | Текст | Длина |
|---|---|---|
| Name | Bug Restorers：名畫拼圖 | 18 |
| Subtitle | 貪吃小甲蟲，修復世界名畫 | 12 |
| Promotional text | 和一群貪吃的小甲蟲一起修復世界名畫。打造你自己的美術館，收集擁有獨特動畫的小甲蟲，還能把自己的照片變成謎題。 | 54 |
| Keywords | `美術館,油畫,益智,解謎,燒腦,梵谷,像素,藝術,休閒,收集,消除` | 79 байт |
| Description | ниже | 764 |
| What's New (1.0) | 歡迎來到 Bug Restorers！500 個關卡、125 幅名畫、你自己的美術館，還有一群貪吃的小蟲。歡迎回饋：<支援信箱> | 64 |

ASO: Как zh-Hans в традиционном письме; 梵谷 — тайваньское написание Ван Гога.

**Description:**
```
貪吃的小蟲，隱藏的名作。

世界名畫被青苔、灰塵、煤灰和黴斑覆蓋。你的迷你修復小隊準備把它們通通吃掉。選一隻蟲子，點一下髒污，看牠喀滋喀滋吃掉整整一排。每清理一格，就會露出真正名作的一個像素。

每隻蟲子吃法不同
- 螞蟻：吃掉同色的一整排
- 天牛：吃掉一整列
- 蜜蜂：沿對角線飛行
- 毛毛蟲：一口吞下整片髒污
- 聖甲蟲：十字形吃
次數有限，每一步都很關鍵。找出最聰明的順序，拿下 3 星。

修復世界名畫
- 125 幅名畫，500 個關卡
- 梵谷、維梅爾、葛飾北齋、莫內、克林姆、林布蘭等
- 每幅畫都附有一個小故事

打造你的美術館
- 修復好的每幅畫都會掛進你的美術館
- 12 個展廳：從文藝復興、浮世繪、中國繪畫到新藝術運動
- 翻新展廳，迎接訪客

收集小蟲
- 季節圖鑑中的 108 張蟲子卡牌
- 擁有專屬動畫、足跡和咀嚼音效的服裝
- 帶專屬「盛宴」特效的傳說服裝
- 集齊套組可得豐厚獎勵

修復你自己的照片
- 把照片變成 4 關謎題
- 照片只保存在你的手機上
- 傳送連結，挑戰好友

每週活動
- 本週名作：每天解鎖新碎片
- 每日謎題：所有人同一盤面，分享你的成績
- 競速賽和賽季通行證
- Game Center 排行榜和成就

隨心暢玩
- 關卡短小，適合休息時玩
- 關卡支援離線遊玩
- 色盲模式：每種髒污都有專屬圖案

Bug Restorers 可免費遊玩。遊戲包含可選的 App 內購買（包括隨機卡包，機率在遊戲內公開）以及廣告。

隱私權政策：https://<username>.github.io/privacy.html
使用條款：https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

**Подписи скриншотов:**

1. 貪吃的小蟲，隱藏的名作 (11)
2. 每隻蟲子吃法不同 (8)
3. 修復 125 幅世界名畫 (12)
4. 打造你自己的美術館 (9)
5. 收集擁有獨特動畫的小蟲 (11)
6. 把你的照片變成謎題 (9)

### tr · Türkçe

| Поле | Текст | Длина |
|---|---|---|
| Name | Bug Restorers: Sanat Bulmaca | 28 |
| Subtitle | Aç böcekler, gizli tablolar | 27 |
| Promotional text | Aç böcek ekibiyle ünlü tabloları restore et. Kendi müzeni kur, eşsiz animasyonlu böcekler topla ve kendi fotoğrafını bir bulmacaya dönüştür. | 140 |
| Keywords | `müze,resim,şaheser,restorasyon,mantık,zeka,galeri,boyama,piksel,koleksiyon,rahatlatıcı` | 91 байт |
| Description | ниже | 1903 |
| What's New (1.0) | Bug Restorers'a hoş geldin! 500 bölüm, 125 ünlü tablo, kendi müzen ve aç böceklerden oluşan bir ekip. Görüşlerini bize yaz: <destek e-postası>. | 143 |

ASO: Zeka, mantık, bulmaca (в названии) — ядро жанра; şaheser, müze — тема.

**Description:**
```
Aç böcekler. Gizli şaheserler.

Ünlü tablolar yosun, toz, is ve küf altında kalmış. Minik restoratör ekibin hepsini yemeye hazır. Bir böcek seç, kire dokun ve bir sırayı çıtır çıtır yiyişini izle. Temizlenen her kare gerçek bir şaheserin bir pikselini ortaya çıkarır.

HER BÖCEK KENDİ YOLUYLA YER
- Karınca: tek renkli bir sırayı yer
- Teke böceği: bir sütunu yer
- Arı: çaprazlar boyunca uçar
- Tırtıl: koca bir lekeyi tek seferde yutar
- Bok böceği: artı şeklinde yer
Hamle hakkı sınırlı, bu yüzden her hamle önemli. En akıllı sırayı bul ve 3 yıldız kazan.

ÜNLÜ TABLOLARI RESTORE ET
- 125 tablo ve 500 bölüm
- Van Gogh, Vermeer, Hokusai, Monet, Klimt, Rembrandt ve daha fazlası
- Her tablonun ardındaki kısa hikâye

KENDİ MÜZENİ KUR
- Restore ettiğin her tablo müzende sergilenir
- Rönesans'tan İslam sanatına ve Art Nouveau'ya 12 salon
- Salonları yenile ve ziyaretçileri ağırla

BÖCEK KOLEKSİYONU
- Sezon albümlerinde 108 böcek kartı
- Kendine özgü animasyonları, izleri ve çıtırtı sesleri olan kostümler
- Kendi şölen efektine sahip efsanevi kostümler
- Setleri tamamla, büyük ödüller kazan

KENDİ FOTOĞRAFINI RESTORE ET
- Bir fotoğrafı 4 bölümlük bir bulmacaya dönüştür
- Fotoğraf telefonunda kalır
- Arkadaşına bağlantı gönder ve ona meydan oku

HER HAFTA ETKİNLİKLER
- Haftanın Şaheseri: her gün yeni bir parça
- Günlük bulmaca: herkese aynı tahta, sonucunu paylaş
- Yarışlar ve sezon kartı
- Game Center liderlik tabloları ve başarılar

İSTEDİĞİN GİBİ OYNA
- Kahve molasına uygun kısa bölümler
- Bölümler çevrimdışı oynanabilir
- Her kir türü için ayrı desenli renk körlüğü modu

Bug Restorers ücretsiz oynanır. Oyunda, rastgele kart paketleri (olasılıklar oyunda gösterilir) dahil isteğe bağlı uygulama içi satın almalar ve reklamlar bulunur.

Gizlilik Politikası: https://<username>.github.io/privacy.html
Kullanım Koşulları: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

**Подписи скриншотов:**

1. Aç böcekler. Gizli şaheserler. (30)
2. Her böcek kendi yoluyla yer (27)
3. 125 ünlü tabloyu restore et (27)
4. Kendi sanat müzeni kur (22)
5. Eşsiz animasyonlu böcekler topla (32)
6. Fotoğrafını bulmacaya dönüştür (30)

### pl · Polski

| Поле | Текст | Длина |
|---|---|---|
| Name | Bug Restorers: Łamigłówka | 25 |
| Subtitle | Głodne robaczki, ukryte obrazy | 30 |
| Promotional text | Odnawiaj słynne obrazy z drużyną głodnych robaczków. Zbuduj własne muzeum, zbieraj robaczki z unikalnymi animacjami i zamień swoje zdjęcie w łamigłówkę. | 152 |
| Keywords | `muzeum,arcydzieło,malarstwo,renowacja,logiczne,galeria,sztuka,owady,puzzle,relaks` | 82 байт |
| Description | ниже | 1882 |
| What's New (1.0) | Witaj w Bug Restorers! 500 poziomów, 125 słynnych obrazów, własne muzeum i drużyna głodnych robaczków. Napisz do nas: <e-mail pomocy>. | 134 |

ASO: Łamigłówka в названии, puzzle и logiczne в ключах.

**Description:**
```
Głodne robaczki. Ukryte arcydzieła.

Słynne obrazy pokrywa mech, kurz, sadza i pleśń. Twoja drużyna maleńkich konserwatorów jest gotowa wszystko zjeść. Wybierz robaczka, dotknij brudu i patrz, jak z chrupnięciem zjada cały rząd. Każde oczyszczone pole odsłania piksel prawdziwego arcydzieła.

KAŻDY ROBACZEK JE PO SWOJEMU
- Mrówka: zjada rząd jednego koloru
- Kózka: zjada kolumnę
- Pszczoła: leci po przekątnych
- Gąsienica: pożera całą plamę naraz
- Skarabeusz: je na krzyż
Ładunków jest mało, więc liczy się każdy ruch. Znajdź najlepszą kolejność i zdobądź 3 gwiazdki.

ODNAWIAJ SŁYNNE OBRAZY
- 125 obrazów i 500 poziomów
- Van Gogh, Vermeer, Hokusai, Monet, Klimt, Rembrandt i wielu innych
- Krótka historia każdego obrazu

ZBUDUJ WŁASNE MUZEUM
- Każdy odnowiony obraz trafia do twojego muzeum
- 12 sal: od renesansu i drzeworytów japońskich po secesję
- Remontuj sale i przyjmuj zwiedzających

ZBIERAJ ROBACZKI
- 108 kart robaczków w sezonowych albumach
- Stroje z własnymi animacjami, śladami i dźwiękami chrupania
- Legendarne stroje z własną ucztą
- Duże nagrody za ukończone zestawy

ODNÓW SWOJE ZDJĘCIE
- Zamień zdjęcie w łamigłówkę z 4 poziomów
- Zdjęcie zostaje na twoim telefonie
- Wyślij znajomemu link i rzuć mu wyzwanie

WYDARZENIA CO TYDZIEŃ
- Arcydzieło tygodnia: nowy fragment każdego dnia
- Codzienna łamigłówka: ta sama plansza dla wszystkich, udostępnij wynik
- Wyścigi i przepustka sezonowa
- Rankingi i osiągnięcia Game Center

GRAJ PO SWOJEMU
- Krótkie poziomy, idealne na przerwę
- Poziomy działają offline
- Tryb dla daltonistów: każdy rodzaj brudu ma własny wzór

Bug Restorers jest darmowa. Gra zawiera opcjonalne zakupy w aplikacji, w tym losowe paczki kart (szanse są pokazane w grze), oraz reklamy.

Polityka prywatności: https://<username>.github.io/privacy.html
Warunki korzystania: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

**Подписи скриншотов:**

1. Głodne robaczki. Ukryte arcydzieła. (35)
2. Każdy robaczek je po swojemu (28)
3. Odnów 125 słynnych obrazów (26)
4. Zbuduj własne muzeum sztuki (27)
5. Robaczki z unikalnymi animacjami (32)
6. Zamień swoje zdjęcie w łamigłówkę (33)

### nl-NL · Nederlands

| Поле | Текст | Длина |
|---|---|---|
| Name | Bug Restorers: Kunstpuzzel | 26 |
| Subtitle | Hongerige kevers, schilderijen | 30 |
| Promotional text | Restaureer beroemde schilderijen met een team hongerige kevers. Bouw je eigen museum, verzamel kevers met unieke animaties en maak van je eigen foto een puzzel. | 160 |
| Keywords | `museum,meesterwerk,restauratie,logica,breinbreker,galerij,insecten,ontspannen,pixel,verzamelen` | 94 байт |
| Description | ниже | 2001 |
| What's New (1.0) | Welkom bij Bug Restorers! 500 levels, 125 beroemde schilderijen, je eigen museum en een team hongerige kevers. Laat ons weten wat je ervan vindt: <support-e-mail>. | 163 |

ASO: Breinbreker и puzzel (в названии) — основные запросы; meesterwerk, museum — тема.

**Description:**
```
Hongerige kevers. Verborgen meesterwerken.

Beroemde schilderijen zitten onder het mos, stof, roet en schimmel. Jouw team van piepkleine restaurateurs eet het allemaal op. Kies een kever, tik op het vuil en kijk hoe hij met een heerlijke knaps een hele rij opeet. Elk schoon vakje onthult een pixel van een echt meesterwerk.

ELKE KEVER EET OP ZIJN EIGEN MANIER
- Mier: eet een rij van één kleur
- Boktor: eet een kolom
- Bij: vliegt langs de diagonalen
- Rups: verslindt een hele vlek in één keer
- Scarabee: eet in een kruis
Je ladingen zijn beperkt, dus elke zet telt. Vind de slimste volgorde en verdien 3 sterren.

RESTAUREER BEROEMDE SCHILDERIJEN
- 125 schilderijen en 500 levels
- Van Gogh, Vermeer, Rembrandt, Bruegel, Hokusai, Monet en meer
- Bij elk schilderij een kort verhaal

BOUW JE EIGEN MUSEUM
- Elk gerestaureerd schilderij hangt in jouw museum
- 12 zalen, van de renaissance en de Gouden Eeuw tot art nouveau
- Knap de zalen op en verwelkom bezoekers

VERZAMEL KEVERS
- 108 keverkaarten in seizoensalbums
- Outfits met eigen animaties, sporen en knapgeluiden
- Legendarische outfits met hun eigen feestmaal
- Grote beloningen voor complete sets

RESTAUREER JE EIGEN FOTO
- Maak van een foto een puzzel van 4 levels
- De foto blijft op je telefoon
- Stuur een vriend een link en daag hem of haar uit

ELKE WEEK EVENEMENTEN
- Meesterwerk van de week: elke dag een nieuw fragment
- Dagelijkse puzzel: hetzelfde bord voor iedereen, deel je resultaat
- Races en een seizoenspas
- Game Center-ranglijsten en -prestaties

SPEEL OP JOUW MANIER
- Korte levels, perfect voor een koffiepauze
- Levels zijn offline te spelen
- Kleurenblindmodus met een eigen patroon voor elk soort vuil

Bug Restorers is gratis te spelen. Het spel bevat optionele in-app-aankopen, waaronder willekeurige kaartpakketten (de kansen staan in het spel), en advertenties.

Privacybeleid: https://<username>.github.io/privacy.html
Gebruiksvoorwaarden: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

**Подписи скриншотов:**

1. Hongerige kevers. Verborgen kunst. (34)
2. Elke kever eet op zijn eigen manier (35)
3. Restaureer 125 beroemde schilderijen (36)
4. Bouw je eigen kunstmuseum (25)
5. Kevers met unieke animaties (27)
6. Maak van je foto een puzzel (27)

### sv · Svenska

| Поле | Текст | Длина |
|---|---|---|
| Name | Bug Restorers: Konstpussel | 26 |
| Subtitle | Hungriga kryp, dolda tavlor | 27 |
| Promotional text | Restaurera berömda målningar med ett gäng hungriga kryp. Bygg ditt eget museum, samla kryp med unika animationer och gör om ditt eget foto till ett pussel. | 155 |
| Keywords | `museum,målningar,mästerverk,restaurering,logik,hjärngympa,galleri,insekter,avkoppling,pixel` | 94 байт |
| Description | ниже | 1911 |
| What's New (1.0) | Välkommen till Bug Restorers! 500 nivåer, 125 berömda målningar, ditt eget museum och ett gäng hungriga kryp. Berätta vad du tycker: <support-e-post>. | 150 |

ASO: Hjärngympa, logik, pussel (в названии); målningar, mästerverk — тема.

**Description:**
```
Hungriga kryp. Dolda mästerverk.

Berömda målningar ligger begravda under mossa, damm, sot och mögel. Ditt team av pyttesmå restauratörer är redo att äta upp allt. Välj ett kryp, tryck på smutsen och se det knapra i sig en hel rad i ett enda skönt knaprande. Varje ren ruta avslöjar en pixel av ett riktigt mästerverk.

VARJE KRYP ÄTER PÅ SITT SÄTT
- Myra: äter en rad i en färg
- Långhorning: äter en kolumn
- Bi: flyger längs diagonalerna
- Larv: slukar en hel fläck på en gång
- Skarabé: äter i kors
Laddningarna är begränsade, så varje drag räknas. Hitta den smartaste ordningen och ta 3 stjärnor.

RESTAURERA BERÖMDA MÅLNINGAR
- 125 målningar och 500 nivåer
- Van Gogh, Vermeer, Hokusai, Monet, Klimt, Rembrandt med flera
- En kort berättelse bakom varje målning

BYGG DITT EGET MUSEUM
- Varje restaurerad målning hänger i ditt museum
- 12 salar, från renässansen och japanska träsnitt till jugend
- Renovera salarna och välkomna besökare

SAMLA KRYP
- 108 krypkort i säsongsalbum
- Dräkter med egna animationer, spår och knaprande ljud
- Legendariska dräkter med en egen festmåltid
- Stora belöningar för kompletta set

RESTAURERA DITT EGET FOTO
- Gör om ett foto till ett pussel med 4 nivåer
- Fotot stannar i din telefon
- Skicka en länk till en vän och utmana hen

EVENT VARJE VECKA
- Veckans mästerverk: ett nytt fragment varje dag
- Dagens pussel: samma bräde för alla, dela ditt resultat
- Lopp och säsongspass
- Topplistor och prestationer i Game Center

SPELA PÅ DITT SÄTT
- Korta nivåer, perfekta för en fikapaus
- Nivåerna går att spela offline
- Färgblindläge med ett eget mönster för varje sorts smuts

Bug Restorers är gratis att spela. Spelet innehåller valfria köp i appen, bland annat slumpmässiga kortpaket (oddsen visas i spelet), och reklam.

Integritetspolicy: https://<username>.github.io/privacy.html
Användarvillkor: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

**Подписи скриншотов:**

1. Hungriga kryp. Dolda mästerverk. (32)
2. Varje kryp äter på sitt sätt (28)
3. Restaurera 125 berömda målningar (32)
4. Bygg ditt eget konstmuseum (26)
5. Samla kryp med unika animationer (32)
6. Gör om ditt foto till ett pussel (32)

### id · Bahasa Indonesia

| Поле | Текст | Длина |
|---|---|---|
| Name | Bug Restorers: Puzzle Seni | 26 |
| Subtitle | Serangga lapar, lukisan indah | 29 |
| Promotional text | Pulihkan lukisan terkenal bersama pasukan serangga lapar. Bangun museummu sendiri, koleksi serangga dengan animasi unik, dan ubah fotomu menjadi teka-teki. | 155 |
| Keywords | `museum,mahakarya,restorasi,teka-teki,asah,otak,logika,galeri,kumbang,santai,piksel,koleksi` | 90 байт |
| Description | ниже | 2001 |
| What's New (1.0) | Selamat datang di Bug Restorers! 500 level, 125 lukisan terkenal, museummu sendiri, dan pasukan serangga lapar. Kirim pendapatmu: <email dukungan>. | 147 |

ASO: Asah otak и teka-teki — главные жанровые запросы в Индонезии.

**Description:**
```
Serangga lapar. Mahakarya tersembunyi.

Lukisan-lukisan terkenal tertutup lumut, debu, jelaga, dan jamur. Tim restorator mungilmu siap memakan semuanya. Pilih serangga, ketuk kotorannya, dan lihat ia melahap satu baris penuh dengan renyah. Setiap kotak yang bersih membuka satu piksel dari mahakarya asli.

SETIAP SERANGGA PUNYA CARA MAKAN SENDIRI
- Semut: memakan satu baris berwarna sama
- Kumbang sungut panjang: memakan satu kolom
- Lebah: terbang menyusuri diagonal
- Ulat: melahap satu noda utuh sekaligus
- Skarab: makan membentuk tanda tambah
Jatah langkah terbatas, jadi setiap langkah berarti. Temukan urutan paling cerdas dan raih 3 bintang.

PULIHKAN LUKISAN TERKENAL
- 125 lukisan dan 500 level
- Van Gogh, Vermeer, Hokusai, Monet, Klimt, Rembrandt, dan banyak lagi
- Kisah singkat di balik setiap lukisan

BANGUN MUSEUMMU SENDIRI
- Setiap lukisan yang dipulihkan dipajang di museummu
- 12 aula, dari Renaisans dan seni Islam hingga Art Nouveau
- Renovasi aula dan sambut para pengunjung

KOLEKSI SERANGGA
- 108 kartu serangga di album musiman
- Kostum dengan animasi, jejak, dan suara kunyah sendiri
- Kostum legendaris dengan efek pesta khusus
- Hadiah besar untuk set yang lengkap

PULIHKAN FOTOMU SENDIRI
- Ubah foto menjadi teka-teki 4 level
- Foto tetap tersimpan di ponselmu
- Kirim tautan ke teman dan tantang mereka

ACARA SETIAP MINGGU
- Mahakarya Minggu Ini: fragmen baru setiap hari
- Teka-teki harian: papan yang sama untuk semua, bagikan hasilmu
- Balapan dan season pass
- Papan peringkat dan pencapaian Game Center

MAIN SESUKAMU
- Level singkat, pas untuk rehat sejenak
- Level bisa dimainkan offline
- Mode buta warna dengan pola berbeda untuk tiap jenis kotoran

Bug Restorers gratis dimainkan. Game ini berisi pembelian dalam aplikasi opsional, termasuk paket kartu acak (peluangnya ditampilkan dalam game), dan iklan.

Kebijakan Privasi: https://<username>.github.io/privacy.html
Ketentuan Penggunaan: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

**Подписи скриншотов:**

1. Serangga lapar. Mahakarya tersembunyi. (38)
2. Tiap serangga punya cara makan sendiri (38)
3. Pulihkan 125 lukisan terkenal (29)
4. Bangun museum senimu sendiri (28)
5. Koleksi serangga beranimasi unik (32)
6. Ubah fotomu menjadi teka-teki (29)

### th · ไทย

| Поле | Текст | Длина |
|---|---|---|
| Name | Bug Restorers: พัซเซิลภาพวาด | 28 |
| Subtitle | แมลงหิวโหยชุบชีวิตภาพวาดดัง | 27 |
| Promotional text | บูรณะภาพวาดชื่อดังไปกับทีมแมลงจอมหิว สร้างพิพิธภัณฑ์ของคุณเอง สะสมแมลงที่มีแอนิเมชันไม่ซ้ำใคร และเปลี่ยนรูปถ่ายของคุณให้เป็นปริศนา | 130 |
| Keywords | `ปริศนา,ฝึกสมอง,ศิลปะ,จิ๊กซอว์,บูรณะ` | 97 байт |
| Description | ниже | 1771 |
| What's New (1.0) | ยินดีต้อนรับสู่ Bug Restorers! 500 ด่าน ภาพวาดชื่อดัง 125 ภาพ พิพิธภัณฑ์ของคุณเอง และทีมแมลงจอมหิว บอกความเห็นของคุณได้ที่: <อีเมลฝ่ายสนับสนุน> | 143 |

ASO: Тайский = 3 байта на символ: поместилось 5 слов (ปริศนา, ฝึกสมอง, ศิลปะ, จิ๊กซอว์, บูรณะ).

**Description:**
```
แมลงจอมหิว ผลงานชิ้นเอกที่ซ่อนอยู่

ภาพวาดชื่อดังถูกปกคลุมด้วยตะไคร่ ฝุ่น เขม่า และเชื้อรา ทีมนักบูรณะตัวจิ๋วของคุณพร้อมจะกินทั้งหมด เลือกแมลง แตะที่คราบสกปรก แล้วดูมันกินหมดทั้งแถวในคำเดียวแบบกรุบกรอบ ทุกช่องที่สะอาดจะเผยพิกเซลของผลงานชิ้นเอกตัวจริง

แมลงแต่ละตัวกินไม่เหมือนกัน
- มด: กินทั้งแถวที่เป็นสีเดียวกัน
- ด้วงหนวดยาว: กินทั้งคอลัมน์
- ผึ้ง: บินกินตามแนวทแยง
- หนอนผีเสื้อ: กินคราบทั้งผืนในครั้งเดียว
- ด้วงสคารับ: กินเป็นรูปกากบาท
จำนวนครั้งมีจำกัด ทุกการเดินจึงสำคัญ หาลำดับที่ฉลาดที่สุดแล้วคว้า 3 ดาว

บูรณะภาพวาดชื่อดัง
- ภาพวาด 125 ภาพ และ 500 ด่าน
- แวนโก๊ะ เวร์เมร์ โฮคุไซ โมเนต์ คลิมต์ แรมบรันต์ และอีกมากมาย
- เรื่องเล่าสั้นๆ เบื้องหลังภาพวาดทุกภาพ

สร้างพิพิธภัณฑ์ของคุณเอง
- ภาพวาดที่บูรณะแล้วทุกภาพจะถูกแขวนในพิพิธภัณฑ์ของคุณ
- 12 ห้องจัดแสดง ตั้งแต่ยุคเรอเนซองส์และภาพพิมพ์ญี่ปุ่นไปจนถึงอาร์ตนูโว
- ปรับปรุงห้องจัดแสดงและต้อนรับผู้เข้าชม

สะสมแมลง
- การ์ดแมลง 108 ใบในอัลบั้มประจำซีซัน
- ชุดแต่งกายที่มีแอนิเมชัน รอยทาง และเสียงกินเป็นของตัวเอง
- ชุดระดับตำนานพร้อมเอฟเฟกต์งานเลี้ยงเฉพาะตัว
- รางวัลใหญ่เมื่อสะสมครบชุด

บูรณะรูปถ่ายของคุณเอง
- เปลี่ยนรูปถ่ายให้เป็นปริศนา 4 ด่าน
- รูปถ่ายอยู่ในโทรศัพท์ของคุณเท่านั้น
- ส่งลิงก์ท้าเพื่อนให้ทำคะแนนชนะคุณ

กิจกรรมทุกสัปดาห์
- ผลงานชิ้นเอกประจำสัปดาห์: ชิ้นส่วนใหม่ทุกวัน
- ปริศนารายวัน: กระดานเดียวกันสำหรับทุกคน แชร์ผลของคุณได้
- การแข่งขันและพาสประจำซีซัน
- กระดานผู้นำและความสำเร็จใน Game Center

เล่นในแบบของคุณ
- ด่านสั้นๆ เหมาะกับช่วงพักเบรก
- เล่นด่านได้แบบออฟไลน์
- โหมดสำหรับผู้มีภาวะตาบอดสี คราบแต่ละชนิดมีลวดลายของตัวเอง

Bug Restorers เล่นได้ฟรี มีการซื้อภายในแอปที่ไม่บังคับ รวมถึงแพ็กการ์ดแบบสุ่ม (แสดงโอกาสที่จะได้รับในเกม) และมีโฆษณา

นโยบายความเป็นส่วนตัว: https://<username>.github.io/privacy.html
ข้อกำหนดการใช้งาน: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

**Подписи скриншотов:**

1. แมลงจอมหิว ผลงานชิ้นเอกที่ซ่อนอยู่ (34)
2. แมลงแต่ละตัวกินไม่เหมือนกัน (27)
3. บูรณะภาพวาดชื่อดัง 125 ภาพ (26)
4. สร้างพิพิธภัณฑ์ศิลปะของคุณเอง (29)
5. สะสมแมลงที่มีแอนิเมชันไม่ซ้ำใคร (31)
6. เปลี่ยนรูปถ่ายของคุณเป็นปริศนา (30)

### vi · Tiếng Việt

| Поле | Текст | Длина |
|---|---|---|
| Name | Bug Restorers: Xếp Hình Tranh | 29 |
| Subtitle | Bọ háu ăn, danh họa ẩn giấu | 27 |
| Promotional text | Phục chế những bức tranh nổi tiếng cùng đội bọ háu ăn. Xây bảo tàng của riêng bạn, sưu tập bọ với hoạt ảnh độc đáo và biến ảnh của bạn thành câu đố. | 148 |
| Keywords | `bảo tàng,logic,giải đố,trí tuệ,phục chế,côn trùng,nghệ thuật,thư giãn` | 92 байт |
| Description | ниже | 1946 |
| What's New (1.0) | Chào mừng đến với Bug Restorers! 500 màn chơi, 125 bức tranh nổi tiếng, bảo tàng của riêng bạn và đội bọ háu ăn. Góp ý cho chúng tôi: <email hỗ trợ>. | 149 |

ASO: Вьетнамские слова — слоги через пробел; пробелы только внутри фраз, вокруг запятых их нет.

**Description:**
```
Bọ háu ăn. Kiệt tác ẩn giấu.

Những bức tranh nổi tiếng bị phủ kín bởi rêu, bụi, muội và nấm mốc. Đội thợ phục chế tí hon của bạn sẵn sàng ăn sạch tất cả. Chọn một chú bọ, chạm vào vết bẩn và xem nó ăn rộp rộp cả một hàng. Mỗi ô sạch sẽ hé lộ một điểm ảnh của kiệt tác thật.

MỖI CHÚ BỌ ĂN MỘT KIỂU
- Kiến: ăn một hàng cùng màu
- Xén tóc: ăn một cột
- Ong: bay dọc theo đường chéo
- Sâu bướm: nuốt trọn cả một mảng bẩn
- Bọ hung: ăn theo hình chữ thập
Số lượt có hạn nên mỗi nước đi đều quan trọng. Tìm thứ tự thông minh nhất và giành 3 sao.

PHỤC CHẾ TRANH NỔI TIẾNG
- 125 bức tranh và 500 màn chơi
- Van Gogh, Vermeer, Hokusai, Monet, Klimt, Rembrandt và nhiều họa sĩ khác
- Một câu chuyện ngắn sau mỗi bức tranh

XÂY BẢO TÀNG CỦA RIÊNG BẠN
- Mỗi bức tranh đã phục chế được treo trong bảo tàng của bạn
- 12 phòng trưng bày, từ Phục Hưng, tranh khắc Nhật Bản đến Art Nouveau
- Sửa sang các phòng và đón khách tham quan

SƯU TẬP BỌ
- 108 thẻ bọ trong các album theo mùa
- Trang phục có hoạt ảnh, vệt di chuyển và tiếng nhai riêng
- Trang phục huyền thoại với hiệu ứng tiệc riêng
- Phần thưởng lớn khi hoàn thành bộ sưu tập

PHỤC CHẾ ẢNH CỦA CHÍNH BẠN
- Biến một bức ảnh thành câu đố 4 màn
- Ảnh luôn ở trên điện thoại của bạn
- Gửi đường link để thách đấu bạn bè

SỰ KIỆN MỖI TUẦN
- Kiệt tác của tuần: mỗi ngày một mảnh mới
- Câu đố hằng ngày: cùng một bàn chơi cho mọi người, chia sẻ kết quả
- Đua tốc độ và thẻ mùa
- Bảng xếp hạng và thành tích Game Center

CHƠI THEO CÁCH CỦA BẠN
- Màn chơi ngắn, vừa vặn cho giờ giải lao
- Có thể chơi các màn ngoại tuyến
- Chế độ cho người mù màu với họa tiết riêng cho từng loại vết bẩn

Bug Restorers miễn phí. Trò chơi có các giao dịch mua trong ứng dụng không bắt buộc, bao gồm gói thẻ ngẫu nhiên (tỉ lệ được hiển thị trong trò chơi), và quảng cáo.

Chính sách quyền riêng tư: https://<username>.github.io/privacy.html
Điều khoản sử dụng: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

**Подписи скриншотов:**

1. Bọ háu ăn. Kiệt tác ẩn giấu. (28)
2. Mỗi chú bọ ăn một kiểu (22)
3. Phục chế 125 bức tranh nổi tiếng (32)
4. Xây bảo tàng nghệ thuật của bạn (31)
5. Sưu tập bọ với hoạt ảnh độc đáo (31)
6. Biến ảnh của bạn thành câu đố (29)

### uk · Українська

| Поле | Текст | Длина |
|---|---|---|
| Name | Bug Restorers: арт-пазл | 23 |
| Subtitle | Голодні жуки, сховані шедеври | 29 |
| Promotional text | Реставруй знамениті картини разом із загоном голодних жуків. Створи власний музей, колекціонуй жуків з унікальними анімаціями й перетвори своє фото на головоломку. | 163 |
| Keywords | `музей,картини,реставрація,головоломка,логіка,галерея` | 99 байт |
| Description | ниже | 1868 |
| What's New (1.0) | Ласкаво просимо до Bug Restorers! 500 рівнів, 125 знаменитих картин, власний музей і загін голодних жуків. Пиши нам: <email підтримки>. | 135 |

ASO: Кириллица = 2 байта: музей, картини, реставрація, головоломка, логіка, галерея.

**Description:**
```
Голодні жуки. Сховані шедеври.

Знамениті картини вкриті мохом, пилом, сажею та пліснявою. Твоя команда крихітних реставраторів готова все це з'їсти. Обери жука, торкнися бруду й дивись, як він із хрускотом з'їдає цілий ряд. Кожна очищена клітинка відкриває піксель справжнього шедевра.

У КОЖНОГО ЖУКА СВІЙ СПОСІБ
- Мураха: з'їдає ряд одного кольору
- Вусач: з'їдає стовпчик
- Бджола: летить по діагоналях
- Гусінь: з'їдає цілу пляму бруду одразу
- Скарабей: їсть хрестом
Зарядів мало, тож важить кожен хід. Знайди найкращий порядок і здобудь 3 зірки.

РЕСТАВРУЙ ЗНАМЕНИТІ КАРТИНИ
- 125 картин і 500 рівнів
- Ван Гог, Вермеєр, Хокусай, Моне, Клімт, Рембрандт та інші
- Коротка історія про кожну картину

СТВОРИ ВЛАСНИЙ МУЗЕЙ
- Кожна відреставрована картина висить у твоєму музеї
- 12 залів: від Відродження та японської гравюри до ар-нуво
- Ремонтуй зали й зустрічай відвідувачів

КОЛЕКЦІОНУЙ ЖУКІВ
- 108 карток жуків у сезонних альбомах
- Вбрання з власними анімаціями, слідами та звуками хрускоту
- Легендарне вбрання з власним святковим «Бенкетом»
- Великі нагороди за зібрані сети

ВІДРЕСТАВРУЙ СВОЄ ФОТО
- Перетвори фото на головоломку з 4 рівнів
- Фото залишається на телефоні
- Надішли другові посилання-виклик і порівняйте результати

ІВЕНТИ ЩОТИЖНЯ
- «Шедевр тижня»: новий фрагмент щодня
- Щоденна головоломка: одне поле для всіх, ділися результатом
- Перегони та сезонна доріжка
- Таблиці рекордів і досягнення Game Center

ГРАЙ ПО-СВОЄМУ
- Короткі рівні для перерви на каву
- Рівні можна проходити без інтернету
- Режим для людей з дальтонізмом: у кожного бруду свій візерунок

Гра безкоштовна. Є необов'язкові вбудовані покупки, зокрема паки з випадковими картками (шанси показано в грі), і реклама.

Політика конфіденційності: https://<username>.github.io/privacy.html
Умови використання: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

**Подписи скриншотов:**

1. Голодні жуки. Сховані шедеври. (30)
2. У кожного жука свій спосіб (26)
3. Відреставруй 125 знаменитих картин (34)
4. Створи власний музей (20)
5. Жуки з унікальними анімаціями (29)
6. Перетвори своє фото на головоломку (34)

### ar-SA · العربية

| Поле | Текст | Длина |
|---|---|---|
| Name | Bug Restorers: ألغاز فنية | 25 |
| Subtitle | حشرات جائعة ولوحات مخفية | 24 |
| Promotional text | رمّم لوحات شهيرة مع فريق من الحشرات الجائعة. ابنِ متحفك الخاص، واجمع حشرات بحركات فريدة، وحوّل صورتك إلى لغز. | 109 |
| Keywords | `متحف,رسم,ترميم,ذكاء,منطق,معرض,خنفساء,تحفة,فن,بكسل` | 89 байт |
| Description | ниже | 1586 |
| What's New (1.0) | مرحبًا بك في Bug Restorers! ‏500 مرحلة و125 لوحة شهيرة ومتحفك الخاص وفريق من الحشرات الجائعة. شاركنا رأيك: <بريد الدعم>. | 120 |

ASO: Арабский = 2 байта: متحف, ترميم, ذكاء, منطق, تحفة — тема и жанр.

**Description:**
```
حشرات جائعة. روائع مخفية.

لوحات شهيرة مغطاة بالطحالب والغبار والسخام والعفن. فريقك من المرممين الصغار جاهز لأكل كل ذلك. اختر حشرة، والمس الأوساخ، وشاهدها تقضم صفًا كاملًا بقرمشة ممتعة. كل خانة نظيفة تكشف بكسلًا من تحفة فنية حقيقية.

لكل حشرة طريقتها في الأكل
- النملة: تأكل صفًا من لون واحد
- الخنفساء طويلة القرون: تأكل عمودًا
- النحلة: تطير على طول الأقطار
- اليرقة: تلتهم بقعة كاملة دفعة واحدة
- الجعل: يأكل على شكل علامة +
عدد المحاولات محدود، لذا كل حركة مهمة. اعثر على أذكى ترتيب واحصل على 3 نجوم.

رمّم لوحات شهيرة
- 125 لوحة و500 مرحلة
- فان جوخ وفيرمير وهوكوساي ومونيه وكليمت ورامبرانت وغيرهم
- قصة قصيرة وراء كل لوحة

ابنِ متحفك الخاص
- كل لوحة ترممها تُعلّق في متحفك
- 12 قاعة، من عصر النهضة والفن الإسلامي إلى الآرت نوفو
- جدّد القاعات واستقبل الزوار

اجمع الحشرات
- 108 بطاقات حشرات في ألبومات موسمية
- أزياء بحركات وآثار وأصوات قرمشة خاصة بها
- أزياء أسطورية مع احتفال وليمة خاص
- جوائز كبيرة عند إكمال المجموعات

رمّم صورتك الخاصة
- حوّل صورة إلى لغز من 4 مراحل
- تبقى الصورة على هاتفك
- أرسل رابطًا إلى صديق وتحدَّه

فعاليات كل أسبوع
- تحفة الأسبوع: جزء جديد كل يوم
- لغز يومي: اللوحة نفسها للجميع، وشارك نتيجتك
- سباقات وتذكرة موسمية
- لوحات صدارة وإنجازات Game Center

العب على طريقتك
- مراحل قصيرة تناسب استراحة القهوة
- يمكن لعب المراحل دون اتصال
- وضع لعمى الألوان بنقش مختلف لكل نوع من الأوساخ

Bug Restorers مجانية. تتضمن عمليات شراء اختيارية داخل التطبيق، منها حزم بطاقات عشوائية (تظهر الاحتمالات داخل اللعبة)، وإعلانات.

سياسة الخصوصية: https://<username>.github.io/privacy.html
شروط الاستخدام: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

**Подписи скриншотов:**

1. حشرات جائعة. روائع مخفية. (25)
2. لكل حشرة طريقتها في الأكل (25)
3. رمّم 125 لوحة شهيرة (19)
4. ابنِ متحفك الفني الخاص (22)
5. اجمع حشرات بحركات فريدة (23)
6. حوّل صورتك إلى لغز (18)
