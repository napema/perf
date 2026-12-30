import assert from 'node:assert/strict'; import {spiega, adesso} from './coach.mjs';
const g='2026-01-10', a=(ora)=>({giorno:g,ora});
assert.match(spiega(new Error('usage limit reached')),/limite/); assert.equal(adesso(new Date('2026-01-10T23:30:00Z')).giorno,'2026-01-11'); 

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
assert.deepEqual(L.fatti(foto({}),base),['È arrivata la notte.']); assert.match(L.fatti({...base,dieta:'massa, 3000'},{...base,dieta:'deficit, 2200'})[0],/dieta adesso è: deficit/); assert.deepEqual(L.fatti(base,{...base,dieta:'massa'}),[]);
const mov=(x)=>({...base,sforzo:30,peso:70,mangiato:2000,...x}); assert.deepEqual(L.fatti(mov(),mov({sforzo:38,mangiato:2100})),[]); assert.match(L.fatti(mov(),mov({sforzo:45}))[0],/mosso molto/);
const pes=L.fatti(mov(),mov({peso:71,mangiato:2600})); assert.equal(pes.length,2); assert.deepEqual(L.quali(pes),['salute']); assert.equal(L.fotografia({oggi:{data:g}},{...vi(),pasti:{oggi:{oggi:{dettaglio:'proteine a posto · 2326 di 3150 kcal'}}}},[],a(9)).mangiato,2326);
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
// L'obiettivo della dieta: solo se i numeri tornano, e senza perdere il resto.
const ob=(o,p={nota:'n',proteine:120})=>L.obiettivo(JSON.stringify(o),p,'2026-01-10'), ma=ob({obiettivo:'massa',kcal:3000});
assert.equal(L.memoria('Fatto.\nOBIETTIVO: {"obiettivo":"massa","kcal":3000}').obiettivo,'{"obiettivo":"massa","kcal":3000}'); assert.equal(L.memoria('Fatto.\nOBIETTIVO: {"obi').testo,'Fatto.');
assert.deepEqual([ma.obiettivo,ma.kcalDeficit,ma.kcalMantenimento,ma.fineDeficit,ma.pesoObiettivo,ma.proteine,ma.nota],['massa',3000,3000,'2026-01-09',null,120,'n']);
assert.deepEqual([ob({obiettivo:'deficit',kcal:2200,peso:70,entro:'2026-03-01'})].map((x)=>[x.kcalDeficit,x.kcalMantenimento,x.fineDeficit,x.pesoObiettivo])[0],[2200,2500,'2026-03-01',70]);
for (const x of [{obiettivo:'massa',kcal:900},{obiettivo:'boh',kcal:2500},{obiettivo:'deficit',kcal:2200},{obiettivo:'deficit',kcal:2200,peso:70,entro:'2025-01-01'}]) assert.equal(ob(x),null); assert.equal(L.obiettivo('{rotto',{},'2026-01-10'),null);
// Le durate si leggono in ore e minuti.
assert.equal(L.inOre('Hai dormito 7,89 ore, da 5.9 a 9,8 ore, debito di 2,3 ore e 6,5 km alle 07.40.'),'Hai dormito 7 ore e 53 minuti, da 5 ore e 54 minuti a 9 ore e 48 minuti, debito di 2 ore e 18 minuti e 6,5 km alle 07.40.'); assert.equal(L.inOre('1,03 ore, 8,0 h, 7 ore, 0,5 ore'),'1 ora e 2 minuti, 8 ore, 7 ore, 30 minuti');
// I momenti: solo quelli chiesti, con una versione per Life, e una sola ora per andare a letto.
assert.equal(L.momento(9),'mattina'); assert.equal(L.momento(14.5),'mezzogiorno'); assert.equal(L.momento(3),null); assert.deepEqual(L.restano(16),['pomeriggio','sera','notte']);
const mo=L.momenti({momenti:{sera:{titolo:'Cena leggera',testo:'Mangia presto. Vai a letto alle 23:50.',fare:'Prepara la borsa.',porta:'boh'},notte:{titolo:'',testo:'x'},mattina:{titolo:'a',testo:'b'}},avvisi:{sera:'A letto alle 22:40.',seduta:'Piano.'}},['sera','notte'],'22:40');
assert.deepEqual(Object.keys(mo.momenti),['sera']); assert.equal(mo.momenti.sera.testo,'Mangia presto.'); assert.equal(mo.momenti.sera.fare,'Prepara la borsa'); assert.equal(mo.momenti.sera.porta,''); assert.equal(mo.momenti.sera.vita.titolo,'Cena leggera'); assert.equal(mo.avvisi.domattina,''); assert.throws(()=>L.momenti({momenti:{}},['sera']));
const su=(x,d)=>L.superato('sera',x,d,(q)=>q); assert.equal(su(undefined,19),true); assert.equal(su({quando:14,dati:14},14),true); assert.equal(su({quando:19.2,dati:19},19.1),false); assert.equal(su({quando:19.2,dati:15},19.5),true); assert.equal(L.inNumero('07:30'),7.5); assert.equal(L.inNumero(undefined),null);
assert.match(L.chiediMomenti({quali:['sera'],linea:{},gia:{mattina:{titolo:'T',testo:'t'}},letto:null,sedute:{oggi:[],domani:[]}}),/già detto oggi/);
// La proposta sulla seduta di oggi: solo se la scelta cambia qualcosa, e solo su quella di oggi.
const og=[{id:'o',data:g,titolo:'Oggi',stato:'da fare',ora:'18:00'},...sed], lm=(scelta,m)=>L.linea({...pag,scelta,modifica:m},null,og,g).modifica;
assert.equal(lm('più leggera',{azione:'modifica',seduta:'o',patch:{minuti:20},dopo:'20 minuti'}).patch.minuti,20); assert.equal(lm('com\'è',{azione:'togli',seduta:'o'}),null); assert.equal(lm('spostata',{azione:'sposta',seduta:'n',data:'2026-01-13'}),null); assert.equal(lm('riposo',null),null);
// La settimana finita: quella di domenica vale dalle sei di sera.
assert.deepEqual(L.finita({giorno:'2026-01-10',ora:9}),{dal:'2025-12-29',al:'2026-01-04'}); assert.equal(L.finita({giorno:'2026-01-11',ora:12}).al,'2026-01-04'); assert.equal(L.finita({giorno:'2026-01-11',ora:18}).al,'2026-01-11'); assert.equal(L.finita({giorno:'2026-01-12',ora:8}).al,'2026-01-11');
assert.equal(L.settimana({...pag,voto:'boh',scoperte:[{titolo:'a',testo:'b'},{titolo:'a',testo:'b',prova:'8 giorni contro 9'}],prossima:{titolo:'c',testo:'d'}}).scoperte.length,1);
// I lavori chiesti da un tasto.
const st=L.LAVORI.stima.leggi({voci:[{nome:'Pasta',porzione:'100 g',kcal:'355.4',p:12,c:70,g:-3},{kcal:3}]}); assert.deepEqual(st.voci,[{nome:'Pasta',porzione:'100 g',kcal:355,p:12,c:70,g:0}]); assert.throws(()=>L.LAVORI.stima.leggi({voci:[]}));
assert.equal(L.LAVORI.idee.leggi({idee:[{nome:'x',voci:[{nome:'a'}]},{nome:'y',voci:[]}]}).idee.length,1);
const nu=L.LAVORI.seduta.leggi({seduta:{tipo:'corsa',titolo:'Facile',minuti:30,passi:[{nome:'a'}],versioneMinima:{titolo:'m',minuti:15}}},{id:'q',data:g,ora:'18:00'}).seduta; assert.equal(nu.uid,'perf-q'); assert.equal(nu.data,g); assert.equal(nu.versioneMinima.minuti,15); assert.throws(()=>L.LAVORI.seduta.leggi({seduta:{tipo:'corsa',titolo:'x',minuti:30}},{id:'q',data:g}));
// Gli effetti del diario: solo quelli chiari vanno usati come fatti.
assert.equal(L.VERSIONE, 12);
assert.match(L.REGOLE, /effetti_sul_giorno_dopo/);
assert.match(L.REGOLE, /hrv_chiaro/);
assert.match(L.REGOLE, /riposo_chiaro/);
assert.match(L.REGOLE, /chiaro/);
assert.match(L.chiediSalute, /"diario".*chiaro/);
assert.match(L.chiediSalute, /conta come mangiato/);
// Il perché di ogni abitudine: resta solo il testo, e solo se c'è.
const ab=L.salute({pagine:{sonno:pag},abitudini:{'auto.noTelefono':'La luce può ritardare il sonno.',x:'',y:3}},'22:40').abitudini; assert.equal(ab['auto.noTelefono'],'La luce può ritardare il sonno.'); assert.equal('x' in ab,false); assert.deepEqual(L.salute({pagine:{sonno:pag}},null).abitudini,{});
console.log('ok letture, piano, momenti e memoria');
