# Feedback Nami

Versione **1.6.0**: conversione file in una finestra sola, con profili, pillole per i nomi e SVG in ingresso; impostazioni con la scheda Conversione file e un file `.nami` da esportare; anteprima degli SVG dal Finder.
[il DF](https://nami-feedback.roccobot-b90.workers.dev/feedback).
Commit prodotto su `main`: `3207b7b` (1.6.0), sopra `70f14cf` (1.5.0).

La [guida di manutenzione](Feedback-maintenance.md) spiega come prendere in carico il giro.
Giro **1.6.0**: 18 prove sulle richieste del giro 1.5.0; la 7 e la 14 riprendono le due prove che avevi dato per accettabili.

| Voce | Stato | Commento dell'utente | Azione successiva |
|---|---|---|---|
| 1.6.0-01 | Non provato | | Attendere il collaudo. |
| 1.6.0-02 | Non provato | | Attendere il collaudo. |
| 1.6.0-03 | Non provato | | Attendere il collaudo. |
| 1.6.0-04 | Non provato | | Attendere il collaudo. |
| 1.6.0-05 | Non provato | | Attendere il collaudo. |
| 1.6.0-06 | Non provato | | Attendere il collaudo. |
| 1.6.0-07 | Non provato | | Attendere il collaudo. |
| 1.6.0-08 | Non provato | | Attendere il collaudo. |
| 1.6.0-09 | Non provato | | Attendere il collaudo. |
| 1.6.0-10 | Non provato | | Attendere il collaudo. |
| 1.6.0-11 | Non provato | | Attendere il collaudo. |
| 1.6.0-12 | Non provato | | Attendere il collaudo. |
| 1.6.0-13 | Non provato | | Attendere il collaudo. |
| 1.6.0-14 | Non provato | | Attendere il collaudo. |
| 1.6.0-15 | Non provato | | Attendere il collaudo. |
| 1.6.0-16 | Non provato | | Attendere il collaudo. |
| 1.6.0-17 | Non provato | | Attendere il collaudo. |
| 1.6.0-18 | Non provato | | Attendere il collaudo. |

## 1. Aggiornamento alla 1.6.0

Apri la Nami che hai e scegli Nami › Controlla aggiornamenti…, oppure aspetta il controllo del giorno. **1.** La finestra propone la 1.6.0 con le note in italiano; scegli Installa, poi Installa e Riavvia. **2.** Nami › Informazioni su Nami dice Versione 1.6.0 (6).

## 2. La finestra Conversione file

La prima volta, copia il percorso della cartella col pulsante Copia, poi nel Finder premi `⌘⇧G`, `⌘V` e Invio: `~/Developer/_TestFiles/Nami/Prove-1.6.0`. **1.** In Nami apri la cartella Miste, seleziona tutto (`⌘A`) e premi `⌘U`: si apre la finestra Conversione file, grande quanto lo schermo su cui è Nami, con tre file (le due foto e l'SVG); una riga dice che un file è escluso (il video). **2.** A sinistra ci sono in alto i parametri (Destinazione, Nomi dei file e Formato, poi i pulsanti Azioni… e Ridimensiona…) e in basso l'anteprima; a destra c'è l'elenco, con le schede Origine e Destinazione; in fondo la barra, col menu Profilo e i suoi pulsanti, Impostazioni e Converti, più largo degli altri. **3.** Rimpicciolisci la finestra: quando i parametri non entrano nel loro spazio, scorrono con la rotella o con due dita. **4.** Chiudi la finestra, seleziona il solo SVG e scegli Converti le immagini… col clic destro: la finestra si apre con l'SVG.

## 3. Origine e Destinazione

Con i tre file della cartella Miste nell'elenco: **1.** nella scheda Origine ci sono gli originali; seleziona Japan 041.jpg: l'anteprima in basso a sinistra mostra la foto, con sotto Originale, il nome e le dimensioni. **2.** Passa a Destinazione: l'elenco ha i file che la conversione creerà, col nome e la cartella previsti, e l'anteprima mostra il Risultato del file selezionato. **3.** Cambia il Formato: in Destinazione i nomi cambiano estensione. **4.** Le colonne Nome, Cartella e Stato sono larghe quanto la voce più lunga; con Aggiungi cartella… aggiungi `~/Developer/_TestFiles/Nami/Prove-1.6.0/Foto`: entrano sei foto e le colonne si adattano di nuovo.

## 4. Ridimensiona, con la sua casella

Con qualche foto nell'elenco: **1.** fai clic su Ridimensiona…: il pannello Ridimensiona prende il posto dei parametri, e il tasto in alto a sinistra riporta ai parametri. **2.** Attiva l'interruttore Attivata, scegli come Modalità Lato lungo e scrivi 1200: nella scheda Destinazione l'anteprima dice che il risultato ha il lato lungo di 1200 px. **3.** Torna ai parametri: la casella accanto a Ridimensiona… è attiva. Disattivala: l'anteprima torna alle dimensioni dell'originale; riapri il pannello: i valori sono ancora lì. **4.** Valori predefiniti, in fondo al pannello, riporta i valori di partenza.

## 5. Azioni

**1.** Fai clic su Azioni…: il pannello delle azioni prende il posto dei parametri, col tasto in alto a sinistra per tornare. **2.** Aggiungi un'azione elenca le categorie Geometria, Colore, Regolazioni, Filtri, Sovrapposizioni e Metadati; i nomi sono senza verbo (Rotazione, Testo, Maschera, Rimozione metadati) e in Geometria non c'è più il ridimensionamento. **3.** Aggiungi Colore › Scala di grigi e Colore › Inversione: Inversione non ha impostazioni e non ha il pulsante Valori predefiniti; le azioni con impostazioni lo hanno, al posto di Ripristina i valori. **4.** I tre pulsanti Sposta su, Sposta giù e Rimuovi l'azione hanno lo stesso aspetto e lo stesso spessore. **5.** Nella scheda Destinazione l'anteprima mostra la foto con le azioni applicate; disattiva l'interruttore Attivata del pannello, o la casella accanto ad Azioni…: le azioni restano in elenco e l'anteprima torna a colori.

## 6. Testo e Filigrana

**1.** Nel pannello Azioni aggiungi Sovrapposizioni › Testo: il campo Carattere è un menu coi caratteri del Mac; scegline uno e scrivi qualcosa nel campo Testo: l'anteprima di Destinazione lo mostra con quel carattere. **2.** Aggiungi Sovrapposizioni › Filigrana: finché non scegli un file, l'anteprima dice La filigrana non ha un file. **3.** Con Scegli… prendi `~/Developer/_TestFiles/Nami/Prove-1.6.0/Firma.svg`: la firma bianca compare sulla foto, nell'angolo in basso a destra.

## 7. Lo schema del nome con le pillole

Riprende la prova 1.5.0-07. **1.** Sotto il campo Schema del nome ci sono le pillole (Nome, Contatore 001, Data di scatto, Larghezza finale e le altre): un clic su una pillola la aggiunge dove è il cursore, o in fondo. **2.** Trascina una pillola dentro il campo: entra nel punto in cui la lasci. Il trascinamento col mouse l'ho provato solo dal codice: guarda che la pillola finisca proprio dove la lasci. **3.** Fra una pillola e l'altra scrivi un trattino: il testo resta com'è. **4.** Nella scheda Destinazione i nomi previsti seguono lo schema; con Larghezza finale o Altezza finale il nome previsto ha un `?` al posto del numero, finché il file non è convertito. **5.** Imposta come Cartella di destinazione la Cartella scelta, scegli `~/Developer/_TestFiles/Nami/Prove-1.6.0/Risultati` e premi Converti: i file hanno i nomi dello schema.

## 8. I profili

**1.** Il menu Profilo ha due profili di serie, Predefinito e Web: con uno di questi selezionato, Aggiorna, Rinomina ed Elimina sono disattivati. **2.** Scegli Web: il formato diventa JPEG con qualità 80, e Ridimensiona si attiva col lato lungo a 2048 px, solo in riduzione. **3.** Cambia la qualità: accanto al menu compare modificato. Salva con nome… chiede un nome e crea un profilo tuo, che resta selezionato. **4.** Cambia un altro parametro e premi Aggiorna: il profilo prende i parametri correnti, senza chiedere conferma, e modificato sparisce. **5.** Rinomina gli dà un altro nome; Esporta › Profilo selezionato… lo salva in un file `.ncp`, Esporta › Tutti i profili… salva i tuoi profili in un file `.nconvert`. **6.** Elimina chiede conferma e lo toglie; Importa, col file `.ncp` appena salvato, lo riporta nel menu.

## 9. Le impostazioni generali della conversione

**1.** Nella barra della finestra Conversione file premi Impostazioni: si aprono le impostazioni di Nami sulla scheda Conversione file, con Metadati e colore, Opzioni e Profili. **2.** In Opzioni scegli un colore vistoso per Sfondo per i formati senza trasparenza, poi converti in JPEG Icona senza nuvole.svg della cartella Miste: le parti trasparenti del disegno hanno quel colore. **3.** Cambia profilo nella finestra di conversione: le impostazioni generali restano com'erano, perché valgono per tutti i profili. **4.** La sezione Profili della scheda ha gli stessi profili della finestra, con Di serie accanto ai due che non si toccano, e i pulsanti Importa, Esporta…, Rinomina, Elimina ed Esporta tutti….

## 10. Gli SVG convertiti

**1.** Con Icona senza nuvole.svg nell'elenco, il formato PNG e Ridimensiona disattivato, premi Converti: il PNG ha il lato lungo di 2048 px e lo sfondo trasparente (in Nami, sotto, si vede la scacchiera). **2.** Aggiungi Icona piccola.svg, che è nella cartella SVG delle prove, e converti: anche l'icona piccola diventa di 2048 px, coi bordi netti. **3.** Attiva Ridimensiona col lato lungo a 512: il risultato è di 512 px.

## 11. L'avanzamento del lotto

**1.** Metti nell'elenco le sei foto della cartella Foto, scegli il formato AVIF (libavif), che è lento, e dalla scheda Origine premi Converti (o `⌘⏎`): la vista passa da sola a Destinazione. **2.** Nella colonna Stato ogni file in conversione ha la sua barra, poi la scritta Convertito; in basso avanza la barra generale, accanto a Interrompi. **3.** Alla fine la barra in basso ha il riepilogo: convertiti, saltati, errori e secondi.

## 12. Il file delle impostazioni

**1.** In Nami › Impostazioni, scheda Avanzate, premi Esporta impostazioni… e salva il file `.nami` sulla Scrivania. **2.** Cambia due o tre opzioni in schede diverse, e nella scheda Conversione file elimina un profilo tuo. **3.** Premi Importa impostazioni… e scegli il file: Nami chiede se vuoi importare le impostazioni e avvisa che sostituiscono tutte quelle attuali; dopo Importa propone di riavviare. **4.** Dopo il riavvio le opzioni e il profilo sono quelli del file. **5.** Apri il file `.nami` con TextEdit: è un solo testo JSON, e i percorsi dentro la tua cartella Inizio cominciano con `~`. Pannelli di salvataggio, conferma e riavvio li ho provati solo dal codice: guarda che ogni passo dica quello che fa.

## 13. La finestra delle impostazioni

**1.** Apri Nami › Impostazioni (`⌘,`): la finestra è più larga di prima ed è al centro dello schermo su cui stai lavorando. **2.** Trascina un bordo: la finestra si ridimensiona, e quando l'altezza non basta il contenuto scorre. **3.** Passa da una scheda all'altra, Conversione file compresa: il contenuto di ogni scheda si raggiunge tutto, scorrendo dove serve. **4.** Se hai un secondo schermo, sposta Nami lì e riapri le impostazioni: sono al centro di quello schermo.

## 14. Rinomina col solo titolo

Riprende la prova 1.4.0-14. Nella cartella `~/Developer/_TestFiles/Nami/Prove-1.6.0/Rinomina` seleziona Japan 001.jpg e rinominala. **1.** La finestra ha in alto il solo titolo Rinomina, centrato e un po' più grande del resto, senza l'icona grande. **2.** Sotto ci sono il campo del nome, l'estensione col lucchetto, Annulla e OK.

## 15. I due punti nei nomi

Nella cartella `~/Developer/_TestFiles/Nami/Prove-1.6.0/Rinomina` c'è un file che il Finder mostra come Kyoto 10/30.jpg (sul disco il nome ha i due punti). **1.** Nella griglia di Nami il nome è Kyoto 10/30.jpg, come nel Finder. **2.** Aprilo in grande: il titolo della finestra e la barra in basso lo scrivono allo stesso modo. **3.** Nella finestra di rinomina il nome ha la barra; cambialo in Kyoto 11/45 e conferma: nel Finder il file è Kyoto 11/45.jpg.

## 16. Scacchiera e tavola da disegno

**1.** Apri in grande `~/Developer/_TestFiles/Nami/Prove-1.6.0/SVG/07 Icona senza nuvole.svg` e rimpicciolisci finché attorno al disegno resta spazio: la scacchiera è piena dentro la tavola da disegno e appena accennata fuori, fino ai bordi della finestra; la tavola ha un contorno tratteggiato con gli angoli appena arrotondati. **2.** Apri in grande i tre PNG Disegno bianco, grigio e nero su trasparenza, nella stessa cartella: la scacchiera è quella delle miniature, chiara di norma e scura sotto il disegno chiaro, e ogni disegno si legge. **3.** Ripeti i due punti col tema opposto (`⌃⌘T`).

## 17. Icone delle viste e trackpad

**1.** Nella barra degli strumenti il selettore della vista ha tre icone nuove, per la vista giustificata, per quella a cascata e per la griglia: si distinguono a colpo d'occhio, nei due temi. **2.** In Nami › Impostazioni, scheda Azioni, alla riga Trackpad c'è la casella Scorri con due dita per cambiare immagine: sul tuo Mac, dove le tre dita arrivano a Nami, è com'era. La nota sotto dice che dove macOS trattiene le tre dita l'opzione è attiva finché non la disattivi.

## 18. L'anteprima degli SVG dal Finder

**1.** Nel Finder seleziona `~/Developer/_TestFiles/Nami/Prove-1.6.0/SVG/07 Icona senza nuvole.svg` e scegli Anteprima in Nami col clic destro (è fra i Servizi), oppure premi `⌘⇧V`: si apre un pannello al centro dello schermo, col disegno sulla scacchiera, nelle proporzioni della tavola. **2.** Con Icona piccola.svg, che misura 24 px, il pannello ha comunque il lato maggiore di almeno 640 px. **3.** Seleziona i tre SVG della cartella e ripeti: le frecce passano dall'uno all'altro. **4.** Esc o la barra spaziatrice chiudono il pannello; Invio apre il file in una finestra di Nami. **5.** Chiudi Nami (`⌘Q`) e ripeti il passo 1: compare solo il pannello, senza la finestra di Nami. Chiuso il pannello, Nami si chiude, se in Impostazioni, scheda Generale, è attiva Esci da Nami quando chiudi l'ultima finestra (lo è di serie). La voce nel menu del Finder, il tasto e l'avvio a Nami chiusa li ho provati solo dal codice: guarda che la voce ci sia e che Esc chiuda il pannello senza un clic prima. Se la voce manca, attivala in Impostazioni di Sistema, Tastiera, Abbreviazioni da tastiera, Servizi, sotto File e cartelle.

## Domande

### d-ffmpeg · La libreria che legge i video

Nami usa FFmpeg solo per le miniature e le informazioni dei 16 formati video che macOS non apre (MKV, WebM, AVI e gli altri), mai per riprodurre. La versione dentro Nami è la 6.0 del 2023, che non riceve più correzioni: l'archivio pubblico NVD le associa 229 vulnerabilità, tre delle quali gravi e su formati che Nami legge. Pesa 25,1 MB sui 62,9 dell'app. Dalla scelta dipende anche l'anteprima dei video nel Finder, che avevi approvato e che ho rinviato perché userebbe la stessa libreria.

**C1**: FFmpeg ufficiale, compilato dal sorgente con la sola parte che serve a Nami e lanciato come programma a parte. Aggiornarlo vuol dire cambiare un numero; un file difettoso non chiude Nami. Il peso atteso è minore, ma non l'ho ancora misurato.

**C2**: FFmpegKitNext, il seguito della libreria di oggi (ARTHENICA, Regno Unito), compilato sul tuo Mac. Nel codice di Nami non cambia quasi niente, ma dipende da un solo autore, oggi in ritardo di due versioni su FFmpeg.

**C3**: togliere FFmpeg. Nami pesa 25 MB in meno; quei 16 formati restano senza miniatura e senza informazioni, e si aprono come oggi nell'app predefinita del Mac.

Parere: **C1**, dopo una prova di compilazione e di peso su video veri, perché dipende solo dalla fonte ufficiale e riduce il codice esposto.

### d-voce-converti · Il nome della voce di menu

La finestra si chiama Conversione file, come hai scelto. La voce che la apre, nel menu e col clic destro, è ancora Converti le immagini….

**C1**: lasciarla. Dice che cosa converte: su un video la voce non c'è.

**C2**: Converti i file…, come il titolo della finestra.

Parere: **C1**, perché la voce compare solo dove c'è un'immagine da convertire.

## Aggiornamenti recenti

| Funzione | Voce | Richiesta | Riscontro | Esito |
|---|---|---|---|---|
| Conversione, impostazioni, SVG, trackpad | 1.5.0-01 | Finestra unica con profili e pillole, impostazioni esportabili, e le altre note del campo libero | 30 prove approvate su 32, due accettabili; cinque domande decise | Fatto nella 1.6.0, prove 2-18; l'anteprima dei video nel Finder aspetta la domanda d-ffmpeg |
| Finestre, lingua, informazioni, icona, SVG | 1.3.0-01 | | Tredici prove approvate (tre con una richiesta), tre accettabili, due no | Riviste nella 1.4.0 e approvate nel giro 1.5.0 |

## Prossimi passi

- **Adesso** lascia aggiornare Nami da sola (prova 1), poi apri la finestra Conversione file (prove 2-7): è il cuore della 1.6.0.
- **Poi** profili e impostazioni (prove 8, 9, 12 e 13), e l'anteprima degli SVG dal Finder (prova 18).
- **Da decidere**: la domanda d-ffmpeg, da cui dipende anche l'anteprima dei video nel Finder.
- **I testi dell'app**, ora divisi in sezioni e coi testi della conversione, non sono in questo documento: si correggono, quando vuoi, nella pagina [Testi di Nami](https://claude.ai/code/artifact/d14591de-d08c-4b0e-9662-c45966907d90), che salva da sola.
- **I testi del sito** aspettano il tuo sì nella pagina [Testi del sito di Nami](https://claude.ai/code/artifact/d55835fc-5ca3-48c4-9e29-5680f09df35e): online va solo quello che approvi.
- **Da fare solo col tuo via**: Tavolozza, la modifica delle immagini.
- **Dopo la 1.6.0**: gli altri rilievi della verifica del codice (Molo) e il glossario dei termini (Glossario).
