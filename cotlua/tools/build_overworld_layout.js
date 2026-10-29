// Stage bounded native terrain/scenery edits and a hash-guarded application patch.
// Requires MeasureOverworldModels' Stand geometry. Never writes the input map.
// node cotlua/tools/build_overworld_layout.js <map-directory> <measured.json>
'use strict';
const fs=require('node:fs'),path=require('node:path'),N=require('./overworld_native');
const {sidePaths}=require('./xallarath_side_paths');
const presentation=require('./update_boss_presentation');
const {MODEL:WAYPOINT_MODEL}=require('./update_waypoint_assets');
const ASSETS=path.resolve(__dirname,'../assets/overworld');
const OUTPUT=path.resolve(__dirname,'../../output/overworld');
const SITES=[
    {id:1,name:'Town',x:1152,y:800,arrivalX:1152,arrivalY:608},
    {id:2,name:'Cave Voyagers',faction:1,x:14272,y:10216,arrivalX:14448,arrivalY:10336,
        cx:14528,cy:10496,leaderX:14248,leaderY:10696,theme:'quarry'},
    {id:3,name:'Stormwatch',faction:2,x:0,y:14312,arrivalX:176,arrivalY:14432,
        cx:256,cy:14592,leaderX:-24,leaderY:14792,theme:'observatory'},
    {id:4,name:'Ashen Vanguard',faction:3,x:-9216,y:-13464,arrivalX:-9040,arrivalY:-13344,
        cx:-8960,cy:-13184,leaderX:-9240,leaderY:-12984,theme:'lodge'},
];
const MODELS={
    D02Y:'NorthrendWall',D02Z:'NorthrendWall',D02W:'NorthrendWall',D02X:'NorthrendWall',
    D01G:'WoodWall135',D0E5:'Barrens Large Rock',D07Q:'Good Tent',D087:'MedMines',
    D085:'LumberMill',D02G:'Crate',D07T:'ConjuringTower',D017:'DragonmawBannerHQ',
};
function points(model){return model.triangles.flatMap(t=>[t.slice(1,4),t.slice(4,7),t.slice(7,10)]);}
function measure(model){const ps=points(model);return {hull:N.hull(ps),bounds:[0,1,2].map(a=>[Math.min(...ps.map(p=>p[a])),Math.max(...ps.map(p=>p[a]))])};}
function ray(tris,x,y){
    let z=-Infinity;
    for(const t of tris){const [a,b,c]=t;const det=(b[1]-c[1])*(a[0]-c[0])+(c[0]-b[0])*(a[1]-c[1]);
        if(Math.abs(det)<1e-6)continue;
        const u=((b[1]-c[1])*(x-c[0])+(c[0]-b[0])*(y-c[1]))/det,v=((c[1]-a[1])*(x-c[0])+(a[0]-c[0])*(y-c[1]))/det;
        if(u>=-1e-5&&v>=-1e-5&&u+v<=1.00001)z=Math.max(z,u*a[2]+v*b[2]+(1-u-v)*c[2]);
    }return z;
}
function surface(model,materials){return model.triangles.filter(t=>materials.includes(t[0])).map(t=>[t.slice(1,4),t.slice(4,7),t.slice(7,10)]).filter(([a,b,c])=>{
    const u=b.map((v,i)=>v-a[i]),v=c.map((v,i)=>v-a[i]),cross=[u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0]];
    return cross[2]/Math.hypot(...cross)>.7;
});}
function localXY(r,x,y){const dx=x-r.x,dy=y-r.y,c=Math.cos(r.angle),s=Math.sin(r.angle),k=r.modelScale??1;return [(dx*c+dy*s)/(r.scale[0]*k),(-dx*s+dy*c)/(r.scale[1]*k)];}
function raster(wp,t,bounds,callback){
    const lo=wp.cell(bounds[0],bounds[1]),hi=wp.cell(bounds[2],bounds[3]);
    for(let iy=lo.y;iy<=hi.y;iy++)for(let ix=lo.x;ix<=hi.x;ix++)callback(t.ox+(ix+.5)*32,t.oy+(iy+.5)*32,ix,iy);
}
function extent(poly,pad=0){return [Math.min(...poly.map(p=>p[0]))-pad,Math.min(...poly.map(p=>p[1]))-pad,Math.max(...poly.map(p=>p[0]))+pad,Math.max(...poly.map(p=>p[1]))+pad];}
function vertices(t,bounds,callback){
    for(let iy=Math.ceil((bounds[1]-t.oy)/128);iy<=Math.floor((bounds[3]-t.oy)/128);iy++)
        for(let ix=Math.ceil((bounds[0]-t.ox)/128);ix<=Math.floor((bounds[2]-t.ox)/128);ix++)callback(t.ox+ix*128,t.oy+iy*128,ix,iy);
}
function build(directory,measurementFile){
    fs.mkdirSync(ASSETS,{recursive:true});fs.mkdirSync(OUTPUT,{recursive:true});
    const measured=JSON.parse(fs.readFileSync(measurementFile,'utf8'));
    const names=['war3map.w3e','war3map.wpm','war3map.doo','war3map.w3d','war3map.w3b','war3map.w3u','war3mapSkin.w3u'];
    const priorFile=path.join(ASSETS,'native_patch.json');
    const prior=fs.existsSync(priorFile)?JSON.parse(fs.readFileSync(priorFile,'utf8')):null;
    // Always rebuild from the original audit, including when correcting our own
    // previous applied output. Never restore over an unrecognized owner edit.
    const before=Object.fromEntries(names.map(n=>{
        const input=fs.readFileSync(path.join(directory,n)),p=prior?.files[n],h=N.hash(input);
        if(!p||h===p.before)return [n,input];
        if(![p.after,...(p.previous||[])].includes(h))throw Error('Native data changed outside this patch: '+n);
        const backup=path.resolve(OUTPUT,'../overworld-backup',n+'.'+p.before+'.bak');
        const original=fs.readFileSync(backup);if(N.hash(original)!==p.before)throw Error('Invalid original backup '+n);
        return [n,original];
    }));
    const t=N.terrain(before['war3map.w3e']),wp=N.pathing(before['war3map.wpm'],t),doo=N.placements(before['war3map.doo']);
    const doodads=N.objects(before['war3map.w3d'],true),units=N.objects(before['war3map.w3u']);
    const definitions=Object.fromEntries(doodads.tables.flat().map(r=>[r.id,Object.fromEntries(r.fields.map(f=>[f.field,f.value]))]));
    const report={version:2,sites:SITES,removed:[],added:[],heightSupports:[],terrainVertices:0,pathingCells:0,
        texturePolicy:'Every original texture, variation, water and cliff byte is preserved.'};
    const geometry={};
    for(const name of Object.values(MODELS)) {
        const file=path.join(directory,'war3mapImported',name+'.mdx');
        geometry[name]={sha256:N.hash(fs.readFileSync(file)),...measure(measured[name])};
    }
    // Reuse authored definitions, model paths, colors and rotation policies.
    // In particular, do not convert any visible Xallarath doodad to a destructible.
    for(const id of Object.keys(MODELS))if(!definitions[id])throw Error('Missing authored scenery '+id);
    N.addObject(units,'ncop','nWPT',{
        unam:[3,'Waypoint'],umdl:[3,WAYPOINT_MODEL],
        usca:[1,.8],ussc:[1,1.2],ubdg:[0,1],utyp:[3,'neutral'],uabi:[3,'Avul'],
        upat:[3,''],ucol:[1,0],umvs:[0,0],umvt:[3,'none'],ufoo:[0,0],ufma:[0,0],
        uaen:[0,0],uubs:[3,''],usei:[0,0],usin:[0,0],ushu:[3,''],uhpm:[0,1],
    });
    let editorId=Math.max(...doo.records.map(r=>r.editorId))+1;
    const blockers=[];
    function add(id,x,y,width,angle=0,vertical=1,block=true) {
        const g=geometry[MODELS[id]],modelScale=definitions[id].ddes??1;
        let span=Math.max(g.bounds[0][1]-g.bounds[0][0],g.bounds[1][1]-g.bounds[1][0]);
        if(id==='D01G') {
            // Its Stand bones rotate the fence diagonally relative to model X/Y.
            // Fit the actual long axis, not the unanimated MODL extent or origin.
            let pair, longest=0;
            for(const a of g.hull)for(const b of g.hull){const d=Math.hypot(b[0]-a[0],b[1]-a[1]);if(d>longest){longest=d;pair=[a,b];}}
            const axis=Math.atan2(pair[1][1]-pair[0][1],pair[1][0]-pair[0][0]);
            const projected=g.hull.map(v=>v[0]*Math.cos(axis)+v[1]*Math.sin(axis));
            span=Math.max(...projected)-Math.min(...projected);angle-=axis;vertical*=2.8;
        }
        angle=((angle%(2*Math.PI))+2*Math.PI)%(2*Math.PI);
        const s=width/span,scale=[s/modelScale,s/modelScale,s*vertical/modelScale].map(Math.fround),c=Math.cos(angle),sin=Math.sin(angle);
        const mx=(g.bounds[0][0]+g.bounds[0][1])/2,my=(g.bounds[1][0]+g.bounds[1][1])/2;
        const r=N.placement(id,x-(mx*c-my*sin)*s,y-(mx*sin+my*c)*s,0,angle,scale,editorId++);
        r.modelScale=modelScale;
        r.z=t.at(x,y)-g.bounds[2][0]*scale[2]*modelScale-(id==='D0E5'?30:16);
        r.bytes[44]=6;N.writeTransform(r);
        doo.records.push(r);
        const hull=g.hull.map(v=>N.transform([v[0],v[1],0],r).slice(0,2));
        if(block)blockers.push(hull);
        report.added.push({id,model:MODELS[id],x:r.x,y:r.y,z:r.z,angle,scale,modelScale,hull,
            visibleHeight:(g.bounds[2][1]-g.bounds[2][0])*scale[2]*modelScale,editorId:r.editorId});return r;
    }
    // Courtyard outline, intentionally asymmetric; gate faces the existing south approach.
    const outlines={
        quarry:[[-1000,-760],[1000,-760],[1080,300],[800,800],[-650,900],[-1100,300]],
        observatory:[[-900,-700],[850,-700],[1100,-450],[1100,450],[700,850],[-700,850],[-1100,450],[-1100,-500]],
        lodge:[[-1150,-740],[1100,-740],[1120,650],[300,900],[-1050,800],[-1250,200]],
    };
    for(const site of SITES.filter(s=>s.faction)) {
        const {cx,cy}=site,poly=outlines[site.theme].map(([x,y])=>[x+cx,y+cy]);site.outline=poly;
        const bounds=extent(poly,512),original=N.terrain(before['war3map.w3e']);
        vertices(t,bounds,(x,y,ix,iy)=>{
            // This map packs unrelated custom textures into variation slots.
            // Height work must leave the complete texture/variation tuple alone.
            // Ashen uses its tall fence, rather than an artificial perimeter berm.
            if(site.theme==='lodge')return;
            const d=N.distance(x,y,poly),gate=Math.abs(x-cx)<340&&y<cy-350;
            if(Math.abs(d)>420||gate)return;
            const ridge=Math.exp(-Math.pow(d/220,4));
            const height=128+ridge*(site.theme==='quarry'?384:256);
            t.set(ix,iy,Math.max(original.z(ix,iy),height));
        });
        // A broad, gently graded entrance; retain all unrelated pathing flags.
        raster(wp,t,bounds,(x,y,ix,iy)=>{
            const d=N.distance(x,y,poly),gate=Math.abs(x-cx)<288&&y>cy-1250&&y<cy-500;
            if(d<128||gate)wp.block(ix,iy,false);
        });
        // Remove only replaceable ambient scenery/blockers intersecting the courtyard.
        // Include scaled bounds even when the origin is outside the edited area.
        const ambient=new Set(['ITtw','NTtw','WTst','NPth','IOss','YTpc','YTpb','B002','AOhs','IRrk']);
        doo.records=doo.records.filter(r=>{
            if(!ambient.has(r.id))return true;
            const radius=(r.id==='YTpc'?128:r.id==='B002'?128:200)*Math.max(r.scale[0],r.scale[1]);
            const gate=Math.abs(r.x-cx)<288+radius&&r.y>cy-1250-radius&&r.y<cy-500+radius;
            if(N.distance(r.x,r.y,poly)>radius+100&&!gate)return true;
            report.removed.push({id:r.id,editorId:r.editorId,x:r.x,y:r.y,scaledRadius:radius});return false;
        });
        const wallId=site.theme==='quarry'?'D0E5':site.theme==='observatory'?'D02Y':'D01G';
        for(let i=0;i<poly.length;i++) {
            const a=poly[i],b=poly[(i+1)%poly.length],length=Math.hypot(b[0]-a[0],b[1]-a[1]);
            const step=wallId==='D01G'?260:wallId==='D0E5'?300:270,n=Math.ceil(length/step);
            for(let j=0;j<n;j++) {
                const u=(j+.5)/n,x=a[0]+u*(b[0]-a[0]),y=a[1]+u*(b[1]-a[1]);
                if(i===0&&Math.abs(x-cx)<320)continue;
                let angle=Math.atan2(b[1]-a[1],b[0]-a[0]),id=wallId;
                if(site.theme==='observatory') {
                    const axis=((Math.round(angle/(Math.PI/4))%4)+4)%4;
                    id=['D02Y','D02X','D02Z','D02W'][axis];
                    angle={D02Y:0,D02X:225,D02Z:90,D02W:135}[id]*Math.PI/180;
                }
                add(id,x,y,length/n+34,angle+(wallId==='D0E5'?j*.7:0));
            }
        }
        if(site.theme==='quarry') {
            add('D087',cx-580,cy+430,480,Math.PI*.10);
            add('D085',cx+650,cy+350,330,Math.PI);
        }else if(site.theme==='observatory') {
            add('D07T',cx,cy+570,300,Math.PI*.25);
            add('D07Q',cx-700,cy+370,350,Math.PI*.5);
        }else {
            add('D07Q',cx-650,cy+390,440,Math.PI*.55);
            add('D085',cx+650,cy+390,350,Math.PI);
        }
        for(const [dx,dy,a]of [[650,-380,.2],[735,-280,-.4],[570,-310,1.2]])add('D02G',cx+dx,cy+dy,85,a);
        for(const dx of [-370,370])add('D017',cx+dx,cy-735,70,0,1,false);
    }
    for(const poly of blockers)raster(wp,t,extent(poly,24),(x,y,ix,iy)=>{if(N.distance(x,y,poly)<24)wp.block(ix,iy,true);});

    const platform=doo.records.find(r=>r.id==='B00O'&&r.x>10000&&r.y<-10000),bridge=doo.records.find(r=>r.id==='D08J'&&r.x>10000&&r.y<-10000);
    if(!platform||!bridge)throw Error('Xallarath assembly not found');
    // Read its authored 2.5x default scale, but preserve every placement byte.
    bridge.modelScale=definitions.D08J.ddes;
    if(bridge.modelScale!==2.5)throw Error('Unexpected authored Xallarath bridge scale');
    const bridgeModel=measured.Firelands_Mainbridge_Complete,platformModel=measured.Firelands_Raid_Ragnaros_Platform_Phase0;
    const bridgeLocal=surface(bridgeModel,[6]);
    // The arena uses different materials on its two halves, central trim and stairs.
    // Keep upward deck faces below the surrounding blades, not a material-name guess.
    const platformLocal=surface(platformModel,[0,1,2,3,4,5,6,7,8,9]).filter(tri=>tri.every(v=>v[2]>=95&&v[2]<=135));
    const bridgeWorld=bridgeLocal.map(tri=>tri.map(v=>N.transform(v,bridge))),platformWorld=platformLocal.map(tri=>tri.map(v=>N.transform(v,platform)));
    const sides=sidePaths(measured,doo.records,definitions,ray);
    const fullHull=N.hull([...points(bridgeModel).map(v=>N.transform(v,bridge)),...points(platformModel).map(v=>N.transform(v,platform))]);
    function bridgeFloor(x,y){const [lx,ly]=localXY(bridge,x,y);return lx>=-245&&lx<=280&&Math.abs(ly)<=45?ray(bridgeWorld,x,y):-Infinity;}
    function platformFloor(x,y){
        const [lx,ly]=localXY(platform,x,y);
        const arena=lx>=-185&&lx<=185&&ly>=-145&&ly<=150;
        const stairs=lx>170&&lx<=215&&Math.abs(ly)<=65;
        const northEntry=lx>=20&&lx<=155&&ly>=-205&&ly< -135;
        const westEntry=lx>=-95&&lx<=95&&ly>145&&ly<=215;
        return arena||stairs||northEntry||westEntry?ray(platformWorld,x,y):-Infinity;
    }
    const entrance=N.transform([280,0,0],bridge),approach=N.transform([340,0,0],bridge);
    const sideHull=N.hull(sides.hulls.flatMap(r=>r.hull));
    const navBounds=extent(N.hull([...fullHull,...sideHull]),192);
    raster(wp,t,navBounds,(x,y,ix,iy)=>{
        if(N.distance(x,y,fullHull)>160&&N.distance(x,y,sideHull)>48)return;
        const [lx,ly]=localXY(bridge,x,y),floor=Math.max(bridgeFloor(x,y),platformFloor(x,y),sides.floor(x,y));
        const land=lx>=275&&lx<=350&&Math.abs(ly)<=45;
        if(N.distance(x,y,fullHull)>32&&N.distance(x,y,sideHull)>32&&!land)return;
        wp.block(ix,iy,!(Number.isFinite(floor)||land)||x>16320||y<-16384);
    });
    // Only height-simulation objects may change in this area. Refit existing
    // small invisible platforms where present and fill missing bridge support.
    const bridgeHull=N.hull(points(bridgeModel).map(v=>N.transform(v,bridge)));
    const supportBounds=extent(N.hull([...bridgeHull,...sideHull]),96);
    const supportCandidates=doo.records.filter(r=>['OTip','OTis'].includes(r.id)
        &&r.x>=supportBounds[0]&&r.x<=supportBounds[2]&&r.y>=supportBounds[1]&&r.y<=supportBounds[3]);
    for(const r of supportCandidates) {
        const floor=Math.max(bridgeFloor(r.x,r.y),platformFloor(r.x,r.y),sides.floor(r.x,r.y));
        if(!Number.isFinite(floor))continue;
        const zBefore=r.z;r.z=floor-(r.id==='OTip'?2.9479:1.9479);N.writeTransform(r);
        report.heightSupports.push({id:r.id,editorId:r.editorId,x:r.x,y:r.y,z:r.z,zBefore,action:'refitted'});
    }
    for(let y=Math.ceil(supportBounds[1]/64)*64;y<=supportBounds[3];y+=64)
        for(let x=Math.ceil(supportBounds[0]/64)*64;x<=supportBounds[2];x+=64) {
            const sideFloor=sides.floor(x,y),floor=Math.max(bridgeFloor(x,y),platformFloor(x,y),sideFloor),[px]=localXY(platform,x,y);
            if(!Number.isFinite(floor)||(px<170&&!Number.isFinite(sideFloor)))continue;
            if(supportCandidates.some(r=>Math.abs(r.x-x)<16&&Math.abs(r.y-y)<16))continue;
            const r=N.placement('OTis',x,y,floor-1.9479,0,[1,1,1],editorId++,true);
            r.bytes[44]=6;doo.records.push(r);
            report.heightSupports.push({id:r.id,editorId:r.editorId,x,y,z:r.z,floor,action:'added'});
        }
    report.xallarath={placementPolicy:'All visible scenery and underlying terrain restored byte-for-byte.',sideFloorHulls:sides.hulls,outposts:sides.outposts,
        bridge:{id:bridge.id,x:bridge.x,y:bridge.y,z:bridge.z,angle:bridge.angle,scale:bridge.scale,modelScale:bridge.modelScale},
        bounds:navBounds,entrance,approach,boss:[16080,-16048],bossFloor:platformFloor(16080,-16048),bridgeHull:N.hull(points(bridgeModel).map(v=>N.transform(v,bridge))),
        platformHull:N.hull(points(platformModel).map(v=>N.transform(v,platform)))};
    const after={'war3map.w3e':t.b,'war3map.wpm':wp.b,'war3map.doo':N.encodePlacements(doo),
        'war3map.w3d':before['war3map.w3d'],'war3map.w3b':before['war3map.w3b'],
        'war3map.w3u':presentation.transform(N.encodeObjects(units)),
        'war3mapSkin.w3u':presentation.transform(before['war3mapSkin.w3u'],true)};
    for(let q=t.start;q<t.b.length;q+=8)if(!t.b.subarray(q,q+8).equals(before['war3map.w3e'].subarray(q,q+8)))report.terrainVertices++;
    for(let q=16;q<wp.b.length;q++)if(wp.b[q]!==before['war3map.wpm'][q])report.pathingCells++;
    const patch={version:2,description:'Atlas-preserving camps; Xallarath walking supports and ground ambushers; authored boss icons',files:{}};
    for(const name of names){
        const p=N.makePatch(before[name],after[name]),old=prior?.files[name];
        p.previous=[...new Set([...(old?.previous||[]),...(old?[old.after]:[])])].filter(h=>h!==p.before&&h!==p.after);
        patch.files[name]=p;fs.writeFileSync(path.join(OUTPUT,name),after[name]);
    }
    fs.writeFileSync(path.join(ASSETS,'native_patch.json'),JSON.stringify(patch));
    fs.writeFileSync(path.join(ASSETS,'layout.json'),JSON.stringify(report,null,2)+'\n');
    fs.writeFileSync(path.join(ASSETS,'model_footprints.json'),JSON.stringify(geometry,null,2)+'\n');
    let lua='-- Generated by tools/build_overworld_layout.js; coordinates shared with native terrain.\nOnInit.global("OverworldSites", function()\n    OverworldSites = {\n';
    for(const s of SITES)lua+='        {name = '+JSON.stringify(s.name)+', x = '+s.x+', y = '+s.y+', arrivalX = '+s.arrivalX+', arrivalY = '+s.arrivalY+(s.faction?', faction = '+s.faction+', leaderX = '+s.leaderX+', leaderY = '+s.leaderY:'')+'},\n';
    lua+='    }\nend, Debug and Debug.getLine())\n';
    fs.writeFileSync(path.resolve(__dirname,'../src/config/overworld_sites.lua'),lua);
    let siege='-- Generated from the authored side-platform floor meshes.\nOnInit.global("XallarathLayout", function()\n    XallarathLayout = {outposts = {\n';
    for(const post of sides.outposts){
        siege+='        {name = '+JSON.stringify(post.name)+', x = '+post.x+', y = '+post.y+', z = '+post.z.toFixed(3)+', spawns = {\n';
        for(const p of post.spawns)siege+='            {x = '+p.x+', y = '+p.y+', z = '+p.z.toFixed(3)+'},\n';
        siege+='        }, summon = {x = '+post.summon.x+', y = '+post.summon.y+', z = '+post.summon.z.toFixed(3)+'}},\n';
    }
    siege+='    }}\nend, Debug and Debug.getLine())\n';
    fs.writeFileSync(path.resolve(__dirname,'../src/config/xallarath_layout.lua'),siege);
    console.log(`Staged ${report.added.length} authored scenery placements, ${report.heightSupports.length} invisible height supports; ${report.terrainVertices} height-only vertices, ${report.pathingCells} pathing cells.`);
    return {before,after,report};
}
if(require.main===module){if(!process.argv[2]||!process.argv[3])throw Error('Map and measured geometry required');build(process.argv[2],process.argv[3]);}
module.exports={build,SITES,ray,measure};
