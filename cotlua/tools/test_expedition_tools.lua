-- Actual world tools, tree enumeration, item handlers, shops and Teleport.
-- Native APIs are mocked; engine targeting and collision need in-game testing.
local env=setmetatable({}, {__index=_G});env._G=env
local _ENV=env
OnInit={global=function(_,f) f(function() end) end,final=function(_,f) f(function() end) end}
FourCC=function(s) return string.unpack('>I4',s) end
Player=function(pid) return pid end
local deaths,cleanups,loaded,created,messages,timers={},{},{},{},{},{}
local function event(storage)
    return {register_unit_action=function(_,u,f) storage[u]=storage[u] or {};table.insert(storage[u],f) end,
        register_action=function(_,pid,f) storage[pid]=storage[pid] or {};table.insert(storage[pid],f) end}
end
EVENT_ON_UNIT_DEATH,EVENT_ON_CLEANUP=event(deaths),event(cleanups)
Profile={registerHeroLoadedAction=function(f) loaded[#loaded+1]=f end}
User={first={id=1,next={id=2}}}
GetUnitX,GetUnitY=function(u) return u.x end,function(u) return u.y end
GetOwningPlayer,GetPlayerId=function(u) return u.owner end,function(p) return p end
GetPlayerName=function(p) return 'Player '..p end
UnitAlive=function(u) return u and u.alive and not u.removed end
IsUnitHidden,IsUnitPaused=function(u) return u.hidden end,function(u) return u.paused end
IsUnitAlly=function(u,p) return p<2 and u.owner<2 end
Rect=function(x0,y0,x1,y1) return {x0,y0,x1,y1} end
MAIN_MAP={rect=Rect(-1000,-1000,10000,10000)}
RectContainsCoords=function(r,x,y) return x>=r[1] and y>=r[2] and x<=r[3] and y<=r[4] end
RectContainsUnit=function(r,u) return RectContainsCoords(r,u.x,u.y) end
IsProtectedArea=function(x) return x<0 end
local blocked=false
IsTerrainWalkable=function() return not blocked end
RemoveUnit=function(u) u.removed=true end
CreateUnit=function(owner,id,x,y)
    local u={owner=owner,id=id,x=x,y=y,alive=true};created[#created+1]=u;return u
end
BlzSetUnitName=function(u,name) u.name=name end
DisplayTextToPlayer,DisplayTimedTextToPlayer=function(...) messages[#messages+1]={...} end,function(...) messages[#messages+1]={...} end
AddSpecialEffect,AddSpecialEffectTarget=function() return {} end,function() return {} end
DestroyEffect=function(e) e.destroyed=true end
Hero={[1]=CreateUnit(0,1,1000,1000),[2]=CreateUnit(1,1,2000,2000)}
Backpack={[1]=CreateUnit(0,2,1000,1000),[2]=CreateUnit(1,2,2000,2000)}
Unit=setmetatable({}, {__index=function(t,u) local d={busy=false};rawset(t,u,d);return d end})
Profile[1]={hero={items={},stash={}}};Profile[2]={hero={items={},stash={}}}
local enum,trees=nil,{}
GetEnumDestructable=function() return enum end
GetDestructableTypeId,GetDestructableX,GetDestructableY=function(d) return d.id end,function(d) return d.x end,function(d) return d.y end
GetDestructableLife=function(d) return d.life end
KillDestructable=function(d) d.life=0 end
RemoveRect=function() end
DistanceCoords=function(x,y,x2,y2) return math.sqrt((x-x2)^2+(y-y2)^2) end
EnumDestructablesInRect=function(r,_,f)
    for _,d in ipairs(trees) do if RectContainsCoords(r,d.x,d.y) then enum=d;f() end end
end
local function source(p) assert(loadfile('cotlua/src/'..p,'t',env))() end
source('gameplay/world/world_destructables.lua')
source('gameplay/world/expedition_tools.lua')
trees={{id=FourCC('ITtw'),x=1000,y=1000,life=100},{id=FourCC('ITtw'),x=1400,y=1000,life=100},
    {id=FourCC('B00O'),x=1000,y=1000,life=100},{id=FourCC('ITtw'),x=1200,y=1000,life=0}}
assert(ExpeditionTools.clearTrees(1) and trees[1].life==0)
assert(trees[2].life==100 and trees[3].life==100, 'Only nearby living trees may be cleared')
assert(not ExpeditionTools.clearTrees(1), 'Empty clears must fail without consuming an item')
Hero[1].x=-500;assert(not ExpeditionTools.clearTrees(1) and not ExpeditionTools.placeWaypoint(1))
Hero[1].x=1000;blocked=true;assert(not ExpeditionTools.placeWaypoint(1));blocked=false
assert(ExpeditionTools.placeWaypoint(1));local first=created[#created]
assert(ExpeditionTools.isWaypoint(first) and first.id==FourCC('oeye') and first.name:find('Expedition Waypoint'))
assert(ExpeditionTools.placeWaypoint(1));local ward=created[#created]
assert(first.removed and not ExpeditionTools.isWaypoint(first) and ExpeditionTools.isWaypoint(ward))
for _,f in ipairs(deaths[first]) do f(first) end
assert(ExpeditionTools.isWaypoint(ward), 'Old callbacks cannot remove a replacement')
source('gameplay/items/item_use.lua')
local definitions={}
RuntimeItemDefinitions={define=function(key,spec) spec.key=key;definitions[key]=spec;return spec end,
    is=function(item,key) return item and item.runtime_definition==definitions[key] end}
Spells={};Spell={define=function(id) local s={id=FourCC(id)};Spells[s.id]=s;return s end}
BlzSetAbilityExtendedTooltip=function() end
TYPE_CONSUMABLE_INDEX,ITEM_TIER,ITEM_NOCRAFT,ITEM_LIMIT=1,2,3,4
MAX_INVENTORY_SLOTS,MAX_STASH_SLOTS=24,72
source('gameplay/items/faction_consumables.lua')
local function item(key,slot)
    local i={runtime_definition=definitions[key],alive=true,destroy=function(self) self.alive=false end}
    Profile[1].hero.items[slot]=i;return i
end
local charge=item(FactionConsumables.CLEARING_CHARGE_KEY,1)
assert(not ItemUse.use(1,1).ok and charge.alive)
trees[1].life=100;assert(ItemUse.use(1,1).ok and not charge.alive)
local waystone=item(FactionConsumables.EXPEDITION_WAYPOINT_KEY,2)
Unit[Hero[1]].busy=true;assert(not ItemUse.use(1,2).ok and waystone.alive)
Unit[Hero[1]].busy=false;assert(ItemUse.use(1,2).ok and not waystone.alive)
ward=created[#created]
assert(definitions.clearing_charge.id==106 and definitions.expedition_waypoint.id==107)
assert(definitions.clearing_charge.faction_rank_requirement==nil and definitions.expedition_waypoint.faction_rank_requirement==1)

-- Inspect the actual catalogs, including membership/rank restrictions.
local shops={}
CreateShop=function(id) shops[id]=shops[id] or {offers={}} end
ShopAddCategory=function() return 1 end
ShopSetAccess,SetItemPrice,ShopAddItem=function() end,function() end,function() end
ShopAddOffer=function(id,offer) table.insert(shops[id].offers,offer) end
PotionService={STONEBLOOD_KEY='stone',TEMPEST_KEY='tempest',HUNTERS_KEY='hunter',getCatalogPresentation=function() return 'Potion','icon','text' end}
PotionMasterServices={addToShop=function() end}
FactionConsumables.getCatalogPresentation=function(key) local d=definitions[key];return d.name,d.icon,d.tooltip end
local rank,level=1,200
Faction={getFaction=function() return {id=1} end,getRank=function() return rank end,getReputation=function() return 0 end}
GetHeroLevel=function() return level end
source('content/shops/faction.lua');source('content/shops/town.lua')
local function offer(id,key)
    for _,o in ipairs(shops[FourCC(id)].offers) do if o.key==key then return o end end
    error('Missing offer '..key)
end
assert(offer('n01A','town_clearing_charge').price==100)
for i,id in ipairs({'n004','n0P0','n0P1'}) do
    assert(#shops[FourCC(id)].offers==5)
    assert(offer(id,'faction_'..i..'_clearing_charge').price.faction==1)
    assert(offer(id,'faction_'..i..'_expedition_waypoint').price.faction==10)
end
assert(offer('n004','faction_1_expedition_waypoint').availability(1))
level=199;assert(not offer('n004','faction_1_expedition_waypoint').availability(1));level=200
assert(not offer('n0P0','faction_2_expedition_waypoint').availability(1))

TimerQueue={};FPS_32=1/32
local function new_timer(pid)
    local pt={pid=pid,after=function(self,_,f) self.callback=f end}
    function pt:destroy() if self.onRemove then self.onRemove() end;if self.sfx then DestroyEffect(self.sfx) end end
    timers[#timers+1]=pt;return pt
end
TimerList={[1]={add=function() return new_timer(1) end}}
BlzPauseUnitEx=function(u,value) u.paused=value end
SetUnitPosition=function(u,x,y) u.x,u.y=x,y end
local stopped=0
ORDER_ID_STOP=1;IssueImmediateOrderById=function() stopped=stopped+1 end
source('gameplay/players/teleport_abilities.lua')
local function cast(target)
    TELEPORT.onCast({pid=1,target=target,ablev=1})
end
local grunt=CreateUnit(0,3,3000,3000)
local fakeHero=CreateUnit(1,1,3000,3000)
local count=#timers
cast(grunt);cast(fakeHero);assert(#timers==count, 'Ordinary allied units and hero clones cannot be anchors')
TELEPORT.preCast(1,1,Backpack[1],grunt);assert(stopped==1)
cast(ward);local pt=timers[#timers];assert(Unit[Hero[1]].busy and Backpack[1].paused)
local origin=Hero[1].x
ward.alive=false;pt.callback(pt);pt:destroy()
assert(Hero[1].x==origin and not Unit[Hero[1]].busy and not Backpack[1].paused, 'Dead ward must cancel and release state')
cast(Hero[2]);pt=timers[#timers];Hero[2].x=4000;pt.callback(pt);pt:destroy()
assert(Hero[1].x==4096 and Backpack[1].x==4096, 'Arrival follows the valid target')
cast(Hero[2]);pt=timers[#timers];blocked=true;origin=Hero[1].x;pt.callback(pt);pt:destroy();blocked=false
assert(Hero[1].x==origin and not Unit[Hero[1]].busy and not Backpack[1].paused)
cast(Hero[2]);pt=timers[#timers];local oldHero,oldBag=Hero[1],Backpack[1]
Hero[1],Backpack[1]=CreateUnit(0,1,1000,1000),CreateUnit(0,2,1000,1000)
Unit[Hero[1]].busy=true;Backpack[1].paused=true;pt.callback(pt);pt:destroy()
assert(Hero[1].x==1000 and Unit[Hero[1]].busy and Backpack[1].paused, 'Old teleport must not affect a replacement character')
Unit[Hero[1]].busy=false;Backpack[1].paused=false
assert(ExpeditionTools.placeWaypoint(1));ward=created[#created]
for _,f in ipairs(loaded) do f(1) end
assert(ward.removed and not ExpeditionTools.isWaypoint(ward))
assert(ExpeditionTools.placeWaypoint(1));ward=created[#created]
for _,f in ipairs(cleanups[1]) do f(1) end
assert(ward.removed and not ExpeditionTools.isWaypoint(ward))
print('PASS: tree-only clearing, no-consume failures, waypoint ownership/replacement/cleanup, town/faction offers, allied hero/ward targeting and stale/blocked/dead-target teleport cleanup.')
