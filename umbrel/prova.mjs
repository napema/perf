// Prova a mano: il servizio vero contro una Life finta con dati inventati. Usa il tuo accesso a Claude Code.
// node umbrel/prova.mjs   (CLAUDE_BIN se claude non è nel percorso)
import http from 'node:http'; import { spawn } from 'node:child_process'; import { mkdtempSync } from 'node:fs'; import { tmpdir } from 'node:os'; import { join } from 'node:path'; import { fileURLToPath } from 'node:url';
import { adesso } from './coach.mjs';
const t0=Date.now(), s=()=>((Date.now()-t0)/1000).toFixed(1); const a=adesso(); const meta={}; const usati=[];
const giorni=[...Array(21)].map((_,i)=>({data:new Date(Date.now()-i*864e5).toISOString().slice(0,10),recupero:60+i%20,sonno:75,ore_sonno:7.1,battito_riposo:50+i%4}));
const perf={modulo:'Perf',oggi:{data:a.giorno,calcolato_alle:a.testo,recupero:41,sonno:58,sforzo:22,energia:50,notte:{ore_dormite:5.6,ore_necessarie:8.1},battito_riposo:56,allenamenti:[]},ultimi_giorni:giorni,allenamenti:[],carico:{stato:'Produttivo',rapporto:1.1}};
let sposta=null;
const T={moduli:()=>({perf}),training_stato:()=>({settimana:[{id:'sed-1',data:a.giorno,ora:'17:30',tipo:'corsa',titolo:'Soglia 3x8 min',minuti:48,versione_minima:"2x8', 33 min"}]}),elenca_eventi:()=>({eventi:[{titolo:'Lezione',data:a.giorno,ora_inizio:'09:00',ora_fine:'13:00'}]}),
 sposta_seduta:(x)=>{sposta=x;return{fatto:'Seduta spostata.'}},
 scrivi_config_modulo:(x)=>{if(x.valore===undefined)return{valore:meta[x.chiave]??null};meta[x.chiave]=x.valore;if(!x.valore.chat)return{ok:true};const c=x.valore.chat.at(-1);if(c)console.log(s(),c.id,c.fatto?'FINITA':'parziale',c.testo.length);for(const k of x.valore.consigli)if(!visti.has(k.id)){visti.add(k.id);console.log(s(),'CONSIGLIO',k.id,'\n ',k.testo)}return{ok:true}}};
const visti=new Set();
const nomi=['moduli','training_stato','elenca_eventi','sposta_seduta','scrivi_config_modulo','registra_movimenti'];
http.createServer((q,r)=>{let b='';q.on('data',d=>b+=d).on('end',()=>{if(q.method!=='POST'){r.writeHead(405);return r.end()}const m=JSON.parse(b);if(m.method.startsWith('notif')){r.writeHead(202);return r.end()}
 let o={};if(m.method==='initialize')o={protocolVersion:m.params.protocolVersion,capabilities:{tools:{}},serverInfo:{name:'life',version:'1'}};
 if(m.method==='tools/list')o={tools:nomi.map(name=>({name,description:name==='sposta_seduta'?'Sposta una seduta. Parametri id, data, ora.':name,inputSchema:{type:'object',properties:{id:{type:'string'},data:{type:'string'},ora:{type:'string'},modulo:{type:'string'}}}}))};
 if(m.method==='tools/call'){const n=m.params.name;if(n!=='scrivi_config_modulo')usati.push(n);const v=(T[n]??(()=>({})))(m.params.arguments??{});o={content:[{type:'text',text:JSON.stringify(v)}],structuredContent:v}}
 r.setHeader('Content-Type','application/json');r.end(JSON.stringify({jsonrpc:'2.0',id:m.id,result:o}))})}).listen(8799,'127.0.0.1');
const env=Object.fromEntries(Object.entries(process.env).filter(([k])=>!/^(CLAUDE|ANTHROPIC)/i.test(k)));
const dati=mkdtempSync(join(tmpdir(),'coach-'));
const p=spawn(process.execPath,[fileURLToPath(new URL('./coach.mjs',import.meta.url))],{env:{...env,PROVA:'si',LIFE_MCP_URL:'http://127.0.0.1:8799/x',CARTELLA:dati,CLAUDE_BIN:process.env.CLAUDE_BIN||'claude'},stdio:['ignore','pipe','inherit']});
p.stdout.on('data',d=>process.stdout.write('  [coach] '+d));
const w=ms=>new Promise(r=>setTimeout(r,ms));
async function chiedi(id,testo){meta.perf_domande={domande:[{id,testo,quando:Date.now()}]};const i=Date.now();while(!meta.perf_claude?.chat.find(x=>x.id===id&&x.fatto)){if(Date.now()-i>60000){console.log('SCADUTA');break}await w(200)}const c=meta.perf_claude?.chat.find(x=>x.id===id);console.log(`>>> ${testo}\n<<< (${((Date.now()-i)/1000).toFixed(1)} s${c?.errore?' ERRORE':''}) ${c?.testo}`)}
await w(1500);await chiedi('d1','Come sto oggi e che faccio?');await chiedi('d2','Ok, sposta la soglia a domani alla stessa ora');
console.log('spostata:',JSON.stringify(sposta),'usati:',usati.join());p.kill();process.exit();
