'use strict';
const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),zlib=require('node:zlib');
const N=require('./overworld_native'),patch=require('../assets/overworld/native_patch.json'),layout=require('../assets/overworld/layout.json');
const presentation=require('./update_boss_presentation');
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
const refitted=new Set(layout.heightSupports.filter(r=>r.action==='refitted').map(r=>r.editorId));
for(const r of oldDoo.records){const newer=newDoo.records.filter(n=>n.editorId===r.editorId);
    if(removed.has(r.editorId))assert.equal(newer.length,0);
    else if(refitted.has(r.editorId)){
        assert(['OTip','OTis'].includes(r.id));
        const a=Buffer.from(newer[0].bytes),b=Buffer.from(r.bytes);a.fill(0,16,20);b.fill(0,16,20);assert(a.equals(b),'Only invisible-platform Z may change');
    }else assert(newer.some(n=>n.bytes.equals(r.bytes)),'Unrelated placement changed: '+r.editorId);
}
assert.equal(newDoo.records.length,oldDoo.records.length-removed.size+layout.added.length+layout.heightSupports.filter(r=>r.action==='added').length);
for(const name of ['war3map.w3d','war3map.w3b'])assert(after[name].equals(before[name]),'Preserve authored scenery definitions; remove the converted bridge');
assert(!newDoo.records.some(r=>r.id==='B0XB'));
for(const ext of ['w3d','w3b','w3u']) {
    const old=N.objects(before['war3map.'+ext],ext==='w3d'),next=N.objects(after['war3map.'+ext],ext==='w3d');
    assert(N.encodeObjects(old).equals(before['war3map.'+ext]));
    const expected=ext==='w3u'?N.objects(presentation.transform(before['war3map.w3u'])).tables.flat():old.tables.flat();
    for(const r of expected)assert(next.tables.flat().find(n=>n.id===r.id).bytes.equals(r.bytes),'Unrelated object changed '+r.id);
}
for(const [name,skin]of [['war3map.w3u',false],['war3mapSkin.w3u',true]]){
    // The only additional gameplay object is the existing waypoint definition.
    const withWaypoint=N.objects(before[name]);
    if(!skin)withWaypoint.tables[1].push(N.objects(after[name]).tables[1].find(r=>r.id==='nWPT'));
    presentation.verify(N.encodeObjects(withWaypoint),after[name],skin);
    const records=N.objects(after[name]).tables.flat();
    for(const [id,fields]of Object.entries(presentation.CHANGES)){
        const r=records.find(r=>r.id===id);if(skin&&!r)continue;
        assert(r,'Missing presentation target '+id);
        for(const [name,[type,value]]of Object.entries(fields)){
            const field=r.fields.find(f=>f.field===name);
            if(skin&&name!=='uico'&&!field)continue;
            assert.equal(field?.type,type,id+'.'+name+' type');
            assert.equal(field?.value,value,id+'.'+name+' value');
        }
    }
}
console.log('All five boss icons and ambusher movement fields authored in native objects/skins; unrelated fields preserved.');
for(let i=16;i<wp.b.length;i++)assert.equal(wp.b[i]&~2,oldWp.b[i]&~2,'Non-walkability pathing flag changed');
// Texture variation is a custom-atlas selector here, not random visual noise.
assert(after['war3map.w3e'].subarray(0,t.start).equals(before['war3map.w3e'].subarray(0,t.start)));
for(let iy=0;iy<t.height;iy++)for(let ix=0;ix<t.width;ix++){
    const q=t.offset(ix,iy);
    assert(t.b.subarray(q+2,q+8).equals(before['war3map.w3e'].subarray(q+2,q+8)),'Packed texture/variation or water/cliff metadata changed');
    const x=t.ox+ix*128,y=t.oy+iy*128;
    if(x>12500&&x<18000&&y< -12000&&y> -18000)
        assert(t.b.subarray(q,q+8).equals(before['war3map.w3e'].subarray(q,q+8)),'Xallarath terrain must remain original');
}
assert.throws(()=>t.set(1,1,128,'Adrd'),/packed terrain/);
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
for(const post of x.outposts){
    for(const p of [post,...post.spawns,post.summon])route(x.boss,[p.x,p.y],x.bounds);
    console.log(post.name+': boss, siege pad and all ambush/reinforcement positions connected.');
}
assert(x.bossFloor>400&&x.bossFloor<470);
assert.equal(x.bridge.id,'D08J');assert.equal(x.bridge.modelScale,2.5);
const originalBridge=oldDoo.records.find(r=>r.id==='D08J');
assert(newDoo.records.find(r=>r.id==='D08J').bytes.equals(originalBridge.bytes),'Bridge position, angle, type, flags and scale must be original');
assert(layout.heightSupports.length>0&&layout.heightSupports.every(r=>['OTip','OTis'].includes(r.id)));
console.log('Xallarath: original visible placements and terrain preserved; bridge uses authored 2.5x scale; invisible height support and pathing only.');
const rock=layout.added.find(r=>r.id==='D0E5');assert.equal(rock.modelScale,10);
assert(rock.hull.some(v=>Math.hypot(v[0]-rock.x,v[1]-rock.y)>100));
assert(layout.added.filter(r=>r.id==='D01G').every(r=>r.visibleHeight>=300),'Timber enclosure needs a substantial visible fence');
const authoredIds=new Set(N.objects(before['war3map.w3d'],true).tables.flat().map(r=>r.id));
assert(layout.added.every(r=>authoredIds.has(r.id)),'Reuse existing scenery definitions');
const originalTerrain=N.terrain(before['war3map.w3e']);
for(const s of layout.sites.filter(s=>s.theme==='quarry'||s.theme==='observatory')){
    let rise=0;for(let iy=0;iy<t.height;iy++)for(let ix=0;ix<t.width;ix++){
        const x=t.ox+ix*128,y=t.oy+iy*128;if(Math.abs(x-s.cx)<1400&&Math.abs(y-s.cy)<1300)rise=Math.max(rise,t.z(ix,iy)-originalTerrain.z(ix,iy));
    }
    assert(rise>=200,'Camp earth boundary is too low: '+s.name);
}
// Guarded patch application is idempotent and rejects unexpected map edits.
const scratch=path.resolve(__dirname,'../../output/overworld-patch-test');fs.mkdirSync(scratch,{recursive:true});
for(const [name,b]of Object.entries(after))fs.writeFileSync(path.join(scratch,name),b);
assert(N.preparePatch(scratch,patch).every(c=>!c.changed));
const corrupted=Buffer.from(after['war3map.wpm']);corrupted[100]^=2;fs.writeFileSync(path.join(scratch,'war3map.wpm'),corrupted);
assert.throws(()=>N.preparePatch(scratch,patch),/refusing to overwrite/);
console.log('Packed atlas selectors, terrain metadata, native round trips, unrelated records, tall boundaries, default scales and guarded application passed.');
