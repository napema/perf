# Claude dentro Perf, dal tuo Umbrel

Un piccolo servizio che tiene Claude Code sempre pronto sul server di casa. Quando fai una domanda in Perf,
o arrivano la notte o un allenamento, risponde Claude con il tuo abbonamento.

Quando succede qualcosa di nuovo decide prima **una linea sola per la giornata**, poi scrive l'analisi di ogni pagina e il consiglio
per ogni seduta tenendosi a quella. A dati uguali, "aggiorna" non cambia una parola. Se cambia idea, dice quale fatto nuovo gliel'ha
fatta cambiare. Quando premi Ricalibra, propone come rimettere in riga il piano. Il piano cambia solo se premi Applica.

Scrive anche:

- **i momenti**: una cosa diversa per mattina, mezzogiorno, pomeriggio, sera e notte, con corpo e impegni insieme. Vanno in Oggi, nel widget e nella Home di Life
  (`perf_momenti`, in parole generali e senza numeri di allenamento);
- **la settimana**: la domenica sera, com'è andata e che cosa cambiare;
- **i lavori che chiedi con un tasto**: stima di un pasto, idee, menu, una seduta nuova (`perf_domande.richieste`, risposta in `perf_lavori`).

- Non apre porte e non espone Claude come API: parla solo verso fuori, con Life e con Anthropic.
- In chat può leggere i dati di Life e, se glielo chiedi, cambiare una seduta, il menu, quello che hai mangiato e l'obiettivo della dieta. Nient'altro.
- Ricorda quello che gli scrivi in "Cosa sa di te" e quello che impara parlando. Lo leggi e lo cancelli da Perf.
- I due segreti stanno solo in Portainer. Mai nella repo.

## Installarlo

1. Dallo store di Umbrel installa **Portainer** e aprilo.
2. Sources, Create source: nome `perf`, indirizzo `https://github.com/napema/perf`, Authentication spenta. Continue, Create.
3. Stacks, Add stack, nome `coach`, metodo **Repository**, sorgente `perf`, riferimento `refs/heads/main`,
   Compose path `umbrel/compose.yml`. Deploy the stack: la prima volta serve qualche minuto.
4. Apri il contenitore `coach`, poi Console, utente `node`, Connect, e scrivi `claude setup-token`. Apri il link, accedi e,
   se ti dà un codice, incollalo nella console. Il token che esce vale un anno.
5. Nello stack, Edit stack settings, Environment variables, aggiungi:
   - `LIFE_MCP_URL`: l'indirizzo del connettore Life, lo stesso che hai dato a Claude
   - `CLAUDE_CODE_OAUTH_TOKEN`: il token del passo 4
6. Spunta Redeploy, Save settings, poi Update. "Re-pull image" resta spento.
7. Nei Logs deve comparire `Pronto`. In Perf, Profilo, "Server di casa" diventa Acceso.

## Regolarlo

| Variabile | Che cosa fa | Se manca |
| --- | --- | --- |
| `MODELLO` | `haiku`, `sonnet` o `opus` | `opus`, e `sonnet` per un'ora se finisce il limite |
| `IMPEGNO` | quanto ragiona: `low`, `medium`, `high` | `medium` |
| `IMPEGNO_ANALISI` | quanto ragiona su analisi e Ricalibra | `medium` |

Per aggiornarlo: nello stack, Pull and redeploy. Conversazioni, impegni e ricordi stanno in Life: non si perdono.

## Quando qualcosa non va

- **"L'accesso a Claude non vale più"**: rifai i passi 4, 5 e 6.
- **"Hai raggiunto il limite del tuo piano"**: domande e consigli consumano lo stesso abbonamento della chat. Le analisi pesano di più: al massimo dieci
  volte al giorno, solo con fatti nuovi e mai di notte. Per consumare meno metti `IMPEGNO_ANALISI` a `low`.
- **Server spento in Perf**: guarda i Logs del contenitore.

## Provarlo senza Umbrel

`node umbrel/coach.test.mjs` e `node umbrel/insieme.test.mjs` controllano tutto il giro con un Claude finto, senza consumare. `node umbrel/prova.mjs` fa due domande vere a Claude
contro una Life finta, e dice quanto ci mette.
