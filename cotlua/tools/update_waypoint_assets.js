// Install the supplied crescent-circle model and its exact texture paths.
// node cotlua/tools/update_waypoint_assets.js <editable-map-directory> [--check]
'use strict';
const fs=require('node:fs'),path=require('node:path'),N=require('./overworld_native');
const {chunks}=require('./build_loot_model');
const {registerImport}=require('./update_loot_objects');
const ASSETS=path.resolve(__dirname,'../assets/waypoint');
const MODEL='war3mapImported\\CrescentMoonWaypoint.mdx';
const TEXTURES=['tex_glow2_2x2.BLP','TEX_Patchouli_quietmoonM1.BLP','TEX_Patchouli_quietmoonS.BLP'];
function build(input){
    const parts=chunks(input),model=parts.find(c=>c.tag==='MODL')?.body;
    if(parts.find(c=>c.tag==='VERS')?.body.readUInt32LE(0)!==800||!model)throw Error('Expected classic MDX');
    const extent=model.subarray(340,368);
    if(extent.length!==28||extent.readFloatLE(0)<=0)throw Error('Missing authored model bounds');
    return Buffer.concat([Buffer.from('MDLX'),...parts.map(({tag,body})=>{
        if(tag==='SEQS'){
            body=Buffer.from(body);
            if(body.length%132)throw Error('Invalid sequences');
            for(let p=0;p<body.length;p+=132){
                const bounds=body.subarray(p+104,p+132);
                if(bounds.every(b=>b===0))extent.copy(bounds);
            }
        }
        return Buffer.concat([Buffer.from(tag),N.int(body.length),body]);
    })]);
}
function prepare(directory){
    const files=new Map([[MODEL,build(fs.readFileSync(path.join(ASSETS,'vfx_patchouli_quietmoon2a.mdx')))]]);
    for(const t of TEXTURES)files.set('war3mapImported\\'+t,fs.readFileSync(path.join(ASSETS,'war3mapImported',t)));
    const changes=[...files].map(([name,output])=>{
        const file=path.join(directory,...name.split('\\'));
        return {name,file,output,input:fs.existsSync(file)?fs.readFileSync(file):null};
    });
    const file=path.join(directory,'war3map.imp'),input=fs.readFileSync(file);
    changes.push({name:'war3map.imp',file,input,output:[...files.keys()].reduce(registerImport,input)});
    return changes;
}
if(require.main===module){
    const directory=process.argv[2];if(!directory)throw Error('Editable map directory required');
    const changes=prepare(directory),check=process.argv.includes('--check');
    if(!check){
        const backup=path.resolve(__dirname,'../../output/waypoint-assets-backup');fs.mkdirSync(backup,{recursive:true});
        for(const c of changes){
            const now=fs.existsSync(c.file)?fs.readFileSync(c.file):null;
            if(now===null?c.input!==null:!now.equals(c.input||Buffer.alloc(0)))throw Error('Map changed during preparation: '+c.name);
        }
        for(const c of changes)if(!c.input?.equals(c.output)){
            if(c.input){
                const dest=path.join(backup,path.basename(c.file)+'.'+N.hash(c.input)+'.bak');
                if(!fs.existsSync(dest))fs.writeFileSync(dest,c.input);
            }
            fs.mkdirSync(path.dirname(c.file),{recursive:true});fs.writeFileSync(c.file,c.output);
        }
        if(prepare(directory).some(c=>!c.input?.equals(c.output)))throw Error('Asset verification failed');
    }
    for(const c of changes)console.log(`${check?'Preview':'Verified'} ${c.name}: ${c.input?.equals(c.output)?'already current':'updated asset/import'}`);
}
module.exports={build,prepare,MODEL,TEXTURES};
