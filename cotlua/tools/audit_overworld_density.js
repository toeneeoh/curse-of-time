// Read-only audit of source spawn counts, authored rectangles and native WPM.
// WPM coverage excludes runtime collision/occupancy and is not an engine test.
// node cotlua/tools/audit_overworld_density.js <editable-map-directory>
'use strict';
const fs=require('node:fs'),path=require('node:path'),N=require('./overworld_native');
const root=path.resolve(__dirname,'..');
function audit(dir){
    const read=p=>fs.readFileSync(p,'utf8');
    const script=read(path.join(dir,'war3map.lua'));
    const regions=Object.fromEntries([...script.matchAll(/(gg_rct_\w+)\s*=\s*Rect\(([-\d., ]+)\)/g)].map(m=>[m[1],m[2].split(',').map(Number)]));
    const mapping=Object.fromEntries([...read(path.join(root,'src/gameplay/world/regions.lua')).matchAll(/RegionCount\[(\d+)\]\s*=\s*(gg_rct_\w+)/g)].map(m=>[Number(m[1]),m[2]]));
    const counts=[...read(path.join(root,'src/gameplay/world/units.lua')).matchAll(/setup_unit\(FourCC\('(.{4})'\),\s*(\d+),\s*(\d+),\s*([01])\)\s*--\s*(.+)/g)].map(m=>({id:m[1],count:+m[2],group:+m[3],mode:+m[4],name:m[5].trim()}));
    const unitData=N.objects(fs.readFileSync(path.join(dir,'war3map.w3u'))).tables.flat();
    const terrain=N.terrain(fs.readFileSync(path.join(dir,'war3map.w3e'))),wp=N.pathing(fs.readFileSync(path.join(dir,'war3map.wpm')),terrain);
    const grouped=[];
    for(const mode of [0,1])for(const group of [...new Set(counts.filter(c=>c.mode===mode).map(c=>c.group))]){
        const units=counts.filter(c=>c.mode===mode&&c.group===group);
        const covered=new Set();
        const names=[];for(let n=group*25;mapping[n];n++)names.push(mapping[n]);
        const sites=names.map(name=>{
            const rect=regions[name];if(!rect)throw Error('Missing region '+name);
            const [x0,y0,x1,y1]=rect;let open=0,samples=0;
            for(let y=Math.ceil((y0-32)/64)*64+32;y<y1;y+=64)
                for(let x=Math.ceil((x0-32)/64)*64+32;x<x1;x+=64){
                const c=wp.cell(x,y);samples++;if(!(wp.b[wp.offset(c.x,c.y)]&2)){
                    open++;covered.add(Math.floor(x/64)+','+Math.floor(y/64));
                }
            }
            const area=(x1-x0)*(y1-y0),walkableArea=open*4096;
            return {name,rect,area,walkableArea,expectedCount:units.reduce((sum,c)=>sum+c.count,0)/names.length};
        });
        const total=units.reduce((n,u)=>n+u.count,0);
        const area=sites.reduce((n,s)=>n+s.walkableArea,0);
        const detail=units.map(u=>{
            const r=unitData.find(r=>r.id===u.id);if(!r)throw Error('Missing unit '+u.id);
            const f=Object.fromEntries(r.fields.map(f=>[f.field,f.value]));
            return {...u,level:f.ulev??null,hp:f.uhpm??null,armor:f.udef??null,damage:f.ua1b??null};
        });
        const unionWalkableArea=covered.size*4096;
        grouped.push({mode,group,total,walkableArea:area,unionWalkableArea,densityPerMillion:1e6*total/unionWalkableArea,units:detail,regions:sites});
    }
    const result={notes:'Authored rectangles from editable war3map.lua with WPM walkable-area samples at 64-unit spacing. Excludes destructible footprints, runtime units and reachability.',groups:grouped};
    const output=path.resolve(root,'../output/overworld-density.json');
    fs.mkdirSync(path.dirname(output),{recursive:true});
    fs.writeFileSync(output,JSON.stringify(result,null,2)+'\n');
    for(const g of grouped.filter(g=>g.mode===1))console.log(`${g.units.map(u=>u.name).join(' / ')}: ${g.total} units, ${(g.walkableArea/1e6).toFixed(2)}M walkable area, ${g.densityPerMillion.toFixed(2)}/M, levels ${g.units.map(u=>u.level).join('/')}`);
    return result;
}
if(require.main===module){if(!process.argv[2])throw Error('Editable map directory required');audit(process.argv[2]);}
module.exports={audit};
