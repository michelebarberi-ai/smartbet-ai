# GoalVdLine — Roadmap Build 82
Data: 1 dicembre 2026
Base immutata: release/b81-testflight, b8ee053dd4068e625428c450be5fe3904c3b4127.
Obiettivo: una sola nuova release, con blocchi verificati separatamente. Non pubblicare prima dei controlli finali.
## Mercati e Combinazioni AI
- [x] Mantenere 1T e 2T 1/X/2, selezione singola e analizza tutti.
- [x] Nascondere temporaneamente corner e tiri in porta senza cancellare codice/storico; rivalutare con linee realmente offerte e dati verificati.
- [x] Multigol speciali 1T, 2T, casa, ospite (intervalli inclusivi); combo parziale/finale, DC/DC, DC/1X2, parziale/finale+U/O.
- [ ] Speciali gol: primo gol partita/1T/2T, rete inviolata casa/ospite, fasce temporali primo gol (partita/casa/ospite); solo se definizioni ed eventi verificabili. Eventi rari e metodo del gol rimandati.
- [ ] Separare stime sperimentali e mercati validati; niente quote inventate, niente certificazione sulla base di quote internazionali.
- [ ] Controllo esatta identità di mercato, periodo, linea, bookmaker e freschezza; nessuna selezione ufficiale senza dati adeguati.
## Apprendimento e affidabilità
- [x] Archivio prospettico separato con versione modello, fixture, campionato, probabilità, timestamp precedente al calcio d'inizio, esiti verificati. Registrare anche errori, senza duplicare eventi.
- [ ] Risoluzione esiti per periodo, multigol, combo, speciali con dati pertinenti; N/D per dati mancanti.
- [ ] Calibrazione e metriche per mercato/campionato, Brier, campione e giornate, verifica temporale fuori campione. Non promuovere automaticamente simulazioni.
- [ ] Terzo motore simulatore e quarto meta AI restano shadow; confronto prospettico, dipendenza tra motori.
- [ ] Verificare sincronizzazione Neon (audit 1/12: 7 previsioni pendenti, 0 risolte; nessun dispositivo iscritto al digest). Non attivare invio senza consenso.
## Interfaccia e salvataggi
- [x] Unificare accesso a Le mie schedine, Revisione, Pronostici salvati senza perdere dati.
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

## Registro di avanzamento — seconda tranche, 1 dicembre 2026
- Primo ciclo QA concluso con successo sul commit b121ea4bfca365467a113ea46b94cc778705b32f: https://github.com/michelebarberi-ai/smartbet-ai/actions/runs/46653803619. Le voci spuntate indicano implementazione verificata, non disponibilità sui bookmaker o certificazione statistica. Rivedere tutto sul commit finale.
- Estensione personale: punteggi HT opzionali, retrocompatibilità JSON, verifica del periodo corretto e aggiornamento di salvataggi con solo FT; conservazione della scelta AI originale. Rifiuto di punteggi HT incoerenti e fixture duplicate; data italiana per le richieste, timeout. Test mirati aggiunti.
- Diagnostica temporale locale per mercato e campionato: almeno 100 training e 50 test, 14/7 giornate distinte; addestramento esclusivamente con esiti noti prima della prima stima del test; confronto Brier originale, calibrato (intercetta regolarizzata) e riferimento storico. Nessuna calibrazione ufficiale automatica. Test mirati aggiunti. Verifica finale ancora necessaria.
- Audit Neon (sola lettura): 6 previsioni SmartBet e 1 Diego, tutte pending; ultime ricezioni 8/11 e 6/11 rispettivamente, zero iscrizioni digest, zero consegne e zero job remoti. La coda centrale non è automatica: consenso locale, token mobile, invio manuale nel pannello autenticato. Non è confermato un guasto; verificare configurazione dispositivo e capacità del server. Nessun dato di produzione modificato.
- Audit Render (sola lettura): goalvdline-learning-api Free, feature/api Free, smartbet-ai Starter (endpoint del FootballApiService), smartbet-b45-flutter-staging 1c-2g. Entrambi i piani a pagamento attivi; fatturazione e dipendenze del worker staging da verificare prima di qualsiasi sospensione. Nessuna attivazione, cambio piano o sospensione.
- Controlli 3°/4° motore: nessuna promozione ufficiale; validazione su dati reali ancora da dimostrare. 
- Restano aperti: integrazione feed quote dei nuovi mercati e mapping reale, dati evento e modelli primo gol/minuto, eventuale calibrazione prospettica su campione reale, miglioramenti UX/archivi e prestazioni, verifica sincronizzazione/APNs sul dispositivo, dipendenze/costi Render e validazione effettiva dei motori shadow. La release resta protetta e non pubblicata.
- Secondo ciclo QA: https://github.com/michelebarberi-ai/smartbet-ai/actions/runs/46661869502 (backend passato al controllo, Flutter in corso). Le modifiche successive richiedono un nuovo controllo.

## Terza tranche — 1 dicembre 2026
- QA secondo blocco: completato con successo sul commit c239385bdfab4b660e4cd83bc5a26ef9527e78ac, https://github.com/michelebarberi-ai/smartbet-ai/actions/runs/46662289898. Revisione personale HT/FT e diagnostica temporale implementate e testate; dati reali sufficienti per convalidare modelli non ancora dimostrati.
- Impostazioni digest: comando esplicito per riprovare registrazione o confermare revoca remota; non avvia registrazione all'apertura; distinguere registrazione da consegna effettiva. Test widget aggiunti. Verifica push su iPhone bloccato resta necessaria.
- Impostazioni privacy: visualizzazione numero bozze centrali non scadute e invio manuale con consenso e conferma separata (massimo 20 previsioni/5 fixture), credenziale mobile dal Portachiavi, nessun invio automatico. Non include storico sperimentale o schedine personali. Test widget di consenso e annullamento aggiunto.
- Causa possibile della scarsa raccolta centrale: le bozze scadono due minuti prima del kickoff per preservare la validità prospettica; non rimuovere questa protezione. Indicazione esplicita nella UI.
- Nessun invio reale, cambiamento di configurazione server, servizio a pagamento o modifica alla release 81 effettuati.
- Terzo ciclo QA da verificare. Rimangono aperti feed reali nuovi mercati, eventi e primo gol/minuto, campioni reali, copertura/performance, ulteriore UX, verifica dispositivi e fatturazione. Non autorizzare la pubblicazione.

## Quarta tranche — cronologia gol e stabilità archivio
- Archivio: rotazione persistente delle giornate da risolvere (max 7 per refresh), condivisione refresh concorrenti. Nessuna cancellazione dello storico. Test mirati aggiunti nei commit 225a544bd9078896569eaa210434068bd440ca66 e 606f25a8f75977a768f24429422ad863b758fad8.
- Feed eventi: il backend ha già il proxy autorizzato fixtures/events e fixtures. La documentazione API-Football v3 (https://www.api-football.com/documentation-v3) prevede eventi Goal, Card, Subst, VAR e richieste fixture raggruppate tramite ids. Disponibilità e copertura delle competizioni sul servizio effettivo non ancora misurate.
- Nuovo GoalVdLineVerifiedGoalTimeline: parser separato degli eventi incorporati in una fixture conclusa FT. Richiede fixture ID, kickoff, team ID e coerenza completa del conteggio HT/FT. Distingue gol, rigori segnati e mancati, recupero; rifiuta autoreti/VAR ambiguo, doppioni temporali e dati incompleti. Verifica esiti primo gol e fasce temporali, non genera probabilità. Test aggiunti. Non ancora collegato ai fetch o all'archivio personale: non attribuire questa capacità alla UI, non aumentare le richieste API e non dichiarare quote o mercati validati.
- Rimangono da integrare recupero dati evento con limiti di richiesta, persistenza delle prove, quote reali e corrispondenza definizioni del bookmaker; modelli primo gol/minuto restano N/D. Nessuna variazione di Crea Schedina, servizi o release stabile.
- Le modifiche avviano un nuovo ciclo CI; il ciclo sul commit precedente era ancora in corso al controllo. Nessuna pubblicazione autorizzata.

## Quinta tranche — verifica personale dei mercati evento
- QA precedente: run 46668925682 completato con successo sul commit ba6a7ef100822b4dff0b28ceb2b277b857205551, inclusi test di rotazione archivio, notifiche, sincronizzazione e parser cronologia gol.
- Collegato il parser eventi alla revisione esplicita delle schedine personali, non al generatore. Riutilizza eventuali eventi già presenti nel calendario; se mancano, una sola richiesta aggiuntiva per massimo 20 fixture attraverso il proxy esistente. Nessun recupero automatico in background.
- Prova locale minimale, persistita nel formato JSON retrocompatibile: fixture, kickoff, ID squadre, tempi e tipo dei gol confermati, punteggi HT/FT. Nessun nome giocatore. La prova viene rivalidata con lo score e la fixture al momento della revisione; nessuna classificazione in assenza di prova coerente.
- Verifica sportiva retrospettiva di primo gol FT/1T/2T e fasce temporali secondo le definizioni interne; non certifica regole o disponibilità bookmaker. Eventi ambigui (autoreti, VAR non interpretabile), supplementari, punteggi incoerenti e feed incompleti restano N/D. Copertura reale del provider ancora da verificare.
- Test di recupero raggruppato, conservazione prove, mancata ripetizione del fetch quando già verificato, e rifiuto dati incompleti aggiunti. Nuovo ciclo QA richiesto.
- Non sono stati aggiunti modelli probabilistici per gli eventi né integrati prezzi reali; archivio sperimentale dei mercati evento non ancora popolato. Restano aperti questi punti, verifica live dei servizi e dispositivo, validazione motori shadow e altri interventi della checklist. Nessuna modifica di produzione, nessuna autorizzazione alla pubblicazione.

## Sesta tranche — controllo Meta AI
- QA precedente: run 46725027911; backend e Flutter completati con successo al controllo, compilazione iOS ancora in corso. Non dichiarare l'intero ciclo verde fino alla conclusione.
- Corretto il criterio del quarto motore: minimo esplorativo 30 partite distinte / 10 giornate, minimo ricerca 100 partite distinte / 14 giornate. Le terne partita/mercato non gonfiano il campione. Brier medio per fixture a peso uniforme, poi media delle fixture; conflitti di identità/punteggi tra mercati escludono la fixture. Giorni in Europe/Rome.
- Learning Monitor mostra la diagnostica Meta AI confrontata con SmartBet e Diego su previsioni prospettiche abbinate e risolte. Terzo motore continua nella diagnostica simulazioni già esistente; nessun cambiamento ai pesi live o alla selezione ufficiale.
- Nuovi test: 120 terne di soli 40 match non raggiungono il minimo; peso uniforme per match; esiti discordanti tra mercati esclusi. Nessun campione reale locale verificato. Non è autorizzata la promozione dei motori.
- Restano da completare integrazione quote nuove famiglie, eventuale modello evento supportato da dati e sua validazione prospettica, copertura e prestazioni, verifiche dispositivo/produzione, rilascio. Non introdurre ulteriori funzioni fuori roadmap.

## Settima tranche — consultazione quote aggiuntive
- QA Meta AI, run 46726373536: backend e Flutter superati al controllo; iOS ancora in corso.
- Evidenza quote separata dal bestByOutcome ufficiale. Usa lo stesso OddsService, cache e cooldown provider; nessuna scansione automatica nuova. Pulsante per consultare i prezzi di una sola partita, separati dalle stime. Richiede fixture ID, kickoff, timestamp esplicito, prezzo finito >1, aggiornamento entro 60 minuti e identità esatta del mercato; mantiene filtro marchi italiani se selezionato. Nessuna classifica dei prezzi né uso nel generatore.
- Alias conservativi per 1T/2T, HT/FT semplice, intervalli espliciti 1T/2T/casa/ospite, rete inviolata. Sono mapping candidati testati con fixture sintetiche: copertura e nomi effettivi del feed da confermare, non disponibili come garanzia bookmaker. Combo complesse e primo gol/minuto restano senza mapping verificato. Nessuna quota stimata.
- Test di identità, freschezza, prezzi non finiti, duplicati discordanti e filtro bookmaker aggiunti. Nuovo QA necessario.
- Da completare: rilevazione campioni reali provider, eventuali alias ulteriori solo su evidenza, modello evento supportato da dati e validazione, prove dispositivi e rilascio. Crea Schedina invariata; nessun servizio modificato.

## Ottava tranche — campione reale per Speciali Gol
- QA run 46727477717 completato con successo (backend, Flutter, iOS unsigned) sul commit 2b0ae18a5745c33d06686fba1b69f272199bdcfb.
- Aggiunta raccolta locale esplicita di cronologie gol verificate, a partire dalle partite già registrate prima del kickoff e risolte nello storico sperimentale. Una richiesta per massimo 20 fixture, rotazione persistente, massimo 3.000 campioni, nessuna cancellazione automatica. Verifica ID partita/campionato, kickoff, score HT/FT, timeline, deduplica e scarto dati ambigui.
- Schermata Studio cronologia gol da Storico mercati sperimentali: campionato ed evento, campione di partite distinte/giornate, frequenza storica solo da 100 partite e 14 giornate. Il campione dipende dalla copertura e dalle partite analizzate, non è casuale. Non sono previsioni per la prossima partita; nessuna modifica a quote, ranking, Crea Schedina o motori ufficiali.
- Test sintetici per limiti, rotazione, coerenza, campionamento e esclusione evidenza successiva al cutoff. Verifica CI necessaria.
- Limite: non esiste ancora un campione reale sufficiente sul dispositivo, quindi il modello previsionale primo gol/minuto resta N/D. Non fabbricare un modello a partire da soli xG o da frequenze non rappresentative. Confermare disponibilità feed/quote sul dispositivo, dati raccolti, verifica temporale prospettica e notifiche. Non dichiarare conclusa l'intera roadmap; non pubblicare ancora.

## Preparazione TestFlight — candidata 1.2.5+82
- Ramo release/b82-testflight separato da release/b81-testflight e dal ramo di sviluppo. Candidata beta, non certificazione statistica o conclusione di ogni voce della roadmap. Il ciclo dello Studio cronologia gol (46730681448) era ancora in corso al momento della preparazione.
- Versione 1.2.5+82 e guardie CI: solo push con commit esatto release(build82): authorize TestFlight upload sul ramo release/b82-testflight può avviare firma e upload. Test backend e Flutter completi e controllo APNs production prima della firma; QA separata senza firma anche sul ramo di release. Nessun upload in questa preparazione.
- Prima dell'autorizzazione: verificare QA verde sulla candidata esatta. Non modificare la Build 81 o i backup. Le prove finali sul dispositivo devono includere Home/hub, conservazione schedine precedenti, regressione Crea Schedina, tutte le categorie Altri, quote esatte e assenza di prezzi inventati, risoluzione e storico, Studio cronologia gol, consenso Neon e registrazione/consegna APNs su iPhone bloccato.
- Limiti dichiarati: primo gol e fasce senza modello prospettico validato restano N/D; quote aggiuntive solo quando verificate dal feed; disponibilità reale dei mercati e dati da misurare; motori 3/4 shadow. Nessuna garanzia di affidabilità o vincita. Sincronizzazione/notification delivery reali, fatturazione Render e ulteriori ottimizzazioni UX/API non risultano certificate. Nessuna nuova spesa o modifica server. Queste voci restano aperte per verifica dopo installazione, senza promozione automatica.
