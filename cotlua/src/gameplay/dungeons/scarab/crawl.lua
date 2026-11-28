-- Seeded expedition rooms; logical encounter state survives buffer recycling.
OnInit.final("ScarabCrawl", function(Require)
    Require('ScarabLayout')
    Require('ScarabKitGeometry')
    Require('ScarabKitRenderAssets')
    Require('PlayerLifecycle')
    Require('PlayerCamera')
    Require('TimerQueue')
    Require('Events')
    Require('UnitTable')
    Require('Damage')
    Require('ScarabCombat')
    Require('BuffSystem')
    ScarabCrawl = {}
    -- Reveal the edge of a chamber before reaching the poison boundary.
    ScarabCrawl.vision = {dark = 256, lamp = 448}
    local LANTERN_RANGE, PASS_RANGE = 384, 256
    local PASSAGE_RANGE, GATHER_RANGE, ARRIVAL_RANGE = 100, 300, 224
    local BEARER_DAMAGE_TAKEN, BEARER_SPEED = 25, 300
    local BEARER_MULTIPLIER = 1 + BEARER_DAMAGE_TAKEN / 100
    local lantern_buff = Buff.new()
    lantern_buff.NAME = 'Expedition Lantern'
    lantern_buff.ICON = 'ReplaceableTextures\\CommandButtons\\BTNSunlight.blp'
    lantern_buff.DESC = 'This unit has -^#dr% damage resist and always has $ms movespeed.'
    lantern_buff.dr = BEARER_MULTIPLIER
    lantern_buff.ms = BEARER_SPEED
    lantern_buff.DISPEL_TYPE = BUFF_NEGATIVE
    lantern_buff.CANNOT_PURGE = true
    function lantern_buff:onApply()
        self.stats = Unit[self.target]
        self.stats.dr = self.stats.dr * self.dr
        self.stats.movespeed_lock = self.ms
    end
    function lantern_buff:onRemove()
        self.stats.dr = self.stats.dr / self.dr
        self.stats.movespeed_lock = nil
    end
    local POLL_PERIOD = .2
    local ARRIVAL_POLLS = 15 -- Three seconds to regroup at the entrance.
    local POISON_INTERVAL = 5 -- Five crawl polls per second.
    local POISON_STEP = 2 -- Percent of max health per stack.
    local MAX_POISON_STACKS = 5
    local poison_options = {attack = false, pre_scaled_final = true, suppress_source_events = true}
    local leave_listeners, kill_listeners = {}, {}
    function ScarabCrawl.subscribeLeave(callback)
        leave_listeners[#leave_listeners + 1] = callback
    end
    function ScarabCrawl.subscribeKill(callback) kill_listeners[#kill_listeners + 1] = callback end
    ScarabCrawl.art = {lamp = "LightYellow30.mdx"}
    -- Existing insect units are visual/attack templates, not new editor objects.
    ScarabCrawl.enemies = {
        swarm = {id = FourCC('n0SC'), skin = FourCC('u002'), name = 'Scarab Broodling', health = 40000000, damage = 300000,
            armor = 550, attack_time = 1., speed = 340, range = 90., scale = .65},
        guard = {id = FourCC('n0SC'), skin = FourCC('u002'), name = 'Hive Guard', health = 150000000, damage = 850000,
            armor = 650, attack_time = 1.6, speed = 300, range = 128., scale = 1.05},
        spitter = {id = FourCC('n0SR'), skin = FourCC('u002'), name = 'Tunnel Spitter', health = 60000000, damage = 450000,
            armor = 550, attack_time = 1.4, speed = 300, range = 550., scale = .85,
            projectile = 'Abilities\\Weapons\\ChimaeraAcidMissile\\ChimaeraAcidMissile.mdl'}
    }
    -- Optional natives must bypass strict-global warnings. Reading a missing
    -- global once per model used to print and flush the log during cleanup.
    local remove_native = rawget(_G, 'BlzRemoveEffect')
    local run, participants, prepared, restoring = nil, {}, false, false
    local area_owner
    function ScarabCrawl.reserveArea(owner)
        local ok, reason = ScarabCrawl.canStart()
        if not ok then return false, reason end
        area_owner = owner
        return true
    end
    function ScarabCrawl.releaseArea(owner)
        if area_owner ~= owner then return false end
        area_owner = nil
        return true
    end
    function ScarabCrawl.canStart()
        if area_owner then return false, 'The cave-kit preview is using the Scarab staging area.' end
        if not prepared then return false, 'The Scarab staging area is not ready.' end
        if restoring then return false, 'The previous Scarab crawl is still closing.' end
        if run then return false, 'A Scarab crawl is already in progress.' end
        return true
    end
    function ScarabCrawl.participantCount()
        local count = 0
        for _ in pairs(participants) do count = count + 1 end
        return count
    end
    local poll
    local HALF_WIDTH, HALF_HEIGHT = ScarabLayout.buffer_half_width, ScarabLayout.buffer_half_height
    local ACQUISITION_RANGE = 650
    local encounters_enabled = true
    local walk, fly = PATHING_TYPE_WALKABILITY, PATHING_TYPE_FLYABILITY
    local function message(pid, text) DisplayTimedTextToPlayer(Player(pid - 1), 0, 0, 8, text) end
    function ScarabCrawl.setPrepared(value)
        if run or restoring or area_owner then return false, "Stop the crawl or preview and wait for cleanup before changing area readiness." end
        prepared = value == true
        return true, prepared and "Scarab staging area marked ready for this lobby." or "Scarab staging area disabled."
    end
    function ScarabCrawl.setEncounters(value)
        if run then return false, "Stop the crawl before changing encounters." end
        encounters_enabled = value == true
        return true, encounters_enabled and "Scarab encounters ON (prototype combat; no rewards)." or "Scarab encounters OFF."
    end
    local function scale_enemy(entry)
        local data, spec = Unit[entry.unit], ScarabCrawl.enemies[entry.state.role]
        -- Naga uses 1 - .1 * party size incoming damage and +200k damage per
        -- player on its second floor. Preserve solo base damage here.
        data.dr = math.max(.4, 1. - .1 * run.party_size)
        data.bonus_damage = spec.damage + 200000 * (run.party_size - 1) - BlzGetUnitBaseDamage(entry.unit, 0)
    end
    local function update_party_size()
        local count = 0
        for _ in pairs(participants) do count = count + 1 end
        -- A run-wide high-water mark: moving apart/leaving cannot weaken packs.
        if count <= run.party_size then return end
        run.party_size = count
        for _, slot in ipairs(run.slots) do
            for _, entry in ipairs(slot.enemies or {}) do if UnitAlive(entry.unit) then scale_enemy(entry) end end
        end
    end
    local function clear_enemies(slot)
        for _, entry in ipairs(slot.enemies or {}) do
            local unit, state = entry.unit, entry.state
            if not state.dead and UnitAlive(unit) then
                state.health = GetWidgetLife(unit) / BlzGetUnitMaxHP(unit)
            else state.dead = true end
            -- Remove, rather than kill: recycling must not trigger rewards/deaths.
            ScarabCombat.forget(entry)
            EVENT_ON_UNIT_DEATH:unregister_unit_action(unit, entry.on_death)
            RemoveUnit(unit)
        end
        slot.enemies = {}
    end
    local function spawn_enemies(slot, room)
        slot.enemies = {}
        if not encounters_enabled then return end
        room.encounter = room.encounter or ScarabKitGeometry.encounter(room, slot.layout)
        for _, state in ipairs(room.encounter) do
            if not state.dead then
                local spec = ScarabCrawl.enemies[state.role]
                local x, y = slot.x + state.x, slot.y + state.y
                -- u002 is the existing Naga swarm's Carrion Beetle (ucs1 base).
                -- Create with a presentation skin; preserve the attack template.
                local unit = BlzCreateUnitWithSkin(PLAYER_CREEP, spec.id, x, y, state.facing, spec.skin)
                local data = Unit[unit]
                ScarabCombat.prepare(unit, state.role ~= 'spitter')
                data.bonus_hp = data.bonus_hp + spec.health - BlzGetUnitMaxHP(unit)
                data.regen_flat = 0
                BlzSetUnitIntegerField(unit, UNIT_IF_DEFENSE_TYPE, ARMOR_CHAOS)
                BlzSetUnitWeaponIntegerField(unit, UNIT_WEAPON_IF_ATTACK_ATTACK_TYPE, 0, ATTACK_CHAOS)
                BlzSetUnitArmor(unit, spec.armor)
                data.base_bat = spec.attack_time
                data.ms_flat = spec.speed
                BlzSetUnitWeaponRealField(unit, UNIT_WEAPON_RF_ATTACK_RANGE, 0, spec.range)
                if spec.projectile then
                    BlzSetUnitWeaponStringField(unit, UNIT_WEAPON_SF_ATTACK_PROJECTILE_ART, 0, spec.projectile)
                end
                -- The crawl's target selection lets arrivals prepare at the door.
                SetUnitAcquireRange(unit, 0.)
                -- Ghost (Visible) handles melee overlap without bypassing walls.
                BlzSetUnitName(unit, spec.name)
                SetUnitScale(unit, spec.scale, spec.scale, spec.scale)
                SetWidgetLife(unit, spec.health * (state.health or 1))
                -- Enemies cannot wander across recycled buffers; polling leashes them.
                local entry = {unit = unit, state = state, x = x, y = y, slot = slot}
                ScarabCombat.bind(entry)
                scale_enemy(entry)
                entry.on_death = function(_, killer)
                    if state.dead then return end
                    state.dead, state.health = true, 0
                    ScarabCombat.forget(entry)
                    SetUnitPathing(unit, false)
                    for _, callback in ipairs(kill_listeners) do callback(unit, killer) end
                end
                EVENT_ON_UNIT_DEATH:register_unit_action(unit, entry.on_death)
                slot.enemies[#slot.enemies + 1] = entry
            end
        end
    end
    local function remove_effect(effect)
        -- DestroyEffect plays death animations, which can survive buffer reuse.
        if type(remove_native) == 'function' then remove_native(effect)
        else
            BlzSetSpecialEffectAlpha(effect, 0)
            BlzSetSpecialEffectZ(effect, -10000) -- Hide any attached light/particles too.
            DestroyEffect(effect)
        end
    end
    local function clear_effects(effects)
        for _, effect in ipairs(effects) do remove_effect(effect) end
        return {}
    end
    local function set_lantern_light(member, lit)
        if not member.arrived then return end
        BlzSetUnitRealField(member.hero, UNIT_RF_SIGHT_RADIUS,
            lit and ScarabCrawl.vision.lamp or ScarabCrawl.vision.dark)
        if lit and not member.lamp then
            member.lamp = AddSpecialEffectTarget(ScarabCrawl.art.lamp, member.hero, 'origin')
        elseif not lit and member.lamp then
            remove_effect(member.lamp)
            member.lamp = nil
        end
    end
    local function living_member(pid)
        local member = participants[pid]
        if member and Hero[pid] == member.hero and UnitAlive(member.hero) then return member end
    end
    local function within_point(hero, x, y, radius)
        return (GetUnitX(hero) - x)^2 + (GetUnitY(hero) - y)^2 <= radius^2
    end
    local function set_bearer(pid)
        if run.bearer == pid then return end
        local previous = participants[run.bearer]
        if previous then
            previous.bearer_buff:remove()
            previous.bearer_buff = nil
            if previous.marker then remove_effect(previous.marker) end
            previous.marker = nil
            set_lantern_light(previous, false)
        end
        run.bearer, run.lantern_lit = pid, pid ~= nil
        if not pid then return end
        local member = participants[pid]
        member.bearer_buff = lantern_buff:add(member.hero, member.hero)
        member.marker = AddSpecialEffectTarget('Abilities\\Spells\\Human\\InnerFire\\InnerFireTarget.mdl',
            member.hero, 'overhead')
        set_lantern_light(member, true)
        message(pid, '|cffffcc00You carry the expedition lantern!|r Keep the party in its light. '
            .. 'You take ' .. BEARER_DAMAGE_TAKEN .. '% more damage and move at ' .. BEARER_SPEED .. ' speed.')
        local name = GetPlayerName(Player(pid - 1))
        for id in pairs(participants) do
            if id ~= pid then message(id, '|cffffcc00' .. name .. '|r carries the expedition lantern.') end
        end
    end
    local function ensure_bearer()
        if living_member(run.bearer) then return end
        for pid = 1, PLAYER_CAP do
            if living_member(pid) then
                set_bearer(pid)
                return
            end
        end
        set_bearer(nil)
    end
    function ScarabCrawl.lanternBearer()
        return run and run.bearer
    end
    function ScarabCrawl.passLantern(pid, target_pid)
        local member, target = living_member(pid), living_member(target_pid)
        if not run or run.bearer ~= pid or not member or not member.arrived then return false end
        if not target or target_pid == pid or not target.arrived or target.slot ~= member.slot
            or not IsUnitInRange(member.hero, target.hero, PASS_RANGE) then
            return false, 'Select a nearby living expedition member in this chamber to pass the lantern.'
        end
        set_bearer(target_pid)
        return true
    end
    -- Development control for comparing the same chamber with and without light.
    function ScarabCrawl.setLamp(pid, enabled)
        if not run or pid ~= run.bearer or not living_member(pid) then
            return false, "Only the current expedition lantern bearer can test the lamp."
        end
        if enabled == nil then enabled = not run.lantern_lit end
        run.lantern_lit = enabled
        set_lantern_light(participants[pid], enabled)
        return true, enabled and "Scarab lamp ON." or "Scarab lamp OFF."
    end
    function ScarabCrawl.lanternStatus(pid)
        local member = living_member(pid)
        if not member or not member.arrived then return '' end
        if member.poison_stacks > 0 then
            return '|cffff7050Darkness poison: ' .. (member.poison_stacks * POISON_STEP) .. '% max health/sec|r'
        end
        if member.dark_polls > 0 then return '|cffffb86aOutside the lantern light|r' end
        if run.bearer == pid then
            return '|cffffcc00You carry the lantern|r  (+' .. BEARER_DAMAGE_TAKEN .. '% damage taken)'
        end
        return run.bearer and ('Lantern bearer: |cffffcc00' .. GetPlayerName(Player(run.bearer - 1)) .. '|r') or ''
    end
    local function update_darkness(pid, member)
        local bearer = run.lantern_lit and living_member(run.bearer)
        local safe = false
        if bearer and bearer.arrived and bearer.slot == member.slot then
            local dx = GetUnitX(member.hero) - GetUnitX(bearer.hero)
            local dy = GetUnitY(member.hero) - GetUnitY(bearer.hero)
            safe = dx * dx + dy * dy <= LANTERN_RANGE ^ 2
        end
        if safe then
            member.dark_polls, member.poison_stacks = 0, 0
            return
        end
        if member.dark_polls == 0 and member.poison_stacks == 0 then
            message(pid, '|cffffb86aThe darkness is poisonous. Return to the expedition lantern.|r')
        end
        member.dark_polls = member.dark_polls + 1
        if member.dark_polls < POISON_INTERVAL then return end
        member.dark_polls = 0
        member.poison_stacks = math.min(MAX_POISON_STACKS, member.poison_stacks + 1)
        local amount = BlzGetUnitMaxHP(member.hero) * .01 * POISON_STEP * member.poison_stacks
        DamageTarget(DUMMY_UNIT, member.hero, amount, ATTACK_TYPE_NORMAL, PURE, 'Scarab Darkness', poison_options)
    end
    local function release(slot)
        clear_enemies(slot)
        slot.effects = clear_effects(slot.effects)
        if slot.room then run.room_slots[slot.room] = nil end
        slot.room, slot.layout, slot.ready = nil, nil, false
    end
    local function move(pid, slot, direction)
        local member = participants[pid]
        if not member or member.slot ~= slot or not slot.ready or not UnitAlive(Hero[pid]) then return end
        local portal = direction and slot.layout.portals[direction]
        local x = slot.x + (portal and portal.spawn_x or slot.layout.x)
        local y = slot.y + (portal and portal.spawn_y or slot.layout.y)
        member.arrival_x, member.arrival_y = portal and x, portal and y
        member.arrival_polls = portal and ARRIVAL_POLLS
        member.passage_wait = nil
        -- MoveHero can apply a regional camera; capture the old view first.
        if not member.camera_captured then
            PreviewPlayerCamera(pid, slot.rect, x, y, true)
            member.camera_captured = true
        end
        MoveHero(pid, x, y)
        if Backpack[pid] then SetUnitXBounded(Backpack[pid], x); SetUnitYBounded(Backpack[pid], y) end
        PreviewPlayerCamera(pid, slot.rect, x, y, true)
        member.arrived, member.entering = true, nil
        SetPlayerLightingOverride(pid, 'blacklight.mdx')
        if member.backpack then BlzSetUnitRealField(member.backpack, UNIT_RF_SIGHT_RADIUS, 0) end
        set_lantern_light(member, run.lantern_lit and run.bearer == pid)
        run.visited[slot.room] = true
        if slot.room == run.approach and not run.approach_found then
            run.approach_found = true
            run.approach_time = run.stopwatch:getElapsed()
            for id in pairs(participants) do
                message(id, "The Scarab's approach has been discovered! Clear it and gather the party there to enter the nest.")
            end
        end
    end
    local function set_chamber_pathing(slot, plan)
        local key, bounds = 0, plan.bounds
        for y = -HALF_HEIGHT + 16, HALF_HEIGHT - 16, 32 do
            for x = -HALF_WIDTH + 16, HALF_WIDTH - 16, 32 do
                key = key + 1
                local px, py = slot.x + x, slot.y + y
                local open = x >= bounds[1] and x <= bounds[3] and y >= bounds[2] and y <= bounds[4]
                    and ScarabKitGeometry.walkable(plan, x, y, 16)
                local current = slot.current[key]
                if not current then
                    local walkable, flyable = not IsTerrainPathable(px, py, walk), not IsTerrainPathable(px, py, fly)
                    slot.original[key] = {px, py, walkable, flyable}
                    current = {walkable, flyable}
                    slot.current[key] = current
                end
                if current[1] ~= open then SetTerrainPathable(px, py, walk, open); current[1] = open end
                if current[2] ~= open then SetTerrainPathable(px, py, fly, open); current[2] = open end
            end
        end
    end

    local blocker = ScarabKitRenderAssets.blocker
    local COVER_HEIGHT, BACKDROP_WALL_HEIGHT = 24, 256
    local function draw_cover(effects, left, bottom, right, top, height)
        local b = blocker.bounds
        local sx, sy, sz = (right - left) / (b[4] - b[1]), (top - bottom) / (b[5] - b[2]), height / (b[6] - b[3])
        local x = (left + right - (b[1] + b[4]) * sx) * .5
        local y = (bottom + top - (b[2] + b[5]) * sy) * .5
        local effect = AddSpecialEffect(blocker.model, x, y)
        BlzSetSpecialEffectColor(effect, 0, 0, 0)
        BlzSetSpecialEffectMatrixScale(effect, sx, sy, sz)
        BlzSetSpecialEffectZ(effect, GetTerrainZ(x, y) - b[3] * sz)
        effects[#effects + 1] = effect
    end
    local function fill_cover(effects, left, bottom, right, top, height, span)
        for y = bottom, top - 1, span do
            for x = left, right - 1, span do
                draw_cover(effects, x, y, math.min(x + span, right), math.min(y + span, top), height)
            end
        end
    end
    local function draw_backdrop(center)
        local effects = run.backdrop
        local left, bottom = center.x - HALF_WIDTH, center.y - HALF_HEIGHT
        local right, top = center.x + HALF_WIDTH, center.y + HALF_HEIGHT
        local west, south = left - center.west, bottom - center.south
        local east, north = right + center.east, top + center.north
        -- Low cover carries the chamber mask across the gutters. The raised
        -- walls sit well beyond the playable rock faces at the outside edge.
        fill_cover(effects, west, bottom, left, top, COVER_HEIGHT, 256)
        fill_cover(effects, right, bottom, east, top, COVER_HEIGHT, 256)
        fill_cover(effects, west, south, east, bottom, COVER_HEIGHT, 256)
        fill_cover(effects, west, top, east, north, COVER_HEIGHT, 256)
        if center.west >= 512 then fill_cover(effects, west, south, west + 128, north, BACKDROP_WALL_HEIGHT, 256) end
        if center.east >= 512 then fill_cover(effects, east - 128, south, east, north, BACKDROP_WALL_HEIGHT, 256) end
        if center.south >= 512 then fill_cover(effects, west, south, east, south + 128, BACKDROP_WALL_HEIGHT, 256) end
        if center.north >= 512 then fill_cover(effects, west, north - 128, east, north, BACKDROP_WALL_HEIGHT, 256) end
    end
    local function cover_empty_slot(slot)
        fill_cover(slot.idle_effects, slot.x - HALF_WIDTH, slot.y - HALF_HEIGHT,
            slot.x + HALF_WIDTH, slot.y + HALF_HEIGHT, COVER_HEIGHT, 512)
    end
    local function draw_chamber(slot, plan)
        for _, part in ipairs(plan.render) do
            local x, y = slot.x + part.x, slot.y + part.y
            local effect = AddSpecialEffect('war3mapImported\\ScarabKit\\' .. part.file, x, y)
            BlzSetSpecialEffectScale(effect, part.scale)
            BlzSetSpecialEffectYaw(effect, part.angle)
            BlzSetSpecialEffectZ(effect, GetTerrainZ(x, y) + 3.)
            slot.effects[#slot.effects + 1] = effect
        end
        -- The cover meets the wall at its base and leaves the rock face visible.
        ScarabKitGeometry.coverVoid(plan, -HALF_WIDTH, -HALF_HEIGHT, HALF_WIDTH, HALF_HEIGHT, function(left, bottom, right, top)
            draw_cover(slot.effects, slot.x + left, slot.y + bottom, slot.x + right, slot.y + top, COVER_HEIGHT)
        end)
    end

    local function build(slot, room)
        local plan = ScarabKitGeometry.chamber(room)
        slot.idle_effects = clear_effects(slot.idle_effects)
        slot.room, slot.layout, slot.ready = room.id, plan, false
        slot.combat_time, slot.next_cast, slot.last_cast_role = 0., nil, nil
        slot.ai_ticks = 0
        run.room_slots[room.id] = slot
        local b = plan.bounds
        local inset_x, inset_y = math.min(320, (b[3] - b[1]) * .25), math.min(240, (b[4] - b[2]) * .25)
        SetRect(slot.camera_rect, slot.x + b[1] + inset_x, slot.y + b[2] + inset_y,
            slot.x + b[3] - inset_x, slot.y + b[4] - inset_y)
        set_chamber_pathing(slot, plan)
        draw_chamber(slot, plan)
        slot.ready = true
        spawn_enemies(slot, room)
        for pid in pairs(slot.members) do move(pid, slot, participants[pid].entering) end
    end
    local function attach(pid, room_id, direction)
        local member, target = participants[pid], run.room_slots[room_id]
        local previous = member.slot
        if previous then
            previous.members[pid] = nil
            if not next(previous.members) then release(previous) end
        end
        if not target then
            for _, slot in ipairs(run.slots) do if not slot.room then target = slot; break end end
        end
        assert(target, "Scarab buffer pool exhausted")
        if previous and not previous.room and previous ~= target then cover_empty_slot(previous) end
        member.slot, member.arrived, member.entering = target, false, direction
        target.members[pid] = true
        if target.room then move(pid, target, direction) else build(target, run.rooms[room_id]) end
    end
    function ScarabCrawl.enter(pid, seed, expedition)
        if area_owner then return false, 'Close the cave-kit preview before entering the crawl.' end
        if restoring then return false, "Scarab pathing is still being restored; try again shortly." end
        if seed ~= nil and (type(seed) ~= "number" or seed ~= seed or seed % 1 ~= 0 or math.abs(seed) >= 2147483647) then
            return false, "Invalid Scarab seed."
        end
        if pid < 1 or pid > PLAYER_CAP or pid % 1 ~= 0 then return false, "Invalid participant." end
        if not prepared then return false, "Clear/flatten the corner first, then use -scarab ready." end
        if not Hero[pid] or not UnitAlive(Hero[pid]) then return false, "A living hero is required." end
        if participants[pid] then return false, "Already exploring the Scarab crawl." end
        local starting = not run
        if starting then
            run = ScarabLayout.generate(seed or GetRandomInt(1, 2147483646))
            run.room_slots, run.slots, run.visited, run.party_size = {}, {}, {}, 1
            run.backdrop = {}
            run.stopwatch = Stopwatch.create(true)
            for _, center in ipairs(ScarabLayout.buffers()) do
                local slot = {x = center.x, y = center.y, members = {}, original = {}, current = {}, effects = {}, idle_effects = {}}
                slot.rect = Rect(slot.x - HALF_WIDTH, slot.y - HALF_HEIGHT, slot.x + HALF_WIDTH, slot.y + HALF_HEIGHT)
                slot.camera_rect = Rect(slot.x - 640, slot.y - 640, slot.x + 640, slot.y + 640)
                REGION_DATA[slot.rect] = {vision = slot.camera_rect, hide_minimap = true}
                run.slots[#run.slots + 1] = slot
                draw_backdrop(center)
            end
            local active_run = run
            TimerQueue:callPeriodically(POLL_PERIOD, function() return run ~= active_run end, poll)
        end
        local hero, backpack = Hero[pid], Backpack[pid]
        participants[pid] = {x = GetUnitX(hero), y = GetUnitY(hero), hero = hero, backpack = backpack,
            expedition = expedition,
            dark_polls = 0, poison_stacks = 0,
            sight = BlzGetUnitRealField(hero, UNIT_RF_SIGHT_RADIUS),
            backpack_sight = backpack and BlzGetUnitRealField(backpack, UNIT_RF_SIGHT_RADIUS)}
        ensure_bearer()
        update_party_size()
        attach(pid, run.start)
        if starting then
            for _, slot in ipairs(run.slots) do if not slot.room then cover_empty_slot(slot) end end
        end
        return true, "Explore the tunnels and find the Scarab's approach. Walk into passages to travel between chambers."
    end
    function ScarabCrawl.atApproach(pid)
        local member = participants[pid]
        if not run or not member or not member.arrived or member.slot.room ~= run.approach then return false end
        if not UnitAlive(member.hero) then return false end
        for _, enemy in ipairs(run.rooms[run.approach].encounter or {}) do if not enemy.dead then return false end end
        return true
    end
    function ScarabCrawl.objective()
        return run and run.approach_found and 'Clear the approach and gather the party there.' or 'Explore the tunnels and find the Scarab\'s approach.'
    end
    function ScarabCrawl.travel(pid, direction)
        local member = living_member(pid)
        if not member or not member.arrived then return false, "A living hero in a ready Scarab chamber is required." end
        local slot = member.slot
        local portal = slot.layout.portals[direction]
        if not portal then return false, "There is no exit in that direction." end
        if not member.expedition then
            attach(pid, portal.target, portal.opposite)
            return true
        end
        if run.bearer ~= pid then return false, 'Wait for the lantern bearer to lead you through.' end
        local x, y = slot.x + portal.x, slot.y + portal.y
        if not within_point(member.hero, x, y, PASSAGE_RANGE) then
            return false, 'Walk up to the passage to lead the party through.'
        end
        local party = {}
        for id = 1, PLAYER_CAP do
            local ally = living_member(id)
            if ally and ally.expedition then
                if ally.slot ~= slot or not ally.arrived or not within_point(ally.hero, x, y, GATHER_RANGE) then
                    return false, 'Gather the party at this passage before moving on.'
                end
                party[#party + 1] = id
            end
        end
        for _, id in ipairs(party) do attach(id, portal.target, portal.opposite) end
        return true
    end
    function ScarabCrawl.status()
        if not run then return "No active Scarab crawl." end
        local visited, cleared = 0, 0
        for _ in pairs(run.visited) do visited = visited + 1 end
        for _, room in ipairs(run.rooms) do
            if room.encounter and #room.encounter > 0 then
                local alive = false
                for _, enemy in ipairs(room.encounter) do if not enemy.dead then alive = true; break end end
                if not alive then cleared = cleared + 1 end
            end
        end
        local seconds = math.floor(run.stopwatch:getElapsed())
        local approach = run.approach_found and ("found at " .. math.floor(run.approach_time) .. "s") or "not found"
        return string.format("Scarab %d | %d:%02d | Visited %d/%d | Cleared %d | Party scaling %d | Approach %s",
            run.seed, seconds // 60, seconds % 60, visited, #run.rooms, cleared, run.party_size, approach)
    end
    -- Read-only diagnostics: distinguish overgenerous sight from other reveal
    -- sources/engine fog sampling. No local hiding or targeting-state changes.
    function ScarabCrawl.visibility(pid)
        local member = participants[pid]
        if not member or not member.arrived then return 'Not in a ready Scarab chamber.' end
        local hero, player = member.hero, Player(pid - 1)
        local lit = run.lantern_lit and run.bearer == pid
        local radius = lit and ScarabCrawl.vision.lamp or ScarabCrawl.vision.dark
        local lines = {string.format('Scarab visibility | Your lamp %s | Intended sight %d | Native sight %.0f | Backpack sight %.0f | Fog %s / Mask %s',
            lit and 'ON' or 'OFF', radius, BlzGetUnitRealField(hero, UNIT_RF_SIGHT_RADIUS),
            member.backpack and BlzGetUnitRealField(member.backpack, UNIT_RF_SIGHT_RADIUS) or 0,
            IsFogEnabled() and 'ON' or 'OFF', IsFogMaskEnabled() and 'ON' or 'OFF')}
        local status = ScarabCrawl.lanternStatus(pid)
        if status ~= '' then
            lines[#lines + 1] = string.format('Lantern bearer: player %s | %s', tostring(run.bearer or 'none'), status)
        end
        local exits = {}
        for _, direction in ipairs(ScarabLayout.directions) do
            if member.slot.layout.portals[direction[1]] then exits[#exits + 1] = string.upper(direction[1]) end
        end
        lines[#lines + 1] = 'Chamber ' .. member.slot.room .. ' | Junctions: ' .. #member.slot.layout.halls
            .. ' | Exits: ' .. table.concat(exits, ', ')
        local enemies = {}
        for index, entry in ipairs(member.slot.enemies or {}) do
            if UnitAlive(entry.unit) then
                local dx, dy = GetUnitX(entry.unit) - GetUnitX(hero), GetUnitY(entry.unit) - GetUnitY(hero)
                enemies[#enemies + 1] = {entry = entry, distance = math.sqrt(dx * dx + dy * dy), index = index}
            end
        end
        table.sort(enemies, function(a, b)
            return a.distance < b.distance or (a.distance == b.distance and a.index < b.index)
        end)
        for i = 1, math.min(6, #enemies) do
            local info = enemies[i]
            lines[#lines + 1] = string.format('%s | Distance %.0f | %s sight radius | %s | Fog sample %.0f',
                ScarabCrawl.enemies[info.entry.state.role].name, info.distance,
                info.distance <= radius and 'INSIDE' or 'OUTSIDE',
                IsUnitVisible(info.entry.unit, player) and 'VISIBLE' or 'HIDDEN',
                BlzGetUnitRealField(info.entry.unit, UNIT_RF_FOG_OF_WAR_SAMPLE_RADIUS))
        end
        return table.concat(lines, '\n')
    end
    function ScarabCrawl.leave(pid, relocate)
        local member = participants[pid]
        if not member then return false end
        local slot = member.slot
        if run.bearer == pid then set_bearer(nil) end
        participants[pid] = nil
        slot.members[pid] = nil
        if relocate ~= false and Hero[pid] and UnitAlive(Hero[pid]) then
            MoveHero(pid, member.x, member.y)
            if Backpack[pid] then SetUnitXBounded(Backpack[pid], member.x); SetUnitYBounded(Backpack[pid], member.y) end
        end
        RestorePlayerCameraPreview(pid)
        if member.lamp then remove_effect(member.lamp) end
        BlzSetUnitRealField(member.hero, UNIT_RF_SIGHT_RADIUS, member.sight)
        if member.backpack then BlzSetUnitRealField(member.backpack, UNIT_RF_SIGHT_RADIUS, member.backpack_sight) end
        SetPlayerLightingOverride(pid, nil)
        if not next(slot.members) then
            release(slot)
            if not run.closing then cover_empty_slot(slot) end
        end
        for _, callback in ipairs(leave_listeners) do callback(pid, relocate) end
        return true
    end
    function ScarabCrawl.stop()
        if not run then return end
        local saved_pathing = {}
        run.closing = true
        for pid = 1, PLAYER_CAP do ScarabCrawl.leave(pid) end
        clear_effects(run.backdrop)
        for _, slot in ipairs(run.slots) do
            release(slot)
            clear_effects(slot.idle_effects)
            for key, saved in pairs(slot.original) do
                local current = slot.current[key]
                if current[1] ~= saved[3] or current[2] ~= saved[4] then
                    saved_pathing[#saved_pathing + 1] = {saved[1], saved[2], saved[3], saved[4], current[1], current[2]}
                end
            end
            REGION_DATA[slot.rect] = nil
            RemoveRect(slot.rect)
            RemoveRect(slot.camera_rect)
        end
        run.stopwatch:destroy()
        run = nil
        restoring = true
        local index = 1
        local function restore()
            for current = index, math.min(index + 255, #saved_pathing) do
                local saved = saved_pathing[current]
                if saved[5] ~= saved[3] then SetTerrainPathable(saved[1], saved[2], walk, saved[3]) end
                if saved[6] ~= saved[4] then SetTerrainPathable(saved[1], saved[2], fly, saved[4]) end
            end
            index = index + 256
            if index <= #saved_pathing then TimerQueue:callDelayed(.02, restore) else restoring = false end
        end
        restore()
    end
    for pid = 1, PLAYER_CAP do
        EVENT_ON_CLEANUP:register_action(pid, function(id) ScarabCrawl.leave(id, false) end)
    end
    poll = function()
        if not run then return end
        local current = run
        ensure_bearer()
        local bearer = living_member(run.bearer)
        for _, slot in ipairs(run.slots) do
            if slot.ready then
                slot.ai_ticks = slot.ai_ticks + 1
                local heroes, waiting = {}, {}
                for pid = 1, PLAYER_CAP do
                    local member = living_member(pid)
                    if member and member.slot == slot and member.arrived then
                        local hero = member.hero
                        heroes[#heroes + 1] = hero
                        if member.arrival_polls then
                            if member.arrival_polls > 0 and within_point(hero, member.arrival_x, member.arrival_y, ARRIVAL_RANGE) then
                                member.arrival_polls = member.arrival_polls - 1
                                waiting[hero] = true
                            else member.arrival_polls = nil end
                        end
                    end
                end
                for _, entry in ipairs(slot.enemies) do
                    if UnitAlive(entry.unit) then
                        if not RectContainsCoords(slot.rect, GetUnitX(entry.unit), GetUnitY(entry.unit)) then
                            IssueImmediateOrderById(entry.unit, ORDER_ID_STOP)
                            SetUnitXBounded(entry.unit, entry.x)
                            SetUnitYBounded(entry.unit, entry.y)
                        end
                        local cast = slot.cast
                        if slot.ai_ticks % 3 == 0 and (not cast or cast.entry ~= entry or cast.active) then
                            ScarabCombat.pursue(entry.unit, heroes, ACQUISITION_RANGE, waiting)
                        end
                    end
                end
                ScarabCombat.tick(slot, heroes, bearer and bearer.slot == slot and bearer.hero or nil, POLL_PERIOD, waiting)
                if run ~= current then return end
            end
        end
        for pid = 1, PLAYER_CAP do
            local member = participants[pid]
            if member then
                local hero = Hero[pid]
                if not hero or hero ~= member.hero then ScarabCrawl.leave(pid, false)
                elseif not UnitAlive(hero) then
                    member.dark_polls, member.poison_stacks = 0, 0
                    if not member.expedition then ScarabCrawl.leave(pid, false) end
                elseif member.arrived then
                    local x, y = GetUnitX(hero), GetUnitY(hero)
                    if not RectContainsCoords(member.slot.rect, x, y) then
                        if member.expedition then move(pid, member.slot) else ScarabCrawl.leave(pid, false) end
                    else
                        update_darkness(pid, member)
                        if run ~= current then return end
                        -- Damage can kill or remove a participant before portal checks.
                        if participants[pid] == member and UnitAlive(hero) then
                            local wait
                            for _, d in ipairs(ScarabLayout.directions) do
                                local portal = member.slot.layout.portals[d[1]]
                                if portal and within_point(hero, member.slot.x + portal.x, member.slot.y + portal.y, PASSAGE_RANGE) then
                                    local ok, reason = ScarabCrawl.travel(pid, d[1])
                                    if not ok then wait = reason end
                                    break
                                end
                            end
                            if wait and wait ~= member.passage_wait then message(pid, wait) end
                            member.passage_wait = wait
                        end
                    end
                end
            end
        end
    end
end, Debug and Debug.getLine())
