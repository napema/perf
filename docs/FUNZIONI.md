# Perf accanto a Bevel e Whoop

Che cosa c'è nel codice e che cosa manca. "C'è" vuol dire che la schermata esiste, non che sia già
stata provata sull'iPhone con i dati veri.

| Funzione | Da chi | In Perf |
| --- | --- | --- |
| Recupero, sonno, sforzo da 0 a 100 | Bevel, Whoop | C'è, in Oggi |
| Obiettivo di sforzo dal recupero | Whoop | C'è, in Oggi |
| Stress ed energia durante il giorno | Bevel | C'è |
| Parametri della notte con fascia abituale | Whoop, Bevel | C'è, ma HRV e temperatura mancano finché il Fitbit passa solo da Apple Salute |
| Bisogno e debito di sonno, ora di andare a letto | Whoop | C'è |
| Sveglia intelligente | Whoop | C'è, il momento è previsto e non letto dal vivo |
| Fasi del sonno e tendenze | Tutti e due | C'è |
| Diario con effetti sul recupero | Whoop, Bevel | C'è |
| Età biologica e ritmo di invecchiamento | Whoop, Bevel | C'è |
| Pannello di esami del sangue | Whoop | C'è, si inserisce a mano |
| Glicemia | Bevel | C'è, se un sensore scrive in Salute |
| Alimentazione | Bevel | C'è a mano. Mancano foto e codice a barre. I pasti restano di Life |
| Forza e mappa dei muscoli | Bevel, Whoop | C'è la lettura. Manca registrare le serie |
| Zone di battito e carico | Tutti e due | C'è, con la frequenza massima scelta a mano |
| Coach a parole | Tutti e due | Claude con Comandi rapidi, da provare sull'iPhone |
| Agenda e allenamento del giorno | Nessuno | C'è, letta da Life |
| Widget | Tutti e due | C'è |
| Rapporto per il medico | Whoop | C'è |
| Battito dal vivo in allenamento | Whoop | Manca |
| Squadre e classifiche | Whoop | Non serve: app personale |

## Che cosa viene dopo

1. HRV e temperatura dal Fitbit Air con la Google Health API, lette dal server di Life.
2. Carico unico con Life, al posto di due misure.
3. Punteggi calcolati dal server, così li leggono anche Claude e Alexa.
