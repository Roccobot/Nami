# Feedback Nami

Versione **1.5.0**: conversione in lotto con `⌘U`, otto formati di uscita, quattro dei quali in due versioni, catena di azioni, nomi con data e contatore, preset.
[il DF](https://nami-feedback.roccobot-b90.workers.dev/feedback).
Commit prodotto su `main`: `70f14cf` (1.5.0), sopra `bbf9d46` (1.4.0).

La [guida di manutenzione](Feedback-maintenance.md) spiega come prendere in carico il giro.
Prosegue il giro **1.4.0**.
Giro **1.5.0**: 14 prove nuove sulla conversione in lotto, più le 18 della 1.4.0 non ancora collaudate.

| Voce | Stato | Commento dell'utente | Azione successiva |
|---|---|---|---|
| 1.5.0-01 | Non provato | | Attendere il collaudo. |
| 1.5.0-02 | Non provato | | Attendere il collaudo. |
| 1.5.0-03 | Non provato | | Attendere il collaudo. |
| 1.5.0-04 | Non provato | | Attendere il collaudo. |
| 1.5.0-05 | Non provato | | Attendere il collaudo. |
| 1.5.0-06 | Non provato | | Attendere il collaudo. |
| 1.5.0-07 | Non provato | | Attendere il collaudo. |
| 1.5.0-08 | Non provato | | Attendere il collaudo. |
| 1.5.0-09 | Non provato | | Attendere il collaudo. |
| 1.5.0-10 | Non provato | | Attendere il collaudo. |
| 1.5.0-11 | Non provato | | Attendere il collaudo. |
| 1.5.0-12 | Non provato | | Attendere il collaudo. |
| 1.5.0-13 | Non provato | | Attendere il collaudo. |
| 1.5.0-14 | Non provato | | Attendere il collaudo. |
| 1.4.0-01 | Non provato | | Attendere il collaudo. |
| 1.4.0-02 | Non provato | | Attendere il collaudo. |
| 1.4.0-03 | Non provato | | Attendere il collaudo. |
| 1.4.0-04 | Non provato | | Attendere il collaudo. |
| 1.4.0-05 | Non provato | | Attendere il collaudo. |
| 1.4.0-06 | Non provato | | Attendere il collaudo. |
| 1.4.0-07 | Non provato | | Attendere il collaudo. |
| 1.4.0-08 | Non provato | | Attendere il collaudo. |
| 1.4.0-09 | Non provato | | Attendere il collaudo. |
| 1.4.0-10 | Non provato | | Attendere il collaudo. |
| 1.4.0-11 | Non provato | | Attendere il collaudo. |
| 1.4.0-12 | Non provato | | Attendere il collaudo. |
| 1.4.0-13 | Non provato | | Attendere il collaudo. |
| 1.4.0-14 | Non provato | | Attendere il collaudo. |
| 1.4.0-15 | Non provato | | Attendere il collaudo. |
| 1.4.0-16 | Non provato | | Attendere il collaudo. |
| 1.4.0-17 | Non provato | | Attendere il collaudo. |
| 1.4.0-18 | Non provato | | Attendere il collaudo. |

## 1. Aggiornamento alla 1.5.0

Apri la Nami che hai e scegli Nami › Controlla aggiornamenti…, oppure aspetta il controllo del giorno. **1.** La finestra propone la 1.5.0 con le note in italiano; scegli Installa, poi Installa e Riavvia. **2.** Nami › Informazioni su Nami dice Versione 1.5.0 (5).

## 2. Converti le immagini, con ⌘U e dai menu contestuali

La prima volta, copia il percorso della cartella col pulsante Copia, poi nel Finder premi `⌘⇧G`, `⌘V` e Invio: `~/Developer/_TestFiles/Nami/Prove-1.5.0`. **1.** In Nami apri la cartella Miste, seleziona tutto (`⌘A`) e premi `⌘U`: si apre la finestra Conversione in lotto con tre immagini, e una riga dice che due file sono esclusi (il video e l'SVG). **2.** Chiudila, seleziona una foto e scegli Converti le immagini… col clic destro: la finestra si apre con quella foto. **3.** Apri la foto in grande e ripeti col clic destro e con `⌘U`. **4.** Il clic destro sul solo video, o sul solo SVG, non ha la voce. **5.** Senza niente di selezionato `⌘U` apre la finestra vuota.

## 3. L'elenco dei file

Con la finestra Conversione in lotto aperta e l'elenco vuoto: **1.** trascina dal Finder la cartella `~/Developer/_TestFiles/Nami/Prove-1.5.0/Foto`: entrano dodici foto. **2.** Trascinala di nuovo: niente doppioni. **3.** Seleziona due righe e premi `⌫`, oppure Rimuovi: spariscono dall'elenco, e i file restano nella cartella. **4.** Aggiungi file… e Aggiungi cartella… fanno lo stesso coi pulsanti; Rimuovi tutto svuota l'elenco.

## 4. Un lotto semplice, da JPEG a WebP

Con le dodici foto della cartella Foto nell'elenco, nella scheda Uscita imposta come Cartella di destinazione la Cartella scelta e scegli `~/Developer/_TestFiles/Nami/Prove-1.5.0/Risultati`; come Formato scegli WebP e disattiva Compressione senza perdita. **1.** Premi Converti, o `⌘⏎`: la barra avanza e ogni riga passa a Convertito. **2.** In fondo c'è il riepilogo con convertiti, saltati, errori e secondi. **3.** Apri la cartella Risultati in Nami: le foto sono uguali agli originali, coi colori giusti.

## 5. La catena di azioni

Nella scheda Azioni aggiungi, in quest'ordine, Ridimensiona (Geometria), Converti in scala di grigi (Colore) e Aggiungi un testo (Sovrapposizioni). **1.** In Ridimensiona scrivi 800 in Larghezza e 800 in Altezza e premi subito Converti, senza uscire dal campo: le foto hanno il lato lungo di 800 pixel, sono in grigio e hanno il loro nome in basso a destra. **2.** Togli la spunta a Converti in scala di grigi e riconverti: tornano a colori. **3.** Le frecce Sposta su e Sposta giù cambiano l'ordine, e lo cambi anche trascinando. **4.** In Ridimensiona scegli la modalità Lato lungo: il campo si chiama Lato lungo. **5.** Ripristina i valori riporta i numeri di partenza. Ti chiedo soprattutto se l'elenco si capisce, e se manca un'azione che usi in XnConvert.

## 6. I formati di uscita, in due versioni

Con due foto nell'elenco e nessuna azione, apri il menu Formato nella scheda Uscita. **1.** JPEG, PNG, AVIF e HEIC ci sono due volte: AVIF (Apple): più veloce e AVIF (libavif): più opzioni, e così gli altri, con jpegli, libpng e libheif. **2.** Converti le due foto con ogni coppia: i file si aprono tutti in Nami, coi colori giusti, e la versione Apple finisce prima. **3.** Nelle versioni con più opzioni ci sono le impostazioni che cerchi: per esempio Sottocampionamento del colore, Bit per canale, Velocità di compressione, e Compressione senza perdita per AVIF e HEIC. Dimmi se ne manca una che usi in XnConvert. **4.** La stessa Qualità non pesa uguale nelle due versioni, perché ogni codificatore ha la sua scala: HEIC (libheif) parte da 55, che pesa circa quanto l'80 di HEIC (Apple). **5.** Prova anche WebP, TIFF, JPEG XL e GIF: ogni formato mostra solo le sue impostazioni. **6.** Con Come l'originale ogni file tiene formato ed estensione, e sotto ci sono le impostazioni dei formati presenti nell'elenco.

## 7. Nomi dei file e sottocartelle

Nella scheda Uscita, sezione Nomi dei file: **1.** scrivi {name}_### nello Schema del nome: la riga Esempio segue quello che scrivi, e i file si chiamano con un contatore a tre cifre. **2.** Prova {taken}_{name}: davanti al nome c'è la data dello scatto, anche nell'esempio, se la foto ce l'ha. **3.** Con Sottocartella accanto a ogni originale i risultati vanno in una cartella nuova accanto alle foto.

## 8. File esistenti e originali al sicuro

Converti due volte le stesse foto nella stessa cartella. **1.** Con Nuovo nome con un numero, la scelta di partenza, la seconda volta i nomi finiscono con _1. **2.** Con Domanda ogni volta Nami chiede per ogni file se tenere entrambi, saltare o sovrascrivere, e la casella applica la scelta ai successivi. **3.** Con Nessuna conversione i file sono Saltati. **4.** L'interruttore Sovrascrittura degli originali compare solo con Sostituzione e con Domanda ogni volta. Provalo su una copia: con Sostituzione, Cartella dell'originale e Come l'originale, prima di cominciare Nami chiede conferma.

## 9. Metadati e posizione

Apri `~/Developer/_TestFiles/Nami/Prove-1.5.0/Con posizione.jpg` in Nami e premi `I`: il pannello mostra marca, modello e Coordinate. **1.** Convertila in WebP: nel risultato ci sono ancora tutti e tre. **2.** Attiva Rimozione della posizione GPS e riconvertila: marca e modello restano, le coordinate no. **3.** Disattiva Dati EXIF: spariscono anche marca e modello.

## 10. L'ultima ricetta e i preset

**1.** Imposta un'azione e un formato, chiudi la finestra e riaprila con `⌘U` su altre foto: azioni e uscita sono quelle di prima. Vale anche dopo aver chiuso e riaperto Nami. **2.** Fanno eccezione Sostituzione e Sovrascrittura degli originali, che a ogni finestra nuova si scelgono da capo: così una scelta fatta per una cartella non tocca un'altra giorni dopo. **3.** Dal menu Preset scegli Salva il preset…, cambia qualcosa, poi Apri un preset…: tutto torna com'era salvato.

## 11. Chiusura e uscita con un lotto in corso

Dal menu Preset apri `~/Developer/_TestFiles/Nami/Prove-1.5.0/Lotto lungo.json`, svuota l'elenco, aggiungi la cartella `~/Developer/_TestFiles/Nami/Giappone` e premi Converti: 160 foto richiedono circa due minuti e mezzo. **1.** Mentre lavora, puoi continuare a guardare foto nell'altra finestra. **2.** Interrompi (`⎋`) finisce i file già iniziati e si ferma. **3.** Riparti e chiudi la finestra: Nami chiede se vuoi interrompere. **4.** Riparti e premi `⌘Q`: la domanda propone Continua la conversione o Interrompi ed esci. **5.** Riparti e cambia lingua (`⌃⌘L`), poi Riavvia l'app: la stessa domanda. Alla fine puoi cancellare la cartella Risultati/Lotto lungo.

## 12. Una finestra sola

**1.** Con la finestra di conversione aperta, seleziona altre foto e premi `⌘U`: si aggiungono all'elenco della stessa finestra. **2.** A lotto finito, invece, la selezione nuova prende il posto dei file già convertiti. **3.** Se in Nami › Impostazioni è attiva Esci da Nami quando chiudi l'ultima finestra, Nami resta aperta finché c'è la finestra di conversione.

## 13. La lingua della conversione

Passa all'inglese con Vista › Inglese o lingua di macOS (`⌃⌘L`) e riavvia l'app. **1.** La finestra si chiama Batch conversion ed è tutta in inglese, azioni comprese. **2.** Torna all'italiano allo stesso modo: è tutta in italiano. I singoli testi si correggono nella pagina Testi di Nami, dove ora ci sono anche quelli della conversione.

## 14. Le librerie della conversione nella scheda Info

In Nami › Impostazioni, scheda Info, l'elenco delle librerie comprende quelle della conversione. **1.** Ognuna ha la sua licenza. **2.** La scheda si legge tutta, senza testi tagliati.

## 15. Icona senza bordo

**1.** L'icona di Nami è piatta, senza il bordo chiaro che le dava macOS, e resta la stessa nel tema scuro. Se nel Dock o nel Finder vedi ancora quella vecchia, è la memoria di macOS: si aggiorna da sola dopo un riavvio del Mac.

## 16. Schede sempre disponibili, con la testata che si nasconde intera

La prima volta, copia il percorso della cartella col pulsante Copia, poi nel Finder premi `⌘⇧G`, `⌘V` e Invio: `~/Developer/_TestFiles/Nami/Prove-1.4.0`. Lascia attiva Nascondi automaticamente la barra degli strumenti (Nami › Impostazioni, scheda Generale). **1.** Con Nami aperta e Crea schede al volo attiva, dal Finder apri Japan 001.jpg, poi Japan 002.jpg: il secondo si apre in una scheda nuova. **2.** Porta il puntatore in cima alla finestra e poi via: pulsanti, strumenti e schede compaiono e si nascondono insieme, e l'immagine sotto non si sposta. Il fondo satinato lascia leggere il nome anche sopra una foto chiara. **3.** Premi + e - nella testata: la percentuale compare sotto i comandi, tutta leggibile. **4.** Ripeti il punto 2 a tutto schermo. **5.** Disattiva Crea schede al volo e apri Japan 003.jpg: prende il posto del file nella scheda attiva. Alla fine riattiva la casella.

## 17. Più file insieme in più schede, anche con Nami chiusa

In Nami › Impostazioni, scheda Generale, imposta Quando apri più file insieme su Più schede. **1.** Nella cartella `~/Developer/_TestFiles/Nami/Prove-1.4.0` seleziona Japan 001.jpg, 002 e 003 e trascinali sull'icona di Nami nel Dock: si aprono tre schede nella stessa finestra. **2.** Chiudi Nami con `⌘Q` e ripeti: le schede sono al loro posto fin dal primo istante, sopra l'immagine non c'è una striscia fuori posto e niente si sposta quando compaiono i comandi. **3.** Trascina dieci file o più: la domanda parla di schede. Alla fine torna a Cartella.

## 18. Cambio di lingua con l'avviso di riavvio

Apri due schede, poi scegli Vista › Inglese o lingua di macOS (`⌃⌘L`). **1.** Compare un avviso: Chiudi completamente Nami e riaprila per rendere effettivo il cambio di lingua, coi pulsanti Riavvia l'app e Non adesso. **2.** Con Non adesso non cambia niente finché non riapri Nami; premendo di nuovo `⌃⌘L` torni alla lingua di prima senza avvisi. **3.** Premi ancora `⌃⌘L` e scegli Riavvia l'app: Nami si chiude, si riapre in inglese, tutta, e ritrova le schede della finestra usata per ultima. Di una vista divisa torna solo il riquadro attivo. **4.** Alla fine torna all'italiano allo stesso modo.

## 19. Impostazioni senza scatti

Apri Nami › Impostazioni e passa più volte da una scheda all'altra. **1.** La finestra prende subito la misura giusta, col bordo in alto fermo, senza allungarsi in due tempi. **2.** Su uno schermo basso le schede Generale e Azioni scorrono, e nessun testo è tagliato.

## 20. App che rinomina: Name Mangler o un'altra

In Nami › Impostazioni, scheda Azioni, sotto Usa Name Mangler per rinominare c'è un riquadro. **1.** Dice Name Mangler rilevato, col percorso della tua copia. **2.** Scegli un'app… ti lascia scegliere un'altra app: il riquadro e la casella prendono il suo nome, e Rileva Name Mangler torna alla ricerca automatica. **3.** Attiva la casella, apri la cartella `~/Developer/_TestFiles/Nami/Prove-1.4.0/Rinomina`, seleziona le quattro foto e premi Invio: si apre l'app scelta con i quattro file.

## 21. SVG veloci da aprire e da ingrandire

Nella cartella `~/Developer/_TestFiles/Nami/Prove-1.4.0` apri in grande SVG con 1500 tracciati.svg, poi 07 Icona senza nuvole.svg. **1.** Si aprono senza bloccare Nami. **2.** Ingrandisci e riduci di continuo fino al 400%: lo zoom segue il gesto, e il disegno torna nitido appena ti fermi. **3.** Ingrandito, sposta l'immagine: niente zone vuote che restano. **4.** 01 Stili nel testo.svg ha ancora gli stili giusti (verde, grassetto, corsivo, centrato, rosso spaziato). **5.** Icona da 24 px.svg riempie la finestra e si ingrandisce ancora, sempre nitida. **6.** Prova anche coi tuoi SVG che erano lenti. Tre casi restano meno rapidi: un disegno con 20.000 tracciati compare dopo circa un secondo e mezzo, il primo SVG con testo dopo l'avvio di Nami in mezzo secondo al massimo, e una miniatura complessa può restare in bozza per qualche secondo prima di diventare nitida.

## 22. Doppio clic su un SVG

In Nami › Impostazioni, scheda Generale, premi Imposta come app predefinita; se non vuoi cambiarla, salta questa prova. **1.** Nel Finder apri con un doppio clic 07 Icona senza nuvole.svg, nella cartella `~/Developer/_TestFiles/Nami/Prove-1.4.0`: si apre in Nami, con le proporzioni della tavola e senza bordi in più. **2.** L'anteprima con la barra spaziatrice, invece, resta quella di macOS: perché, e che cosa si può fare al suo posto, è nella prima domanda qui sotto.

## 23. Trackpad: due dita spostano, tre dita cambiano immagine

Apri Japan 003.jpg in grande e ingrandiscila. **1.** Due dita spostano l'immagine in ogni direzione, fino ai bordi, e non passano mai a un'altra. **2.** Tre dita verso sinistra o destra passano alla successiva o alla precedente, anche con l'immagine ingrandita. **3.** In Nami › Impostazioni, scheda Azioni, attiva Scorri con due dita per cambiare immagine: con l'immagine tutta in vista due dita la cambiano, una per gesto; ingrandita, due dita la spostano. **4.** La rotella del mouse si comporta come prima; il Magic Mouse, che per macOS è una superficie a sfioramento, si comporta come il trackpad.

## 24. Frecce con ⌘ e ⇧Spazio

**1.** Nelle miniature `⌘↑` sale alla cartella superiore, `⌘↓` apre l'elemento selezionato, `⌘←` e `⌘→` vanno indietro e avanti. **2.** In grande `⌘↑` e `⌘←` vanno alla prima immagine, `⌘↓` e `⌘→` all'ultima. **3.** `⇧Spazio` torna alle miniature, anche da Kyoto.mp4. **4.** Nel video `⌥←` e `⌥→` vanno di un fotogramma alla volta. **5.** Mentre rinomini un file, `⌘←` e `⌘→` spostano il cursore nel testo e non cambiano cartella.

## 25. Scacchiera della trasparenza

Nella cartella `~/Developer/_TestFiles/Nami/Prove-1.4.0` ci sono tre disegni su trasparenza: nero, grigio e bianco. **1.** Nella griglia dietro ognuno c'è una scacchiera, e tutti e tre si leggono, nei due temi (`⌃⌘T`). **2.** In grande la scacchiera è più tenue, coi colori opposti al tema, e resta ferma mentre ingrandisci. **3.** Le foto senza trasparenza non hanno scacchiera. **4.** Guarda bene il disegno grigio in grande: è quello che ci perde di più, e la domanda qui sotto riguarda lui.

## 26. Byte esatti e proporzioni nella barra

Apri Japan 003.jpg in grande. **1.** Fermando il puntatore sul peso, il suggerimento dice i byte esatti, coi punti delle migliaia. **2.** Le proporzioni sono scritte come 16:9, 3:2 o 4:3 quando la foto corrisponde a un formato noto; altrimenti restano due numeri.

## 27. Pannello delle informazioni in vetro scuro

Apri Japan 001.jpg in grande e premi `I`. **1.** Il pannello è scuro, traslucido e sfocato, e si legge anche sopra un'immagine chiara. **2.** Stringi la finestra trascinandone l'angolo: quando lo spazio non basta il pannello scorre, poi sparisce, e ricompare appena c'è di nuovo posto, senza lasciare il mouse. **3.** Dimensione ha fra parentesi i byte esatti. **4.** Fra gli altri campi non ci sono più Modello di colore né i secondi nelle date.

## 28. Rinomina con l'estensione a parte

Nella cartella `~/Developer/_TestFiles/Nami/Prove-1.4.0/Rinomina` seleziona Japan 007.jpg e rinominala. **1.** È selezionato solo il nome; l'estensione è a destra, non modificabile, con un lucchetto. **2.** Un clic sul lucchetto la sblocca, con una nota: cambiare l'estensione non converte il file. Il tasto Tab passa dal nome all'estensione. **3.** Un nome vuoto, o già usato da un altro file, dà un avviso e non perdi quello che hai scritto.

## 29. La selezione resta dopo una rinomina

Nella stessa cartella: **1.** rinomina un file, e dopo la rinomina è ancora selezionato, anche se cambia posto. **2.** Seleziona tre foto e rinominale insieme: restano selezionate tutte e tre. **3.** Con le tre foto selezionate, la freccia a sinistra o in alto lascia selezionata solo la prima, quella a destra o in basso solo l'ultima. **4.** Con due o più elementi selezionati, anche con `⌘A`, in basso a destra c'è la pillola col loro numero e il peso. **5.** Un clic su una delle foto selezionate lascia selezionata solo quella, come nel Finder.

## 30. Avvisi quando un'operazione non riesce

Nella cartella `~/Developer/_TestFiles/Nami/Prove-1.4.0` Bloccato.jpg è bloccato nel Finder. **1.** Prova a rinominarlo e poi a spostarlo nel Cestino: Nami dice che cosa non è riuscito e perché (È bloccato nel Finder), e il file resta com'era. Il Cestino con un file bloccato è il solo passo che non ho provato: macOS voleva un tuo permesso per la mia copia di prova. **2.** Nella rinomina di più foto insieme scrivi Mare.2027: i nomi diventano Mare.2027_1.jpg e così via, senza perdere 2027. **3.** Copia Japan 001.jpg e incollalo nella cartella Rinomina due volte, scegliendo Sostituisci: alla fine c'è una copia sola, intera.

## 31. Timbro neutro nella scheda Info

In Nami › Impostazioni, scheda Info, guarda il timbro in fondo. **1.** È grigio neutro, tenue ma leggibile. **2.** Vale lo stesso col tema opposto (`⌃⌘T`).

## 32. La foto aperta resta in vista quando la cartella cambia

Apri Japan 003.jpg in grande, nella cartella `~/Developer/_TestFiles/Nami/Prove-1.4.0`, poi ingrandiscila e ruotala (`E`). **1.** Nel Finder duplica Japan 001.jpg (`⌘D`): la copia finisce prima di quella aperta, ma Nami continua a mostrare Japan 003.jpg, con lo stesso zoom e la stessa rotazione, e cambia solo il conto nella barra. **2.** Sposta la copia nel Cestino: la foto è sempre quella. **3.** Ripeti i primi due punti mentre Kyoto.mp4 è in riproduzione: il video continua e non ricomincia da capo. **4.** Con una copia di Japan 003.jpg aperta in grande, spostala nel Cestino dal Finder: Nami passa a quella vicina.

## Domande

### d-anteprima-svg · L'anteprima degli SVG nel Finder

macOS non lascia a nessuna app l'anteprima degli SVG: la disegna col suo componente per le pagine web, da cui vengono il riquadro sbagliato e la barra di scorrimento. L'ho provato con un'anteprima di Nami registrata per gli SVG e per gli MKV: macOS la chiama per gli MKV e mai per gli SVG. La barra spaziatrice resta quindi com'è, e lo stesso vale per le miniature.

**C1**: un comando di Nami nel menu contestuale del Finder, con una scorciatoia da tastiera, che apre l'anteprima come la vuoi: proporzioni della prima tavola, lato maggiore di almeno 640 px, icone piccole ingrandite, Esc per chiudere.

**C2**: nessun comando in più: basta il doppio clic, con Nami come app predefinita.

Parere: **C1**, perché è quello che più si avvicina alla tua richiesta. Una terza strada, un programma sempre attivo che intercetta la barra spaziatrice nel Finder, vorrebbe il permesso di Accessibilità su tutto il Mac, e la sconsiglio.

### d-anteprima-video · L'anteprima nel Finder dei video che macOS non apre

Per MKV, WebM, FLV e WMV macOS non ha un'anteprima sua, e una di Nami funzionerebbe: barra spaziatrice e miniature nel Finder.

**C1**: aggiungerla in una prossima versione.

**C2**: lasciar perdere.

Parere: **C1**, perché la base è già pronta e Nami sa già leggere quei formati.

### d-scacchiera-grigi · La scacchiera in grande e i grigi

In grande la scacchiera è al 30%, coi colori opposti al tema, come nella tua richiesta. Risolve i disegni neri nel tema scuro e i bianchi nel chiaro, ma toglie contrasto ai grigi medi: nel tema scuro, dalla stima dei colori, da 3,7:1 a 1,5:1.

**C1**: tenerla così.

**C2**: scacchiera più tenue, al 15%: i grigi si leggono meglio, i neri un po' meno.

**C3**: stessa scacchiera delle miniature: chiara di norma, scura quando il disegno è chiaro.

Parere: **C3**, perché sceglie le caselle guardando il disegno, e nessun colore resta sotto 3:1.

### d-tre-dita · Il trackpad con le impostazioni di serie di macOS

Le tre dita arrivano a Nami solo se in macOS Scorri tra le pagine le comprende, come sul tuo Mac. Con le impostazioni di serie passano da uno Spazio all'altro, e chi scarica Nami non ha un gesto per cambiare immagine finché non attiva la casella delle due dita.

**C1**: attivare da sola la casella delle due dita quando macOS non passa le tre dita alle app. Sul tuo Mac non cambia niente.

**C2**: lasciarla disattivata per tutti; la nota sotto la casella spiega già da che cosa dipendono le tre dita.

Parere: **C1**, perché su un Mac appena configurato lo sfioramento sembrerebbe non funzionare.

### d-due-punti · I due punti nei nomi dei file

Il Finder mostra `/` nei nomi in cui sul disco c'è `:`. Nella finestra di rinomina Nami fa come il Finder, ma nella griglia, nel titolo e nella barra scrive ancora `:`.

**C1**: scrivere `/` dappertutto, come il Finder.

**C2**: lasciare `:` nella griglia, nel titolo e nella barra.

Parere: **C1**, perché lo stesso file ha un nome solo in tutto il Mac.

## Aggiornamenti recenti

| Funzione | Voce | Richiesta | Riscontro | Esito |
|---|---|---|---|---|
| Finestre, lingua, informazioni, icona, SVG | 1.3.0-01 | | Tredici prove approvate (tre con una richiesta), tre accettabili, due no | Le otto da rivedere sono nelle prove 15-18, 21, 26, 27 e 31 |
| Icona con la fascia turchese | 1.2.0-01 | | Non provata | Sostituita dall'icona col sole |

## Prossimi passi

- **Adesso** lascia aggiornare Nami da sola (prova 1), poi converti le prime foto (prove 2-6): è la novità della 1.5.0.
- **Poi** file esistenti e metadati (prove 8 e 9), e la chiusura con un lotto in corso (prova 11).
- **Della 1.4.0** comincia dagli SVG (prova 21), che erano il difetto più grave; poi schede e lingua (prove 16-18), trackpad e scorciatoie (prove 23 e 24).
- **I testi dell'app**, conversione compresa, non sono in questo documento: si correggono, quando vuoi, nella pagina [Testi di Nami](https://claude.ai/code/artifact/d14591de-d08c-4b0e-9662-c45966907d90), che salva da sola.
- **I testi del sito** aspettano il tuo sì nella pagina [Testi del sito di Nami](https://claude.ai/code/artifact/d55835fc-5ca3-48c4-9e29-5680f09df35e): online va solo quello che approvi.
- **Da fare solo col tuo via**: Tavolozza, la modifica delle immagini.
- **Dopo la 1.5.0**: gli altri rilievi della verifica del codice (Molo) e lo studio di un FFmpeg aggiornato (Cinepresa).
