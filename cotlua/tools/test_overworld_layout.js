'use strict';
const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),zlib=require('node:zlib');
const N=require('./overworld_native'),patch=require('../assets/overworld/native_patch.json'),layout=require('../assets/overworld/layout.json');
const directory=process.argv[2];if(!directory)throw Error('Original editable map or backup directory required');
const before=Object.fromEntries(Object.keys(patch.files).map(name=>{
    const p=patch.files[name],original=path.join(directory,name),backup=path.resolve(__dirname,'../../output/overworld-backup',name+'.'+p.before+'.bak');
    const b=fs.readFileSync(fs.existsSync(backup)?backup:original);assert.equal(N.hash(b),p.before,'Original baseline '+name);return [name,b];
}));
const after=Object.fromEntries(Object.entries(patch.files).map(([name,p])=>{const b=zlib.gunzipSync(Buffer.from(p.data,'base64'));assert.equal(N.hash(b),p.after);return [name,b];}));
const t=N.terrain(after['war3map.w3e']),wp=N.pathing(after['war3map.wpm'],t),oldWp=N.pathing(before['war3map.wpm'],t);
const oldDoo=N.placements(before['war3map.doo']),newDoo=N.placements(after['war3map.doo']);
assert(N.encodePlacements(oldDoo).equals(before['war3map.doo']));assert(newDoo.tail.equals(oldDoo.tail));
const oldIds=new Set(oldDoo.records.map(r=>r.editorId)),ids=new Set();
for(const r of newDoo.records)if(!oldIds.has(r.editorId)){assert(!ids.has(r.editorId));ids.add(r.editorId);}
const removed=new Set(layout.removed.map(r=>r.editorId));
for(const r of oldDoo.records){const newer=newDoo.records.filter(n=>n.editorId===r.editorId);
    if(removed.has(r.editorId))assert.equal(newer.length,0);else if(r.id==='D08J')assert.equal(newer[0].id,'B0XB');else assert(newer.some(n=>n.bytes.equals(r.bytes)),'Unrelated placement changed: '+r.editorId);
}
assert.equal(newDoo.records.length,oldDoo.records.length-removed.size+layout.added.length);
for(const ext of ['w3d','w3b','w3u']) {
    const old=N.objects(before['war3map.'+ext],ext==='w3d'),next=N.objects(after['war3map.'+ext],ext==='w3d');
    assert(N.encodeObjects(old).equals(before['war3map.'+ext]));
    for(const r of old.tables.flat())assert(next.tables.flat().find(n=>n.id===r.id).bytes.equals(r.bytes),'Unrelated object changed '+r.id);
}
for(let i=16;i<wp.b.length;i++)assert.equal(wp.b[i]&~2,oldWp.b[i]&~2,'Non-walkability pathing flag changed');
function blocked(ix,iy){return ix<0||iy<0||ix>=wp.width||iy>=wp.height||(wp.b[wp.offset(ix,iy)]&2)!==0;}
// Require room for a normal 32-radius unit, not just a chain of isolated open pixels.
function clear(ix,iy,radius=1){for(let y=-radius;y<=radius;y++)for(let x=-radius;x<=radius;x++)if(blocked(ix+x,iy+y))return false;return true;}
function route(start,end,bounds,radius=1){
    const a=wp.cell(...start),b=wp.cell(...end),lo=wp.cell(bounds[0],bounds[1]),hi=wp.cell(bounds[2],bounds[3]);
    const key=(x,y)=>y*wp.width+x,seen=new Set([key(a.x,a.y)]),queue=[[a.x,a.y]];
    assert(clear(a.x,a.y,radius),'Blocked route start '+start);assert(clear(b.x,b.y,radius),'Blocked route end '+end);
    for(let i=0;i<queue.length;i++){
        const [x,y]=queue[i];if(x===b.x&&y===b.y)return queue.length;
        for(const [dx,dy]of [[1,0],[-1,0],[0,1],[0,-1]]){const nx=x+dx,ny=y+dy,k=key(nx,ny);
            if(nx<lo.x||nx>hi.x||ny<lo.y||ny>hi.y||seen.has(k)||!clear(nx,ny,radius))continue;
            seen.add(k);queue.push([nx,ny]);
        }
    }
    throw Error('Disconnected route '+start+' -> '+end);
}
for(const s of layout.sites) {
    if(!s.faction){assert(clear(wp.cell(s.arrivalX,s.arrivalY).x,wp.cell(s.arrivalX,s.arrivalY).y));continue;}
    const start=[s.cx,s.cy-1100],bounds=[s.cx-1400,s.cy-1400,s.cx+1400,s.cy+1400];
    for(const end of [[s.arrivalX,s.arrivalY],[s.x,s.y],[s.leaderX,s.leaderY],[s.leaderX+500,s.leaderY]])route(start,end,bounds);
    console.log(s.name+': entrance, waypoint, arrival, leader and quartermaster connected with unit clearance.');
}
const x=layout.xallarath;
route(x.approach.slice(0,2),x.boss,x.bounds.map((v,i)=>v+(i<2?-300:300)));
assert(x.bossFloor>400&&x.bossFloor<470);assert.equal(newDoo.records.find(r=>r.id==='B0XB').scale[0],Math.fround(2.9));
console.log('Xallarath: landfall to boss route connected with unit clearance; walking surface fitted to scaled geometry.');
const rock=layout.added.find(r=>r.id==='dOR1');assert(rock.scale[0]>10,'Tiny source rock must be enlarged by its measured footprint');
assert(rock.hull.some(v=>Math.hypot(v[0]-rock.x,v[1]-rock.y)>100));
// Guarded patch application is idempotent and rejects unexpected map edits.
const scratch=path.resolve(__dirname,'../../output/overworld-patch-test');fs.mkdirSync(scratch,{recursive:true});
for(const [name,b]of Object.entries(after))fs.writeFileSync(path.join(scratch,name),b);
assert(N.preparePatch(scratch,patch).every(c=>!c.changed));
const corrupted=Buffer.from(after['war3map.wpm']);corrupted[100]^=2;fs.writeFileSync(path.join(scratch,'war3map.wpm'),corrupted);
assert.throws(()=>N.preparePatch(scratch,patch),/refusing to overwrite/);
console.log('Native round trips, unrelated records, opaque overrides, pathing flags, unique IDs and guarded application passed.');
