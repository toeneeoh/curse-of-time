OnInit.final('XallarathSiege', function(Require)
    Require('XallarathLayout')
    Require('Events')
    Require('RuntimeSpells')
    Require('UnitTable')
    Require('Variables')
    Require('Users')
    Require('TimerQueue')

    XallarathSiege = {}
    local S, layout = XallarathSiege, XallarathLayout
    local current
    local AVUL = FourCC('Avul')
    local types = {FourCC('o030'), FourCC('o02W'), FourCC('o036'), FourCC('o02Y'), FourCC('o033')}
    S.wavePeriod, S.garrisonCap, S.ambushCap, S.summonCap = 25, 6, 6, 4
    local function live(list)
        for i = #list, 1, -1 do
            if not UnitAlive(list[i]) then RemoveUnit(list[i]); table.remove(list, i) end
        end
        return #list
    end
    local function remove_units(list)
        for i = #list, 1, -1 do RemoveUnit(list[i]); list[i] = nil end
    end
    local function nearby(boss)
        local result, user = {}, User.first
        while user do
            local hero = Hero[user.id]
            if hero and UnitAlive(hero) and not IsUnitHidden(hero) and IsUnitInRange(hero, boss, 3000.) then
                result[#result + 1] = {pid = user.id, hero = hero}
            end
            user = user.next
        end
        return result
    end
    local function message(e, text)
        for _, member in ipairs(nearby(e.boss)) do
            DisplayTimedTextToPlayer(Player(member.pid - 1), 0., 0., 7., text)
        end
    end
    local function clear(e)
        if e.cleared then return end
        e.cleared = true
        if e.barrier then DestroyEffect(e.barrier); e.barrier = nil end
        RuntimeSpells.unbind(e.boss)
        for _, post in ipairs(e.posts) do
            remove_units(post.guards)
            if post.unit then RuntimeSpells.unbind(post.unit); RemoveUnit(post.unit); post.unit = nil end
        end
        remove_units(e.ambushers); remove_units(e.summons)
        if UnitAlive(e.boss) and e.remaining > 0 then
            UnitRemoveAbility(e.boss, AVUL); PauseUnit(e.boss, false)
        end
    end
    function S.isCurrent(boss) return current ~= nil and current.boss == boss and not current.cleared and UnitAlive(boss) end
    function S.remaining(boss) return S.isCurrent(boss) and current.remaining or 0 end
    function S.canAmbush(boss)
        return S.isCurrent(boss) and current.remaining == 0 and live(current.ambushers) == 0
    end
    function S.trackAmbusher(boss, unit)
        if not S.isCurrent(boss) or live(current.ambushers) >= S.ambushCap then RemoveUnit(unit); return false end
        current.ambushers[#current.ambushers + 1] = unit
        return true
    end
    function S.canReinforce(boss)
        return S.isCurrent(boss) and current.remaining == 0 and live(current.summons) <= S.summonCap - 2
    end
    function S.spawnReinforcements(boss)
        if not S.canReinforce(boss) then return end
        for _, post in ipairs(layout.outposts) do
            local p = post.summon
            local unit = CreateUnit(PLAYER_BOSS, FourCC('o034'), p.x, p.y, 270.)
            SetUnitPosition(unit, p.x, p.y)
            UnitApplyTimedLife(unit, FourCC('BTLF'), 120.)
            current.summons[#current.summons + 1] = unit
            IssuePointOrder(unit, 'attack', GetUnitX(boss), GetUnitY(boss))
        end
    end
    RuntimeSpells.define('xallarath.war_gate_barrier', {
        name = 'War Gate Barrier', icon = 'ReplaceableTextures\\CommandButtons\\BTNDemonGate.blp', passive = true,
        description = function(_, e)
            if e.remaining == 0 then return 'Both War Gates have fallen. Xallarath is vulnerable.' end
            return 'Xallarath is protected and cannot fight until both Forgotten War Gates are destroyed.\n'
                .. e.remaining .. ' War Gates remain: one on the northern platform and one on the western platform.\nDestroying a gate permanently stops its reinforcements for this siege.'
        end,
    })
    RuntimeSpells.define('xallarath.garrison', {
        name = 'Forgotten Garrison', icon = 'ReplaceableTextures\\CommandButtons\\BTNBarracks.blp', passive = true,
        cooldown = S.wavePeriod,
        description = 'Defends the side platform with Forgotten soldiers. While heroes are nearby, sends reinforcements every 25 seconds, up to six living defenders per gate.\nDestroy both War Gates to break Xallarath\'s barrier.',
        remaining = function(_, context) return math.max(0, context.post.nextWave - context.encounter.time) end,
    })
    local function gate_fallen(e, post)
        if current ~= e or e.cleared or post.destroyed then return end
        post.destroyed = true
        e.remaining = e.remaining - 1
        message(e, '|cffffcc00' .. post.site.name .. ' destroyed! ' .. e.remaining .. ' War Gates remain.|r')
        if e.remaining == 0 then
            UnitRemoveAbility(e.boss, AVUL)
            PauseUnit(e.boss, false)
            if e.barrier then DestroyEffect(e.barrier); e.barrier = nil end
            message(e, '|cffff8040The siege is broken. Xallarath enters the battle!|r')
        end
    end
    local function nearest(unit, heroes)
        local target, best
        for _, member in ipairs(heroes) do
            local d = (GetUnitX(member.hero) - GetUnitX(unit))^2 + (GetUnitY(member.hero) - GetUnitY(unit))^2
            if not best or d < best then target, best = member.hero, d end
        end
        return target
    end
    local function wave(e, post, amount, heroes)
        local count = math.min(amount, S.garrisonCap - live(post.guards))
        for i = 1, count do
            post.sequence = post.sequence + 1
            local p = post.site.spawns[(post.sequence - 1) % #post.site.spawns + 1]
            local unit = CreateUnit(PLAYER_CREEP, types[(post.sequence - 1) % #types + 1], p.x, p.y, 270.)
            SetUnitPosition(unit, p.x, p.y)
            post.guards[#post.guards + 1] = unit
            UnitApplyTimedLife(unit, FourCC('BTLF'), 120.)
            local target = nearest(unit, heroes)
            if target then IssueTargetOrder(unit, 'attack', target) end
        end
    end
    local function tick(e)
        if current ~= e or e.cleared then return end
        if not UnitAlive(e.boss) then clear(e); return end
        e.time = e.time + 1
        local heroes = nearby(e.boss)
        if #heroes == 0 then
            e.idle = e.idle + 1
            if e.idle == 30 then
                for _, post in ipairs(e.posts) do remove_units(post.guards); post.started = false end
                remove_units(e.ambushers); remove_units(e.summons)
            end
        else
            e.idle = 0
            for _, member in ipairs(heroes) do
                if not e.informed[member.pid] then
                    e.informed[member.pid] = true
                    if e.remaining > 0 then DisplayTimedTextToPlayer(Player(member.pid - 1), 0., 0., 8.,
                        '|cffffcc00Destroy the Forgotten War Gates on the northern and western platforms to reach Xallarath.|r') end
                end
            end
            for _, post in ipairs(e.posts) do
                live(post.guards)
                if not post.destroyed then
                    if not UnitAlive(post.unit) then gate_fallen(e, post)
                    elseif not post.started then
                        wave(e, post, 3, heroes); post.started = true; post.nextWave = e.time + S.wavePeriod
                    elseif e.time >= post.nextWave then
                        wave(e, post, 2, heroes); post.nextWave = e.time + S.wavePeriod
                    end
                end
                if e.time % 3 == 0 then for _, unit in ipairs(post.guards) do
                    local target = nearest(unit, heroes)
                    if target and not IsUnitPaused(unit) then IssueTargetOrder(unit, 'attack', target) end
                end end
            end
        end
        live(e.ambushers); live(e.summons)
        TimerQueue:callDelayed(1., tick, e)
    end
    function S.bindBoss(boss)
        if not CHAOS_MODE or GetUnitTypeId(boss) ~= FourCC('O03G') then return end
        if S.isCurrent(boss) then return end
        if current then clear(current) end
        local e = {boss = boss, posts = {}, ambushers = {}, summons = {}, time = 0, idle = 0, remaining = 2, informed = {}}
        current = e
        UnitAddAbility(boss, AVUL); PauseUnit(boss, true)
        e.barrier = AddSpecialEffectTarget('Abilities\\Spells\\Human\\DivineShield\\DivineShieldTarget.mdl', boss, 'origin')
        RuntimeSpells.bind(boss, {'xallarath.war_gate_barrier'}, e)
        for _, site in ipairs(layout.outposts) do
            local post = {site = site, guards = {}, sequence = 0, nextWave = 0}
            e.posts[#e.posts + 1] = post
            post.unit = CreateUnit(PLAYER_BOSS, FourCC('o02E'), site.x, site.y, 270.)
            BlzSetUnitName(post.unit, site.name)
            SetUnitAnimation(post.unit, 'Stand Work')
            RuntimeSpells.bind(post.unit, {'xallarath.garrison'}, {post = post, encounter = e})
            EVENT_ON_UNIT_DEATH:register_unit_action(post.unit, function() gate_fallen(e, post) end)
        end
        EVENT_ON_UNIT_DEATH:register_unit_action(boss, function() if current == e then clear(e) end end)
        TimerQueue:callDelayed(1., tick, e)
    end
end, Debug and Debug.getLine())
