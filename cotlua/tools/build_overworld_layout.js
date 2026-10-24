// Stage bounded native terrain/scenery edits and a hash-guarded application patch.
// Requires MeasureOverworldModels' Stand geometry. Never writes the input map.
// node cotlua/tools/build_overworld_layout.js <map-directory> <measured.json>
'use strict';
const fs=require('node:fs'),path=require('node:path'),N=require('./overworld_native');
const {chunks}=require('./build_loot_model');
const ASSETS=path.resolve(__dirname,'../assets/overworld');
const OUTPUT=path.resolve(__dirname,'../../output/overworld');
const SITES=[
    {id:1,name:'Town',x:1152,y:800,arrivalX:1152,arrivalY:608},
    {id:2,name:'Cave Voyagers',faction:1,x:14272,y:10216,arrivalX:14448,arrivalY:10336,
        cx:14528,cy:10496,leaderX:14248,leaderY:10696,theme:'quarry',tile:'Adrd'},
    {id:3,name:'Stormwatch',faction:2,x:0,y:14312,arrivalX:176,arrivalY:14432,
        cx:256,cy:14592,leaderX:-24,leaderY:14792,theme:'observatory',tile:'Ywmb'},
    {id:4,name:'Ashen Vanguard',faction:3,x:-9216,y:-13464,arrivalX:-9040,arrivalY:-13344,
        cx:-8960,cy:-13184,leaderX:-9240,leaderY:-12984,theme:'lodge',tile:'Adrd'},
];
const MODELS={
    dOW1:'NorthrendWall',dOW2:'WoodWall135',dOR1:'Barrens Large Rock',dOT1:'Good Tent',
    dOM1:'MedMines',dOL1:'LumberMill',dOC1:'Crate',dOS1:'Gondolin_Tower',dOB1:'DragonmawBannerHQ',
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
function localXY(r,x,y){const dx=x-r.x,dy=y-r.y,c=Math.cos(r.angle),s=Math.sin(r.angle);return [(dx*c+dy*s)/r.scale[0],(-dx*s+dy*c)/r.scale[1]];}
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
    const names=['war3map.w3e','war3map.wpm','war3map.doo','war3map.w3d','war3map.w3b','war3map.w3u'];
    const before=Object.fromEntries(names.map(n=>[n,fs.readFileSync(path.join(directory,n))]));
    const t=N.terrain(before['war3map.w3e']),wp=N.pathing(before['war3map.wpm'],t),doo=N.placements(before['war3map.doo']);
    const doodads=N.objects(before['war3map.w3d'],true),destructibles=N.objects(before['war3map.w3b']),units=N.objects(before['war3map.w3u']);
    const report={sites:SITES,removed:[],added:[],terrainVertices:0,pathingCells:0};
    const geometry={};
    for(const name of Object.values(MODELS)) {
        const file=path.join(directory,'war3mapImported',name+'.mdx');
        geometry[name]={sha256:N.hash(fs.readFileSync(file)),...measure(measured[name])};
    }
    for(const [id,name]of Object.entries(MODELS))N.addObject(doodads,'LOam',id,{
        dnam:[3,'Overworld - '+name],dfil:[3,'war3mapImported\\'+name+'.mdx'],dptx:[3,''],dvar:[0,1],
        ddes:[1,1],dmis:[1,.01],dmas:[1,100],dsel:[1,0],dshd:[0,0],
    });
    N.addObject(destructibles,'LOcg','B0XB',{
        bnam:[3,'Xallarath Walkable Bridge'],bfil:[3,'war3mapImported\\Firelands_Mainbridge_Complete.mdx'],
        bptx:[3,''],bwal:[0,1],bvar:[0,1],bsel:[1,0],bshd:[3,''],bmis:[1,.01],bmas:[1,10],
        btxf:[3,''],btxi:[0,0],bcpd:[0,0],bflo:[0,0],btil:[0,0],bfxr:[1,0],bfra:[1,0],
    });
    N.addObject(units,'ncop','nWPT',{
        unam:[3,'Waypoint'],umdl:[3,'Doodads\\Cinematic\\CircleOfPower\\CircleOfPower.mdl'],
        usca:[1,.8],ussc:[1,1.2],ubdg:[0,1],utyp:[3,'neutral'],uabi:[3,'Avul'],
        upat:[3,''],ucol:[1,0],umvs:[0,0],umvt:[3,'none'],ufoo:[0,0],ufma:[0,0],
        uaen:[0,0],uubs:[3,''],usei:[0,0],usin:[0,0],ushu:[3,''],uhpm:[0,1],
    });
    let editorId=Math.max(...doo.records.map(r=>r.editorId))+1;
    const blockers=[];
    function add(id,x,y,width,angle=0,vertical=1,block=true) {
        const g=geometry[MODELS[id]];
        let span=Math.max(g.bounds[0][1]-g.bounds[0][0],g.bounds[1][1]-g.bounds[1][0]);
        if(id==='dOW2') {
            // Its Stand bones rotate the fence diagonally relative to model X/Y.
            // Fit the actual long axis, not the unanimated MODL extent or origin.
            let pair, longest=0;
            for(const a of g.hull)for(const b of g.hull){const d=Math.hypot(b[0]-a[0],b[1]-a[1]);if(d>longest){longest=d;pair=[a,b];}}
            const axis=Math.atan2(pair[1][1]-pair[0][1],pair[1][0]-pair[0][0]);
            const projected=g.hull.map(v=>v[0]*Math.cos(axis)+v[1]*Math.sin(axis));
            span=Math.max(...projected)-Math.min(...projected);angle-=axis;vertical*=1.4;
        }
        const s=width/span,scale=[s,s,s*vertical],c=Math.cos(angle),sin=Math.sin(angle);
        const mx=(g.bounds[0][0]+g.bounds[0][1])/2,my=(g.bounds[1][0]+g.bounds[1][1])/2;
        const r=N.placement(id,x-(mx*c-my*sin)*s,y-(mx*sin+my*c)*s,0,angle,scale,editorId++);
        r.z=t.at(x,y)-g.bounds[2][0]*scale[2]-(id==='dOR1'?20:2);N.writeTransform(r);
        doo.records.push(r);
        const hull=g.hull.map(v=>N.transform([v[0],v[1],0],r).slice(0,2));
        if(block)blockers.push(hull);
        report.added.push({id,x:r.x,y:r.y,z:r.z,angle,scale,hull,editorId:r.editorId});return r;
    }
    // Courtyard outline, intentionally asymmetric; gate faces the existing south approach.
    const outlines={
        quarry:[[-1000,-760],[1000,-760],[1080,300],[800,800],[-650,900],[-1100,300]],
        observatory:[[-950,-700],[900,-700],[1080,-350],[1080,400],[650,850],[-700,850],[-1100,300],[-1100,-350]],
        lodge:[[-1150,-740],[1100,-740],[1120,650],[300,900],[-1050,800],[-1250,200]],
    };
    for(const site of SITES.filter(s=>s.faction)) {
        const {cx,cy}=site,poly=outlines[site.theme].map(([x,y])=>[x+cx,y+cy]);site.outline=poly;
        const bounds=extent(poly,512),original=N.terrain(before['war3map.w3e']);
        vertices(t,bounds,(x,y,ix,iy)=>{
            const d=N.distance(x,y,poly),gate=Math.abs(x-cx)<300&&y<cy-400;
            if(d>300)return;
            const weight=Math.max(0,Math.min(1,(300-d)/300));
            let target=128;
            if(!gate)target+=Math.max(0,1-Math.abs(d+25)/180)*(site.theme==='quarry'?100:45);
            // Normalize old courtyard cliffs as well as their displayed world heights.
            if(d<100){const q=t.offset(ix,iy);t.b[q+7]=(t.b[q+7]&0xf0)|3;}
            let tile=d<-160?site.tile:(d<100?'Adrd':null);
            if(d<-160) {
                const dx=x-cx,dy=y-cy,path=Math.abs(dx)<160||Math.abs(dy-180)<145;
                if(site.theme==='quarry'&&dy>180&&dx<-250)tile='Irbk';
                else if(site.theme==='observatory'&&path)tile='Irbk';
                else if(site.theme==='lodge'&&!path&&dy>-480)tile='Ngrs';
            }
            t.set(ix,iy,original.z(ix,iy)*(1-weight)+target*weight,tile);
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
        const wallId=site.theme==='quarry'?'dOR1':site.theme==='observatory'?'dOW1':'dOW2';
        for(let i=0;i<poly.length;i++) {
            const a=poly[i],b=poly[(i+1)%poly.length],length=Math.hypot(b[0]-a[0],b[1]-a[1]);
            const step=wallId==='dOW2'?260:wallId==='dOR1'?300:270,n=Math.ceil(length/step);
            for(let j=0;j<n;j++) {
                const u=(j+.5)/n,x=a[0]+u*(b[0]-a[0]),y=a[1]+u*(b[1]-a[1]);
                if(i===0&&Math.abs(x-cx)<320)continue;
                add(wallId,x,y,length/n+34,Math.atan2(b[1]-a[1],b[0]-a[0])+(wallId==='dOR1'?j*.7:0));
            }
        }
        if(site.theme==='quarry') {
            add('dOM1',cx-580,cy+430,480,Math.PI*.10);
            add('dOL1',cx+650,cy+350,330,Math.PI);
        }else if(site.theme==='observatory') {
            add('dOS1',cx,cy+570,170,Math.PI*.25);
            add('dOT1',cx-700,cy+370,350,Math.PI*.5);
        }else {
            add('dOT1',cx-650,cy+390,440,Math.PI*.55);
            add('dOL1',cx+650,cy+390,350,Math.PI);
        }
        for(const [dx,dy,a]of [[650,-380,.2],[735,-280,-.4],[570,-310,1.2]])add('dOC1',cx+dx,cy+dy,85,a);
        for(const dx of [-370,370])add('dOB1',cx+dx,cy-735,70,0,1,false);
    }
    for(const poly of blockers)raster(wp,t,extent(poly,24),(x,y,ix,iy)=>{if(N.distance(x,y,poly)<24)wp.block(ix,iy,true);});

    const platform=doo.records.find(r=>r.id==='B00O'&&r.x>10000&&r.y<-10000),bridge=doo.records.find(r=>r.id==='D08J'&&r.x>10000&&r.y<-10000);
    if(!platform||!bridge)throw Error('Xallarath assembly not found');
    const bridgeBefore={x:bridge.x,y:bridge.y,z:bridge.z,scale:bridge.scale};
    bridge.id='B0XB';bridge.x+=75;bridge.y+=75;bridge.z=245;bridge.scale=[2.9,1.8,1];bridge.bytes[45]=100;N.writeTransform(bridge);
    const bridgeModel=measured.Firelands_Mainbridge_Complete,platformModel=measured.Firelands_Raid_Ragnaros_Platform_Phase0;
    const bridgeLocal=surface(bridgeModel,[6]);
    // The arena uses different materials on its two halves, central trim and stairs.
    // Keep upward deck faces below the surrounding blades, not a material-name guess.
    const platformLocal=surface(platformModel,[0,1,2,3,4,5,6,7,8,9]).filter(tri=>tri.every(v=>v[2]>=95&&v[2]<=135));
    const bridgeWorld=bridgeLocal.map(tri=>tri.map(v=>N.transform(v,bridge))),platformWorld=platformLocal.map(tri=>tri.map(v=>N.transform(v,platform)));
    const fullHull=N.hull([...points(bridgeModel).map(v=>N.transform(v,bridge)),...points(platformModel).map(v=>N.transform(v,platform))]);
    function bridgeFloor(x,y){const [lx,ly]=localXY(bridge,x,y);return lx>=-245&&lx<=280&&Math.abs(ly)<=45?ray(bridgeWorld,x,y):-Infinity;}
    function platformFloor(x,y){const [lx,ly]=localXY(platform,x,y);return lx>=-185&&lx<=185&&ly>=-145&&ly<=150?ray(platformWorld,x,y):-Infinity;}
    const entrance=N.transform([280,0,0],bridge),approach=N.transform([410,0,0],bridge);
    const xallBounds=extent(fullHull,64);
    vertices(t,xallBounds,(x,y,ix,iy)=>{
        if(N.distance(x,y,fullHull)>64)return;
        const [lx,ly]=localXY(bridge,x,y);
        let height=225;
        if(lx>220&&Math.abs(ly)<130){const u=Math.max(0,Math.min(1,(lx-280)/130));height=(245+141.5)*(1-u)+337*u-8;}
        const d=N.distance(x,y,fullHull),weight=Math.min(1,Math.max(0,(64-d)/128));
        t.set(ix,iy,t.z(ix,iy)*(1-weight)+height*weight);
    });
    // Grade the northern landfall into existing terrain, outside the model hull too.
    const approachPoly=[N.transform([245,-90,0],bridge),N.transform([440,-90,0],bridge),N.transform([440,90,0],bridge),N.transform([245,90,0],bridge)].map(v=>v.slice(0,2));
    vertices(t,extent(approachPoly,128),(x,y,ix,iy)=>{
        const [lx,ly]=localXY(bridge,x,y);if(lx<245||lx>440||Math.abs(ly)>155)return;
        const u=Math.max(0,Math.min(1,(lx-280)/160)),target=(245+141.5)*(1-u)+337*u;
        const weight=Math.min(1,(155-Math.abs(ly))/65);t.set(ix,iy,t.z(ix,iy)*(1-weight)+(target-4)*weight,'Irbk');
    });
    const navBounds=extent(fullHull,64);
    raster(wp,t,navBounds,(x,y,ix,iy)=>{
        if(N.distance(x,y,fullHull)>32)return;
        const [lx,ly]=localXY(bridge,x,y),floor=Math.max(bridgeFloor(x,y),platformFloor(x,y));
        const land=lx>=275&&lx<=440&&Math.abs(ly)<=45;
        wp.block(ix,iy,!(Number.isFinite(floor)||land)||x>16320||y<-16384);
    });
    raster(wp,t,extent(approachPoly),(x,y,ix,iy)=>{const [lx,ly]=localXY(bridge,x,y);if(lx>=275&&lx<=440&&Math.abs(ly)<=45)wp.block(ix,iy,false);});
    report.xallarath={bridgeBefore,bridgeAfter:{x:bridge.x,y:bridge.y,z:bridge.z,angle:bridge.angle,scale:bridge.scale},
        bounds:navBounds,entrance,approach,boss:[16080,-16048],bossFloor:platformFloor(16080,-16048),bridgeHull:N.hull(points(bridgeModel).map(v=>N.transform(v,bridge))),
        platformHull:N.hull(points(platformModel).map(v=>N.transform(v,platform)))};
    const after={'war3map.w3e':t.b,'war3map.wpm':wp.b,'war3map.doo':N.encodePlacements(doo),
        'war3map.w3d':N.encodeObjects(doodads),'war3map.w3b':N.encodeObjects(destructibles),'war3map.w3u':N.encodeObjects(units)};
    for(let q=t.start;q<t.b.length;q+=8)if(!t.b.subarray(q,q+8).equals(before['war3map.w3e'].subarray(q,q+8)))report.terrainVertices++;
    for(let q=16;q<wp.b.length;q++)if(wp.b[q]!==before['war3map.wpm'][q])report.pathingCells++;
    const patch={version:1,description:'Enclosed overworld faction camps, Xallarath walking route and waypoint object',files:{}};
    for(const name of names){patch.files[name]=N.makePatch(before[name],after[name]);fs.writeFileSync(path.join(OUTPUT,name),after[name]);}
    fs.writeFileSync(path.join(ASSETS,'native_patch.json'),JSON.stringify(patch));
    fs.writeFileSync(path.join(ASSETS,'layout.json'),JSON.stringify(report,null,2)+'\n');
    fs.writeFileSync(path.join(ASSETS,'model_footprints.json'),JSON.stringify(geometry,null,2)+'\n');
    let lua='-- Generated by tools/build_overworld_layout.js; coordinates shared with native terrain.\nOnInit.global("OverworldSites", function()\n    OverworldSites = {\n';
    for(const s of SITES)lua+='        {name = '+JSON.stringify(s.name)+', x = '+s.x+', y = '+s.y+', arrivalX = '+s.arrivalX+', arrivalY = '+s.arrivalY+(s.faction?', faction = '+s.faction+', leaderX = '+s.leaderX+', leaderY = '+s.leaderY:'')+'},\n';
    lua+='    }\nend, Debug and Debug.getLine())\n';
    fs.writeFileSync(path.resolve(__dirname,'../src/config/overworld_sites.lua'),lua);
    console.log(`Staged ${report.added.length} scenery placements, removed ${report.removed.length} ambient objects; ${report.terrainVertices} terrain vertices, ${report.pathingCells} pathing cells.`);
    return {before,after,report};
}
if(require.main===module){if(!process.argv[2]||!process.argv[3])throw Error('Map and measured geometry required');build(process.argv[2],process.argv[3]);}
module.exports={build,SITES,ray,measure};
