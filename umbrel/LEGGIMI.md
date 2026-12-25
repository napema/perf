# Claude dentro Perf, dal tuo Umbrel

Un piccolo servizio che tiene Claude Code sempre pronto sul server di casa. Quando fai una domanda in Perf,
o arrivano la notte o un allenamento, risponde Claude con il tuo abbonamento.

- Non apre porte e non espone Claude come API: parla solo verso fuori, con Life e con Anthropic.
- In chat può leggere i dati di Life e, se glielo chiedi, spostare o cambiare una seduta. Nient'altro.
- I due segreti stanno solo in Portainer. Mai nella repo.

## Installarlo

1. Dallo store di Umbrel installa **Portainer** e aprilo.
2. Stacks, Add stack, nome `coach`, metodo **Repository**.
   - Repository URL: `https://github.com/napema/perf`
   - Repository reference: `refs/heads/main`
   - Compose path: `umbrel/compose.yml`
3. In Environment variables aggiungi `LIFE_MCP_URL`: l'indirizzo del connettore Life, lo stesso che hai dato a Claude.
4. Deploy the stack. La prima volta serve qualche minuto.
5. Apri il contenitore `coach`, poi Console, Connect, e scrivi `claude setup-token`. Apri il link, accedi, incolla il codice:
   ti dà un token che vale un anno.
6. Torna nello stack, aggiungi la variabile `CLAUDE_CODE_OAUTH_TOKEN` con quel token e premi Update the stack.
7. Nei Logs deve comparire `Pronto`. In Perf, Profilo, "Server di casa" diventa Acceso.

## Regolarlo

| Variabile | Che cosa fa | Se manca |
| --- | --- | --- |
| `MODELLO` | `haiku`, `sonnet` o `opus` | `sonnet` |
| `IMPEGNO` | quanto ragiona: `low`, `medium`, `high` | `low` |
| `NTFY_URL` | avviso immediato con l'app ntfy, senza dati nel testo | niente |

Per aggiornarlo: nello stack, Pull and redeploy.

## Quando qualcosa non va

- **"L'accesso a Claude non vale più"**: rifai i passi 5 e 6.
- **"Hai raggiunto il limite del tuo piano"**: domande e consigli consumano lo stesso abbonamento della chat.
- **Server spento in Perf**: guarda i Logs del contenitore.

## Provarlo senza Umbrel

`node umbrel/coach.test.mjs` controlla quando partono i consigli. `node umbrel/prova.mjs` fa due domande vere a Claude
contro una Life finta, e dice quanto ci mette.
