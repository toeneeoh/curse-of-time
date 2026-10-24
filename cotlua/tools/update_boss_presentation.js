// Author boss icons and ground-based Xallarath ambushers in Object Editor data.
// node cotlua/tools/update_boss_presentation.js <editable-map-directory> [--check]
'use strict';
const fs=require('node:fs'),path=require('node:path'),N=require('./overworld_native');
const ICONS={
    n02U:'BTNSpiderBlue.blp', O02I:'BTNHeroDreadLord.blp', O02K:'BTNEvilIllidan.blp',
    O02M:'BTNRevenant.blp', O03G:'BTNChaosWarlord.blp',
};
const CHANGES=Object.fromEntries(Object.entries(ICONS).map(([id,icon])=>[id,{uico:[3,'ReplaceableTextures\\CommandButtons\\'+icon]}]));
for(const id of ['o000','o001'])CHANGES[id]={umvt:[3,'foot'],umvh:[1,0],umvf:[1,0]};
function transform(input,skin=false){
    const data=N.objects(input),found=new Set();
    for(const r of data.tables.flat())if(CHANGES[r.id]){
        found.add(r.id);const fields=r.fields.map(f=>f.bytes);
        for(const [name,[type,value]]of Object.entries(CHANGES[r.id])){
            // Movement belongs in gameplay data; replace a skin override only if present.
            const matches=r.fields.filter(f=>f.field===name),old=matches[0];
            if(matches.length>1)throw Error('Duplicate field '+r.id+'.'+name);
            if(skin&&name!=='uico'&&!old)continue;
            if(old&&old.type===type&&old.value===value)continue;
            const v=type===3?Buffer.from(value+'\0'):Buffer.alloc(4);
            if(type===1)v.writeFloatLE(value);
            const b=Buffer.concat([Buffer.from(name),N.int(type),v,old?.bytes.subarray(-4)||Buffer.alloc(4)]);
            if(old)fields[r.fields.indexOf(old)]=b;else fields.push(b);
        }
        r.bytes=Buffer.concat([r.header,N.int(fields.length),...fields]);
    }
    if(!skin)for(const id of Object.keys(CHANGES))if(!found.has(id))throw Error('Missing unit '+id);
    return N.encodeObjects(data);
}
function verify(input,output,skin){
    const a=N.objects(input).tables.flat(),b=N.objects(output).tables.flat();
    if(a.length!==b.length)throw Error('Object count changed');
    for(let i=0;i<a.length;i++){
        const names=new Set(Object.keys(CHANGES[a[i].id]||{}));
        if(!a[i].header.equals(b[i].header)||!Buffer.concat(a[i].fields.filter(f=>!names.has(f.field)).map(f=>f.bytes)).equals(
            Buffer.concat(b[i].fields.filter(f=>!names.has(f.field)).map(f=>f.bytes))))throw Error('Unrelated object data changed '+a[i].id);
    }
    if(!transform(output,skin).equals(output))throw Error('Object edits are not idempotent');
}
if(require.main===module){
    const dir=process.argv[2];if(!dir)throw Error('Editable map directory required');
    const check=process.argv.includes('--check');
    const changes=['war3map','war3mapSkin'].map((stem,i)=>{
        const file=path.join(dir,stem+'.w3u'),input=fs.readFileSync(file),output=transform(input,i===1);
        verify(input,output,i===1);return {file,input,output};
    });
    if(!check){
        const backup=path.resolve(__dirname,'../../output/boss-object-backup');fs.mkdirSync(backup,{recursive:true});
        for(const c of changes)if(!fs.readFileSync(c.file).equals(c.input))throw Error('Map changed during preparation');
        for(const c of changes)if(!c.input.equals(c.output)){
            const dest=path.join(backup,path.basename(c.file)+'.'+N.hash(c.input)+'.bak');
            if(!fs.existsSync(dest))fs.writeFileSync(dest,c.input);
            fs.writeFileSync(c.file,c.output);
        }
        for(const c of changes)if(!fs.readFileSync(c.file).equals(c.output))throw Error('Written object verification failed');
    }
    for(const c of changes)console.log(`${check?'Preview':'Verified'} ${path.basename(c.file)}: ${c.input.equals(c.output)?'already current':'boss icons / grounded ambushers updated'}`);
    for(const [id,icon]of Object.entries(ICONS))console.log(id+': '+icon);
}
module.exports={ICONS,CHANGES,transform,verify};
