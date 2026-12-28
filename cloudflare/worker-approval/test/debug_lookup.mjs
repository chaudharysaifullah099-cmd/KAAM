const PROJECT_ID='kaam-efa04-rules-test'; const AUTH_HOST='127.0.0.1:9099';
const authApi=(p)=>`http://${AUTH_HOST}/identitytoolkit.googleapis.com/v1/${p}?key=fake-api-key`;
const postJson=async(url,body,headers={})=>{const res=await fetch(url,{method:'POST',headers:{'content-type':'application/json',...headers},body:JSON.stringify(body)}); const data=await res.json().catch(()=>({})); return {res,data};};
const {data:su}=await postJson(authApi('accounts:signUp'),{email:'x2@test.com',password:'Password123!',returnSecureToken:true});
const upd = await postJson(authApi('accounts:update'),{localId:su.localId,customAttributes:JSON.stringify({admin:true})},{Authorization:'Bearer owner'});
console.log('upd', upd.res.status, JSON.stringify(upd.data).slice(0,300));
const lookup=await postJson(authApi('accounts:lookup'),{localId:[su.localId]},{Authorization:'Bearer owner'});
console.log('lookup', JSON.stringify(lookup.data).slice(0,500));
