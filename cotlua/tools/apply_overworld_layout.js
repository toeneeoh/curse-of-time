// Apply once to the exact audited native data; repeated applications are no-ops.
// node cotlua/tools/apply_overworld_layout.js <editable-map-directory> [--check]
'use strict';
const fs=require('node:fs'),path=require('node:path'),N=require('./overworld_native');
const patch=require('../assets/overworld/native_patch.json');
const directory=process.argv[2];if(!directory)throw Error('Editable map directory required');
const changes=N.preparePatch(directory,patch),check=process.argv.includes('--check');
if(!check){
    const backup=path.resolve(__dirname,'../../output/overworld-backup');fs.mkdirSync(backup,{recursive:true});
    for(const c of changes)if(c.changed){
        const file=path.join(backup,c.name+'.'+N.hash(c.input)+'.bak');if(!fs.existsSync(file))fs.writeFileSync(file,c.input);
    }
    // Validate every input before touching any of them.
    for(const c of changes)if(!fs.readFileSync(c.file).equals(c.input))throw Error('Map changed during preparation: '+c.name);
    for(const c of changes)if(c.changed)fs.writeFileSync(c.file,c.output);
    for(const c of changes)if(!fs.readFileSync(c.file).equals(c.output))throw Error('Write verification failed: '+c.name);
}
for(const c of changes)console.log(`${check?'Preview':'Verified'} ${c.name}: ${c.changed?'updated terrain/object data':'already current'}`);
