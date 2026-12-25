import assert from 'node:assert/strict'; import {occasione as o, spiega, adesso} from './coach.mjs';
const g='2026-01-10', p=(x)=>({oggi:{data:g,recupero:50,allenamenti:[],...x}}), a=(ora)=>({giorno:g,ora});
assert.equal(o(p(),[],a(8)).tipo,'mattina'); assert.equal(o(p(),[{id:'mattina-'+g}],a(8)),null);
assert.equal(o(p({recupero:null}),[],a(8)),null); assert.equal(o({oggi:{data:'2026-01-09',recupero:50}},[],a(8)),null);
assert.equal(o(p({allenamenti:[{ora:'18:00',minuti:40,tipo:'Corsa'}]}),[],a(19)).id,'allenamento-2026-01-10-18:00');
assert.equal(o(p({allenamenti:[{ora:'18:00',minuti:4,tipo:'Camminata'}]}),[],a(19)),null);
assert.equal(o(p(),[],a(21)).tipo,'sera'); assert.equal(o(p(),[],a(3)),null); assert.equal(o(undefined,[],a(9)),null);
assert.match(spiega(new Error('usage limit reached')),/limite/); assert.equal(adesso(new Date('2026-01-10T23:30:00Z')).giorno,'2026-01-11'); console.log('ok occasioni');

import * as L from './letture.mjs';
// Le pagine: solo quelle conosciute, testi ripuliti, segni validi.
const pag={titolo:'Bene',breve:'Dormito bene — vai.',sezioni:[{titolo:'Perché',testo:'Una frase. '.repeat(60)},{titolo:'x'},'boh'],fare:'b',punti:[{nome:'Sonno',valore:7.5,segno:'boh'},{nome:'',valore:'1'}]};
const s=L.salute(L.estrai('```json\n'+JSON.stringify({pagine:{oggi:pag,altro:pag,sonno:{breve:''}},misure:{passi:'ok',peso_kg:3},domande:['a','b','c','d']})+'\n```'));
assert.deepEqual(Object.keys(s.pagine),['oggi']); assert.equal(s.pagine.oggi.breve,'Dormito bene, vai.'); assert.deepEqual(s.pagine.oggi.punti,[{nome:'Sonno',valore:'7.5',nota:'',segno:'neutro'}]); assert.equal(s.domande.length,3);
assert.equal(s.pagine.oggi.sezioni.length,1); assert.ok(s.pagine.oggi.sezioni[0].testo.length<=300&&s.pagine.oggi.sezioni[0].testo.endsWith('frase.'));
assert.throws(()=>L.salute({pagine:{}})); assert.throws(()=>L.estrai('niente'));
const al=L.allenamento({pagine:{fitness:pag},sedute:{a:{breve:'x',come:['piano','battito basso'],salti:'y'},z:{breve:'x'}},allenamenti:{'k':pag,'q':pag}},{sedute:[{id:'a'}],allenamenti:['k']});
assert.deepEqual(Object.keys(al.sedute),['a']); assert.equal(al.sedute.a.come,'piano\nbattito basso'); assert.deepEqual(Object.keys(al.allenamenti),['k']);
// Il piano: passa solo quello che si può applicare.
const sed=[{id:'v',data:'2026-01-08',titolo:'Vecchia',stato:'saltata',ora:'18:00'},{id:'f',data:'2026-01-09',titolo:'Fatta',stato:'fatta'},{id:'n',data:'2026-01-12',titolo:'Nuova',stato:'da fare',ora:'10:30'}];
const pp=(m)=>L.piano({sintesi:'ok',modifiche:m,saltate:[{id:'v',scelta:'recupera',testo:'t'},{id:'boh',testo:'t'}],oggi:{testo:'riposo',ora:'99:00'}},sed,g);
let r=pp([{azione:'sposta',seduta:'v',data:'2026-01-11',ora:'09:00'},{azione:'sposta',seduta:'v',data:'2026-01-09'},{azione:'sposta',seduta:'f',data:'2026-01-11'},{azione:'sposta',seduta:'n',data:'2026-01-12',ora:'10:30'},{azione:'togli',seduta:'v'},{azione:'togli',seduta:'n'},{azione:'modifica',seduta:'n',patch:{minuti:20,id:'x',stato:'fatto'}},{azione:'cancella_tutto',seduta:'n'},{azione:'sposta',seduta:'inventata',data:'2026-01-11'}]);
assert.deepEqual(r.modifiche.map(m=>[m.azione,m.seduta]),[['sposta','v'],['togli','n'],['modifica','n']]); assert.deepEqual(r.modifiche[2].patch,{minuti:20}); assert.equal(r.saltate.length,1); assert.equal(r.oggi.ora,null);
assert.deepEqual(L.comando(r.modifiche[0]).slice(0,1),['sposta_seduta']); assert.equal(L.comando(r.modifiche[0])[1].data,'2026-01-11');
// Quando rileggere.
const H=3600_000, ora0=10*H, n={forte:'a',debole:'1',vita:'v'}, q=(prima,nuove,x)=>L.daRifare(prima,nuove,{ora:9,adesso:ora0,...x}).join();
assert.equal(q({},n),'salute,allenamento'); assert.equal(q({...n,quando:0},n),''); assert.equal(q({...n,quando:0},{...n,debole:'2'}),'salute'); assert.equal(q({...n,quando:0},{...n,vita:'w'}),'salute,allenamento');
assert.equal(q({...n,quando:ora0-H},{...n,vita:'w'}),''); assert.equal(q({...n,quando:ora0-H},{...n,forte:'b'}),'salute,allenamento'); assert.equal(q({},n,{ora:3}),''); assert.equal(q({oggi:12},n),''); assert.equal(q({...n,oggi:12},n,{chiesta:true}),'salute,allenamento');
// La memoria.
assert.deepEqual(L.memoria('Va bene.\nRICORDA: corre al mattino\nDIMENTICA: r1'),{testo:'Va bene.',ricorda:['corre al mattino'],dimentica:['r1'],impegni:[],bottoni:[]}); assert.equal(L.memoria('Ti ricorda: niente').ricorda.length,0);
const mm=L.memoria('Quale?\nBOTTONE: Sposta a lunedì\nBOTTONE: Lascia così\nBOTTONE: Lascia così\nIMPEGNO: 2026-01-11 gita alle 10\nIMPEGNO: domani gita');
assert.equal(mm.testo,'Quale?'); assert.deepEqual(mm.bottoni,['Sposta a lunedì','Lascia così']); assert.deepEqual(mm.impegni,[{data:'2026-01-11',testo:'gita alle 10'}]); assert.equal(L.memoria('Quale?\nBOTTO').testo,'Quale?'); assert.equal(L.memoria('Va bene.\nOK').testo,'Va bene.\nOK');
console.log('ok letture, piano e memoria');
