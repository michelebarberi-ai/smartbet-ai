# Build 85 — device feedback, development only
Base preserved: release/b84-testflight, 1cc63f91cb9a49cdc157d8d4d41f8d576f49dc75; upload verified successful.
- Smart Score: select future NS (or future valid timestamp with missing status) before expensive pre-analysis, deduplicate by fixture ID, recheck before/after analysis and opening detail, prune expired cards every 30 seconds; live remains separate. Apply status rule to Analisi Partite and Combinazioni. No retrospective pre-match forecast.
- Personal coupons: individual 1/X/2 from Smart Score, markets from analysis detail, individual observation markets and alternatives, expanded engine catalogs and first/second half panel. Preserve provenance and actual numeric probability only, no fake odds. Experimental picks explicitly manual and uncalibrated; they do not enter official selection or learning. Current save flow keeps duplicate and same-fixture warnings.
- CAF Champions League displayed as AFRICA instead of EUROPA.
- Tests added for fixture eligibility and CAF; existing experimental UI test updated for new explicit save behavior.
- Remaining: CI, full audit of all secondary cards and unquoted previews, review of result settlement coverage and device usability. Verify actual latency and API usage on iPhone. No TestFlight upload until full validation and authorization. No new server or paid services.

## Roadmap consolidata — 6 dicembre 2026
Obiettivo: migliorare le previsioni con apprendimento prospettico verificabile, oltre alle correzioni B84. Le 12 schedine Sisal del 5–6 dicembre sono casi di revisione manuale; non costituiscono un dataset di addestramento dei motori, perché non contengono le probabilità originali, la provenienza e la versione del modello. Non contare più volte uno stesso evento/mercato né confondere alternative di un sistema con previsioni indipendenti.

### Fase 1 — Chiudere le correzioni B84 (P0)
- [x] Implementazione iniziale filtro pre-match, salvataggi manuali individuali, provenienza delle stime, classificazione CAF.
- [ ] Verificare anche sezioni secondarie, anteprime senza quota, scadenza durante analisi/salvataggio e Live AI separata; preservare schedine salvate e storico delle partite concluse.
- [ ] Ripristinare CI: run 47675139823, Flutter e iOS verdi, un test backend B70 fallito perché il nuovo argomento match precede fixtureId nel widget. Mantenere il controllo contrattuale, non rimuoverlo.

### Fase 2 — Archivio prospettico e apprendimento (P0)
- [ ] Riutilizzare gli archivi B84 e l'infrastruttura MEI; registrare prima del calcio d'inizio tutte le stime effettivamente calcolate e valide per motore, versione, fixture ID, mercato canonico, periodo, campionato, probabilità grezza/calibrata, origine e timestamp. Non generare nuove chiamate per ogni mercato.
- [ ] Salvare separatamente previsione ufficiale, distribuzione di base, osservazioni sperimentali e selezioni personali. Conservare la prima previsione immutabile e, se necessario, revisioni con orario/versione distinguibili. Nessun backfill retroattivo di pronostici.
- [ ] Risolvere gli esiti dai dati verificati (FT, HT, cronologia, eventi giocatore a seconda del mercato); stato in attesa/non verificabile se mancano evidenze. Usare anche partite analizzate ma non giocate; nessun requisito di scommettere. Deduplicazione e controllo conflitti.
- [ ] SmartBet: calibrazione per mercato/lega con regolarizzazione verso gruppi più ampi e controllo sovrastima. Diego: stessa verifica separata, niente correzioni basate sui risultati di SmartBet. Simulatore: validare distribuzioni dei gol e dei tempi, non considerarlo indipendente dal motore di input. Meta: valutazione comparativa a parità di evento, pesi con dipendenza e campione sufficiente.
- [ ] Metriche: numero di fixture/giornate, Brier, log loss dove appropriato, frequenza osservata vs probabilità, curve di calibrazione, MEI con incertezza; distinguere Smart Score da probabilità e tasso storico.
- [ ] Apprendimento candidato su esiti noti prima del cutoff; validazione temporale fuori campione contro baseline non modificata; nessun aggiornamento diretto dai soli errori, nessuna promozione ufficiale senza evidenza. Versionare i parametri, mantenere fallback e rollback. Definire e testare soglie minime per segmento prima dell'uso operativo; campioni insufficienti restano osservativi.

### Fase 3 — Verifiche per mercato (P1)
- [ ] 1X2/doppia chance, gol squadra casa/ospite, O/U e unioni OPPURE: coerenza tra eventi complementari, distribuzione reti e definizione esatta del mercato.
- [ ] Handicap europeo: esito 1/X/2 sul punteggio compensato, segno/linea corretti, non confondere con asiatico o rimborso; mantenere handicap asiatico escluso da Crea Schedina.
- [ ] Primo/secondo tempo e HT/FT: modello congiunto coerente, non moltiplicare esiti dipendenti; usare archivio verificato B84, distinguere baseline e modelli lega/squadra.
- [ ] Primo gol/minuto gol: verificare raccolta storica, soglie B84 e settlement cronologia; nessuna stima se mancano campioni.
- [ ] Risultati esatti: salvare distribuzione e prime tre stime, verificare top-1 e top-3 separatamente.
- [ ] Marcatori: distinguere marcatore semplice da marcatore o sostituto inclusi supplementari; valutare solo con dati giocatore/tempo/regole sufficienti. Non scambiare eventi di mercato.
- [ ] Quote reali: conservare quota e bookmaker al momento dell'osservazione se disponibili, senza equiparare quota bassa ad affidabilità e senza dedurre quote mancanti.

### Fase 4 — Revisione intelligente e UI (P1)
- [ ] Integrare nella revisione esistente esiti corretti/errati/in attesa, previsione originale, motore, mercato, motivazione della stima, confronto tra alternative realmente calcolate prima dell'evento.
- [ ] Centro apprendimento: filtri motore/lega/mercato/periodo, numerosità, Brier, calibrazione, trend e stato del modello; confronto su medesimi eventi e periodo; nessuna classifica conclusiva su campioni piccoli.
- [ ] Schedine personali: differenziare stime sperimentali, ufficiali, mercati manuali ed esiti verificabili; segnalare duplicati e alternative incompatibili, non moltiplicare quote di eventi dipendenti. Sistemi: distinguere copertura dell'evento, esito di ciascuna alternativa e revisione della combinazione; non inferire profitto senza dati completi.
- [ ] Presentare chiaramente il rischio complessivo e i limiti dell'ipotesi di indipendenza; niente garanzie di successo. Rivedere etichetta "Molto affidabili" dello Smart Score.

### Fase 5 — Validazione e rilascio (P0)
- [ ] Test sintetici: cutoff, deduplica, esiti mancanti, incompatibilità dei mercati, calibrazione fuori campione, fallback, persistenza e migrazione non distruttiva.
- [ ] Suite Flutter/backend e compilazione iOS verdi, candidata numerata 85, autorizzazione esplicita TestFlight.
- [ ] Prova su iPhone: consumo API, velocità, filtro calendario, salvataggio, revisione e dati dei quattro motori. Nessun nuovo servizio a pagamento, elaborazione locale durante uso consentito dell'app, nessun nuovo job server. B84 intatta per rollback.
- [ ] La qualità statistica richiede osservazioni reali successive: non dichiarare l'apprendimento validato solo perché la CI è verde.
