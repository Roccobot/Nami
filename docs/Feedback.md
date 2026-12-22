# Feedback Nami

Versione **1.3.0**: SVG con testo e ombre resi da WebKit, icona nuova col sole e il cielo color carta, primo aggiornamento automatico; sopra le novità della 1.2.1 (aggiornamento automatico, Informazioni su Nami, scheda Info) e della 1.2.0 (finestra unica e schede, barra e pannello delle informazioni, tema e lingua al volo, Name Mangler, testi italiani rivisti).
[il DF](https://nami-feedback.roccobot-b90.workers.dev/feedback).
Commit prodotto su `main`: `41a6b9a` (1.3.0), sopra `6fb3f65` (1.2.1) e `2c907e5` (1.2.0).

La [guida di manutenzione](Feedback-maintenance.md) spiega come prendere in carico il giro.
Giro **1.3.0**: le prove ancora aperte della 1.2.0 e della 1.2.1 più tre nuove, tutte nella 1.3.0 che la tua Nami 1.2.1 propone da sola.
Prosegue il giro **1.2.0**.

| Voce | Stato | Commento dell'utente | Azione successiva |
|---|---|---|---|
| 1.2.0-02 | Non provato | | Attendere il collaudo. |
| 1.2.0-03 | Non provato | | Attendere il collaudo. |
| 1.2.0-04 | Non provato | | Attendere il collaudo. |
| 1.2.0-05 | Non provato | | Attendere il collaudo. |
| 1.2.0-06 | Non provato | | Attendere il collaudo. |
| 1.2.0-07 | Non provato | | Attendere il collaudo. |
| 1.2.0-08 | Non provato | | Attendere il collaudo. |
| 1.2.0-09 | Non provato | | Attendere il collaudo. |
| 1.2.0-10 | Non provato | | Attendere il collaudo. |
| 1.2.0-11 | Non provato | | Attendere il collaudo. |
| 1.2.0-12 | Non provato | | Attendere il collaudo. |
| 1.2.0-13 | Non provato | | Attendere il collaudo. |
| 1.2.1-01 | Non provato | | Attendere il collaudo. |
| 1.2.1-02 | Non provato | | Attendere il collaudo. |
| 1.2.1-03 | Non provato | | Attendere il collaudo. |
| 1.3.0-01 | Non provato | | Attendere il collaudo. |
| 1.3.0-02 | Non provato | | Attendere il collaudo. |
| 1.3.0-03 | Non provato | | Attendere il collaudo. |

## 1. File aperti da fuori nella finestra usata per ultima

La prima volta, copia il percorso della cartella col pulsante Copia, poi nel Finder premi `⌘⇧G`, `⌘V` e Invio: `~/Developer/_TestFiles/Nami/Prove-1.2.0`. Con Nami aperto, nel Finder fai clic destro su Japan 001.jpg e scegli Apri con › Nami. **1.** Il file si apre in una scheda nuova della finestra che hai usato per ultima, della stessa misura e nello stesso posto: niente finestre nuove. **2.** Spostala e ridimensionala, poi apri allo stesso modo Japan 002.jpg: né la finestra né l'immagine saltano. **3.** In Nami › Impostazioni, scheda Generale, alla riga Finestre disattiva Crea schede al volo e apri Japan 004.jpg: il file prende il posto di quello della scheda attiva. Alla fine riattiva la casella.

## 2. All'avvio una finestra sola, dov'era l'ultima

Apri due finestre con File › Nuova finestra e mettile in due punti diversi dello schermo. Usa per ultima quella a destra, poi chiudi Nami con `⌘Q`. **1.** Alla riapertura c'è una finestra sola, nel punto e con la misura di quella usata per ultima. **2.** Se usi un secondo monitor, ripeti con l'ultima finestra sul monitor esterno e staccalo prima di riaprire Nami: la finestra compare sullo schermo che resta, intera.

## 3. L'immagine segue la finestra

Nella cartella `~/Developer/_TestFiles/Nami/Prove-1.2.0` fai doppio clic su Japan 003.jpg per aprirla in grande. Trascina lentamente l'angolo in basso a destra della finestra, prima stringendola e poi allargandola. **1.** L'immagine si adatta mentre trascini, senza scatti. **2.** Quando lasci il mouse l'immagine è nitida. **3.** Ingrandisci al 100% col cursore in basso a destra e ridimensiona di nuovo: l'ingrandimento resta al 100%. Prova anche con la vista divisa, se la usi.

## 4. Più file insieme: cartella, selezione o schede

In Nami › Impostazioni, scheda Generale, la tendina Quando apri più file insieme ha tre scelte: Cartella, Selezione e Più schede. Per ogni scelta, nel Finder seleziona Japan 001.jpg, Japan 002.jpg e Japan 004.jpg nella cartella `~/Developer/_TestFiles/Nami/Prove-1.2.0` e trascinali sull'icona di Nami nel Dock. **1.** Con Cartella Nami apre la cartella del primo file, con tutte le foto. **2.** Con Selezione la griglia mostra solo i tre file, e le frecce passano solo da uno all'altro finché non cambi cartella. **3.** Con Più schede ogni file si apre in una scheda sua. **4.** Sempre con Più schede, seleziona tutti i dodici file JPEG della cartella: prima di aprirli Nami chiede Vuoi aprire 12 schede insieme?. Alla fine torna a Cartella.

## 5. Nuova finestra, centrata o massimizzata

Scegli File › Nuova finestra (`⌘N`). **1.** Si apre una finestra al 70% dello schermo, centrata, sulla cartella dell'avvio (Cartella iniziale o Ultima cartella aperta, come nella scheda Generale). **2.** Fai clic destro sull'icona di Nami nel Dock: anche lì c'è Nuova finestra. **3.** Nella scheda Generale, alla riga Nuova finestra scegli Massimizzata e premi di nuovo `⌘N`: la finestra occupa tutto lo schermo, senza passare al tutto schermo. Alla fine torna a 70% dello schermo, centrata.

## 6. Barra sotto l'immagine grande

Apri Japan 003.jpg in grande. Sotto l'immagine c'è una barra sottile. **1.** A sinistra: posizione (3/12), nome, peso, larghezza × altezza con bit per pixel e proporzioni, misura di stampa. **2.** A destra: le coordinate del puntatore, che cambiano mentre lo muovi sull'immagine, e il cursore dell'ingrandimento con la percentuale, dal 50% al 1000%. **3.** Fermando il puntatore sui campi compaiono i suggerimenti, nella lingua di Nami. **4.** Apri Kyoto.mp4: la barra mostra solo posizione, nome, peso e misure. **5.** Nessun campo è troncato, anche in una finestra stretta.

## 7. Informazioni come in AIV, con gli altri campi

Nella griglia seleziona Japan 003.jpg e premi I: si apre la finestra Informazioni, con i campi e l'ordine di AIV per Android. **1.** Fai clic su un valore: compare l'avviso Valore copiato, e il valore è negli appunti. **2.** Sotto i campi, Mostra altri campi aggiunge obiettivo, fotocamera, i blocchi EXIF, XMP / IPTC e video, chiusi di serie; Mostra meno campi li nasconde. **3.** Chiudi e riapri la finestra: Nami ricorda la scelta. **4.** Apri la foto in grande e premi I: lo stesso pannello compare nell'angolo in basso a destra, e scorre se i campi non entrano. **5.** Ripeti con Kyoto.mp4: codifica video, fotogrammi e durata.

## 8. Tema chiaro o scuro con ⌃⌘T

Scegli Vista › Cambia tema (`⌃⌘T`). **1.** Nami passa al tema opposto a quello di macOS e lo dice con un avviso in sovrimpressione: Tema scuro o Tema chiaro. **2.** Premi di nuovo `⌃⌘T`: Nami torna al tema di macOS, con l'avviso Tema di macOS. **3.** La scorciatoia funziona anche con le impostazioni aperte davanti e senza finestre aperte.

## 9. Lingua di macOS e inglese con ⌃⌘L

Con macOS in italiano, Nami è in italiano, e nella scheda Generale non c'è più il menu della lingua. Scegli Vista › Inglese o lingua di macOS (`⌃⌘L`). **1.** Menu, finestre e impostazioni passano subito all'inglese, senza riavvio, con l'avviso Language: English. **2.** Premi di nuovo `⌃⌘L`: Nami torna all'italiano con l'avviso Lingua di macOS (italiano). **3.** Chiudi e riapri Nami: resta l'ultima lingua scelta. Alcune voci dei menu di macOS (per esempio Servizi e Nascondi) restano nella lingua dell'avvio fino alla riapertura.

## 10. Rinomina di più file con Name Mangler

In Nami › Impostazioni, scheda Azioni, sotto Tasto Invio attiva Usa Name Mangler per rinominare. Nella griglia seleziona tre foto e premi Invio. **1.** Si apre Name Mangler con i tre file. **2.** Con una foto sola resta la rinomina di Nami. **3.** Con la casella disattivata, Nami rinomina tutti i file selezionati con un nome di base e un numero in coda (nome_1.jpg), ma il riquadro mostra solo il nome del primo file. Prova sulle copie: duplica le foto nel Finder (`⌘D`) prima di rinominarle.

## 11. Peso dei file come nel Finder

Apri Japan 003.jpg in grande. **1.** Il peso nella barra e nel pannello delle informazioni è scritto come nel Finder: KB e MB in multipli di 1000, con la virgola decimale (per esempio 8,4 MB). **2.** Nel Finder seleziona lo stesso file e premi `⌘I`: il peso coincide.

## 12. Cestino con Ripristina

Nel Finder duplica Japan 012.jpg (`⌘D`). In Nami fai clic destro sulla copia e scegli Sposta nel Cestino. **1.** Se macOS chiede il permesso di controllare il Finder, il messaggio dice: Nami usa il Finder per spostare i file nel Cestino, così puoi riportarli dov'erano con 'Ripristina'. **2.** Nel Cestino, fai clic destro sulla copia e scegli Ripristina: il file torna nella cartella di prova.

## 13. Informazioni su Nami al centro dello schermo

Dopo l'aggiornamento alla 1.3.0 (prova 16), scegli Nami › Informazioni su Nami. **1.** Il pannello di macOS si apre al centro dello schermo, con l'icona nuova e Versione 1.3.0 (3). **2.** Se usi un secondo monitor, sposta la finestra di Nami sull'altro schermo e riapri il pannello: si apre al centro di quello schermo.

## 14. Controlla aggiornamenti

Nel menu Nami, subito sotto Informazioni su Nami, c'è Controlla aggiornamenti…. Dopo l'aggiornamento alla 1.3.0 (prova 16), sceglilo. **1.** Dopo qualche secondo una finestra dice che hai già la versione più recente. **2.** Chiudi e riapri Nami: all'avvio nessuna finestra chiede se cercare gli aggiornamenti, perché il controllo è attivo di serie e avviene una volta al giorno senza disturbare.

## 15. Scheda Info delle impostazioni

Apri Nami › Impostazioni e scegli l'ultima scheda, Info. **1.** In alto l'icona nuova, il nome Nami e Versione 1.3.0. **2.** Al centro Librerie e risorse: FlowVision, FFmpegKit, Sparkle, SDWebImage, SDWebImageWebPCoder, BTree, Settings e libwebp, ognuna con la sua licenza. **3.** In fondo App creata da Rocco 'Roccobot' Casadei, 2026, il link roccobot.me, che apre il sito, e il timbro turchese: il kanji dell'onda con sotto 'nami' in hiragana, in una cornice verticale. **4.** Con il tema opposto (`⌃⌘T`) e in inglese (`⌃⌘L`) la scheda resta leggibile e nessun testo è troncato.

## 16. Aggiornamento automatico dalla 1.2.1

Questa volta non scarichi niente: apri la Nami 1.2.1 che hai e scegli Nami › Controlla aggiornamenti…, oppure aspetta il controllo del giorno. **1.** Si apre la finestra È disponibile una nuova versione di Nami!, con le note della 1.3.0 in italiano. **2.** Scegli Installa: Nami scarica l'aggiornamento e propone Installa e Riavvia. **3.** Sceglilo: Nami si chiude e si riapre da sola nella 1.3.0, nella stessa cartella, senza avvisi di macOS sulle app scaricate da Internet. **4.** Nami › Informazioni su Nami dice Versione 1.3.0 (3).

## 17. Icona col sole e il cielo color carta

Dopo l'aggiornamento, nel Dock l'icona di Nami ha l'onda blu, il sole rosso e il cielo color carta. **1.** Il sole finisce dietro il mare: sotto la linea del mare non se ne vede il bordo, e il bianco in cima al mare è tenue e sfumato. **2.** Nel Finder, nella cartella in cui hai l'app, l'icona è la stessa nella vista a icone e in quella a elenco. **3.** In Impostazioni di Sistema › Aspetto scegli lo stile scuro delle icone: il cielo diventa blu notte, mare e onda più scuri, il sole resta rosso. **4.** Con gli stili trasparente e colorato il cielo sparisce e resta il fondo di vetro di macOS, e il sole non si vede attraverso il mare. Alla fine torna allo stile che usi di solito.

## 18. SVG con testo e ombre

La prima volta, copia il percorso della cartella col pulsante Copia, poi nel Finder premi `⌘⇧G`, `⌘V` e Invio: `~/Developer/_TestFiles/Nami/Prove-1.3.0`. Apri la cartella in Nami. **1.** Nella griglia ci sono otto SVG; le miniature con testo possono comparire un attimo dopo le altre. **2.** In 01 Stili nel testo la parola verde è verde, grassetto è in grassetto, corsivo è in corsivo, centrato è al centro e spaziato è rosso, con le lettere distanziate. **3.** In 02 Font incorporato le due righe sono nel carattere contenuto nel file, diverso dall'Helvetica delle altre prove. **4.** In 03 Testo su curva e sfocato la frase segue l'arco, sfocato è sfocato e contorno ha solo il bordo blu. **5.** In 04 Testo di Illustrator ci sono tre righe una sotto l'altra, la seconda in Georgia grassetto. **6.** In 05 Testo su trasparenza la parola Trasparente è arancione, senza un riquadro bianco intorno. **7.** In 06 Filtri senza testo il cerchio rosso è sfocato, il quadrato blu ha l'ombra e il rettangolo verde ha un foro rotondo. **8.** Apri 02 in grande e ingrandisci fino al 400%: il testo resta nitido. **9.** Chiudi Nami, poi nel Finder fai clic destro su 01 Stili nel testo.svg e scegli Apri con › Nami: il file si apre in grande, e dopo un istante il testo ha i suoi stili.

## Domande

### d-modello-colore · Modello di colore e Metodo colore

Fra gli altri campi delle informazioni c'è Modello di colore (per esempio RGB), che ripete il campo Metodo colore delle righe di AIV.

**C1**: togliere Modello di colore dagli altri campi.

**C2**: tenerlo, perché a volte dice qualcosa di più (per esempio Gray o CMYK coi profili).

Parere: **C1**, perché Metodo colore dice già lo stesso con le parole di AIV, e due righe uguali fanno pensare a due dati diversi.

### d-secondi · I secondi nelle date

Nelle righe di AIV le date sono senza secondi; negli altri campi le date dei blocchi EXIF hanno anche i secondi.

**C1**: togliere i secondi anche dagli altri campi.

**C2**: lasciarli dove ci sono, perché i blocchi EXIF riportano il dato com'è nel file.

Parere: **C2**, perché negli altri campi conta il dato esatto, e i secondi servono a distinguere gli scatti a raffica.

## Etichette testuali

### e-info-nami · Informazioni su Nami, aggiornamenti e scheda Info
<!-- chiavi:
App by Rocco 'Roccobot' Casadei, 2026
Check for Updates…
Libraries and Resources
Version %@
-->
App creata da Rocco 'Roccobot' Casadei, 2026   (nuovo · en: App by Rocco 'Roccobot' Casadei, 2026)
Controlla aggiornamenti…   (nuovo · en: Check for Updates…)
Librerie e risorse   (nuovo · en: Libraries and Resources)
Versione %@   (nuovo · en: Version %@)

### e-accesso-finder · Richiesta di accesso al Finder, per il Cestino
<!-- chiavi:
InfoPlist/NSAppleEventsUsageDescription
-->
Nami usa il Finder per spostare i file nel Cestino, così puoi riportarli dov'erano con 'Ripristina'.   (nuovo · en: Nami uses the Finder to move files to the Trash, so you can return them with 'Put Back'.)

### e-finestre · Finestre e schede: menu File, Dock e impostazioni Generali
<!-- chiavi:
%d%% of the screen, centered
Create tabs on the fly
Maximized
Multiple tabs
New Window
New window:
Open %d tabs?
Selection
When opening multiple files:
Windows:
-->
%d%% dello schermo, centrata   (nuovo · en: %d%% of the screen, centered)
Crea schede al volo   (nuovo · en: Create tabs on the fly)
Massimizzata   (nuovo · en: Maximized)
Più schede   (nuovo · en: Multiple tabs)
Nuova finestra   (nuovo · en: New Window)
Nuova finestra:   (nuovo · en: New window:)
Vuoi aprire %d schede insieme?   (nuovo · en: Open %d tabs?)
Selezione   (nuovo · en: Selection)
Quando apri più file insieme:   (nuovo · en: When opening multiple files:)
Finestre:   (nuovo · en: Windows:)

### e-barra-immagine · Barra sotto l'immagine grande, suggerimenti
<!-- chiavi:
Print size at %d DPI
Width × height (aspect ratio)
Width × height × bits per pixel (aspect ratio)
Zoom level
-->
Misura di stampa a %d DPI   (nuovo · en: Print size at %d DPI)
Larghezza × altezza (proporzioni)   (nuovo · en: Width × height (aspect ratio))
Larghezza × altezza × bit per pixel (proporzioni)   (nuovo · en: Width × height × bits per pixel (aspect ratio))
Ingrandimento   (nuovo · en: Zoom level)

### e-lingua-tema · Lingua e tema: menu Vista e avvisi
<!-- chiavi:
Change Theme
Dark theme
English or macOS Language
Language: English
Light theme
macOS language (%@)
macOS theme
switchToDarkMode
switchToLightMode
switchToSystemTheme
Main/BIe-WV-g2r.title
Main/I6E-O3-RVP.title
Main/iPW-fb-GmX.title
-->
Cambia tema   (nuovo · en: Change Theme)
Tema scuro   (nuovo · en: Dark theme)
Inglese o lingua di macOS   (nuovo · en: English or macOS Language)
Lingua: inglese   (nuovo · en: Language: English)
Tema chiaro   (nuovo · en: Light theme)
Lingua di macOS (%@)   (nuovo · en: macOS language (%@))
Tema di macOS   (nuovo · en: macOS theme)
Tema scuro   (prima: Modalità scura · en: Dark Mode)
Tema chiaro   (prima: Modalità chiara · en: Light Mode)
Tema di macOS   (prima: Usa l'aspetto di sistema · en: Match System)

### e-name-mangler · Rinomina con Name Mangler: impostazioni Azioni e avvisi
<!-- chiavi:
Name Mangler isn't responding
Requires Name Mangler, which isn't installed.
Use Name Mangler to rename
-->
Name Mangler non risponde   (nuovo · en: Name Mangler isn't responding)
Serve Name Mangler, che non è installato.   (nuovo · en: Requires Name Mangler, which isn't installed.)
Usa Name Mangler per rinominare   (nuovo · en: Use Name Mangler to rename)

### e-info-nuovi · Informazioni: campi nuovi, pulsante e avvisi
<!-- chiavi:
%d bit/channel
%d bits
%d colors
%d m a.s.l.
1 color
Altitude
Audio codec
Color mode
Coordinates
Date taken
Encoding
File name copied
Format
Frame
Frames
Grayscale
Indexed color
Information
interlaced
Last modified
Pixels
progressive
Shot
Show fewer fields
Show more fields
Value copied
Video codec
With more than one item selected, 'Rename' opens them in Name Mangler.
with transparency
-->
%d bit/canale   (nuovo · en: %d bit/channel)
%d bit   (nuovo · en: %d bits)
%d colori   (nuovo · en: %d colors)
%d m s.l.m.   (nuovo · en: %d m a.s.l.)
1 colore   (nuovo · en: 1 color)
Altitudine   (nuovo · en: Altitude)
Codifica audio   (nuovo · en: Audio codec)
Metodo colore   (nuovo · en: Color mode)
Coordinate   (nuovo · en: Coordinates)
Data di scatto   (nuovo · en: Date taken)
Codifica   (nuovo · en: Encoding)
Nome del file copiato   (nuovo · en: File name copied)
Formato   (nuovo · en: Format)
Fotogramma   (nuovo · en: Frame)
Fotogrammi   (nuovo · en: Frames)
Scala di grigio   (nuovo · en: Grayscale)
Colore indicizzato   (nuovo · en: Indexed color)
Informazioni   (nuovo · en: Information)
interlacciato   (nuovo · en: interlaced)
Ultima modifica   (nuovo · en: Last modified)
Pixel   (nuovo · en: Pixels)
progressivo   (nuovo · en: progressive)
Scatto   (nuovo · en: Shot)
Mostra meno campi   (nuovo · en: Show fewer fields)
Mostra altri campi   (nuovo · en: Show more fields)
Valore copiato   (nuovo · en: Value copied)
Codifica video   (nuovo · en: Video codec)
Con più elementi selezionati, 'Rinomina' li apre in Name Mangler.   (nuovo · en: With more than one item selected, 'Rename' opens them in Name Mangler.)
con trasparenza   (nuovo · en: with transparency)

### e-info-rivisti · Informazioni: campi rivisti
<!-- chiavi:
AudioMetadata-ChannelLayout
AudioMetadata-CodecName
Exif-CameraModel
Exif-FileAddedTime
Exif-FileCreatedTime
Exif-FileModifiedTime
Exif-Flash-Off
Exif-Flash-On
Exif-FocalLenIn35mmFilm
Exif-LensModel
Exif-TIFFDateTime
File Info
VideoMetadata-CodecName
VideoMetadata-CreationTime
VideoMetadata-FormatName
VideoMetadata-PixelFormat
-->
Disposizione dei canali   (prima: Disposizione canali · en: Channel Layout)
Nome del codec   (prima: Nome codec · en: Codec Name)
Modello della fotocamera   (prima: Modello Fotocamera · en: Camera Model)
Data di aggiunta del file   (prima: Ora di aggiunta del file · en: File Added Time)
Data di creazione del file   (prima: Orario di creazione del file · en: File Created Time)
Data di modifica del file   (prima: Ora di Modifica del File · en: File Modified Time)
Non scattato   (prima: Spento · en: Off)
Scattato   (prima: Acceso · en: On)
Lunghezza focale (35 mm)   (prima: Lunghezza focale (35mm) · en: Focal Length (35mm))
Modello dell'obiettivo   (prima: Modello obiettivo · en: Lens Model)
Data e ora TIFF   (prima: Ora e data TIFF · en: TIFF Date Time)
Informazioni sul file   (prima: Informazioni file · en: File Info)
Data di creazione   (prima: Ora di creazione · en: Creation Time)
Nome del formato   (prima: Nome formato · en: Format Name)
Formato dei pixel   (prima: Formato pixel · en: Pixel Format)

### e-vista · Menu Vista: viste, miniature e modalità
<!-- chiavi:
Border Thickness
Cell Padding
Corner Radius
Custom Layout Style
Custom Layout Style...
Default Thumbnail Size
Enable Recursive Mode
Equalize Panes
Filename Font Size
Grid View
Justified View
Line Space Adjustment
Non-Grid View
Portable Browsing Mode
Portable Mode: Off
Portable Mode: On
Recursive Mode
recursive-mode-nodirection
Thumbnail Size
Use Full Path in Window Title
View
Main/EGa-rJ-Y1T.title
Main/fvS-p0-m10.title
Main/H8h-7b-M4v.title
Main/HyV-fh-RgO.title
Main/rIE-So-qGu.title
Main/SAw-E9-7Mm.title
-->
Spessore del bordo   (prima: Spessore bordo · en: Border Thickness)
Spazio tra le celle   (prima: Spaziatura tra celle · en: Cell Padding)
Raggio degli angoli   (prima: Raggio angolare · en: Corner Radius)
Stile di layout personalizzato   (prima: Stile di Layout Personalizzato · en: Custom Layout Style)
Stile di layout personalizzato…   (prima: Stile di layout personalizzato... · en: Custom Layout Style...)
Dimensione predefinita delle miniature   (prima: Dimensione predefinita della miniatura · en: Default Thumbnail Size)
Attiva la modalità ricorsiva   (prima: Abilita modalità ricorsiva · en: Enable Recursive Mode)
Uniforma i riquadri   (prima: Pareggia i riquadri · en: Equalize Panes)
Dimensione del nome dei file   (prima: Dimensione carattere nome file · en: Filename Font Size)
Vista a griglia   (prima: Vista griglia · en: Grid View)
Vista giustificata   (prima: Visualizzazione giustificata · en: Justified View)
Spazio tra le righe   (prima: Regolazione dello spazio tra le righe · en: Line Space Adjustment)
Vista non a griglia   (prima: Visualizzazione non a griglia · en: Non-Grid View)
Modalità portatile   (prima: Modalità di Navigazione Portatile · en: Portable Browsing Mode)
Modalità portatile disattivata   (prima: Modalità Portatile: Disattivata · en: Portable Mode: Off)
Modalità portatile attivata   (prima: Modalità Portatile: Attivata · en: Portable Mode: On)
Modalità ricorsiva   (prima: Modalità Ricorsiva · en: Recursive Mode)
In modalità ricorsiva non puoi passare alla cartella successiva o precedente.   (prima: In modalità ricorsiva, l'azione per trovare la cartella successiva/precedente non può essere eseguita · en: In recursive mode, the action to find the next/previous folder cannot be performed.)
Dimensione delle miniature   (prima: Dimensione della miniatura · en: Thumbnail Size)
Usa il percorso completo nel titolo della finestra   (prima: Utilizza il percorso completo nel titolo della finestra · en: Use Full Path in Window Title)
Vista   (prima: Visualizza · en: View)

### e-immagine · Immagine grande e video: zoom, rotazione, riproduzione
<!-- chiavi:
A-B Loop
A-B Loop Active
A-B Loop Cancel
A-B Loop: A
A-B Loop: A Greater than B
A-B Loop: B
Adjust Window to Actual Image Size
Adjust Window to Current Image Size
Close (Double Click)
Custom Zoom Ratio...
Custom Zoom Step...
Disable Automatic Play
Disable Automatic Scroll
Enable Automatic Play
Enable Automatic Scroll
Enable HDR
Enter Full Screen
Exit Full Screen
Have Reached the Last
Lock Mirror
Lock Zoom
Mirror Flip
pan-zoom
Pin Window
Pin Window to Top
RAW Uses Exif Embedded Thumbnail
Remember Position: Disabled
Remember Position: Enabled
Render Original RAW
Rotate %d°
Sequential Playback
Sequential Playback: Disabled
Sequential Playback: Enabled
Show Exif
Stop
switchToActualSize
switchToFitToWindow
Unpin Window from Top
Zoom Out
Main/4J7-dP-txa.title
Main/6gk-QR-1IE.title
Main/9zb-jY-FJF.title
Main/aEU-QL-iYf.title
Main/d9h-3l-mAH.title
Main/gd3-kJ-Wxy.title
Main/k1x-0c-asG.title
Main/kyz-IP-P6r.title
Main/pzo-yf-TTx.title
Main/rTb-Na-yZj.title
-->
Ripetizione A-B   (prima: Loop A-B · en: A-B Loop)
Ripetizione A-B attiva   (prima: Loop A-B attivo · en: A-B Loop Active)
Ripetizione A-B annullata   (prima: Loop A-B annullato · en: A-B Loop Canceled)
Ripetizione A-B: A   (prima: Loop A-B: A · en: A-B Loop: A)
Ripetizione A-B: il punto A è dopo il punto B   (prima: Loop A-B: A maggiore di B · en: A-B Loop: A Greater than B)
Ripetizione A-B: B   (prima: Loop A-B: B · en: A-B Loop: B)
Adatta la finestra alle dimensioni reali dell'immagine   (prima: Adatta la finestra alla dimensione reale dell'immagine · en: Adjust Window to Actual Image Size)
Adatta la finestra alle dimensioni attuali dell'immagine   (prima: Adatta finestra alla dimensione attuale dell'immagine · en: Adjust Window to Current Image Size)
Chiudi (doppio clic)   (prima: Chiudi (Doppio clic) · en: Close (Double Click))
Livello di zoom personalizzato…   (prima: Rapporto zoom personalizzato... · en: Custom Zoom Ratio...)
Passo di zoom personalizzato…   (prima: Passaggio zoom personalizzato... · en: Custom Zoom Step...)
Disattiva la riproduzione automatica   (prima: Disabilita riproduzione automatica · en: Disable Automatic Play)
Disattiva lo scorrimento automatico   (prima: Disabilita scorrimento automatico · en: Disable Automatic Scroll)
Attiva la riproduzione automatica   (prima: Abilita riproduzione automatica · en: Enable Automatic Play)
Attiva lo scorrimento automatico   (prima: Abilita Scorrimento Automatico · en: Enable Automatic Scroll)
Attiva HDR   (prima: Abilita HDR · en: Enable HDR)
Attiva modalità a tutto schermo   (prima: Entra a schermo intero · en: Enter Full Screen)
Disattiva modalità a tutto schermo   (prima: Esci dalla modalità a schermo intero · en: Exit Full Screen)
Sei già all'ultimo elemento   (prima: Sei già all'ultimo elemento · en: Already at the Last Item)
Blocca riflessione   (prima: Blocca il ribaltamento orizzontale · en: Lock Mirror)
Blocca zoom   (prima: Blocca Zoom · en: Lock Zoom)
Rifletti in orizzontale   (prima: Capovolgi orizzontalmente · en: Mirror Flip)
Sposta l'immagine con lo scorrimento dopo lo zoom   (prima: Sposta l'immagine con lo scorrimento dopo lo zoom · en: Activate Pan Scrolling After Zoom)
Mantieni in primo piano   (prima: Fissa finestra · en: Pin Window)
Finestra sempre in primo piano   (prima: Mantieni la finestra in primo piano · en: Pin Window to Top)
Usa la miniatura EXIF incorporata nei file RAW   (prima: Usa la miniatura Exif incorporata nei file RAW · en: RAW Uses Exif Embedded Thumbnail)
Ricorda posizione: disattivato   (prima: Ricorda posizione: disabilitato · en: Remember Position: Disabled)
Ricorda posizione: attivato   (prima: Ricorda posizione: abilitato · en: Remember Position: Enabled)
Mostra il RAW originale   (prima: Esegui rendering RAW originale · en: Render Original RAW)
Rotazione di %d°   (prima: Ruota di %d° · en: Rotate %d°)
Riproduzione sequenziale   (prima: Riproduzione Sequenziale · en: Sequential Playback)
Riproduzione sequenziale: disattivata   (prima: Riproduzione sequenziale: disabilitata · en: Sequential Playback: Disabled)
Riproduzione sequenziale: attivata   (prima: Riproduzione sequenziale: abilitata · en: Sequential Playback: Enabled)
Mostra i dati EXIF   (prima: Mostra Exif · en: Show Exif)
Interrompi   (prima: Ferma · en: Stop)
Apri le immagini alle dimensioni reali   (prima: Mostra le immagini a dimensioni reali di default · en: Image Default Actual Size)
Apri le immagini adattate alla finestra   (prima: Adatta le immagini alla finestra di default · en: Image Default Fit to Window)
Finestra non più in primo piano   (prima: Non tenere più la finestra in primo piano · en: Unpin Window from Top)
Riduci   (prima: Rimpicciolisci · en: Zoom Out)
Mantieni la finestra in primo piano   (prima: Mantieni la finestra attuale in primo piano · en: Keep Current Window on Top)

### e-ordinamento · Ordinamento
<!-- chiavi:
Added Date
Date Added
Sort by EXIF Info
Sort Folders First
Sort Using Full Path In Collection Mode
sort-addDateA
sort-addDateZ
sort-createDateZ
sort-exifDateA
sort-exifDateZ
sort-exifPixelA
sort-exifPixelZ
sort-extZ
sort-label-exifDate
sort-label-exifPixel
sort-modDateZ
sort-pathZ
sort-ratingZ
sort-sizeZ
sort-tagZ
-->
Data di aggiunta   (prima: Data aggiunta · en: Added Date)
Data di aggiunta   (prima: Data aggiunta · en: Date Added)
Ordina per dati EXIF   (prima: Ordina per informazioni EXIF · en: Sort by EXIF Info)
Ordina prima le cartelle   (prima: Ordina Cartelle Prima · en: Sort Folders First)
Ordina per percorso completo in modalità raccolta   (prima: Ordina usando il percorso completo in modalità raccolta · en: Sort Using Full Path In Collection Mode)
Data di aggiunta (decrescente)   (prima: Data aggiunta (Discendente) · en: Date Added (Descending))
Data di creazione (decrescente)   (prima: Data di creazione (Discendente) · en: Date Created (Descending))
Data EXIF   (prima: Data Exif · en: Exif Date)
Data EXIF (decrescente)   (prima: Data Exif (Discendente) · en: Exif Date (Descending))
Numero di pixel EXIF   (prima: Numero di pixel Exif · en: EXIF Pixel Count)
Numero di pixel EXIF (decrescente)   (prima: Numero di pixel Exif (Discendente) · en: EXIF Pixel Count (Descending))
Tipo di file (decrescente)   (prima: Tipo di file (Discendente) · en: File Type (Descending))
Data EXIF   (prima: Data Exif · en: EXIF Date)
Numero di pixel   (prima: Pixel Exif · en: Pixel Count)
Data di modifica (decrescente)   (prima: Data di modifica (Discendente) · en: Date Modified (Descending))
Nome file (decrescente)   (prima: Nome file (Discendente) · en: Filename (Descending))
Valutazione XMP (decrescente)   (prima: Valutazione XMP (Discendente) · en: XMP Rating (Descending))
Dimensione file (decrescente)   (prima: Dimensione file (Discendente) · en: File Size (Descending))
Tag del Finder (decrescente)   (prima: Tag del Finder (Discendente) · en: Finder Tags (Descending))

### e-file · File e cartelle: comandi, domande e avvisi
<!-- chiavi:
Add Current Folder
Are you sure you want to move xxx to xxx?
ask-to-delete
ask-to-delete-shift
cannot-copy-to-self
cannot-move-to-self
cannot-replace-source
copy-to-download
Directory does not exist
empty-enclose
Finder Alias
Follow Current Folder
has-exist-in-dest
input-new-textfile-name
Invalid current path
Invalid input, please enter a positive number
move-to-download
New Folder
New Text File
Only images can be edited
Open in Finder
Open in Terminal
Operation Logs
previous-folder
renaming-conflict
Share...
Success
You are about to open %d windows at once. Are you sure you want to continue?
Main/ExL-hL-CrO.title
Main/Mm8-sr-yAa.title
Main/zA0-N5-kvv.title
Main/zBc-1w-QcQ.title
-->
Aggiungi ai preferiti   (prima: Aggiungi cartella corrente · en: Add Current Folder)
Vuoi spostare '%1$@' in '%2$@'?   (prima: Sei sicuro di voler spostare '%1$@' in '%2$@'? · en: Are you sure you want to move '%1$@' to '%2$@'?)
Vuoi spostare questi file nel Cestino?   (prima: Sei sicuro di voler spostare questi file nel cestino? · en: Are you sure you want to move these files to the trash?)
Vuoi davvero eliminare definitivamente questi file? L'eliminazione non si può annullare.   (prima: Sei sicuro di voler eliminare definitivamente questi file? Questa azione non può essere annullata. · en: Are you sure you want to permanently delete these files? This action cannot be undone.)
Non puoi copiare un elemento in sé stesso o in una sua sottocartella.   (prima: Non è possibile copiare un file/cartella su se stesso o nella sua sottodirectory · en: Cannot copy a file/folder to itself or its subdirectory.)
Non puoi spostare un elemento in sé stesso o in una sua sottocartella.   (prima: Impossibile spostare un file/cartella in se stesso o nella sua sottodirectory. · en: Cannot move a file/folder to itself or its subdirectory.)
Non puoi sostituire l'elemento di origine né una cartella che lo contiene.   (prima: Non è possibile sostituire l'elemento di origine o una cartella che lo contiene. · en: Cannot replace the source item or a folder that contains it.)
Copia nella cartella 'Download'   (prima: Copia nella cartella 'Download' · en: Copy to 'Downloads' Folder)
La cartella non esiste   (prima: La directory non esiste · en: Directory does not exist)
(Nessun elemento)   (prima: (Vuoto) · en: (Empty))
Alias del Finder   (prima: Alias Finder · en: Finder Alias)
Segui la cartella attuale   (prima: Segui la cartella corrente · en: Follow Current Folder)
Nella cartella di destinazione esiste già un file chiamato '%@'.   (prima: Esiste già un file con il nome '%@' nella cartella di destinazione · en: A file named '%@' already exists in the destination folder.)
Inserisci il nome del file:   (prima: Si prega di inserire il nome del file: · en: Please enter the file name:)
Percorso attuale non valido   (prima: Percorso corrente non valido · en: Invalid current path)
Valore non valido: inserisci un numero positivo   (prima: Input non valido, inserisci un numero positivo · en: Invalid input, please enter a positive number)
Sposta nella cartella 'Download'   (prima: Sposta nella cartella 'Download' · en: Move to 'Downloads' Folder)
Nuova cartella   (prima: Nuova Cartella · en: New Folder)
Nuovo file di testo   (prima: Crea nuovo file di testo · en: New Text File)
Puoi modificare solo le immagini   (prima: Solo le immagini possono essere modificate · en: Only images can be edited)
Apri nel Finder   (prima: Apri in Finder · en: Open in Finder)
Apri nel Terminale   (prima: Apri nel terminale · en: Open in Terminal)
Registro delle operazioni   (prima: Registri delle operazioni · en: Operation Logs)
Cartella precedente   (prima: Cartella Precedente · en: Previous Folder)
Esiste già un file con questo nome. Scegli un altro nome.   (prima: Un file con questo nome esiste già. Si prega di scegliere un nome diverso. · en: A file with this name already exists. Please choose a different name.)
Condividi…   (prima: Condividi... · en: Share...)
Fatto   (prima: Successo · en: Success)
Vuoi aprire %d finestre insieme?   (prima: Stai per aprire %d finestre contemporaneamente. Sei sicuro di voler continuare? · en: You are about to open %d windows at once. Are you sure you want to continue?)
Vai alla cartella…   (prima: Vai alla cartella... · en: Go To Folder...)
Riapri l'ultima scheda chiusa   (prima: Riapri l'ultima scheda chiusa · en: Reopen Last Closed Tab)

### e-filtri · Filtri, riconoscimento del testo e indice
<!-- chiavi:
Cancel Filter
Clear All Filters
Current Filter
qrcode-recog-result
recognize-OCR
Scan & Update Enhanced Index
Scan Complete
-->
Rimuovi filtro   (prima: Annulla filtro · en: Cancel Filter)
Rimuovi tutti i filtri   (prima: Cancella tutti i filtri · en: Clear All Filters)
Filtro attuale   (prima: Filtro corrente · en: Current Filter)
Contenuto del codice QR   (prima: Risultato Riconoscimento Codice QR · en: QR Code Recognition Result)
Riconosci testo   (prima: Riconosci Testo · en: Recognize Text)
Scansiona e aggiorna l'indice avanzato   (prima: Scansiona e aggiorna l'indice avanzato · en: Scan & Update Enhanced Index)
Scansione completata   (prima: Scansione completa · en: Scan Complete)

### e-generale · Impostazioni, scheda Generale
<!-- chiavi:
Failed to set this app as the default for some file types:
This app is now the default for all specified file types.
GeneralSettingsViewController/1gS-Zy-0KS.title
GeneralSettingsViewController/6dV-cD-yRh.title
GeneralSettingsViewController/BFV-85-Ue3.title
GeneralSettingsViewController/dB2-6s-xY8.title
GeneralSettingsViewController/mMX-oZ-Z7y.title
GeneralSettingsViewController/nKY-fu-OXx.title
GeneralSettingsViewController/pPv-HR-smI.title
GeneralSettingsViewController/qe3-7u-Trn.title
GeneralSettingsViewController/QVF-Ku-2Zm.title
GeneralSettingsViewController/uga-eQ-cEz.title
GeneralSettingsViewController/x5i-CI-gSv.title
GeneralSettingsViewController/xbd-RA-zT3.title
-->
Non è stato possibile rendere Nami l'app predefinita per alcuni tipi di file:   (prima: Impossibile impostare questa app come predefinita per alcuni tipi di file: · en: Failed to set this app as the default for some file types:)
Ora Nami è l'app predefinita per tutti i tipi di file indicati.   (prima: Questa app è ora l'app predefinita per tutti i tipi di file specificati · en: This app is now the default for all specified file types.)
Suggerimenti:   (prima: Suggerimento: · en: Tooltip:)
Cartella iniziale   (prima: Pagina principale · en: Homepage)
Scegli la cartella…   (prima: Seleziona cartella... · en: Select Folder...)
Esci da Nami quando chiudi l'ultima finestra   (prima: Esci dall'applicazione quando chiudi l'ultima finestra · en: Quit Application When Closing Last Window)
Ultima cartella aperta   (prima: Ultima cartella · en: Last Folder)
Imposta come app predefinita   (prima: Imposta come applicazione predefinita · en: Set as Default Application)
Riavvia Nami per applicare le modifiche.   (prima: Riavvia l'applicazione affinché le modifiche abbiano effetto · en: Restart the application for changes to take effect.)
Mostra i suggerimenti al passaggio del mouse   (prima: Mostra descrizione al passaggio del mouse · en: Show Tooltip on Mouse Hover)
Comportamento all'apertura:   (prima: Comportamento di apertura: · en: Open Behavior:)
Apri Privacy e sicurezza   (prima: Apri Impostazioni Permessi · en: Open Permissions Settings)
Nascondi automaticamente il cursore a tutto schermo   (prima: Nascondi automaticamente il cursore a schermo intero · en: Auto Hide Cursor When Fullscreen)

### e-vista-impostazioni · Impostazioni, scheda Vista
<!-- chiavi:
CustomSettingsViewController/6Ac-mJ-ewA.title
CustomSettingsViewController/7aF-tg-6Qj.title
CustomSettingsViewController/7DQ-m2-6si.title
CustomSettingsViewController/Apw-rY-geq.title
CustomSettingsViewController/EBi-bb-P2R.title
CustomSettingsViewController/LhC-eA-T51.title
CustomSettingsViewController/Mne-y2-Qd1.title
CustomSettingsViewController/Nbp-B1-O0u.title
CustomSettingsViewController/pgf-uX-6Yv.title
CustomSettingsViewController/QHt-c1-9Ji.title
CustomSettingsViewController/yBn-Nt-UPF.title
-->
Nero a tutto schermo   (prima: Nero a schermo intero · en: Black when Full Screen)
Cartelle escluse:   (prima: Escludi Directory: · en: Exclude Directory:)
Opzioni della ricerca con Cmd + F, valide solo quando 'Regex' non è selezionata.   (prima: Opzioni per la ricerca con Cmd + F, efficaci solo in modalità di corrispondenza normale. · en: Options when using Cmd + F for search, only effective in normal matching mode.)
Cinese: cerca con le iniziali del pinyin   (prima: Per il cinese utilizza le iniziali in Pinyin per la ricerca · en: For Chinese Use Pinyin Initials for Search)
Navigazione ciclica   (prima: Navigazione in loop · en: Loop Browsing)
Cambia immagine con un clic sui bordi   (prima: Fare clic sui bordi per cambiare immagine · en: Click the Edges to Switch Images)
Mantieni la modalità ricorsiva e il filtro quando cambi cartella   (prima: Mantieni stato ricorsivo e filtro durante il cambio di directory · en: Keep Recursive and Filter State when Switching Directories)
Vista del video:   (prima: Visualizzazione video: · en: Video View:)
Vista dell'immagine:   (prima: Vista immagine: · en: Image View:)
Cinese: cerca con il pinyin completo   (prima: Per il cinese usa il pinyin completo per la ricerca · en: For Chinese Use Full Pinyin for Search)

### e-avanzate · Impostazioni, scheda Avanzate
<!-- chiavi:
Prefer Using Embedded Thumbnails
AdvancedSettingsViewController/1V0-bu-KPz.title
AdvancedSettingsViewController/a8Q-Mw-3Xn.title
AdvancedSettingsViewController/A97-Bz-qH3.title
AdvancedSettingsViewController/FwL-1J-M3z.title
AdvancedSettingsViewController/UN1-r8-SEh.title
-->
Preferisci le miniature incorporate   (prima: Preferire l'uso delle miniature incorporate · en: Prefer Using Embedded Thumbnails)
Non usare FFmpeg   (prima: Non utilizzare FFmpeg · en: Do Not Use FFmpeg)
Limite di memoria:   (prima: Limite utilizzo memoria: · en: Memory Usage Limit:)
Per i dischi rigidi meccanici e le unità di rete conviene 1. Per gli SSD esterni si può aumentare.   (prima: Per i dischi rigidi meccanici e le unità di rete, si consiglia di impostarlo su 1. Per gli SSD esterni, questo valore può essere aumentato adeguatamente. · en: For mechanical hard drives and network drives, it is recommended to set it to 1. For external SSDs, this value can be increased appropriately.)
Vale per l'SSD interno. Valori consigliati: da 4 a 8.   (prima: Questa impostazione si applica all'SSD interno. Si consiglia di impostarla tra 4 e 8. · en: This setting applies to internal SSD. It is recommended to set it between 4 and 8.)
Profondità di ricerca nelle cartelle:   (prima: Profondità di ricerca cartella: · en: Folder Search Depth:)

### e-tag · Impostazioni, scheda Tag
<!-- chiavi:
TaggingSettingsViewController/Elm-3Y-yxv.title
-->
Attiva l'indice avanzato   (prima: Abilita indice avanzato · en: Enable Enhanced Index)

### e-menu-macos · Voci di menu di macOS e Aiuto
<!-- chiavi:
Learn More...
Readme...
Settings...
Main/2h7-ER-AoG.title
Main/9yt-4B-nSM.title
Main/aXa-aM-Jaq.title
Main/BOF-NM-1cW.title
Main/buJ-ug-pKt.title
Main/Dv1-io-Yv7.title
Main/Gi5-1S-RQB.title
Main/hz2-CU-CR7.title
Main/KaW-ft-85H.title
Main/Kd2-mp-pUS.title
Main/LE2-aR-0XJ.title
Main/nCr-ZC-bbS.title
Main/Nop-qv-3GL.title
Main/OY7-WF-poV.title
Main/Oyz-dy-DGm.title
Main/Q5e-8K-NDq.title
Main/q09-fT-Sye.title
Main/R4o-n2-Eq4.title
Main/Vdr-fp-XzO.title
Main/VIY-Ag-zcb.title
Main/vmV-6d-7jI.title
Main/WeT-3V-zwk.title
Main/xQD-1f-W4t.title
Main/Ynk-f8-cLZ.title
Main/z7K-bZ-CoE.title
-->
Scopri di più…   (prima: Scopri di più... · en: Learn More...)
Istruzioni…   (prima: Istruzioni... · en: Readme...)
Impostazioni…   (prima: Impostazioni... · en: Settings...)
Alza   (prima: Aumenta · en: Raise)
Copia/incolla intelligente   (prima: Copia/Incolla intelligente · en: Smart Copy/Paste)
Font   (prima: Carattere · en: Font)
Impostazioni…   (prima: Preferenze… · en: Preferences…)
Usa selezione per trovare   (prima: Usa Selezione per Trova · en: Use Selection for Find)
Ortografia e grammatica   (prima: Ortografia e Grammatica · en: Spelling and Grammar)
Controlla il documento adesso   (prima: Controlla Documento Ora · en: Check Document Now)
Ripristina la versione salvata   (prima: Ripristina salvato · en: Revert to Saved)
Mostra tutte   (prima: Mostra tutto · en: Show All)
Porta tutto in primo piano   (prima: Porta Tutto in Primo Piano · en: Bring All to Front)
Avviso   (prima: Avvisa · en: Warn)
Contrai   (prima: Riduci a icona · en: Minimize)
Interrompi riproduzione   (prima: Interrompi Voce · en: Stop Speaking)
Mostra font   (prima: Mostra Font · en: Show Fonts)
Trova successivo   (prima: Trova Successivo · en: Find Next)
Ridimensiona   (prima: Zoom · en: Zoom)
Nascondi altre   (prima: Nascondi altri · en: Hide Others)
Centra   (prima: Centrato · en: Center)
Trasforma in maiuscolo   (prima: Maiuscolo · en: Make Upper Case)
Incolla e adegua lo stile   (prima: Incolla con stile corrispondente · en: Paste and Match Style)
Usa tutte   (prima: Usa tutto · en: Use All)
Avvia riproduzione   (prima: Inizia a parlare · en: Start Speaking)

### e-testo-01 · Cestino non disponibile in una cartella
<!-- chiavi:
ask-to-delete-external
-->
In questa cartella il Cestino non è disponibile. Gli elementi saranno eliminati subito, e l'eliminazione non si può annullare.

---
Prima: Questa directory non supporta lo spostamento nel cestino. Questi elementi verranno eliminati immediatamente e questa azione non può essere annullata.
Inglese: This directory does not support moving to the trash. These items will be deleted immediately and this action cannot be undone.

### e-testo-02 · Cestino senza accesso al Finder
<!-- chiavi:
ask-to-delete-nopermission
-->
Vuoi spostare gli elementi selezionati nel Cestino?

Nami non ha ancora l'autorizzazione 'Automazione' per controllare il Finder. Senza questa autorizzazione, Nami deve usare un'API di macOS che non conserva la posizione originale degli elementi.

Di conseguenza, nel Cestino il menu del tasto destro su questi elementi non conterrà 'Ripristina'.

---
Prima: Vuoi spostare gli elementi selezionati nel Cestino?

Nami non ha ancora ricevuto l'autorizzazione a controllare il Finder tramite 'Automazione'. Senza questa autorizzazione, Nami deve usare un'API di macOS che non conserva la posizione originale degli elementi.

Di conseguenza, quando fai clic con il tasto destro su questi elementi nel Cestino, nel menu non compare l'opzione 'Ripristina'.
Inglese: Are you sure you want to move the selected items to the Trash?

Nami hasn't been granted Automation permission to control Finder. Without this permission, Nami must use a macOS API that doesn't preserve the items' original locations.

As a result, 'Put Back' won't appear when you right-click these items in the Trash.

### e-testo-03 · Nota sotto Crea schede al volo
<!-- chiavi:
Each file you open from the Finder, the Dock or with 'Open…' goes to a new tab. When this is off, the file replaces the one in the active tab.
-->
Ogni file aperto dal Finder, dal Dock o con 'Apri…' va in una scheda nuova. Se la disattivi, sostituisce quello della scheda attiva.

---
Prima: (testo nuovo)
Inglese: Each file you open from the Finder, the Dock or with 'Open…' goes to a new tab. When this is off, the file replaces the one in the active tab.

### e-testo-04 · Nome già in uso nella rinomina in serie
<!-- chiavi:
file-exists-continue-batch-rename
-->
Un nome di questa serie è già in uso. Per esempio, se i nuovi nomi sono a_1.jpg, a_2.jpg e a_3.jpg ma a_2.jpg esiste già, Nami può saltare quel numero. Vuoi continuare con il primo numero libero?

---
Prima: I file rinominati in batch per numero di sequenza confliggono con file esistenti, ad esempio, i nuovi nomi dei file sono a_1.jpg, a_2.jpg, a_3.jpg... ma c'è già un file chiamato a_2.jpg. Il numero di sequenza dovrebbe essere incrementato automaticamente per continuare?
Inglese: A name in this batch is already in use. For example, if the new filenames are a_1.jpg, a_2.jpg, and a_3.jpg but a_2.jpg already exists, Nami can skip that number. Continue with the next available number?

### e-testo-05 · Suggerimento della prima apertura di un'immagine
<!-- chiavi:
first-time-use-prompt
-->
Fai doppio clic con il tasto sinistro per chiudere.
Immagine: tieni premuto il tasto destro o sinistro e scorri la rotella per ingrandire o ridurre.
Video: tieni premuto il tasto destro del mouse e trascina per spostarti nella riproduzione.

---
Prima: Fai doppio clic sul pulsante sinistro per chiudere.
Immagine: tieni premuto il pulsante destro o sinistro e scorri la rotellina per ingrandire o ridurre.
Video: tieni premuto il pulsante destro del mouse e trascina per regolare il progresso della riproduzione.
Inglese: Double-click the left button to close.
Image: Hold the right or left button and scroll the wheel to zoom in or out.
Video: Hold down the right mouse button and drag to adjust playback progress.

### e-testo-06 · Spiegazione delle miniature incorporate
<!-- chiavi:
gen-thumb-info
-->
- 'Preferisci le miniature incorporate': Nami usa per prime le miniature incorporate nei dati EXIF delle immagini. Hanno di solito una risoluzione più bassa, ma basta leggere l'inizio del file, e su un'unità di rete il caricamento è molto più veloce. Molte immagini scaricate da Internet non hanno i dati EXIF, tolti per alleggerire il file: per queste Nami genera miniature standard.

- 'Genera sempre miniature standard': Nami crea miniature di qualità media, di 512×512 pixel, e per farlo scarica il file per intero. I file RAW incorporano di solito miniature a risoluzione più alta, e anche in questa modalità Nami usa quelle.

- 'Genera sempre miniature HD': Nami disegna l'immagine alla misura esatta della miniatura. Conviene attivarla quando le miniature sono più grandi della dimensione predefinita, ma usa più memoria.

Di serie, Nami non genera le miniature per le cartelle su unità esterne: puoi cambiarlo in Impostazioni, scheda Avanzate.

---
Prima: - Con 'Preferire l'uso delle miniature incorporate', il programma dà la precedenza alle miniature incorporate nei dati EXIF delle immagini. Di solito hanno una risoluzione inferiore, ma consentono di leggere solo l'intestazione del file. Questo può velocizzare notevolmente il caricamento delle immagini da un'unità di rete. Nella maggior parte delle immagini online, i dati EXIF sono stati rimossi per ridurre le dimensioni del file. In questo caso il programma passa a 'Generare miniature standard'.

- 'Generare miniature standard' si riferisce alla creazione di miniature di qualità media con una dimensione di 512×512. In questo caso, è necessario scaricare l'intero contenuto del file. (Poiché le miniature incorporate nelle immagini RAW di solito hanno una risoluzione più alta, le loro miniature incorporate sono ancora preferite in questa modalità.)

- 'Generare miniature ad alta definizione' comporta il rendering preciso dell'immagine nell'area della miniatura, ed è consigliabile abilitare questa opzione quando la dimensione della miniatura è maggiore del valore predefinito. A questo punto, l'immagine ri-renderizzata può consumare più memoria.

Inoltre, le miniature non vengono generate per le cartelle su unità esterne per impostazione predefinita. Si prega di andare su 'Impostazioni' -> 'Avanzate' per modificare le opzioni pertinenti.
Inglese: - 'Prefer using embedded thumbnails' refers to prioritizing the use of thumbnails embedded within the image's EXIF data, which typically have lower resolution. However, since only the file header content needs to be read, it can significantly improve the speed of reading images on a network drive. As most images on the internet have their EXIF data removed to reduce file size, the program will then switch to 'generate standard thumbnails.'

 - 'Generate standard thumbnails' refers to creating medium-quality thumbnails with a size of 512×512. In this case, the entire file content needs to be downloaded. (Since embedded thumbnails in RAW images usually have a higher resolution, their embedded thumbnails are still preferred in this mode.)

 - 'Generate high-definition thumbnails' involves rendering the image precisely in the thumbnail area, and it is recommended to enable this option when the thumbnail size is larger than the default value. At this point, the re-rendered image may consume more memory.

Additionally, thumbnails are not generated for folders on external drives by default. Please go to 'Settings' -> 'Advanced' to modify relevant options.

### e-testo-07 · Elementi con lo stesso nome
<!-- chiavi:
has-same-name-files-info
-->
Alcuni elementi selezionati hanno lo stesso nome. Vuoi rinominarli automaticamente?

Per esempio, tre file abc.jpg di cartelle diverse possono diventare abc.jpg, abc_2.jpg e abc_3.jpg nella cartella di destinazione. Se un nome è già in uso, Nami passa al primo numero libero.

Prima di continuare, controlla lo schema dei nomi.

---
Prima: Alcuni file o cartelle selezionati hanno lo stesso nome. Vuoi rinominarli automaticamente?

Ad esempio, tre file chiamati abc.jpg provenienti da cartelle diverse potrebbero chiamarsi abc.jpg, abc_2.jpg e abc_3.jpg nella cartella di destinazione. Se un nome è già in uso, verrà usato il numero successivo disponibile.

Prima di continuare, verifica che il formato dei nomi sia quello desiderato.
Inglese: Some of the selected items have the same name. Rename them automatically?

For example, three files named abc.jpg from different folders could become abc.jpg, abc_2.jpg, and abc_3.jpg in the destination folder.

Check the naming pattern before continuing.

### e-testo-08 · Spiegazione del registro delle operazioni
<!-- chiavi:
operation-logs-info
-->
Il registro elenca le operazioni sui file: eliminazioni, cambi di nome, spostamenti e incolla. Per ora è vuoto.

---
Prima: Registro delle operazioni di eliminazione, modifica del nome, spostamento e incollaggio dei file. Al momento non ci sono operazioni da mostrare.
Inglese: Records of file deletion, renaming, moving and pasting operations. There is currently no content.

### e-testo-09 · Spiegazione dello spostamento dopo lo zoom
<!-- chiavi:
pan-zoom-info
-->
Di serie, la rotella del mouse e lo scorrimento sul trackpad cambiano immagine. Con questa opzione attiva, quando l'immagine è ingrandita lo scorrimento la sposta: serve per guardare schermate lunghe o fumetti.

---
Prima: Il comportamento predefinito della rotella del mouse o dello scorrimento del touchpad è di cambiare immagini. Quando questa funzione è abilitata, dopo l'ingrandimento dell'immagine, il comportamento di scorrimento cambia in spostamento. Questo è generalmente utilizzato per visualizzare lunghe schermate o fumetti.
Inglese: The default behavior of the mouse wheel or touchpad scrolling is to switch images. When this feature is enabled, after the image is zoomed in, the scrolling behavior changes to panning. This is typically used for viewing long screenshots or comics.

### e-testo-10 · Spiegazione della modalità portatile
<!-- chiavi:
portable-mode-info
-->
In modalità portatile:
 - quando apri un'immagine, la finestra prende la misura dell'immagine con lo zoom attuale;
 - quando chiudi l'immagine, la finestra occupa una percentuale prefissata della larghezza utile dello schermo e un'altra dell'altezza.

---
Prima: In Modalità Portatile:
 - Quando apri un'immagine, la finestra si ridimensiona automaticamente in base alle dimensioni dell'immagine e alle impostazioni di zoom correnti.
 - Quando chiudi l'immagine, la larghezza e l'altezza della finestra vengono calcolate separatamente in base a percentuali predefinite della larghezza e dell'altezza disponibili sullo schermo.
Inglese: In Portable Mode:
 - When you open an image, the window automatically resizes based on the image dimensions and your current zoom settings.
 - When you close the image, the window uses a preset percentage of the available screen width and another of the available height.

### e-testo-11 · Spiegazione della valutazione XMP
<!-- chiavi:
rating-info
-->
**La valutazione XMP**
La valutazione XMP è un sistema universale per dare a un'immagine da 1 a 5 stelle e segnarne la priorità, ed è scritta nel campo xmp:Rating dei metadati.
È un metadato standard, non un formato di Nami, e la riconoscono molte app che supportano XMP.

**Che cos'è XMP**
XMP (Extensible Metadata Platform) è una specie di scheda scritta dentro l'immagine, che conserva informazioni come valutazioni, parole chiave e copyright.
EXIF registra soprattutto i parametri di scatto della fotocamera (es. tempo di esposizione, apertura, ISO); XMP contiene piuttosto descrizioni modificabili. Tutti e due si trovano nell'area dei metadati dell'immagine, ma in blocchi diversi, e possono convivere.

**File RAW e file sidecar XMP**
Nei formati comuni come JPEG e PNG, i dati XMP si scrivono senza rischi dentro il file originale. Per le foto RAW delle fotocamere digitali, invece, la prassi è non toccare il file originale e salvare le informazioni XMP, valutazione compresa, in un file a parte nella stessa cartella, con lo stesso nome dell'immagine ed estensione .xmp: il file sidecar.
Nella fotografia professionale i file sidecar conservano, oltre a valutazioni e tag, soprattutto le correzioni non distruttive applicate ai RAW (es. esposizione, bilanciamento del bianco e ritaglio in app come Lightroom), e anche copyright e parole chiave.
Per ora Nami non legge e non scrive i file sidecar .xmp.

**Nessuna valutazione**
Con 'Nessuna valutazione' Nami cancella il campo xmp:Rating, invece di scriverci 0: l'immagine resta senza valutazione.

**⚠️ Importante**
Impostare o cancellare una valutazione riscrive il file.
Di solito la data di modifica del file si aggiorna, e anche la dimensione può cambiare di poco, perché i metadati sono riscritti.
Se usi la data di modifica per sincronizzare, fare backup o ordinare, tienine conto prima di valutare molti file insieme.

---
Prima: **Informazioni sulla valutazione XMP**
Una valutazione XMP è un metodo universale di punteggio delle immagini che utilizza da 1 a 5 stelle per indicare la priorità dell'immagine, scritto nel campo xmp:Rating dei metadati.
È un metadato standard del settore, non un formato proprietario di Nami, e può essere riconosciuto da molte applicazioni software che supportano XMP.

**Cos'è XMP**
XMP (Extensible Metadata Platform) può essere inteso come una 'scheda informativa scritta nell'immagine', comunemente usata per memorizzare informazioni estensibili come valutazioni, parole chiave e copyright.
A differenza di EXIF, che registra principalmente i parametri di scatto della fotocamera (come velocità dell'otturatore, apertura e ISO), XMP si orienta più verso informazioni descrittive modificabili; in termini di struttura del file, entrambi si trovano nell'area dei metadati dell'immagine ma appartengono a diversi sistemi di denominazione dei dati/blocchi di dati (possono coesistere).

**Informazioni sul formato RAW e sui file Sidecar XMP**
Per formati comuni come JPEG e PNG, i dati XMP possono essere incorporati in modo sicuro direttamente nel file originale. Tuttavia, per le foto in formato RAW generate da fotocamere digitali, al fine di proteggere i dati dell'immagine originale da modifiche, la pratica standard del settore è di solito non alterare il file RAW originale. Invece, le informazioni XMP contenenti la valutazione vengono salvate nella stessa cartella in un file indipendente con lo stesso nome dell'immagine ma con estensione .xmp. Questo è noto come file Sidecar.
Nei flussi di lavoro di fotografia professionale, oltre a valutazioni e tag, i file Sidecar sono più comunemente usati per registrare la gradazione del colore non distruttiva e i parametri di modifica applicati alle foto RAW (come esposizione, bilanciamento del bianco e registri di ritaglio in software come Lightroom), nonché informazioni estese come copyright e parole chiave.
La versione attuale di Nami non supporta ancora la lettura o la scrittura di file Sidecar .xmp indipendenti.

**Significato di Nessuna valutazione**
Quando selezioni 'Nessuna valutazione', Nami cancellerà il campo xmp:Rating (anziché scrivere 0).
Ciò indica che l'immagine attualmente non ha una valutazione impostata.

**Note (Importante)**
Impostare o cancellare una valutazione equivale a un'operazione di scrittura del file.
Dopo la scrittura, la data di modifica del file verrà solitamente aggiornata e la dimensione del file potrebbe anche cambiare leggermente a causa della riscrittura dei metadati.
Se ti affidi ai tempi di modifica per sincronizzazione, backup o ordinamento, si consiglia di essere consapevoli di questo impatto prima di eseguire valutazioni in blocco.
Inglese: **About XMP Rating**
An XMP rating is a universal image scoring method that uses 1 to 5 stars to mark image priority, which is written into the xmp:Rating field of the metadata.
It is industry-standard metadata, not a proprietary format of Nami, and can be recognized by many software applications that support XMP.

**What is XMP**
XMP (Extensible Metadata Platform) can be understood as an 'information card written in the image,' commonly used to store extensible information such as ratings, keywords, and copyright.
Unlike EXIF, which primarily records camera shooting parameters (such as shutter speed, aperture, and ISO), XMP leans more towards editable descriptive information; in terms of file structure, both are located in the image's metadata area but belong to different data naming systems/data blocks (they can coexist).

**About RAW Format and XMP Sidecar Files**
For common formats like JPEG and PNG, XMP data can be safely embedded directly into the original file. However, for RAW format photos generated by digital cameras, in order to protect the original image data from being modified, the industry standard practice is usually not to alter the original RAW file. Instead, the XMP information containing the rating is saved in the same folder in an independent file with the same name as the image but an .xmp extension. This is known as a Sidecar file.
In professional photography workflows, besides ratings and tags, Sidecar files are more commonly used to record non-destructive color grading and modification parameters applied to RAW photos (such as exposure, white balance, and cropping records in software like Lightroom), as well as extended information like copyright and keywords.
The current version of Nami does not yet support reading or writing independent .xmp Sidecar files.

**Meaning of Unrated**
When you select 'Unrated', Nami will clear the xmp:Rating field (rather than writing 0).
This indicates that the image currently has no rating set.

**Notes (Important)**
Setting or clearing a rating qualifies as a file write operation.
After writing, the file's modification date will usually be updated, and the file size may also change slightly due to metadata being rewritten.
If you rely on modification times for synchronization, backups, or sorting, it is recommended to be aware of this impact before performing bulk ratings.

### e-testo-12 · Spiegazione della miniatura EXIF dei RAW
<!-- chiavi:
raw-use-embeded-info
-->
Con questa opzione attiva, Nami mostra la miniatura EXIF incorporata al posto del RAW originale.

I file RAW contengono di solito una miniatura EXIF di alta qualità, quella che la fotocamera usa per l'anteprima: non è l'immagine originale, ma una versione già corretta ed elaborata dalla fotocamera. Usandola, il caricamento è molto più veloce.

---
Prima: Quando questa opzione è abilitata, utilizzare la miniatura Exif incorporata invece di renderizzare il RAW originale.

I file RAW vengono solitamente forniti con miniature Exif di alta qualità per l'interfaccia di anteprima della fotocamera, che sono immagini non originali corrette e elaborate dal programma incorporato della fotocamera. Utilizzando queste miniature, il programma può accelerare significativamente i tempi di caricamento.
Inglese: When this option is enabled, use the embedded Exif thumbnail instead of rendering the original RAW.

RAW files typically come with high-quality Exif thumbnails for the camera's preview interface, which are non-original images corrected and processed by the camera's built-in program. By using these thumbnails, the program can significantly speed up loading times.

### e-testo-13 · Spiegazione della modalità ricorsiva
<!-- chiavi:
recursive-mode-info
-->
Con la 'Modalità ricorsiva' attiva, l'area delle miniature mostra tutti i file della cartella e delle sue sottocartelle. Attivando 'Includi cartelle', compaiono anche le sottocartelle stesse.

La scansione di alcune cartelle di sistema o di unità di rete può rallentare Nami.

In questa modalità Nami non segue le modifiche fatte da altre app (es. file modificati o eliminati). Con troppe immagini nella vista, per non interrompere il lavoro, non aggiorna la vista nemmeno dopo le modifiche fatte al suo interno. In questi casi aggiorna a mano.

---
Prima: Quando è attiva la 'Modalità Ricorsiva', l'area delle miniature mostra tutti i file della cartella e delle relative sottocartelle. Se selezioni 'Includi cartelle', vengono visualizzate anche le sottocartelle stesse.

La scansione di alcune directory di sistema o unità di rete potrebbe causare rallentamenti nel programma.

Inoltre, in questa modalità, l'applicazione non controllerà le modifiche al file system, quindi in caso di modifiche esterne (come modifiche o eliminazioni), aggiorna manualmente. Per le modifiche all'interno dell'applicazione, al fine di garantire la continuità operativa, l'aggiornamento automatico non avverrà se ci sono troppe immagini nella vista; aggiorna manualmente.
Inglese: Once 'Recursive Browsing Mode' is enabled, the thumbnail area will display all files within a folder and its subdirectories. When 'Include Folders' is checked, all subfolders themselves will also be displayed.

Scanning certain system directories or network drives may cause the program to lag.

Additionally, in this mode, the application will not monitor file system changes, so if there are external modifications (such as edits or deletions), please refresh manually. For changes within the application, to ensure operational continuity, automatic refresh will not occur if there are too many images in the view; please refresh manually.

### e-testo-14 · Guida del filtro
<!-- chiavi:
search-help
-->
**Filtra il contenuto**
Il pulsante 'Applica filtro' mostra solo gli elementi della cartella attuale che corrispondono ai criteri di ricerca. Per tornare alla vista completa, cancella i criteri e fai di nuovo clic sul pulsante, oppure fai clic sull'icona della ricerca nella barra degli strumenti.

**Cerca nelle sottocartelle**
Per cercare anche nelle sottocartelle, attiva prima la 'Modalità ricorsiva'.

**Che cosa sono le espressioni regolari?**
Le espressioni regolari (regex) sono schemi che trovano combinazioni di caratteri in un testo, e servono per cercare, sostituire e analizzare il testo.
Per esempio:
^2024 trova i file che cominciano con '2024';
.*modified\.[^.]+$ trova i file che finiscono con 'modified', qualunque sia l'estensione;
.*\.jpg$ trova i file con estensione '.jpg'.

**Ricerca avanzata**
In 'Modalità ricorsiva' puoi anche usare l'opzione 'Usa il percorso completo' insieme alle espressioni regolari.
Per esempio, con un percorso come:
/Users/Alice/Pictures/20220101/mypick/001.jpg
l'espressione regolare:
^.*\/[^\/]*pick[^\/]*\/[^\/]+$
trova tutti i file la cui cartella superiore contiene 'pick' nel nome. Per espressioni più complesse puoi farti aiutare da un assistente di intelligenza artificiale.

---
Prima: **Filtra contenuto**
Il pulsante 'Applica filtro' filtra i contenuti della directory corrente, visualizzando solo gli elementi che corrispondono ai criteri di ricerca. Per ripristinare la visualizzazione originale, cancella i criteri di ricerca e fai clic nuovamente su questo pulsante, oppure fai clic sull'icona di ricerca nella barra degli strumenti.

**Cerca nelle sottocartelle**
Per cercare file nelle sottodirectory, abilita prima la 'Modalità Ricorsiva'.

**Cosa sono le espressioni regolari?**
Le espressioni regolari (regex) sono modelli utilizzati per abbinare combinazioni di caratteri all'interno delle stringhe. Sono uno strumento potente per l'elaborazione del testo ampiamente utilizzato per attività come la ricerca, la sostituzione e l'analisi del testo.
Ad esempio:
^2024 può abbinare file che iniziano con '2024';
.*modified\.[^.]+$ può abbinare file che terminano con 'modified' (indipendentemente dall'estensione);
.*\.jpg$ può abbinare file con l'estensione '.jpg'.

**Ricerca avanzata**
In 'Modalità Ricorsiva', puoi inoltre utilizzare l'opzione 'Usa il percorso completo' e combinarla con espressioni regolari per eseguire ricerche avanzate.
Ad esempio, dato un percorso file completo come:
/Users/Alice/Pictures/20220101/mypick/001.jpg
puoi utilizzare l'espressione regolare:
^.*\/[^\/]*pick[^\/]*\/[^\/]+$
per abbinare tutti i file i cui nomi delle directory padre contengono 'pick'. Per modelli regex più complessi, puoi utilizzare modelli di linguaggio di grandi dimensioni per assisterti nella loro scrittura.
Inglese: **Filter Content**
The 'Apply Filter' button filters the contents of the current directory, displaying only items that match the search criteria. To restore the original view, clear the search criteria and click this button again, or click the search icon in the toolbar.

**Search Subfolders**
To search files in subdirectories, first enable 'Recursive Browse Mode'.

**What Are Regular Expressions?**
Regular expressions (regex) are patterns used to match character combinations within strings. They are a powerful text-processing tool widely used for tasks such as searching, replacing, and parsing text.
For example:
^2024 can match files starting with '2024';
.*modified\.[^.]+$ can match files ending with 'modified' (regardless of the extension);
.*\.jpg$ can match files with the '.jpg' extension.

**Advanced Search**
In 'Recursive Browse Mode,' you can additionally use the 'Use Full Path' option and combine it with regular expressions to perform advanced searches.
For example, given a full file path like:
/Users/Alice/Pictures/20220101/mypick/001.jpg
you can use the regular expression:
^.*\/[^\/]*pick[^\/]*\/[^\/]+$
to match all files whose parent directory names contain 'pick.' For more complex regex patterns, you can use large language models to assist in writing them.

### e-testo-15 · Avviso dell'ordinamento per dati EXIF
<!-- chiavi:
sort-exif-local-warning
-->
Per ordinare per dati EXIF, Nami deve leggere l'inizio di tutti i file, e il caricamento può essere lento: le informazioni dei file video, per esempio, si leggono a circa 10 file al secondo.

La cartella attuale contiene %d immagini o video: il caricamento può durare fino a %d secondi. Vuoi continuare?

---
Prima: Ordinare in base alle informazioni Exif richiede la lettura degli header di tutti i file, il che potrebbe comportare una velocità di caricamento lenta. Ad esempio, la velocità di lettura di riferimento per le informazioni sui file video è di circa 10 file al secondo.

La directory corrente contiene %d immagini o video, con un tempo di caricamento massimo stimato di %d secondi. Sei sicuro di voler continuare?
Inglese: Sorting by Exif information requires reading the headers of all files, which may result in slow loading speeds. For example, the reference reading speed for video file information is about 10 per second.

The current directory contains %d images or videos, with an estimated maximum loading time of %d seconds. Are you sure you want to continue?

### e-testo-16 · Avviso dell'ordinamento per dati EXIF su un'unità di rete
<!-- chiavi:
sort-exif-network-warning
-->
Per ordinare per dati EXIF, Nami deve leggere l'inizio di tutti i file, e il caricamento può essere lento: su un'unità di rete SMB, per esempio, si leggono circa 10 file al secondo.

La cartella attuale è su un'unità esterna e contiene %d immagini o video: il caricamento può durare fino a %d secondi. Vuoi continuare?

---
Prima: L'ordinamento per informazioni Exif richiede la lettura delle intestazioni di tutti i file, il che potrebbe comportare velocità di caricamento lente. Ad esempio, la velocità di riferimento per la lettura su un'unità di rete SMB è circa 10 file al secondo.

La directory corrente si trova su un'unità esterna e contiene %d immagini o video, con un tempo massimo di caricamento stimato di %d secondi. Sei sicuro di voler continuare?
Inglese: Sorting by Exif information requires reading the headers of all files, which may result in slow loading speeds. For example, the reference reading speed on an SMB network drive is about 10 per second.

The current directory is located on an external drive and contains %d images or videos, with an estimated maximum loading time of %d seconds. Are you sure you want to continue?

### e-testo-17 · Spiegazione dell'ordinamento per percorso completo
<!-- chiavi:
sort-readme
-->
'Ordina per percorso completo in modalità raccolta' vuol dire che, in modalità ricorsiva o nelle raccolte di tag, se due file hanno questi percorsi rispetto alla cartella attuale:
./AAA/2.jpg
./BBB/1.jpg
ordinando per percorso completo viene prima 2.jpg, ordinando per nome file viene prima 1.jpg.

Per ordinare per dati EXIF, Nami deve leggere l'inizio di ogni file, e il caricamento può rallentare: su un'unità di rete SMB o con i file video si leggono circa 10 file al secondo.

---
Prima: 'Ordinamento per percorso completo in modalità raccolta' significa che, in modalità ricorsiva o quando si lavora con raccolte di tag, se due file hanno i seguenti percorsi relativi alla directory corrente:
./AAA/2.jpg
./BBB/1.jpg
allora 2.jpg verrà prima quando ordinato per percorso completo, mentre 1.jpg verrà prima quando ordinato per nome file.

Quando si ordina per informazioni Exif, l'intestazione di ciascun file deve essere letta, il che può comportare velocità di caricamento più lente. Ad esempio, su un'unità di rete SMB o con file video, la velocità di lettura tipica è di circa 10 file al secondo.
Inglese: 'Sorting by full path in collection mode' means that, in recursive mode or when working with tag collections, if two files have the following paths relative to the current directory:
./AAA/2.jpg
./BBB/1.jpg
then 2.jpg will come first when sorted by full path, whereas 1.jpg will come first when sorted by filename.

When sorting by Exif information, the header of each file must be read, which may result in slower loading speeds. For example, on an SMB network drive or with video files, the typical read rate is about 10 files per second.

### e-testo-18 · Spiegazione dei comandi del lettore video
<!-- chiavi:
video-play-info
-->
Nel lettore, un clic con il tasto sinistro mette in pausa, e trascinando con il tasto destro ti sposti nella riproduzione. Le frecce sinistra e destra della tastiera mandano indietro e avanti; tenendo premuto Cmd si va un fotogramma alla volta.

macOS riproduce da sé alcuni formati video (es. mp4, mov, m2ts, ts, mpeg, mpg, m4v, vob): per gli altri serve un lettore esterno.

Per i video HEVC, il decodificatore di macOS riconosce solo il tag hvc1, non hev1. Con FFmpeg puoi convertirli senza perdita di qualità: ffmpeg -i input.mp4 -c copy -movflags +faststart -tag:v hvc1 output.mp4

Premi Cmd+Shift+V per 'Riproduci automaticamente i video visibili': nella vista delle miniature, i video visibili si ripetono di continuo. Per uscire, premi di nuovo la scorciatoia o cambia cartella.

---
Prima: Nell'interfaccia del lettore, premere il pulsante sinistro del mouse mette in pausa la riproduzione, mentre trascinando con il tasto destro si regola il progresso della riproduzione video. I tasti freccia sinistra e destra della tastiera permettono di avanzare veloce e riavvolgere, e tenendo premuto il tasto Cmd è possibile navigare fotogramma per fotogramma.

macOS supporta nativamente formati video come 'mp4', 'mov', 'm2ts', 'ts', 'mpeg', 'mpg', 'm4v' e 'vob'. Altri formati richiedono ancora un lettore esterno per la riproduzione.

Per i video codificati in HEVC, il decoder integrato di macOS riconosce solo i tag codec hvc1 e non riconosce i tag hev1. È possibile utilizzare FFmpeg per eseguire una conversione senza perdita di qualità: ffmpeg -i input.mp4 -c copy -movflags +faststart -tag:v hvc1 output.mp4

Premi Cmd+Shift+V per attivare 'Riproduci automaticamente i video visibili'. Nella vista miniature, i video visibili vengono riprodotti in ciclo continuo. Per uscire da questa modalità, premi di nuovo la stessa combinazione di tasti o cambia cartella.
Inglese: In the player interface, pressing the left mouse button pauses playback, and right-click dragging adjusts the video playback progress. The keyboard left and right arrow keys can fast forward and rewind, and holding the Cmd key allows for frame-by-frame navigation.

macOS natively supports video formats such as 'mp4', 'mov', 'm2ts', 'ts', 'mpeg', 'mpg', 'm4v', and 'vob'. Other formats still require an external player for playback.

For HEVC-encoded videos, macOS's built-in decoder only recognizes codec tags of hvc1 and does not recognize tags of hev1. You can use FFmpeg to perform a lossless conversion: ffmpeg -i input.mp4 -c copy -movflags +faststart -tag:v hvc1 output.mp4.

Press Cmd+Shift+V to 'Auto Play Visible Videos,' meaning in thumbnail view, it will loop videos within the visible area. Pressing the shortcut again or switching folders will exit this mode.

### e-testo-19 · Impostazioni Azioni: doppio clic e tasti del mouse
<!-- chiavi:
ActionsSettingsViewController/jjU-gf-0lm.title
DemoSettingsViewController/jjU-gf-0lm.title
-->
Fai doppio clic per aprire o chiudere l'immagine.
Tieni premuto il tasto destro o sinistro del mouse e scorri la rotella per ingrandire o ridurre.
Tieni premuto il tasto centrale del mouse e trascina per spostare la finestra.
Premi a lungo il tasto sinistro del mouse per lo zoom al 100%.
Premi a lungo il tasto destro del mouse per adattare l'immagine alla finestra.

---
Prima: Fare doppio clic per aprire/chiudere l'immagine.
Tieni premuto il pulsante destro/sinistro del mouse e scorri la rotellina per zoomare.
Tieni premuto il pulsante centrale del mouse e trascina per muovere la finestra.
Premi a lungo il pulsante sinistro del mouse per passare allo zoom al 100%.
Premi a lungo il pulsante destro del mouse per adattare l'immagine alla vista.
Inglese: Double-click to open/close the image. 
Hold down the right/left mouse button and scroll the wheel to zoom.
Hold down the middle mouse button and drag to move the window.
Long press the left mouse button to switch to 100% zoom.
Long press the right mouse button to fit the image to the view.

### e-testo-20 · Impostazioni Azioni: profili con Opt
<!-- chiavi:
ActionsSettingsViewController/kUa-1f-s4l.title
DemoSettingsViewController/kUa-1f-s4l.title
-->
Premi Opt + 1~9 per passare al profilo corrispondente.
Premi Opt + Cmd + 1~9 per salvare il layout e lo stile attuali nel profilo corrispondente.
Il profilo comprende la visibilità della barra laterale, il tipo di vista, il criterio di ordinamento, la dimensione delle miniature e gli stili personalizzati (es. la visualizzazione dei nomi dei file e lo spessore del bordo delle miniature).

---
Prima: Premi Opt + 1~9 per passare al profilo corrispondente.
Premi Opt + Cmd + 1~9 per salvare il layout e lo stile attuali nel profilo corrispondente.
Il profilo comprende la visibilità della barra laterale, il tipo di vista, il criterio di ordinamento, le dimensioni delle miniature e gli stili personalizzati (come la visualizzazione dei nomi dei file e lo spessore del bordo delle miniature).
Inglese: Press Opt + 1~9 to switch to the corresponding profile.
Press Opt + Cmd + 1~9 to save the current layout and style to the corresponding profile.
The configurations involved in switching include: whether to display the sidebar, view type, sorting method, thumbnail size, and custom styles (such as whether to display file names and the width of the thumbnail border).

### e-testo-21 · Impostazioni Azioni: tasti W, S, A, D, E
<!-- chiavi:
ActionsSettingsViewController/Ple-dV-Ujq.title
DemoSettingsViewController/Ple-dV-Ujq.title
-->
Nella vista delle miniature: W/S/A/D/E equivalgono ai gesti con il tasto destro su/giù/sinistra/destra/su-destra.
Nella vista dell'immagine: W e S ingrandiscono e riducono, Z porta lo zoom al 100%, X adatta alla finestra, A/D passano all'immagine precedente/successiva.

---
Prima: Nella visualizzazione miniature: W/S/A/D/E corrispondono ai gesti del clic destro su/giù/sinistra/destra/su-destra.
Nella visualizzazione immagine: W/S zoom avanti/indietro, Z zoom al 100%, X zoom per adattare, A/D immagine precedente/successiva.
Inglese: In thumbnail view: W/S/A/D/E correspond to right-click gestures up/down/left/right/up-right.
In image view: W/S zoom in/zoom out, Z zoom to 100%, X zoom to fit, A/D previous/next image.

### e-testo-22 · Impostazioni Azioni: destra e sinistra
<!-- chiavi:
ActionsSettingsViewController/xau-nf-fbD.title
DemoSettingsViewController/xau-nf-fbD.title
-->
Destra/sinistra: passa alla cartella successiva/precedente con immagini o video (la successiva nell'ordine di tutte le cartelle del disco).
Su: passa alla cartella superiore.
Giù: torna alla cartella precedente.
Su-destra: passa alla cartella successiva con immagini, allo stesso livello di quella attuale.
Giù-destra: chiude la scheda o la finestra.

---
Prima: Destra/Sinistra: Passa alla cartella successiva/precedente con immagini/video (logicamente equivalente alla cartella successiva quando si ordinano tutte le cartelle sul disco).
Su: Passa alla directory superiore.
Giù: Ritorna alla directory precedente.
Su-Destra: Passa alla cartella successiva con immagini allo stesso livello della cartella attuale.
Giù-Destra: Chiudi la scheda/finestra.
Inglese: Right/Left: Switch to the next/previous folder with images/videos (logically equivalent to the next folder when sorting all folders on the disk).
Up: Switch to the parent directory.
Down: Return to the previous directory.
Up-Right: Switch to the next folder with images at the same level as the current folder.
Down-Right: Close the tab/window.

### e-testo-23 · Impostazioni Azioni: ricerca rapida con Q
<!-- chiavi:
ActionsSettingsViewController/xwz-xM-bF8.title
DemoSettingsViewController/xwz-xM-bF8.title
-->
Premi Q nella vista delle miniature per attivare la 'Ricerca veloce', e digita subito le parole chiave per trovare un file. In questa modalità i tasti numerici, le lettere e il tasto Backspace servono a scrivere e correggere. Per una ricerca più completa usa Cmd + F.

---
Prima: Premi Q nella vista miniature per attivare 'Ricerca veloce'. Digita subito le parole chiave per individuare un file. In questa modalità, i tasti numerici, le lettere e il tasto Backspace servono per inserire e correggere il testo. Per una ricerca più completa, usa Cmd + F.
Inglese: Press Q in thumbnail view to activate Quick Search, allowing you to enter search keywords within a short time to locate files. In this mode, number keys, letter keys, and the backspace key are used for input. For a more comprehensive search function, please use Cmd + F.

### e-testo-24 · Impostazioni Avanzate: thread delle miniature dei volumi esterni
<!-- chiavi:
AdvancedSettingsViewController/fpm-qG-HXc.title
-->
Thread delle miniature:
(volumi esterni)

---
Prima: Thread delle miniature:
(Volumi esterni)
Inglese: Thumbnail Threads:
(External Volumes)

### e-testo-25 · Impostazioni Avanzate: profondità di ricerca dei volumi esterni
<!-- chiavi:
AdvancedSettingsViewController/L44-0u-7JE.title
-->
Profondità di ricerca nelle cartelle:
(volumi esterni)

---
Prima: Profondità di ricerca cartella:
(Volumi esterni)
Inglese: Folder Search Depth:
(External Volumes)

### e-testo-26 · Impostazioni Avanzate: nota sul limite di memoria
<!-- chiavi:
AdvancedSettingsViewController/lIW-EQ-tyL.title
-->
Quando Nami supera il limite di memoria, svuota la cache delle miniature una cartella alla volta, cominciando da quella aperta meno di recente.

---
Prima: Quando l'uso della memoria dell'applicazione supera il limite, la cache di rendering delle miniature in ciascuna directory sarà cancellata in sequenza in base all'ultima volta di accesso
Inglese: When the application's memory usage exceeds the limit, the thumbnail rendering cache in each directory will be cleared sequentially based on the last accessed time.

### e-testo-27 · Impostazioni Avanzate: nota sulla libreria FFmpeg
<!-- chiavi:
AdvancedSettingsViewController/o1C-Ac-oMz.title
-->
Nami contiene la libreria FFmpeg. Se la creazione delle miniature dei video dà errori, prova a disattivare questa opzione o a deselezionare 'Mostra file video'.

---
Prima: L'applicazione ha una libreria FFmpeg incorporata. Se si verifica un'eccezione durante la generazione delle anteprime video, prova a disabilitare questa opzione o deseleziona 'Mostra file video'.
Inglese: The application has built-in FFmpeg library. If exception occurs while generating video thumbnails, please try to disable this option or uncheck 'Show Video Files'.

### e-testo-28 · Impostazioni Avanzate: nota sulla profondità di ricerca
<!-- chiavi:
AdvancedSettingsViewController/Tb5-5a-q2X.title
-->
Quanti livelli di sottocartelle esplorare per creare le miniature delle cartelle. Con 0 le miniature delle cartelle non sono create, e nell'albero delle cartelle la freccia a sinistra non indica più se ci sono sottocartelle.

---
Prima: Il numero di livelli di sottocartelle da cercare durante la generazione delle miniature delle cartelle. Se impostato su 0, le miniature delle cartelle non verranno generate e l'albero delle directory non indicherà l'esistenza di sottocartelle tramite la freccia sul lato sinistro.
Inglese: The number of subfolder levels to search when generating folder thumbnails. If set to 0, folder thumbnails will not be generated, and the directory tree will not indicate whether subfolders exist by left-side arrow.

### e-testo-29 · Impostazioni Avanzate: nota sulle unità di rete
<!-- chiavi:
AdvancedSettingsViewController/v0X-zl-sTc.title
-->
Per le unità di rete conviene 0: niente miniature delle cartelle, e nell'albero delle cartelle la freccia a sinistra non indica se ci sono sottocartelle.

---
Prima: Per le unità di rete, si consiglia di impostarlo su 0 (non generare miniature delle cartelle e l'albero delle directory non indicherà se esistono sottocartelle mediante freccia a sinistra)
Inglese: For network drives, it is recommended to set it to 0 (do not generate folder thumbnails, and the directory tree will not indicate whether subfolders exist by left-side arrow).

### e-testo-30 · Impostazioni Avanzate: nota sui volumi esterni
<!-- chiavi:
AdvancedSettingsViewController/YPT-xM-oyn.title
-->
Queste impostazioni valgono per i volumi esterni: unità esterne, unità di rete e altre cartelle montate.

---
Prima: Queste impostazioni si applicano ai volumi esterni, inclusi dischi esterni, unità di rete e altre directory montate
Inglese: These settings apply to external volumes, including external drives, network drives, and other mounted directories.

### e-testo-31 · Impostazioni Vista: nota sui formati video
<!-- chiavi:
CustomSettingsViewController/Jbl-Lw-mRw.title
-->
macOS riproduce da sé solo alcuni formati video (es. mp4, mov, m2ts, ts, mpeg, mpg, m4v, vob): per gli altri serve un lettore esterno.

---
Prima: Poiché macOS supporta nativamente solo formati video come 'mp4', 'mov', 'm2ts', 'ts', 'mpeg', 'mpg', 'm4v' e 'vob', gli altri formati devono ancora essere riprodotti utilizzando un lettore esterno.
Inglese: Since macOS natively supports only video formats like 'mp4', 'mov', 'm2ts', 'ts', 'mpeg', 'mpg', 'm4v', and 'vob', other formats still need to be played using an external player.

### e-testo-32 · Impostazioni Vista: nota sulle cartelle escluse
<!-- chiavi:
CustomSettingsViewController/Z13-dJ-JBv.title
-->
Le immagini delle cartelle escluse non sono usate per le miniature di quelle cartelle né delle cartelle che le contengono.

---
Prima: Per le directory nell'elenco di esclusione, le immagini al loro interno non saranno utilizzate quando si generano le miniature per le directory stesse o per le cartelle superiori.
Inglese: For directories in the exclusion list, images within them will not be used when generating thumbnails for themselves or their parent folders.

### e-testo-33 · Impostazioni Generali: nota sull'app predefinita
<!-- chiavi:
GeneralSettingsViewController/NOF-sJ-b0B.title
-->
Il pulsante rende Nami l'app predefinita per i formati di immagine più comuni. Gli altri formati (es. PSD, RAW) vanno associati a mano.

---
Prima: Fare clic sul pulsante per impostare questa applicazione come programma predefinito per i formati di immagine comuni. Per altri formati di immagine come PSD e RAW, associarli manualmente.
Inglese: Click the button to set this application as the default program for common image formats. For other image formats such as PSD and RAW, please associate them manually.

### e-testo-34 · Impostazioni Generali: nota sulla barra delle schede
<!-- chiavi:
GeneralSettingsViewController/QqU-Xz-7dB.title
-->
Con questa opzione attiva, la barra delle schede non è disponibile.
Riavvia Nami per applicare le modifiche.

---
Prima: Quando questa opzione è abilitata, la barra multi-tab non può essere utilizzata.
Riavvia l'applicazione affinché le modifiche abbiano effetto.
Inglese: When this option is enabled, the multi-tab bar cannot be used.
Restart the application for changes to take effect.

### e-testo-35 · Impostazioni Generali: nota sull'autorizzazione File e cartelle
<!-- chiavi:
GeneralSettingsViewController/Z13-dJ-JBv.title
-->
L'autorizzazione 'File e cartelle' serve ad aprire cartelle e file.
L'autorizzazione 'Automazione' permette a Nami di ricordare da dove vengono gli elementi spostati nel Cestino: senza, per quegli elementi non compare 'Ripristina'.

---
Prima: È necessario il permesso 'File e cartelle' per aprire directory e file.
Senza l'autorizzazione 'Automazione', la posizione originale non viene salvata e nel Cestino non compare l'opzione 'Ripristina'.
Inglese: 'Files and Folders' permission is required to open directories and files.
'Automation' lets Nami save the original locations of items moved to the Trash. Without this permission, 'Put Back' won't appear for those items.

### e-testo-36 · Impostazioni Tag: nota su Spotlight
<!-- chiavi:
TaggingSettingsViewController/6PU-he-9gg.title
-->
Spotlight di macOS non indicizza le unità esterne, le unità di rete e le cartelle escluse in 'Privacy di ricerca'. Per questo Nami ha un indice avanzato: quando apri una cartella in Nami, registra i tag dei file che contiene.

Poi, quando scegli quel tag nell'albero delle cartelle, Nami aggiunge quei file ai risultati di ricerca del sistema.

---
Prima: Poiché macOS Spotlight non può indicizzare dischi esterni, unità di rete o il contenuto delle directory escluse nelle impostazioni di 'Privacy di ricerca', questa app introduce una funzione di indicizzazione avanzata: quando esplori una cartella all'interno dell'app, registra i tag associati ai file all'interno di quella cartella.

Successivamente, quando selezioni il tag corrispondente nell'albero delle directory, l'app integrerà i risultati di ricerca del sistema visualizzando i file pertinenti.
Inglese: Because macOS Spotlight cannot index external disks, network drives, or the contents of directories excluded in the 'Search Privacy' settings, this app introduces an enhanced indexing feature: when you browse a folder within the app, it records the tags associated with the files inside that folder.

Later, when you select the corresponding tag in the directory tree, the app will supplement the system's search results by displaying the relevant files.

### e-testo-37 · Impostazioni Tag: nota sui tag di macOS
<!-- chiavi:
TaggingSettingsViewController/yE8-sl-Qa9.title
-->
Nami usa i tag standard di macOS. Assicurati che i nomi e i colori dei tag in Nami corrispondano esattamente a quelli del Finder: altrimenti i colori potrebbero non coincidere quando mostri o scrivi i tag.

---
Prima: L'app usa i tag standard di macOS. Assicurati che i nomi e i colori dei tag nell'app corrispondano esattamente a quelli del Finder. In caso contrario, i colori potrebbero non coincidere quando visualizzi o scrivi i tag.
Inglese: The application uses macOS's standard tagging mechanism. Please ensure that the tag names and colors in this app exactly match those in Finder; otherwise, you may encounter inconsistencies in tag colors when displaying or writing tags.

## Aggiornamenti recenti

| Funzione | Voce | Richiesta | Riscontro | Esito |
|---|---|---|---|---|
| Icona con la fascia turchese | 1.2.0-01 | | Non provata | Sostituita dall'icona col sole, prova 17 |
| Menu della lingua | 1.1.1-05 | Nami segue la lingua di macOS | Accettabile | Lingua automatica e ⌃⌘L, prova 10; testi italiani rivisti nelle etichette |
| Icona, link, video, WebP, lingue | 1.1.1-01 | | Cinque prove approvate | Chiuse |

## Prossimi passi

- **Adesso** apri la Nami 1.2.1 e lasciala aggiornare da sola alla 1.3.0 (prova 16): è la prima prova vera degli aggiornamenti automatici. Poi l'icona e gli SVG (prove 17 e 18).
- **Poi** finestre e schede (prove 1-5), che cambiano di più l'uso di tutti i giorni, e le altre prove ancora aperte.
- **Poi** le etichette: 317 testi, 59 nuovi e 258 rivisti. Correggi solo il testo prima della parentesi, che contiene il testo di prima e l'inglese; nelle schede dei testi lunghi, solo il testo sopra la riga `---`. Un campo che non tocchi vale approvato.
- **Poi** rispondi alle due domande sugli altri campi delle informazioni.
- **In attesa**: NamiConvert (Alambicco) parte solo col tuo via; la modalità Swift 6 resta rimandata.
