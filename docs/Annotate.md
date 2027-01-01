# Modifica/Annota

La finestra che disegna su un'immagine e ne salva una copia: frecce, linee, forme, testi, pillole,
pannelli sfocati, un'altra immagine sopra, e sette regolazioni della foto. L'originale non si
sovrascrive in nessun caso. Nel codice si chiama Annotate e vive in un pacchetto suo,
`Packages/NamiAnnotate`.

Un elemento è tutto ciò che si posa sull'immagine. Un pannello, da solo, in Nami è una scheda della
finestra ([`Windows-and-keys.md`](Windows-and-keys.md)): quello di questa finestra si chiama sempre
'pannello sfocato'.

## Come si apre

**Nel codice**: `FlowVision/Sources/Annotate.swift`; le voci dei menu contestuali in
`Views/CustomCollectionViewItem.swift` e `Views/LargeImageView.swift`; la matita in
`Views/ImageStatusBar.swift`.

- `Modifica/Annota…` (`Edit/Annotate…`) è nel menu File sotto `Converti…`, con `⌘E`, nel menu
  contestuale della griglia e in quello del visualizzatore. Nel visualizzatore c'è anche la matita
  della barra di stato, accanto alla `i`.
- **Vale per un'immagine sola.** Con più elementi selezionati una notifica breve dice `Seleziona o
  visualizza una sola immagine per modificarla`. Su un video, su una cartella e senza una selezione
  non ha effetto. Nei menu contestuali la voce compare solo dove si può usare, e la matita manca sui
  video.
- Si apre tutto ciò che legge il convertitore, RAW e PSD compresi. Un disegno vettoriale diventa
  pixel come nel convertitore; di un'animazione o di un documento con più pagine si modifica la prima
  immagine, e una riga sotto l'immagine lo dice.
- **Una finestra per immagine**, grande quanto lo schermo in uso. Chiedendo di nuovo la stessa
  immagine torna in primo piano la sua finestra, col lavoro in corso. Non diventa un pannello della
  finestra del browser, e conta fra le finestre aperte per l'uscita alla chiusura dell'ultima.
- **La barra dei menu**, con questa finestra davanti, ha Nami, Modifica, Finestra e Aiuto
  (`MenuFocus`). Nel menu Modifica ci sono `Annulla` e `Ripeti`, che il browser non ha. Le voci di
  quel menu arrivano all'`AppDelegate`, che le passa alla finestra con `Annotate.takes`: `Elimina`
  toglie l'elemento scelto, mai il file selezionato dietro.

## La finestra

**Nel codice**: `EditorView.swift` (barra e disposizione), `ToolsColumn.swift`, `ParamsColumn.swift`,
`StageView.swift` (l'area dell'immagine), `AnnotateWindowController.swift` (tasti, menu, domande).

- A sinistra gli strumenti, al centro l'immagine, a destra i parametri. In alto il nome del file,
  annulla e ripeti, lo zoom e `Salva una copia…`.
- L'immagine si apre adattata. Zoom, rotella, pizzico e sfondo dietro le trasparenze sono quelli del
  visualizzatore: l'app presta all'editor le sue impostazioni con `AnnotateHost` e la scacchiera con
  `ConverterLooks.makeGround`. `Spazio` tenuto premuto sposta la vista, `⌘0` adatta, `⌘1` va al 100%.
- `⇥` nasconde e mostra le due colonne.
- **La colonna destra** ha, dall'alto, `Stili`, i parametri, `Posizione` ed `Elementi`. L'elenco degli
  elementi prende lo spazio che avanza, e sotto i 150 punti scorre la colonna intera.

## Gli strumenti

| Strumento | Inglese | Tasto | Come si usa |
|---|---|---|---|
| `Seleziona` | `Select` | `V` | Un clic, `⇧` clic per aggiungere, o un riquadro. |
| `Mano libera` | `Freehand` | `D` | Il tratto segue il puntatore; un clic lascia un punto. |
| `Linea` | `Line` | `L` | Dal primo all'ultimo punto. |
| `Freccia` | `Arrow` | `A` | Dall'inizio alla punta; si curva dalla maniglia a metà. |
| `Rettangolo` | `Rectangle` | `R` | Da un angolo a quello opposto. |
| `Ellisse` | `Ellipse` | `O` | Da un angolo del suo riquadro a quello opposto. |
| `Testo` | `Text` | `T` | Un clic apre il cursore in quel punto. |
| `Pannello sfocato` | `Blurred panel` | `B` | Un'area sfocata, con parole se servono. |
| `Pillola` | `Pill` | `P` | Parole in un contenitore già pronto. |
| `Immagine…` | `Image…` | `I` | Posa un'altra immagine sopra. |
| `Regolazioni` | `Adjustments` | | I sette moduli sulla foto. |

- I tasti di una lettera valgono solo in questa finestra, e non mentre si scrive.
- **Un clic su un elemento lo sceglie con qualunque strumento**, e vince il più in alto. Una forma
  riempita si prende anche dentro, una vuota solo vicino alla linea. Trascinando dal vuoto si
  disegna; l'elemento appena disegnato resta scelto e lo strumento resta attivo.
- **I tasti di correzione**: `⇧` tiene l'angolo a multipli di 45 gradi, il quadrato o il cerchio; `⌥`
  disegna dal centro e, trascinando un elemento, lo duplica; `⌘` sospende gli agganci.
- **La freccia tratteggiata comincia dalla punta**: lì l'asta è piena, e il pezzo parziale del
  tratteggio cade sulla coda.

## Le regolazioni

**Nel codice**: `Adjustments.swift`, `AdjustSections.swift`; il motore è `EditedImage.swift` di
NamiConvertCore.

- Sono i moduli del convertitore, coi loro controlli, in un ordine fisso: riduzione del rumore,
  esposizione, curve, vividezza, scala di grigi, nitidezza, aggiunta di rumore. La copia ha lo stesso
  risultato del convertitore con gli stessi valori.
- Cambiano la foto e non gli elementi. Il pannello sfocato e la pillola sfocano la foto già regolata.
- **L'anteprima ha due tempi**: mentre un cursore si muove i moduli lavorano su una copia ridotta;
  quando i valori sono fermi da un terzo di secondo lavorano su ogni pixel.

## I parametri

- Dalla colonna si vedono tutti insieme, e ogni cambio si applica subito agli elementi scelti. Un
  cursore trascinato è un passo solo di Annulla.
- **Un doppio clic su un cursore lo riporta al valore di serie**, che il suo suggerimento dice.
- L'opacità è dell'elemento intero: dove un tratto ripassa su sé stesso il colore resta uguale.
- I valori scelti valgono per l'elemento dopo, e alla finestra successiva tornano quelli di serie
  (`Look.standard`).
- **`Stili`** mostra gli aspetti salvati per il tipo di elemento in uso. Il primo è quello di serie e
  non si toglie; `+` salva quello dell'elemento scelto; il clic destro elimina uno stile. Gli stili
  restano fra una finestra e l'altra e sono nel file delle impostazioni, come l'ultimo `Altro colore…`.
- **`Posizione`** allinea un elemento all'immagine, o più elementi fra loro. `Angolo` c'è quando
  l'elemento scelto è uno e si può ruotare.
- **`Elementi`** li elenca dal più in alto al più in basso. Un clic sceglie anche un elemento coperto da un
  altro, e trascinando una riga cambia l'ordine. **Un elemento nascosto non entra nella copia.** Un
  elemento bloccato non si prende più dall'immagine, e dall'elenco se ne vedono i valori senza poterli
  cambiare.

### I colori

**Nel codice**: `Ink.swift` (le tavolozze e i conti sul contrasto), `Controls.swift`.

- Dodici colori e `Altro colore…`, che apre la finestra Colori di macOS: l'ultimo scelto lì resta
  nella tavolozza come tredicesimo.
- **Tenendo premuto un colore se ne regola la luminosità**: un cursore copre la tavolozza, l'elemento
  cambia mentre si trascina e al rilascio il cursore si chiude. Rilasciando senza muoversi resta
  aperto, e un clic fuori o `Esc` lo chiude.
- I colori sono in sRGB e si convertono nel profilo dell'immagine.

## Spostare, ridimensionare, ruotare

**Nel codice**: `Gestures.swift`, `Snapping.swift`, `Geometry.swift`.

- Le maniglie hanno una misura fissa sullo schermo. Appena fuori da un angolo il puntatore gira
  l'elemento attorno al suo centro, e si ferma sui multipli di 45 gradi.
- Le frecce della tastiera spostano di un punto, con `⇧` di dieci.
- Più elementi insieme si spostano, si duplicano, si eliminano, si mettono in ordine e ricevono lo
  stesso aspetto; non si ruotano né si ridimensionano.
- **Gli agganci**, entro 8 punti sullo schermo a ogni ingrandimento: ai bordi dell'immagine, da dentro
  e da fuori, con tutto lo spessore e la punta della freccia in vista; al suo centro; agli altri
  elementi, bordi coi bordi e centro col centro; linee e frecce all'orizzontale e alla verticale. Una
  guida mostra a che cosa ci si aggancia.
- **Il clic destro** su un elemento ha l'ordine, `Nascondi`, `Blocca`, `Duplica`, lo stile da copiare e
  incollare, `Elimina`; sul vuoto ha `Incolla`, `Seleziona tutto` e `Copia l'immagine annotata`.

## Le parole

**Nel codice**: `Lettering.swift`, `Strips.swift`, `Faces.swift`, `WordsField.swift`.

- Si scrive sull'immagine. `Invio` va a capo, `Esc` o un clic fuori chiude, e un testo vuoto sparisce.
  Il doppio clic riapre le parole di un testo, di una pillola, di un pannello sfocato, e ne mette in
  un rettangolo o in un'ellisse.
- **I caratteri**: in testa i dieci che Nami ha con sé (Roboto, Archivo Narrow, Literata, Playfair
  Display, Anton, Comfortaa, DynaPuff, Grandstander, Lobster, Caveat), tutti con licenza SIL Open
  Font License, poi quelli installati sul Mac. Grassetto e corsivo sono simulati dove il carattere non
  li ha.
- Le maniglie d'angolo di un testo cambiano il corpo, quelle ai lati la larghezza a cui va a capo.
  Nelle forme le parole prendono la misura più grande che ci sta.
- **`Sfondo`** mette dietro ogni riga una striscia stondata, e le strisce vicine si fondono. I colori che
  non staccano dall'immagine o non lasciano leggere le parole si vedono sbiaditi. È la stessa forma
  dello sfondo del testo nel convertitore ([`Convert.md`](Convert.md)).
- **Una sfocatura non garantisce che un dato non si possa ricostruire**: per coprire una targa o un
  indirizzo serve un rettangolo col riempimento al 100%. Lo dice il suggerimento dello strumento.

## Un'altra immagine sopra

- Si posa con `Immagine…`, trascinando un file nella finestra o incollandola dagli appunti. Valgono
  anche un PNG trasparente e un disegno vettoriale.
- Nasce intera nella parte visibile della foto e mai oltre la sua misura vera. Il doppio clic la
  ritaglia sul posto. `Colore sopra` e la traccia esterna seguono ciò che se ne vede.

## Annulla, appunti, chiusura

| Tasti | Che cosa fanno |
|---|---|
| `⌘Z`, `⇧⌘Z` | Annulla e ripeti, senza limite di passi. |
| `⌘C`, `⌘X`, `⌘V` | Gli elementi scelti, anche da una finestra all'altra. |
| `⌘D`, `⌘A` | Duplica, seleziona tutto. |
| `⌘]`, `⌘[`, con `⇧` | Sopra e sotto di uno, con `⇧` del tutto. |
| `⌥⌘C`, `⌥⌘V` | Copia e incolla lo stile. |
| `⇧⌘C` | Copia negli appunti l'immagine annotata. |
| `⌫` | Elimina gli elementi scelti. |
| `⌘S`, `⇧⌘S` | Salva o aggiorna la copia, salvane un'altra. |
| `Esc` | Toglie la scelta. Non chiude mai la finestra. |

- La finestra prende i suoi tasti prima dei menu dell'app, perché alcuni nel browser fanno altro
  (`⌘D` divide la finestra).
- Chiudere la finestra, uscire da Nami o riavviarla con del lavoro non salvato chiede `Vuoi salvare
  una copia con le annotazioni?`. All'uscita la domanda arriva per ogni finestra, e `Annulla` ferma
  l'uscita.

## La copia

**Nel codice**: `EditSource.write` in `EditedImage.swift`, `SaveChoice.swift`, `AnnotateSession.swift`.

- `⌘S` apre la finestra di macOS la prima volta, poi aggiorna quella copia. Il nome proposto è quello
  dell'originale con `_modificata` (`_edited`), la cartella è l'ultima usata e la prima volta quella
  dell'originale, il formato PNG o WebP, con o senza perdita.
- **L'originale è rifiutato come destinazione**, per il suo percorso, per un collegamento o per un
  alias. Il controllo è ripetuto subito prima di mettere il file al suo posto.
- La copia ha i pixel dell'originale alla sua misura e col suo profilo colore. Metadati, posizione e
  date seguono le impostazioni generali della scheda `Conversione file`. Un originale a 16 bit resta
  a 16 in PNG e scende a 8 in WebP; un WebP arriva a 16.383 pixel di lato, e oltre la scelta è
  disattivata. L'HDR non passa nella copia.
- Il file è scritto a parte e prende il suo posto quando è intero.
- **La copia contiene pixel**: chiusa la finestra, gli elementi non si modificano più.

## Il modello

- **Ogni misura è una frazione del lato lungo** dell'immagine già orientata: punti, spessori, corpi.
  Schermo e file hanno lo stesso disegno, e un elemento incollato su un'altra immagine ha lo stesso
  aspetto.
- **Un solo codice disegna lo schermo e il file** (`Painter.swift`), con Core Graphics e Core Text e
  senza adattare le lettere ai pixel: le righe vanno a capo negli stessi punti a ogni ingrandimento.
- Le aree sfocate si calcolano su una copia ridotta, quindi una sfocatura larga costa come una stretta.
- La modifica ereditata da FlowVision (`Views/ImageEditingView.swift`) resta disattivata e non si usa.

## Le prove

- `cd Packages/NamiAnnotate && swift test`: modello, geometria, agganci, disegno, copie e finestra, che
  non compare mai sullo schermo. Con la variabile `NAMI_SHOTS` la finestra si salva in una cartella
  come immagine, nei due temi.
- `python3 Tests/run_in_app_checks.py --only annotate`: voci di menu, tasti, matita, barra dei menu,
  copie accanto all'originale, domanda sul lavoro non salvato.
- I testi sono in `Packages/NamiAnnotate/Tools/strings.json`; `python3 -I Tools/make_strings.py`
  scrive i file delle due lingue.
