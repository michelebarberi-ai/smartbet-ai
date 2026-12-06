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

## Fase 6 — Quote Lab, laboratorio matematico indipendente (aggiunta concordata)
- [x] Prima implementazione offline 1X2: normalizzazione del margine, ricerca di configurazioni vicine (tre probabilità implicite normalizzate entro 3,5 punti ciascuna e margine entro 4 punti), stesso bookmaker e fase quote; 100 fixture distinte e 30 giorni minimi. Frequenza empirica e stima regolarizzata verso baseline, separate. Soglie sperimentali prefissate, non ottimizzate sui risultati.
- [x] Schermata Quote Lab indipendente dalla home; import manuale CSV con provenienza, orari UTC, quote originali ed esito, persistenza locale separata; mostra quote normalizzate, frequenze, stime candidate, campione insufficiente e margine anomalo. Nessuna interazione con gli altri quattro motori o le selezioni ufficiali.
- [x] Verifica cronologica circa 80/20 (senza dividere a parità di kickoff); training limitato a esiti noti prima del cutoff e della rilevazione da testare, confronto Brier sulle stesse partite coperte, copertura e numerosità visibili. Non dichiarare valore predittivo solo per un risultato storico favorevole.
- [ ] Acquisizione archivio reale: verificare licenze/fonti, bookmaker e timestamp effettivamente disponibili; adattatore per dati documentati, niente timestamp inventati o confusione fra apertura e chiusura. Oggi nessun dataset reale caricato e nessuna analisi empirica effettuata.
- [ ] Collegare le quote 1X2 di una partita dal feed effettivo in modalità solo consultazione, senza nuove richieste per ogni mercato; non confondere quote di bookmaker o momenti diversi. Verificare su campioni reali, stagioni/periodi successivi, fonti distinte e robustezza delle soglie; analisi dei movimenti solo con dati appropriati.
- [ ] Estensione ai mercati successivi (O/U, Gol/No Gol, doppia chance, handicap, tempi, esatti) soltanto con dataset e regole di settlement coerenti. Nessuna integrazione nel CORE, nessuna promozione automatica, nessun costo server.

## Tranche di sviluppo iniziale — 6 dicembre 2026
- Corretto il contratto B70 mantenendo fixtureId come primo argomento nel pannello anteprima; test backend verdi sulla tranche Quote Lab (run 47707353860), Flutter/iOS da confermare sul codice finale.
- Nucleo Quote Lab e schermata sperimentale implementati; test sintetici su normalizzazione, campioni insufficienti, deduplica, dati futuri, fonte e holdout. Dati reali non ancora importati.
- Aggiunta prima calibrazione candidata dei quattro motori sullo storico comparativo B84: segmenti motore/lega/mercato e stesse fixture, split cronologico circa 70/30, training solo con esiti noti prima della prima previsione di test, soglie sperimentali 100/30 giorni train e 50/15 giorni test, correzione regolarizzata con limite 8 punti, Brier baseline/candidato. Solo mercato binario valutato separatamente, non distribuzione multiclass coerente; nessuna modifica alle previsioni ufficiali. Schermata nel Learning Monitor e test sintetici. Restano da estendere l'archivio oltre le stime comuni ai quattro, verifica indipendente di ciascun motore, calibrazione coerente tra mercati, versionamento dei parametri validati e promozione solo dopo ulteriore verifica prospettica.
- Restano aperte fasi 1–5, oltre all'acquisizione dello storico Quote Lab e alla validazione completa. Build 84 preservata.

## Tranche archivio individuale — 6 dicembre 2026
- Implementato archivio B85_NATIVE_FT_V1 separato per motore/fixture/mercato: prima stima valida immutabile, timestamp pre-match, fonte della simulazione e della sintesi, nessun invio centrale, 12 mercati FT attualmente supportati. SmartBet e Diego possono essere acquisiti anche in assenza del raffronto completo; Simulatore e Meta solo se registrati nella stessa elaborazione, niente copia di dati precedenti come nuovi. Il nome dello schema non attesta la versione effettiva di ogni algoritmo sportivo.
- Learning Monitor: conteggio stime, segmenti per motore, paese/lega/mercato e provenienza, media probabilità e frequenza, Brier, correzioni candidate su split 70/30 con soglie già dichiarate. Esiti solo da storico verificato e coerente FT, nessuna promozione live. Estensione ad altri mercati e verifica di esiti senza record ufficiali/di simulazione rimangono aperte. Nuovi test di integrazione; CI necessaria.
- Fonte Quote Lab: consultate https://football-data.co.uk/contact.php e https://football-data.co.uk/notes.txt. Uso pubblico gratuito limitato a ricerca privata/accademica, non prodotti AI di addestramento e scraping; colonne pre-chiusura/chiusura senza timestamp preciso garantito per ogni quota. Non scaricare né incorporare automaticamente questi dati. Cercare fonti con diritti espliciti e timestamp oppure raccolta prospettica del feed già autorizzato; nessun costo attivato. Non inventare date. Nessuno storico reale acquisito in questa tranche.

- Collegamento in sola lettura Quote Lab da Crea Schedina e Combinazioni: se la cache contiene terna completa del medesimo bookmaker, timestamp del feed entro 30 minuti, fixture corretta e partita pre-match, apertura con valori/fonte bloccati. Nessuna chiamata aggiuntiva, nessuna raccolta automatica. Archivio importato di fonte diversa non viene applicato; possibile studiare la sola baseline con archivio vuoto. Questo non risolve ancora acquisizione e licenze dello storico reale. Validazione necessaria.

## Tranche revisione intelligente — 6 dicembre 2026
- Implementata prima revisione intelligente nelle schedine personali: mercato originale e scelta modificata separati, probabilità iniziale documentata e errore quadratico osservato solo se salvataggio pre-match ed esito verificato. Stime native per motore e alternative già archiviate entro il salvataggio, con identità fixture, paese, campionato e kickoff verificati; nessuna ricostruzione retroattiva. Archivio indicizzato per fixture per ridurre scansioni ripetute.
- Dati discordanti fra risultato salvato e storico: stato da controllare, non errore certo. Riepilogo schedina include discordanti. Test sintetici per scelta manuale, duplicati, risultati futuri, stime post-salvataggio e conflitto.
- La revisione usa le nuove stime native B85 (12 mercati FT) e il risultato già registrato; non ricostruisce tutte le previsioni B84. Nessuna chiamata API aggiuntiva, nessuna modifica automatica ai pesi. Restano da estendere mercati speciali, misure storiche complete per segmento, audit sistemi e regole di liquidazione, raccolta Quote Lab autorizzata, validazione completa. Run 47708304591 Flutter/backend verdi, iOS interrotto per nuova tranche; nuova validazione necessaria.

## Tranche matematica mercati — 6 dicembre 2026
- Gol di squadra (1+, 2+, 3+): marginale Poisson analitica comune SmartBet/Diego per questi mercati, senza troncamento della griglia dell'altra squadra; verifica xG finiti e positivi come segnale di disponibilità. Non è nuova calibrazione empirica né prova di maggiore accuratezza. Nessun aggiornamento arbitrario dei pesi.
- Multigol casa/ospite: verifica da risultato FT senza richiedere HT. Multigol dei tempi e HTFT richiedono dati del periodo; mantenuto modello congiunto esistente 45/55, non moltiplica probabilità marginali HT e FT. Handicap europeo: confermata definizione a tre esiti sullo scarto compensato; nessun reinserimento asiatico. Test di partizione e coerenza aggiunti.
- Combo AND con condizioni sconosciute restano non verificabili; evita classificazione errata prematura. Risultato esatto con identificatore canonico del salvataggio personale verificabile dal risultato FT; nessuna inferenza su marcatori o sostituti.
- Rimangono da fare: archivio prospettico e calibrazione per tutti i mercati estesi, distribuzioni/top-3 dei risultati esatti, apprendimento del modello dei tempi su campioni reali, dati giocatore per marcatori, fonte autorizzata Quote Lab, rilascio. Run 47708924511 Flutter/backend verdi prima di questa tranche; nuova validazione necessaria. Build 84 preservata.
