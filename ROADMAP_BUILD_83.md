# GoalVdLine — Roadmap Build 83
Data: 1 dicembre 2026.
Base: release/b82-testflight, commit 1e494c6aff403240ba060a62ddf4d276212c3e58, versione 1.2.5+82, upload TestFlight riuscito nel run 46736728045. Conservare B82 e B81 come versioni di sicurezza. La B83 è in sviluppo: questa roadmap non implica implementazione né autorizzazione al rilascio.

## 1. Combinazioni AI — organizzazione Altri mercati
- [ ] Sottogruppi a tendina, inizialmente chiusi, per categorie lunghe. Conservare ID canonici, storico e selezioni. 
- [ ] Multigol: 1° tempo, 2° tempo, casa, ospite.
- [ ] Combo Tempi/Finale: parziale/finale; doppia chance 1T / doppia chance finale; doppia chance 1T / 1X2 finale; parziale/finale + Over 1.5, Under 1.5, Over 2.5, Under 2.5.
- [ ] Speciali Gol: primo gol partita, 1° tempo, 2° tempo; rete inviolata casa/ospite; minuto primo gol partita/casa/ospite.
- [ ] Selezione singola, Analizza tutti nel sottogruppo e Analizza tutti nella categoria. Risultati corrispondenti esattamente all'ambito selezionato.
- [ ] Nomi leggibili in italiano (es. Parziale/Finale al posto di HTFT), senza cambiare ID interni.
- [ ] Nascondere soltanto combinazioni dimostrabilmente impossibili (es. 1/2 + Under 2.5), senza eliminare storico. Test matematici su punteggi HT/FT, non confondere improbabile con impossibile.

## 2. Copertura delle partite e prestazioni
- [ ] Superare il limite fisso di 24 partite per scansione osservativa con preselezione sportiva, cache, paginazione e budget esplicito. Non scegliere semplicemente le prime 24 del calendario.
- [ ] Mostrare numero di partite eleggibili, effettivamente analizzate e risultati restituiti; indicare scansione parziale e motivo. Conservare filtri di campionato, periodo e palinsesto.
- [ ] Misurare richieste API, tempi, cache hit, cooldown ed errori. Nessuna scansione illimitata, nessun servizio a pagamento nuovo, nessuna elaborazione remota in background.

## 2a. Crea Schedina — avanzamento e reattività
- [ ] Correggere lo stato finale del controllo fattibilità: 30/30 e "Controllo di fattibilità completato" non devono lasciare la schermata statica mentre l'elaborazione continua.
- [ ] Mappare le fasi effettive del codice e mostrare etichette coerenti durante costruzione/controllo finale del sistema e preparazione dei risultati; indicatore animato indeterminato dove non esiste un totale misurabile. Nessuna percentuale o durata inventata.
- [ ] Verificare su dispositivo la reattività del thread UI, eventuali operazioni sincrone pesanti e attese asincrone; misurare tempi per fase, garantire timeout/gestione errori e ritorno allo stato utilizzabile. Eventuale annullamento cooperativo senza salvataggi parziali incoerenti.
- [ ] Misurare in particolare il tempo trascorso dopo il contatore fattibilità 30/30 e prima della visualizzazione del sistema: screenshot alle 22:12–22:13 durante l'elaborazione, risultato visibile alle 22:21. Non è misurato il tempo esatto di ogni fase né provato un blocco del thread; distinguere durata reale, latenza e stato UI.
- [ ] Test mirati sulle transizioni di avanzamento, successo, errore e uscita dalla schermata. Non modificare la logica di selezione, i mercati CORE, le soglie o le varianti effettive della B82. Il test sul dispositivo mostra 5 schedine coordinate nel profilo EQUILIBRATO: preservare tale comportamento, verificandolo contro il codice, senza imporre un numero diverso.

## 3. Schede risultati e quote
- [ ] Schede compatte; spiegazione generale una sola volta, dettagli a tendina. Distinguere chiaramente probabilità sperimentale, N/D e dati validati. Nessuna garanzia di affidabilità.
- [ ] Mostrare direttamente nelle schede le quote già verificate e disponibili in cache, mercato esatto, bookmaker e freschezza; conservare consultazione esplicita quando manca la cache. Non generare una richiesta per ogni scheda automaticamente.
- [ ] Verificare alias e disponibilità del feed su dati reali, senza quote stimate, sostituzioni di periodo/linea o confusione fra marchio e sito italiano. N/D se assenti o scadute.
- [ ] Primo/secondo tempo: filtro dedicato alla probabilità sperimentale, non SmartScore o affidabilità ufficiale; nascondere filtri non applicabili. Non chiamare le stime non calibrate pronostici ufficiali.

## 4. Modello primo e secondo tempo
- [ ] Studiare dati HT/FT per squadra e campionato, campione minimo, qualità e data di disponibilità. Verificare copertura e riuso delle fonti esistenti.
- [ ] Confrontare ipotesi Poisson 45/55 della B82 con modelli empirici regolarizzati in shadow. Usare dati noti prima del kickoff, separazione temporale training/test, Brier e riferimento; niente promozione senza evidenza.
- [ ] Conservare archivio B82, distinguere versione modello; mostrare N/D quando mancano dati. Nessuna modifica dei motori ufficiali o di Crea Schedina CORE.

## 4a. Quattro motori — visibilità sperimentale
- [ ] Esporre Simulatore AI (3°) e Meta AI (4°) come opzioni consultabili nell'analisi dei motori, accanto a SmartBet e Diego, mantenendo i primi due e il generatore ufficiale invariati.
- [ ] Confrontare lo stesso mercato, fixture e periodo; mostrare N/D per mercati non supportati o dati insufficienti. Nessun fallback silenzioso e nessun confronto di probabilità su esiti diversi.
- [ ] Simulatore: mostrare provenienza xG SmartBet/Diego, stime Poisson bivariate, sensibilità ±15% degli xG (non intervallo di confidenza) e natura dipendente/non calibrata. Riutilizzare input già disponibili, senza nuove richieste di rete per il simulatore.
- [ ] Meta AI: mostrare contributi/pesi, scostamento tra SmartBet e Diego (>=20 punti = divergenza), evidenza storica e limite ai mercati attualmente supportati (1/X/2, GOAL/NO GOAL, O/U 2.5). Simulatore usa parte del peso del motore sorgente, non terzo voto indipendente.
- [ ] Visibilità e consultazione non equivalgono a promozione live: mantenere modalità shadow, registrazione pre-kickoff e confronti storici su fixture/mercati identici. Nessuna influenza su Crea Schedina, ranking ufficiale o pesi live finché non validati e autorizzati separatamente.
- [ ] Verificare UI su iPhone, dati mancanti, origine condivisa, divergenza, compatibilità storico, regressione dei due motori ufficiali e budget di elaborazione. Nessuna percentuale inventata.

## 5. Punti aperti ereditati dalla B82
- [ ] Verificare su iPhone quote effettive e cronologia gol, revisione e archivi personali, notifiche riepilogo a telefono bloccato, consenso e sync Neon.
- [ ] Speciali Gol primo gol/minuto: raccogliere timeline reali e valutare modello prospettico; frequenze descrittive non sostituiscono probabilità match-specifiche. Restano N/D finché manca evidenza.
- [ ] Verificare dipendenze e fatturazione Render senza sospendere servizi o attivare piani a pagamento.
- [ ] Confermare regressione Home, salvataggi e Crea Schedina; mantenere terzo/quarto motore shadow, nessuna modifica automatica ai pesi live.

## 6. Release
- [ ] Raccogliere altri feedback B82 prima di implementare/rilasciare una sola B83.
- [ ] Test mirati, regressione completa backend/Flutter, analisi statica con warning fatali come workflow TestFlight, compilazione iOS unsigned, controllo versione e guardie CI.
- [ ] Preservare rami stabili e dati. Nessun upload fino a completamento verificato e autorizzazione; aggiornare roadmap con esiti e limiti.

## Registro feedback dispositivo
- 01/12/2026, screenshot Combinazioni: lista HTFT e Speciali Gol troppo lunga; proposta sottogruppi approvata.
- 01/12/2026, screenshot Analizza tutti Risultato 1° tempo: 15 risultati richiesti, analisi 24 partite, schede molto estese, consultazione quote separata, stime 45/55 e avvisi sui filtri ufficiali. Approvati i miglioramenti ai punti 2–4.
- 01/12/2026, screenshot Crea Schedina: dopo scansione statistica e quote/selezione, controllo fattibilità 30/30 dichiarato completato mentre il pulsante resta Analisi in corso. L'utente percepisce un possibile blocco. Diagnosi della causa ancora da effettuare; migliorare avanzamento reale e reattività (punto 2a).
- 01/12/2026, screenshot successivo ore 22:21: Crea Schedina EQUILIBRATO (15 eventi, soglia 65%, Palinsesto Italia attivo nelle impostazioni mostrate) ha restituito un sistema di 5 schedine coordinate. CORE: quota totale 111,72, probabilità media stimata 83,8%, Smart Score medio 73,6, combinata teorica 6,99%, rischio alto. Risultato generato, non prova di calibrazione o disponibilità sul sito italiano; nessuna verifica degli esiti. La schermata finale conferma che l'attesa non ha impedito il completamento in questa prova; misurare il ritardo dopo la fattibilità e preservare le varianti realmente presenti.
- Stato: pianificazione. Nessun codice funzionale modificato in questo commit.

## Prima tranche — gruppi mercati
- Implementati sottogruppi chiusi, apertura esclusiva, selezione singola/gruppo/categoria con ambito esatto. Le etichette sono in italiano, gli ID canonici e l'archivio non cambiano.
- Esclusione dei soli Under incompatibili con i punteggi HT/FT, tramite enumerazione completa dei punteggi consentiti dalla linea. Nessun cambiamento ai modelli o al generatore ufficiale.
- Nuovi test unitari; regressione completa e analisi warning fatali prima del rilascio. Nessuna pubblicazione. Restano da verificare UI e test reali, poi avanzamento Crea Schedina, copertura e altri punti.

## Seconda tranche — correzione regressione UI e confronto quattro motori
- Run 46834442530: backend verde, analisi statica severa passata, tre test widget falliti (ListTile con sfondo decorato senza Material locale; vecchio test ancora su etichette piatte). Corretto il contenitore e aggiornato il test di navigazione per verificare apertura e selezione effettiva dei sottogruppi.
- Esteso il pannello Analisi motori AI già usato nelle schede Crea Schedina e Combinazioni con confronto sullo stesso mercato, selettore dei mercati supportati e N/D quando manca una probabilità. Sintesi Meta calcolata sui genitori correnti (solo fixture coerente e prepartita), con pesi e divergenza; storico precedente resta distinto. Nessuna nuova rete o influenza sulle selezioni. Simulatore Poisson esistente, non ancora Monte Carlo minuto per minuto.
- Nuovo ciclo QA richiesto. Rilascio subordinato a test verdi; nessuna modifica a release/b82-testflight o release/b81-testflight.
- Restano aperti fluidità Crea Schedina, copertura, schede/quote e nuovi modelli; non dichiarare completata la roadmap.


## Tranche successive — progressi, copertura e modello dei tempi
- Implementate fasi post-audit esplicite (costruzione, Diego deduplicato, storico), contatori e misure dei tempi. Prestazioni reali ancora da misurare su iPhone.
- Scansione osservativa per pagine da massimo 45 fixture, distribuite fra campionati, snapshot del calendario, stop su cooldown, riuso cache forme. Conteggi espliciti e graduatoria limitata alla pagina; consumo API da verificare.
- Schede sperimentali compatte, ordine editoriale area/campionato/orario dopo il ranking, quote esatte non scadute dalla cache senza richieste automatiche.
- Modello B83 dei tempi in shadow: distribuzione dei gol per campionato, da risultati HT/FT B82 verificati e disponibili prima della previsione. Deduplica fixture e scarta esiti discordanti; minimo 30 partite, 7 giorni UTC, 60 gol, regolarizzazione verso 45% con 40 pseudo-gol. Soglie di ricerca, non certificazione. Mostrato N/D senza dati. Il riferimento B82 resta visibile e decide l'ordine del campione; nuove osservazioni versionate e storico filtrabile per modello. Nessuna nuova richiesta per il modello, nessun effetto sul generatore ufficiale.
- Aggiunti test su campione, duplicati, temporalità e versionamento. Restano da validare via CI; modello specifico per squadra e verifica prospettica a parità di fixture/mercato, filtro probabilità sperimentali, ottimizzazione effettiva, regressione completa e TestFlight ancora aperti. Nessuna promozione live.

## Tranche — modello per squadra e sede
- Aggiunti ID casa/ospite opzionali alle nuove osservazioni; vecchi record leggibili, senza attribuzione retroattiva. Modello B83_TEAM_VENUE_HALF_V1 separato: usa soltanto esiti verificati B82 dello stesso campionato e disponibili prima della previsione; distingue casa/trasferta e combina gol fatti e concessi, con deduplica della fixture. Minimo 5 partite per ruolo e 10 gol per direzione, prior campionato o 45% e 30 pseudo-gol. N/D finché manca copertura. Nessuna nuova richiesta API; nessun uso live.
- Schede confrontano baseline, campionato e squadre sullo stesso mercato; storico selezionabile per versione. Test aggiunti, non ancora eseguiti. Dati vecchi privi di ID non possono alimentare il modello squadra. Resta necessaria validazione prospettica su campione comparabile.

## Tranche — filtro sperimentale e riduzione elaborazioni ripetute
- Filtro locale sulla probabilità Poisson di riferimento (Tutte, 40/50/60/70/80%), N/D esclusi se attivo, nessuna modifica alle stime o al campione archiviato. Cambio soglia sulla pagina già analizzata senza rete; confronto shadow e ordine editoriale conservati. Test widget aggiunto.
- Storico indicizzato per campionato una volta per pagina, profilo campionato riutilizzato e tutte le fixture target escluse preventivamente dalla ricerca storica. Snapshot temporale comune. Nessuna modifica alle selezioni ufficiali. Riduzione del lavoro ripetuto implementata, non misurata; latenza complessiva Crea Schedina, consumo API e validazione iPhone ancora da verificare.
- Nessun rilascio; completare la validazione automatica su un commit finale stabile prima di ulteriori modifiche.

## Candidata 1.2.5+83
- QA sul commit 72e57c7 verde: 1044 Flutter e 282 backend superati, 5 saltati; compilazione iOS non firmata riuscita. Candidata separata da B82, guardie upload esplicite, regressione e APNs prima della firma. Nuova QA sulla candidata numerata; upload solo dopo autorizzazione. Prestazioni reali, copertura e validazione statistica rimangono aperte.
