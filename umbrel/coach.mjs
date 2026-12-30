// Claude come coach di Perf, sul tuo server sempre acceso.
// Guarda le domande scritte in Perf e i dati nuovi, fa rispondere Claude Code con il tuo
// abbonamento e scrive il testo dove Perf lo legge. Non apre porte: parla solo verso fuori.
import { spawn } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';
import * as L from './letture.mjs';

const E = process.env;
const MODELLO = E.MODELLO || 'opus', RISERVA = 'sonnet';
const LIFE = E.LIFE_MCP_URL ?? '';
const CASA = E.CARTELLA ?? '/dati';
const FUSO = 'Europe/Rome';
const CHIAVI = { domande: 'perf_domande', risposte: 'perf_claude', letture: 'perf_letture', piano: 'perf_piano', memoria: 'perf_memoria', lavori: 'perf_lavori', momenti: 'perf_momenti' };

// Quello che Claude può leggere sempre, e quello che può cambiare solo se glielo chiedi in chat.
const LETTURA = ['moduli', 'training_stato', 'corse', 'elenca_eventi', 'spazi_liberi', 'riepilogo_settimana', 'pasti_coach', 'elenca_task', 'rank_stato'];
const SCRITTURA = ['modifica_seduta', 'sposta_seduta', 'pianifica_pasti', 'registra_pasto'];
const strumenti = (nomi) => nomi.map((n) => `mcp__life__${n}`).join(',');

const RICORDARE = `In fondo alla risposta puoi aggiungere righe che lui non vede come testo, una per riga, solo quando servono:
BOTTONE: una risposta pronta da toccare, scritta come la direbbe lui, chiara anche da sola e al massimo otto parole (per esempio: Sposta la lunga a lunedì). Mettine da due a quattro ogni volta che proponi di cambiare qualcosa, che gli fai una domanda o che lo fai scegliere fra più strade, compresa quella di lasciare tutto com'è. Se tocca un bottone che chiede un cambio, è una richiesta chiara: fallo. Nessun bottone se non c'è niente da decidere.
IMPEGNO: AAAA-MM-GG e poche parole, ogni volta che dice che cosa farà o non farà in un giorno preciso dei prossimi (una gita, una gara, un viaggio, un giorno senza tempo), con l'ora se la dice. Se cambia idea, DIMENTICA quello vecchio e scrivi quello nuovo.
OBIETTIVO: {"obiettivo": "massa" | "mantenimento" | "deficit", "kcal": media al giorno, "proteine": grammi, "peso": chili da raggiungere, "entro": "AAAA-MM-GG", "pari": calorie per restare in pari}, su una riga sola e solo quando ha deciso l'obiettivo della dieta e i numeri: cambia subito quello vero. peso, entro e pari servono solo per il deficit. Nella risposta di' i numeri nuovi. Se manca un numero proponilo e aspetta il suo sì.
Se in quello che scrive c'è qualcosa che varrà ancora fra un mese e che non sai già (obiettivo, infortunio, orari, preferenza, che cosa funziona con lui), aggiungi RICORDA: e una frase breve. Se ti chiede di dimenticare una cosa, aggiungi DIMENTICA: e l'id.`;

const dice = (...a) => console.log(new Date().toISOString(), ...a);
// Gli errori di rete contengono l'indirizzo, e l'indirizzo di Life è un segreto.
const pulisci = (t) => (LIFE ? String(t).replaceAll(LIFE, '[life]') : String(t));
const aspetta = (ms) => new Promise((r) => setTimeout(r, ms));

export function adesso(d = new Date()) {
  const p = Object.fromEntries(new Intl.DateTimeFormat('en-CA', { timeZone: FUSO, year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', hourCycle: 'h23' }).formatToParts(d).map((x) => [x.type, x.value]));
  return { giorno: `${p.year}-${p.month}-${p.day}`, ora: Number(p.hour) + Number(p.minute) / 60, testo: `${p.hour}:${p.minute}` };
}

// ─── Life ───────────────────────────────────────────────────────────────────

let conta = 0;
async function life(nome, argomenti) {
  const r = await fetch(LIFE, {
    method: 'POST', signal: AbortSignal.timeout(25_000),
    headers: { 'Content-Type': 'application/json', Accept: 'application/json, text/event-stream' },
    body: JSON.stringify({ jsonrpc: '2.0', id: ++conta, method: 'tools/call', params: { name: nome, arguments: argomenti } }),
  });
  if (!r.ok) throw new Error(`Life risponde ${r.status}`);
  const j = await r.json();
  if (j.error) throw new Error(j.error.message);
  if (j.result?.isError) throw new Error(j.result.content?.[0]?.text ?? 'Errore di Life');
  const dati = j.result?.structuredContent ?? JSON.parse(j.result?.content?.[0]?.text ?? '{}');
  if (dati?.errore) throw new Error(dati.errore);
  return dati;
}

const leggi = async (chiave) => (await life('scrivi_config_modulo', { modulo: 'allenamenti', chiave })).valore ?? {};

const scrivi = (chiave, valore) => life('scrivi_config_modulo', { modulo: 'allenamenti', chiave, valore: structuredClone(valore) });

const stato = { chat: [], ricordi: [], impegni: [], vivo: 0 };
/** Le analisi delle pagine, per giorno, e il controllo del piano. */
let letture = { giorni: {}, sedute: {}, allenamenti: {}, domande: [], prima: {}, quando: 0, scrive: 0 };
let piano = {};
/** Quello che chiede da un tasto: stime dei pasti, idee, sedute nuove. Con l'esito, finché serve. */
let lavori = {};
let coda = Promise.resolve();
/** Una scrittura alla volta: l'ultima vince, e nessuna ne scavalca un'altra. */
function pubblica() {
  coda = coda.catch(() => {}).then(() => {
    stato.vivo = Date.now();
    stato.chat = stato.chat.slice(-20);
    stato.ricordi = stato.ricordi.slice(-60);
    stato.impegni = stato.impegni.filter((x) => x.data >= L.piu(adesso().giorno, -1)).slice(-30);
    return scrivi(CHIAVI.risposte, stato);
  });
  return coda;
}

// ─── Claude ─────────────────────────────────────────────────────────────────

let finoA = 0;
/** Il modello migliore finché il piano lo permette. Quando il suo limite finisce si passa all'altro per un'ora, senza fermarsi. */
export async function claude(cosa) {
  if (MODELLO === RISERVA || Date.now() < finoA) return gira(cosa, RISERVA);
  try { return await gira(cosa, MODELLO); } catch (e) {
    // "time limit" in un errore di accesso non è il limite del piano: cambiare modello non serve.
    if (/log ?in|authenticat|oauth/i.test(e.message) || !/limit|429|quota/i.test(e.message)) throw e;
    dice(`Limite di ${MODELLO}: per un'ora uso ${RISERVA}`);
    finoA = Date.now() + 3600_000;
    return gira(cosa, RISERVA);
  }
}

/** Fa girare Claude Code una volta. `pezzo` riceve il testo mentre arriva. */
function gira({ testo, strumentiOk, riprendi, pezzo, impegno, minuti = 3 }, modello) {
  const argomenti = [
    '-p', '--output-format', 'stream-json', '--verbose', '--include-partial-messages',
    '--model', modello, '--effort', impegno || E.IMPEGNO || 'medium', '--max-turns', '16',
    '--tools', '', '--allowedTools', strumentiOk, '--permission-mode', 'dontAsk',
    '--mcp-config', join(CASA, 'mcp.json'), '--strict-mcp-config', '--setting-sources', '', '--disable-slash-commands',
    '--system-prompt-file', join(CASA, 'regole.txt'),
  ];
  if (riprendi) argomenti.push('--resume', riprendi);
  return new Promise((si, no) => {
    const p = spawn(E.CLAUDE_BIN || 'claude', argomenti, { cwd: CASA, stdio: ['pipe', 'pipe', 'pipe'], shell: E.CLAUDE_SHELL === 'si' });
    const limite = setTimeout(() => p.kill('SIGTERM'), minuti * 60_000);
    let resto = '', guai = '', scritto = '', esito = null;
    const usati = new Set();
    p.on('error', (e) => { clearTimeout(limite); no(e); });
    p.stderr.on('data', (d) => { guai = (guai + d).slice(-2000); });
    p.stdout.setEncoding('utf8');
    p.stdout.on('data', (d) => {
      resto += d;
      const righe = resto.split('\n');
      resto = righe.pop();
      for (const riga of righe) {
        let m;
        try { m = JSON.parse(riga); } catch { continue; }
        const ev = m.type === 'stream_event' ? m.event : null;
        // Prima di uno strumento Claude può dire "controllo": conta solo l'ultimo messaggio.
        if (ev?.type === 'message_start') scritto = '';
        if (ev?.delta?.type === 'text_delta') { scritto += ev.delta.text; pezzo?.(scritto); }
        if (m.type === 'assistant') for (const x of m.message?.content ?? []) if (x.type === 'tool_use') usati.add(String(x.name).replace('mcp__life__', ''));
        if (m.type === 'result') esito = m;
      }
    });
    p.on('close', (codice) => {
      clearTimeout(limite);
      const finale = String(esito?.result ?? '').trim();
      if (esito && !esito.is_error && finale) return si({ testo: finale, sessione: esito.session_id, usati });
      no(new Error(finale || guai.trim() || `Claude si è fermato (${codice})`));
    });
    p.stdin.on('error', () => {});
    p.stdin.end(testo);
  });
}

/** Che cosa dire in Perf quando Claude non risponde. */
export function spiega(e) {
  const t = String(e?.message ?? e);
  if (/log ?in|authenticat|401|oauth|token/i.test(t)) return "Sul server l'accesso a Claude non vale più. Va rifatto il token e messo nelle impostazioni del servizio.";
  if (/limit|429|quota/i.test(t)) return "Hai raggiunto il limite del tuo piano Claude. Riprova quando si azzera.";
  return 'Claude non ha risposto. Riprova tra un minuto.';
}

let sessione = null, ultimaDomanda = 0;
/** Quando il piano o i programmi sono cambiati da qui: le pagine vanno riscritte e le proposte vecchie non valgono più. */
let cambiato = 0;

/** Il piano è cambiato in chat: quello che Ricalibra proponeva prima non si può più applicare. */
async function superaProposte() {
  if (!piano.modifiche?.some((x) => !x.fatta)) return;
  piano = { ...piano, modifiche: piano.modifiche.filter((x) => x.fatta), superato: Date.now() };
  await scrivi(CHIAVI.piano, piano);
}

/** Le ultime cose dette in chat. Servono dopo un riavvio, e a chi scrive le pagine. */
function discorso(senza) {
  const righe = stato.chat.filter((x) => x.id !== senza && x.fatto && !x.errore && Date.now() - x.quando < 48 * 3600_000).slice(-8).map((x) => {
    const q = adesso(new Date(x.quando));
    return `${q.giorno} ${q.testo}${x.domanda ? ` LUI: ${x.domanda.slice(0, 500)}` : ''} TU: ${x.testo.slice(0, 500)}`;
  });
  return righe.length ? `Le vostre ultime conversazioni, dalla più vecchia:\n${righe.join('\n')}\n\n` : '';
}

const programmi = () => (stato.impegni.length ? `Che cosa ti ha detto dei prossimi giorni (vale più del piano e del calendario):\n${stato.impegni.map((x) => `[${x.id}] ${x.data} ${x.testo}`).join('\n')}\n\n` : '');

async function rispondi(d) {
  const voce = { id: d.id, domanda: String(d.testo).slice(0, 1000), testo: '', quando: Date.now(), fatto: false };
  stato.chat = [...stato.chat.filter((x) => x.id !== d.id), voce];
  // Dopo due ore è un'altra conversazione, con i dati riletti.
  if (Date.now() - ultimaDomanda > 2 * 3600_000 || d.nuova) sessione = null;
  const nuovi = diAdesso(ultimaDomanda);
  ultimaDomanda = Date.now();
  let ultimo = 0;
  const mostra = (t) => L.memoria(t).testo;
  const fai = async (riprendi) => claude({
    strumentiOk: strumenti([...LETTURA, ...SCRITTURA]), riprendi,
    testo: riprendi ? `Sono le ${adesso().testo} del ${adesso().giorno}. ${programmi()}${nuovi}(Valgono ancora le righe BOTTONE, IMPEGNO, OBIETTIVO, RICORDA e DIMENTICA.)\n${d.testo}` : `${await contesto(21, d.id)}\n\n${inPagina()}${diAdesso(0)}\n${L.IN_CHAT}\n${RICORDARE}\n\nLa domanda, scritta adesso in Perf:\n${d.testo}`,
    pezzo: (t) => {
      voce.testo = mostra(t);
      if (Date.now() - ultimo < 2500) return;
      ultimo = Date.now();
      pubblica().catch(() => {});
    },
  });
  try {
    const r = await fai(sessione).catch((e) => { if (!sessione) throw e; sessione = null; return fai(null); });
    sessione = r.sessione;
    const m = L.memoria(r.testo);
    voce.testo = m.testo || 'Fatto.';
    stato.ricordi = stato.ricordi.filter((x) => !m.dimentica.includes(x.id));
    if (m.bottoni.length) voce.scelte = m.bottoni;
    stato.impegni = stato.impegni.filter((x) => !m.dimentica.includes(x.id) && !m.impegni.some((y) => y.data === x.data && y.testo === x.testo));
    stato.impegni.push(...m.impegni.map((x, i) => ({ id: `i${Date.now().toString(36)}${i}`, ...x, quando: Date.now() })));
    const dieta = m.obiettivo ? await cambiaDieta(m.obiettivo) : null;
    if (dieta === false) voce.testo += '\n\nL\'obiettivo della dieta però non è cambiato: Life non ha accettato i numeri. Riprova.';
    if (dieta || m.impegni.length || SCRITTURA.some((x) => r.usati.has(x))) {
      cambiato = Date.now();
      await superaProposte().catch((e) => dice('Proposte non tolte:', pulisci(e.message)));
    }
    stato.ricordi.push(...m.ricorda.map((testo, i) => ({ id: `r${Date.now().toString(36)}${i}`, testo, quando: Date.now() })));
  } catch (e) {
    dice('Domanda non riuscita:', pulisci(e.message));
    voce.testo = spiega(e);
    voce.errore = true;
  }
  voce.fatto = true;
  voce.quando = Date.now();
  await pubblica();
}

/** Scrive l'obiettivo della dieta nel profilo dei pasti, e solo quello. */
async function cambiaDieta(riga) {
  try {
    const profilo = { modulo: 'pasti', chiave: 'profilo' };
    const prima = (await life('scrivi_config_modulo', profilo)).valore?.coach ?? {};
    const coach = L.obiettivo(riga, prima, adesso().giorno);
    if (!coach) return false;
    await life('scrivi_config_modulo', { ...profilo, patch: { coach } });
    dice('Dieta:', coach.obiettivo);
    return true;
  } catch (e) {
    dice('Dieta non cambiata:', pulisci(e.message));
    return false;
  }
}

async function datiPerf() { return (await life('moduli', { modulo: 'perf' })).perf ?? {}; }

let ricordo = { quando: 0, testo: '' };
/** Quello che Claude sa di chi scrive: il profilo che ha scritto lui e i ricordi delle conversazioni. */
async function conosce() {
  if (Date.now() - ricordo.quando > 5 * 60_000) {
    const m = await leggi(CHIAVI.memoria).catch(() => null);
    if (m) {
      ricordo = { quando: Date.now(), testo: String(m.testo ?? '').slice(0, 12_000) };
      const via = Array.isArray(m.dimentica) ? m.dimentica : [];
      stato.ricordi = stato.ricordi.filter((x) => !via.includes(x.id));
    }
  }
  const righe = stato.ricordi.map((x) => `[${x.id}] ${x.testo}`).join('\n');
  return ricordo.testo || righe ? `Quello che sai di lui:\n${[ricordo.testo, righe].filter(Boolean).join('\n')}\n\n` : '';
}

/** Quello che oggi legge già nelle pagine: in chat non va né contraddetto né ripetuto. */
function inPagina() {
  const g = letture.giorni[adesso().giorno];
  if (!g?.linea) return '';
  return `La linea di oggi, che lui vede già in Perf: ${JSON.stringify(g.linea)}\nResta su questa, salvo che quello che ti dice adesso la cambi. Le altre pagine di oggi dicono: ${JSON.stringify(Object.fromEntries(Object.entries(g.pagine).filter(([k]) => k !== 'oggi').map(([k, v]) => [k, v.breve])))}\n`;
}

/** Quello che gli sta dicendo l'app in questo momento: spesso è lì che risponde. */
function diAdesso(dopo) {
  const m = letture.giorni[adesso().giorno]?.momenti?.[L.momento(adesso().ora)];
  return m && m.quando > dopo ? `In questo momento in Perf legge: ${m.titolo}. ${m.testo} ${m.fare}\n` : '';
}

/** I dati di Perf già dentro la domanda: a Claude serve un giro di meno. */
async function contesto(giorni = 21, senza) {
  const p = await datiPerf();
  const corto = { ...p, ultimi_giorni: (p.ultimi_giorni ?? []).slice(0, giorni), allenamenti: (p.allenamenti ?? []).slice(0, Math.ceil(giorni / 2)), diario: (p.diario ?? []).slice(0, Math.ceil(giorni / 2)) };
  const a = adesso();
  return `${await conosce()}${programmi()}${discorso(senza)}Oggi è ${a.giorno}, sono le ${a.testo}. Questi sono i dati di Perf appena letti (gli stessi di moduli, voce perf):\n${JSON.stringify(corto)}`;
}

// ─── Le analisi di ogni pagina ──────────────────────────────────────────────

const facoltativo = (nome, argomenti) => life(nome, argomenti).catch((e) => { dice(nome, 'saltato:', pulisci(e.message)); return null; });
const perPagine = () => ({ impegno: E.IMPEGNO_ANALISI || 'medium', minuti: 6, strumentiOk: strumenti(LETTURA) });
/** I lavori brevi: ragiona meno, risponde prima. */
const BREVE = { impegno: 'low', minuti: 3 };

/** Una risposta fatta di dati. Se torna storta, o con parole che non si capiscono, si riprova una volta sola dicendo perché. */
async function inDati(testo, controlla, come = {}) {
  for (let i = 0, guaio = ''; ; i++) {
    const r = await claude({ ...perPagine(), ...come, testo: guaio ? `${testo}\n\nLa risposta di prima non andava: ${guaio}. Riscrivila intera.` : testo });
    try {
      const esito = controlla(L.estrai(r.testo)), sigla = L.gergo(esito);
      if (sigla && !i) throw new Error(`hai usato "${sigla}", che lui non capisce`);
      return esito;
    } catch (e) { if (i) throw e; guaio = e.message; dice('Risposta da rifare:', guaio); }
  }
}

/** Calendario, compiti, piano e pasti: quello che sta fuori dal corpo. */
async function vita(a, prima, dopo) {
  const [eventi, compiti, training, pasti, mobilita, menu] = await Promise.all([
    facoltativo('elenca_eventi', { da: a.giorno, a: L.piu(a.giorno, 7) }), facoltativo('elenca_task', { da: a.giorno, a: L.piu(a.giorno, 3), limite: 40 }),
    facoltativo('training_stato', { da: L.piu(a.giorno, -prima), a: L.piu(a.giorno, dopo) }), facoltativo('moduli', { modulo: 'pasti' }), facoltativo('moduli', { modulo: 'mobilita' }), facoltativo('pasti_coach', { giorni: 3 }),
  ]);
  return { eventi: eventi?.eventi, compiti: compiti?.task ?? compiti, training, pasti: { oggi: pasti?.pasti, coach: menu }, mobilita: mobilita?.mobilita };
}

let guardataVita = 0, ultimaRichiesta = 0, pausa = 0;
/** Prima la linea del giorno, una sola. Poi le pagine, che la devono rispettare. Senza fatti nuovi non si scrive niente. */
async function analizza(richiesta) {
  const a = adesso(), perf = await datiPerf();
  const chiesta = Boolean(richiesta && richiesta > ultimaRichiesta && Date.now() - richiesta < 15 * 60_000);
  if (chiesta) ultimaRichiesta = richiesta;
  if (perf.oggi?.data !== a.giorno) return;
  const prima = letture.prima?.versione ? letture.prima : null;
  const orario = { ora: a.ora, adesso: Date.now(), chiesta };
  const guarda = (v) => { const f = L.fotografia(perf, v, stato.impegni, a); return { f, nuovi: L.fatti(prima, f) }; };
  let v = null, { f, nuovi } = guarda(null);
  // Il calendario si riguarda ogni venti minuti: ogni lettura di Life ha un costo.
  if (chiesta || L.daRifare(prima, nuovi, orario) || Date.now() - guardataVita > 20 * 60_000) {
    guardataVita = Date.now();
    v = await vita(a, 10, 10);
    ({ f, nuovi } = guarda(v));
  }
  const conta = prima?.giorno === a.giorno ? prima : { ...prima, oggi: 0 };
  if (!v || !L.daRifare(conta, nuovi, orario)) {
    // A dati uguali, parole uguali: si risponde solo che è già tutto aggiornato.
    if (chiesta) { letture.quando = Date.now(); letture.errore = null; await scrivi(CHIAVI.letture, letture); }
    // Un fatto nuovo che aspetta il suo turno riscriverà tutto: fino ad allora non si aggiunge altro.
    return nuovi.length ? undefined : aggiorna(a, perf, v);
  }

  dice('Fatti nuovi:', nuovi.length);
  letture.scrive = Date.now();
  letture.errore = null;
  await scrivi(CHIAVI.letture, letture);
  const giorno = (letture.giorni[a.giorno] ??= { pagine: {}, misure: {} });
  const daCapo = prima?.versione !== L.VERSIONE;
  const letto = /^\d\d:\d\d$/.test(perf.oggi.stasera?.a_letto_entro ?? '') ? perf.oggi.stasera.a_letto_entro : null;
  const testa = `${await contesto(60)}\n\nCalendario, compiti, piano di allenamento, pasti e mobilità, letti da Life:\n${JSON.stringify(v)}\n\n`;
  const sedute2 = { oggi: del(v, a.giorno), domani: del(v, L.piu(a.giorno, 1)) };
  const rifiutata = letture.proposta?.giorno === a.giorno && letture.proposta.rifiutata ? letture.proposta.modifiche[0] : null;
  try {
    const r = await inDati(testa + L.chiediLinea({ fatti: nuovi, letto, rifiutata, prima: daCapo ? null : giorno.linea, ieri: daCapo ? null : letture.giorni[L.piu(a.giorno, -1)]?.linea, sedute: sedute2 }), (j) => L.linea(j, letto, v.training?.piano, a.giorno));
    giorno.linea = { ...r.linea, quando: Date.now() };
    giorno.pagine.oggi = { ...r.pagina, cambiato: r.linea.cambiato };
    letture.domande = r.domande;
    if (!rifiutata) letture.proposta = r.modifica ? { id: `p${Date.now().toString(36)}`, giorno: a.giorno, quando: Date.now(), modifiche: [{ id: 'm1', ...r.modifica }] } : null;
    giorno.quando = letture.quando = Date.now();
    await scrivi(CHIAVI.letture, letture);
  } catch (e) {
    // Senza la linea le pagine andrebbero ognuna per conto suo: meglio quelle di prima, e si riprova più tardi.
    dice('Linea non riuscita:', pulisci(e.message));
    pausa = Date.now() + 30 * 60_000;
    letture.scrive = 0;
    letture.errore = spiega(e);
    letture.quando = Date.now();
    await scrivi(CHIAVI.letture, letture);
    return;
  }
  await scriviMomenti(a, testa, L.restano(a.ora), { letto, sedute: sedute2, dati: L.inNumero(perf.oggi.calcolato_alle) });

  const piano7 = (v.training?.piano ?? []).filter((x) => x.data >= a.giorno && x.data <= L.piu(a.giorno, 7) && x.stato === 'da fare').slice(0, 6);
  // Quella di oggi segue la linea; le altre si riscrivono solo se la seduta è cambiata.
  const sedute = piano7.filter((x) => daCapo || x.data === a.giorno || letture.sedute[x.id]?.firma !== L.firma(x)).map((x) => ({ id: x.id, data: x.data, titolo: x.titolo }));
  const allenamenti = (perf.allenamenti ?? []).filter((x) => x.data >= L.piu(a.giorno, -7) && Number(x.minuti) >= 5).map((x) => `${x.data} ${x.ora}`).filter((k) => daCapo || !letture.allenamenti[k]).slice(0, 4);
  const scritte = (nomi) => (daCapo ? null : Object.fromEntries(nomi.filter((n) => giorno.pagine[n]).map((n) => [n, giorno.pagine[n]])));
  const cambia = (nomi, nuove) => { for (const n of nomi) delete giorno.pagine[n]; Object.assign(giorno.pagine, nuove); };
  const lavori = {
    async salute() {
      const r = await inDati(testa + L.vincolo(giorno.linea, scritte(L.SALUTE)) + L.chiediSalute, (j) => L.salute(j, letto));
      cambia(L.SALUTE, r.pagine);
      giorno.misure = r.misure;
      giorno.abitudini = r.abitudini;
    },
    async allenamento() {
      const r = await inDati(testa + L.vincolo(giorno.linea, scritte(L.ALLENAMENTO)) + L.chiediAllenamento({ sedute, allenamenti }), (j) => L.allenamento(j, { sedute, allenamenti }, letto));
      cambia(L.ALLENAMENTO, r.pagine);
      Object.assign(letture.allenamenti, r.allenamenti);
      letture.sedute = Object.fromEntries(piano7.map((x) => [x.id, r.sedute[x.id] ? { ...r.sedute[x.id], firma: L.firma(x) } : letture.sedute[x.id]]).filter(([, y]) => y));
    },
  };
  // Insieme, ma ognuna si vede appena è pronta.
  const esiti = await Promise.allSettled((daCapo ? ['salute', 'allenamento'] : L.quali(nuovi)).map(async (q) => {
    await lavori[q]();
    letture.quando = Date.now();
    await scrivi(CHIAVI.letture, letture);
  }));
  const guasti = esiti.filter((x) => x.status === 'rejected').map((x) => x.reason);
  for (const g of guasti) dice('Analisi non riuscita:', pulisci(g.message));
  const ultimi = (o, n) => Object.fromEntries(Object.entries(o).sort(([x], [y]) => x.localeCompare(y)).slice(-n));
  letture.giorni = ultimi(letture.giorni, 5);
  letture.allenamenti = ultimi(letture.allenamenti, 25);
  letture.scrive = 0;
  letture.errore = guasti.length ? spiega(guasti[0]) : null;
  // La linea c'è: le pagine mancate si rifanno al prossimo fatto nuovo, non ogni tre minuti.
  const vecchia = f.letta ? {} : { piano: prima?.piano ?? [], eventi: prima?.eventi ?? [], detti: prima?.detti ?? [] };
  letture.prima = { ...f, ...vecchia, dieta: f.dieta ?? prima?.dieta ?? null, mangiato: f.mangiato ?? (prima?.giorno === f.giorno ? prima.mangiato : null) ?? null, quando: Date.now(), oggi: (conta.oggi ?? 0) + 1 };
  await scrivi(CHIAVI.letture, letture);
}

const del = (v, data) => (v.training?.piano ?? []).filter((x) => x.data === data).map(({ id, ora, titolo, minuti, km, stato: come }) => ({ id, ora, titolo, minuti, km, stato: come }));

/** I momenti della giornata: tutti insieme dopo la linea, così Perf può programmare gli avvisi, poi uno alla volta con i dati freschi. */
async function scriviMomenti(a, testa, quali, { letto, sedute, dati }, come) {
  const giorno = letture.giorni[a.giorno];
  if (!giorno?.linea || !quali.length) return;
  const gia = Object.fromEntries(Object.entries(giorno.momenti ?? {}).filter(([k]) => !quali.includes(k)));
  try {
    const r = await inDati(testa + L.chiediMomenti({ quali, linea: giorno.linea, gia, letto, sedute }), (j) => L.momenti(j, quali, letto), come);
    const quando = Date.now();
    giorno.momenti = { ...giorno.momenti, ...Object.fromEntries(Object.entries(r.momenti).map(([k, m]) => [k, { ...m, quando, dati }])) };
    // Una frase già scritta resta, se quella nuova è vuota.
    giorno.avvisi = { ...giorno.avvisi, ...Object.fromEntries(Object.entries(r.avvisi).filter(([, t]) => t)) };
    letture.quando = quando;
    await scrivi(CHIAVI.letture, letture);
    // Life si apre di continuo: le basta questa riga piccola, non tutte le analisi.
    await scrivi(CHIAVI.momenti, { giorno: a.giorno, quando, momenti: Object.fromEntries(Object.entries(giorno.momenti).map(([k, m]) => [k, { vita: m.vita }])) });
  } catch (e) { dice('Momenti non riusciti:', pulisci(e.message)); rimanda = Date.now() + 30 * 60_000; }
}

let rimanda = 0;
/** A giornata ferma: il momento che è cominciato si riscrive con i dati di adesso, e la settimana finita si racconta. */
async function aggiorna(a, perf, v) {
  const giorno = letture.giorni[a.giorno], m = L.momento(a.ora);
  if (!giorno?.linea || Date.now() < rimanda) return;
  const letto = /^\d\d:\d\d$/.test(perf.oggi.stasera?.a_letto_entro ?? '') ? perf.oggi.stasera.a_letto_entro : null;
  const testaDi = async (giorni, w) => `${await contesto(giorni)}\n\nCalendario, compiti, piano di allenamento, pasti e mobilità, letti da Life:\n${JSON.stringify(w)}\n\n`;
  const dati = L.inNumero(perf.oggi.calcolato_alle);
  if (m && L.superato(m, giorno.momenti?.[m], dati, (ms) => adesso(new Date(ms)).ora)) {
    dice('Momento:', m);
    const w = v ?? await vita(a, 3, 2);
    await scriviMomenti(a, await testaDi(7, w), [m], { letto, sedute: { oggi: del(w, a.giorno), domani: del(w, L.piu(a.giorno, 1)) }, dati }, BREVE);
  }
  const s = L.finita(a);
  if (a.ora >= 7 && letture.settimana?.al !== s.al && Date.now() >= rimanda) {
    dice('Resoconto della settimana');
    try {
      const r = await inDati(await testaDi(60, await vita(a, 21, 8)) + L.chiediSettimana(s), (j) => L.settimana(j));
      letture.settimana = { ...s, ...r, quando: Date.now() };
      letture.quando = Date.now();
      await scrivi(CHIAVI.letture, letture);
    } catch (e) { dice('Settimana non riuscita:', pulisci(e.message)); rimanda = Date.now() + 60 * 60_000; }
  }
}

// ─── Quello che chiede da un tasto ─────────────────────────────────────────

const pubblicaLavori = () => {
  lavori = Object.fromEntries(Object.entries(lavori).sort(([, x], [, y]) => x.quando - y.quando).slice(-12));
  return scrivi(CHIAVI.lavori, lavori);
};

async function lavora(d) {
  dice('Lavoro:', d.tipo);
  lavori[d.id] = { tipo: d.tipo, quando: Date.now(), fatto: false };
  await pubblicaLavori();
  try {
    const a = adesso(), corto = (x, n) => String(x ?? '').slice(0, n), tipo = L.LAVORI[d.tipo];
    const chiesto = { id: d.id, testo: corto(d.testo, 600), fascia: corto(d.fascia, 20), genere: corto(d.genere, 20), minuti: Math.min(240, Math.max(10, Number(d.minuti) || 40)), data: /^\d{4}-\d{2}-\d{2}$/.test(d.data ?? '') && d.data >= a.giorno ? d.data : a.giorno, ora: /^\d\d:\d\d$/.test(d.ora ?? '') ? d.ora : null };
    if (d.tipo === 'menu') chiesto.giorni = (Array.isArray(d.giorni) ? d.giorni : []).filter((g) => /^\d{4}-\d{2}-\d{2}$/.test(g?.data ?? '') && Array.isArray(g.fasce)).slice(0, 7).map((g) => ({ data: g.data, fasce: g.fasce.map((x) => corto(x, 12)), kcal: Number(g.kcal) || 0, p: Number(g.p) || 0, c: Number(g.c) || 0, g: Number(g.g) || 0 }));
    const v = d.tipo === 'seduta' ? await vita(a, 10, 7) : { pasti: { oggi: (await facoltativo('moduli', { modulo: 'pasti' }))?.pasti, coach: await facoltativo('pasti_coach', { giorni: d.tipo === 'menu' ? 8 : 2 }) } };
    const r = await inDati(`${await contesto(d.tipo === 'seduta' ? 21 : 2)}\n\nLetti da Life:\n${JSON.stringify(v)}\n\n${tipo.chiedi(chiesto)}`, (j) => tipo.leggi(j, chiesto), d.tipo === 'seduta' || d.tipo === 'menu' ? {} : BREVE);
    lavori[d.id] = { tipo: d.tipo, quando: Date.now(), fatto: true, ...r };
  } catch (e) {
    dice('Lavoro non riuscito:', pulisci(e.message));
    lavori[d.id] = { tipo: d.tipo, quando: Date.now(), fatto: true, errore: spiega(e) };
  }
  await pubblicaLavori();
}

// ─── Ricalibra ─────────────────────────────────────────────────────────────

async function controllaPiano({ id, nota }) {
  dice('Ricalibra');
  const inizio = Date.now();
  piano = { id, scrive: inizio, quando: inizio };
  await scrivi(CHIAVI.piano, piano);
  try {
    const a = adesso();
    const [v, liberi, testa] = await Promise.all([vita(a, 21, 24), facoltativo('spazi_liberi', { da: a.giorno, a: L.piu(a.giorno, 10), dalle: '06:30', alle: '22:00', minimo_minuti: 30 }), contesto(30)]);
    if (!v.training) throw new Error('Life non risponde');
    const r = await inDati(`${testa}\n\nCalendario, compiti, piano di allenamento, pasti e mobilità, letti da Life:\n${JSON.stringify(v)}\nSpazi liberi: ${JSON.stringify(liberi)}\n\n${inPagina()}\n${L.chiediPiano({ nota: String(nota ?? '').slice(0, 500) })}`, (j) => L.piano(j, v.training.piano ?? [], a.giorno));
    if (cambiato > inizio) piano = { id, quando: Date.now(), scrive: 0, errore: 'Il piano è cambiato mentre lo guardavo. Ricalibra di nuovo.' };
    else piano = { id, quando: Date.now(), scrive: 0, ...r };
  } catch (e) {
    dice('Ricalibra non riuscito:', pulisci(e.message));
    piano = { id, quando: Date.now(), scrive: 0, errore: spiega(e) };
  }
  await scrivi(CHIAVI.piano, piano);
}

/** Cambia il piano solo con quello che lui ha approvato: una proposta di Ricalibra, quella sulla seduta di oggi, o una seduta nuova. */
async function applica({ id, quali }) {
  if (!Array.isArray(quali)) return;
  const nuova = lavori[id];
  if (nuova?.seduta) {
    if (!quali.length || nuova.nelPiano) return;
    delete nuova.errore;
    try {
      const r = await life('carica_piano', { sedute: [nuova.seduta], perche: 'Chiesta da Perf' });
      if (r.errori?.length) throw new Error(JSON.stringify(r.errori).slice(0, 300));
      nuova.nelPiano = true;
      cambiato = Date.now();
    } catch (e) { nuova.errore = 'Life non ha accettato questa seduta.'; dice('Seduta non creata:', pulisci(e.message)); }
    return pubblicaLavori();
  }
  if (id && id === letture.proposta?.id) {
    // Lasciarla com'è è una risposta: oggi non si ripropone.
    if (quali.length) await esegui(letture.proposta, quali); else letture.proposta.rifiutata = true;
    letture.quando = Date.now();
    return scrivi(CHIAVI.letture, letture);
  }
  if (!id || id !== piano.id || !await esegui(piano, quali)) return;
  piano.applicato = Date.now();
  await scrivi(CHIAVI.piano, piano);
}

async function esegui(proposta, quali) {
  const scelte = (proposta.modifiche ?? []).filter((m) => !m.fatta && quali.includes(m.id));
  if (!scelte.length) return false;
  // La proposta vale per la seduta com'era: se nel frattempo è cambiata non si tocca.
  const giorni = scelte.map((m) => m.prima.data).sort();
  const vere = new Map(((await facoltativo('training_stato', { da: giorni[0], a: giorni.at(-1) }))?.piano ?? []).map((s) => [s.id, s]));
  for (const m of scelte) {
    delete m.errore;
    const s = vere.get(m.seduta);
    if (!s || s.data !== m.prima.data || (s.ora ?? null) !== m.prima.ora || L.frase(s.titolo, 120) !== m.titolo) {
      m.errore = 'Questa seduta nel frattempo è cambiata.';
      continue;
    }
    try {
      const r = await life(...L.comando(m));
      m.fatta = true;
      cambiato = Date.now();
      dice('Piano:', m.azione, r.fatto ? 'fatto' : '');
    } catch (e) {
      m.errore = 'Life non ha accettato questa modifica.';
      dice('Modifica non riuscita:', pulisci(e.message));
    }
  }
  return true;
}

async function avvia() {
  // Senza segreti resta acceso e lo dice: così dalla sua console si può fare "claude setup-token".
  while (E.PROVA !== 'si' && (!LIFE.startsWith('https://') || !E.CLAUDE_CODE_OAUTH_TOKEN)) {
    dice(!LIFE.startsWith('https://') ? "Manca LIFE_MCP_URL, l'indirizzo del connettore Life." : 'Manca CLAUDE_CODE_OAUTH_TOKEN: si ottiene con "claude setup-token".');
    await aspetta(60_000);
  }
  mkdirSync(CASA, { recursive: true });
  writeFileSync(join(CASA, 'mcp.json'), JSON.stringify({ mcpServers: { life: { type: 'http', url: LIFE } } }), { mode: 0o600 });
  writeFileSync(join(CASA, 'regole.txt'), L.REGOLE);

  // Senza lo stato di prima ripeterebbe i consigli di oggi: si parte solo dopo averlo letto.
  for (;;) {
    try {
      const prima = await leggi(CHIAVI.risposte);
      stato.chat = (prima.chat ?? []).map((x) => (x.fatto ? x : { ...x, fatto: true, errore: true, testo: x.testo || 'Il server si è riavviato. Riprova.' }));
      stato.ricordi = prima.ricordi ?? [];
      stato.impegni = prima.impegni ?? [];
      const [lette, ultimo, chiesti] = await Promise.all([leggi(CHIAVI.letture), leggi(CHIAVI.piano), leggi(CHIAVI.lavori)]);
      lavori = Object.fromEntries(Object.entries(chiesti).map(([k, x]) => [k, x.fatto ? x : { ...x, fatto: true, errore: 'Il server si è riavviato. Riprova.' }]));
      letture = { ...letture, ...lette, scrive: 0 };
      piano = ultimo.scrive ? { ...ultimo, scrive: 0, errore: 'Il server si è riavviato. Riprova.' } : ultimo;
      await pubblica();
      break;
    } catch (e) {
      dice('Life non risponde:', pulisci(e.message));
      await aspetta(30_000);
    }
  }
  dice('Pronto');

  let guardati = 0, sfondo = null, controllo = null;
  const inMano = new Set();
  let ultimoCheck = piano.id, ultimaApplica = piano.applicato ?? 0;
  const recente = (ms) => Date.now() - ms < 15 * 60_000;
  for (;;) {
    const a = adesso();
    try {
      const { domande = [], richieste = [], analizza: richiesta, check, applica: approvate } = await leggi(CHIAVI.domande);
      const nuova = domande.find((d) => d?.id && d.testo && !stato.chat.some((x) => x.id === d.id) && Date.now() - d.quando < 15 * 60_000);
      if (nuova) { await rispondi(nuova); continue; }
      for (const d of richieste.filter((x) => x?.id && L.LAVORI[x.tipo] && !lavori[x.id] && !inMano.has(x.id) && recente(x.quando)).slice(0, 2)) {
        ultimaDomanda = Date.now();
        inMano.add(d.id);
        lavora(d).catch((e) => dice('Lavoro saltato:', pulisci(e.message))).finally(() => inMano.delete(d.id));
      }
      // Il piano e le analisi lavorano a parte: una domanda non deve mai aspettarli.
      if (!controllo && check?.id && check.id !== ultimoCheck && recente(check.quando)) {
        ultimoCheck = check.id;
        ultimaDomanda = Date.now();
        controllo = controllaPiano(check).catch((e) => dice('Ricalibra saltato:', pulisci(e.message))).finally(() => { controllo = null; });
      }
      if (!controllo && approvate?.quando > ultimaApplica && recente(approvate.quando)) {
        ultimaApplica = approvate.quando;
        await applica(approvate);
        guardati = 0;
      }
      // Dopo un cambio fatto in chat le pagine si riscrivono, ma a conversazione ferma.
      const mia = cambiato && Date.now() - ultimaDomanda > (E.PROVA === 'si' ? 1000 : 60_000) ? cambiato : 0;
      const ultima = Math.max(richiesta ?? 0, mia);
      const chiesta = ultima > ultimaRichiesta && recente(ultima);
      if (!sfondo && (chiesta || (Date.now() - guardati > 3 * 60_000 && Date.now() > pausa))) {
        guardati = Date.now();
        sfondo = analizza(ultima)
          .catch((e) => dice('Analisi saltata:', pulisci(e.message))).finally(() => { sfondo = null; });
      }
      if (Date.now() - stato.vivo > 10 * 60_000) await pubblica();
    } catch (e) {
      dice('Giro saltato:', pulisci(e.message));
    }
    // Durante una conversazione si guarda spesso; di notte quasi mai.
    const passo = Date.now() - ultimaDomanda < 10 * 60_000 ? 3000 : a.ora < 6 ? 60_000 : 10_000;
    await aspetta(E.PROVA === 'si' ? 300 : passo);
  }
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  for (const s of ['SIGTERM', 'SIGINT']) process.on(s, () => process.exit(0));
  avvia().catch((e) => { console.error(pulisci(e.message)); process.exit(1); });
}
