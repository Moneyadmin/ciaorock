# Test

- `rls-test.sql`: verifica le regole del database (chi può scrivere cosa, visibilità della posizione).
  Si esegue su un Postgres di prova dopo aver applicato tutte le migrazioni e simulato lo schema `auth`
  di Supabase (ruoli `anon`/`authenticated`/`service_role`, `auth.uid()`, `auth.role()`, `auth.users`).
  **Non eseguirlo su un database reale**: inserisce utenti e dati finti.
- `import-test.sql`: verifica la funzione `admin_import` usata dalla pagina /setup (punti storici conservati,
  coordinate dei ritrovamenti rimosse, reimportazione senza doppioni, vietata ai giocatori). Stesse
  avvertenze: solo su un Postgres di prova.
- `features-test.sql`: bonus creatore, bonus giornaliero, negozio (saldo separato dalla classifica),
  profilo protetto e missioni co-op (inviti, timer, raddoppio, scadenza).
- `premi-test.sql`: badge e targhette creati dall'admin (solo l'admin li crea, periodo di disponibilità,
  acquisto o sblocco automatico a condizione, avviso una volta sola, premi posseduti non cancellabili).
- `minori-test.sql`: età minima e consenso, chat solo tra amici (e mai da account bannati), foto-prova
  visibili solo a chi le scatta e agli admin, cancellazione dell'account.
- `segnalazioni-test.sql`: storia del sasso, segnalazioni di sassi smarriti (una per giocatore,
  notifica agli admin alla terza, foto visibili solo all'admin, chiusura quando il sasso viene
  trovato o spostato).
- `gang-test.sql`: gang (creazione e ingresso con età confermata, fasce d'età separate, una gang alla
  volta, chat riservata ai membri, sassi di gang, ×2, missione settimanale, sfide con targhetta ai
  vincitori, classifica, uscita del capo e scioglimento).

Come eseguirli: `sh tests/run.sh` (tutti) oppure `sh tests/run.sh tests/gang-test.sql`. Serve
Postgres 16 in locale: lo script crea un database di prova in `/var/tmp/ciaorock-pg`, simula le
parti di Supabase con `tests/supabase-stub.sql` e applica `supabase/setup-completo.sql`
(rigeneralo con `sh supabase/genera-setup.sh` dopo aver aggiunto una migrazione).
- `negozio-test.sql`: vetrina a rotazione (5 targhette uguali per tutti, cambiano ogni 3 giorni, solo
  quelle in vetrina si comprano, i badge no).
