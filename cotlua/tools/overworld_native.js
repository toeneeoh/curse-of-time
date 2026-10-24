'use strict';
const fs = require('node:fs');
const crypto = require('node:crypto');
const zlib = require('node:zlib');
const int = n => {const b=Buffer.alloc(4);b.writeInt32LE(n);return b;};
const hash = b => crypto.createHash('sha256').update(b).digest('hex');

// Preserve opaque v13 overrides and the special-terrain-doodad tail verbatim.
function placements(input) {
    if(input.toString('ascii',0,4)!=='W3do'||input.readInt32LE(4)!==13||input.readInt32LE(8)!==11)throw Error('Unsupported placements');
    let p=16;const records=[];
    for(let i=0;i<input.readUInt32LE(12);i++) {
        const start=p;let q=p+54;
        for(let s=0;s<input.readUInt32LE(p+50);s++)q+=4+input.readUInt32LE(q)*8;
        p=q+20+input.readUInt32LE(q+16)*36;
        const b=Buffer.from(input.subarray(start,p));
        records.push({id:b.toString('ascii',0,4),x:b.readFloatLE(8),y:b.readFloatLE(12),z:b.readFloatLE(16),
            angle:b.readFloatLE(20),scale:[24,28,32].map(o=>b.readFloatLE(o)),editorId:input.readUInt32LE(q+4),bytes:b});
    }
    if(p+8+input.readUInt32LE(p+4)*16!==input.length)throw Error('Invalid placement tail');
    return {records,tail:input.subarray(p),header:input.subarray(0,12)};
}
function encodePlacements(data) {return Buffer.concat([data.header,int(data.records.length),...data.records.map(r=>r.bytes),data.tail]);}
function placement(id,x,y,z,angle,scale,editorId,destructible=false) {
    const b=Buffer.alloc(74);b.write(id,0,'ascii');b.write(id,36,'ascii');b.writeInt32LE(-1,40);b[44]=2;b[45]=destructible?100:255;
    b.writeInt32LE(-1,46);b.writeInt32LE(-1,54);b.writeUInt32LE(editorId,58);
    const record={id,x,y,z,angle,scale,editorId,bytes:b};writeTransform(record);return record;
}
function writeTransform(r) {
    r.bytes.write(r.id,0,'ascii');r.bytes.write(r.id,36,'ascii');
    [r.x,r.y,r.z,r.angle,...r.scale].forEach((v,i)=>r.bytes.writeFloatLE(v,8+i*4));
}
function objects(input,leveled=false) {
    let p=0;const integer=()=>{const v=input.readInt32LE(p);p+=4;return v;};
    const raw=()=>{const v=input.toString('latin1',p,p+4);p+=4;return v;};
    const version=integer(),tables=[];
    if(version<1||version>3)throw Error('Unsupported object version');
    for(let t=0;t<2;t++) {
        const records=[],count=integer();
        for(let i=0;i<count;i++) {
            const start=p,base=raw(),custom=raw();if(version>=3){const flags=integer();p+=flags*4;}
            const header=input.subarray(start,p),n=integer(),fields=[];
            for(let j=0;j<n;j++) {
                const begin=p,field=raw(),type=integer();let level=0,column=0;
                if(leveled){level=integer();column=integer();}
                let value;
                if(type===3){const end=input.indexOf(0,p);if(end<0)throw Error('Unterminated string');value=input.toString('utf8',p,end);p=end+1;}
                else if(type===0)value=integer();else if(type===1||type===2){value=input.readFloatLE(p);p+=4;}else throw Error('Bad field type');
                raw();fields.push({field,type,value,level,column,bytes:input.subarray(begin,p)});
            }
            records.push({base,id:custom==='\0\0\0\0'?base:custom,header,fields,bytes:input.subarray(start,p)});
        }
        tables.push(records);
    }
    if(p!==input.length)throw Error('Object length mismatch');return {version,tables,leveled};
}
function addObject(data,base,id,values) {
    if(data.tables.flat().some(r=>r.id===id))throw Error('Rawcode collision: '+id);
    const header=Buffer.concat([Buffer.from(base+id,'ascii'),...(data.version>=3?[int(1),int(0)]:[])]);
    const fields=Object.entries(values).map(([field,[type,value]])=> {
        let v;if(type===3)v=Buffer.from(value+'\0');else if(type===0)v=int(value);else{v=Buffer.alloc(4);v.writeFloatLE(value);}
        return Buffer.concat([Buffer.from(field),int(type),...(data.leveled?[int(0),int(0)]:[]),v,Buffer.from(id)]);
    });
    data.tables[1].push({id,bytes:Buffer.concat([header,int(fields.length),...fields])});
}
function encodeObjects(data){return Buffer.concat([int(data.version),...data.tables.flatMap(rs=>[int(rs.length),...rs.map(r=>r.bytes)])]);}
function terrain(input) {
    const b=Buffer.from(input);let p=13;
    if(b.toString('ascii',0,4)!=='W3E!'||b.readUInt32LE(4)!==12)throw Error('Unsupported terrain');
    let n=b.readUInt32LE(p);p+=4;const tiles=[];
    for(let i=0;i<n;i++){tiles.push(b.toString('ascii',p,p+4));p+=4;}
    n=b.readUInt32LE(p);p+=4+n*4;
    const width=b.readUInt32LE(p),height=b.readUInt32LE(p+4),ox=b.readFloatLE(p+8),oy=b.readFloatLE(p+12);p+=16;
    if(p+width*height*8!==b.length)throw Error('Terrain size mismatch');
    const offset=(x,y)=>p+(y*width+x)*8;
    const z=(x,y)=>{const q=offset(x,y);return (b.readUInt16LE(q)-8192)/4+((b[q+7]&15)-2)*128;};
    const set=(x,y,height,tile)=>{
        if(tile!==undefined)throw Error('Height edits must preserve packed terrain textures and variation selectors');
        const q=offset(x,y),raw=Math.round((height-((b[q+7]&15)-2)*128)*4+8192);
        if(raw<0||raw>65535)throw Error('Height out of range');b.writeUInt16LE(raw,q);
    };
    const at=(x,y)=> {
        let fx=(x-ox)/128,fy=(y-oy)/128,ix=Math.floor(fx),iy=Math.floor(fy);fx-=ix;fy-=iy;
        if(ix<0||iy<0||ix+1>=width||iy+1>=height)throw Error('Terrain sample outside map');
        // Warcraft's SW-to-NE terrain diagonal, rather than bilinear curvature.
        return fx>fy?z(ix,iy)*(1-fx)+z(ix+1,iy)*(fx-fy)+z(ix+1,iy+1)*fy:
            z(ix,iy)*(1-fy)+z(ix,iy+1)*(fy-fx)+z(ix+1,iy+1)*fx;
    };
    return {b,width,height,ox,oy,tiles,start:p,offset,z,set,at};
}
function pathing(input,t) {
    const b=Buffer.from(input),width=b.readUInt32LE(8),height=b.readUInt32LE(12);
    if(b.toString('ascii',0,4)!=='MP3W'||b.readUInt32LE(4)!==0||b.length!==16+width*height)throw Error('Unsupported pathing');
    const cell=(x,y)=>({x:Math.floor((x-t.ox)/32),y:Math.floor((y-t.oy)/32)});
    const offset=(x,y)=>16+y*width+x;
    const block=(x,y,blocked)=>{const q=offset(x,y);b[q]=blocked?b[q]|2:b[q]&~2;};
    return {b,width,height,cell,offset,block};
}
// Doodads multiply placed XYZ scale by their object-data default scale.
// Destructibles have no equivalent multiplier. Callers resolve modelScale first.
function transform(v,r){const c=Math.cos(r.angle),s=Math.sin(r.angle),k=r.modelScale??1;return [r.x+(v[0]*r.scale[0]*c-v[1]*r.scale[1]*s)*k,r.y+(v[0]*r.scale[0]*s+v[1]*r.scale[1]*c)*k,r.z+v[2]*r.scale[2]*k];}
function hull(points) {
    const p=[...new Map(points.map(v=>[v[0]+','+v[1],v.slice(0,2)])).values()].sort((a,b)=>a[0]-b[0]||a[1]-b[1]);
    const cross=(a,b,c)=>(b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0]);
    const half=ps=>{const h=[];for(const v of ps){while(h.length>1&&cross(h.at(-2),h.at(-1),v)<=0)h.pop();h.push(v);}return h;};
    return half(p).slice(0,-1).concat(half([...p].reverse()).slice(0,-1));
}
function inside(x,y,poly){let yes=false;for(let i=0,j=poly.length-1;i<poly.length;j=i++)if((poly[i][1]>y)!==(poly[j][1]>y)&&x<(poly[j][0]-poly[i][0])*(y-poly[i][1])/(poly[j][1]-poly[i][1])+poly[i][0])yes=!yes;return yes;}
function distance(x,y,poly) {
    let d=Infinity;for(let i=0;i<poly.length;i++){const a=poly[i],b=poly[(i+1)%poly.length],dx=b[0]-a[0],dy=b[1]-a[1],u=Math.max(0,Math.min(1,((x-a[0])*dx+(y-a[1])*dy)/(dx*dx+dy*dy)));d=Math.min(d,Math.hypot(x-a[0]-u*dx,y-a[1]-u*dy));}return inside(x,y,poly)?-d:d;
}
function makePatch(before,after) {
    return {before:hash(before),after:hash(after),data:zlib.gzipSync(after,{level:9}).toString('base64')};
}
function preparePatch(directory,patch) {
    return Object.entries(patch.files).map(([name,p])=> {
        const file=require('node:path').join(directory,name),input=fs.readFileSync(file),h=hash(input);
        if(![p.before,p.after,...(p.previous||[])].includes(h))throw Error('Map has changed; refusing to overwrite '+name);
        const output=zlib.gunzipSync(Buffer.from(p.data,'base64'));
        if(hash(output)!==p.after)throw Error('Corrupt patch: '+name);
        return {file,name,input,output,changed:h!==p.after};
    });
}
module.exports={int,hash,placements,placement,writeTransform,encodePlacements,objects,addObject,encodeObjects,terrain,pathing,transform,hull,inside,distance,makePatch,preparePatch};
