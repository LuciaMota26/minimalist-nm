import assert from 'node:assert/strict';
const auth=process.env.FIREBASE_AUTH_EMULATOR_HOST;
const db=process.env.FIRESTORE_EMULATOR_HOST;
assert.equal(auth,'127.0.0.1:9099');
assert.equal(db,'127.0.0.1:8080');
async function signup(){
 const response=await fetch('http://'+auth+'/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({returnSecureToken:true})});
 assert.equal(response.status,200);
 return response.json();
}
const a=await signup(),b=await signup();
assert.notEqual(a.localId,b.localId);
let url='http://'+db+'/v1/projects/demo-onyx/databases/(default)/documents/users/'+a.localId+'/days/2026-01-02/events/sample';
const fields={type:{stringValue:'water'},ml:{integerValue:'250'},recordedAt:{timestampValue:new Date().toISOString()},offsetMinutes:{integerValue:'60'}};
async function check(user,method,status,data=fields){
 const r=await fetch(url,{method,headers:{'content-type':'application/json',...(user?{authorization:'Bearer '+user.idToken}:{})},body:method==='PATCH'?JSON.stringify({fields:data}):undefined});
 assert.equal(r.status,status,method+' expected '+status+' got '+r.status);
}
await check(a,'PATCH',200);
await check(a,'GET',200);
await check(b,'GET',403);
await check(null,'GET',403);
await check(b,'PATCH',403);
await check(b,'DELETE',403);
await check(a,'PATCH',403,{...fields,ml:{integerValue:'-1'}});
await check(a,'DELETE',200);
console.log('PASS: owner, second UID, unauthenticated access and invalid data');

url=url.replace('/events/sample','/dishes/sample');
const dish={meal:{stringValue:'lunch'},title:{stringValue:'Rice bowl'},kcal:{doubleValue:340.5},proteinG:{doubleValue:12},carbsG:{doubleValue:56},fatG:{doubleValue:7}};
await check(a,'PATCH',403,{...dish,photo:{stringValue:'unexpected'}});
await check(a,'PATCH',403,{...dish,meal:{stringValue:'other'}});
await check(a,'PATCH',403,{...dish,fatG:{doubleValue:-1}});
await check(b,'PATCH',403,dish);
await check(a,'PATCH',200,dish);
await check(a,'GET',200);
await check(a,'PATCH',403,{...dish,title:{stringValue:'Edited'}});
await check(b,'GET',403);
await check(null,'GET',403);
await check(b,'DELETE',403);
await check(a,'DELETE',200);
await check(a,'PATCH',200,dish);
await check(a,'DELETE',200);
console.log('PASS: immutable dishes, strict schema, owner-only access, delete and restore');
