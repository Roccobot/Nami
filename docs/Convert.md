# Conversione in lotto

Come Nami per macOS usa NamiConvert, il modulo che converte le immagini in lotto con una catena
ordinata di azioni. Il modulo vive in `Packages/NamiConvert` ed è autonomo: formati, azioni,
sicurezza dei file e interfaccia di programmazione sono nel suo manuale,
[`Packages/NamiConvert/README.md`](../Packages/NamiConvert/README.md). Qui c'è solo il punto in cui
il modulo e l'app si incontrano.

## Come si apre

**Nel codice**: `BatchConvert.swift`; le voci dei menu contestuali in
`Views/CustomCollectionViewItem.swift` e `Views/LargeImageView.swift`.

**Come funziona**:

- La voce `Converti le immagini…` (`Convert Images…`) è nel menu File, sopra `Stampa…`, con `⌘U`.
  È sempre attiva, anche senza finestre del browser: senza una selezione la finestra si apre vuota,
  e i file si aggiungono trascinandoli o coi suoi pulsanti.
- La stessa voce, con lo stesso nome, è nel menu contestuale della griglia, per gli elementi
  selezionati, e in quello del visualizzatore, per il file mostrato. Compare solo se fra gli
  elementi c'è una cartella o un'immagine che il modulo converte, ed è inattiva mentre un lotto è in
  corso. Accanto alla voce c'è lo stesso `⌘U`. I due menu assegnano a ogni loro voce la vista che li apre: lo fanno con
  `BatchConvert.setTarget`, che lascia alla voce di conversione il suo destinatario.
- Dal menu File la finestra riceve la selezione della finestra del browser in primo piano,
  nell'ordine della griglia; col visualizzatore aperto riceve il file mostrato.
- Di una cartella entrano le immagini, comprese quelle delle sottocartelle. Quello che il modulo non
  converte (video, SVG, PDF, icone `.ico`) resta fuori dall'elenco, e la finestra dice quanti
  elementi ha escluso.
- Un alias del Finder vale per il file o la cartella a cui punta, come nel browser di Nami
  (`resolvingAliases`): nell'elenco entra l'originale, col suo nome e la sua cartella. Un alias che
  non si legge senza scaricarlo da iCloud, senza montare un disco o senza una domanda resta com'è.

**Collaudo**: con due foto, un video e un SVG selezionati nella griglia, `⌘U` apre la finestra con
le due foto nell'elenco e la nota che due elementi sono esclusi; il clic destro su un video da solo
non mostra la voce; con tutte le finestre del browser chiuse la voce del menu File apre la finestra
vuota.

## Una finestra sola

**Nel codice**: `BatchConvert.swift` (`show`), `WindowController.swift` (`windowWillClose`) e, nel
modulo, `NamiConvertWindowController.swift`.

**Come funziona**:

- Nami ha una sola finestra di conversione. Richiamata dal menu o da un menu contestuale, torna in
  primo piano, anche dal Dock, e riceve gli elementi scelti in quel momento.
- Se l'elenco mostra un lotto finito, la selezione nuova lo sostituisce; altrimenti si aggiunge.
  Una selezione senza niente da convertire lascia nell'elenco il lotto finito e i suoi esiti.
  Mentre un lotto è in corso l'elenco non cambia.
- La finestra non diventa mai una scheda delle finestre del browser, qualunque sia la preferenza di
  macOS sulle schede.
- Per `Esci da Nami quando chiudi l'ultima finestra` conta come una finestra dell'app: Nami resta
  aperta finché è sullo schermo, e si chiude con lei se è l'ultima.

**Collaudo**: a lotto finito, una selezione diversa e di nuovo `⌘U` mostrano nella stessa finestra
solo i file nuovi; con la finestra di conversione aperta, chiudere l'ultima finestra del browser
lascia Nami aperta; chiudere poi la finestra di conversione chiude Nami, se l'impostazione è attiva.

## L'ultima ricetta

**Nel codice**: `BatchConvert.swift` (`saveRecipe`, `savedRecipe`).

**Come funziona**:

- La catena di azioni e le impostazioni di uscita in uso quando la finestra si chiude, o quando Nami
  si chiude, restano nelle preferenze dell'app, nello stesso formato dei preset del modulo. La
  finestra successiva si apre con quelle e con l'elenco vuoto.
- Due scelte non passano alla finestra successiva, perché possono far sparire dei file: con
  `File esistenti` su `Sostituzione` la finestra successiva torna alla regola di serie del modulo, e
  `Sovrascrittura degli originali` torna disattivata. Una scelta fatta per una cartella non agisce
  così su un'altra giorni dopo. Un preset salvato su file le conserva: aprirlo è una scelta.
- Una ricetta salvata che non si legge più è ignorata: la finestra parte dalle impostazioni di serie
  del modulo.

**Collaudo**: scelto il formato WebP e aggiunta un'azione, chiudere la finestra e riaprirla la
mostra con lo stesso formato, la stessa azione e nessun file nell'elenco; lo stesso dopo l'uscita e
il riavvio di Nami. Con `File esistenti` su `Sostituzione`, la finestra riaperta mostra `Nuovo nome
con un numero`.

## Chiusura e uscita con un lotto in corso

**Nel codice**: `BatchConvert.swift` (`windowClosed`, `shouldTerminate`, `quitsAtOnce`),
`AppDelegate.swift` (`applicationShouldTerminate`), `Common/Relaunch.swift` (`start`) e, nel
modulo, `NamiConvertWindowController.swift` (`windowShouldClose`) e `ConversionModel.swift`
(`stop`).

**Come funziona**:

- Un file non resta mai scritto a metà: quando un lotto è interrotto, i file in corso sono
  completati e gli altri non sono convertiti. Un file è `In conversione` solo da quando il
  suo lavoro comincia: quelli che aspettano la memoria restano `In attesa`, e non partono.
- Chiudere la finestra durante un lotto fa chiedere al modulo se interromperlo. Dopo il sì la
  finestra si chiude e Nami aspetta i file in corso; riaperta nel frattempo, la finestra mostra
  quel lotto.
- Uscire da Nami durante un lotto fa chiedere a Nami `Vuoi interrompere la conversione e uscire da
  Nami?`, con `Continua la conversione` come risposta di serie. Dopo `Interrompi ed esci` l'app
  aspetta i file in corso, poi si chiude.
- Una domanda del modulo su un file che esiste già, ancora sullo schermo al momento
  dell'interruzione, è chiusa come se la risposta fosse di saltare quel file; una domanda che
  arriva dopo l'interruzione non è mostrata, e il suo file è saltato.
- Il riavvio che Nami propone dopo il cambio di lingua passa dalla stessa domanda: con `Continua la
  conversione` il riavvio è annullato e la lingua cambia al prossimo avvio; con `Interrompi ed
  esci` Nami si riavvia quando i file in corso sono completati. Il riavvio si prepara solo allora,
  perché il programma che riapre Nami aspetta la sua chiusura per un tempo limitato.

**Collaudo**: con un lotto di molte foto grandi in corso, `⌘Q` mostra la domanda; `Continua la
conversione` lascia tutto com'è; `Interrompi ed esci` chiude Nami dopo qualche istante, e nella
cartella di destinazione ogni file presente si apre per intero.

## Lingua

**Nel codice**: le risorse del modulo, `Sources/NamiConvertUI/Resources` e
`Sources/NamiConvertCore/Resources` in `Packages/NamiConvert`.

**Come funziona**:

- I testi della finestra e i messaggi del motore sono nei pacchetti di risorse del modulo, in
  inglese e in italiano come quelli di Nami, e seguono la lingua in cui Nami è avviata, compreso lo
  scambio di `Vista › English or macOS Language`.
- I testi che Nami aggiunge di suo (la voce di menu e la domanda all'uscita) sono nel catalogo
  dell'app, `Localizable.xcstrings`.

**Collaudo**: con Nami in italiano la finestra si intitola `Conversione in lotto`; dopo lo scambio
di lingua e il riavvio, `Batch conversion`, senza testi misti.

## Librerie

- JPEG XL è scritto con libjxl, che il modulo contiene in copia con Highway, Brotli e skcms
  (`Vendor/CJXL`).
- WebP è scritto con libwebp, dal pacchetto Swift `libwebp-Xcode`: è lo stesso che Nami collega
  attraverso `SDWebImageWebPCoder`, e nell'app ce n'è una copia sola. La versione che il modulo
  chiede è in `Package.swift` del modulo, quella del progetto in `Package.resolved`: devono
  coincidere, e si controlla quando si aggiorna `SDWebImageWebPCoder`.
- JPEG, PNG, AVIF e HEIC hanno due voci nel menu dei formati: quella di Apple, più veloce, scritta
  con ImageIO, e quella di una libreria, con più opzioni: jpegli, libpng, libavif con libaom,
  libheif con x265. Il modulo contiene le librerie in copia, in `Vendor`.
- Gli altri formati sono scritti con ImageIO di macOS, che legge tutti gli originali.
- Le licenze sono nella scheda Info delle impostazioni (`AboutSettingsViewController.swift`) e in
  `Packages/NamiConvert/CREDITS.md`.

## Prove

- Il modulo ha le sue prove, per il motore e per la finestra: `swift test` in
  `Packages/NamiConvert`.
- Dentro Nami, `Tests/InAppChecks.swift` (`conversion`) controlla la voce di menu e la sua
  scorciatoia, le voci dei menu contestuali e il loro destinatario, gli alias, l'elenco e gli
  elementi esclusi, la lingua dei testi del modulo, due lotti veri riletti da ImageIO, la selezione
  nuova dopo un lotto finito, l'uscita che aspetta i file in corso e la ricetta che resta per la
  finestra successiva. Si lancia con `Tests/run_in_app_checks.py`, che non
  mostra finestre.
- Con `--window <cartella>` lo stesso script controlla solo la finestra di conversione, a fondo:
  salva nella cartella le immagini di ogni scheda e di ogni formato, e risponde alle domande su
  chiusura, uscita e riavvio mentre un lotto è in corso (appaiono per un istante). Con
  `--language en` o `--language it` la copia di prova parte in quella lingua.
