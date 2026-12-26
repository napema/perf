import assert from 'node:assert/strict'; import {occasione as o, spiega, adesso} from './coach.mjs';
const g='2026-01-10', p=(x)=>({oggi:{data:g,recupero:50,allenamenti:[],...x}}), a=(ora)=>({giorno:g,ora});
assert.equal(o(p(),[],a(8)).tipo,'mattina'); assert.equal(o(p(),[{id:'mattina-'+g}],a(8)),null);
assert.equal(o(p({recupero:null}),[],a(8)),null); assert.equal(o({oggi:{data:'2026-01-09',recupero:50}},[],a(8)),null);
assert.equal(o(p({allenamenti:[{ora:'18:00',minuti:40,tipo:'Corsa'}]}),[],a(19)).id,'allenamento-2026-01-10-18:00');
assert.equal(o(p({allenamenti:[{ora:'18:00',minuti:4,tipo:'Camminata'}]}),[],a(19)),null);
assert.equal(o(p(),[],a(21)).tipo,'sera'); assert.equal(o(p(),[],a(3)),null); assert.equal(o(undefined,[],a(9)),null);
assert.match(spiega(new Error('usage limit reached')),/limite/); assert.equal(adesso(new Date('2026-01-10T23:30:00Z')).giorno,'2026-01-11'); console.log('ok occasioni');

import * as L from './letture.mjs';
// La linea: una scelta conosciuta, testi ripuliti, una sola ora per andare a letto.
const pag={titolo:'Bene',breve:'Hai dormito bene — vai.',sezioni:[{titolo:'Perché',testo:'Una frase. '.repeat(60)},{titolo:'x'},'boh'],fare:'Corri alle 18:00.',punti:[{nome:'Sonno',valore:7.5,segno:'boh'},{nome:'',valore:'1'}]};
const li=L.linea({...pag,scelta:'riposo',sera:'Domani corri. Vai a letto alle 22:15.',cambiato:'',domande:['a','b','c','d']},'22:40');
assert.equal(li.linea.sera,'Domani corri.'); assert.equal(li.pagina.breve,'Hai dormito bene, vai.'); assert.equal(li.pagina.fare,'Corri alle 18:00.'); assert.equal(li.domande.length,3);
assert.deepEqual(li.pagina.punti,[{nome:'Sonno',valore:'7.5',nota:'',segno:'neutro'}]); assert.equal(li.pagina.sezioni.length,1); assert.ok(li.pagina.sezioni[0].testo.length<=340&&li.pagina.sezioni[0].testo.endsWith('frase.'));
assert.throws(()=>L.linea({...pag,scelta:'boh'})); assert.throws(()=>L.linea({scelta:'riposo'})); assert.throws(()=>L.estrai('niente'));
assert.equal(L.stessaOra('Vai a letto alle 22:40. Mangia.','22:40'),'Vai a letto alle 22:40. Mangia.'); assert.equal(L.stessaOra('Sei andato a letto alle 01:10.','22:40'),'Sei andato a letto alle 01:10.');
assert.equal(L.gergo({x:'Verde al T1'}),'T1'); assert.equal(L.gergo({x:'Tutto bene'}),null);
// Le pagine spiegano: quello che ordinano si perde.
const s=L.salute(L.estrai('```json\n'+JSON.stringify({pagine:{oggi:pag,altro:pag,sonno:pag,stress:{breve:''}},misure:{passi:'ok',peso_kg:3}})+'\n```'));
assert.deepEqual(Object.keys(s.pagine),['sonno']); assert.equal(s.pagine.sonno.fare,''); assert.throws(()=>L.salute({pagine:{}}));
const al=L.allenamento({pagine:{fitness:pag},sedute:{a:{breve:'x',come:['piano','battito basso'],salti:'y'},z:{breve:'x'}},allenamenti:{'k':pag,'q':pag}},{sedute:[{id:'a'}],allenamenti:['k']});
assert.deepEqual(Object.keys(al.sedute),['a']); assert.equal(al.sedute.a.come,'piano\nbattito basso'); assert.deepEqual(Object.keys(al.allenamenti),['k']);
// Il piano: passa solo quello che si può applicare.
const sed=[{id:'v',data:'2026-01-08',titolo:'Vecchia',stato:'saltata',ora:'18:00'},{id:'f',data:'2026-01-09',titolo:'Fatta',stato:'fatta'},{id:'n',data:'2026-01-12',titolo:'Nuova',stato:'da fare',ora:'10:30'}];
const pp=(m)=>L.piano({sintesi:'ok',modifiche:m,saltate:[{id:'v',scelta:'recupera',testo:'t'},{id:'boh',testo:'t'}],oggi:{testo:'riposo',ora:'99:00'}},sed,g);
let r=pp([{azione:'sposta',seduta:'v',data:'2026-01-11',ora:'09:00'},{azione:'sposta',seduta:'v',data:'2026-01-09'},{azione:'sposta',seduta:'f',data:'2026-01-11'},{azione:'sposta',seduta:'n',data:'2026-01-12',ora:'10:30'},{azione:'togli',seduta:'v'},{azione:'togli',seduta:'n'},{azione:'modifica',seduta:'n',patch:{minuti:20,id:'x',stato:'fatto'}},{azione:'cancella_tutto',seduta:'n'},{azione:'sposta',seduta:'inventata',data:'2026-01-11'}]);
assert.deepEqual(r.modifiche.map(m=>[m.azione,m.seduta]),[['sposta','v'],['togli','n'],['modifica','n']]); assert.deepEqual(r.modifiche[2].patch,{minuti:20}); assert.equal(r.saltate.length,1); assert.equal(r.oggi.ora,null);
assert.deepEqual(L.comando(r.modifiche[0]).slice(0,1),['sposta_seduta']); assert.equal(L.comando(r.modifiche[0])[1].data,'2026-01-11');
// Quando rileggere: solo con un fatto nuovo, detto a parole.
const vi=(x=[],e=[])=>({training:{piano:x},eventi:e}), sd={id:'1',data:'2026-01-11',ora:'10:00',titolo:'Lunga',stato:'da fare',minuti:50};
const foto=(o,x,i=[])=>L.fotografia({oggi:{data:g,...o}},x??vi([sd]),i,a(9)), base=foto({notte:{},recupero:50});
assert.deepEqual(L.fatti(base,base),[]); assert.equal(L.fatti(null,base).length,1); assert.equal(L.fatti({...base,giorno:'2026-01-09'},base).length,1);
assert.deepEqual(L.fatti(base,foto({notte:{},recupero:54,sforzo:80})),[]); assert.match(L.fatti(base,foto({notte:{},recupero:70}))[0],/da 50 a 70/);
assert.deepEqual(L.fatti(foto({}),base),['È arrivata la notte.']);
const corso=foto({notte:{},recupero:50,allenamenti:[{ora:'08:00',tipo:'Corsa',minuti:30.2,km:5}]});
assert.match(L.fatti(base,corso)[0],/Corsa, 30 minuti, 5 km/); assert.deepEqual(L.fatti(corso,foto({notte:{},recupero:50,allenamenti:[{ora:'08:00',tipo:'Corsa',minuti:31,km:5.1}]})),[]);
assert.deepEqual(L.fatti(base,foto({notte:{},recupero:50},vi([{...sd,data:'2026-01-12'}]))),['Nel piano adesso c\'è: 2026-01-12 10:00 Lunga 50 min.']); assert.match(L.fatti(base,foto({notte:{},recupero:50},vi()))[0],/non c'è più: 2026-01-11/);
assert.deepEqual(L.fatti(base,foto({notte:{},recupero:50},{})),[]);
const gita=L.fatti(base,foto({notte:{},recupero:50},undefined,[{data:'2026-01-11',testo:'gita'}])); assert.deepEqual(gita,['Ti ha detto: 2026-01-11 gita.']); assert.deepEqual(L.quali(gita),['allenamento']); assert.deepEqual(L.quali(['È arrivata la notte.',...gita]),['salute','allenamento']);
const M=60_000, q=(prima,nuovi,x)=>L.daRifare(prima,nuovi,{ora:9,adesso:600*M,...x});
assert.equal(q({},[]),false); assert.equal(q({quando:0},[],{chiesta:true}),false); assert.equal(q({quando:0},['x']),true); assert.equal(q({quando:598*M},['x']),false); assert.equal(q({quando:598*M},['x'],{chiesta:true}),true); assert.equal(q({},['x'],{ora:3}),false); assert.equal(q({oggi:10},['x']),false);
// La memoria.
assert.deepEqual(L.memoria('Va bene.\nRICORDA: corre al mattino\nDIMENTICA: r1'),{testo:'Va bene.',ricorda:['corre al mattino'],dimentica:['r1'],impegni:[],bottoni:[]}); assert.equal(L.memoria('Ti ricorda: niente').ricorda.length,0);
const mm=L.memoria('Quale?\nBOTTONE: Sposta a lunedì\nBOTTONE: Lascia così\nBOTTONE: Lascia così\nIMPEGNO: 2026-01-11 gita alle 10\nIMPEGNO: domani gita');
assert.equal(mm.testo,'Quale?'); assert.deepEqual(mm.bottoni,['Sposta a lunedì','Lascia così']); assert.deepEqual(mm.impegni,[{data:'2026-01-11',testo:'gita alle 10'}]); assert.equal(L.memoria('Quale?\nBOTTO').testo,'Quale?'); assert.equal(L.memoria('Va bene.\nOK').testo,'Va bene.\nOK');
// Le durate si leggono in ore e minuti.
assert.equal(L.inOre('Hai dormito 7,89 ore, da 5.9 a 9,8 ore, debito di 2,3 ore e 6,5 km alle 07.40.'),'Hai dormito 7 ore e 53 minuti, da 5 ore e 54 minuti a 9 ore e 48 minuti, debito di 2 ore e 18 minuti e 6,5 km alle 07.40.'); assert.equal(L.inOre('1,03 ore, 8,0 h, 7 ore, 0,5 ore'),'1 ora e 2 minuti, 8 ore, 7 ore, 30 minuti');
console.log('ok letture, piano e memoria');
