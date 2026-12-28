import fs from 'node:fs';
const log=(...a)=>fs.appendFileSync('cloudflare/worker-approval/test/tx4.log', a.join(' ')+'\n');
try {
fs.writeFileSync('cloudflare/worker-approval/test/tx4.log','start\n');
const PROJECT_ID='kaam-efa04-rules-test'; const FIRESTORE_HOST='127.0.0.1:8080';
const base=`http://${FIRESTORE_HOST}/v1/projects/${PROJECT_ID}/databases/(default)/documents`;
const h={'content-type':'application/json','Authorization':'Bearer owner'};
const p = await fetch(base+'/users/test1',{method:'PATCH',headers:h,body:JSON.stringify({fields:{role:{stringValue:'worker'}}})});
log('seed', p.status);
const b=await fetch(base+':beginTransaction',{method:'POST',headers:h,body:JSON.stringify({options:{readWrite:{}}})});
const bd=await b.json();
const tx=bd.transaction;
log('begin', b.status);
const bg=await fetch(base+':batchGet',{method:'POST',headers:h,body:JSON.stringify({documents:[`${base}/users/test1`], transaction:tx})});
log('batchGet', bg.status);
log((await bg.text()).slice(0,300));
const c=await fetch(base+':commit',{method:'POST',headers:h,body:JSON.stringify({transaction:tx,writes:[]})});
log('commit', c.status);
log('done');
} catch(e) { log('ERR', e && e.stack || String(e)); }
