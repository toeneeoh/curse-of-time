// Extract only the existing side-platform/walkway tops. No scenery transforms.
'use strict';
const N=require('./overworld_native');
function sidePaths(measured,records,definitions,ray) {
    const models={D0DH:'TWcolumn2E4DoubleE',D0DB:'blackwingdescent_lava_round_room_02_2',D08F:'draenei_Floor1'};
    const triangles=[],hulls=[];
    for(const r of records) {
        if(!models[r.id]||r.x<13000||r.x>17000||r.y> -13500||r.y< -16600)continue;
        const instance={...r,modelScale:definitions[r.id].ddes??1},accepted=[];
        for(const face of measured[models[r.id]].triangles){
            const tri=[face.slice(1,4),face.slice(4,7),face.slice(7,10)].map(v=>N.transform(v,instance));
            if(tri.some(v=>v[2]<375||v[2]>510))continue;
            const [a,b,c]=tri,u=b.map((v,i)=>v-a[i]),v=c.map((v,i)=>v-a[i]);
            const cross=[u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0]];
            if(cross[2]/Math.hypot(...cross)<.85)continue;
            accepted.push(tri);triangles.push(tri);
        }
        if(accepted.length)hulls.push({id:r.id,editorId:r.editorId,hull:N.hull(accepted.flat())});
    }
    if(!triangles.length)throw Error('Side-path walking surfaces not found');
    const cache=new Map();
    function direct(x,y){const key=x+','+y;if(!cache.has(key))cache.set(key,ray(triangles,x,y));return cache.get(key);}
    function floor(x,y){
        const z=direct(x,y);if(Number.isFinite(z))return z;
        // Close narrow seams between neighboring floor pieces, not open ledges.
        for(const radius of [16,32,48])for(const [dx,dy]of [[radius,0],[0,radius],[radius,radius],[radius,-radius]]){
            const a=direct(x+dx,y+dy),b=direct(x-dx,y-dy);
            if(Number.isFinite(a)&&Number.isFinite(b)&&Math.abs(a-b)<32)return (a+b)*.5;
        }
        return -Infinity;
    }
    const outposts=[
        {name:'Northern War Gate',x:16000,y:-14272,spawns:[{x:15808,y:-14432},{x:16192,y:-14432},{x:16000,y:-14528}],summon:{x:16000,y:-14336}},
        {name:'Western War Gate',x:14336,y:-15968,spawns:[{x:14144,y:-16128},{x:14528,y:-16128},{x:14336,y:-16224}],summon:{x:14336,y:-16032}},
    ];
    for(const post of outposts)for(const p of [post,...post.spawns,post.summon]){
        p.z=floor(p.x,p.y);if(!Number.isFinite(p.z))throw Error('Scenery has no floor at planned siege position '+JSON.stringify(p));
    }
    const all=triangles.flat(),bounds=[Math.min(...all.map(v=>v[0]))-64,Math.min(...all.map(v=>v[1]))-64,Math.max(...all.map(v=>v[0]))+64,Math.max(...all.map(v=>v[1]))+64];
    return {floor,hulls,bounds,outposts};
}
module.exports={sidePaths};
