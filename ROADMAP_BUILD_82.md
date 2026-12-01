# GoalVdLine — Roadmap Build 82
Data: 1 dicembre 2026
Base immutata: release/b81-testflight, b8ee053dd4068e625428c450be5fe3904c3b4127.
Obiettivo: una sola nuova release, con blocchi verificati separatamente. Non pubblicare prima dei controlli finali.
## Mercati e Combinazioni AI
- [ ] Mantenere 1T e 2T 1/X/2, selezione singola e analizza tutti.
- [ ] Nascondere temporaneamente corner e tiri in porta senza cancellare codice/storico; rivalutare con linee realmente offerte e dati verificati.
- [ ] Multigol speciali 1T, 2T, casa, ospite (intervalli inclusivi); combo parziale/finale, DC/DC, DC/1X2, parziale/finale+U/O.
- [ ] Speciali gol: primo gol partita/1T/2T, rete inviolata casa/ospite, fasce temporali primo gol (partita/casa/ospite); solo se definizioni ed eventi verificabili. Eventi rari e metodo del gol rimandati.
- [ ] Separare stime sperimentali e mercati validati; niente quote inventate, niente certificazione sulla base di quote internazionali.
- [ ] Controllo esatta identità di mercato, periodo, linea, bookmaker e freschezza; nessuna selezione ufficiale senza dati adeguati.
## Apprendimento e affidabilità
- [ ] Archivio prospettico separato con versione modello, fixture, campionato, probabilità, timestamp precedente al calcio d'inizio, esiti verificati. Registrare anche errori, senza duplicare eventi.
- [ ] Risoluzione esiti per periodo, multigol, combo, speciali con dati pertinenti; N/D per dati mancanti.
- [ ] Calibrazione e metriche per mercato/campionato, Brier, campione e giornate, verifica temporale fuori campione. Non promuovere automaticamente simulazioni.
- [ ] Terzo motore simulatore e quarto meta AI restano shadow; confronto prospettico, dipendenza tra motori.
- [ ] Verificare sincronizzazione Neon (audit 1/12: 7 previsioni pendenti, 0 risolte; nessun dispositivo iscritto al digest). Non attivare invio senza consenso.
## Interfaccia e salvataggi
- [ ] Unificare accesso a Le mie schedine, Revisione, Pronostici salvati senza perdere dati.
- [ ] Pulsanti salvataggio coerenti, nomi personalizzati, deduplica, modifiche utente separate da previsione AI.
- [ ] Storico e verifica anche per nuovi mercati; nessuna classificazione errata con solo punteggio FT.
- [ ] Home più semplice; ranking storico con dimensione campione e livello evidenza.
## Prestazioni e infrastruttura
- [ ] Ridurre richieste duplicate, sfruttare cache, progressi per fase, annullamento/timeout e diagnostica.
- [ ] Riepilogo giornaliero palinsesto: opt-in, registrazione APNs, consegna verificata su dispositivo bloccato; niente schedina quotidiana remota.
- [ ] Audit Render: learning-api Free, smartbet-ai Starter, staging Flutter 1c-2g; verificare dipendenze e fatturazione, nessun servizio a pagamento nuovo, nessuna sospensione senza verifica.
## Release
- [x] Ramo separato dalla Build 81 stabile.
- [ ] Conservare Build 81, backup 75/78, nessuna riscrittura dei rami stabili.
- [ ] Non alterare Crea Schedina CORE: mercati semplici, handicap europeo, tre varianti, soglia quote, controlli anomalie.
- [ ] Test mirati, regressione backend/Flutter, iOS unsigned, verifica versione e guardie CI.
- [ ] Solo dopo tutto verde: release 1.2.5+82, upload TestFlight; disponibilità Apple da verificare.
## Regole di avanzamento
Ogni voce si spunta soltanto con evidenza di codice/test, non perché proposta. Nessuna garanzia di vincita. Il caso del 25/11 (8/11 esiti corretti, 7/7 dopo selezione manuale) non costituisce validazione statistica. Conservare scelte personali separate dagli output originari.

## Registro di avanzamento — 1 dicembre 2026
Stato: sviluppo, non release. Le voci sotto sono implementazioni da verificare in CI, non funzioni certificate.
- Catalogo Altri: mantenuti 1T/2T; aggiunti Multigol speciali (24), Combo Tempi/Finale (63) e Speciali Gol (34). 127 definizioni visibili. Selezione singola e analizza tutti. Corner/tiri nascosti, codice conservato.
- Scenari Poisson 45/55 non calibrati, dipendenza HT/FT rispettata; primo gol/minuto N/D senza modello/eventi verificati, senza richieste AI inutili. Quote reali dei nuovi mercati e mapping bookmaker ancora da integrare.
- Archivio locale separato: deduplica per fixture/mercato/versione, registrazione pre-kickoff, esiti e punteggi verificati per mercato da calendario; N/D rimane non risolto. Limite 25.000 record senza cancellazioni automatiche. Schermata con filtri mercato/campionato, Brier e numerosità. Nessuna promozione automatica né modifica dei motori.
- Home: unico accesso alle tre aree personali esistenti, archivi originali preservati. La fusione funzionale degli archivi e il settlement delle schedine personali sui mercati nuovi restano da implementare.
- Refresh storico: condivisione richieste per giornata tra resolver ordinario e sperimentale, timeout 20s, scansione sperimentale limitata a 24 partite, esplicitata. Non ancora ampliata la copertura con cache/prefiltro.
- Test aggiunti per catalogo, dipendenza HT/FT, archivio, esiti e hub; aggiornati test delle vecchie categorie. Esecuzione CI da confermare.
- Generatore Crea Schedina invariato. Il pannello informativo condiviso nasconde i mercati sospesi.
- Restano da completare: quote e dati evento, calibrazione e validazione temporale, verifica e sync Neon con consenso, esiti personali nuovi mercati, UX e salvataggi, performance complessive, audit notifiche/APNs e dipendenze/costi Render, verifica completa dei motori shadow. Nessuna modifica di produzione.
- Release 82 non autorizzata; versionamento definitivo e guardie CI solo a completamento. Build 81 stabile preservata.
