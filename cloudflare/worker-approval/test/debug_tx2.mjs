import fs from 'node:fs';
const log=(...a)=>fs.appendFileSync('cloudflare/worker-approval/test/tx.log', a.join(' ')+'\n');
try {
fs.writeFileSync('cloudflare/worker-approval/test/tx.log','start\n');
const PROJECT_ID='kaam-efa04-rules-test'; const FIRESTORE_HOST='127.0.0.1:8080';
const base=`http://${FIRESTORE_HOST}/v1/projects/${PROJECT_ID}/databases/(default)/documents`;
const h={'content-type':'application/json','Authorization':'Bearer owner'};
log('begin...');
const b=await fetch(base+':beginTransaction',{method:'POST',headers:h,body:JSON.stringify({options:{readWrite:{}}})});
const bd=await b.json();
log('begin', b.status, JSON.stringify(bd).slice(0,200));
const tx=bd.transaction;
log('get...');
const g=await fetch(base+'/users/NOPE?transaction='+encodeURIComponent(tx),{headers:h});
log('get', g.status);
const gd=await g.text();
log(gd.slice(0,200));
log('commit...');
const c=await fetch(base+':commit',{method:'POST',headers:h,body:JSON.stringify({transaction:tx,writes:[]})});
log('commit', c.status, await c.text());
log('done');
} catch(e) { log('ERR', e && e.stack || String(e)); }
