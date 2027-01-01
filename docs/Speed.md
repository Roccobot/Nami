# Velocità: miniature, apertura e zoom

Come Nami per macOS legge le immagini perché la griglia si riempia in fretta, un file si apra subito e
lo zoom non si fermi. Il principio è uno: **un file si decodifica una volta sola**, in secondo piano,
e chi ne ha bisogno usa gli stessi pixel. I limiti e i numeri di lavori in parallelo vivono nel codice.

## Le miniature

- **Prima la memoria, poi il disco, poi il file.** Le miniature delle cartelle aperte sono in
  memoria; quelle già viste in passato si rileggono dal disco in meno di un millesimo di secondo;
  solo le altre si fanno dal file.
- **Più file insieme** (`ViewController.swift`, `readInfoThread` e `thumbThread`): i dati dei file
  (misure, EXIF, valutazione) e le miniature si leggono in parallelo, coi numeri di `infoThreadNum` e
  dell'impostazione `thumbThreadNum`. Un disco esterno ha un numero suo, `thumbThreadNum_External`,
  nella scheda Avanzate: di serie è uno, perché un disco meccanico rallenta se legge più file insieme.
- **Gli AVIF hanno una fila loro** (`TaskPool` in `DataModel.swift`): macOS ne legge uno per volta in
  tutto il computer, e in una cartella mista le altre miniature non devono aspettarli.
- **Chi è visibile passa avanti**: le miniature dello schermo, dopo uno scorrimento, entrano in testa
  alla loro fila.
- **I video** danno un fotogramma già piccolo, e non uno intero da rimpicciolire.

### Le miniature sul disco

**Nel codice**: `Common/ThumbStore.swift`, con le opzioni in `SettingsViews/ThumbStoreOptions.swift`.
**Prove**: `Tests/run_thumb_store_checks.py`.

- **Dove**: nella cartella `Caches` dell'app, che Time Machine non copia e che macOS può svuotare se il
  disco si riempie. Un gruppo di miniature per ogni cartella di immagini.
- **Formato**: JPEG per le immagini opache e PNG per quelle trasparenti, a 8 bit, senza la luminosità
  estesa (HDR). È il compromesso fra il tempo di scrittura e il peso.
- **Quando vale**: una miniatura vale per il file col suo percorso, la sua dimensione e la sua data di
  modifica. Un file cambiato ha una miniatura nuova. `Aggiorna` fatto a mano rifà quelle della
  cartella.
- **I limiti** sono due, lo spazio e i giorni, regolabili nella scheda Avanzate. Quando lo spazio
  finisce si cancellano le miniature delle cartelle non aperte da più tempo, una cartella per volta;
  passati i giorni si cancellano quelle delle cartelle non più aperte. I giorni si contano dall'ultima
  apertura.
- **Che cosa resta fuori**: i file su un'immagine disco e quelli su un disco cifrato quando il Mac non
  lo è, perché la miniatura sarebbe una copia leggibile; le foto piccole, che si leggono in fretta
  quanto la loro miniatura; le animazioni e le miniature con la luminosità HDR, che andrebbe persa; i
  file vettoriali. Con poco spazio libero sul disco non si salva niente.

## Aprire un'immagine e cambiare zoom

**Nel codice**: `Common/PictureDecoder.swift`, usato da `Common/ImageProcess.swift`.
**Prove**: `Tests/run_picture_decoder_checks.py` e, nell'app, le parti `avif`, `formats` e `ready` di
`Tests/run_in_app_checks.py`.

- **Una lettura per tutte le misure.** PNG, WebP, TIFF, PSD, JPEG 2000, TGA, AVIF e RAW si
  decodificano una volta; ogni misura dello zoom è una copia fatta dai pixel in memoria. JPEG, HEIC e
  BMP si aprono alla misura della finestra, che macOS ricava dal file più in fretta di una lettura
  intera; i pixel interi si preparano subito dopo, in secondo piano, e servono a tutto lo zoom. Chi
  passa da un'immagine all'altra con le frecce non li aspetta e non li fa leggere.
- **Mai sul thread dell'interfaccia.** I pixel sono pronti prima del disegno, anche al 100%.
- **La fila va per bisogno**: prima l'immagine sullo schermo, poi le vicine, poi le miniature. Quando
  l'immagine cambia, ciò che si preparava per quella di prima lascia la fila.
- **La memoria ha un limite**, e si libera dopo la chiusura del visualizzatore o quando macOS la
  chiede. L'immagine sullo schermo resta sempre.
- **Che cosa passa da un'altra strada**: i file con più immagini (le animazioni), i colori PQ e HLG,
  che Core Image legge dal file, e le immagini troppo grandi per la memoria del Mac. Un file che non
  si può leggere così è ricordato, e non fa aspettare due volte.

### Preparare prima

- **L'immagine selezionata da sola nella griglia** (`ViewControllerExtension/ReadyToOpen.swift`) si
  prepara in secondo piano dopo un istante, alla misura in cui si aprirà. Non succede con i file su un
  disco esterno, col risparmio energetico di macOS e mentre la griglia carica ancora le miniature.
- **Nel visualizzatore** (`preloadLargeImage` in `ViewControllerExtension/LargeImage.swift`) si
  preparano le immagini vicine, di più dal lato verso cui si va.
- **All'avvio da un file** la finestra non aspetta un'immagine lenta: si apre con la miniatura, se c'è
  sul disco, e l'immagine arriva appena è pronta.

## Misurare

`python3 Tests/run_in_app_checks.py --only times --files <cartella>` dice, per ogni immagine della
cartella, quanto ci mette ad aprirsi e a cambiare zoom nella copia di prova dell'app. Le misure si
fanno col Mac a riposo, perché una compilazione o un'altra prova le raddoppiano.
