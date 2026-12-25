import assert from 'node:assert/strict'; import {occasione as o, spiega, adesso} from './coach.mjs';
const g='2026-01-10', p=(x)=>({oggi:{data:g,recupero:50,allenamenti:[],...x}}), a=(ora)=>({giorno:g,ora});
assert.equal(o(p(),[],a(8)).tipo,'mattina'); assert.equal(o(p(),[{id:'mattina-'+g}],a(8)),null);
assert.equal(o(p({recupero:null}),[],a(8)),null); assert.equal(o({oggi:{data:'2026-01-09',recupero:50}},[],a(8)),null);
assert.equal(o(p({allenamenti:[{ora:'18:00',minuti:40,tipo:'Corsa'}]}),[],a(19)).id,'allenamento-2026-01-10-18:00');
assert.equal(o(p({allenamenti:[{ora:'18:00',minuti:4,tipo:'Camminata'}]}),[],a(19)),null);
assert.equal(o(p(),[],a(21)).tipo,'sera'); assert.equal(o(p(),[],a(3)),null); assert.equal(o(undefined,[],a(9)),null);
assert.match(spiega(new Error('usage limit reached')),/limite/); assert.equal(adesso(new Date('2026-01-10T23:30:00Z')).giorno,'2026-01-11'); console.log('ok occasioni');
