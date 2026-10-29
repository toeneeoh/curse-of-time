// Targeted additions only: no terrain, pathing, doodad or existing region edits.
// node cotlua/tools/update_release_content.js <editable-map-directory> [--check]
'use strict';
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const N=require('./overworld_native'),R=require('./update_waypoint_regions'),E=require('../assets/overworld/eclipse.json');
function field(id,key,type,value){
    let b;if(type===3)b=Buffer.from(value+'\0');else if(type===0)b=N.int(value);else{b=Buffer.alloc(4);b.writeFloatLE(value);}
    return Buffer.concat([Buffer.from(key),N.int(type),b,Buffer.from(id)]);
}
function update(record,values){
    const fields=record.fields.filter(f=>!(f.field in values)).map(f=>f.bytes);
    for(const [key,[type,value]] of Object.entries(values))fields.push(field(record.id,key,type,value));
    record.bytes=Buffer.concat([record.header,N.int(fields.length),...fields]);
}
function clone(data,source,id,values={}){
    const original=data.tables.flat().find(r=>r.id===source);assert(original,'Missing template '+source);
    const existing=data.tables.flat().find(r=>r.id===id);
    // Fail on an unrelated owner-created rawcode, including subsequent runs.
    if(existing)assert.equal(existing.base,original.base,'Rawcode collision '+id);
    const all=Object.fromEntries(original.fields.map(f=>[f.field,[f.type,f.value]]));
    Object.assign(all,values);
    if(existing){update(existing,all);return;}
    N.addObject(data,original.base,id,all);
}
function objectChanges(input,kind,strings){
    const data=N.objects(input),skin=kind.includes('Skin');
    const resolve=text=>{const ref=/^TRIGSTR_(\d+)$/.exec(text);return ref?strings[+ref[1]]:text;};
    if(kind.endsWith('w3t')){
        // Earlier unshipped additions used IDs outside the save codec's 13-bit
        // rawcode-offset range. Remove only those exact owned template clones.
        const old=['I1E0','I1E1','I1E2','I1E3','I1E4','I1E5','I1E6','I1E7','I1E8','I1E9','I1EA','I1EB','I1EC','I1ED'];
        for(let i=0;i<old.length;i++){
            const index=data.tables[1].findIndex(r=>r.id===old[i]);if(index<0)continue;
            const record=data.tables[1][index],template=data.tables.flat().find(r=>r.id===E.items[i][0]);
            assert.equal(record.base,template.base,'Unrelated rawcode '+old[i]);
            if(skin)assert(resolve(record.fields.find(f=>f.field==='unam').value).includes('Eclipse'),'Unrelated item '+old[i]);
            data.tables[1].splice(index,1);
        }
        clone(data,'I05W','I1IM',skin?{
            unam:[3,'Select Difficulty - [|cffff5050IMPOSSIBLE|r]'],utip:[3,'Select Impossible'],
            iico:[3,'ReplaceableTextures\\CommandButtons\\BTNInfernal.blp'],
            utub:[3,'Four times Normal health, Strength, base attack damage and magic damage scaling.\nAll skills are empowered: 50% more spell damage, 25% shorter scripted cooldowns, and 50% longer effects. Native skills use an upgraded level where available.\nThree equipment rolls and crystal/XP reward multiplier.\nRespawn time: 7.5 minutes.']
        }:{});
        for(const [source,id] of E.items){
            const values={};
            if(skin){
                const original=data.tables.flat().find(r=>r.id===source);
                const name=resolve(original.fields.find(f=>f.field==='unam').value);
                let tooltip=resolve(original.fields.find(f=>f.field==='utub').value);assert(tooltip,'Unresolved '+source);
                const set=tooltip.includes('[limit 27]');
                tooltip=tooltip.replace(/\[(damage|armor|str|agi|int|regen) (\d+)\]/g,(_,tag,n)=>`[${tag} ${Math.round(+n*E.statMultiplier)}]`)
                    .replace('[tier 21]','[tier 26]').replace('[req 360]','[req 400]').replace('[req 370]','[req 410]').replace('[limit 27]','[limit 29]');
                values.unam=[3,name.replace('Dimensional','Eclipse')];values.utub=[3,tooltip];
                if(!set){values.iclr=[0,100];values.iclg=[0,80];values.iclb=[0,180];}
            }
            clone(data,source,id,values);
        }
        clone(data,'I0Q1','I1EQ',skin?{unam:[3,'Killcount Quest - Eclipse Ravagers'],utip:[3,'Hunt Eclipse Ravagers'],
            utub:[3,'Hunt Eclipse Ravagers in the Eclipse Reach and return to the Huntsman.\n|cffff0000Level Requirement:|r 390']}:{ });
    }else{
        for(const [source,id,name] of [['n0sl','n0SC','Scarab Broodling'],['n0ss','n0SR','Tunnel Spitter']]){
            clone(data,source,id,skin?{unam:[3,name]}:{ulev:[0,450],ubba:[0,0],ubdi:[0,0],ubsi:[0,0]});
        }
        clone(data,'n026',E.unit,skin?{
            unam:[3,'Eclipse Ravager'],umdl:[3,'units\\creeps\\ForgottenOne\\ForgottenOne.mdl'],
            uico:[3,'ReplaceableTextures\\CommandButtons\\BTNFacelessOne.blp'],usca:[1,1.15],ussc:[1,1.5],uclr:[0,120],uclg:[0,95],uclb:[0,180]
        }:{ulev:[0,E.level],uhpm:[0,E.health],uhpr:[2,E.health*.01],ua1b:[0,E.damage],ua1c:[2,E.attackTime],udef:[0,E.armor]});
        if(!skin){
            const selector=data.tables.flat().find(r=>r.id==='n00B');assert(selector);
            const choices=selector.fields.find(f=>f.field==='usei').value.split(',');
            if(!choices.includes('I1IM'))choices.push('I1IM');update(selector,{usei:[3,choices.join(',')]});
            const huntsman=data.tables.flat().find(r=>r.fields.some(f=>f.field==='usei'&&String(f.value).includes('I0Q1')));
            assert(huntsman,'Missing Chaos Huntsman catalog');
            const stock=huntsman.fields.find(f=>f.field==='usei').value.split(',');
            if(!stock.includes('I1EQ'))stock.push('I1EQ');update(huntsman,{usei:[3,stock.join(',')]});
        }
    }
    return N.encodeObjects(data);
}
function prepare(directory){
    const wts=fs.readFileSync(path.join(directory,'war3map.wts'),'utf8');
    const strings=Object.fromEntries([...wts.matchAll(/STRING\s+(\d+)[^{]*\{\r?\n([\s\S]*?)\r?\n\}/g)].map(m=>[+m[1],m[2]]));
    const changes=['war3map.w3t','war3mapSkin.w3t','war3map.w3u','war3mapSkin.w3u'].map(name=>{
        const file=path.join(directory,name),input=fs.readFileSync(file),output=objectChanges(input,name,strings);
        assert(objectChanges(output,name,strings).equals(output),'Non-idempotent '+name);return {name,file,input,output};
    });
    const file=path.join(directory,'war3map.w3r'),input=fs.readFileSync(file),output=R.ensure(input,[E]);
    changes.push({name:'war3map.w3r',file,input,output});
    const lua=path.join(directory,'war3map.lua'),old=fs.readFileSync(lua);
    changes.push({name:'war3map.lua',file:lua,input:old,output:R.script(old,R.regions(output),[E])});
    return changes;
}
if(require.main===module){
    const directory=process.argv[2];assert(directory,'Editable map directory required');
    const changes=prepare(directory),check=process.argv.includes('--check');
    if(!check){
        const backup=path.resolve(__dirname,'../../output/release-content-backup');fs.mkdirSync(backup,{recursive:true});
        for(const c of changes)assert(fs.readFileSync(c.file).equals(c.input),'Map changed during preparation');
        for(const c of changes)if(!c.input.equals(c.output)){
            const dest=path.join(backup,c.name+'.'+N.hash(c.input)+'.bak');if(!fs.existsSync(dest))fs.writeFileSync(dest,c.input);
            fs.writeFileSync(c.file,c.output);
        }
        assert(prepare(directory).every(c=>c.input.equals(c.output)),'Installed content verification failed');
    }
    for(const c of changes)console.log(`${check?'Preview':'Verified'} ${c.name}: ${c.input.equals(c.output)?'current':'updated'}`);
}
module.exports={prepare,objectChanges,E};
