# Conversione file

Come Nami per macOS usa NamiConvert, il pacchetto che converte le immagini in lotto: una catena
ordinata di moduli, un ridimensionamento, una filigrana e il formato di destinazione. Un modulo è
sempre un passo della conversione (un ritaglio, un testo, un filtro). NamiConvert vive in
`Packages/NamiConvert` ed è autonomo: formati, moduli, profili, sicurezza dei file e interfaccia di
programmazione sono nel suo manuale,
[`Packages/NamiConvert/README.md`](../Packages/NamiConvert/README.md). Qui c'è solo il punto in cui
il pacchetto e l'app si incontrano.

## Come si apre

**Nel codice**: `BatchConvert.swift`; le voci dei menu contestuali in
`Views/CustomCollectionViewItem.swift` e `Views/LargeImageView.swift`.

**Come funziona**:

- La voce `Converti…` (`Convert…`) è nel menu File, sopra `Modifica/Annota…`, con `⌘U`.
  È sempre attiva, anche senza finestre del browser: senza una selezione la finestra si apre vuota,
  e i file si aggiungono trascinandoli o coi suoi pulsanti.
- La stessa voce, con lo stesso nome, è nel menu contestuale della griglia, per gli elementi
  selezionati, e in quello del visualizzatore, per il file mostrato. Compare solo se fra gli
  elementi c'è una cartella o un'immagine che NamiConvert converte, ed è inattiva mentre un lotto è
  in corso. Accanto alla voce c'è lo stesso `⌘U`. I due menu assegnano a ogni loro voce la vista che
  li apre: lo fanno con `BatchConvert.setTarget`, che lascia alla voce di conversione il suo
  destinatario.
- Dal menu File la finestra riceve la selezione della finestra del browser in primo piano,
  nell'ordine della griglia; col visualizzatore aperto riceve il file mostrato.
- Di una cartella entrano le immagini, comprese quelle delle sottocartelle, e i disegni vettoriali:
  SVG, SVG compressi (`.svgz`) e documenti di Illustrator (`.ai`). Quello che NamiConvert non
  converte (video, PDF, icone `.ico`) resta fuori dall'elenco, e la finestra dice quanti elementi ha
  escluso.
- Un alias del Finder vale per il file o la cartella a cui punta, come nel browser di Nami
  (`resolvingAliases`): nell'elenco entra l'originale, col suo nome e la sua cartella. Un alias che
  non si legge senza scaricarlo da iCloud, senza montare un disco o senza una domanda resta com'è.

**Collaudo**: con due foto, un video e un SVG selezionati nella griglia, `⌘U` apre la finestra con
le due foto e l'SVG nell'elenco e la nota che un elemento è escluso; il clic destro su un video da
solo non mostra la voce, su un SVG, un SVGZ o un `.ai` sì; con tutte le finestre del browser chiuse
la voce del menu File apre la finestra vuota.

## Una finestra sola

**Nel codice**: `BatchConvert.swift` (`show`), `WindowController.swift` (`windowWillClose`) e, nel
pacchetto, `NamiConvertWindowController.swift`.

**Come funziona**:

- Nami ha una sola finestra di conversione. Richiamata dal menu o da un menu contestuale, torna in
  primo piano, anche dal Dock, e riceve gli elementi scelti in quel momento.
- La finestra si apre grande quanto lo schermo in uso, barra dei menu e Dock esclusi, e non ricorda
  misure né posizione: lo decide NamiConvert.
- Una finestra nuova si apre sulla scheda `Opzioni`, col primo file dell'elenco selezionato e il
  suo risultato nell'anteprima. Se la finestra è già aperta, gli elementi nuovi si vedono nella
  scheda `Origine`.
- Dopo un lotto che ha convertito tutto l'elenco, la selezione nuova lo sostituisce; altrimenti si
  aggiunge, anche dopo la conversione dei soli file selezionati (`convertedWholeList`).
  Una selezione senza niente da convertire lascia nell'elenco il lotto finito e i suoi esiti.
  Mentre un lotto è in corso l'elenco non cambia.
- Le colonne dell'elenco sono larghe quanto il loro testo più lungo; se non c'è posto si accorcia la
  cartella, così lo stato resta in vista. Una colonna allargata a mano resta com'è.
- La finestra non diventa mai un pannello delle finestre del browser, qualunque sia la preferenza di
  macOS sui pannelli.
- Per `Esci da Nami quando chiudi l'ultima finestra` conta come una finestra dell'app: Nami resta
  aperta finché è sullo schermo, e si chiude con lei se è l'ultima.

**Collaudo**: a lotto finito, una selezione diversa e di nuovo `⌘U` mostrano nella stessa finestra
solo i file nuovi, nella scheda `Origine`; con la finestra di conversione aperta, chiudere l'ultima finestra del browser
lascia Nami aperta; chiudere poi la finestra di conversione chiude Nami, se l'impostazione è attiva.

## I parametri dell'ultima finestra

**Nel codice**: `BatchConvert.swift` (`saveRecipe`, `savedRecipe`).

**Come funziona**:

- I parametri in uso quando la finestra si chiude, o quando Nami si chiude, restano nelle preferenze
  dell'app, nello stesso formato delle ricette di NamiConvert: destinazione, nomi dei file, formato,
  moduli, ridimensionamento e filigrana, gli ultimi tre col loro interruttore. La finestra
  successiva si apre con quelli e con l'elenco vuoto.
- Una scelta non passa alla finestra successiva, perché può far sparire dei file: con
  `File esistenti` su `Sostituisci` la finestra successiva torna alla regola di serie. Una scelta
  fatta per una cartella non agisce così su un'altra giorni dopo. Nemmeno un profilo la conserva.
- `Sostituisci` riguarda i file con lo stesso nome già presenti nella destinazione. Un originale del
  lotto resta com'è con qualunque regola: se il nome del risultato è quello di un originale, il
  risultato riceve un numero.
- Una ricetta salvata che non si legge più è ignorata: la finestra parte dai valori di serie.

**Collaudo**: scelto il formato WebP, attivati `Ridimensiona` e `Filigrana` e aggiunto un modulo,
chiudere la finestra e riaprirla la mostra con lo stesso formato, lo stesso ridimensionamento, la
stessa filigrana, lo stesso modulo e nessun file nell'elenco; lo stesso dopo l'uscita e il riavvio
di Nami. Con `File esistenti` su `Sostituisci`, la finestra riaperta mostra `Nome + numero`. Una
foto convertita nella sua stessa cartella e nel suo stesso formato, con `Sostituisci`, dà un secondo
file col nome seguito da `_1`, e l'originale resta com'era.

## Impostazioni generali e profili

**Nel codice**: `BatchConvert.swift` (`makeController`, `openConverterSettings`); nel pacchetto
`ConverterStore.swift`, `ConverterSettingsView.swift` e `Profiles.swift`. La scheda delle
impostazioni e il file delle impostazioni di Nami sono descritti in
[`Windows-and-keys.md`](Windows-and-keys.md).

**Come funziona**:

- Metadati, profilo colore, orientamento, date dei file, animazioni e colore di fondo valgono per
  ogni conversione, qualunque sia il profilo: sono le impostazioni generali del convertitore, e si
  cambiano nella scheda `Conversione file` (`File Conversion`) delle impostazioni di Nami. La scheda
  mostra la vista del pacchetto, `ConverterSettingsView`. Il profilo colore si sceglie da un elenco
  o da un file `.icc`, col suo intento di resa.
- `Mostra la finestra di destinazione a conversione terminata`, in fondo alla scheda `Opzioni`,
  vale per ogni conversione come le impostazioni generali: a lotto finito
  il Finder mostra la cartella dei risultati (`showsDestination`).
- Il pulsante `Impostazioni` della finestra di conversione apre le impostazioni di Nami su quella
  scheda, e così `⌘,` quando la finestra di conversione è quella attiva (`isWindowKey`). Dalle altre
  finestre `⌘,` apre le impostazioni sulla scheda mostrata l'ultima volta.
- `⌘⏎` nella finestra di conversione è `Converti`: i tasti del visualizzatore valgono solo nelle
  finestre del browser.
- Le impostazioni generali restano nelle preferenze dell'app; i profili sono file nella cartella
  `NamiConvert/Profiles` dentro la cartella di Nami in Application Support. Li gestisce NamiConvert
  (`ConverterStore.shared`), che ne dà due predefiniti, non modificabili.
- Accanto al nome di ogni profilo c'è chi l'ha fatto: `Predefinito di Nami`, oppure `Creato da` e il
  nome scritto in `Il tuo nome`, nella scheda Avanzate. Quel nome è nel file del profilo. Un profilo
  salvato senza un nome lo riceve quando un nome c'è: all'avvio, o qualche secondo dopo che è stato
  scritto. Un profilo importato tiene il suo autore, e uno che non lo dice resta senza.
- Una ricetta salvata che contiene ancora delle impostazioni generali le passa a NamiConvert, se le
  sue non sono mai state salvate (`adoptGeneral`).
- Il file delle impostazioni di Nami (`.nami`) contiene, nella chiave `converter`, le impostazioni
  generali e i profili della persona, coi percorsi scritti a partire da `~`. I parametri dell'ultima
  finestra e il profilo scelto restano fuori, e così le preferenze che NamiConvert tiene per sé (le
  chiavi `NamiConvert.`), che non sono esportate una seconda volta.

**Collaudo**: il pulsante `Impostazioni` della finestra di conversione e `⌘,` premuto lì aprono le
impostazioni di Nami sulla scheda `Conversione file`; un'impostazione cambiata lì vale per il lotto
successivo senza riaprire la finestra; un profilo salvato compare nel menu `Profilo` anche dopo il
riavvio; un profilo salvato mentre `Il tuo nome` è vuoto mostra `Creato da` e il nome poco dopo che
il nome è stato scritto; un file `.nami` esportato e importato su un altro utente del Mac ricrea
impostazioni e profili.

## I disegni vettoriali: SVG, SVGZ e Illustrator

**Nel codice**: `BatchConvert.swift` (`drawVector`); `Common/SVGRenderer.swift` per il disegno; nel
pacchetto, `Vector.swift`.

**Come funziona**:

- Un disegno vettoriale è convertito come un'immagine: prima di tutto è disegnato in sRGB, col lato
  lungo di 2048 px e con la sua trasparenza, poi passa dai moduli, dal ridimensionamento, dalla
  filigrana e dal formato. Con `Come l'originale` diventa un PNG.
- In Nami lo disegna lo stesso motore del visualizzatore, che apre anche i file che AppKit rifiuta.
  Quando quel motore non dà un'immagine lo disegna NamiConvert con AppKit: decomprime gli SVG
  compressi, e legge un documento di Illustrator come un PDF.
- Di un documento di Illustrator è convertita la prima tavola da disegno, nel suo riquadro di
  ritaglio. Il disegno è nel PDF che il documento contiene: un `.ai` salvato senza risulta non
  convertito, come un file che non si legge.
- Un disegno che dopo un minuto non è pronto è abbandonato, e quel file risulta non convertito: il
  lotto prosegue con gli altri.
- Lo stesso vale per un disegno vettoriale scelto come filigrana.

**Collaudo**: un SVG con parti trasparenti, convertito in PNG senza ridimensionamento, dà un file
col lato lungo di 2048 px e le stesse parti trasparenti; convertito in JPEG, le parti trasparenti
prendono il colore di fondo delle impostazioni generali. Lo stesso disegno salvato come `.svgz` dà
lo stesso risultato. Un `.ai` con più tavole dà un file solo, con la prima.

## Lo sfondo dell'anteprima

**Nel codice**: nel pacchetto `PreviewGround.swift` (`ConverterLooks.makeGround`) e
`PictureView.swift`.

**Come funziona**:

- Dietro un'immagine con parti trasparenti l'anteprima mostra la vista che l'app le dà con
  `ConverterLooks.makeGround`, così lo sfondo è lo stesso del resto di Nami. L'app la assegna prima
  di aprire la finestra di conversione. Senza, l'anteprima disegna i suoi quadretti.
- La vista è grande quanto l'area dell'anteprima e riceve l'immagine e il suo posto
  (`show(_:in:)`) a ogni immagine, ingrandimento, spostamento e cambio di misura della finestra, con
  l'origine delle coordinate in basso a sinistra. Quando non c'è un'immagine riceve `nil`.

**Collaudo**: con un PNG trasparente nell'elenco, lo sfondo dell'anteprima è quello del
visualizzatore di Nami, e segue l'immagine quando la si ingrandisce e la si sposta.

## La filigrana senza il suo file

**Nel codice**: `ConversionModel.swift` (`askWatermark`) e la scheda della filigrana.

**Come funziona**:

- Con la filigrana attivata e nessuna immagine scelta, la scheda dice `Seleziona un'immagine per la
  filigrana.` Lo stesso quando l'immagine scelta non c'è più.
- `Converti` non parte: una domanda attaccata alla finestra chiede l'immagine, con `Annulla` e
  `Seleziona…`. Scelto il file, la conversione comincia.

**Collaudo**: attivare la filigrana senza scegliere un file e premere `⌘⏎`: compare la domanda, e con
`Annulla` non è scritto nessun file.

## Il testo e il suo sfondo

**Nel codice**: nel modulo `NamiConvertCore`, `TextStrips.swift` (le strisce) e `ActionsFilters.swift`
(dove va il testo).

**Come funziona**:

- Con `Sfondo`, `Forma dello sfondo` ha due scelte: `Righe arrotondate`, di serie, una striscia stondata
  dietro ogni riga, larga quanto la riga e unita a quelle vicine, e `Riquadro`, dietro tutto il testo. Una ricetta salvata prima che ci fosse la scelta
  tiene il riquadro.
- Un testo sul bordo dell'immagine, più alto della fascia del bordo, resta tutto dentro l'immagine.

**Collaudo**: un testo di tre righe di lunghezza diversa con lo sfondo a strisce segue il contorno delle
righe, con gli angoli stondati dentro e fuori.

## La velocità dell'anteprima

- L'anteprima tiene pronta l'immagine nei colori dello schermo: durante lo zoom e lo spostamento il
  thread principale copia soltanto i pixel, e la versione nitida arriva da un altro thread quando il gesto
  si ferma.
- `PreviewSpeedTests` misura i fotogrammi su un'immagine da 48 megapixel.

## Chiusura e uscita con un lotto in corso

**Nel codice**: `BatchConvert.swift` (`windowClosed`, `shouldTerminate`, `quitsAtOnce`),
`AppDelegate.swift` (`applicationShouldTerminate`), `Common/Relaunch.swift` (`start`) e, nel
pacchetto, `NamiConvertWindowController.swift` (`windowShouldClose`) e `ConversionModel.swift`
(`stop`).

**Come funziona**:

- Un file non resta mai scritto a metà: quando un lotto è interrotto, i file in corso sono
  completati e gli altri non sono convertiti. Un file è `In conversione` solo da quando il
  suo lavoro comincia: quelli che aspettano la memoria restano `In attesa`, e non partono.
- Chi chiude la finestra durante un lotto riceve la domanda se interromperlo. Dopo il sì la finestra
  si chiude e Nami aspetta i file in corso; riaperta nel frattempo, la finestra mostra quel lotto.
- Uscire da Nami durante un lotto fa chiedere a Nami `Vuoi interrompere la conversione e uscire da
  Nami?`, con `Continua la conversione` come risposta di serie. Dopo `Interrompi ed esci` l'app
  aspetta i file in corso, poi si chiude.
- Una domanda della finestra su un file che esiste già, ancora sullo schermo al momento
  dell'interruzione, è chiusa come se la risposta fosse di saltare quel file; una domanda che
  arriva dopo l'interruzione non è mostrata, e il suo file è saltato.
- Il riavvio che Nami propone dopo l'importazione delle impostazioni passa dalla stessa domanda: con
  `Continua la conversione` il riavvio è annullato e le impostazioni valgono dal prossimo avvio; con `Interrompi ed
  esci` Nami si riavvia quando i file in corso sono completati. Il riavvio si prepara solo allora,
  perché il programma che riapre Nami aspetta la sua chiusura per un tempo limitato.

**Collaudo**: con un lotto di molte foto grandi in corso, `⌘Q` mostra la domanda; `Continua la
conversione` lascia tutto com'è; `Interrompi ed esci` chiude Nami dopo qualche istante, e nella
cartella di destinazione ogni file presente si apre per intero.

## Lingua

**Nel codice**: le risorse del pacchetto, `Sources/NamiConvertUI/Resources` e
`Sources/NamiConvertCore/Resources` in `Packages/NamiConvert`.

**Come funziona**:

- I testi della finestra, quelli della scheda delle impostazioni e i messaggi del motore sono nelle
  risorse di NamiConvert, in inglese e in italiano come quelli di Nami, e seguono la lingua in cui
  Nami è avviata. La fonte è `Tools/strings.json` del pacchetto.
- I testi che Nami aggiunge di suo (la voce di menu e la domanda all'uscita) sono nel catalogo
  dell'app, `Localizable.xcstrings`.

**Collaudo**: con Nami in italiano la finestra si intitola `Conversione file`; dopo aver scelto
l'inglese per Nami in Impostazioni di Sistema, `File conversion`, senza testi misti.

## Librerie

- JPEG XL è scritto con libjxl, che NamiConvert contiene in copia con Highway, Brotli e skcms
  (`Vendor/CJXL`).
- WebP è scritto con libwebp, dal pacchetto Swift `libwebp-Xcode`: è lo stesso che Nami collega
  attraverso `SDWebImageWebPCoder`, e nell'app ce n'è una copia sola. La versione che NamiConvert
  chiede è nel suo `Package.swift`, quella del progetto in `Package.resolved`: devono coincidere, e
  si controlla quando si aggiorna `SDWebImageWebPCoder`.
- JPEG, PNG, AVIF e HEIC hanno due voci nel menu dei formati: quella di Apple, più veloce, scritta
  con ImageIO, e quella di una libreria, con più opzioni: jpegli, libpng, libavif con libaom,
  libheif con x265. Le librerie sono in copia nel pacchetto, in `Vendor`.
- Gli altri formati sono scritti con ImageIO di macOS, che legge tutti gli originali.
- Le licenze sono nella scheda Info delle impostazioni (`AboutSettingsViewController.swift`) e in
  `Packages/NamiConvert/CREDITS.md`.

## Prove

- NamiConvert ha le sue prove, per il motore e per la finestra: `swift test` in
  `Packages/NamiConvert`.
- Dentro Nami, `Tests/InAppChecks.swift` (`conversion`) controlla la voce di menu e la sua
  scorciatoia, `⌘,` e `⌘⏎` nella finestra di conversione, le voci dei menu contestuali e il loro
  destinatario, gli alias, l'elenco e gli elementi esclusi, la finestra grande quanto lo schermo, la
  lingua dei testi del pacchetto, due lotti veri riletti da ImageIO con un SVG disegnato a 2048 px,
  la selezione nuova dopo un lotto finito, la conversione di un solo file, la cartella dei
  risultati, l'uscita che aspetta i file in corso e i parametri che restano per la finestra
  successiva. Si lancia con `Tests/run_in_app_checks.py`, che non mostra finestre.
- Con `--window <cartella>` lo stesso script controlla solo la finestra di conversione, a fondo:
  salva nella cartella le immagini delle tre schede, dei pannelli `Moduli` e `Ridimensiona` e delle
  opzioni di ogni formato, e risponde alle domande su chiusura, uscita e riavvio mentre un lotto è
  in corso (appaiono per un istante). Con `--language en` o `--language it` la copia di prova parte
  in quella lingua.
