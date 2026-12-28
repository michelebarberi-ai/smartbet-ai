# Qualità delle previsioni

Il ramo parte da `release/b96-testflight`, commit `86ba34a5`. Non modifica il numero di versione, le procedure di distribuzione o il server.

## Quali numeri leggere

- **Home**. Il totale delle stime comprende SmartBet e Diego, anche senza quota. Le percentuali principali e le classifiche richiedono una quota originale finita superiore a 1,20. I marcatori hanno un archivio e un denominatore propri.
- **Dettaglio**. Per controllare la calibrazione si confrontano la probabilità media registrata e la frequenza degli esiti sullo stesso insieme di casi. Il Brier è la media degli errori al quadrato fra probabilità ed esito binario. A parità di casi un valore minore è migliore. Il selettore dei periodi usa la data della partita. Le fasce di quota si riferiscono al periodo più recente quando il confronto è attivo.
- **Prima scelta dei quattro motori**. L'archivio locale conserva la prima scelta idonea per coppia partita e motore. La registrazione conserva mercato, orario, fonte, quota, bookmaker se disponibile, probabilità iniziale e probabilità mostrata. Le scelte possono riferirsi a mercati e partite diversi. La percentuale grezza non permette di stabilire quale motore sia migliore.
- **Simulatore e Meta**. Le distribuzioni di ricerca storiche contengono diversi esiti per la stessa partita. Non vengono riclassificate come singole scelte. Il simulatore può condividere i gol attesi con uno degli altri motori. Meta ne combina i risultati. Il loro accordo non costituisce una conferma indipendente.

## Regola di selezione

SmartBet conserva il mercato approvato. Le altre schede ordinano i mercati per probabilità sportiva e, a parità, per nome. La soglia del 65% riprende il valore predefinito del selettore sportivo SmartBet. Non è una garanzia di precisione. La prima alternativa richiede una quota strettamente superiore a 1,20 sulla stessa partita e sullo stesso mercato, oltre a un esito verificabile dal risultato finale. Senza questi requisiti la scheda non propone una scelta. Il valore della quota non determina l'ordine.

Il filtro in Impostazioni nasconde le altre stime nelle schede dei motori e le anteprime senza quota in Crea Schedina e Combinazioni. Quote Lab e le previsioni sportive di base rimangono separati.

## Apprendimento e verifica

Il calcolo per le scelte con quota usa solo pronostici prepartita con esito disponibile prima del momento di valutazione. Esclude la partita stessa. Per ciascun mercato e motore servono almeno 50 osservazioni. La correzione esistente riduce lo scarto storico con il fattore `n / (n + 100)` e limita lo spostamento a 10 punti percentuali.

Le nuove prove con quota sono identificate da `pricedTraining`. Le prove precedenti restano archiviate. Per autorizzare il correttivo locale di SmartBet occorrono il consenso sul dispositivo e il superamento delle verifiche prospettiche già previste. Servono almeno 100 partite distinte con probabilità corretta, distribuite su almeno 14 giornate, un miglioramento Brier medio di almeno 0,002 e almeno 0,001 in ciascuna metà temporale. Il test retrospettivo non abilita la correzione.

Il nuovo archivio `pricedPicksV1` resta sul dispositivo ed entra nell'esportazione diagnostica richiesta dal proprietario. La cancellazione dello storico elimina anche queste osservazioni. I 32 gruppi di salvataggio conservano ciascuno al massimo 192 scelte recenti. Il conteggio esclude risultati mancanti, discordanti o associati a un diverso orario di inizio.

## Riproduzione locale

Tenere il JSON fuori dal repository. La data di separazione deve includere il fuso orario.

```sh
flutter test --no-pub --dart-define=DATA=/percorso/diagnostica.json \
  --dart-define=CUTOFF=2026-11-30T23:00:00Z \
  test/audit/goalvdline_priced_replay.dart
```

La prova confronta le probabilità sulle stesse scelte storiche e tiene separati i due motori con quote disponibili. Il risultato non misura l'efficacia delle nuove alternative, che richiede dati prospettici. Non stima la redditività.

## Verifica 1X2 dei quattro motori

In **Qualità e apprendimento → Confronta mercati, quote e periodi → Verifica 1X2 dei quattro motori** si può confrontare la previsione originale con una correzione sperimentale. Il calcolo parte solo all'apertura. Rimane locale, non usa quote e non attiva alcuna modifica alle schedine.

La verifica riguarda l'esito finale di ogni partita. È indipendente dal filtro per quote e mercato della scheda superiore. Il periodo inizia il primo giorno del mese in Italia. A ogni motore viene assegnata una sola terna prepartita completa per gara. Per SmartBet e Diego la fonte è la prima fotografia delle probabilità originali. Per Simulatore e Meta occorrono i tre segni registrati nello stesso istante. Una partita con punteggi o orari discordanti viene esclusa.

Il campione di verifica predefinito contiene solo le partite disponibili per tutti e quattro i motori. Disattivando il filtro si controlla se il risultato regge su tutte le partite del singolo motore. Le partite in comune possono essere state analizzate in orari diversi. I campioni di apprendimento sono specifici per motore.

| Dato | Interpretazione |
| --- | --- |
| Segni corretti | Il segno con la probabilità più alta coincide con il risultato. A parità si usa l'ordine 1, X, 2. |
| Errori corretti e nuovi errori | Due conteggi sulle stesse partite. La differenza è la variazione dei segni corretti. |
| Pareggi attesi | Somma delle probabilità di X. Una X al 30% contribuisce per 0,30 anche se il primo segno è 1. |
| X come primo segno | Numero di gare in cui la X ha la probabilità più alta secondo la regola di parità. |
| Brier 1X2 | Media per partita della somma degli errori quadratici sui tre segni. Varia da 0 a 2. Il Brier dei singoli mercati nella scheda superiore ha un'altra scala. |

### Esperimenti a confronto

1. **Correzione 1X2 congiunta**. La versione `B97_RESULT_RIDGE_V1` usa solo esiti già osservati prima della mezzanotte italiana di inizio mese. Servono almeno 100 gare. Una regressione regolarizzata sui tre segni stima un peso comune per le probabilità di partenza e, per SmartBet, un secondo peso per le probabilità ricavate dai gol attesi. Il centro usa 50 osservazioni equivalenti alla media originale. La penalizzazione è 5, con riferimento ai pesi 1 e 0. I pesi sono non negativi, con somma al massimo 1. Prima della normalizzazione finale la soglia per ogni componente è 0,005. I risultati vengono ricalcolati sullo storico disponibile, senza scrivere nuove previsioni ufficiali.
2. **Prova prospettica di SmartBet**. La media a pesi uguali fra la terna originale e quella dei gol attesi viene arrotondata con il metodo dei maggiori resti. La prima fotografia prepartita conserva `pooledResultV1`. I record precedenti rimangono invariati. Entrano nel conteggio prospettico solo le previsioni effettivamente registrate con questa variante. La prova storica eseguita da riga di comando resta separata.

3. **Pareggio e vincente separati**. La modalità predefinita della verifica locale usa `B97_SPLIT_LOGIT_V1`. Per ciascun motore si stimano due regressioni logistiche regolarizzate. La prima stima X a partire dalla probabilità nativa di pareggio, dallo squilibrio fra casa e ospite e dalle probabilità di Over 2,5 e Gol. La seconda usa le sole gare con un vincitore per stimare la probabilità di vittoria della squadra di casa dato che la partita non finisce in pareggio. SmartBet dispone anche del confronto con la distribuzione di Poisson dei gol attesi. La massa residua dopo la X viene ripartita fra 1 e 2. Non si obbliga la X a diventare il primo segno. Servono almeno 100 gare di apprendimento con almeno dieci esiti per ciascun segno. Le due probabilità aggiuntive devono essere disponibili nello stesso istante della terna 1X2. Il confronto comune esclude una gara per tutti se anche un solo motore manca di un dato necessario.
4. **Forza delle squadre**. La stima prospettica `continuousStrengthV1` usa le due forme recenti valide già disponibili al momento della registrazione. Richiede almeno tre gare per squadra e usa al massimo le ultime dieci richieste. Tiene conto di gol fatti e subiti, punti e risultati in casa o fuori. Per limitare l'effetto di campioni piccoli si usano cinque partite equivalenti a 1,30 gol e 1,35 punti per gara. Il rendimento nella sede specifica è avvicinato a quello generale della squadra. Il peso dei pareggi recenti è ridotto rispetto alla stima di Poisson, con un peso iniziale pari a 60 gare. I parametri sono ipotesi di ricerca. La prima fotografia SmartBet conserva soltanto le tre probabilità e i due conteggi aggiuntivi. I vecchi dati senza forma restano esclusi dalla prova. Il calcolo non richiede chiamate aggiuntive al fornitore.

Per segnalare un risultato da confermare occorrono almeno 100 partite di verifica in 14 date italiane distinte, miglioramento Brier medio di almeno 0,002 e almeno 0,001 in ciascuna metà ordinata per data di registrazione. Anche i segni corretti e la perdita logaritmica devono essere almeno altrettanto buoni. Queste soglie descrivono il campione selezionato. Per la modalità separata si richiedono anche un errore Brier sulla X inferiore a quello originale e al riferimento costante, e un'AUC superiore a 0,50. Nessuna soglia abilita in automatico un nuovo modello.

### Dati recenti e X Premium

La forma considera solo partite concluse, con identificativi e orari verificabili e risultati interi coerenti. Per le gare decise ai supplementari o ai rigori serve il punteggio dei tempi regolamentari. La partita in esame e le gare con inizio uguale o successivo restano fuori. A identificativo uguale una gara conta una volta, mentre risultati discordanti vengono esclusi. La cache conserva le osservazioni e ogni chiamante applica il proprio orario limite. Questo filtro riguarda la forma locale e la relativa scheda delle squadre.

In X Premium la preselezione e la graduatoria finale usano la stessa probabilità simulata, con priorità per una X almeno al 30% e qualità misurata almeno al 60%. Se l'analisi approfondita cambia i dati, l'ordine può cambiare. Il limite di richieste rimane invariato. Una qualità mancante resta non misurata. La quantità di partite disponibili non sostituisce la qualità del dossier. Le prove sulla forza delle squadre e sul pareggio non cambiano la selezione ufficiale.

### Coerenza dei mercati sul ramo di sviluppo

SmartBet usa una distribuzione congiunta dei punteggi. Parte dai gol attesi e la adatta alle probabilità disponibili di 1X2, entrambe segnano, Over 1,5 e Over 2,5. Le combinazioni e le unioni usano gli stessi punteggi. Se l'adattamento fallisce, il confronto e l'archivio sperimentale escludono la stima. Diego conserva la distribuzione completa della simulazione e mostra ancora i cinque risultati più frequenti. Il primo gol è stimato ipotizzando un ordine casuale dei gol dato il punteggio. Meta applica gli stessi pesi alle opzioni dello stesso gruppo completo e ricava le doppie chance dai tre segni. Il Simulatore resta dipendente dal motore che fornisce i gol attesi.

La coerenza matematica può migliorare anche se una previsione perde precisione. Prima di distribuire queste modifiche occorre verificare separatamente gli errori per tipo di mercato e le scelte con quota.

### Riprodurre il confronto

```sh
flutter test --no-pub --dart-define=DATA=/percorso/diagnostica.json \
  --dart-define=CUTOFF=2026-11-30T23:00:00Z \
  test/audit/goalvdline_math_replay.dart
```

La prova stampa soltanto aggregati. `split=true` usa il calcolo separato di pareggio e vincente. La riga `X Premium screening` applica le soglie alle fotografie SmartBet del periodo. Non identifica le gare effettivamente aperte in X Premium né ricostruisce il palinsesto originale. `common=true` restringe la verifica 1X2 alle gare comuni. `pooled=false` conserva la terna ufficiale e valuta la coerenza dei mercati derivati. `pooled=true` ricostruisce anche la variante a pesi uguali per analisi retrospettiva. I conteggi per mercato comprendono più righe correlate per gara e non sono partite indipendenti.

Le righe `Draw` valutano la X sulle partite comuni. Confrontano la probabilità media assegnata al pareggio nelle gare finite in parità e nelle altre. L'AUC misura quanto spesso una gara finita in pareggio riceve una stima più alta di una gara con un vincitore. A parità di previsione il confronto vale mezzo punto. Un valore di 0,50 indica che l'ordinamento non distingue i due gruppi. Il Brier binario della X viene confrontato con una previsione costante pari alla frequenza dei pareggi nel campione di apprendimento di ciascun motore.
