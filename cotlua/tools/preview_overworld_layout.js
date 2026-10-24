// Dependency-free diagnostic maps: native terrain, walkability and scaled footprints.
// node cotlua/tools/preview_overworld_layout.js [staged-native-directory]
'use strict';
const fs=require('node:fs'),path=require('node:path'),zlib=require('node:zlib'),N=require('./overworld_native');
const layout=require('../assets/overworld/layout.json');
const directory=process.argv[2]||path.resolve(__dirname,'../../output/overworld');
fs.mkdirSync(path.resolve(__dirname,'../../output/overworld'),{recursive:true});
const t=N.terrain(fs.readFileSync(path.join(directory,'war3map.w3e'))),wp=N.pathing(fs.readFileSync(path.join(directory,'war3map.wpm')),t);
const objects=N.placements(fs.readFileSync(path.join(directory,'war3map.doo'))).records;
const crcTable=Array.from({length:256},(_,n)=>{for(let i=0;i<8;i++)n=n&1?0xedb88320^(n>>>1):n>>>1;return n>>>0;});
function chunk(tag,b){const head=Buffer.from(tag),l=Buffer.alloc(4),crc=Buffer.alloc(4);l.writeUInt32BE(b.length);let n=0xffffffff;for(const v of Buffer.concat([head,b]))n=crcTable[(n^v)&255]^(n>>>8);crc.writeUInt32BE((n^0xffffffff)>>>0);return Buffer.concat([l,head,b,crc]);}
function png(file,w,h,p){const raw=Buffer.alloc((w*4+1)*h);for(let y=0;y<h;y++)p.copy(raw,y*(w*4+1)+1,y*w*4,(y+1)*w*4);const head=Buffer.alloc(13);head.writeUInt32BE(w);head.writeUInt32BE(h,4);head[8]=8;head[9]=6;fs.writeFileSync(file,Buffer.concat([Buffer.from('89504e470d0a1a0a','hex'),chunk('IHDR',head),chunk('IDAT',zlib.deflateSync(raw)),chunk('IEND',Buffer.alloc(0))]));}
const glyphs={A:'01110100011000111111100011000110001',B:'11110100011000111110100011000111110',C:'01111100001000010000100001000001111',D:'11110100011000110001100011000111110',E:'11111100001000011110100001000011111',F:'11111100001000011110100001000010000',G:'01111100001000010111100011000101111',H:'10001100011000111111100011000110001',I:'11111001000010000100001000010011111',J:'00111000100001000010100101001001100',K:'10001100101010011000101001001010001',L:'10000100001000010000100001000011111',M:'10001110111010110101100011000110001',N:'10001110011010110011100011000110001',O:'01110100011000110001100011000101110',P:'11110100011000111110100001000010000',Q:'01110100011000110001101011001001101',R:'11110100011000111110101001001010001',S:'01111100001000001110000010000111110',T:'11111001000010000100001000010000100',U:'10001100011000110001100011000101110',V:'10001100011000110001100010101000100',W:'10001100011000110101101011010101010',X:'10001100010101000100010101000110001',Y:'10001100010101000100001000010000100',Z:'11111000010001000100010001000011111','-':'00000000000000011111000000000000000',':':'00000001000010000000001000010000000','1':'00100011000010000100001000010001110','2':'01110100010000100010001000100011111','3':'11110000010000101110000010000111110','4':'00010001100101010010111110001000010','5':'11111100001000011110000010000111110','6':'01110100001000011110100011000101110','7':'11111000010001000100010000100001000','8':'01110100011000101110100011000101110','9':'01110100011000101111000010000101110','0':'01110100011001110101110011000101110'};
const configs=layout.sites.filter(s=>s.faction).map(s=>({name:s.name,slug:s.theme,bounds:[s.cx-1600,s.cy-1500,s.cx+1600,s.cy+1500],site:s}));
configs.push({name:'Xallarath',slug:'xallarath',bounds:[13700,-16700,16900,-13700]});
for(const cfg of configs){
    const w=960,h=1060,top=70,size=960,p=Buffer.alloc(w*h*4),b=cfg.bounds;
    for(let i=0;i<p.length;i+=4){p[i]=18;p[i+1]=23;p[i+2]=29;p[i+3]=255;}
    const pixel=(x,y,c)=>{x=Math.round(x);y=Math.round(y);if(x<0||y<0||x>=w||y>=h)return;const i=(y*w+x)*4;for(let k=0;k<3;k++)p[i+k]=c[k];};
    const pos=(x,y)=>[(x-b[0])/(b[2]-b[0])*size,top+(b[3]-y)/(b[3]-b[1])*size];
    const line=(a,b,c)=>{const length=Math.ceil(Math.hypot(b[0]-a[0],b[1]-a[1]));for(let i=0;i<=length;i++)pixel(a[0]+(b[0]-a[0])*i/length,a[1]+(b[1]-a[1])*i/length,c);};
    const text=(s,x,y,c=[235,237,242],scale=2)=>{for(const char of s.toUpperCase()){const g=glyphs[char];if(g)for(let i=0;i<35;i++)if(g[i]==='1')for(let dy=0;dy<scale;dy++)for(let dx=0;dx<scale;dx++)pixel(x+(i%5)*scale+dx,y+Math.floor(i/5)*scale+dy,c);x+=6*scale;}};
    const marker=(x,y,label,c)=>{const [px,py]=pos(x,y);for(let dy=-5;dy<=5;dy++)for(let dx=-5;dx<=5;dx++)if(dx*dx+dy*dy<=25)pixel(px+dx,py+dy,c);text(label,px+10,py-7,c);};
    for(let py=0;py<size;py++)for(let px=0;px<size;px++){
        const x=b[0]+(px+.5)/size*(b[2]-b[0]),y=b[3]-(py+.5)/size*(b[3]-b[1]);
        const ix=Math.floor((x-t.ox)/128),iy=Math.floor((y-t.oy)/128),cell=wp.cell(x,y),height=t.z(ix,iy);
        // Rawcode colors cannot represent the map's packed variation atlas.
        // Render only height/pathing, explicitly, rather than misleading tiles.
        const value=Math.max(45,Math.min(160,72+height*.09)),pal=[value*.9,value,value*1.08];
        const shade=Math.max(.55,Math.min(1.35,1+(height-t.z(ix+1,iy)+height-t.z(ix,iy+1))/700));
        const blocked=(wp.b[wp.offset(cell.x,cell.y)]&2)!==0;
        pixel(px,py+top,pal.map(v=>Math.min(255,Math.round(v*shade*(blocked?.43:1)))));
    }
    for(const r of objects)if(r.x>b[0]&&r.x<b[2]&&r.y>b[1]&&r.y<b[3]&&!layout.added.some(a=>a.editorId===r.editorId)){
        const [x,y]=pos(r.x,r.y);for(let dx=-1;dx<=1;dx++)for(let dy=-1;dy<=1;dy++)pixel(x+dx,y+dy,[32,43,33]);
    }
    function outline(poly,c){const ps=poly.map(v=>pos(...v));for(let i=0;i<ps.length;i++)line(ps[i],ps[(i+1)%ps.length],c);}
    if(cfg.site){
        for(const r of layout.added)if(r.x>b[0]&&r.x<b[2]&&r.y>b[1]&&r.y<b[3])outline(r.hull,r.model==='Barrens Large Rock'?[200,178,130]:r.model==='NorthrendWall'?[150,195,222]:r.model==='WoodWall135'?[192,139,85]:[233,201,144]);
        const s=cfg.site;marker(s.x,s.y,'WAYPOINT',[90,222,255]);marker(s.leaderX,s.leaderY,'LEADER',[255,231,130]);marker(s.leaderX+500,s.leaderY,'SHOP',[255,231,130]);
        marker(s.cx,s.cy-1100,'ENTRANCE',[153,239,151]);
    }else{
        const x=layout.xallarath;outline(x.bridgeHull,[90,222,255]);outline(x.platformHull,[255,205,110]);
        for(const r of x.sideFloorHulls||[])outline(r.hull,[140,175,195]);
        for(const post of x.outposts||[])marker(post.x,post.y,post.name,[255,210,100]);
        for(const r of layout.heightSupports){const [px,py]=pos(r.x,r.y);pixel(px,py,[120,240,200]);}
        marker(...x.approach.slice(0,2),'APPROACH',[153,239,151]);marker(...x.boss,'XALLARATH',[236,120,255]);
    }
    text(cfg.name+' - HEIGHT AND PATHING',20,20);
    text('CUSTOM GROUND TEXTURES ARE NOT RENDERED IN THIS DIAGRAM',20,45,[180,192,203],1);
    text('DARK: BLOCKED   OUTLINES: SCALED MODEL FOOTPRINTS',20,1040,[180,192,203]);
    const out=path.resolve(__dirname,'../../output/overworld',cfg.slug+'.png');png(out,w,h,p);console.log(out);
}
