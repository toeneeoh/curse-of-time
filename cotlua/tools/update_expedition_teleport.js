// Native Teleport targets and text, preserving every unrelated ability field.
// node cotlua/tools/update_expedition_teleport.js <editable-map-directory> [--check]
'use strict';
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const N=require('./overworld_native');
const TARGETS='ground,air,structure,ward,vuln,invu,player,ally';
const SENTENCE='Teleport your hero to a living allied hero or Expedition Waypoint in the overworld.';
function transform(input,strings){
    const data=N.objects(input,true);let found=false;
    for(const r of data.tables.flat())if(r.id==='A02J'){
        found=true;
        const fields=r.fields.map(f=>{
            let value=f.value;
            if(f.field==='atar')value=TARGETS;
            if(f.field==='aub1'){
                const ref=/^TRIGSTR_(\d+)$/.exec(value);
                const text=ref?strings[Number(ref[1])]:value;
                if(!text||(!text.includes('Teleport your hero to target unit.')&&!text.includes(SENTENCE)))throw Error('Unexpected Teleport tooltip');
                value=text.replace('Teleport your hero to target unit.',SENTENCE);
            }
            return value===f.value?f.bytes:Buffer.concat([f.bytes.subarray(0,16),Buffer.from(value+'\0'),f.bytes.subarray(-4)]);
        });
        r.bytes=Buffer.concat([r.header,N.int(fields.length),...fields]);
    }
    assert(found,'Missing A02J');const output=N.encodeObjects(data);
    const old=N.objects(input,true).tables.flat(),next=N.objects(output,true).tables.flat();
    assert.equal(old.length,next.length);
    for(let i=0;i<old.length;i++){
        const relevant=old[i].id==='A02J';
        const unrelated=r=>Buffer.concat(r.fields.filter(f=>!relevant||!['atar','aub1'].includes(f.field)).map(f=>f.bytes));
        assert(old[i].header.equals(next[i].header)&&unrelated(old[i]).equals(unrelated(next[i])),'Unrelated ability data changed');
    }
    return output;
}
if(require.main===module){
    const dir=process.argv[2];if(!dir)throw Error('Editable map directory required');
    const wts=fs.readFileSync(path.join(dir,'war3map.wts'),'utf8');
    const strings=Object.fromEntries([...wts.matchAll(/STRING\s+(\d+)[^{]*\{\r?\n([\s\S]*?)\r?\n\}/g)].map(m=>[Number(m[1]),m[2]]));
    const changes=['war3map.w3a','war3mapSkin.w3a'].map(name=>{
        const file=path.join(dir,name),input=fs.readFileSync(file),output=transform(input,strings);
        assert(transform(output,strings).equals(output),'Not idempotent');return {name,file,input,output};
    });
    const check=process.argv.includes('--check');
    if(!check){
        const backup=path.resolve(__dirname,'../../output/expedition-ability-backup');fs.mkdirSync(backup,{recursive:true});
        for(const c of changes)assert(fs.readFileSync(c.file).equals(c.input),'Map changed while preparing');
        for(const c of changes)if(!c.input.equals(c.output)){
            const dest=path.join(backup,c.name+'.'+N.hash(c.input)+'.bak');if(!fs.existsSync(dest))fs.writeFileSync(dest,c.input);
            fs.writeFileSync(c.file,c.output);
        }
        for(const c of changes)assert(fs.readFileSync(c.file).equals(c.output),'Write verification failed');
    }
    for(const c of changes)console.log(`${check?'Preview':'Verified'} ${c.name}: ${c.input.equals(c.output)?'already current':'Teleport targets/text updated'}`);
}
module.exports={transform,TARGETS,SENTENCE};
