import worker from '../src/index.js';
import fs from 'node:fs';
const log=(...a)=>{ fs.appendFileSync('test/debug.log', a.join(' ')+'\n'); };
const PROJECT_ID='kaam-efa04-rules-test'; const AUTH_HOST='127.0.0.1:9099'; const FIRESTORE_HOST='127.0.0.1:8080';
const env={FIREBASE_PROJECT_ID:PROJECT_ID,FIREBASE_AUTH_EMULATOR_HOST:AUTH_HOST,FIRESTORE_EMULATOR_HOST:FIRESTORE_HOST,KAAM_EMULATOR_MODE:'true',ALLOWED_ORIGINS:'http://localhost:3000'};
async function postJson(url, body){ const res=await fetch(url,{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify(body)}); const data=await res.json().catch(()=>({})); return {res,data}; }
function authApi(p){ return `http://${AUTH_HOST}/identitytoolkit.googleapis.com/v1/${p}?key=fake-api-key`; }
function fsDoc(p){ return `http://${FIRESTORE_HOST}/v1/projects/${PROJECT_ID}/databases/(default)/documents/${p}`; }
function toFs(obj){ const out={}; for(const [k,v] of Object.entries(obj||{})) out[k]=vToFs(v); return out; }
function vToFs(v){ if(v===null||v===undefined) return {nullValue:null}; if(typeof v==='string') return {stringValue:v}; if(typeof v==='boolean') return {booleanValue:v}; if(typeof v==='number'&&Number.isInteger(v)) return {integerValue:String(v)}; if(typeof v==='number') return {doubleValue:v}; if(Array.isArray(v)) return {arrayValue:{values:v.map(vToFs)}}; if(typeof v==='object') return {mapValue:{fields:toFs(v)}}; return {stringValue:String(v)}; }
try {
  fs.writeFileSync('test/debug.log','start\n');
  await fetch(`http://${FIRESTORE_HOST}/emulator/v1/projects/${PROJECT_ID}/databases/(default)/documents`,{method:'DELETE'});
  await fetch(`http://${AUTH_HOST}/emulator/v1/projects/${PROJECT_ID}/accounts`,{method:'DELETE'});
  log('cleared');
  const {data:su}=await postJson(authApi('accounts:signUp'),{email:'w@test.com',password:'Password123!',returnSecureToken:true});
  const uid=su.localId; const token=su.idToken;
  log('signed up', uid);
  await fetch(fsDoc(`users/${uid}`),{method:'PATCH',headers:{'content-type':'application/json',Authorization:'Bearer owner'},body:JSON.stringify({fields:toFs({role:'worker',name:'Worker',email:'w@test.com',workerApprovalStatus:'not_requested',accountStatus:'active'})})});
  log('seeded uid', uid);
  const req=new Request('https://worker.test/v1/worker/request-verification',{method:'POST',headers:{'content-type':'application/json','Authorization':'Bearer '+token},body:JSON.stringify({})});
  log('calling worker...');
  const res=await worker.fetch(req,env);
  log('status',res.status);
  log(await res.text());
} catch(e) {
  log('ERROR', e && e.stack || String(e));
}
