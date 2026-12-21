# Finestre, apertura dei file e tasto Invio

Il comportamento che il titolare vuole per Nami per macOS: una finestra sola, riusata per ogni file
aperto, che torna dov'era e adatta l'immagine mentre cambia misura. Ogni voce ha una sigla del blocco
`Approdo`, lo stato e i criteri con cui si collauda. Quello che il codice fa oggi è letto nei
sorgenti, non provato a schermo.

## Approdo-01: una finestra sola, riusata per ogni file

**Stato**: da fare.

**Oggi**: ogni file o cartella aperto dal Finder, trascinato sull'icona nel Dock o scelto con
`Apri...` crea una finestra nuova (`application(_:openFiles:)` e `openDocument` in
`AppDelegate.swift` chiamano sempre `createNewWindow`). Il menu dell'icona nel Dock non ha voci
dell'app (`applicationDockMenu` non c'è). Nel menu File la voce `New` con `⌘N` è nascosta e chiama
`newDocument:`, che l'app non implementa: una finestra nuova oggi non si apre da tastiera. `⌘T`
apre una scheda nuova (`New Tab`, in italiano `Nuova scheda`).

**Come deve essere**:

- Nami ha una sola istanza e, salvo una scelta diversa dell'utente, una sola finestra.
- Una finestra nuova si apre solo in due modi, da aggiungere tutti e due: la voce
  `Nuova finestra` (`New Window`) con `⌘N` nel menu File, e la stessa voce nel menu dell'icona nel
  Dock. La sua misura la decide Approdo-06.
- Un file o una cartella aperti dall'esterno (doppio clic nel Finder, `⌘O` o `⌘↓` nel Finder,
  trascinamento sull'icona nel Dock, `Apri...`) si aprono nella finestra già sullo schermo, senza
  cambiarne misura né posizione: l'immagine si adatta alla finestra.
- Con più finestre aperte si usa l'**ultima usata**, cioè quella in primo piano o l'ultima attiva
  prima di passare a un'altra app.
- **Dentro la finestra, un'impostazione nuova decide dove va il file**: `Crea pannelli al volo`,
  attiva di serie.
  - **Attiva**: ogni file aperto dall'esterno si apre in una scheda nuova della finestra, quella che
    oggi apre `⌘T`. Il titolare la chiama 'pannello'; nell'app è la `scheda`, e il nome
    dell'impostazione si allinea nel documento di feedback (proposta: `Crea schede al volo`).
  - **Disattivata**: il file sostituisce quello mostrato nella scheda attiva, o nel riquadro attivo
    se la scheda è divisa, senza schede nuove.
  - In tutti e due i casi `⌘T` apre comunque una scheda nuova.
- Senza finestre aperte (app nel Dock senza finestre) se ne apre una, nella posizione dell'ultima
  chiusa (Approdo-02).

**Collaudo**: con una finestra grande un quarto dello schermo in alto a sinistra, il doppio clic su
un'immagine nel Finder la mostra in quella finestra, che non si sposta e non cambia misura, in una
scheda nuova; con `Crea pannelli al volo` disattivata, la stessa prova sostituisce l'immagine nella
scheda attiva; con due finestre, l'immagine va in quella usata per ultima; `⌘N` e il menu dell'icona
nel Dock aprono una finestra nuova.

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

**Stato**: da fare.

**Oggi**: aprire più file insieme crea una finestra per file, senza avvisi. L'avviso oltre 8
finestre c'è solo per `Apri più finestre` nel menu della griglia (`CustomCollectionViewItem.swift`).

**Come deve essere**: un'impostazione nuova, con un menu a tendina, vale per ogni modo di aprire più
file insieme: trascinamento sull'icona nel Dock o sulla finestra, `⌘O` o `⌘↓` su una selezione nel
Finder, doppio clic su un file di una selezione.

| Scelta | Che cosa succede |
|---|---|
| `Cartella`, di serie | Si apre il primo file nella finestra di Approdo-01, e le frecce sfogliano la sua cartella. |
| `Selezione` | Si apre il primo file, e le frecce sfogliano solo i file aperti insieme, nell'ordine della griglia. |
| `Più finestre` | Ogni file si apre in una finestra nuova, come oggi; da 10 file in su prima compare la domanda `Vuoi davvero aprire %d finestre?` (`Open %d windows?`). |

**Testi proposti**, da confermare nel documento di feedback: il nome `Quando apri più file
insieme` (`When opening multiple files`), le scelte `Cartella`, `Selezione`, `Più finestre`
(`Folder`, `Selection`, `Multiple windows`).

**Collaudo**: con ognuna delle tre scelte, trascinare 3 immagini sull'icona nel Dock e poi aprirne
3 con `⌘O` dal Finder; con `Più finestre` e 12 immagini compare la domanda, e annullando non si apre
niente.

## Approdo-06: la misura di una finestra nuova

**Stato**: da fare.

**Oggi**: una finestra nuova riprende la cornice dell'ultima chiusa (`windowFrame`, Approdo-02).

**Come deve essere**: una finestra aperta con `Nuova finestra` (`⌘N` o menu dell'icona nel Dock)
compare in una delle due misure scelte da un'impostazione nuova, con un menu a tendina:

| Scelta | Che cosa succede |
|---|---|
| `70% dello schermo, centrata`, di serie | La finestra occupa il 70% della larghezza e dell'altezza dell'area utile dello schermo (senza barra dei menu e Dock), al centro. |
| `Massimizzata` | La finestra riempie l'area utile dello schermo, senza passare a tutto schermo. |

- Lo schermo è quello della finestra usata per ultima; senza finestre, lo schermo principale.
- L'impostazione vale solo per `Nuova finestra`. La finestra dell'avvio segue Approdo-02 e torna
  dov'era; un file aperto dall'esterno segue Approdo-01 e non crea finestre.

**Collaudo**: con ognuna delle due scelte, `⌘N` e poi `Nuova finestra` dal Dock aprono una finestra
della misura attesa sullo schermo della finestra attiva; riavviando l'app, la finestra dell'avvio
torna dove l'ultima usata era.
