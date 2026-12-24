# Feedback Nami

Versione **1.4.0**: SVG veloci da aprire e da ingrandire, schede sempre disponibili, gesti del trackpad e scorciatoie nuove, rinomina con l'estensione a parte, operazioni sui file più sicure, scacchiera della trasparenza, icona senza bordo.
[il DF](https://nami-feedback.roccobot-b90.workers.dev/feedback).
Commit prodotto su `main`: `bbf9d46` (1.4.0), sopra `41a6b9a` (1.3.0).

La [guida di manutenzione](Feedback-maintenance.md) spiega come prendere in carico il giro.
Giro **1.4.0**: 18 prove nuove, nate dalle tue risposte al giro 1.3.0, che è chiuso.

| Voce | Stato | Commento dell'utente | Azione successiva |
|---|---|---|---|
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

## 1. Aggiornamento dalla 1.3.0 e icona senza bordo

Apri la Nami 1.3.0 che hai e scegli Nami › Controlla aggiornamenti…, oppure aspetta il controllo del giorno. **1.** La finestra propone la 1.4.0 con le note in italiano; scegli Installa, poi Installa e Riavvia. **2.** Nami › Informazioni su Nami dice Versione 1.4.0 (4). **3.** L'icona è piatta, senza il bordo chiaro che le dava macOS, e resta la stessa nel tema scuro. Se nel Dock o nel Finder vedi ancora quella vecchia, è la memoria di macOS: si aggiorna da sola dopo un riavvio del Mac.

## 2. Schede sempre disponibili, con la testata che si nasconde intera

La prima volta, copia il percorso della cartella col pulsante Copia, poi nel Finder premi `⌘⇧G`, `⌘V` e Invio: `~/Developer/_TestFiles/Nami/Prove-1.4.0`. Lascia attiva Nascondi automaticamente la barra degli strumenti (Nami › Impostazioni, scheda Generale). **1.** Con Nami aperta e Crea schede al volo attiva, dal Finder apri Japan 001.jpg, poi Japan 002.jpg: il secondo si apre in una scheda nuova. **2.** Porta il puntatore in cima alla finestra e poi via: pulsanti, strumenti e schede compaiono e si nascondono insieme, e l'immagine sotto non si sposta. Il fondo satinato lascia leggere il nome anche sopra una foto chiara. **3.** Premi + e - nella testata: la percentuale compare sotto i comandi, tutta leggibile. **4.** Ripeti il punto 2 a tutto schermo. **5.** Disattiva Crea schede al volo e apri Japan 003.jpg: prende il posto del file nella scheda attiva. Alla fine riattiva la casella.

## 3. Più file insieme in più schede, anche con Nami chiusa

In Nami › Impostazioni, scheda Generale, imposta Quando apri più file insieme su Più schede. **1.** Nella cartella `~/Developer/_TestFiles/Nami/Prove-1.4.0` seleziona Japan 001.jpg, 002 e 003 e trascinali sull'icona di Nami nel Dock: si aprono tre schede nella stessa finestra. **2.** Chiudi Nami con `⌘Q` e ripeti: le schede sono al loro posto fin dal primo istante, sopra l'immagine non c'è una striscia fuori posto e niente si sposta quando compaiono i comandi. **3.** Trascina dieci file o più: la domanda parla di schede. Alla fine torna a Cartella.

## 4. Cambio di lingua con l'avviso di riavvio

Apri due schede, poi scegli Vista › Inglese o lingua di macOS (`⌃⌘L`). **1.** Compare un avviso: Chiudi completamente Nami e riaprila per rendere effettivo il cambio di lingua, coi pulsanti Riavvia l'app e Non adesso. **2.** Con Non adesso non cambia niente finché non riapri Nami; premendo di nuovo `⌃⌘L` torni alla lingua di prima senza avvisi. **3.** Premi ancora `⌃⌘L` e scegli Riavvia l'app: Nami si chiude, si riapre in inglese, tutta, e ritrova le schede della finestra usata per ultima. Di una vista divisa torna solo il riquadro attivo. **4.** Alla fine torna all'italiano allo stesso modo.

## 5. Impostazioni senza scatti

Apri Nami › Impostazioni e passa più volte da una scheda all'altra. **1.** La finestra prende subito la misura giusta, col bordo in alto fermo, senza allungarsi in due tempi. **2.** Su uno schermo basso le schede Generale e Azioni scorrono, e nessun testo è tagliato.

## 6. App che rinomina: Name Mangler o un'altra

In Nami › Impostazioni, scheda Azioni, sotto Usa Name Mangler per rinominare c'è un riquadro. **1.** Dice Name Mangler rilevato, col percorso della tua copia. **2.** Scegli un'app… ti lascia scegliere un'altra app: il riquadro e la casella prendono il suo nome, e Rileva Name Mangler torna alla ricerca automatica. **3.** Attiva la casella, apri la cartella `~/Developer/_TestFiles/Nami/Prove-1.4.0/Rinomina`, seleziona le quattro foto e premi Invio: si apre l'app scelta con i quattro file.

## 7. SVG veloci da aprire e da ingrandire

Nella cartella `~/Developer/_TestFiles/Nami/Prove-1.4.0` apri in grande SVG con 1500 tracciati.svg, poi 07 Icona senza nuvole.svg. **1.** Si aprono senza bloccare Nami. **2.** Ingrandisci e riduci di continuo fino al 400%: lo zoom segue il gesto, e il disegno torna nitido appena ti fermi. **3.** Ingrandito, sposta l'immagine: niente zone vuote che restano. **4.** 01 Stili nel testo.svg ha ancora gli stili giusti (verde, grassetto, corsivo, centrato, rosso spaziato). **5.** Icona da 24 px.svg riempie la finestra e si ingrandisce ancora, sempre nitida. **6.** Prova anche coi tuoi SVG che erano lenti. Tre casi restano meno rapidi: un disegno con 20.000 tracciati compare dopo circa un secondo e mezzo, il primo SVG con testo dopo l'avvio di Nami in mezzo secondo al massimo, e una miniatura complessa può restare in bozza per qualche secondo prima di diventare nitida.

## 8. Doppio clic su un SVG

In Nami › Impostazioni, scheda Generale, premi Imposta come app predefinita; se non vuoi cambiarla, salta questa prova. **1.** Nel Finder apri con un doppio clic 07 Icona senza nuvole.svg, nella cartella `~/Developer/_TestFiles/Nami/Prove-1.4.0`: si apre in Nami, con le proporzioni della tavola e senza bordi in più. **2.** L'anteprima con la barra spaziatrice, invece, resta quella di macOS: perché, e che cosa si può fare al suo posto, è nella prima domanda qui sotto.

## 9. Trackpad: due dita spostano, tre dita cambiano immagine

Apri Japan 003.jpg in grande e ingrandiscila. **1.** Due dita spostano l'immagine in ogni direzione, fino ai bordi, e non passano mai a un'altra. **2.** Tre dita verso sinistra o destra passano alla successiva o alla precedente, anche con l'immagine ingrandita. **3.** In Nami › Impostazioni, scheda Azioni, attiva Scorri con due dita per cambiare immagine: con l'immagine tutta in vista due dita la cambiano, una per gesto; ingrandita, due dita la spostano. **4.** La rotella del mouse si comporta come prima; il Magic Mouse, che per macOS è una superficie a sfioramento, si comporta come il trackpad.

## 10. Frecce con ⌘ e ⇧Spazio

**1.** Nelle miniature `⌘↑` sale alla cartella superiore, `⌘↓` apre l'elemento selezionato, `⌘←` e `⌘→` vanno indietro e avanti. **2.** In grande `⌘↑` e `⌘←` vanno alla prima immagine, `⌘↓` e `⌘→` all'ultima. **3.** `⇧Spazio` torna alle miniature, anche da Kyoto.mp4. **4.** Nel video `⌥←` e `⌥→` vanno di un fotogramma alla volta. **5.** Mentre rinomini un file, `⌘←` e `⌘→` spostano il cursore nel testo e non cambiano cartella.

## 11. Scacchiera della trasparenza

Nella cartella `~/Developer/_TestFiles/Nami/Prove-1.4.0` ci sono tre disegni su trasparenza: nero, grigio e bianco. **1.** Nella griglia dietro ognuno c'è una scacchiera, e tutti e tre si leggono, nei due temi (`⌃⌘T`). **2.** In grande la scacchiera è più tenue, coi colori opposti al tema, e resta ferma mentre ingrandisci. **3.** Le foto senza trasparenza non hanno scacchiera. **4.** Guarda bene il disegno grigio in grande: è quello che ci perde di più, e la domanda qui sotto riguarda lui.

## 12. Byte esatti e proporzioni nella barra

Apri Japan 003.jpg in grande. **1.** Fermando il puntatore sul peso, il suggerimento dice i byte esatti, coi punti delle migliaia. **2.** Le proporzioni sono scritte come 16:9, 3:2 o 4:3 quando la foto corrisponde a un formato noto; altrimenti restano due numeri.

## 13. Pannello delle informazioni in vetro scuro

Apri Japan 001.jpg in grande e premi `I`. **1.** Il pannello è scuro, traslucido e sfocato, e si legge anche sopra un'immagine chiara. **2.** Stringi la finestra trascinandone l'angolo: quando lo spazio non basta il pannello scorre, poi sparisce, e ricompare appena c'è di nuovo posto, senza lasciare il mouse. **3.** Dimensione ha fra parentesi i byte esatti. **4.** Fra gli altri campi non ci sono più Modello di colore né i secondi nelle date.

## 14. Rinomina con l'estensione a parte

Nella cartella `~/Developer/_TestFiles/Nami/Prove-1.4.0/Rinomina` seleziona Japan 007.jpg e rinominala. **1.** È selezionato solo il nome; l'estensione è a destra, non modificabile, con un lucchetto. **2.** Un clic sul lucchetto la sblocca, con una nota: cambiare l'estensione non converte il file. Il tasto Tab passa dal nome all'estensione. **3.** Un nome vuoto, o già usato da un altro file, dà un avviso e non perdi quello che hai scritto.

## 15. La selezione resta dopo una rinomina

Nella stessa cartella: **1.** rinomina un file, e dopo la rinomina è ancora selezionato, anche se cambia posto. **2.** Seleziona tre foto e rinominale insieme: restano selezionate tutte e tre. **3.** Con le tre foto selezionate, la freccia a sinistra o in alto lascia selezionata solo la prima, quella a destra o in basso solo l'ultima. **4.** Con due o più elementi selezionati, anche con `⌘A`, in basso a destra c'è la pillola col loro numero e il peso. **5.** Un clic su una delle foto selezionate lascia selezionata solo quella, come nel Finder.

## 16. Avvisi quando un'operazione non riesce

Nella cartella `~/Developer/_TestFiles/Nami/Prove-1.4.0` Bloccato.jpg è bloccato nel Finder. **1.** Prova a rinominarlo e poi a spostarlo nel Cestino: Nami dice che cosa non è riuscito e perché (È bloccato nel Finder), e il file resta com'era. Il Cestino con un file bloccato è il solo passo che non ho provato: macOS voleva un tuo permesso per la mia copia di prova. **2.** Nella rinomina di più foto insieme scrivi Mare.2027: i nomi diventano Mare.2027_1.jpg e così via, senza perdere 2027. **3.** Copia Japan 001.jpg e incollalo nella cartella Rinomina due volte, scegliendo Sostituisci: alla fine c'è una copia sola, intera.

## 17. Timbro neutro nella scheda Info

In Nami › Impostazioni, scheda Info, guarda il timbro in fondo. **1.** È grigio neutro, tenue ma leggibile. **2.** Vale lo stesso col tema opposto (`⌃⌘T`).

## 18. La foto aperta resta in vista quando la cartella cambia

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
| Finestre, lingua, informazioni, icona, SVG | 1.3.0-01 | | Tredici prove approvate (tre con una richiesta), tre accettabili, due no | Le otto da rivedere sono nelle prove 1-4, 7, 12, 13 e 17 |
| Icona con la fascia turchese | 1.2.0-01 | | Non provata | Sostituita dall'icona col sole |

## Prossimi passi

- **Adesso** apri la Nami 1.3.0 e lasciala aggiornare da sola (prova 1), poi gli SVG (prova 7): era il difetto più grave.
- **Poi** schede e lingua (prove 2-4), trackpad e scorciatoie (prove 9 e 10), e le altre.
- **I testi dell'app** non sono più in questo documento: si correggono, quando vuoi, nella pagina [Testi di Nami](https://claude.ai/code/artifact/d14591de-d08c-4b0e-9662-c45966907d90), che salva da sola.
- **I testi del sito** aspettano il tuo sì nella pagina [Testi del sito di Nami](https://claude.ai/code/artifact/d55835fc-5ca3-48c4-9e29-5680f09df35e): online va solo quello che approvi.
- **Da fare solo col tuo via**: Tavolozza, la modifica delle immagini.
- **Dopo la 1.4.0**: gli altri rilievi della verifica del codice (Molo) e lo studio di un FFmpeg aggiornato (Cinepresa).
