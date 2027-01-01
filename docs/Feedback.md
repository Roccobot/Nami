# Feedback Nami

Versione **1.10.0**: Modifica/Annota, una barra sola in basso, visualizzatore senza barra, immagini più veloci, volume al 200%, tasti nuovi, scacchiera uguale nei due temi e convertitore più fluido.
[il DF](https://nami-feedback.roccobot-b90.workers.dev/feedback).
Commit prodotto su `main`: `7c48fb0` (1.10.0), sopra `1649a0e` (1.9.0).

La [guida di manutenzione](Feedback-maintenance.md) spiega come prendere in carico il giro.
Giro **1.10.0**: 27 prove nuove. Le 18 del giro precedente sono concluse.

| Voce | Stato | Commento dell'utente | Azione successiva |
|---|---|---|---|
| 1.10.0-01 | Non provato | | Attendere il collaudo. |
| 1.10.0-02 | Non provato | | Attendere il collaudo. |
| 1.10.0-03 | Non provato | | Attendere il collaudo. |
| 1.10.0-04 | Non provato | | Attendere il collaudo. |
| 1.10.0-05 | Non provato | | Attendere il collaudo. |
| 1.10.0-06 | Non provato | | Attendere il collaudo. |
| 1.10.0-07 | Non provato | | Attendere il collaudo. |
| 1.10.0-08 | Non provato | | Attendere il collaudo. |
| 1.10.0-09 | Non provato | | Attendere il collaudo. |
| 1.10.0-10 | Non provato | | Attendere il collaudo. |
| 1.10.0-11 | Non provato | | Attendere il collaudo. |
| 1.10.0-12 | Non provato | | Attendere il collaudo. |
| 1.10.0-13 | Non provato | | Attendere il collaudo. |
| 1.10.0-14 | Non provato | | Attendere il collaudo. |
| 1.10.0-15 | Non provato | | Attendere il collaudo. |
| 1.10.0-16 | Non provato | | Attendere il collaudo. |
| 1.10.0-17 | Non provato | | Attendere il collaudo. |
| 1.10.0-18 | Non provato | | Attendere il collaudo. |
| 1.10.0-19 | Non provato | | Attendere il collaudo. |
| 1.10.0-20 | Non provato | | Attendere il collaudo. |
| 1.10.0-21 | Non provato | | Attendere il collaudo. |
| 1.10.0-22 | Non provato | | Attendere il collaudo. |
| 1.10.0-23 | Non provato | | Attendere il collaudo. |
| 1.10.0-24 | Non provato | | Attendere il collaudo. |
| 1.10.0-25 | Non provato | | Attendere il collaudo. |
| 1.10.0-26 | Non provato | | Attendere il collaudo. |
| 1.10.0-27 | Non provato | | Attendere il collaudo. |

## 1. Aggiornamento alla 1.10.0

Apri la Nami che hai e scegli Nami › Controlla aggiornamenti…, oppure aspetta il controllo del giorno. **1.** La finestra propone la 1.10.0 con le note in italiano; scegli Installa, poi Installa e Riavvia. **2.** Nami › Informazioni su Nami dice Versione 1.10.0 (10).

## 2. Il visualizzatore senza barra

La prima volta, copia il percorso della cartella col pulsante Copia, poi in Nami premi `⌘G`, `⌘V` e Invio: `~/Developer/_TestFiles/Nami/Prove-1.10.0/Foto`. Apri in grande una foto. **1.** In alto restano solo i tre pulsanti di macOS, sopra l'immagine, senza una fascia loro. **2.** Passa col puntatore in cima senza fermarti: non compare niente. **3.** Fermalo lassù: dopo 0,6 secondi compaiono il percorso e i pulsanti, senza etichette, e spariscono quando te ne vai. **4.** Lo spazio vuoto fra percorso e pulsanti trascina la finestra. **5.** A schermo intero i tre pulsanti sono nascosti e compaiono con gli altri. L'immagine non si sposta mai.

## 3. La barra delle miniature e la prima riga

In Nami › Impostazioni, scheda Generali, Nascondi automaticamente è una casella sola e riguarda soltanto le miniature. Tu la trovi attivata, perché avevi scelto Tutte le finestre. **1.** Con la casella attivata, nelle miniature la barra compare fermando il puntatore in alto. **2.** Toglila: la barra resta sempre in vista, e la prima riga di `~/Developer/_TestFiles/Nami/Prove-1.10.0/Foto` comincia sotto di lei, intera. **3.** Scorri: le righe passano dietro la barra. **4.** Ripeti a schermo intero, nel tema chiaro e nel tema scuro: in alto non resta nessuna striscia sfocata sopra la prima riga.

## 4. La barra in basso, uguale nelle due viste

Apri `~/Developer/_TestFiles/Nami/Prove-1.10.0/Foto`. **1.** Senza selezione, in basso a sinistra leggi quanti elementi ha la cartella e quanto pesano. **2.** Seleziona una foto: ci sono posizione, nome, tipo, peso e, a destra, le dimensioni. Aprila in grande: gli stessi dati restano negli stessi posti. **3.** Selezionane tre: una pillola turchese dice quante sono e quanto pesano insieme. Dimmi se si nota abbastanza. **4.** Nelle miniature il cursore a destra ne cambia la grandezza; su un'immagine è lo zoom.

## 5. I pannelli in basso

Apri `~/Developer/_TestFiles/Nami/Prove-1.10.0/Foto` e premi `⌘T` due volte. **1.** I tre pannelli sono al centro della barra in basso. **2.** Apri in grande una foto in uno solo, poi passa da un pannello all'altro: i pannelli e il `+` restano fermi, anche a schermo intero. **3.** Trascina un pannello lungo la fila per cambiargli posto, poi fuori per farne una finestra, poi di nuovo nella fila. **4.** La `✕` e il tasto destro chiudono. **5.** Chiudili finché ne resta uno: al loro posto c'è il percorso.

## 6. Il percorso in basso

**1.** Con un pannello solo il percorso è in basso al centro, nelle miniature e su un'immagine: `/` per il disco, `~/` per la tua cartella, e Scrivania o Immagini da sole. **2.** Un clic su una cartella del percorso la apre. Al passaggio del puntatore compare la matita, che apre il campo sul posto. **3.** Premi `⌘T` e apri un'altra cartella: nelle miniature ogni pannello ha il suo percorso, e sul pannello che non è davanti il primo clic lo porta davanti. **4.** Apri in grande una foto: il suo pannello ha il nome del file; ferma il puntatore lì e compare il percorso completo, con cartelle e matita. **5.** I puntini all'inizio di un percorso abbreviato aprono l'elenco delle cartelle nascoste.

## 7. Che cosa cede quando stringi la finestra

Con due pannelli apri in grande una foto di `~/Developer/_TestFiles/Nami/Prove-1.10.0/Foto`, lascia il puntatore sull'immagine e stringi piano la finestra. **1.** Spariscono nell'ordine le coordinate, il tipo, metà del cursore e il `+`; poi si accorciano i percorsi e il nome del file; in ultimo il resto. **2.** Nelle miniature, con tre foto selezionate, la pillola passa da 3 di 18 selezionati a 3/18. **3.** I pannelli restano al centro a ogni larghezza.

## 8. Vai alla cartella al centro

**1.** Premi `⌘G`: il campo compare al centro della finestra di Nami, non più sulla barra. **2.** La matita accanto al percorso apre invece il campo sul percorso, come prima. **3.** Nel campo al centro `⎋` e un clic fuori chiudono senza cambiare cartella.

## 9. AVIF e altre foto senza trasparenza

Apri `~/Desktop/Nuove`. **1.** Scorri in grande i tuoi AVIF e aspetta che siano nitidi: nessuno mostra più la griglia né le linee tratteggiate. **2.** Succedeva anche con HEIC, TIFF, PNG e JPEG oltre gli 8 bit: apri `~/Developer/_TestFiles/Nami/Prove-1.10.0/Foto/Verticale a 16 bit.tif`, che deve essere dritta e senza griglia. **3.** I disegni di `~/Developer/_TestFiles/Nami/Prove-1.10.0/Trasparenze` la griglia ce l'hanno ancora.

## 10. Aprire e ingrandire più in fretta

Apri `~/Desktop/Nuove`, poi una cartella coi tuoi RAW. **1.** Seleziona un file con un clic, aspetta un secondo e aprilo: deve essere subito nitido. **2.** Passa da un'immagine all'altra con le frecce, anche all'indietro e anche tenendo premuto il tasto. **3.** Ingrandisci e riduci più volte: dopo la prima lettura ogni passo è immediato, su AVIF, RAW, PNG, WebP, TIFF e PSD. **4.** Arriva al 100% su un HEIC grande: l'interfaccia non si ferma più. **5.** Se un formato ti sembra ancora lento, scrivimi quale e quanti megapixel ha.

## 11. Le miniature già viste

**1.** Apri una cartella pesante e aspetta che le miniature ci siano tutte. **2.** Chiudi Nami, riaprila e torna in quella cartella: le miniature compaiono subito. **3.** Nelle Impostazioni, scheda Avanzate, trovi Miniature salvate: spazio massimo (1 GB di serie), giorni (7 di serie), quanto occupano e il pulsante che le elimina. **4.** Le prime a essere cancellate sono quelle delle cartelle che non apri da più tempo.

## 12. La scacchiera nei due temi

Apri `~/Developer/_TestFiles/Nami/Prove-1.10.0/Trasparenze`. **1.** Guarda Disegno nero su trasparenza.png nel tema chiaro e nel tema scuro: la griglia ha la stessa trasparenza, leggibile e mai opaca. **2.** Lo stesso con Disegno bianco su trasparenza.png. **3.** Dimmi se uno dei quattro casi ti sembra ancora troppo marcato o troppo debole.

## 13. La proporzione nelle informazioni

In `~/Developer/_TestFiles/Nami/Prove-1.10.0/Foto` premi `I` su tre file. **1.** Japan 031.jpg ha Proporzione 3:2, sotto le dimensioni in pixel. **2.** Proporzione 16-9.jpg ha 16:9. **3.** Proporzione qualunque.jpg non ha la riga, perché la sua frazione non è fra quelle note.

## 14. Video: volume al 200% e salti

Apri in grande `~/Developer/_TestFiles/Nami/Prove-1.10.0/Video/Audio basso.mp4`. **1.** Porta il volume oltre il 100%, col cursore o con `↑`: arriva al 200% e si sente di più, senza distorsione. **2.** I due pulsanti accanto a quello che riproduce saltano di 10 secondi, come le frecce. **3.** Prova con un tuo video dall'audio basso. Un video già registrato al massimo guadagna poco, perché Nami frena i picchi prima che si rovinino.

## 15. Tasti nuovi e menu Visualizza

In `~/Developer/_TestFiles/Nami/Prove-1.10.0/Foto`, sulle miniature: **1.** `G` passa alla vista a griglia, `J` alla giustificata, `C` a quella a cascata. **2.** `⌘L` apre Layout…. **3.** Nel menu Visualizza c'è Criterio di ordinamento, prima di Layout…, con le stesse voci del pulsante. **4.** Nel menu File, sotto Modifica/Annota…, c'è Ottieni informazioni, che prima aveva solo il tasto `I` e il clic destro. **5.** Su una foto in grande `X` o `9` la adattano alla finestra, `Z` o `0` la mostrano al 100%.

## 16. Seleziona tutto tenendo premuto

In `~/Developer/_TestFiles/Nami/Prove-1.10.0/Foto`, sulle miniature: **1.** Tieni premuto il pulsante del mouse su una foto senza muoverti: dopo un secondo sono selezionate tutte, anche se quella era già selezionata. **2.** Rilascia prima del secondo: resta selezionata solo quella. **3.** Trascina subito una foto: il trascinamento funziona come sempre. **4.** Dimmi se un secondo è la durata giusta.

## 17. Suggerimenti e finestrella Elimina

**1.** Fermati su un pulsante della barra o su una ⓘ: il suggerimento compare dopo mezzo secondo. **2.** Seleziona una foto e premi `⌫`: nella finestrella il segno ⚠️ e il titolo Elimina sono al centro. Poi scegli Annulla.

## 18. Convertitore: la filigrana senza file

In `~/Developer/_TestFiles/Nami/Prove-1.10.0/Foto` seleziona tre foto e premi `⌘U`. **1.** Attiva la Filigrana senza scegliere un file: la scheda dice Seleziona un'immagine per la filigrana. **2.** Premi Converti: una finestrella al centro chiede l'immagine. Annulla torna al convertitore. **3.** Ripeti e premi Seleziona…: si apre la scelta del file di macOS; indica `~/Developer/_TestFiles/Nami/Prove-1.7.0/Firma.svg` e la conversione parte.

## 19. Convertitore: lo sfondo del testo

Nel convertitore aggiungi Filtri › Testo, scrivi tre righe di lunghezza diversa e attiva Sfondo. **1.** Di serie lo sfondo segue ogni riga, con gli angoli stondati dentro e fuori, come in AIV. **2.** In Forma dello sfondo, Riquadro rimette il rettangolo di prima. **3.** Un tuo profilo salvato con un testo tiene il riquadro.

## 20. Convertitore: zoom e menu Aiuto

Apri `~/Desktop/Nuove`, seleziona le foto e premi `⌘U`. **1.** Ingrandisci e sposta l'anteprima con la rotella, il pizzico e il cursore: deve essere fluida, e tornare nitida appena ti fermi. Su 48 megapixel un passo di zoom è passato in media da 13 millesimi di secondo a meno di uno. **2.** Con il convertitore in primo piano fai clic su Aiuto nella barra dei menu: gli altri menu non ricompaiono, e Sito ufficiale si può scegliere.

## 21. Modifica/Annota: come si apre

In `~/Developer/_TestFiles/Nami/Prove-1.10.0/Foto`: **1.** Seleziona una foto e premi `⌘E`. **2.** Fai lo stesso con una foto aperta in grande. **3.** Con due foto selezionate `⌘E` mostra l'avviso che hai scritto tu. **4.** Su un video non succede niente. **5.** La voce è anche nel menu File, sotto Converti…, e nel clic destro.

## 22. Modifica/Annota: disegnare

**1.** Disegna una freccia, una linea, un rettangolo, un'ellisse e un tratto a mano libera. **2.** Curva la freccia dalla maniglia a metà. **3.** `⇧` tiene gli angoli a 45 gradi e fa quadrati e cerchi, `⌥` disegna dal centro. **4.** Sposta un elemento vicino ai bordi, al centro o a un altro elemento: una guida mostra a che cosa si aggancia, e `⌘` sospende l'aggancio. **5.** Appena fuori da un angolo il puntatore ruota l'elemento. **6.** `⌘Z` e `⇧⌘Z` non hanno un limite di passi.

## 23. Modifica/Annota: testo, pillola, pannello sfocato

**1.** Con Testo fai clic sull'immagine e scrivi: in testa all'elenco ci sono i dieci caratteri di Nami, poi i tuoi. **2.** Attiva Sfondo: la striscia segue le righe. **3.** Disegna una Pillola e un Pannello sfocato, e scrivici dentro col doppio clic. **4.** Metti una freccia sotto il pannello sfocato e trascinala: la sfocatura la segue. **5.** Una sfocatura non basta a nascondere una targa: per quello serve un rettangolo pieno, e il suggerimento lo dice.

## 24. Modifica/Annota: colori, stili, elenco

**1.** Tieni premuto un colore e scorri: cambia la luminosità, come in AIV. Altro colore… apre la finestra Colori di macOS. **2.** Un doppio clic su qualunque cursore lo riporta al valore di serie. **3.** Il `+` di Stili salva l'aspetto dell'elemento scelto. **4.** In Posizione allinea un elemento all'immagine, o più elementi fra loro. **5.** In Elementi nascondi, blocca e riordina trascinando. **6.** Dimmi se le due colonne sono nell'ordine che ti serve.

## 25. Modifica/Annota: le regolazioni

Con lo strumento Regolazioni: **1.** Attiva Esposizione, Vividezza, Curve, Scala di grigi, Nitidezza, Riduzione del rumore e Aggiunta di rumore, e muovi i valori: la foto cambia mentre trascini, gli elementi no. **2.** Il pannello sfocato sfoca la foto già regolata. **3.** Prova con uno dei tuoi AVIF pesanti di `~/Desktop/Nuove` e dimmi se l'attesa è accettabile.

## 26. Modifica/Annota: un'altra immagine sopra

**1.** Con Immagine… aggiungi `~/Developer/_TestFiles/Nami/Prove-1.10.0/Trasparenze/Disegno bianco su trasparenza.png` sopra una foto; puoi anche trascinarla nella finestra o incollarla. **2.** Attiva la traccia esterna e il colore sopra: seguono il disegno, non il suo rettangolo. **3.** Con un doppio clic la ritagli sul posto.

## 27. Modifica/Annota: la copia

**1.** `⌘S` apre la finestra di macOS, col nome della foto seguito da `_modificata` e la scelta fra PNG e WebP. **2.** Cambia qualcosa e premi di nuovo `⌘S`: aggiorna quella copia, senza domande. **3.** Prova a salvare sopra l'originale: Nami rifiuta. **4.** Chiudi la finestra con del lavoro non salvato: una domanda ti ferma. **5.** L'originale resta com'era, data compresa.

## Domande

### d-seconda-tappa · Che cosa viene prima nella seconda tappa di Modifica/Annota

Mancano ancora Ritaglio, Raddrizza, Prospettiva e Angoli, con le rotazioni e gli specchi. Sono tutti strumenti che cambiano la forma della foto.

**C1**: tutti insieme nella prossima versione.

**C2**: prima Ritaglio e Raddrizza, che servono più spesso, poi gli altri due.

Parere: **C1**, perché hanno le stesse maniglie sull'immagine e farli insieme costa poco più di farne due.

## Aggiornamenti recenti

| Funzione | Voce | Richiesta | Riscontro | Esito |
|---|---|---|---|---|
| Visualizzatore, pannelli, tasti, video, convertitore, Modifica/Annota | 1.9.0-01 | Le diciassette richieste del giro 1.9.0, la scacchiera e quattro arrivate in chat | 13 prove approvate su 18, quattro accettabili, una non approvata per gli AVIF | Fatto nella 1.10.0, da provare |
| Barra, percorso, trasparenza, Illustrator, informazioni, convertitore | 1.8.0-01 | Le ventuno richieste del giro 1.8.0 e tre arrivate in chat: pulsanti nel visualizzatore, campi vuoti, mappe | 32 prove approvate su 34, due accettabili | Fatto nella 1.9.0 e approvato, con le correzioni nella 1.10.0 |

## Prossimi passi

- **Adesso** lascia aggiornare Nami da sola (prova 1), poi il visualizzatore, la barra in alto e quella in basso (prove 2-8): cambiano il modo in cui la usi ogni giorno.
- **Poi** velocità, miniature, scacchiera e informazioni (prove 9-13), video, tasti e selezione (prove 14-17), convertitore (prove 18-20).
- **Infine** Modifica/Annota (prove 21-27), che è la parte nuova più grande.
- **Da decidere**: l'ordine della seconda tappa di Modifica/Annota.
- **La prossima versione** comincia da lì: Ritaglio, Raddrizza, Prospettiva e Angoli.
- **I testi dell'app** si correggono, quando vuoi, nella pagina [Testi di Nami](https://claude.ai/code/artifact/d14591de-d08c-4b0e-9662-c45966907d90), che salva da sola.
- **I testi del sito** aspettano il tuo sì nella pagina [Testi del sito di Nami](https://claude.ai/code/artifact/d55835fc-5ca3-48c4-9e29-5680f09df35e): online va solo quello che approvi.
