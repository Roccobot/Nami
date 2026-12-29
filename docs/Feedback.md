# Feedback Nami

Versione **1.7.0**: la finestra di conversione secondo il tuo mockup, con l'anteprima del risultato fino al 400% e le misure relative; sfondi a tinta uniforme e scacchiera su tutta l'area; il nome delle tavole da disegno; i video che macOS non apre, anche nell'anteprima del Finder.
[il DF](https://nami-feedback.roccobot-b90.workers.dev/feedback).
Commit prodotto su `main`: `b534786` (1.7.0), sopra `3207b7b` (1.6.0).

La [guida di manutenzione](Feedback-maintenance.md) spiega come prendere in carico il giro.
Giro **1.7.0**: 21 prove sulle richieste del giro 1.6.0; la 19 riprende la prova che avevi dato per accettabile.

| Voce | Stato | Commento dell'utente | Azione successiva |
|---|---|---|---|
| 1.7.0-01 | Non provato | | Attendere il collaudo. |
| 1.7.0-02 | Non provato | | Attendere il collaudo. |
| 1.7.0-03 | Non provato | | Attendere il collaudo. |
| 1.7.0-04 | Non provato | | Attendere il collaudo. |
| 1.7.0-05 | Non provato | | Attendere il collaudo. |
| 1.7.0-06 | Non provato | | Attendere il collaudo. |
| 1.7.0-07 | Non provato | | Attendere il collaudo. |
| 1.7.0-08 | Non provato | | Attendere il collaudo. |
| 1.7.0-09 | Non provato | | Attendere il collaudo. |
| 1.7.0-10 | Non provato | | Attendere il collaudo. |
| 1.7.0-11 | Non provato | | Attendere il collaudo. |
| 1.7.0-12 | Non provato | | Attendere il collaudo. |
| 1.7.0-13 | Non provato | | Attendere il collaudo. |
| 1.7.0-14 | Non provato | | Attendere il collaudo. |
| 1.7.0-15 | Non provato | | Attendere il collaudo. |
| 1.7.0-16 | Non provato | | Attendere il collaudo. |
| 1.7.0-17 | Non provato | | Attendere il collaudo. |
| 1.7.0-18 | Non provato | | Attendere il collaudo. |
| 1.7.0-19 | Non provato | | Attendere il collaudo. |
| 1.7.0-20 | Non provato | | Attendere il collaudo. |
| 1.7.0-21 | Non provato | | Attendere il collaudo. |

## 1. Aggiornamento alla 1.7.0

Apri la Nami che hai e scegli Nami › Controlla aggiornamenti…, oppure aspetta il controllo del giorno. **1.** La finestra propone la 1.7.0 con le note in italiano; scegli Installa, poi Installa e Riavvia. **2.** Nami › Informazioni su Nami dice Versione 1.7.0 (7).

## 2. La finestra nuova di Conversione file

La prima volta, copia il percorso della cartella col pulsante Copia, poi nel Finder premi `⌘⇧G`, `⌘V` e Invio: `~/Developer/_TestFiles/Nami/Prove-1.7.0`. **1.** In Nami apri la cartella Miste, seleziona tutto (`⌘A`) e premi `⌘U`: la finestra si apre sulla scheda Opzioni, coi tuoi tre blocchi in grande (Destinazione, Nomi dei file, Formato di destinazione). **2.** La parte sinistra occupa il 40% della larghezza: in alto Azioni e Ridimensiona, una delle due sempre aperta, sotto l'anteprima. La riga verticale non c'è più, e le liste a destra sono dentro un rettangolo arrotondato. **3.** Il pulsante a sinistra di Azioni nasconde l'anteprima, e i parametri arrivano fino in basso; premuto di nuovo la mostra. **4.** Passa col mouse su pulsanti, tendine, schede e righe: si schiariscono appena, come nella finestra principale.

## 3. Azioni e Ridimensiona, schede con la casella

**1.** Fai clic su Azioni e su Ridimensiona: cambiano il pannello sotto, senza coprire l'anteprima. **2.** La casella accanto al nome attiva o disattiva quella parte senza aprirla, e il suo fondo è quasi dello stesso colore di quello del nome. **3.** In Ridimensiona cambia un valore con la casella disattivata: si attiva da sola. Dimmi se ti torna, o se preferisci attivarla sempre a mano.

## 4. Aggiungi, Rimuovi e il clic destro

Nella scheda Origine: **1.** in alto a sinistra, allineati alla lista, ci sono Aggiungi… e Rimuovi; a destra Rimuovi tutto. **2.** Aggiungi… apre una finestra sola, con in cima Seleziona dei file o una cartella.: scegli la cartella Foto e poi, di nuovo, due file della cartella Miste. **3.** Fai clic destro su un file: ci sono Converti solo questo file e Mostra nel Finder; il primo converte quel file e lascia gli altri in attesa. **4.** Nella scheda Destinazione, Mostra nel Finder apre la cartella del risultato, non quella dell'originale.

## 5. Tutto o Selezione

**1.** In basso a destra, prima di Converti, scegli fra Tutto e Selezione; durante il lavoro al loro posto c'è la barra di avanzamento, e nient'altro si sposta. **2.** Con Selezione, scegli due file della lista (`⌘` o `⇧` col clic) e premi Converti: sono convertiti solo quei due. **3.** Aggiungi un altro file: gli altri restano nell'elenco coi loro esiti. **4.** Nella scheda Opzioni è attiva Mostra la finestra di destinazione a conversione terminata: alla fine il Finder apre la cartella dei risultati.

## 6. L'anteprima mostra il risultato

Con le foto nell'elenco: **1.** in Opzioni e in Destinazione l'anteprima è sempre il risultato. **2.** In Origine fai clic su una foto: l'anteprima mostra l'originale; appena cambi un parametro o aggiungi un'azione torna al risultato. **3.** Fai clic nel vuoto della lista: senza una selezione l'anteprima è vuota, senza scritte. **4.** Aggiungi Filtri › Rumore e ingrandisci col trackpad, con la rotella del mouse o coi comandi sotto l'immagine: si arriva al 400% e la grana si vede pixel per pixel. L'anteprima non mostra la compressione del formato.

## 7. Trascinare i numeri

In qualunque parametro numerico, nelle Azioni, in Ridimensiona e in Opzioni: **1.** tieni premuto sul nome dell'opzione e trascina a destra o a sinistra, il valore cambia; con `⇧` i passi sono dieci volte più grandi, con `⌥` dieci volte più piccoli. **2.** Lo stesso trascinando il numero, che chiedevi di confermare: un clic senza trascinare lo modifica come testo. **3.** Dimmi se il trascinamento sul numero ti serve davvero o se ti dà fastidio quando vuoi selezionarne le cifre.

## 8. L'elenco delle azioni

**1.** Aggiungi un'azione ha quattro categorie: Geometria, Regolazioni, Filtri e Metadati, ognuna in ordine alfabetico. **2.** Le quaranta azioni che hai elencato non ci sono più. Un profilo salvato prima che le contiene continua a funzionare e le mostra. **3.** I nomi nuovi sono Elimina margini, Specchiatura e Dimensioni quadro; nella Cornice, Estensione quadro. **4.** Aggiungi Testo e Filigrana, poi una regolazione: la regolazione entra prima di loro, che restano in fondo. Trascinandole le sposti dove vuoi.

## 9. Più azioni insieme

Con quattro o cinque azioni nell'elenco: **1.** `⌘` e clic aggiunge o toglie un'azione dalla selezione, `⇧` e clic prende un intervallo. **2.** Il pulsante col segno meno, o il tasto Backspace, elimina tutte quelle selezionate. **3.** Trascinandone una si spostano insieme.

## 10. Cornice e Testo

Con una foto della cartella Foto: **1.** aggiungi Geometria › Cornice: lo spessore è una percentuale del lato lungo, uguale su tutti i lati, e la linea fra foto e bordo è sfumata di 0,5 px; al 400% si vede. **2.** Aggiungi Filtri › Testo e mettilo in basso al centro: nasce nero, perché si legga sulla cornice bianca, ed è centrato in altezza su di essa. **3.** Porta lo spessore della cornice dal 4 all'8%: il testo resta al centro. **4.** Converti la stessa foto a due dimensioni diverse: cornice e testo hanno le stesse proporzioni.

## 11. Filigrana

**1.** Aggiungi Filtri › Filigrana e scegli `~/Developer/_TestFiles/Nami/Prove-1.7.0/Firma.svg`. **2.** La posizione si sceglie sul riquadro coi nove punti. **3.** La distanza dai bordi è un numero solo, in percentuale, uguale sui due lati. **4.** I due scostamenti spostano la firma da lì, e a zero non fanno niente.

## 12. Nomi, file esistenti e cartella

Nella scheda Opzioni: **1.** File esistenti ha Nome + numero, Chiedi, Salta e Sostituisci. **2.** Con Sostituisci compare Sovrascrivi; attivandolo, accanto c'è ⚠️, col testo che hai scritto quando ci passi sopra. Lo stesso segno è accanto a Converti. **3.** Cartella ha Sottocartella dentro l'originale, Cartella di origine e Cartella specifica. **4.** Con Sostituisci e senza Sovrascrivi, converti un JPEG in JPEG nella sua cartella: l'originale resta com'è e il risultato prende un numero.

## 13. I profili

**1.** Profilo è scritto fuori, a sinistra della tendina, che ha sempre la stessa larghezza: passa da Predefinito a Web e i pulsanti accanto non si spostano. **2.** Un nome può avere al massimo 40 caratteri: oltre, il campo non ne accetta altri. È la misura che ti consiglio, perché il nome più lungo entra intero nella tendina. **3.** Salva un profilo tuo: nelle impostazioni, scheda Conversione file, accanto ai due di Nami c'è Predefinito di Nami, accanto al tuo c'è di e il tuo nome.

## 14. Il tuo nome e il file delle impostazioni

**1.** In Nami › Impostazioni, scheda Generale, l'ultima voce è Il tuo nome, con la spiegazione sotto: scrivi il tuo. **2.** Nella scheda Avanzate premi Esporta impostazioni…: il nome proposto è il tuo nome, un trattino basso e la data, per esempio Rocco_20261229.nami. **3.** Svuota il campo: i profili salvati da te non hanno più la dicitura, e il nome proposto comincia con Nami.

## 15. Le impostazioni della conversione

**1.** Dalla finestra Conversione file premi `⌘,`: si aprono le impostazioni sulla scheda Conversione file. **2.** Le voci ora dicono Conserva i dati EXIF, IPTC e XMP: attive significa che i dati restano nel file. **3.** Profilo colore ha anche Adobe RGB, Display P3, grigio, nessun profilo e un profilo da file, che prima erano un'azione. **4.** Correzione orientamento (da EXIF) e Rimuovi la posizione GPS sono solo qui, e non più fra le azioni.

## 16. ⌘⏎ apre e chiude

Nelle impostazioni, scheda Azioni, l'opzione del tasto Invio può essere Apri / Chiudi o Rinomina. **1.** Con una e con l'altra, `⌘⏎` nella griglia apre l'immagine in grande, e in grande la chiude. **2.** Nella finestra Conversione file `⌘⏎` è sempre Converti.

## 17. Lo sfondo delle immagini

In Nami › Impostazioni, scheda Vista: **1.** le voci dello sfondo sono Vetro satinato, Colore uniforme e Vetro nelle finestre, colore uniforme a schermo intero. **2.** Con Colore uniforme si attivano dieci pillole, dal grigio al 50% al nero puro; con Vetro satinato sono disattivate. **3.** Il colore cambia subito nell'immagine aperta. Immagini e video hanno ognuno la sua fila: dimmi se ne basta una.

## 18. La scacchiera sotto le immagini trasparenti

Apri in grande le tre immagini della cartella Trasparenze di `~/Developer/_TestFiles/Nami/Prove-1.7.0`. **1.** La scacchiera riempie tutta l'area visibile, anche oltre i bordi dell'immagine. **2.** Sul Vetro satinato ha la stessa opacità che ha sotto gli SVG; sul Colore uniforme è all'85%. **3.** Prova il grigio più chiaro e il nero puro, nei due temi, e dimmi se una delle due opacità va cambiata. **4.** Una foto senza trasparenza non ha la scacchiera.

## 19. Il nome della tavola da disegno

Riprende la prova 1.6.0-16. Apri in grande i quattro SVG della cartella Tavole e rimpicciolisci finché attorno resta spazio. **1.** Il contorno tratteggiato non c'è più (il codice è rimasto, disattivato). **2.** Biglietto.svg ha il nome sopra l'angolo in alto a sinistra, fuori dalla tavola. **3.** In Locandina nome lungo.svg il nome è accorciato alla larghezza della tavola. **4.** Nome generico.svg (Artboard 1) e Senza nome.svg non hanno nessuna scritta. Prova anche con qualche SVG tuo, di Illustrator, Figma o Inkscape: il nome è dove l'ha messo il programma, e lì posso sbagliarmi.

## 20. I video nel Finder

Dopo l'aggiornamento apri Nami almeno una volta, poi nel Finder apri `~/Developer/_TestFiles/Nami/Prove-1.7.0/Video`. **1.** Seleziona Kyoto.mkv e premi la barra spaziatrice: il video si riproduce. Con le frecce passa a Kyoto.webm e a Kyoto lungo.webm. **2.** Kyoto lungo.webm dura cinque minuti: l'anteprima ne mostra solo l'inizio, e il titolo dice quanto. **3.** I tre file hanno la loro miniatura al posto dell'icona generica. Se compare dopo, anche un'ora, è macOS che ricorda di non averla avuta prima; dimmi se dopo un'ora manca ancora. **4.** Prova con un MKV, un WebM, un FLV o un WMV tuo, meglio se lungo e pesante, e dimmi quanto aspetti. L'anteprima si prepara in tre secondi al massimo.

## 21. I video dentro Nami

Riguarda i video che macOS non apre, che ora legge la versione ufficiale di FFmpeg. **1.** In Nami apri la cartella Video: i tre file hanno la miniatura. **2.** Seleziona Kyoto.webm e apri le informazioni del file: formato, dimensioni, durata e fotogrammi al secondo ci sono. **3.** Se hai una cartella con molti MKV o WebM, aprila: le miniature dovrebbero comparire in circa metà del tempo di prima. **4.** In Nami › Impostazioni, scheda Info, fra le librerie ci sono FFmpeg e dav1d al posto di FFmpegKit.

## Domande

### d-annota · I moduli di modifica di AIV in Nami

Ho riletto l'editor di AIV per Android. Il criterio che ti propongo: quello che dà lo stesso senso a cento foto è un'azione del convertitore; quello che dipende dal punto di una foto è una funzione a parte. Quindi: Luce, Colore, le otto fasce HSL, Vignettatura, Grana e Foschia come azioni, da regolare con l'anteprima; Grafica come funzione a parte, Annota, che si apre dal visualizzatore e salva sempre una copia in PNG o WebP; Ritaglio, Raddrizza, Prospettiva e Angoli nella stessa finestra di Annota, come seconda tappa. Resterebbero fuori, per ora, Maschere, Cielo e Rimuovi, che vogliono un modello AI da scaricare, e Fluidifica. In Nami c'è già, disattivato, un piccolo editor di annotazioni ereditato da FlowVision: è incompleto, ma dice dove inserire Annota. Da dove comincio?

**C1**: da Annota. Frecce, linee, forme, testo, pillola, pannello sfocato e un'altra immagine sopra, con la tavolozza e gli agganci di AIV.

**C2**: dalle azioni nuove del convertitore. Costano meno e si usano subito, ma non aggiungono la grafica.

**C3**: da un editor completo in una finestra sola, con ritaglio, luce, colore e grafica insieme. È il lavoro più lungo, e per diverse versioni sarebbe incompleto.

Parere: **C1**, perché è la parte che oggi in Nami manca del tutto, e la finestra che crea serve poi anche al ritaglio.

### d-sovrascrivi · Il nome di Sovrascrivi

Le due opzioni fanno cose diverse. Sostituisci riguarda i file con lo stesso nome che trova nella destinazione. Sovrascrivi riguarda i tuoi originali: permette al risultato di prendere il loro posto; se è disattivata, un originale non si tocca mai, nemmeno con Sostituisci. Adesso i due nomi sono quelli che hai scelto, ma uno accanto all'altro si somigliano ancora.

**C1**: Sovrascrivi gli originali. Dice da solo che cosa si perde.

**C2**: lasciare Sovrascrivi, col segno ⚠️ e il testo che compare al passaggio del mouse.

Parere: **C1**, perché è l'unica opzione che può far perdere una foto.

### d-psd · Le tavole da disegno nei PSD

Fra i formati bitmap che Nami apre, le tavole da disegno esistono solo nei PSD di Photoshop. Oggi Nami li mostra come un'immagine unica, con la scacchiera su tutta l'area se hanno parti trasparenti: le tavole non le distingue, perché macOS non le riporta. Per trattarle come negli SVG (scacchiera piena dentro ogni tavola, appena accennata fuori, il nome sopra) devo leggerle dal file.

**C1**: farlo nella prossima versione. Mi serve un tuo PSD vero con due o tre tavole, da allegare qui: senza, proverei solo su file costruiti da me.

**C2**: lasciare i PSD come sono.

Parere: **C1**, se usi le tavole di Photoshop; se le usi solo in Illustrator, C2.

## Aggiornamenti recenti

| Funzione | Voce | Richiesta | Riscontro | Esito |
|---|---|---|---|---|
| Convertitore, sfondi, tavole, video | 1.6.0-01 | Il redesign del mockup e le altre ventisei note del campo libero | 17 prove approvate su 18, una accettabile; la libreria dei video decisa | Fatto nella 1.7.0; i moduli di AIV aspettano la domanda d-annota |
| Conversione, impostazioni, SVG, trackpad | 1.5.0-01 | Finestra unica con profili e pillole, impostazioni esportabili | 30 prove approvate su 32, due accettabili | Fatto nella 1.6.0 e approvato |

## Prossimi passi

- **Adesso** lascia aggiornare Nami da sola (prova 1), poi apri la finestra Conversione file (prove 2-7): è la parte più cambiata.
- **Poi** le azioni (prove 8-11), gli sfondi, la scacchiera e il nome delle tavole (prove 17-19), e i video (prove 20 e 21).
- **Da decidere**: da dove cominciare coi moduli di AIV, il nome di Sovrascrivi, le tavole dei PSD.
- **I testi dell'app** non sono in questo documento: si correggono, quando vuoi, nella pagina [Testi di Nami](https://claude.ai/code/artifact/d14591de-d08c-4b0e-9662-c45966907d90), che salva da sola.
- **I testi del sito** aspettano il tuo sì nella pagina [Testi del sito di Nami](https://claude.ai/code/artifact/d55835fc-5ca3-48c4-9e29-5680f09df35e): online va solo quello che approvi.
