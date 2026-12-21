# Salvataggio cloud del documento di feedback

La soluzione scelta usa **Supabase Free** per database e allegati e **Cloudflare Workers
Free** per pagina e accesso GitHub. R2 non va attivato. Cloudflare è un servizio statunitense,
già usato per il Worker delle regole; questo servizio è separato e non modifica `rules-proxy`.
Il codice vive su GitHub, che non conserva le risposte private.

Il servizio usa il database PostgreSQL e il bucket privato Supabase: nessun binding R2.
Prima di distribuire, il workflow verifica SQL, privilegi, due sessioni del browser,
credenziali dell'app GitHub e salvataggio/conflitti/allegati sul progetto Supabase reale.
Distribuisce quindi la versione candidata su un Worker Cloudflare temporaneo. Chromium
apre la pagina pubblicata, salva una risposta di prova e la rilegge in una seconda sessione.
La prova usa il proprietario 0, una chiave di sessione separata e credenziali GitHub finte,
quindi nessuno può accedere al Worker di prova. Il Worker di prova è rimosso anche se il
controllo non riesce; se la rimozione non è confermata, la corsa si ferma, e la corsa
successiva rimuove per prima cosa ogni Worker di prova rimasto, o si ferma prima di
pubblicarne un altro. Finché questo passaggio non riesce, il documento pubblico resta alla
versione precedente.
La pagina GitHub conserva la bozza locale finché il proprietario non la trasferisce nel
cloud e ne conferma il recupero su un secondo dispositivo.

Supabase richiede un dominio personalizzato a pagamento per servire HTML dalle funzioni:
vedi [limiti delle funzioni](https://supabase.com/docs/guides/functions/limits) e
[domini personalizzati](https://supabase.com/docs/guides/platform/custom-domains).
Il Worker gratuito permette pagina e API sulla stessa origine, con cookie riservati al
server e senza problemi di cookie tra siti su Safari. Supabase rimane l'archivio dei dati.

L'accesso GitHub ammette soltanto l'ID pubblico `10722164` (Roccobot). Non chiede accesso ai
repository: serve solo a riconoscere il proprietario. Il cookie di sessione è Secure,
HttpOnly, SameSite=Lax, scade dopo sette giorni. Token e secret rimangono sul server;
nessuna credenziale di GitHub o Cloudflare entra nei file pubblicati o nella memoria
persistente del browser. Le scritture richiedono l'origine corretta e una versione ETag.

I nomi del servizio vivono in un posto solo, [feedback-name.mjs](feedback-name.mjs): il Worker `nami-feedback`, il bucket con lo stesso
nome, le tabelle e le funzioni `nami_feedback_*`, il progetto che una bozza deve dichiarare (`Nami`)
e la pagina servita a `/feedback`. È la forma del DF di Aomidori, che con lo stesso codice serve
il documento del Mac e quello di Android: un confronto fra i repo dei DF mostra così le sole
differenze di progetto. `worker-test.mjs` controlla che siano i nomi di `wrangler.toml` e di
`supabase-setup.sql`, che restano scritti per esteso.

Il documento sul Worker usa il cloud come unica memoria persistente.
Il JSON di esportazione conserva il formato originale con allegati completi. Non trasferire
mai feedback personali o allegati nei commit del repository pubblico.

## Preparazione

Il servizio si pubblica su
[Documento di feedback di Nami](https://nami-feedback.roccobot-b90.workers.dev/feedback).
È fatto sul modello di quello di Difform, e usa
**lo stesso progetto Supabase** degli altri documenti di feedback (AIV, Aomidori, Difform), con tabelle, funzioni e bucket che
cominciano con `nami_` e `nami-`: i dati dei documenti restano separati per nome, e lo
script di Nami non tocca niente degli altri. Il workflow verifica l'archivio remoto e l'accesso
anonimo negato prima di confermare la pubblicazione. I valori segreti vanno inseriti nei
campi riservati, mai in chat o nel repository.

1. Nel progetto Supabase di AIV, in Storage, crea il bucket privato `nami-feedback`.
2. Apri [supabase-setup.sql](supabase-setup.sql), copia tutto il contenuto e incollalo in
   SQL Editor, New query. Premi Run e verifica che l'esecuzione sia riuscita.
   Lo script crea la bozza corrente, la storia delle revisioni e il salvataggio atomico;
   configura anche il bucket privato. Si può rieseguire senza cancellare le risposte.
   Solo il ruolo server `service_role` ha accesso: nessuna chiave va nella pagina pubblica.
3. Registra su GitHub una OAuth App chiamata `Nami Feedback`, senza permessi sui
   repository, sullo stesso account di `AIV Feedback`: homepage
   `https://nami-feedback.roccobot-b90.workers.dev/feedback` e indirizzo di ritorno
   `https://nami-feedback.roccobot-b90.workers.dev/auth/callback`. Un'app OAuth ammette
   un solo indirizzo di ritorno, per questo serve un'app sua e non quella di un altro documento.
4. Il token Cloudflare degli altri documenti vale anche qui (Workers Scripts: Edit e Account Settings: Read
   sullo stesso account); se preferisci, creane uno nuovo con gli stessi permessi.
5. In [Actions di Nami](https://github.com/Roccobot/Nami/settings/secrets/actions)
   configura:

   | Tipo | Nome | Contenuto |
   |---|---|---|
   | Secret | `CLOUDFLARE_API_TOKEN` | Token Cloudflare limitato all'account |
   | Secret | `FEEDBACK_GITHUB_CLIENT_SECRET` | Client secret dell'app `Nami Feedback` |
   | Secret | `FEEDBACK_SUPABASE_SECRET_KEY` | Secret key Supabase del progetto di AIV, con prefisso sb_secret_ |
   | Variable | `CLOUDFLARE_ACCOUNT_ID` | ID pubblico dell'account Cloudflare |
   | Variable | `FEEDBACK_GITHUB_CLIENT_ID` | Client ID pubblico dell'app `Nami Feedback` |

   La chiave Supabase rimane sul Worker. Il solo URL pubblico del progetto vive in
   `wrangler.toml`; non occorre una chiave pubblicabile nel browser.
6. Esegui [Feedback cloud](https://github.com/Roccobot/Nami/actions/workflows/feedback-cloud.yml).
   I controlli sul progetto reale usano il proprietario sintetico 0, separato dall'ID
   GitHub 10722164: non leggono né alterano il feedback del proprietario. Conservano poche
   revisioni sintetiche, eliminando il file di prova appena verificato. Il workflow genera
   la chiave di sessione al primo deploy e la conserva nei successivi. Il riepilogo mostra
   l'indirizzo effettivo, verificando pagina disponibile e lettura anonima negata.
7. Accedi all'indirizzo con GitHub, scrivi un commento di prova e attendi `Salvato nel
   cloud`; poi apri lo stesso indirizzo in un altro browser e controlla che il commento ci sia.

La pausa di Supabase non equivale a cancellazione. La
[guida attuale al recupero](https://github.com/supabase/supabase/blob/master/apps/docs/content/troubleshooting/restore-project-after-90-days-pause.mdx)
indica che oltre un anno di pausa serve scaricare database e oggetti Storage e migrarli in
un nuovo progetto. Una cancellazione elimina anche i backup. Non è una garanzia di
conservazione illimitata. Le revisioni nello stesso database aiutano a recuperare modifiche
precedenti, ma non costituiscono una copia indipendente dal progetto.

## Comportamento

- Salvataggio automatico dopo la scrittura, dischetto e Cmd/Ctrl+S. Il testo e i riferimenti
  viaggiano separati dagli allegati; gli originali sono caricati una volta, identificati da
  SHA-256 e verificati al recupero. Tre trasferimenti paralleli al massimo.
- Aggiornamento all'ingresso nella scheda e ogni 15 secondi quando non ci sono modifiche
  locali. Se due dispositivi modificano la stessa versione, il secondo salvataggio riceve
  un conflitto: il server conserva la nuova bozza e il campo conserva il testo locale.
  Esporta quest'ultimo prima di ricaricare; nessuna sovrascrittura silenziosa.
- Connessione necessaria per salvare. Un errore o una sessione scaduta non vengono indicati
  come salvataggio riuscito. Esporta le risposte per conservare le modifiche prima di chiudere.
- Una richiesta senza risposta fallisce dopo 30 secondi, e dopo 120 un allegato, come una
  connessione persa: lo stato non resta su `Salvataggio in corso...`. Se un salvataggio arriva al
  cloud e la sua risposta si perde, la pagina ritrova il proprio salvataggio nel cloud e riparte
  dalla sua revisione; il salvataggio dopo non riceve più un conflitto.
- Una copia nel browser di un giro diverso, mai arrivata al cloud, si offre in un file ZIP prima
  di essere scartata. `Invia` tocca il cloud una volta sola, anche con due tocchi.
- Per revocare ogni sessione aperta (un dispositivo perso, un cookie rubato): si cancella il
  secret `SESSION_SECRET` del Worker (`nami-feedback`) e si rilancia il workflow `Feedback cloud`, che ne crea uno nuovo; ogni
  dispositivo dovrà accedere di nuovo con GitHub. `Esci` toglie solo il cookie di quel browser, e
  la sessione firmata resterebbe valida fino alla sua scadenza.
- Il salvataggio cloud conserva la bozza, senza consegnare automaticamente il giro all'agente.
  `Invia` rende leggibile il giro, senza avviare letture o lavori. Dopo il via in chat,
  l'agente lo recupera con `scripts/feedback-read.mjs`, con lettura diretta autenticata. Il proprietario può modificare e inviare di nuovo fino alla presa in carico;
  il JSON manuale rimane una copia facoltativa. Vedi la
  [guida comune](https://one-ai-memory.roccobot-b90.workers.dev/memory/regole-condivise/manuale-df-pubblicare.md).
- Stessi limiti: 8 MB per file, 20 MB di allegati nella bozza, 30 file per riquadro. Reset con
  conferma riguarda la bozza su tutti i dispositivi. Gli oggetti originali scollegati restano
  privati nel bucket: non vengono cancellati in modo concorrente a un altro salvataggio.
  Lo spazio fisico può quindi superare i 20 MB della bozza; va monitorato nel servizio attivo.
- Ogni salvataggio mantiene una revisione del testo e dei riferimenti agli allegati nel
  database. Lo spazio di revisione si aggiunge alla bozza corrente; non viene cancellato
  automaticamente. Il recupero delle revisioni si effettua dal database, non dall'editor.
  Le revisioni nello stesso progetto non sostituiscono un backup indipendente.
- Ogni deploy misura database e allegati (`supabase-usage.mjs`)
  e lo scrive nel riepilogo della run, con un avviso oltre metà del limite gratuito (250 MB di
  database, 512 MB di allegati): è la soglia della potatura scelta dal proprietario. La misura del
  database richiede la funzione `nami_feedback_usage`, che arriva rilanciando
  `supabase-setup.sql`; senza, la run dice di rilanciarlo e misura i soli allegati.
- Nessuna misurazione di latenza o prova di accesso su un servizio pubblico è dichiarata
  finché il proprietario non ha configurato i campi necessari e il deploy è verificato.

## Verifica locale riproducibile

Dalla radice di Nami, Node 24 e Python con Playwright/Chromium:

```sh
npm ci --prefix cloud/feedback
npm --prefix cloud/feedback test
node cloud/feedback/supabase-test-server.mjs 8790
```

In un secondo terminale, dalla radice di Nami:

```sh
cloud/feedback/node_modules/.bin/wrangler dev --config cloud/feedback/wrangler.toml --local --port 8787 --var OWNER_ID:0 --var SUPABASE_URL:http://127.0.0.1:8790 --var SUPABASE_SECRET_KEY:development-supabase-test-key --var GITHUB_CLIENT_ID:local-test-id --var GITHUB_CLIENT_SECRET:local-test-secret --var SESSION_SECRET:development-test-secret
```

In un terzo terminale:

```sh
python3 scripts/feedback-cloud-check.py
FEEDBACK_RELEASE_SESSION=development-test-secret python3 scripts/feedback-release-check.py http://127.0.0.1:8787/feedback
python3 scripts/feedback-check.py publish/feedback.html
```

Il controllo cloud accetta solo localhost, firma una sessione di prova con la chiave
fittizia della riga sopra e usa il servizio HTTP locale con PostgreSQL reale e archivio di file fittizio. Non avvia OAuth di produzione e non tocca
risposte del proprietario. Non configurare mai la chiave di prova su un servizio pubblico.

## Lettura diretta del giro inviato

Solo su richiesta esplicita del titolare, esegui `node scripts/feedback-read.mjs`.
Usa `--version` per scegliere il giro e `--output` per un file privato fuori dal repo.
`--verify-only` controlla autenticazione e documento senza leggere dati personali.
Il Worker legge solo la cronologia degli invii. Ogni allegato richiede la stessa
revisione e viene verificato con SHA-256. Se la revisione cambia, ripeti la lettura.
La bozza corrente e la sessione del browser restano separate.

Sul Mac del titolare, con Wrangler autenticato, `node cloud/feedback/configure-reader.mjs`
registra nel Portachiavi una credenziale casuale per il documento e invia al Worker
solo la sua impronta (segreto `DF_READER_SHA256`). Ripetere riusa la stessa voce.
Per revocare l'accesso, elimina il segreto dal Worker. Per rinnovarlo, elimina anche
la voce del Portachiavi `it.roccobot.df.reader` relativa a quel Worker e riconfigura.
In un ambiente autorizzato senza Portachiavi, il lettore accetta `DF_READER_TOKEN`
dall'ambiente. Nelle sessioni cloud di Claude Code la credenziale è invece un segreto di rete
dell'ambiente per l'host del Worker (`<worker>.roccobot-b90.workers.dev`, intestazione
`Authorization`, tipo Bearer): il proxy della sessione la scrive nella richiesta, e il lettore,
senza `DF_READER_TOKEN`, manda un segnaposto che il proxy sostituisce. Il valore è quello della
voce `it.roccobot.df.reader` del Portachiavi per quel Worker, e lo salva il titolare nel modulo
dei segreti dell'ambiente. Non salvare mai credenziali nel repo o nei log.

Il recupero con GitHub Actions richiede la scelta esplicita `--actions` oppure
la procedura manuale `--prepare` e `--open`. Un errore non avvia mai un workflow.
