-- Real action handlers through the shared authoritative controller.
local function read(path)
    local f = assert(io.open('cotlua/src/' .. path, 'rb')); local s = f:read('*a'):gsub('\r\n', '\n'); f:close(); return s
end
local function environment()
    local env = setmetatable({}, {__index = _G}); env._G = env
    env.OnInit = {final = function(_, callback) callback(function() end) end}
    env.FourCC, env.Player, env.GetPlayerId = function(v) return v end, function(v) return v end, function(v) return v end
    env.Hero = {[1] = {alive = true, level = 100}, [2] = {alive = true, level = 100}}
    env.UnitAlive, env.IsUnitHidden = function(u) return u and u.alive end, function() return false end
    env.IsUnitInRange = function() return true end
    env.GetUnitTypeId, env.GetHeroLevel = function(u) return u.id end, function(u) return u.level end
    env.GetUnitLevel = env.GetHeroLevel
    env.UnitRemoveAbility, env.UnitAddAbility = function() end, function() end
    env.RegisterPlayerUnitEvent, env.SyncCallback = function() end, function() end
    env.TimerQueue = {callDelayed = function() end}
    env.DisplayTextToPlayer, env.DisplayTextToForce = function() end, function() end
    assert(load(read('gameplay/world/npc_interactions.lua'), 'NPC controller', 't', env))()
    env.run = function(pid, npc, key)
        local N = env.NPCInteractions
        N.select(pid, npc)
        local s = N.sessions[pid]
        return N.execute(pid, s.serial, s.revision, key)
    end
    return env
end
do
    local env = environment(); local _ENV = env
    GOLD, PLATINUM, CRYSTAL = 0, 1, 2
    local balances = {[0] = 0, 2, 0}
    GetCurrency = function(_, currency) return balances[currency] end
    AddCurrency = function(_, currency, amount) balances[currency] = balances[currency] + amount end
    ConversionEffect = function() end
    local source = read('gameplay/economy/currency.lua')
    local a, b = assert(source:find('    -- Exchanges', 1, true)), assert(source:find('    -- buy platinum', 1, true))
    assert(load(source:sub(a, b - 1), 'currency actions', 't', env))()
    local npc = {id = 'n0A2', alive = true}
    assert(not run(1, npc, 'exchange_platinum_crystal') and balances[1] == 2 and balances[2] == 0)
    balances[1] = 3
    assert(run(1, npc, 'exchange_platinum_crystal') and balances[1] == 0 and balances[2] == 1)
    assert(run(1, npc, 'exchange_crystal_gold') and balances[0] == 500000 and balances[2] == 0)
    assert(not run(1, npc, 'exchange_crystal_gold') and balances[0] == 500000)
end
do
    local env = environment(); local _ENV = env
    local awarded, removed = 0, 0
    Dungeon = {define = function(id)
        assert(id == 'naga_dungeon'); return {players = {}, isEligible = function() return true end}
    end}
    TableHas = function(t, x) for _, v in ipairs(t) do if x == v then return true end end return false end
    RemoveUnit, Fade = function() removed = removed + 1 end, function() end
    AddSpecialEffectTarget, AddSpecialEffect, DestroyEffect = function() end, function() end, function() end
    DisplayTimedTextToTable = function() end
    GetUnitX, GetUnitY = function() return 0 end, function() return 0 end
    AddCurrency = function() awarded = awarded + 1 end
    assert(load(read('content/dungeons/naga.lua'), 'actual Naga dungeon', 't', env))()
    local dungeon, chest = DUNGEON_NAGA, {id = 'h002', alive = true}
    local entrance = {id = 'n01K', alive = true}
    assert(NPCInteractions.select(1, entrance))
    local entrance_row = NPCInteractions.rows(1)[1]
    assert(not entrance_row.available and entrance_row.detail:find('|cffff0000Level Requirement: |r400\n', 1, true) == 1)
    Hero[1].level = 400
    entrance_row = NPCInteractions.rows(1)[1]
    assert(entrance_row.available and entrance_row.detail:find('|cffff0000Level Requirement: |r400\n', 1, true) == 1)
    Hero[1].level = 100
    dungeon.players, dungeon.chest, dungeon.floor = {1, 2}, chest, 3
    assert(not run(1, {id = 'h002', alive = true}, 'open_naga_chest'), 'Other chest accepted')
    assert(run(1, chest, 'open_naga_chest') and awarded == 4 and not dungeon.chest)
    assert(not run(2, chest, 'open_naga_chest') and awarded == 4, 'Second party member duplicated reward')
end
do
    local env = environment(); local _ENV = env
    local trainers, spawned = {}, {}
    PLAYER_NEUTRAL_PASSIVE, PLAYER_CREEP = 15, 11
    UnitData = {[0] = 'p1', 'p2', 'c1', 'c2', p1 = {mode = 0}, p2 = {mode = 0}, c1 = {mode = 1}, c2 = {mode = 1}}
    gg_rct_PrechaosTrainingSpawn, gg_rct_ChaosTrainingSpawn = {}, {}
    RectContainsCoords = function(r, flag) return (r == gg_rct_PrechaosTrainingSpawn and flag == 0) or (r == gg_rct_ChaosTrainingSpawn and flag == 1) end
    GetUnitX, GetUnitY = function(u) return u.flag end, function() return 0 end
    Hero[1].flag, Hero[2].flag = 0, 1
    CreateUnit = function(owner, id)
        local u = {id = id, alive = true}
        if owner == 15 then trainers[#trainers + 1] = u else spawned[#spawned + 1] = id end
        return u
    end
    GetRectMinX, GetRectMaxX, GetRectMinY, GetRectMaxY, GetRandomReal = function() return 0 end, function() return 0 end, function() return 0 end, function() return 0 end, function() return 0 end
    EVENT_ON_UNIT_DEATH = {register_unit_action = function() end}
    assert(load(read('gameplay/world/training.lua'), 'actual training actions', 't', env))()
    assert(not run(2, trainers[1], 'train_spawn'), 'Wrong arena accepted')
    assert(not run(1, trainers[1], 'train_previous'))
    assert(run(1, trainers[1], 'train_spawn') and spawned[1] == 'p1')
    assert(run(1, trainers[1], 'train_next') and not run(1, trainers[1], 'train_next'))
    assert(run(1, trainers[1], 'train_spawn') and spawned[2] == 'p2')
    assert(run(2, trainers[2], 'train_spawn') and spawned[3] == 'c1')
    assert(run(2, trainers[2], 'train_next') and run(2, trainers[2], 'train_spawn') and spawned[4] == 'c2')
end
do
    local env = environment(); local _ENV = env
    Defeat_The_Horde_Quest, gg_unit_n02Q_0382 = {}, {id = 'n02Q', alive = true}
    kroresh = {id = 'kroresh', alive = true}
    local deaths, rewards = {}, 0
    register_quest_reward, DestroyEffect, AddSpecialEffectTarget = function() end, function() end, function() end
    IsQuestCompleted, IsQuestDiscovered = function(q) return q.completed == true end, function(q) return q.discovered == true end
    QuestSetCompleted, QuestSetDiscovered = function(q, v) q.completed = v end, function(q, v) q.discovered = v end
    QuestMessageBJ, PingMinimap, SetUnitPosition, BlzSetUnitFacingEx, SetCinematicScene = function() end, function() end, function() end, function() end, function() end
    CreateGroup = function() return {} end
    GroupEnumUnitsOfPlayer, DestroyGroup = function() end, function() end
    BlzGroupGetSize = function() return 0 end
    GetUnitAbilityLevel = function() return 1 end
    Filter = function(v) return v end
    GetPlayerColor = function() return 0 end
    local orc
    CreateUnit = function() orc = {id = 'o01I', alive = true}; return orc end
    IssuePointOrder = function() end
    EVENT_ON_UNIT_DEATH = {register_unit_action = function(_, u, action) deaths[u] = action end}
    PlayerAddItemById = function(pid, id) assert(pid == 1 and id == 'I041'); rewards = rewards + 1 end
    local source = read('gameplay/world/quests.lua')
    local a, b = assert(source:find('    -- the horde', 1, true)), assert(source:find('    -- evil shopkeeper necklace quest', 1, true))
    assert(load(source:sub(a, b - 1), 'actual Horde quest', 't', env))()
    Hero[1].level = 99
    assert(not run(1, gg_unit_n02Q_0382, 'horde_quest') and not Defeat_The_Horde_Quest.discovered)
    Hero[1].level = 100
    assert(run(1, gg_unit_n02Q_0382, 'horde_quest') and Defeat_The_Horde_Quest.discovered and orc)
    deaths[orc](orc); assert(deaths[kroresh], 'Last orc did not unlock Kroresh')
    deaths[kroresh](); assert(Defeat_The_Horde_Quest.completed)
    assert(run(1, gg_unit_n02Q_0382, 'horde_quest') and rewards == 1)
    assert(not run(2, gg_unit_n02Q_0382, 'horde_quest') and rewards == 1, 'Shared key was rewarded twice')
end
do
    local env = environment(); local _ENV = env
    local source = read('gameplay/world/struggle.lua')
    local a = assert(source:find("    NPCInteractions.add(FourCC('h059')", 1, true))
    local b = assert(source:find('    function Struggle.isActive()', a, true))
    assert(load(source:sub(a, b - 1), 'actual Struggle action', 't', env))()
    local director = {id = 'h059', alive = true}
    active = false
    assert(NPCInteractions.select(1, director))
    local row = NPCInteractions.rows(1)[1]
    assert(row.name == 'Infinite Struggle' and row.available and #row.detail > 100)
    assert(row.detail:find('Every 5 waves', 1, true) and row.detail:find('within 50 levels', 1, true)
        and row.detail:find('forfeits the unclaimed reward', 1, true), 'Struggle lost its entry/checkpoint tooltip')
    active = true
    row = NPCInteractions.rows(1)[1]
    assert(not row.available and row.status == 'Already in progress.' and #row.detail > 100)
end
-- The complete migration leaves item lookup only for genuine pickup effects.
for _, path in ipairs({'gameplay/world/quests.lua', 'gameplay/economy/currency.lua', 'gameplay/world/training.lua',
    'gameplay/world/colosseum.lua', 'gameplay/world/struggle.lua', 'gameplay/world/boss.lua', 'gameplay/world/chaos.lua',
    'gameplay/world/town.lua', 'gameplay/dungeons/dungeon.lua', 'gameplay/players/pvp.lua',
    'content/dungeons/naga.lua', 'content/dungeons/azazoth.lua', 'content/shops/socket_workshop.lua'}) do
    local source = read(path)
    for key in source:gmatch("ITEM_LOOKUP%[FourCC%('([^']+)'%)%]%s*=") do
        assert(({I040 = true, I041 = true, I042 = true, I04G = true, I052 = true})[key], path .. ': legacy NPC lookup ' .. key)
    end
    assert(not source:match('ON_BUY_LOOKUP%[.-%]%s*='), path .. ': legacy buy action remains')
end
print('PASS: preserved exchange costs, one-shot party chest, data-backed trainers and tier bounds, Horde acceptance/combat/key reward, and complete legacy action audit.')
