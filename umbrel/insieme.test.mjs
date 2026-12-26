// Il servizio intero contro una Life finta e un Claude finto: niente rete, niente abbonamento.
import assert from 'node:assert/strict'; import http from 'node:http'; import { spawn } from 'node:child_process'; import { mkdtempSync, readFileSync } from 'node:fs'; import { tmpdir } from 'node:os'; import { join } from 'node:path'; import { fileURLToPath } from 'node:url';
import { adesso } from './coach.mjs'; import { piu } from './letture.mjs';

if (process.argv.includes('-p')) {
  // Fa Claude: risponde secondo quello che gli si chiede.
  const t = readFileSync(0, 'utf8'), di = (o) => console.log(JSON.stringify(o)), p = { titolo: 'T', breve: 'Breve.', sezioni: [{ titolo: 'Perché', testo: 'Corta.' }], fare: 'Fai.', punti: [] };
  const testo = t.includes('Scrivi la linea di oggi') ? JSON.stringify({ ...p, scelta: 'riposo', breve: t.includes(`Ti ha detto: ${domani()} gita`) ? 'Domani gita.' : 'Riposa.', fare: 'Oggi niente.', sera: 'Domani si corre.', cambiato: '', domande: ['Che faccio?'] })
    : t.includes('controllo del piano') ? JSON.stringify({ titolo: 'Rimesso in riga', sintesi: 'Sposto una seduta.', oggi: { testo: 'Venti minuti facili.', ora: '18:00', minuti: 20 }, saltate: [{ id: 's1', scelta: 'recupera', testo: 'Conta.' }], modifiche: [{ azione: 'sposta', seduta: 's1', data: domani(), ora: '17:00', dopo: 'domani', perche: 'c’è tempo' }, { azione: 'togli', seduta: 's2', perche: 'troppo' }] })
    : t.includes('Scrivi le pagine di Fitness') ? JSON.stringify({ pagine: { fitness: p, piano: p }, sedute: { s2: { breve: 'Falla piano.', salti: 'Lasciala.' } }, allenamenti: {} })
    : t.includes('Scrivi le pagine della salute') ? JSON.stringify({ pagine: { oggi: p, sonno: t.includes('già decisa') ? p : {} }, misure: { passi: 'Pochi.' } })
    : t.includes('che faccio domani') ? (t.includes(`${domani()} gita alle 10`) && t.includes('LUI: gita domani') ? 'Domani hai la gita.' : 'Domani corri.')
    : t.includes('gita domani') ? `Ok, domani gita.\nIMPEGNO: ${domani()} gita alle 10\nBOTTONE: Sposta la corsa\nBOTTONE: Lascia così`
    : t.includes('La domanda') ? `Ciao. ${t.includes('corre la mattina') ? 'So che corri la mattina.' : ''}\nRICORDA: ha un test a gennaio` : 'Consiglio.';
  if (t.includes('pagine della salute')) await new Promise((r) => setTimeout(r, 1500));
  di({ type: 'stream_event', event: { type: 'message_start' } }); di({ type: 'stream_event', event: { type: 'content_block_delta', delta: { type: 'text_delta', text: testo } } });
  di({ type: 'result', is_error: false, result: testo, session_id: 's' });
  process.exit();
}
function domani() { return piu(adesso().giorno, 1); }

const oggi = adesso().giorno, meta = { perf_memoria: { testo: 'Di solito corre la mattina.' } }, fatti = [];
const T = {
  moduli: () => ({ perf: { oggi: { data: oggi, recupero: 41, sonno: 60, sforzo: 10, allenamenti: [] }, ultimi_giorni: [], allenamenti: [], diario: [] } }),
  training_stato: () => ({ piano: [{ id: 's1', data: piu(oggi, -1), ora: '10:30', titolo: 'Lunga', stato: 'saltata', minuti: 50 }, { id: 's2', data: piu(oggi, 2), ora: '10:30', titolo: 'Facile', stato: 'da fare', minuti: 30 }] }),
  elenca_eventi: () => ({ eventi: [] }), elenca_task: () => ({ task: [] }), spazi_liberi: () => ({ giorni: [] }),
  sposta_seduta: (x) => { fatti.push(['sposta', x.id, x.data]); return { fatto: 'ok' }; }, elimina_seduta: (x) => { fatti.push(['togli', x.id]); return { fatto: 'ok' }; },
  scrivi_config_modulo: (x) => { if (x.valore === undefined) return { valore: meta[x.chiave] ?? null }; meta[x.chiave] = x.valore; return { ok: true }; },
};
const server = http.createServer((q, r) => { let b = ''; q.on('data', (d) => { b += d; }).on('end', () => { const m = JSON.parse(b); r.setHeader('Content-Type', 'application/json'); r.end(JSON.stringify({ id: m.id, result: { structuredContent: T[m.params.name](m.params.arguments ?? {}) } })); }); });
await new Promise((r) => { server.listen(0, '127.0.0.1', r); });
const io = fileURLToPath(import.meta.url);
const casa = mkdtempSync(join(tmpdir(), 'coach-'));
const accendi = () => {
  const p = spawn(process.execPath, [fileURLToPath(new URL('./coach.mjs', import.meta.url))], { env: { ...process.env, PROVA: 'si', LIFE_MCP_URL: `http://127.0.0.1:${server.address().port}/x`, CARTELLA: casa, CLAUDE_BIN: `"${process.execPath}" "${io}"`, CLAUDE_SHELL: 'si' }, stdio: ['ignore', 'pipe', 'inherit'] });
  p.stdout.on('data', (d) => process.stdout.write(`  ${d}`));
  return p;
};
let p = accendi();
const finche = async (nome, f) => { for (let i = 0; i < 150; i++) { if (f()) return; await new Promise((r) => { setTimeout(r, 100); }); } p.kill(); throw new Error(`Mai successo: ${nome}`); };
try {
  await finche('pronto', () => meta.perf_claude);
  const ora = Date.now();
  meta.perf_domande = { domande: [{ id: 'd1', testo: 'Ciao', quando: ora }], analizza: ora };
  await finche('risposta', () => meta.perf_claude.chat.at(-1)?.fatto);
  assert.equal(meta.perf_claude.chat.at(-1).testo, 'Ciao. So che corri la mattina.');
  assert.equal(meta.perf_claude.ricordi.at(-1).testo, 'ha un test a gennaio');
  await finche('analisi', () => meta.perf_letture?.giorni?.[oggi]?.pagine?.oggi && !meta.perf_letture.scrive);
  assert.deepEqual(Object.keys(meta.perf_letture.giorni[oggi].pagine).sort(), ['fitness', 'oggi', 'piano', 'sonno']);
  assert.equal(meta.perf_letture.sedute.s2.salti, 'Lasciala.');
  assert.equal(meta.perf_letture.giorni[oggi].pagine.oggi.fare, 'Oggi niente.'); assert.equal(meta.perf_letture.giorni[oggi].pagine.sonno.fare, '');
  // Un altro "aggiorna" a dati uguali: risponde, ma non cambia una parola.
  const uguali = JSON.stringify([meta.perf_letture.giorni, meta.perf_letture.sedute]), q0 = meta.perf_letture.quando;
  meta.perf_domande = { domande: [], analizza: Date.now() };
  await finche('risposta senza novità', () => meta.perf_letture.quando > q0 && !meta.perf_letture.scrive);
  assert.equal(JSON.stringify([meta.perf_letture.giorni, meta.perf_letture.sedute]), uguali);
  meta.perf_domande = { domande: [], check: { id: 'c1', quando: Date.now() } };
  await finche('piano', () => meta.perf_piano?.sintesi);
  assert.equal(fatti.length, 0, 'Niente cambia senza approvazione');
  meta.perf_domande = { domande: [], applica: { id: 'c1', quali: ['m1'], quando: Date.now() } };
  await finche('applicato', () => meta.perf_piano.applicato);
  assert.deepEqual(fatti, [['sposta', 's1', domani()]]);
  assert.deepEqual(meta.perf_piano.modifiche.map((x) => x.fatta), [true, false]);
  // Un impegno detto in chat: pulsanti, proposte vecchie tolte, pagine riscritte, e resta dopo un riavvio.
  const scritte = meta.perf_letture.quando;
  const chiedi = async (id, testo) => { meta.perf_domande = { domande: [{ id, testo, quando: Date.now() }] }; await finche(testo, () => meta.perf_claude.chat.find((x) => x.id === id)?.fatto); return meta.perf_claude.chat.find((x) => x.id === id); };
  const v = await chiedi('d2', 'gita domani');
  assert.equal(v.testo, 'Ok, domani gita.'); assert.deepEqual(v.scelte, ['Sposta la corsa', 'Lascia così']);
  assert.equal(meta.perf_piano.modifiche.length, 1); assert.ok(meta.perf_piano.superato);
  await finche('pagine riscritte', () => meta.perf_letture.quando > scritte && !meta.perf_letture.scrive);
  assert.equal(meta.perf_letture.giorni[oggi].linea.breve, 'Domani gita.');
  p.kill(); await new Promise((r) => { setTimeout(r, 300); }); p = accendi();
  assert.equal((await chiedi('d3', 'che faccio domani')).testo, 'Domani hai la gita.');
  // Una proposta su una seduta che nel frattempo è cambiata non si applica.
  meta.perf_domande = { domande: [], check: { id: 'c2', quando: Date.now() } };
  await finche('secondo piano', () => meta.perf_piano?.id === 'c2' && meta.perf_piano.sintesi);
  const vecchio = T.training_stato; T.training_stato = () => ({ piano: vecchio().piano.map((s) => ({ ...s, ora: '11:00' })) });
  meta.perf_domande = { domande: [], applica: { id: 'c2', quali: ['m1'], quando: Date.now() } };
  await finche('applicato di nuovo', () => meta.perf_piano.applicato);
  assert.equal(fatti.length, 1); assert.match(meta.perf_piano.modifiche[0].errore, /cambiata/);
  console.log('ok insieme');
} finally { p.kill(); server.close(); }
process.exit();
