# Build 86 — sviluppo separato da B85
Base immutata: release/b85-testflight (148029083f3798286aacafd9ff2e1fe011437f11).
- Quote Lab: ingresso pubblico nel menu, calendario/data/competizione, filtro Italia, quote automatiche dallo stesso bookmaker con cutoff e cache B85; blocchi da 20 su richiesta, contatori, stop quota, indicazione assenza terna, filtro campione sufficiente, dettaglio e input manuale opzionale. Nessuna modifica alle selezioni ufficiali.
- Confronto motori: divergenza numerica tra le stime realmente presenti, copertura e stato storico; nessuna equiparazione concordanza/accuratezza.
- Da completare: test UI con feed simulato, copertura catalogo nativo Meta/SmartBet/Diego/Simulatore e apprendimento prospettico versionato, audit sportivo, interfaccia compatta, validazione completa e numerazione 86. Nessun upload in questa tranche; nessun nuovo servizio o costo.

- Analisi Partite: riuso pannello dei quattro motori aperto nel dettaglio, confronto sullo stesso mercato, distinzione tra stima non verificata e selezione ufficiale; accesso Quote Lab; rinomina delle probabilità gol. Verifica backend non aggirata. Da testare su dispositivo.

- B86: estensione confronto ai mercati nativi a tempo pieno verificabili nel catalogo comune, compreso Under 4.5; i nuovi mercati usano pesi base esplorativi, senza riutilizzare lo storico delle selezioni ufficiali come calibrazione. Registrazione prospettica estesa ancora da completare. Test mirato aggiunto.

- B86: acquisizione locale prospettica dei nuovi mercati nativi con provenienza B86_EXT, stesso catalogo del pannello, deduplicazione e risultati verificati tramite archivio esistente. Nessuna modifica alle previsioni ufficiali né invio centrale. Calibrazione e modifica adattiva dei pesi Meta restano da qualificare con dati reali.

- B86: dettaglio Analisi Partite con stato di verifica in evidenza, pannello quattro motori e Quote Lab in alto, dettagli 1X2 e lista salvataggio mercati espandibili, terminologia italiana. Nessuna modifica ai controlli sportivi. Verifica Render: servizio smartbet-ai non sospeso; nessun errore trovato nei log filtrati del 6/7 dicembre, causa del fallback non accertata. Nessun deploy o cambio piano.

- Candidata 1.2.5+86: numerazione e workflow protetto; test di regressione delle release mantenuti. Nessun caricamento autorizzato in questo commit. Validazione su iPhone, test specifici feed Quote Lab e vantaggio statistico ancora da verificare; causa dell'indisponibilità backend non accertata.
