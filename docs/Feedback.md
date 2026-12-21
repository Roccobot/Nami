# Feedback Nami

Versione **1.1.1**: icona piena, solo Apple Silicon, solo inglese e italiano, librerie aggiornate e link a Roccobot.
[il DF](https://nami-feedback.roccobot-b90.workers.dev/feedback).
Commit prodotto su `main`: `40db952` (1.1.1).

La [guida di manutenzione](Feedback-maintenance.md) spiega come prendere in carico il giro.
Giro **1.1.1**: sei prove nella versione scaricata da GitHub, sostituita a quella che hai già.

| Voce | Stato | Commento dell'utente | Azione successiva |
|---|---|---|---|
| 1.1.1-01 | Non provato | | Attendere il collaudo. |
| 1.1.1-02 | Non provato | | Attendere il collaudo. |
| 1.1.1-03 | Non provato | | Attendere il collaudo. |
| 1.1.1-04 | Non provato | | Attendere il collaudo. |
| 1.1.1-05 | Non provato | | Attendere il collaudo. |
| 1.1.1-06 | Non provato | | Attendere il collaudo. |

## 1. Icona piena nel Dock e nel Finder

Apri Nami 1.1.1. Nel Dock l'icona è il riquadro blu con l'onda e la stella: il blu arriva fino ai bordi arrotondati, e onda, mare e stella hanno l'effetto vetro. Nel Finder, nella cartella in cui hai messo l'app, l'icona è la stessa, nella vista a icone e in quella a elenco.

## 2. Sito ufficiale e guida dei tag

Scegli Aiuto › Sito ufficiale: il browser apre la pagina di Nami, roccobot.github.io/Nami. Poi apri Nami › Impostazioni, scheda Tag, e clicca su Scopri di più…: il browser apre la guida di Apple sui tag di file e cartelle, non più il sito di FlowVision.

## 3. Video con FFmpeg su Apple Silicon

La libreria FFmpeg interna ora contiene solo la parte per Apple Silicon. Apri in Nami la cartella `~/Developer/_TestFiles/Nami/Prove-1.1.1`: la prima volta, copia il percorso col pulsante Copia, poi nel Finder premi `⌘⇧G`, `⌘V` e Invio, e trascina la cartella su Nami. Con Nami › Impostazioni › Avanzate su Usa FFmpeg per creare miniature per più formati video, **1.** Kyoto.mkv e Kyoto.webm mostrano una miniatura con la foto del tempio, non un'icona generica; **2.** Kyoto.mp4 si riproduce con un doppio clic e mostra tre foto in sei secondi.

## 4. Immagini WebP

Nella stessa cartella apri Buddha.webp: la foto è nitida, coi colori giusti, e lo zoom funziona come su un JPEG. Poi apri Kyoto-animata.webp: le tre foto si alternano ogni secondo, all'infinito.

## 5. Menu della lingua

Apri Nami › Impostazioni, scheda Generale. Il menu Lingua contiene tre voci soltanto: Auto, English (English) e Italian (Italiano). Scegli English (English), chiudi Nami e riaprilo: menu e impostazioni sono in inglese. Torna su Auto, chiudi e riapri: Nami segue di nuovo la lingua del Mac.

## 6. Solo inglese e italiano

Apri Impostazioni di Sistema › Generale › Lingua e Regione › Applicazioni, aggiungi Nami e guarda le lingue che propone: solo inglese e italiano. Annulla senza salvare. Con il Mac in italiano, scorri i menu di Nami e le schede delle impostazioni: nessun testo compare in cinese o in un'altra lingua.

## Domande

### d-maiuscole · Iniziali maiuscole nei testi italiani

Alcuni testi italiani ereditati da FlowVision hanno le iniziali maiuscole all'inglese, per esempio Abilita Scorrimento Automatico e Modalità Portatile. La regola di casa vuole la maiuscola solo all'inizio.

**C1**: rivederli tutti in un giro, con le proposte a fianco degli originali nelle Etichette testuali.

**C2**: correggere solo le maiuscole, senza toccare il resto del testo.

**C3**: lasciarli come sono, per restare vicini a FlowVision nei merge.

Parere: **C1**, perché molte traduzioni sono anche letterali (es. 'verrà usato il numero successivo', 'modelli di linguaggio di grandi dimensioni'); i conflitti coi merge da FlowVision restano nei cataloghi, che sono già diversi.

### d-differenze · Che cosa cambia rispetto a FlowVision

Quali funzioni vuoi aggiungere, togliere o cambiare rispetto a FlowVision? Scrivi nel commento le prime che ti vengono in mente, anche solo come elenco: diventano le prove dei giri successivi.

## Aggiornamenti recenti

| Funzione | Voce | Richiesta | Riscontro | Esito |
|---|---|---|---|---|

## Prossimi passi

- **Adesso** installa la 1.1.1 da GitHub al posto della copia che hai, e prova soprattutto i video: è la parte che la riduzione ad Apple Silicon può aver toccato.
- **Poi** rispondi alle due domande: dalle risposte nasce il giro successivo.
- **In attesa**: la descrizione del permesso di controllo delle altre app è vuota (avviso nella build), da scrivere nel prossimo giro.
