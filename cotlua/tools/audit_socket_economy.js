// Source/native-data audit. Clear/travel times are scenarios, not measurements.
// node cotlua/tools/audit_socket_economy.js <editable-map> <Lua executable> [output-directory]
'use strict';
const fs=require('node:fs'),path=require('node:path'),cp=require('node:child_process'),assert=require('node:assert/strict');
const N=require('./overworld_native');
function audit(directory,lua){
    const root=path.resolve(__dirname,'../..');
    const source=fs.readFileSync(path.join(root,'cotlua/src/gameplay/world/units.lua'),'utf8');
    const bossSource=fs.readFileSync(path.join(root,'cotlua/src/gameplay/world/boss.lua'),'utf8');
    const variables=fs.readFileSync(path.join(root,'cotlua/src/config/variables.lua'),'utf8');
    const quests=fs.readFileSync(path.join(root,'cotlua/src/gameplay/world/quests.lua'),'utf8');
    const respawnSeconds=+assertMatch(source,/callDelayed\((\d+\.\d+), on_respawn/)[1];
    const bossRespawnSeconds=+assertMatch(variables,/BOSS_RESPAWN_TIME = (\d+)/)[1];
    const hardRespawnMultiplier=+assertMatch(bossSource,/respawn_modifier = winner == 1 and 1\. or (\.\d+)/)[1];
    const questShare=+assertMatch(quests,/kq.gold_value \* (\d+\.\d+) \* reward_multiplier/)[1];
    const rewards=cp.execFileSync(lua,[path.join(__dirname,'audit_socket_rewards.lua')],{cwd:root,encoding:'utf8'});
    assert(!/stack traceback:|assertion failed!/.test(rewards),rewards);
    const gold=new Map([...rewards.matchAll(/^REWARD,(.*)$/gm)].map(m=>{const v=m[1].split(',').map(Number);return [v[0],{table:v[1],ordinary:v[2],boss:v.slice(3)}];}));
    assert.equal(gold.size,500,'Incomplete reward probe');
    const objects=N.objects(fs.readFileSync(path.join(directory,'war3map.w3u'))).tables.flat();
    const lookup=new Map(objects.map(o=>[o.id,o]));
    const groups=new Map();
    for(const m of source.matchAll(/setup_unit\(FourCC\('(.{4})'\), (\d+), (\d+), (\d+)\)\s*--\s*([^\r\n]+)/g)){
        const [,id,count,group,mode,name]=m,key=mode+'-'+group;
        const level=lookup.get(id)?.fields.find(f=>f.field==='ulev')?.value;
        if(!groups.has(key))groups.set(key,[]);
        groups.get(key).push({id,count:+count,level,name:name.trim()});
    }
    const scenarios=[{name:'relaxed',combatKillsPerSecond:1,travelSeconds:180},
        {name:'moderate',combatKillsPerSecond:2,travelSeconds:100},
        {name:'quick',combatKillsPerSecond:4,travelSeconds:60}];
    const selections=[[50,'0-8','Hellspawn'],[100,'0-12','Dragons'],[175,'1-1','Demons'],[200,'1-15','Horrors'],
        [220,'1-18','Despairs'],[240,'1-16','Abyssals'],[260,'1-17','Voids'],[280,'1-9','Nightmares'],
        [300,'1-8','Hellspawn'],[320,'1-13','Existences'],[340,'1-12','Astrals'],[360,'1-7','Dimensionals'],
        [400,'1-19','Eclipse'],[450,'1-19','Eclipse'],[500,'1-19','Eclipse']];
    const quality=(hero,target)=>hero<=target?1:5/(4+Math.pow(1.15+(1.08-1.15)*Math.max(0,Math.min(1,(target-160)/20)),hero-target));
    const routes=selections.map(([heroLevel,key,name])=>{
        const units=groups.get(key);assert(units?.every(u=>Number.isInteger(u.level)),`Missing native levels: ${key}`);
        assert(units.every(u=>heroLevel>=u.level-20),'Ineligible route');
        const population=units.reduce((n,u)=>n+u.count,0);
        const mean=property=>units.reduce((n,u)=>n+u.count*property(u),0)/population;
        const base=mean(u=>gold.get(u.level).ordinary),q=mean(u=>quality(heroLevel,u.level));
        const quest=mean(u=>gold.get(u.level).table)*questShare*q*quality(heroLevel,mean(u=>u.level));
        return {heroLevel,name,population,units,meanEnemyLevel:mean(u=>u.level),goldPerKill:base,questGoldPerKill:quest,
            scenarios:scenarios.map(s=>{
                const loopSeconds=Math.max(respawnSeconds,population/s.combatKillsPerSecond+s.travelSeconds);
                const killsPerHour=population*3600/loopSeconds;
                return {name:s.name,loopSeconds,killsPerHour,killPlatinumPerHour:base*killsPerHour/1e6,
                    questPlatinumPerHour:quest*killsPerHour/1e6,totalPlatinumPerHour:(base+quest)*killsPerHour/1e6};
            })};
    });
    const chaos=fs.readFileSync(path.join(root,'cotlua/src/gameplay/world/chaos.lua'),'utf8');
    const bosses=[...chaos.matchAll(/Boss\.create\((BOSS_\w+),[^\n]*FourCC\('([^']+)'\), "([^"]+)", (\d+),\s*(\d+), (\d+)\)/g)]
        .map(m=>({key:m[1],id:m[2],name:m[3],level:+m[4],crystals:+m[5]}));
    assert.equal(bosses.length,11,'Chaos boss registry changed; review audit');
    assert(bosses.every(b=>/^[A-Z]/.test(lookup.get(b.id).base)),'Review non-hero boss respawn timing');
    const bossRoutes=[200,250,300,340,360,400,450,500].flatMap(heroLevel=>[1,2,3].map(difficulty=>{
        const eligible=bosses.filter(b=>heroLevel>=b.level);
        const fightSeconds=[30,60,90][difficulty-1],travelSeconds=45;
        const loopSeconds=Math.max(bossRespawnSeconds*(difficulty===1?1:hardRespawnMultiplier)+fightSeconds,eligible.length*(fightSeconds+travelSeconds));
        return {heroLevel,difficulty,bosses:eligible.map(b=>b.name),fightSeconds,travelSeconds,loopSeconds,
            crystalsPerHour:eligible.reduce((n,b)=>n+b.crystals*difficulty,0)*3600/loopSeconds,
            platinumPerHour:eligible.reduce((n,b)=>n+gold.get(b.level).boss[difficulty-1],0)*3600/loopSeconds/1e6};
    }));
    const colo=fs.readFileSync(path.join(root,'cotlua/src/gameplay/world/colosseum.lua'),'utf8');
    const constant=key=>+assertMatch(colo,new RegExp('local '+key+' = (\\d+)'))[1];
    const formation=colo.slice(colo.indexOf('local wave_formations'),colo.indexOf('local MODEL ='));
    const counts=[...formation.matchAll(/count_min = (\d+), count_max = (\d+)/g)].map(m=>(+m[1]+ +m[2])/2);
    const formationCount=[...formation.matchAll(/name = /g)].length;
    const expectedRegularCount=counts.reduce((a,b)=>a+b,0)/formationCount;
    const coins=16*(constant('GOLD_DROP_CHANCE')*.01*expectedRegularCount+.9)+20;
    const colosseum=[50,100,200,300,400,500].map(level=>({level,expectedBaseCoins:coins,
        platinumPerClear:coins*(constant('COIN_BASE_GOLD')+level*level*constant('COIN_LEVEL_SCALING'))*Math.min(1,level/constant('FULL_REWARD_LEVEL'))/1e6,
        minutesPerClear:15,clearsPerHour:4}));
    const miningSource=fs.readFileSync(path.join(root,'cotlua/src/gameplay/factions/mining.lua'),'utf8');
    const guardianConstant=+assertMatch(miningSource,/AwardGold\(pid, (\d+) \+ level \* level \* (\d+)/)[1];
    const guardianScale=+assertMatch(miningSource,/AwardGold\(pid, (\d+) \+ level \* level \* (\d+)/)[2];
    const mining=[200,300,400,500].map(level=>({level,goldPerGuardian:guardianConstant+level*level*guardianScale,
        platinumPerHourAt20Kills:(guardianConstant+level*level*guardianScale)*20/1e6}));
    const report={date:'2026-10-30',sourceRevision:cp.execFileSync('git',['rev-parse','--short','HEAD'],{cwd:root,encoding:'utf8'}).trim(),
        assumptions:{solo:true,goldFindPercent:0,questTurnins:'continuous; contribution and recipient quality both applied',
            lootSalesExcluded:true,normalRespawnSeconds:respawnSeconds,bossRespawnSeconds,hardRespawnMultiplier,clearScenarios:scenarios,bossTravelSeconds:45,
            limitations:'Source-derived scenarios, no native timing measurements. Route walking permits respawns outside 800 range. No extra quest spawns, downtime, competition, mining, or resale income included.'},
        routes,bosses,bossRoutes,colosseum,mining};
    return report;
}
function assertMatch(source,pattern){const m=source.match(pattern);assert(m,String(pattern));return m;}
if(require.main===module){
    const [directory,lua,output=path.resolve(__dirname,'../../output/socket-economy')]=process.argv.slice(2);
    assert(directory&&lua,'Usage: audit_socket_economy.js <editable-map> <Lua executable> [output-directory]');
    const report=audit(directory,lua);fs.mkdirSync(output,{recursive:true});fs.writeFileSync(path.join(output,'earnings.json'),JSON.stringify(report,null,2)+'\n');
    for(const r of report.routes)console.log(`${r.heroLevel} ${r.name}: ${r.scenarios.map(s=>s.totalPlatinumPerHour.toFixed(1)).join(' / ')} platinum/h`);
    for(const r of report.bossRoutes.filter(r=>r.difficulty===2))console.log(`Hard route ${r.heroLevel}: ${r.crystalsPerHour.toFixed(1)} crystals/h, ${r.platinumPerHour.toFixed(1)} platinum/h`);
    for(const r of report.colosseum)console.log(`Colosseum ${r.level}: ${(r.platinumPerClear*4).toFixed(1)} platinum/h at 15 min/clear`);
}
module.exports={audit};
