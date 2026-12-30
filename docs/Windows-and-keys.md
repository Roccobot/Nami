# Finestre, apertura dei file e tasto Invio

Il comportamento che il titolare vuole per Nami per macOS: una finestra sola, riusata per ogni file
aperto, che torna dov'era e adatta l'immagine mentre cambia misura. Ogni voce ha una sigla del blocco
`Approdo`, dove vive nel codice e i criteri con cui si collauda. Seguono lo scorrimento sull'immagine,
lo sfondo del visualizzatore, le impostazioni e l'anteprima dal Finder.

## Approdo-01: una finestra sola, riusata per ogni file

**Nel codice**: `ExternalOpen.swift`.

**Come funziona**:

- Nami ha una sola istanza e, salvo una scelta diversa dell'utente, una sola finestra.
- Una finestra nuova si apre solo in due modi: la voce `Nuova finestra` (`New Window`) con `⌘N` nel
  menu File, e la stessa voce nel menu dell'icona nel Dock. La sua misura la decide Approdo-06.
- Un file o una cartella aperti dall'esterno (doppio clic nel Finder, `⌘O` o `⌘↓` nel Finder,
  trascinamento sull'icona nel Dock, `Apri...`) si aprono nella finestra già sullo schermo, senza
  cambiarne misura né posizione: l'immagine si adatta alla finestra. `Apri...` accetta immagini,
  video e cartelle, anche più di uno per volta.
- Con più finestre aperte si usa l'**ultima usata**, cioè quella in primo piano o l'ultima attiva
  prima di passare a un'altra app.
- **Dentro la finestra, `Crea schede al volo` decide dove va il file**. È attiva di serie.
  - **Attiva**: ogni file aperto dall'esterno si apre in una scheda nuova della finestra, come con
    `⌘T`.
  - **Disattivata**: il file sostituisce quello mostrato nella scheda attiva, o nel riquadro attivo
    se la scheda è divisa, senza schede nuove.
  - In tutti e due i casi `⌘T` apre comunque una scheda nuova.
- **Le schede ci sono sempre**, anche con `Nascondi automaticamente la barra degli strumenti`:
  quell'impostazione nasconde la barra delle schede, non le schede (Approdo-07).
- Senza finestre aperte (app nel Dock senza finestre) se ne apre una, nella posizione dell'ultima
  chiusa (Approdo-02).

**Collaudo**: con una finestra grande un quarto dello schermo in alto a sinistra, il doppio clic su
un'immagine nel Finder la mostra in quella finestra, che non si sposta e non cambia misura, in una
scheda nuova; con `Crea schede al volo` disattivata, la stessa prova sostituisce l'immagine nella
scheda attiva; con due finestre, l'immagine va in quella usata per ultima; `⌘N` e il menu dell'icona
nel Dock aprono una finestra nuova. Le stesse prove danno lo stesso esito con la barra degli
strumenti nascosta automaticamente.

## Approdo-02: all'avvio una finestra, dov'era

**Nel codice**: `WindowPlacement.swift` e `WindowController.swift`.

**Come funziona**:

- All'avvio c'è sempre una sola finestra, anche se alla chiusura ce n'erano di più.
- È nella posizione e nella misura dell'ultima finestra usata, com'era al momento della chiusura
  dell'app o dell'ultima finestra.
- Se quella posizione non è più su uno schermo collegato (monitor staccato), la finestra si apre
  sullo schermo principale, con la stessa misura quando ci sta.
- Fa eccezione il riavvio che Nami propone dopo il cambio di lingua (`⌃⌘L`, poi `Riavvia l'app`):
  la finestra usata per ultima torna con tutte le sue schede, ognuna sul suo file o sulla sua
  cartella (`Common/Relaunch.swift`).

**Collaudo**: con due finestre aperte, usare per ultima quella in basso a destra e uscire con `⌘Q`;
alla riapertura c'è una finestra sola, in basso a destra e della stessa misura.

## Approdo-03: l'immagine si adatta alla finestra mentre la ridimensioni

**Nel codice**: `Views/LargeImageFit.swift`.

**Come funziona**:

- Quando l'immagine è adattata alla finestra, a ogni movimento del bordo, pixel per pixel, si
  riadatta subito, senza aspettare che il trascinamento finisca. Vale anche per i video.
- Se l'utente ha scelto un ingrandimento a mano (per esempio il 100%), quell'ingrandimento resta, e
  l'immagine si ricentra.

**Collaudo**: aperta un'immagine adattata, trascinare lentamente l'angolo della finestra: l'immagine
cambia misura insieme alla finestra, senza scatti né ritardi visibili, anche con una foto grande.

## Approdo-04: Invio per confermare e navigare

**Nel codice**: `ViewControllerExtension/KeyShortcut.swift` (`isEnterKeyToOpen`, `isOpenKey`).

**Come funziona**:

- In Impostazioni, scheda Azioni, `Tasto Invio:` offre `Rinomina` (di serie, il comportamento di
  FlowVision) e `Apri / Chiudi`. Con `Apri / Chiudi` Invio apre l'immagine selezionata e la
  richiude, come lo Spazio; su un video lo chiude, dove lo Spazio lo mette in pausa.
- `⌘⏎` fa sempre quello che Invio fa con `Apri / Chiudi`, qualunque sia la scelta. Vale anche
  l'Invio del tastierino numerico.
- I tasti valgono nella finestra del browser che li riceve: in quella di conversione `⌘⏎` avvia la
  conversione.

**Collaudo**: con `Rinomina`, selezionare un'immagine nella griglia: `⌘⏎` la apre a tutta finestra e
`⌘⏎` torna alla griglia; Invio da solo apre la finestra che rinomina. Lo stesso con un video.

## Approdo-05: più file aperti insieme

**Nel codice**: `ExternalOpen.swift`.

**Come funziona**: `Quando apri più file insieme` (`When opening multiple files`), un menu a tendina,
vale per ogni modo di aprire più file insieme: trascinamento sull'icona nel Dock o sull'immagine
aperta, `⌘O` o `⌘↓` su una selezione nel Finder, doppio clic su un file di una selezione, `Apri...`.

| Scelta | Che cosa succede |
|---|---|
| `Cartella`, di serie | Si apre il primo file nella finestra di Approdo-01, e le frecce sfogliano la sua cartella. |
| `Selezione` | Si apre il primo file, e le frecce sfogliano solo i file aperti insieme, nell'ordine della griglia. |
| `Più schede` | Ogni file si apre in una scheda della finestra usata per ultima, ad app aperta come ad app chiusa; da 10 file in su prima compare la domanda `Vuoi davvero aprire %d schede?` (`Open %d tabs?`). |

`Più schede` vale anche con `Crea schede al volo` disattivata e con la barra degli strumenti nascosta
automaticamente.

**Collaudo**: con ognuna delle tre scelte, trascinare 3 immagini sull'icona nel Dock e poi aprirne
3 con `⌘O` dal Finder; con `Più schede` e 12 immagini compare la domanda, e annullando non si apre
niente. Le prove con `Più schede` si fanno ad app aperta e ad app chiusa.

## Approdo-06: la misura di una finestra nuova

**Nel codice**: `ExternalOpen.swift` e `WindowPlacement.swift`.

**Come funziona**: una finestra aperta con `Nuova finestra` (`⌘N` o menu dell'icona nel Dock)
compare in una delle due misure scelte da `Nuova finestra:` (`New window:`), un menu a tendina:

| Scelta | Che cosa succede |
|---|---|
| `70% dello schermo, centrata`, di serie | La finestra occupa il 70% della larghezza e dell'altezza dell'area utile dello schermo (senza barra dei menu e Dock), al centro. |
| `Massimizzata` | La finestra riempie l'area utile dello schermo, senza passare a tutto schermo. |

- Lo schermo è quello della finestra usata per ultima; senza finestre, lo schermo principale.
- La finestra nuova mostra quello che mostra all'avvio: la cartella iniziale o l'ultima aperta,
  secondo le impostazioni, anche quando c'è già un'altra finestra.
- L'impostazione vale solo per `Nuova finestra`. La finestra dell'avvio segue Approdo-02 e torna
  dov'era; un file aperto dall'esterno segue Approdo-01 e non crea finestre.

**Collaudo**: con ognuna delle due scelte, `⌘N` e poi `Nuova finestra` dal Dock aprono una finestra
della misura attesa sullo schermo della finestra attiva; riavviando l'app, la finestra dell'avvio
torna dove l'ultima usata era. Con una cartella iniziale scelta e una finestra aperta altrove, `⌘N`
mostra la cartella iniziale.

## Approdo-07: la barra delle schede si nasconde coi comandi

**Nel codice**: `TitleBarAutoHide.swift`.

**Come funziona**: con `Nascondi automaticamente la barra degli strumenti` la testata della finestra
(pulsanti della finestra, titolo, barra degli strumenti e barra delle schede) è un pezzo solo.

- Compare tutta insieme quando il puntatore arriva ai primi 40 punti in alto, resta finché il
  puntatore è sulla testata, schede comprese, e sparisce tutta insieme quando si allontana.
- Copre l'immagine e non la sposta. La barra delle schede è subito al suo posto, sotto la barra
  degli strumenti.
- Le altre schede della finestra seguono quella mostrata, così passando da una all'altra la testata
  non lampeggia.
- Con l'impostazione disattivata la testata resta quella di macOS, sempre visibile in finestra.

**Collaudo**: con due o più schede e un'immagine aperta, portare il puntatore in cima e poi
allontanarlo, in finestra e a tutto schermo: testata e schede compaiono e spariscono nello stesso
momento e l'immagine non si muove. Poi scegliere una scheda col clic e una con `⌃⇥`.

## Lo scorrimento sull'immagine: rotella, Magic Mouse e trackpad

**Nel codice**: le regole in `Common/LargeImageZoom.swift` (mouse) e `Common/LargeImagePan.swift`
(trackpad e spostamento), il collegamento e le opzioni in `ViewControllerExtension/MouseScroll.swift`
e `TrackpadPan.swift`.

**Come funziona**: il modello è [Decent Image Viewer](https://github.com/Roccobot/userscripts#decent-image-viewer),
tranne che per le due dita sul trackpad.

- **Trackpad**: il pizzico ingrandisce e riduce. Due dita spostano un'immagine più grande della
  finestra e non ingrandiscono mai. Si cambia immagine con la strisciata di tre dita, o di due
  secondo l'opzione `Trackpad:`.
- **Magic Mouse**: su e giù ingrandiscono e riducono in modo continuo, inerzia compresa. Al 100%
  l'immagine resta ferma per un tratto della strisciata, così quella misura si raggiunge senza mira.
- **Rotella**: ogni scatto è un passo di circa il 10%, istantaneo, su percentuali tonde; il 100%
  non è mai saltato.
- Lo zoom tiene fermo il punto sotto il puntatore. L'immagine che sta tutta nella finestra resta al
  centro, quella più grande non lascia vuoti ai bordi.
- Con un tasto del mouse premuto, o con `⌘`, ogni dispositivo ingrandisce e riduce.
- Sui video lo scorrimento non fa zoom.

**Le opzioni** (Impostazioni, scheda Azioni), tutte e due disattivate di serie:

- `Magic Mouse:` `Usa lo scorrimento touch per sfogliare le immagini`, con la direzione. Con
  `← →` su e giù continuano a fare lo zoom; con `↑ ↓` si cambia immagine, una per strisciata.
- `Mouse a rotella:` `Sfoglia le immagini scorrendo su o giù`.
- **Quando su e giù cambiano immagine, un'immagine ingrandita si sposta**: vale per la rotella con la
  sua opzione e per il Magic Mouse con `↑ ↓`, e serve per fumetti e schermate lunghe. Non c'è
  un'opzione a parte. Con la rotella conta l'altezza: un'immagine soltanto più larga della finestra
  lascia il posto alla successiva.

**Come si riconosce il dispositivo**: la rotella non dà a macOS le fasi del gesto; il trackpad le dà
insieme ai tocchi delle dita, il Magic Mouse le dà senza tocchi. È il metodo di Chrome.

**Collaudo**: da un'immagine intera al 74%, cinque scatti della rotella danno 80, 90, 100, 110 e
125%; col Magic Mouse la stessa immagine cresce seguendo il dito e si ferma al 100%; sul trackpad due
dita su un'immagine ingrandita la spostano e non ne cambiano la misura. Con le due opzioni attivate,
la prima immagine intera lascia il posto alla successiva e una ingrandita si sposta.

## Lo sfondo del visualizzatore

**Nel codice**: `SettingsViews/BackgroundOptions.swift` (le scelte, le tinte e le pillole),
`Views/LargeImageView.swift` (`determineBlackBg`), `Views/TransparencyBoards.swift` e
`Views/TransparencyChecker.swift` (la scacchiera).

**Come funziona**:

- In Impostazioni, scheda Vista, `Sfondo:` ha tre scelte per le immagini e tre per i video:
  `Vetro satinato`, `Colore uniforme` e `Vetro nelle finestre, colore uniforme a schermo intero`. Di
  serie le immagini hanno il vetro e i video il colore uniforme.
- Sotto le scelte c'è una fila di dieci pillole, dal grigio al 50% al nero, una fila per le immagini
  e una per i video. Le pillole sono attive solo se la scelta usa il colore uniforme; la tinta
  scelta si applica subito a ciò che è sullo schermo. Di serie è il nero.
- Le pillole sono pulsanti a scelta singola: con la navigazione da tastiera di macOS attiva, `⇥`
  arriva su quella scelta e le frecce passano alle altre; VoiceOver ne legge il nome.
- Quando un'immagine ha una parte trasparente o semitrasparente, anche di pochi pixel, la scacchiera
  prende il posto dello sfondo su tutta l'area visibile, oltre i bordi dell'immagine, come un solo
  piano che resta fermo durante lo zoom. Sul vetro ha l'opacità della scacchiera attorno alla tavola
  da disegno di un SVG (`surroundOpacity`), sul colore uniforme l'85% (`solidColorOpacity`).
- Un'immagine senza parti trasparenti tiene lo sfondo semplice, anche se il file ha un canale alfa.
- Un SVG o un file `.ai` ha la scacchiera piena sulla tavola da disegno e tenue attorno, su ogni
  sfondo. Un `.psd` è un'immagine come le altre: macOS ne dà la versione unita, senza le tavole.
- Attorno ai video non c'è scacchiera. Con una tinta diversa dal nero il lettore occupa solo lo
  spazio del video, perché i bordi che disegna da sé sono neri.

**Collaudo**: con un PNG trasparente aperto, passare da `Vetro satinato` a `Colore uniforme` e
toccare le pillole: la scacchiera copre tutta la finestra, tenue sul vetro e quasi piena sul colore,
e la tinta cambia subito. Una foto JPEG sulla stessa tinta non ha scacchiera.

## Il nome della tavola da disegno

**Nel codice**: `Views/ArtboardName.swift` (lettura del nome ed etichetta) e
`Views/TransparencyBoards.swift` (posizione).

**Come funziona**:

- Quando l'SVG dice il nome della sua tavola da disegno, il visualizzatore lo scrive fuori dalla
  tavola, sopra l'angolo in alto a sinistra. L'etichetta segue zoom e spostamento, ha sempre la
  stessa misura, non copre mai il disegno e non compare quando sopra la tavola non c'è spazio.
- Il nome è, nell'ordine: l'etichetta della prima pagina di Inkscape, il `<title>` della radice
  (dove lo scrivono Illustrator e Sketch), l'`aria-label` della radice, il suo `data-name` o `id`,
  che Illustrator prende dall'unico livello del disegno. Vale il primo che c'è.
- Un nome dato dal programma (`Artboard 1`, `Tavola da disegno 1`, `Livello_1`, `svg1`, `Senza
  titolo`) non è mostrato.
- Il contorno tratteggiato della tavola non è in uso: lo riporta la costante
  `ArtboardOutlineView.isInUse` di `Views/TransparencyChecker.swift`.

**Collaudo**: aprire un SVG esportato da Illustrator con una tavola che ha un nome, ridurre lo zoom
finché sopra la tavola c'è spazio: il nome compare sull'angolo, resta della stessa misura mentre si
ingrandisce e sparisce quando la tavola arriva in cima alla finestra.

## La finestra delle impostazioni

**Nel codice**: `SettingsViews/SettingsWindowFit.swift`; l'elenco delle schede è in `AppDelegate.swift`
(`settingsWindowController`).

**Come funziona**:

- La finestra si apre larga 680 punti, al centro dello schermo della finestra da cui è chiesta, e
  si allarga a mano fra 510 e 780 punti. La larghezza scelta resta per le aperture successive.
- È alta quanto la scheda mostrata e mai più dello schermo: dove lo schermo è più basso, la scheda
  scorre. Trascinando il bordo in basso si può tenerla più bassa, finché non si cambia scheda.
- Una scheda nuova è un `NSViewController` che adotta `SettingsPane`, col suo identificatore in
  `Common/Enum.swift` e una riga nell'elenco di `AppDelegate.swift`: per scorrere e seguire la
  larghezza non deve fare altro.
- La scheda `Conversione file` (`ConverterSettingsViewController.swift`) mostra la vista del modulo
  di conversione, descritta in [`Convert.md`](Convert.md). `⌘,` premuto nella finestra di conversione
  apre le impostazioni su questa scheda.
- `Il tuo nome:`, l'ultima voce della scheda Generale (`SettingsViews/UserName.swift`), è salvato
  mentre si scrive, nella chiave `userName`. Il modulo di conversione lo riporta nei profili.

**Collaudo**: aprire le impostazioni da una finestra su ogni schermo collegato: la finestra è al
centro di quello schermo; su uno schermo basso le schede lunghe scorrono e nessun pulsante resta
fuori; allargata a mano, si riapre con la stessa larghezza.

## Il file delle impostazioni

**Nel codice**: `Common/SettingsFile.swift` (che cosa entra nel file, scrittura, lettura e
controlli) e `SettingsViews/SettingsTransfer.swift` (pulsanti, pannelli e avvisi).

**Come funziona**:

- In Impostazioni, scheda `Avanzate`, `Esporta impostazioni…` scrive tutte le opzioni di Nami in un
  solo file JSON con estensione `.nami`, col valore in uso anche per quelle mai cambiate.
  `Importa impostazioni…` le sostituisce con quelle di un file, dopo una conferma, e propone il
  riavvio.
- Il nome proposto per il file è quello scritto in `Il tuo nome:` con la data del giorno, come in
  `Ada_20261231.nami`; senza un nome, `Nami_20261231.nami`. Un carattere che un nome di file non può
  avere diventa un trattino (`SettingsFile.proposedName`).
- Restano fuori le cose che valgono solo per quel Mac: cartelle e file recenti, posizioni delle
  finestre, schede da riaprire, i parametri dell'ultima conversione.
- Un percorso dentro la cartella Inizio è scritto a partire da `~`, e chi importa lo ritrova nella
  propria.
- L'importazione riporta al valore di serie un'opzione che il file non contiene, e non scrive mai
  una chiave che non sia fra le opzioni di Nami, qualunque cosa contenga il file.
- La parte `converter` del file contiene le impostazioni generali e i profili della finestra di
  conversione: un profilo importato prende il posto di quello con lo stesso nome, gli altri restano.
- Una preferenza nuova nel codice va dichiarata in `SettingsFile.swift`, fra le opzioni o fra le
  cose che non lo sono: `Tests/run_settings_file_checks.py` si ferma finché manca.

**Collaudo**: esportare, cambiare alcune opzioni e un profilo di conversione, importare il file:
dopo il riavvio tutto è come all'esportazione. Un file che non è di Nami è rifiutato con la ragione.

## L'anteprima degli SVG dal Finder

**Nel codice**: `Views/FinderPreview.swift` (il Servizio e il pannello), la voce `NSServices` di
`Info.plist`, il tasto in `Base.xcconfig` (`NAMI_PREVIEW_KEY`), i titoli in
`Resources/ServicesMenu.xcstrings`.

**Come funziona**:

- macOS disegna da sé l'anteprima degli SVG della barra spaziatrice e non lascia che un'app la
  sostituisca: Nami offre quindi un Servizio. Con uno o più SVG selezionati nel Finder, `Anteprima
  in Nami` (nel menu contestuale, fra i Servizi, e nel menu Finder, Servizi) o `⌘⇧V` aprono un
  pannello col disegno reso da Nami, sulla scacchiera del visualizzatore.
- Il pannello ha le proporzioni della tavola da disegno, il lato maggiore di almeno 640 punti e
  nessun lato oltre l'80% dello schermo, ed è al centro dello schermo su cui è il puntatore.
- `Esc` e la barra spaziatrice lo chiudono, le frecce passano agli altri file selezionati, `Invio`
  apre il file in una finestra di Nami.
- Avviata da macOS per il Servizio, Nami mostra solo il pannello, e alla sua chiusura si chiude
  anche lei, come dopo l'ultima finestra (`Esci da Nami quando chiudi l'ultima finestra`, nella
  scheda Generale delle impostazioni, attiva di serie); se la richiesta non arriva entro tre
  secondi, Nami si apre com'è solita.
- La build di prova ha un Servizio col suo nome e con un tasto suo: due Servizi non dividono mai
  un tasto.
- Il tasto si cambia in Impostazioni di Sistema, Tastiera, Abbreviazioni da tastiera, Servizi.

**Collaudo**: nel Finder, con un SVG selezionato, `⌘⇧V` apre il pannello al centro dello schermo;
un'icona da 24 px è mostrata con un lato di 640 punti; con tre SVG selezionati le frecce li
scorrono; `Invio` apre il file in Nami; con Nami chiusa il pannello si apre da solo e, chiuso,
Nami non resta aperta.
