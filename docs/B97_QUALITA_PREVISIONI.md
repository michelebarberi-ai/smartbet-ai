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
