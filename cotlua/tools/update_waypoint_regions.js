// Add movable waypoint editor regions and their generated Lua rect declarations.
// Existing regions, including moved/resized waypoint regions, are preserved.
// node cotlua/tools/update_waypoint_regions.js <editable-map-directory> [--check]
'use strict';
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const N=require('./overworld_native'),SITES=require('../assets/overworld/sites.json');
function regions(input){
    assert.equal(input.readUInt32LE(0),7,'Expected this map\'s version-7 region file');
    let p=8;const records=[];
    function string(){const end=input.indexOf(0,p);assert(end>=p,'Unterminated region string');const s=input.toString('utf8',p,end);p=end+1;return s;}
    for(let i=0;i<input.readUInt32LE(4);i++){
        const start=p,bounds=Array.from({length:4},(_,n)=>input.readFloatLE(p+n*4));p+=16;
        assert(bounds.every(Number.isFinite)&&bounds[0]<bounds[2]&&bounds[1]<bounds[3],'Invalid region bounds');
        const name=string(),idOffset=p-start,id=input.readUInt32LE(p),weather=input.readUInt32LE(p+4);p+=8;
        const sound=string();
        // Preserve the color and the eight additional version-7 metadata bytes.
        p+=12;assert(p<=input.length,'Truncated region record');
        records.push({bounds,name,id,idOffset,weather,sound,bytes:input.subarray(start,p)});
    }
    assert.equal(p,input.length,'Region file length mismatch');
    return {version:7,records};
}
function encode(data){return Buffer.concat([N.int(data.version),N.int(data.records.length),...data.records.map(r=>r.bytes)]);}
function ensure(input,sites=SITES){
    const data=regions(input),template=data.records.find(r=>r.weather===0&&r.sound==='');
    assert(template,'Missing neutral region template');
    const ids=new Set(data.records.map(r=>r.id));assert.equal(ids.size,data.records.length,'Duplicate region IDs');
    let nextId=Math.max(...ids)+1;
    for(const site of sites){
        const found=data.records.filter(r=>r.name===site.regionName);
        assert(found.length<=1,'Duplicate waypoint region '+site.regionName);
        if(found.length)continue;
        const bounds=site.bounds||[site.x-128,site.y-128,site.x+128,site.y+128],position=Buffer.alloc(16);
        bounds.forEach((v,i)=>position.writeFloatLE(v,i*4));
        const tail=Buffer.from(template.bytes.subarray(template.idOffset));tail.writeUInt32LE(nextId++,0);
        data.records.push({bytes:Buffer.concat([position,Buffer.from(site.regionName+'\0'),tail])});
    }
    return encode(data);
}
function script(input,data,sites=SITES){
    let text=input.toString('utf8');const newline=text.includes('\r\n')?'\r\n':'\n';
    const match=/function CreateRegions\(\)\r?\n([\s\S]*?)\r?\nend/.exec(text);
    assert(match,'Missing generated CreateRegions function');
    let body=match[1],declarations=[];
    for(const site of sites){
        const region=data.records.find(r=>r.name===site.regionName);assert(region,'Missing editor region');
        const line=site.regionGlobal+' = Rect('+region.bounds.join(', ')+')';
        const assignment=new RegExp('^'+site.regionGlobal+'\\s*=\\s*Rect\\([^\\r\\n]*\\)[ \\t]*$','m');
        if(assignment.test(body))body=body.replace(assignment,line);
        else body+=newline+line;
        if(!new RegExp('^'+site.regionGlobal+'\\s*=\\s*nil[ \\t]*\\r?$','m').test(text))declarations.push(site.regionGlobal+' = nil');
    }
    text=text.slice(0,match.index)+match[0].replace(match[1],body)+text.slice(match.index+match[0].length);
    if(declarations.length){const bom=text.startsWith('\uFEFF')?'\uFEFF':'';text=bom+declarations.join(newline)+newline+text.slice(bom.length);}
    return Buffer.from(text);
}
function prepare(directory){
    const file=path.join(directory,'war3map.w3r'),input=fs.readFileSync(file),output=ensure(input);
    const lua=path.join(directory,'war3map.lua'),original=fs.readFileSync(lua);
    return [{name:'war3map.w3r',file,input,output},{name:'war3map.lua',file:lua,input:original,output:script(original,regions(output))}];
}
if(require.main===module){
    const directory=process.argv[2];if(!directory)throw Error('Editable map directory required');
    const changes=prepare(directory),check=process.argv.includes('--check');
    if(!check){
        const backup=path.resolve(__dirname,'../../output/waypoint-regions-backup');fs.mkdirSync(backup,{recursive:true});
        for(const c of changes)assert(fs.readFileSync(c.file).equals(c.input),'Map changed during preparation');
        for(const c of changes)if(!c.input.equals(c.output)){
            const dest=path.join(backup,c.name+'.'+N.hash(c.input)+'.bak');if(!fs.existsSync(dest))fs.writeFileSync(dest,c.input);
            fs.writeFileSync(c.file,c.output);
        }
        assert(prepare(directory).every(c=>c.input.equals(c.output)),'Written region verification failed');
    }
    for(const c of changes)console.log(`${check?'Preview':'Verified'} ${c.name}: ${c.input.equals(c.output)?'already current':'waypoint regions updated'}`);
    for(const site of SITES)console.log(site.regionName+': '+site.regionGlobal);
}
module.exports={regions,encode,ensure,script,prepare};
