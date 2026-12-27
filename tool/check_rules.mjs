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
await check(a,'PATCH',403,{...fields,ml:{integerValue:'330'}});
await check(a,'DELETE',200);
await check(a,'PATCH',403,{...fields,ml:{integerValue:'0'}});
await check(a,'PATCH',403,{...fields,type:{stringValue:'coffee'}});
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

const number = doubleValue => ({doubleValue});
const str = stringValue => ({stringValue});
const none = {nullValue:null};
const root = url.split('/days/')[0];
for (const [collection,valid,invalid] of [
  ['profiles',{birth:str('1990-04-02'),heightCm:number(168),sex:str('female'),goal:str('gain'),activity:str('light'),targetKg:none,targetFat:number(25)},{targetFat:number(100)}],
  ['targets',{version:number(1),revision:none,kg:none,share:number(70),manual:{mapValue:{fields:{}}},values:{mapValue:{fields:{water:number(1400)}}}},{share:number(101)}],
  ['weights',{kg:number(64.5)},{kg:number(0)}],
  ['measurements',{neckCm:number(33),waistCm:number(72),heightCm:number(168),hipsCm:none},{neckCm:number(-2)}],
]) {
  url=root+'/'+collection+'/2026-03-01';
  await check(a,'PATCH',200,valid);
  await check(a,'GET',200);
  await check(a,'PATCH',403,{...valid,...invalid});
  await check(a,'PATCH',403,{...valid,extra:str('x')});
  await check(b,'GET',403);
  await check(b,'PATCH',403,valid);
  if(collection==='targets'){
    for(const n of [0,40,100])await check(a,'PATCH',200,{...valid,exercisePercent:number(n)});
    for(const n of [-1,101])await check(a,'PATCH',403,{...valid,exercisePercent:number(n)});
    await check(a,'PATCH',200,{...valid,exercisePercent:none});
  }
  if(collection==='measurements'){
    const estimate={...valid,hipsCm:number(98),method:str('fg-v1-female'),percent:number(26.123748)};
    await check(a,'PATCH',200,estimate);
    await check(a,'PATCH',403,{...estimate,hipsCm:none});
    await check(a,'PATCH',403,{...estimate,percent:number(100)});
  }
  await check(null,'GET',403);
}
console.log('PASS: independent body histories and profile ownership');
url=root+'/preferences/water';
await check(a,'PATCH',200,{ml:{integerValue:'330'}});
await check(a,'PATCH',200,{ml:{integerValue:'250'}});
await check(a,'GET',200);
await check(b,'GET',403);
await check(b,'PATCH',403,{ml:{integerValue:'330'}});
await check(a,'PATCH',403,{ml:{integerValue:'0'}});
await check(a,'PATCH',403,{ml:number(1.5)});
console.log('PASS: immutable water entries and private quick volume');
url=root+'/days/2026-01-02/workouts/sample';
const workout={sport:str('running'),start:fields.recordedAt,minutes:{integerValue:'30'},offset:fields.offsetMinutes,effort:str('moderate'),km:number(5),activeKcal:number(250),source:str('manual'),method:str('met-v1'),status:str('ready')};
await check(a,'PATCH',200,workout);
await check(a,'PATCH',403,{...workout,sport:str('spinning')});
await check(a,'PATCH',200,{...workout,sport:str('spinning'),km:none,activeKcal:none,method:str('healthConnect'),status:str('pending')});
await check(b,'GET',403);
await check(b,'DELETE',403);
await check(a,'DELETE',200);
console.log('PASS: manual workouts and pending energy');
url=root+'/healthDays/2026-01-02';
const empty={arrayValue:{values:[]}};
const sync={steps:{integerValue:'1234'},hours:{arrayValue:{values:Array(24).fill({integerValue:'0'})}},rows:empty,matches:empty,ignored:empty};
await check(a,'PATCH',200,sync);
await check(a,'PATCH',200,sync);
await check(a,'GET',200);
await check(a,'PATCH',403,{...sync,steps:{integerValue:'-1'}});
await check(a,'PATCH',403,{...sync,hours:{arrayValue:{values:[number(1)]}}});
await check(b,'GET',403);
await check(b,'PATCH',403,sync);
await check(null,'GET',403);
console.log('PASS: owner-only Health Connect snapshots');
