# Finestre, apertura dei file e tasto Invio

Il comportamento che il titolare vuole per Nami per macOS: una finestra sola, riusata per ogni file
aperto, che torna dov'era e adatta l'immagine mentre cambia misura. Ogni voce ha una sigla del blocco
`Approdo`, lo stato e i criteri con cui si collauda. Quello che il codice fa oggi è letto nei
sorgenti, non provato a schermo.

## Approdo-01: una finestra sola, riusata per ogni file

**Stato**: nel codice (`ExternalOpen.swift`), da collaudare a schermo.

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

**Stato**: da fare.

**Oggi**: all'avvio si apre una finestra (`applicationDidFinishLaunching`). Ogni finestra che si
chiude salva la sua cornice in `windowFrame` (`saveWindowState` in `WindowController.swift`), e una
finestra nuova la riprende; una finestra a tutto schermo non la salva. Con più finestre aperte alla
chiusura dell'app vince quella che si chiude per ultima, in un ordine che l'app non sceglie.

**Come deve essere**:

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

**Stato**: da fare.

**Oggi**: mentre la finestra cambia misura l'immagine aperta resta della stessa misura e si sposta
solo per restare al centro (`resizeSubviews` in `Views/LargeImageView.swift`).

**Come deve essere**:

- Quando l'immagine è adattata alla finestra, a ogni movimento del bordo, pixel per pixel, si
  riadatta subito, senza aspettare che il trascinamento finisca. Vale anche per i video.
- Se l'utente ha scelto un ingrandimento a mano (per esempio il 100%), quell'ingrandimento resta, e
  l'immagine si ricentra come oggi.

**Collaudo**: aperta un'immagine adattata, trascinare lentamente l'angolo della finestra: l'immagine
cambia misura insieme alla finestra, senza scatti né ritardi visibili, anche con una foto grande.

## Approdo-04: Invio per confermare e navigare

**Stato**: c'è già, nessuna modifica. In Impostazioni, scheda Azioni, `Tasto Invio:` offre
`Rinomina` (di serie, il comportamento di FlowVision) e `Apri`. Con `Apri` Invio apre l'immagine
selezionata e la richiude, come lo Spazio (`KeyShortcut.swift`, `isEnterKeyToOpen`); su un video
lo chiude, dove lo Spazio lo mette in pausa. Il titolare lo usa così com'è.

## Approdo-05: più file aperti insieme

**Stato**: nel codice (`ExternalOpen.swift`), da collaudare a schermo.

**Come funziona**: `Quando apri più file insieme` (`When opening multiple files`), un menu a tendina,
vale per ogni modo di aprire più file insieme: trascinamento sull'icona nel Dock o sull'immagine
aperta, `⌘O` o `⌘↓` su una selezione nel Finder, doppio clic su un file di una selezione, `Apri...`.

| Scelta | Che cosa succede |
|---|---|
| `Cartella`, di serie | Si apre il primo file nella finestra di Approdo-01, e le frecce sfogliano la sua cartella. |
| `Selezione` | Si apre il primo file, e le frecce sfogliano solo i file aperti insieme, nell'ordine della griglia. |
| `Più schede` | Ogni file si apre in una scheda della finestra usata per ultima, ad app aperta come ad app chiusa; da 10 file in su prima compare la domanda `Vuoi aprire %d schede insieme?` (`Open %d tabs?`). |

`Più schede` vale anche con `Crea schede al volo` disattivata e con la barra degli strumenti nascosta
automaticamente.

**Collaudo**: con ognuna delle tre scelte, trascinare 3 immagini sull'icona nel Dock e poi aprirne
3 con `⌘O` dal Finder; con `Più schede` e 12 immagini compare la domanda, e annullando non si apre
niente. Le prove con `Più schede` si fanno ad app aperta e ad app chiusa.

## Approdo-06: la misura di una finestra nuova

**Stato**: nel codice (`ExternalOpen.swift`, `WindowPlacement.swift`), da collaudare a schermo.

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

**Stato**: nel codice (`TitleBarAutoHide.swift`), da collaudare a schermo.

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
