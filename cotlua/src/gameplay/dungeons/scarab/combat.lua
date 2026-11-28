-- Shared movement/target retention for Scarab chamber enemies and boss brood.
OnInit.final('ScarabCombat', function(Require)
    Require('UnitTable')
    Require('Variables')
    Require('RuntimeSpells')
    Require('Damage')
    Require('Effects')
    Require('TimerQueue')
    ScarabCombat = {}
    local BOTTLE_DROP_TIME, BOTTLE_DROP_STEPS, BOTTLE_DROP_HEIGHT = .4, 10, 240.
    local BOTTLE_MISSILE = 'Abilities\\Spells\\Other\\AcidBomb\\BottleMissile.mdl'
    local BOTTLE_IMPACT = 'Abilities\\Spells\\Other\\AcidBomb\\BottleImpact.mdl'
    local spells = {
        guard = {key = 'scarab.guard_slam', name = 'Ground Slam', range = 280, radius = 280,
            warning = 1.2, cooldown = 9, damage = 1500000, hits = 1,
            icon = 'ReplaceableTextures\\CommandButtons\\BTNThunderclap.blp',
            description = 'Marks the ground beneath the Hive Guard for 1.2 seconds before slamming it for 1,500,000 spell damage.'},
        spitter = {key = 'scarab.acid_pool', name = 'Acid Pool', range = 650, radius = 200,
            warning = 1.4, cooldown = 10, damage = 500000, hits = 3,
            icon = 'ReplaceableTextures\\CommandButtons\\BTNAcidBomb.blp',
            pool = 'Abilities\\Spells\\Undead\\PlagueCloud\\PlagueCloudCaster.mdl',
            description = 'Marks the lantern bearer’s position when in range. After 1.4 seconds, the pool deals 500,000 spell damage once per second for three hits.'},
    }
    for _, spec in pairs(spells) do
        RuntimeSpells.define(spec.key, {
            name = spec.name, icon = spec.icon, position = 0, description = spec.description,
            cooldown = spec.cooldown, range = spec.range, area = spec.radius,
            remaining = function(_, entry) return (entry.cast_ready or 0) - entry.slot.combat_time end,
        })
    end

    function ScarabCombat.bind(entry)
        local spec = spells[entry.state.role]
        if spec then RuntimeSpells.bind(entry.unit, {spec.key}, entry) end
    end

    local function hide_bottle(cast)
        if cast.bottle then
            HideEffect(cast.bottle)
            cast.bottle = nil
        end
    end

    local function clear_cast(slot)
        local cast = slot.cast
        if not cast then return end
        slot.cast = nil
        HideEffect(cast.effect)
        hide_bottle(cast)
        if cast.impact then HideEffect(cast.impact) end
    end

    function ScarabCombat.forget(entry)
        if entry.slot.cast and entry.slot.cast.entry == entry then clear_cast(entry.slot) end
        RuntimeSpells.unbind(entry.unit)
    end

    local function drop_bottle(slot, cast)
        if slot.cast ~= cast or cast.active then return end
        cast.bottle = AddSpecialEffect(BOTTLE_MISSILE, cast.x, cast.y)
        BlzSetSpecialEffectScale(cast.bottle, 1.4)
        local function fall(step)
            if not cast.bottle then return end
            local progress = step / BOTTLE_DROP_STEPS
            BlzSetSpecialEffectZ(cast.bottle, cast.z + BOTTLE_DROP_HEIGHT * (1. - progress^2))
            if step < BOTTLE_DROP_STEPS then
                TimerQueue:callDelayed(BOTTLE_DROP_TIME / BOTTLE_DROP_STEPS, fall, step + 1)
            end
        end
        fall(0)
    end

    local function open_pool(cast)
        HideEffect(cast.effect)
        hide_bottle(cast)
        cast.impact = AddSpecialEffect(BOTTLE_IMPACT, cast.x, cast.y)
        cast.effect = AddSpecialEffect(cast.spec.pool, cast.x, cast.y)
        BlzSetSpecialEffectScale(cast.effect, .9)
    end

    local function distance_squared(unit, x, y)
        return (GetUnitX(unit) - x)^2 + (GetUnitY(unit) - y)^2
    end

    local function target_for(entry, spec, heroes, bearer, waiting)
        local unit = entry.unit
        local x, y, owner = GetUnitX(unit), GetUnitY(unit), GetOwningPlayer(unit)
        local target, closest = nil, spec.range^2
        for _, hero in ipairs(heroes) do
            local distance = distance_squared(hero, x, y)
            if distance <= spec.range^2 and not (waiting and waiting[hero])
                and GetUnitAbilityLevel(hero, ABIL_AVUL) == 0 and IsUnitVisible(hero, owner) then
                if hero == bearer and spec.pool then return hero end
                if distance <= closest then target, closest = hero, distance end
            end
        end
        return target
    end

    function ScarabCombat.tick(slot, heroes, bearer, period, waiting)
        local now = slot.combat_time + period
        slot.combat_time = now
        local cast = slot.cast
        if cast then
            if #heroes == 0 or not UnitAlive(cast.entry.unit) then clear_cast(slot); return end
            if now + .00001 < cast.at then return end
            local spec = cast.spec
            cast.hits = cast.hits - 1
            if cast.hits == 0 then
                clear_cast(slot)
            else
                if not cast.active then open_pool(cast)
                elseif cast.impact then HideEffect(cast.impact); cast.impact = nil end
                cast.active, cast.at = true, cast.at + 1.
            end
            for _, hero in ipairs(heroes) do
                if UnitAlive(hero) and distance_squared(hero, cast.x, cast.y) <= spec.radius^2 then
                    DamageTarget(cast.entry.unit, hero, spec.damage, ATTACK_TYPE_NORMAL, MAGIC, spec.name)
                end
            end
            return
        end

        if #heroes == 0 or now + .00001 < (slot.next_cast or 1.2) then return end
        local chosen, target
        for _, entry in ipairs(slot.enemies) do
            local spec = spells[entry.state.role]
            if spec and UnitAlive(entry.unit) and now + .00001 >= (entry.cast_ready or 0) then
                local candidate = target_for(entry, spec, heroes, bearer, waiting)
                if candidate and (not chosen or entry.state.role ~= slot.last_cast_role) then
                    chosen, target = entry, candidate
                    if entry.state.role ~= slot.last_cast_role then break end
                end
            end
        end
        if not chosen then return end

        local spec = spells[chosen.state.role]
        local center = spec.pool and target or chosen.unit
        local x, y = GetUnitX(center), GetUnitY(center)
        local z = GetTerrainZ(x, y) + 12.
        local ring = AddSpecialEffect('Indicators\\circle.mdl', x, y)
        BlzSetSpecialEffectScale(ring, spec.radius / 500.)
        BlzSetSpecialEffectZ(ring, z)
        if not spec.pool then BlzSetSpecialEffectColor(ring, 255, 145, 55) end
        IssueImmediateOrder(chosen.unit, 'stop')
        local next_cast = {entry = chosen, spec = spec, x = x, y = y, z = z, effect = ring,
            at = now + spec.warning, hits = spec.hits}
        slot.cast = next_cast
        if spec.pool then TimerQueue:callDelayed(spec.warning - BOTTLE_DROP_TIME, drop_bottle, slot, next_cast) end
        chosen.cast_ready = now + spec.cooldown
        slot.last_cast_role, slot.next_cast = chosen.state.role, now + 5.
    end

    function ScarabCombat.prepare(unit, phase)
        SetUnitCreepGuard(unit, false)
        RemoveGuardPosition(unit)
        -- Native Ghost (Visible), not invisibility or ethereal armor. Applied to
        -- the whole melee swarm so members can overlap each other. Keep terrain
        -- pathing enabled: SetUnitPathing(false) would bypass chamber walls too.
        if phase then UnitAddAbility(unit, FourCC('Aeth')) end
    end
    function ScarabCombat.pursue(unit, heroes, acquisition_range, waiting)
        local data = Unit[unit]
        local current = data.target and data.target.unit
        local limit = acquisition_range and acquisition_range^2 or math.huge
        local target, distance
        for _, hero in ipairs(heroes) do
            if UnitAlive(hero) and GetUnitAbilityLevel(hero, ABIL_AVUL) == 0
                and IsUnitVisible(hero, GetOwningPlayer(unit)) then
                if hero == current then target = hero; break end
                local d = (GetUnitX(hero) - GetUnitX(unit))^2 + (GetUnitY(hero) - GetUnitY(unit))^2
                if d <= limit and not (waiting and waiting[hero]) and (not distance or d < distance) then
                    target, distance = hero, d
                end
            end
        end
        if not target then
            if current then data.target = nil; IssueImmediateOrder(unit, 'stop') end
            return
        end
        local order = GetUnitCurrentOrder(unit)
        if target ~= current or (order ~= ORDER_ID_ATTACK and order ~= ORDER_ID_SMART) then
            data.target = Unit[target]
            IssueTargetOrder(unit, 'attack', target)
        end
    end
end, Debug and Debug.getLine())
