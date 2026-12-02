# Build 84 — sviluppo, non rilascio
Base stabile: release/b83-testflight, f21536c9b373e32f79a44fa570beed7fb5f6de35. Non modificare la B83 o precedenti.
## Priorità 1 — quattro motori
- [x] Prima tranche: selettore dei quattro cataloghi nella scheda Analisi motori AI; Simulatore consultabile per tutti i mercati della sua distribuzione, Diego per quelli nativi e derivati già disponibili, SmartBet per distribuzioni native coerenti. Meta corrente, non riutilizzo di vecchie stime come nuove.
- [x] Estensione prudente Meta da 7 a 12 mercati FT: 1X, X2, 12, O/U 1.5 se entrambe le fonti valide. Doppia chance da distribuzioni normalizzate; selezione ufficiale SmartBet (eventualmente adattata) distinta dal dato base, non sostituita.
- [x] Acquisizione prospettica locale estesa per Simulatore e Meta nei nuovi mercati; nessun allargamento dell'invio centrale. Nessun uso nelle selezioni ufficiali.
- [ ] Verifica CI; completare presentazione in quattro schede compatte, integrare Raffronto due IA senza perdita di Auditor, traduzioni e rimozione duplicazioni. Estendere selezione consultiva alle altre schermate, verificare valori mancanti o non coerenti, storico e confronto prospettico su stessi fixture/mercati per ciascun motore. Registrazione estesa SmartBet/Diego separata dai dati ufficiali ancora da progettare.
- [ ] Verificare MEI per motore/lega/mercato e dipendenza input del Simulatore, Brier e calibrazione su campioni reali; non attribuire maggiore affidabilità senza evidenza.
## Priorità 2 — mercati dei gol
- [ ] Primo gol partita, 1T, 2T; minuto primo gol partita/casa/ospite. B83 event-only produce intenzionalmente N/D: verificare cronologie e definizioni, modello dedicato, esiti verificabili, campione prospettico, distinguere indisponibilità e campione insufficiente. Non inventare probabilità.
- [ ] Se zero stime, riepilogo unico senza schede tutte N/D; contatori calendario/analisi/stime/risultati distinti, quote non consultate vs assenti/scadute; pulsante Analizza compatto.
## Priorità 3 — UX e affidabilità
- [ ] Ordine in tutte le sezioni, prestazioni Crea Schedina su iPhone, filtri, storico e notifiche, apprendimento campionato/squadra.
- [ ] Regressione Flutter/backend, compilazione iOS non firmata, poi candidata numerata e autorizzazione esplicita TestFlight. Nessuna spesa o modifica server. 

## Tranche 2 — pannello compatto
- Implementate quattro schede espandibili, sintesi corrente per ciascun motore, cataloghi separati, confronto sullo stesso mercato sempre accessibile, dettagli Meta e Simulatore a richiesta. Quote e selezioni ufficiali invariati.
- Il vecchio raffronto è accessibile come dettaglio Auditor nel pannello condiviso di Crea Schedina e Combinazioni; conservato il widget originale e lo stato di controllo locale. Nessuna cancellazione dei dati.
- Prima CI 46931601175: backend verde, Flutter due test falliti (etichetta duplicata e fixture sintetica Diego senza O/U1.5). Aggiornate le verifiche di espansione, indisponibilità e acquisizione di 12 mercati locali per ciascun motore sperimentale, con sync centrale ancora limitato ai 7 precedenti. Nuova CI necessaria; non dichiarare risolti finché verde. Restano aperti test dispositivo e confronti storici dei quattro motori.
