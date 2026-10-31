local env=setmetatable({}, {__index=_G}); local _ENV=env
OnInit={final=function(_,cb) cb(function() end) end}
Player,GetPlayerId,FourCC=function(p) return p end,function(p) return p end,function(id) return id end
Hero,Unit,Profile={}, {}, {}
for i=1,3 do Hero[i]={owner=i-1,alive=true,abilities={},near=true}; Unit[Hero[i]]={busy=false}; Profile[i]={} end
User={first={id=1,player=0,next={id=2,player=1,next={id=3,player=2}}}}
for i=0,2 do User[i]={nameColored='P'..i} end
local now,timers=0,{}
TimerQueue={callDelayed=function(_,delay,f,...)
    timers[#timers+1]={at=now+delay,callback=f,args={...}}
end}
local function advance(time)
    local until_time=now+time
    while true do
        local best
        for i,t in ipairs(timers) do if t.at<=until_time and (not best or t.at<timers[best].at) then best=i end end
        if not best then break end
        local t=table.remove(timers,best); now=t.at; t.callback(table.unpack(t.args))
    end
    now=until_time
end
local fatal,cleanup={},{}
EVENT_ON_FATAL_DAMAGE={register_unit_action=function(_,u,cb) fatal[u]=cb end,
    unregister_unit_action=function(_,u) fatal[u]=nil end}
EVENT_ON_CLEANUP={register_action=function(_,pid,cb) assert(not cleanup[pid]);cleanup[pid]=cb end}
GetUnitTypeId=function(u) return u and not u.removed and 1 or 0 end
UnitAlive=function(u) return u and u.alive end
IsUnitInRangeXY=function(u) return u and u.near end
GetUnitAbilityLevel=function(u,id) return u.abilities[id] or 0 end
UnitAddAbility=function(u,id) u.abilities[id]=1 end
UnitRemoveAbility=function(u,id) u.abilities[id]=nil end
ABIL_AVUL='invulnerable'
PauseUnit=function(u,value) u.paused=value end
SetUnitAnimation=function(u,value) u.animation=value end
local teleports,moves,alliances={},{},{}
DisableBackpackTeleports=function(pid,value) teleports[pid]=value end
MoveHero=function(pid,x,y) assert(Hero[pid]); moves[pid]={x,y} end
SetWidgetLife=function(u,v) u.life=v end
BlzGetUnitMaxHP=function() return 100 end
GetOwningPlayer=function(u) return u.owner end
SetPlayerAllianceStateBJ=function(a,b,s) alliances[a..':'..b]=s end
bj_ALLIANCE_UNALLIED,bj_ALLIANCE_ALLIED_VISION='enemy','ally'
CleanupSummons,BlzSetUnitFacingEx,SoundHandler,UnitRemoveBuffs=function() end,function() end,function() end,function() end
Buff={dispelAll=function() end}
DisplayTextToPlayer,DisplayTextToForce=function() end,function() end
TOWN_CENTER_X,TOWN_CENTER_Y=11,22
gg_rct_Arena1Spawn1,gg_rct_Arena1Spawn2={x=100,y=100},{x=200,y=100}
gg_rct_Arena3Spawn1,gg_rct_Arena3Spawn2={x=300,y=100},{x=400,y=100}
gg_rct_Arena2={}
GetRectCenterX,GetRectCenterY=function(r) return r.x end,function(r) return r.y end
GetRectMinX,GetRectMaxX,GetRectMinY,GetRectMaxY=function() return 0 end,function() return 100 end,function() return 0 end,function() return 100 end
GetRandomInt,GetRandomReal=function() return 0 end,function() return 50 end
local walkable,attempts=true,0
IsTerrainWalkable=function() attempts=attempts+1; return walkable end
local button
SimpleButton={create=function()
    button={frame={},onClick=function(self,cb) self.click=cb end};return button
end}
BlzGetOriginFrame,BlzFrameClearAllPoints,BlzFrameSetPoint,BlzFrameSetVisible,BlzFrameSetEnable=function() return {} end,function() end,function() end,function() end,function() end
GetLocalPlayer,GetTriggerPlayer,BlzGetTriggerFrame=function() return 0 end,function() return 0 end,function() return {} end
local actions = {}
NPCInteractions={add=function(_, action) actions[action.key]=action end}
local menu
DialogWindow={create=function(pid,_,cb)
    menu={pid=pid,callback=cb,addButton=function() end,display=function() end,destroy=function() end};return menu
end}
assert(loadfile('cotlua/src/gameplay/players/pvp.lua','t',env))()
-- Native first-row menu index must choose FFA, not the next arena.
actions.enter_pvp.run(1); menu.callback(menu,1); assert(PVP.getArena(1)==1)
assert(PVP.queue(2,1) and alliances['0:1']=='enemy' and alliances['0:2']=='ally')
local damage={value=999};fatal[Hero[1]](Hero[1],Hero[2],damage);assert(damage.value==0)
PVP.leave(1); local old=Hero[1]; Hero[1]={owner=0,alive=true,abilities={},near=true};Unit[Hero[1]]={}
advance(5); assert(Hero[1].paused==nil and fatal[old]==nil, 'Old FFA completion altered a replacement hero')
cleanup[2](2);assert(not PVP.getArena(2) and not teleports[2] and alliances['0:1']=='ally')
-- Both duel participants are tracked by ID, paused only until countdown, and cannot teleport.
assert(PVP.queue(1,2) and PVP.queue(2,2))
assert(PVP.getArena(1)==2 and PVP.getArena(2)==2 and teleports[1] and teleports[2])
assert(Hero[1].paused and Hero[2].paused)
advance(3);assert(not Hero[1].paused and not Hero[2].paused)
damage={value=999};fatal[Hero[1]](Hero[1],Hero[2],damage)
assert(damage.value==0 and Hero[2].paused)
advance(3); assert(not PVP.getArena(1) and not PVP.getArena(2) and not fatal[Hero[2]])
assert(not teleports[1] and not teleports[2] and Hero[1].life==100 and moves[1][1]==11)
assert(not Hero[1].paused and not Hero[2].paused and alliances['0:1']=='ally')
-- Forfeit/repick during countdown cleans the opponent and invalidates its timer.
PVP.queue(1,3);PVP.queue(2,3);cleanup[1](1)
assert(not PVP.getArena(2) and not Hero[2].paused and not fatal[Hero[2]])
Hero[1]={owner=0,alive=true,abilities={},near=true};Unit[Hero[1]]={}
advance(4);assert(not Hero[2].paused and not Hero[1].paused)
-- Invalid/stale queue requests and completely blocked terrain fail without looping forever.
Hero[1].near=false;assert(not PVP.queue(1,2));Hero[1].near=true
PVP.queue(1,2);Hero[1].near=false;advance(1);assert(not PVP.getQueuedArena(1));Hero[1].near=true
walkable=false;attempts=0;assert(not PVP.queue(1,1) and attempts==64)
assert(not PVP.queue(1,0) and not PVP.queue(1,1.5))
print('PASS: PvP menu indexes, numeric membership, both teleport locks, combat/forfeit/cleanup, stale hero timers, alliances and bounded FFA spawns.')
