# Perf accanto a Bevel e Whoop

Che cosa c'è nel codice di `iOS/` e che cosa manca. "C'è" vuol dire che la schermata esiste, non che sia
già stata provata sull'iPhone con i dati veri.

| Funzione | Da chi | In Perf |
| --- | --- | --- |
| Recupero, sonno, sforzo da 0 a 100 | Bevel, Whoop | C'è, in Oggi |
| Obiettivo di sforzo | Whoop | C'è. Senza la notte si stima dal carico |
| Monitor della salute con fascia abituale | Bevel, Whoop | C'è, per le misure che arrivano |
| Stress: quadrante, durata, da fermo, nel sonno | Bevel | C'è |
| Energia della giornata, con ultima carica, ricaricato e speso | Bevel | C'è, solo con la notte |
| Carico cardio con zona ottimale e giorni per stato | Bevel | C'è, stessa formula di Life |
| Carico muscolare | Bevel | C'è: tachimetro sulle serie di Life, e muscoli pronti |
| Banca del sonno, durata, fasi, orari: ognuna con la sua pagina | Bevel | C'è, con norma mobile, ripartizione e andamento |
| Giorni a capsule in Fitness, calendario del mese in Oggi, riquadri di cardio e forza, routine | Bevel | Ci sono |
| Consumo di energia per sonno e attività | Bevel | C'è, solo con la notte |
| Oggi da ordinare a piacere | Bevel | C'è |
| Dettaglio allenamento: zone, recupero del battito, intertempi, grafici | Bevel | C'è, se l'orologio scrive quei dati in Salute |
| Mappa del percorso colorata per battito, passo, cadenza e quota | Bevel | C'è. Garmin non manda la strada a Salute: serve il GPX dell'attività |
| Allenamenti, palestra, corsa, mobilità, piano | Life | Ci sono, in Fitness: pagine di Perf, player e dati di Life |
| Bisogno e debito di sonno, ora di andare a letto | Whoop | C'è |
| Diario con effetti sul recupero | Whoop, Bevel | C'è |
| Età biologica con nove voci, media di sei mesi | Whoop | C'è, provvisoria sotto 21 notti su 31 |
| Ritmo di invecchiamento | Whoop | C'è, dopo un mese e mezzo di dati |
| Età dal sangue e biomarcatori | Bevel | C'è, a parte, con sei esami scritti a mano |
| VO2 max | Tutti e due | Garmin non lo passa a Salute: stimato dalle corse, e lo dice |
| Tutte le misure con ricerca | Bevel | C'è |
| Fonti dei dati e avviso se l'orologio si ferma | Nessuno | C'è |
| Coach a parole | Tutti e due | Claude in ogni pagina, in ogni seduta e in Ricalibra, dal server di casa. Apple Intelligence solo se accesa |
| Alimentazione | Bevel | C'è: bersagli sul tipo di giornata, menu, settimana, peso. Claude stima un pasto, dà idee e scrive il menu |
| Widget: Home e schermata di blocco | Tutti e due | Tredici: uno per misura, riserva di energia, giornata, Claude |
| Avvisi: mattina, prima e dopo la seduta, letto, settimana | Tutti e due | Ci sono, locali: aprono la loro pagina, tre o quattro al giorno |
| Battito dal vivo in allenamento | Whoop | Manca |

## Che cosa viene dopo

1. La seduta del giorno che si adatta al recupero.
2. Fitbit Air con la Google Health API: HRV, respiro, temperatura e fasi del sonno, che Salute non riceve.
3. I punteggi calcolati sul server.
