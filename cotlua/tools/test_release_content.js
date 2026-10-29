'use strict';
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const U=require('./update_release_content'),N=require('./overworld_native'),R=require('./update_waypoint_regions');
const directory=process.argv[2];assert(directory,'Editable map directory required');
const changes=U.prepare(directory);
for(const c of changes.filter(c=>/w3[tu]$/.test(c.name))){
    const before=N.objects(c.input).tables.flat(),after=N.objects(c.output).tables.flat();
    const owned=new Set([U.E.unit,'n0SC','n0SR','I1EQ','I1IM',...U.E.items.map(pair=>pair[1])]);
    for(const old of before){
        if(/^I1E[0-9A-D]$/.test(old.id))continue;
        if(owned.has(old.id))continue;
        const next=after.find(r=>r.id===old.id);assert(next,'Lost '+old.id);
        if(old.fields.some(f=>f.field==='usei'&&(old.id==='n00B'||String(f.value).includes('I0Q1')))){
            assert.deepEqual(old.fields.filter(f=>f.field!=='usei'),next.fields.filter(f=>f.field!=='usei'));
            assert(next.fields.find(f=>f.field==='usei').value.endsWith(old.id==='n00B'?',I1IM':',I1EQ'));
        }else assert(old.bytes.equals(next.bytes),'Changed unrelated '+c.name+'/'+old.id);
    }
    for(const id of owned)if(id.startsWith('n')===c.name.endsWith('w3u'))assert(after.some(r=>r.id===id),'Missing '+id);
    if(c.name==='war3mapSkin.w3t')for(const [index,[,id]] of U.E.items.entries()){
        const item=after.find(r=>r.id===id),tooltip=item.fields.find(f=>f.field==='utub').value;
        assert(!tooltip.includes('TRIGSTR_'));assert(!tooltip.includes('[req 360]'));
        assert(tooltip.includes(index<9?'[tier 26]':'[limit 29]'));
        const offset=Buffer.from(id).readUInt32BE()-Buffer.from('I000').readUInt32BE();
        assert(offset>0&&offset<=0x1FFF,'Equipment rawcode is outside the save codec: '+id);
    }
}
const region=changes.find(c=>c.name==='war3map.w3r');
const before=R.regions(region.input),after=R.regions(region.output);
for(const old of before.records)assert(old.bytes.equals(after.records.find(r=>r.id===old.id).bytes),'Moved owner region');
const reach=after.records.find(r=>r.name===U.E.regionName);assert(reach);
// Subsequent editor moves remain authoritative and generate matching runtime coordinates.
const bytes=Buffer.from(region.output),offset=8+after.records.slice(0,after.records.indexOf(reach)).reduce((n,r)=>n+r.bytes.length,0);
bytes.writeFloatLE(-15000,offset);assert(R.ensure(bytes,[U.E]).equals(bytes));
const lua=R.script(changes.find(c=>c.name==='war3map.lua').output,R.regions(bytes),[U.E]).toString();
assert(lua.includes('gg_rct_Eclipse_Reach = Rect(-15000,'));
assert(U.E.level>362&&U.E.health>800000&&U.E.armor<=450);
console.log('PASS: Eclipse native gear/unit/quest, object preservation, idempotency and movable editor region.');
