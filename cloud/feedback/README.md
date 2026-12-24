# Il servizio cloud del documento di feedback di Nami

Com'è fatto il servizio, come si pubblica, si prova e si legge un giro lo dice
[Cloud-guide.md](Cloud-guide.md), uguale per tutti i documenti di feedback (DF). Qui ci sono i nomi,
gli indirizzi e la preparazione di Nami.

## Nomi e indirizzi

| Documento | Pagina | Worker e bucket | Tabelle e funzioni | Progetto della bozza |
|---|---|---|---|---|
| [DF di Nami](https://nami-feedback.roccobot-b90.workers.dev/feedback) | `publish/feedback.html` | `nami-feedback` | `nami_feedback_*` | `Nami` |

Il progetto Supabase è lo stesso degli altri DF. I nomi vengono da
[feedback-name.mjs](feedback-name.mjs).

## Preparazione

I valori segreti vanno inseriti nei campi riservati, mai in chat o nel repository. I secret di
Actions di GitHub non si rileggono dopo il salvataggio: il token Cloudflare e la chiave Supabase di
un altro prodotto non si copiano, e ogni prodotto ha i suoi, revocabili a parte.

1. **Database e bucket.** Apri lo
   [SQL Editor del progetto Supabase dei DF](https://supabase.com/dashboard/project/ueahkfpelwpznpxvopsx/sql/new),
   incolla tutto [supabase-setup.sql](supabase-setup.sql) e premi Run: l'esito è
   `Success. No rows returned`, e la query non va salvata. Lo script crea la bozza corrente, la
   storia delle revisioni, il salvataggio atomico e il bucket privato `nami-feedback`, e si può
   rieseguire senza cancellare le risposte. Solo il ruolo server `service_role` ha accesso:
   nessuna chiave va nella pagina pubblica.
2. **App OAuth.** In [Register a new OAuth app](https://github.com/settings/applications/new),
   sullo stesso account delle app degli altri DF: nome `Nami Feedback`, Homepage URL
   `https://nami-feedback.roccobot-b90.workers.dev/feedback`, un solo Redirect URI
   `https://nami-feedback.roccobot-b90.workers.dev/auth/callback`. `Allow wildcard matching` e
   `Enable Device Flow` restano disattivati; `Expire user access tokens` può restare attivo, perché
   il Worker usa il token di GitHub solo all'accesso, per leggere l'ID dell'utente. Un'app OAuth
   ammette un solo indirizzo di ritorno, per questo serve un'app sua. Dopo `Register application`
   il Client ID è in cima alla pagina dell'app (l'elenco è in
   [OAuth Apps](https://github.com/settings/developers)), e `Generate a new client secret` mostra
   il secret una volta sola.
3. **Token Cloudflare.** In [API Tokens](https://dash.cloudflare.com/profile/api-tokens):
   `Create Token`, nome `Nami Feedback`, in Policies `Start from scratch` e poi
   `Start with an Account policy`, coi permessi `Workers Scripts` su `Edit` e `Account Settings`
   su `Read` sull'account dei DF. `Token expiration` resta su `No expiration`, perché un token
   scaduto ferma le pubblicazioni; `Client IP address filtering` resta vuoto, perché le Actions
   partono da indirizzi sempre diversi. Poi `Continue to summary` e la creazione: il token si vede
   una volta sola.
4. **Chiave Supabase.** In
   [API Keys](https://supabase.com/dashboard/project/ueahkfpelwpznpxvopsx/settings/api-keys),
   sezione `Secret keys`: `New secret key` col nome `nami_feedback`. Il pulsante di copia della
   riga copia la chiave intera, che comincia con `sb_secret_`.
5. **Secret e variabili.** I secret si aggiungono in
   [Secrets di Nami](https://github.com/Roccobot/Nami/settings/secrets/actions) con
   `New repository secret`, le variabili in
   [Variables di Nami](https://github.com/Roccobot/Nami/settings/variables/actions) con
   `New repository variable`:

   | Tipo | Nome | Contenuto |
   |---|---|---|
   | Secret | `CLOUDFLARE_API_TOKEN` | Il token del passo 3 |
   | Secret | `FEEDBACK_GITHUB_CLIENT_SECRET` | Il client secret del passo 2 |
   | Secret | `FEEDBACK_SUPABASE_SECRET_KEY` | La chiave del passo 4 |
   | Variable | `CLOUDFLARE_ACCOUNT_ID` | Le 32 lettere e cifre dopo `dash.cloudflare.com/` nell'indirizzo della dashboard, uguali per tutti i DF |
   | Variable | `FEEDBACK_GITHUB_CLIENT_ID` | Il Client ID del passo 2 |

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
