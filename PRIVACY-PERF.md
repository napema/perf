# Privacy di Perf

Perf è un'app personale, usata solo da chi l'ha creata.

Con il suo consenso legge da Google Health API, in sola lettura: sonno, HRV giornaliera e notturna dettagliata,
battito a riposo e intraday, respiro, ossigeno, temperatura della pelle, passi, calorie attive, distanza, minuti
attivi, VO2 max e stato dei dispositivi associati (batteria e ultima sincronizzazione). L'eventuale lettura
Bluetooth diretta (battito in diretta, batteria e versione firmware) resta solo sul telefono. I dati servono solo
a mostrare e calcolare l'andamento della salute nell'app.

Restano sul telefono e, in forma di riepilogo, nel database privato del proprietario, da cui li legge l'assistente
Claude di Anthropic per dargli consigli. Non sono venduti, né usati per la pubblicità.

Scollegando Google dall'app, il permesso viene revocato e i dati letti da Google sono cancellati dal telefono.
I riepiloghi già salvati si cancellano dal database.
