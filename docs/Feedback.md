# Feedback Nami

Versione **1.9.0**: barra degli strumenti e schermo intero rifatti, percorso con previsioni, scacchiera nuova, file di Illustrator, informazioni complete con le mappe, frecce nei video e il convertitore a moduli.
[il DF](https://nami-feedback.roccobot-b90.workers.dev/feedback).
Commit prodotto su `main`: `1649a0e` (1.9.0), sopra `309ae42` (1.8.0).

La [guida di manutenzione](Feedback-maintenance.md) spiega come prendere in carico il giro.
Giro **1.9.0**: 18 prove nuove. Le 34 del giro precedente sono concluse.

| Voce | Stato | Commento dell'utente | Azione successiva |
|---|---|---|---|
| 1.9.0-01 | Non provato | | Attendere il collaudo. |
| 1.9.0-02 | Non provato | | Attendere il collaudo. |
| 1.9.0-03 | Non provato | | Attendere il collaudo. |
| 1.9.0-04 | Non provato | | Attendere il collaudo. |
| 1.9.0-05 | Non provato | | Attendere il collaudo. |
| 1.9.0-06 | Non provato | | Attendere il collaudo. |
| 1.9.0-07 | Non provato | | Attendere il collaudo. |
| 1.9.0-08 | Non provato | | Attendere il collaudo. |
| 1.9.0-09 | Non provato | | Attendere il collaudo. |
| 1.9.0-10 | Non provato | | Attendere il collaudo. |
| 1.9.0-11 | Non provato | | Attendere il collaudo. |
| 1.9.0-12 | Non provato | | Attendere il collaudo. |
| 1.9.0-13 | Non provato | | Attendere il collaudo. |
| 1.9.0-14 | Non provato | | Attendere il collaudo. |
| 1.9.0-15 | Non provato | | Attendere il collaudo. |
| 1.9.0-16 | Non provato | | Attendere il collaudo. |
| 1.9.0-17 | Non provato | | Attendere il collaudo. |
| 1.9.0-18 | Non provato | | Attendere il collaudo. |

## 1. Aggiornamento alla 1.9.0

Apri la Nami che hai e scegli Nami › Controlla aggiornamenti…, oppure aspetta il controllo del giorno. **1.** La finestra propone la 1.9.0 con le note in italiano; scegli Installa, poi Installa e Riavvia. **2.** Nami › Informazioni su Nami dice Versione 1.9.0 (9).

## 2. La barra degli strumenti

La prima volta, copia il percorso della cartella col pulsante Copia, poi nel Finder premi `⌘⇧G`, `⌘V` e Invio: `~/Developer/_TestFiles/Nami/Prove-1.9.0`. **1.** Apri la cartella Foto e apri in grande una foto: il titolo è al centro della finestra, non dello spazio fra i pulsanti. A finestra massimizzata è centrato sulla tacca. **2.** Nel visualizzatore non ci sono più Barra laterale, Preferiti, Indietro e Avanti: tornano con le miniature. **3.** Le icone dei pulsanti sono un po' più piccole, con respiro dai bordi. **4.** Stringi la finestra: il titolo si sposta solo quando incontra un pulsante, e si accorcia all'inizio solo quando non c'è più posto.

## 3. Nascondi automaticamente, anche a schermo intero

In Nami › Impostazioni, scheda Generali, Nascondi automaticamente ha tre scelte: Mai, Visualizzatore e Tutte le finestre. Tu trovi Tutte le finestre, perché avevi attivato l'opzione di prima. **1.** A schermo intero, con un'immagine aperta, porta il puntatore in cima piano, poi veloce: la barra compare tutta insieme, senza fascia nera e senza lampo. **2.** Fermati proprio nella fascia dove prima la barra non compariva. **3.** Scegli Visualizzatore: vale subito, senza riavvio, e la barra resta in vista sulle miniature. **4.** Con due pannelli, uno con un'immagine e uno con le miniature, la barra si nasconde solo nel primo, e la finestra non cambia misura.

## 4. Vai alla cartella, con ⌘G e la matita

**1.** Premi `⌘G`, oppure la matita accanto al percorso: il percorso diventa un campo. **2.** Scrivi `~/dev/te/nami`: sotto compaiono le cartelle vere che corrispondono. `↑` e `↓` scelgono, `⇥` completa, Invio apre, `⎋` chiude. **3.** Incolla un percorso copiato dal Finder con `⌥⌘C`, anche di un file: Nami lo apre. **4.** Riapri il campo e svuotalo: ci sono gli ultimi percorsi usati. **5.** Dimmi se le proposte sono nell'ordine che ti aspetti.

## 5. La scacchiera nuova

Apri `~/Developer/_TestFiles/Nami/Prove-1.9.0/Trasparenze`. **1.** Disegno nero su trasparenza.png ha una griglia sola, uguale su tutta la vista, e quattro linee tratteggiate sul margine dell'immagine, da un bordo all'altro. **2.** Disegno bianco su trasparenza.png nel tema chiaro ha la griglia scura, perché su quella chiara si perderebbe. **3.** Foto senza trasparenza.jpg non ha griglia né linee. **4.** Passa a schermo intero: la griglia è più marcata. **5.** Dimmi se l'intensità va bene nelle tre situazioni: vetro satinato, colore uniforme, schermo intero. Ho lasciato la griglia uguale dentro e fuori dall'immagine: le linee bastano a dire dov'è il margine.

## 6. Illustrator e SVGZ

Apri `~/Developer/_TestFiles/Nami/Prove-1.9.0/Vettoriali`. **1.** Cornici stondate.ai è un tuo file con dodici tavole: si apre sulla prima, e in basso al centro il selettore Tavola 1 di 12 passa alle altre, con le frecce o dall'elenco. **2.** Ingrandisci: il disegno resta netto. **3.** Mappa.ai e Biglietto compresso.svgz hanno miniatura, griglia e zoom come un SVG. **4.** Dal Finder, `⌘⇧V` su un file `.ai` apre l'anteprima di Nami. **5.** Prova con altri `.ai` tuoi. Due limiti: il nome delle tavole non si può leggere, e un `.ai` salvato senza compatibilità PDF non si apre.

## 7. La finestra Informazioni

In vista miniature seleziona una foto di `~/Developer/_TestFiles/Nami/Prove-1.9.0/Foto` e premi `I`. **1.** La finestra si apre con tutti i campi, alta quanto serve. **2.** Trascina il bordo in basso: cambia solo l'altezza, e il contenuto scorre. **3.** Aprila su foto, video e SVG tuoi: un campo senza informazioni non compare. Se ne vedi uno vuoto o inutile, mandami una cattura. **4.** Mostra meno campi vale solo per quella finestra; il pannello sull'immagine ha la sua scelta.

## 8. Apple Maps e Google Maps

**1.** Apri le informazioni di `~/Developer/_TestFiles/Nami/Prove-1.9.0/Foto/Con coordinate.jpg`: sotto Coordinate ci sono i due pulsanti. **2.** Apple Maps apre l'app Mappe su quel punto (Kyoto), Google Maps la pagina web nel tuo browser predefinito. **3.** I due pulsanti sono anche nel pannello delle informazioni sull'immagine aperta in grande. **4.** Li hanno anche i video con le coordinate, come quelli dei telefoni: prova `~/Developer/_TestFiles/Nami/Prove-1.9.0/Video/Video con coordinate.mov`, e poi un video tuo.

## 9. Le frecce nei video

Apri in grande `~/Developer/_TestFiles/Nami/Prove-1.9.0/Video/Video con coordinate.mov`. **1.** Durante la riproduzione `←` e `→` vanno indietro e avanti di 10 secondi, `↑` e `↓` regolano il volume. **2.** Metti in pausa: `→` apre la foto successiva, `←` la precedente, `⌘→` l'ultimo file, come con le immagini. **3.** Con `⇧` le frecce valgono per il video anche in pausa. **4.** La barra spaziatrice riproduce e mette in pausa, sempre.

## 10. La risposta al puntatore

**1.** Passa col puntatore su pulsanti, caselle, menu, righe ed elenchi in tutte le finestre: impostazioni, Layout…, Etichette…, Cartelle escluse…, le domande di conferma, i comandi dei video. **2.** Nelle miniature un'immagine ha una cornice sottile, che non ne cambia i colori, e una cartella un velo. **3.** I pulsanti della barra degli strumenti hanno l'effetto di macOS, e li ho lasciati così. **4.** Se trovi un elemento che si può premere e non risponde, scrivimi quale.

## 11. Suggerimenti e segni ⓘ

**1.** In Nami › Impostazioni fermati su una ⓘ: il testo compare in un riquadro della misura giusta, non più vuoto né a striscia. Un clic lo tiene aperto, `⎋` o un clic altrove lo chiude. **2.** La ⓘ nella finestra Conversione file fa lo stesso. **3.** Fermati su un pulsante della barra degli strumenti: il suggerimento compare in metà del tempo. **4.** Dimmi se 0,75 secondi sono giusti o ancora troppi.

## 12. Rinomina, Elimina e le altre finestrelle

**1.** Seleziona una foto di `~/Developer/_TestFiles/Nami/Prove-1.9.0/Foto` e scegli Rinomina: la finestrella è al centro dello schermo. **2.** Annulla e premi Elimina: anche la conferma è al centro, col testo che hai scritto tu. **3.** Se colleghi un secondo monitor, ripeti da una finestra su quello: la finestrella compare lì.

## 13. Impostazioni e nomi

**1.** In Generali, il tema dice macOS, Chiaro, Scuro; alla voce Miniature, Layout… è prima delle altre due. **2.** In fondo a Funzionalità ci sono Etichette… e poi Scopri le funzionalità di Nami, allineati agli altri elementi. **3.** Il testo di Rinomina è quello che hai scritto. **4.** Quelle che macOS chiama schede di una finestra ora sono pannelli, nei menu e nelle impostazioni. **5.** Su un video che macOS non apre, il pulsante dice Apri nel lettore esterno. Se trovi ancora un nome vecchio, dimmi dove.

## 14. Convertitore: i moduli

In Nami apri `~/Developer/_TestFiles/Nami/Prove-1.9.0/Foto`, seleziona tutto e premi `⌘U`. **1.** Senza un modulo selezionato, a destra c'è la spiegazione del tuo mockup. **2.** Sotto la lista ci sono quattro pulsanti `+`: Geometria, Regolazioni, Filtri e Metadati, ognuno col suo menu. **3.** Metadati ha cinque voci nel tuo ordine, comprese Profilo colore: assegnazione e Profilo colore: conversione. **4.** Sposta su, Sposta giù e Rimuovi sono in cima alla lista, con le etichette: io le terrei lì, perché agiscono su ciò che è selezionato. **5.** Rimozione margini e Risoluzione in stampa hanno i nomi nuovi.

## 15. Convertitore: Ridimensiona e Filigrana

**1.** Filigrana è il terzo selettore, a destra di Ridimensiona, con la sua casella: scegli `~/Developer/_TestFiles/Nami/Prove-1.7.0/Firma.svg`. È sempre l'ultimo passo. **2.** Attiva la Filigrana senza scegliere un file: un avviso dice che cosa manca. **3.** In Ridimensiona attiva Applica prima degli altri moduli: il selettore passa a sinistra di Moduli. **4.** Un profilo salvato nella 1.8.0 con una filigrana la mostra nel selettore nuovo. Se dopo la filigrana aveva un testo, ora il testo resta sotto di lei.

## 16. Convertitore: l'anteprima

Apri `~/Developer/_TestFiles/Nami/Prove-1.9.0/Avif`, due AVIF da 24 megapixel, e premi `⌘U`. **1.** La prima immagine compare in circa un secondo. **2.** Aggiungi Regolazioni › Esposizione e trascina il valore: l'anteprima segue quasi subito, dove prima impiegava più di mezzo secondo a ogni cambio. **3.** Aggiungi altri due o tre moduli e riprova. **4.** Con un PNG di `~/Developer/_TestFiles/Nami/Prove-1.9.0/Trasparenze` lo sfondo è la scacchiera del visualizzatore. **5.** Prova coi tuoi file più pesanti: oltre i 33 megapixel la prima immagine può ancora richiedere qualche secondo.

## 17. Convertitore: gli originali

**1.** Nella scheda Opzioni l'opzione Sovrascrivi e il suo avviso non ci sono più. **2.** Con Cartella di origine e Sostituisci, converti un JPEG di `~/Developer/_TestFiles/Nami/Prove-1.9.0/Foto` in JPEG: l'originale resta com'è e il risultato si chiama con `_1`. **3.** Sostituisci riguarda ormai solo i file già presenti nella destinazione che non sono fra gli originali.

## 18. Convertitore: menu e autore dei profili

**1.** Con la finestra Conversione file in primo piano la barra dei menu ha solo Nami, Finestra e Aiuto; torna alla griglia e gli altri menu ricompaiono. `⌘C`, `⌘V`, `⌘A` e `⌘W` funzionano lo stesso. **2.** In Impostazioni, scheda Conversione file, accanto a un tuo profilo c'è Creato da e il tuo nome. **3.** Esporta un profilo e importalo: l'autore resta. **4.** Un profilo tuo della 1.8.0, che non aveva autore, riceve il tuo nome da solo.

## Domande

### d-destinazioni · Le due destinazioni accanto agli originali

Hai scritto che la destinazione è sempre la cartella specificata. Oltre a Cartella specifica, il convertitore offre Cartella di origine e Sottocartella dentro l'originale. Nessuna delle due tocca un originale: se il nome coincide, il risultato prende un numero.

**C1**: lasciarle. Servono quando il risultato deve restare vicino alla foto da cui viene.

**C2**: toglierle, e chiedere sempre una cartella.

Parere: **C1**, perché gli originali sono già al sicuro in tutti e tre i casi.

### d-salto-video · I pulsanti che saltano nei video

Le frecce vanno indietro e avanti di 10 secondi, come hai chiesto. I due pulsanti accanto a quello che riproduce saltano invece di 15 secondi, com'era in FlowVision.

**C1**: 10 secondi anche i pulsanti.

**C2**: lasciarli a 15, così hai due salti diversi.

Parere: **C1**, perché due comandi con lo stesso compito dovrebbero fare la stessa cosa.

## Aggiornamenti recenti

| Funzione | Voce | Richiesta | Riscontro | Esito |
|---|---|---|---|---|
| Barra, percorso, trasparenza, Illustrator, informazioni, convertitore | 1.8.0-01 | Le ventuno richieste del giro 1.8.0 e tre arrivate in chat: pulsanti nel visualizzatore, campi vuoti, mappe | 32 prove approvate su 34, due accettabili | Fatto nella 1.9.0, da provare |
| Visualizzatore, impostazioni, menu, mouse | 1.7.0-01 | Dal messaggio in chat del 30 dicembre: pause dello zoom, inversioni, barra di stato, navigatore, schede riordinate | 14 prove su 14 fatte, una accettabile per i riquadri delle ⓘ | Fatto nella 1.8.0 e approvato |

## Prossimi passi

- **Adesso** lascia aggiornare Nami da sola (prova 1), poi la barra, lo schermo intero e il percorso (prove 2-4): sono le parti che cambiano di più ogni giorno.
- **Poi** trasparenze e Illustrator (prove 5 e 6), informazioni e mappe (prove 7 e 8), video (prova 9), impostazioni e finestrelle (prove 10-13).
- **Infine** il convertitore (prove 14-18).
- **Da decidere**: le due destinazioni accanto agli originali e i pulsanti che saltano nei video.
- **La prossima versione** comincia da Annota: frecce, linee, forme, testo, pillola, pannello sfocato e un'altra immagine sopra, salvati sempre in una copia.
- **I testi dell'app** si correggono, quando vuoi, nella pagina [Testi di Nami](https://claude.ai/code/artifact/d14591de-d08c-4b0e-9662-c45966907d90), che salva da sola.
- **I testi del sito** aspettano il tuo sì nella pagina [Testi del sito di Nami](https://claude.ai/code/artifact/d55835fc-5ca3-48c4-9e29-5680f09df35e): online va solo quello che approvi.
