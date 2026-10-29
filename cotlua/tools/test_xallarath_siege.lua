-- Real siege, runtime descriptions and spell handlers with mocked Warcraft APIs.
local env = setmetatable({}, {__index = _G}); env._G = env
local _ENV = env
OnInit = {global = function(_, f) f(function() end) end, final = function(_, f) f(function() end) end}
FourCC, Player = function(id) return id end, function(id) return id end
PLAYER_BOSS, PLAYER_CREEP, BOSS_ID = 10, 11, 11
CHAOS_MODE, FPS_32, MAGIC, PHYSICAL, ATTACK_TYPE_NORMAL = false, 1/32, 1, 2, 3
BONUS_ATTACK_SPEED, ORDER_ID_STOP = 1, 2
bj_DEGTORAD, bj_RADTODEG = math.pi/180, 180/math.pi
local now, tasks, units, deaths, enemy_ai, pts, missiles = 0, {}, {}, {}, {}, {}, {}
TimerQueue = {callDelayed = function(_, seconds, f, ...)
    tasks[#tasks + 1] = {time = now + seconds, f = f, args = {...}}
end}
local function advance(seconds)
    local finish = now + seconds
    while true do
        local index, first
        for i, task in ipairs(tasks) do if task.time <= finish and (not first or task.time < first.time) then index, first = i, task end end
        if not first then break end
        table.remove(tasks, index); now = first.time; first.f(table.unpack(first.args))
    end
    now = finish
end
local function event(storage)
    return {register_unit_action = function(_, u, f) storage[u] = storage[u] or {}; table.insert(storage[u], f) end}
end
EVENT_ON_UNIT_DEATH, EVENT_ENEMY_AI = event(deaths), event(enemy_ai)
UnitAlive = function(u) return u ~= nil and u.alive and not u.removed end
local function kill(u)
    if not UnitAlive(u) then return end
    u.alive = false
    for _, f in ipairs(deaths[u] or {}) do f(u) end
end
RemoveUnit = function(u) u.removed, u.alive = true, false end
UnitApplyTimedLife = function(u, _, seconds) TimerQueue:callDelayed(seconds, kill, u) end
UnitAddAbility = function(u, id) u.abilities[id] = true; return true end
UnitRemoveAbility = function(u, id) u.abilities[id] = nil end
PauseUnit, IsUnitPaused = function(u, value) u.paused = value end, function(u) return u.paused end
GetUnitTypeId, GetUnitX, GetUnitY = function(u) return u.id end, function(u) return u.x end, function(u) return u.y end
IsUnitHidden = function() return false end
IsUnitInRange = function(a,b,r) return ((a.x-b.x)^2+(a.y-b.y)^2)<=r*r end
BlzSetUnitName, SetUnitAnimation = function(u, n) u.name = n end, function() end
SetUnitPosition = function(u,x,y) u.x,u.y=x,y end
SetUnitFlyHeight = function(u,h) assert(h==0, 'Ambushers must use native walking surfaces'); u.flyHeight=h end
local function floor(x,y)
    if XallarathLayout then for _, p in ipairs(XallarathLayout.outposts) do
        if p.x==x and p.y==y then return p.z end
        for _, s in ipairs(p.spawns) do if s.x==x and s.y==y then return s.z end end
    end end
    return 441
end
CreateUnit = function(owner,id,x,y)
    local u={id=id,x=x,y=y,z=floor(x,y),owner=owner,alive=true,abilities={},hp=100,maxhp=100}
    units[#units+1]=u; return u
end
AddSpecialEffectTarget, AddSpecialEffect = function() return {} end, function() return {} end
DestroyEffect, BlzSetSpecialEffectScale = function() end, function() end
IssueTargetOrder = function(u,_,target) u.target=target end
IssuePointOrder = function(u,_,x,y) u.attackX,u.attackY=x,y end
IssueImmediateOrderById, UnitSetBonus, BlzStartUnitAbilityCooldown = function() end,function() end,function() end
DisplayTimedTextToPlayer, FloatingTextUnit = function() end, function() end
Hero={[1]={x=0,y=0,alive=true,z=441}};User={first={id=1}}
local function source(file)
    local f=assert(io.open('cotlua/src/'..file,'rb'));assert(load(f:read('*a'),file,'t',env))();f:close()
end
source('config/xallarath_layout.lua');source('gameplay/abilities/runtime_spells.lua');source('gameplay/world/xallarath_siege.lua')
local boss=CreateUnit(PLAYER_BOSS,'O03G',16080,-16048)
XallarathSiege.bindBoss(boss);assert(#units==1, 'No siege before Chaos')
CHAOS_MODE=true;XallarathSiege.bindBoss(boss);XallarathSiege.bindBoss(boss)
assert(#units==3 and boss.paused and boss.abilities.Avul and XallarathSiege.remaining(boss)==2)
local north,west=units[2],units[3]
assert(north.x==16000 and west.x==14336)
local function alive(id)
    local result={};for _,u in ipairs(units) do if UnitAlive(u) and (not id or u.id==id) then result[#result+1]=u end end;return result
end
advance(60);assert(#alive()==3, 'Empty lair must not accumulate an army')
Hero[1].x,Hero[1].y=boss.x,boss.y;advance(1);assert(#alive()==9)
assert(RuntimeSpells.view(boss,'xallarath.war_gate_barrier').Text:find('2 War Gates'))
advance(75);assert(#alive()==15, 'Six guards per gate maximum')
local victim
for _,u in ipairs(alive()) do if u.owner==PLAYER_CREEP then victim=u;break end end
kill(victim);local created=#units;advance(25)
assert(#units>created and #alive()<=15, 'Deaths must free reinforcement capacity')
kill(north);assert(XallarathSiege.remaining(boss)==1 and boss.paused)
for _,u in ipairs(alive()) do if u.owner==PLAYER_CREEP and u.x>15500 then kill(u) end end
advance(30)
for _,u in ipairs(alive()) do assert(not(u.owner==PLAYER_CREEP and u.x>15500),'Destroyed gate must stop spawning') end
kill(west);assert(XallarathSiege.remaining(boss)==0 and not boss.paused and not boss.abilities.Avul)
for _,f in ipairs(deaths[west]) do f(west) end
assert(XallarathSiege.remaining(boss)==0, 'Duplicate death callbacks must not decrement twice')

Spells={};Spell={define=function(id) local s={id=id,tag=id};Spells[id]=s;return s end}
MISSILE_DISTANCE,CAT_MoveAutoHeight,CAT_Orient2D,CAT_UnitCollisionCheck2D,CAT_UnitImpact2D=function() end,function() end,function() end,function() end,function() end
CastSpell=function(u) return UnitAlive(u) and not u.paused end
GetWidgetLife,BlzGetUnitMaxHP=function(u) return u.hp end,function(u) return u.maxhp end
TimerList={[BOSS_ID]={add=function()
    local pt={time=0,startLoop=function(self,_,f) self.loop=f;pts[#pts+1]=self end,destroy=function(self) self.destroyed=true end};return pt
end}}
CreateGroup,DestroyGroup=function() return {} end,function() end
Condition=function(f) return f end
FilterEnemy=function() return true end
MakeGroupInRange=function(_,g) g[1]=Hero[1] end
BlzGroupGetSize,BlzGroupUnitAt=function(g) return #g end,function(g,i) return g[i+1] end
GetRandomInt=function(lo) return lo end
DistanceCoords=function(a,b,c,d) return math.sqrt((a-c)^2+(b-d)^2) end
UnitDistance=function(a,b) return DistanceCoords(a.x,a.y,b.x,b.y) end
IsUnitVisible=function() return true end
BlzGetUnitZ=function(u) return u.z end
local beams={}
AddLightningEx=function(_,_,x,y,z,x2,y2,z2) local b={x=x,y=y,z=z,x2=x2,y2=y2,z2=z2};beams[#beams+1]=b;return b end
AddLightning=function() error('Use height-aware lightning') end
MoveLightningEx=function() end
BlzSetUnitFacingEx,DamageTarget=function() end,function() end
ALICE_Create=function(m) missiles[#missiles+1]=m end
Unit = setmetatable({}, {__index = function() return {} end})
source('gameplay/world/boss_difficulty.lua')
source('content/abilities/bosses/xallarath.lua')
Spells.A02B.onSetup(boss);local ambush=enemy_ai[boss][1]
boss.hp=85;ambush(boss)
assert(#alive('o000')==3 and #alive('o001')==3 and #pts==6)
ambush(boss);assert(#pts==6, 'Living ambushers must not stack across repeated casts')
local archer,mage
for _,pt in ipairs(pts) do
    assert(pt.source.flyHeight==0 and pt.caster==boss)
    if pt.source.id=='o001' then archer=pt else mage=pt end
end
assert(archer.loop(archer) and beams[1].z==archer.source.z+50 and beams[1].z2==Hero[1].z+50)
assert(mage.loop(mage) and #missiles==1 and missiles[1].source==mage.source)
Hero[1].alive=false;assert(archer.loop(archer) and archer.target==nil);Hero[1].alive=true
Spells.A01I.onSetup(boss);local reinforce=enemy_ai[boss][2]
boss.hp=40;reinforce(boss);advance(2);assert(#alive('o034')==2)
reinforce(boss);advance(2);assert(#alive('o034')==4)
reinforce(boss);advance(2);assert(#alive('o034')==4, 'Heavy reinforcements must be capped')
local oldNorth=north
kill(boss)
assert(#alive()==0 and not RuntimeSpells.get(boss), 'Boss death cleans gates, armies, ambushers and summons')
assert(not archer.loop(archer) and not mage.loop(mage), 'Old spell timers must terminate')
local respawn=CreateUnit(PLAYER_BOSS,'O03G',16080,-16048)
Spells.A02B.onSetup(respawn)
assert(respawn.paused and XallarathSiege.remaining(respawn)==2 and #alive('o02E')==2)
for _,f in ipairs(deaths[oldNorth]) do f(oldNorth) end
assert(XallarathSiege.remaining(respawn)==2, 'Old siege callbacks must not affect a respawn')
advance(1);assert(#alive()==9)
Hero[1].x,Hero[1].y=0,0;advance(31)
assert(#alive()==3, 'Abandoned armies are removed instead of accumulating')
Hero[1].x,Hero[1].y=respawn.x,respawn.y;advance(1);assert(#alive()==9)
print('PASS: two-front siege, idle/capped waves, freed capacity, independent gate destruction, barrier release, mapped ground ambush, beam heights, heavy-summon cap, cleanup and respawn isolation.')
