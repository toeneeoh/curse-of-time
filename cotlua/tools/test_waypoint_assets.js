'use strict';
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {chunks}=require('./build_loot_model'),{build,prepare,MODEL,TEXTURES}=require('./update_waypoint_assets');
const N=require('./overworld_native'),zlib=require('node:zlib');
const assets=path.resolve(__dirname,'../assets/waypoint');
const original=fs.readFileSync(path.join(assets,'vfx_patchouli_quietmoon2a.mdx')),output=build(original);
assert(output.equals(build(output)),'Bounds repair must be idempotent');
assert.equal(output.length,original.length);
const source=chunks(original),derived=chunks(output),model=source.find(c=>c.tag==='MODL').body;
for(let i=0;i<source.length;i++){
    assert.equal(source[i].tag,derived[i].tag);
    if(source[i].tag!=='SEQS')assert(source[i].body.equals(derived[i].body),'Unrelated model data changed');
    else for(let p=0;p<source[i].body.length;p+=132){
        assert(source[i].body.subarray(p,p+104).equals(derived[i].body.subarray(p,p+104)),'Animation timing/flags changed');
        assert(derived[i].body.subarray(p+104,p+132).equals(model.subarray(340,368)),'Missing animation bounds');
    }
}
const seq=derived.find(c=>c.tag==='SEQS').body;
assert.equal(seq.toString('ascii',0,80).split('\0')[0],'Stand');assert.equal(seq.readUInt32LE(92),0,'Stand must loop');
const textures=source.find(c=>c.tag==='TEXS').body;
const names=[];for(let p=0;p<textures.length;p+=268)names.push(textures.toString('utf8',p+4,p+264).split('\0')[0]);
for(const name of TEXTURES){
    assert(names.includes('war3mapImported\\'+name));
    assert(['BLP1','BLP2'].includes(fs.readFileSync(path.join(assets,'war3mapImported',name)).toString('ascii',0,4)));
}
const native=require('../assets/overworld/native_patch.json');
const units=N.objects(zlib.gunzipSync(Buffer.from(native.files['war3map.w3u'].data,'base64'))).tables.flat();
assert.equal(units.find(r=>r.id==='nWPT').fields.find(f=>f.field==='umdl').value,MODEL);
if(process.argv[2])assert(prepare(process.argv[2]).every(c=>c.input?.equals(c.output)),'Assets/import manifest not installed');
console.log('PASS: looping Stand, repaired sequence bounds, intact original model data, all custom textures and native waypoint model path.');
