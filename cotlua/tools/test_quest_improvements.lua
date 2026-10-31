local function environment()
    local env = setmetatable({}, {__index = _G})
    env.OnInit = {final = function(_, cb) cb(function() end) end}
    env.__jarray = function(value) return setmetatable({}, {__index = function() return value end}) end
    env.Player, env.FourCC = function(p) return p end, function(id) return id end
    return env
end
local function read(path)
    local f = assert(io.open(path, 'rb')); local s = f:read('*a'):gsub('\r\n','\n'); f:close(); return s
end
do
    local env = environment(); local _ENV = env
    local actions = {}
    NPCInteractions = {add = function(_, action) actions[action.key] = action end}
    ITEM_LOOKUP, ON_BUY_LOOKUP, Hero = {}, {}, {[1] = {}}
    CreateQuestBJ = function() return {} end
    IsQuestCompleted, IsQuestDiscovered = function(q) return q.completed == true end, function(q) return q.discovered == true end
    QuestSetCompleted, QuestSetDiscovered = function(q,v) q.completed=v end, function(q,v) q.discovered=v end
    QuestMessageBJ, DestroyEffect = function() end, function() end
    PlayerHasItemType, GetHeroLevel = function() return false end, function() return 1 end
    local acquired, opened = 0, 0
    DisplayTextToForce = function() end
    StartSound = function() acquired = acquired + 1 end
    OpenGodsPortal = function() opened = opened + 1 end
    TimerQueue = {callDelayed = function(_, _, callback) callback() end}
    local source = read('cotlua/src/gameplay/world/quests.lua')
    local first = assert(source:find('    -- the goddesses\' keys',1,true))
    local last = assert(source:find('    -- the horde',first,true))
    assert(load(source:sub(first,last-1),'actual key quest','t',env))()
    for _=1,3 do ITEM_LOOKUP.I040() end
    actions.goddess_keys.run(1); assert(opened==0 and acquired==1)
    ITEM_LOOKUP.I041(); actions.goddess_keys.run(1); assert(opened==0)
    ITEM_LOOKUP.I042(); actions.goddess_keys.run(1); assert(opened==1 and acquired==3)
    ITEM_LOOKUP.I042(); actions.goddess_keys.run(1); assert(opened==1)
end
do
    local env = environment(); local _ENV = env
    CHAOS_MODE, PLAYER_NEUTRAL_PASSIVE, FACTION = true, 15, 4
    Hero = {[1] = {}}
    Profile = {[1] = {hero = {faction_reputation = __jarray(0), faction_point_balances = __jarray(0)}}, registerHeroLoadedAction = function() end}
    User = {[0] = {nameColored = 'Tester'}, first = {id=1}}
    EVENT_ON_CLEANUP = {register_action=function() end}
    local selected
    EVENT_ON_UNIT_SELECT = {register_unit_action=function(_,_,cb) selected=cb end}
    RewardNotifications, ResourceChanges = {registerKillAction=function() end}, {registerHealAction=function() end}
    RegisterCurrencyChangedAction = function() end
    TimerQueue = {callDelayed=function() return {} end, disableCallback=function() end, getRemaining=function() return 20 end}
    local points, pending, refreshed, ended = 50, nil, 0, 0
    GetCurrency, SetCurrency, AddCurrency = function() return points end, function(_,_,v) points=v end, function(_,_,v) points=points+v end
    CreateUnit, BlzSetUnitName, IsUnitInRange = function() return {} end, function() end, function() return true end
    DisplayTextToPlayer, DisplayTextToForce, StartSound = function() end, function() end, function() end
    StartSoundForPlayerBJ = function() end
    Weather = {refreshUnit=function() end}
    assert(loadfile('cotlua/src/gameplay/factions/faction.lua','t',env))()
    local noop=function() end
    local view={onSelected=noop, display=noop, refreshFaction=noop, refreshBulletin=noop, refreshRotation=noop,
        refreshQuest=function() refreshed=refreshed+1 end, questAccepted=noop, refreshProgress=noop,
        promptJoin=function(_,_,cb) pending=cb; return true end,
        promptQuest=function(_,_,cb) pending=cb; return true end,
        promptAbandon=function(_,_,cb) pending=cb; return true end}
    Faction.bindView(view)
    local faction=Faction.create(1,'Test faction',0,0,{ICON='icon',add=noop},'description')
    for diff=1,3 do faction:addQuest(Quest.create('Quest '..diff,'description','icon',diff,'kill_units',10,5,5)) end
    selected(faction.leader,1); pending(1)
    Quest.select(1,1); pending(1)
    local active=Quest.getActive(1); active.end_action=function(_,_,completed) assert(not completed); ended=ended+1 end
    assert(Quest.progress(1,'kill_units',3))
    assert(not Quest.progress(1,'kill_units',-2) and not Quest.progress(1,'kill_units',0/0))
    assert(select(2,Quest.getActive(1))==3)
    local offers=Quest.quests[1]; local before=refreshed
    Quest.select(1,1); local abandon=pending
    assert(Quest.getActive(1)==active, 'Abandon happened before confirmation')
    assert(abandon(1))
    assert(not Quest.getActive(1) and ended==1 and refreshed==before+3 and Quest.quests[1]==offers and points==0)
    -- Repeated/stale prompts cannot cancel a different active contract.
    Quest.select(1,2); pending(1); assert(not abandon(1) and Quest.getActive(1)==offers[2])
    Quest.abandon(1)
    Quest.select(1,1); local stale_accept=pending
    Quest.quests[1][1]=Quest.create('New offer','description','icon',1,'kill_units',10,5,5)
    stale_accept(1); assert(not Quest.getActive(1), 'Old rotation prompt accepted an expired offer')
end
print('PASS: three distinct goddess keys, confirmed faction abandonment, unchanged offers/rewards, safe progress and stale acceptance guards.')
