--[[
    boss.lua

    This library defines bosses with unique handling of AI, difficulty, respawns, stat tracking, etc.
]]

OnInit.final("Boss", function(Require)
    Require('MainMap')
    Require('BossSchema')
    Require('Variables')
    Require('ItemEventRegistry')
    Require('NPCInteractions')
    Require('TimerQueue')
    Require('Users')
    Require('DropTable')
    Require('WorldAreas')
    Require('UnitTable')
    Require('BossDifficulty')
    Require('BossThreat')

    local TQ = TimerQueue
    local dead_gods = 0
    local life_cinematic_played = false
    local min, max, cos, sin, random = math.min, math.max, math.cos, math.sin, math.random

    local NEARBY_BOSS_RANGE = 2500.
    BOSS_OFFSET = 1

    -- Explicit prechaos types: Chaos bosses and unrelated encounter units keep
    -- their own tuning. Head-drop bosses receive a smaller early-game increase.
    local PRECHAOS_HEALTH = {
        [FourCC('O002')] = 2., [FourCC('H045')] = 2.,
        [FourCC('U00G')] = 2., [FourCC('H01V')] = 2.,
        [FourCC('H02H')] = 2., [FourCC('O01B')] = 2.,
        [FourCC('H040')] = 2., [FourCC('H020')] = 2.,
        [FourCC('H04Q')] = 2., [FourCC('E00B')] = 2.,
        [FourCC('E00D')] = 2., [FourCC('E00C')] = 2.,
        [FourCC('H00O')] = 2.,
        [FourCC('n02H')] = 1.5, [FourCC('n03L')] = 1.5,
        [FourCC('n02U')] = 1.5, [FourCC('n0pb')] = 1.5,
    }

    local function apply_prechaos_balance(unit)
        local health_multiplier = PRECHAOS_HEALTH[GetUnitTypeId(unit)]
        if not health_multiplier then return end

        local data = Unit[unit]
        -- Use derived HP after leveling, including Strength, and the normal
        -- bonus API so later attribute recalculations retain the increase.
        data.bonus_hp = data.bonus_hp + math.floor(data.hp * (health_multiplier - 1.))
        local armor = BlzGetUnitArmor(unit)
        if armor > 300. then
            data.armor_percent = data.armor_percent * math.min(armor * 0.5, 350.) / armor
        end
        SetWidgetLife(unit, data.hp)
    end

    ---@class Boss
    ---@field index integer
    ---@field revive function
    ---@field id integer
    ---@field loc_x number
    ---@field loc_y number
    ---@field facing number
    ---@field difficulty integer
    ---@field unit unit
    ---@field name string
    ---@field level integer
    ---@field item integer[]
    ---@field crystal integer
    ---@field leash number
    ---@field total_damage number
    ---@field damage number[]
    ---@field difficulty_vote integer[]
    ---@field evergreen boolean Counts as relevant content regardless of hero level.
    ---@field respawn_modifier number
    ---@field first_drop boolean
    ---@field returning boolean
    ---@field nearby_count integer
    ---@field nearby_linger_generation integer
    ---@field nearby_linger_target integer?
    ---@field party_bonus_damage integer
    ---@field party_bonus_str integer
    ---@field target Unit
    ---@field init function
    ---@field reward function
    ---@field getDropMultiplier fun(self: Boss): number
    ---@field getEquipmentDropChance fun(self: Boss): number, number, number
    ---@field refreshDropUI fun(self: Boss)
    ---@field trigger trigger
    ---@field setup_range_event function
    ---@field timer TimerQueue
    ---@field switch_target function
    ---@field vote function
    Boss = {}
    do
        local thistype = Boss
        local mt = { __index = Boss }

        local function check_multiboard(boss, final_result)
            if type(boss) ~= "table" then
                boss = IsBoss(boss)
            end

            local mb = MULTIBOARD.BOSS
            local U = User.first
            local found_player

            while U do
                if ((UnitAlive(boss.unit) or final_result) and
                    Hero[U.id] and IsUnitInRange(Hero[U.id], boss.unit, NEARBY_BOSS_RANGE)) then
                    mb.viewing[U.id] = boss
                    mb.update_items(U.player)
                    if not mb.available[U.id] then
                        mb.available[U.id] = true
                        mb:display(U.id)
                    end
                    found_player = true
                elseif PLAYER_SELECTED_UNIT[U.id] ~= boss.unit then
                    if mb.viewing[U.id] == boss then
                        mb.viewing[U.id] = nil
                    end
                    mb.available[U.id] = false
                end
                U = U.next
            end

            if found_player then
                mb:update()
                if not final_result then
                    TQ:callDelayed(1., check_multiboard, boss)
                end
            end
        end

        local function start_boss_threat(boss, unit)
            boss = IsBoss(boss)

            if not boss.target then
                local mb = MULTIBOARD.BOSS
                local pid = GetPlayerId(GetOwningPlayer(unit)) + 1
                boss.time = 0
                boss.target = Unit[unit]
                mb.viewing[pid] = boss
                mb.available[pid] = false
                mb.update_items(Player(pid - 1))
                mb.close_items(Player(pid - 1), true)
                check_multiboard(boss)
                BossThreat.start(boss)
            else
                IssueTargetOrderById(boss.unit, ORDER_ID_SMART, boss.target.unit)
            end
        end

        local function revive_gods()
            local ug = CreateGroup()

            GroupEnumUnitsInRect(ug, gg_rct_Gods_Arena, Filter(isplayerunitRegion))

            for target in each(ug) do
                local pid = GetPlayerId(GetOwningPlayer(target)) + 1

                if target == Hero[pid] then
                    MoveHero(pid, TOWN_CENTER_X, TOWN_CENTER_Y)
                else
                    SetUnitPosition(target, TOWN_CENTER_X, TOWN_CENTER_Y)
                end
            end

            DestroyGroup(ug)

            RemoveUnit(power_crystal)

            Boss[BOSS_LIFE]:revive()

            PauseUnit(Boss[BOSS_LIFE].unit, true)
            ShowUnit(Boss[BOSS_LIFE].unit, false)

            Boss[BOSS_HATE]:revive()
            Boss[BOSS_LOVE]:revive()
            Boss[BOSS_KNOWLEDGE]:revive()

            dead_gods = 0
        end

        local function boss_respawn(uid, flag)
            if flag ~= CHAOS_MODE then
                return
            end

            local boss = IsBoss(uid)

            if boss then
                -- revive gods
                if boss.index == BOSS_LIFE then
                    revive_gods()
                    DisplayTimedTextToForce(FORCE_PLAYING, 20, "|cffffcc00" .. boss.name .. " have revived.|r")
                else
                    -- death knight / legion
                    if boss.id == BOSS_DEATH_KNIGHT or boss.id == BOSS_LEGION then
                        local x, y
                        repeat
                            x = GetRandomReal(MAIN_MAP.minX, MAIN_MAP.maxX)
                            y = GetRandomReal(MAIN_MAP.minY, MAIN_MAP.maxY)
                        until IsTerrainWalkable(x, y) and
                            not IsProtectedArea(x, y)
                        boss.loc_x = x
                        boss.loc_y = y
                    end

                    boss:revive()
                    DestroyEffect(AddSpecialEffect("Abilities\\Spells\\Orc\\Reincarnation\\ReincarnationTarget.mdl", boss.loc_x, boss.loc_y))
                end
            end
        end

        local unique_boss_death = {
            -- regular gods
            [FourCC('E00B')] = function()
                dead_gods = dead_gods + 1

                if dead_gods == 3 then --spawn goddess of life
                    if not life_cinematic_played then
                        life_cinematic_played = true
                        SetCinematicScene(Boss[BOSS_LIFE].id, GetPlayerColor(Player(PLAYER_NEUTRAL_PASSIVE)), "Goddess of Life", "This is your last chance", 6, 5)
                    end

                    DestroyEffect(AddSpecialEffect("Abilities\\Spells\\Items\\TomeOfRetraining\\TomeOfRetrainingCaster.mdl", GetUnitX(Boss[BOSS_LIFE].unit), GetUnitY(Boss[BOSS_LIFE].unit)))
                    DestroyEffect(AddSpecialEffect("Abilities\\Spells\\Human\\Resurrect\\ResurrectCaster.mdl", GetUnitX(Boss[BOSS_LIFE].unit), GetUnitY(Boss[BOSS_LIFE].unit)))
                    DestroyEffect(AddSpecialEffect("Abilities\\Spells\\Human\\Resurrect\\ResurrectTarget.mdl", GetUnitX(Boss[BOSS_LIFE].unit), GetUnitY(Boss[BOSS_LIFE].unit)))
                    ShowUnit(Boss[BOSS_LIFE].unit, true)
                    PauseUnit(Boss[BOSS_LIFE].unit, true)
                    UnitAddAbility(Boss[BOSS_LIFE].unit, ABIL_AVUL)
                    UnitAddAbility(Boss[BOSS_LIFE].unit, FourCC('A08L')) --life aura
                    TQ:callDelayed(6., GoddessOfLife)
                end

                return true
            end,

            -- god of life
            [FourCC('H04Q')] = function()
                dead_gods = 4
                power_crystal = CreateUnit(PLAYER_CREEP, FourCC('h04S'), -2026.936, -27753.830, bj_UNIT_FACING)
                EVENT_ON_UNIT_DEATH:register_unit_action(power_crystal, BeginChaos)

                return false
            end,
        }

        unique_boss_death[FourCC('E00C')] = unique_boss_death[FourCC('E00B')]
        unique_boss_death[FourCC('E00D')] = unique_boss_death[FourCC('E00B')]

        local function spawn_select_difficulty(boss, killed, flag)
            if flag ~= CHAOS_MODE then
                return
            end

            local x, y = GetUnitX(killed), GetUnitY(killed)
            local u = CreateUnit(Player(PLAYER_NEUTRAL_PASSIVE), FourCC('n00B'), x, y, 0.)
            Unit[u].boss = boss
            boss.difficulty_vote = {}

            SetUnitAnimation(u, "birth")

            TQ:callDelayed(50., SetUnitAnimation, u, "stand work")
            TQ:callDelayed(60., RemoveUnit, u)

            RemoveUnit(killed)
        end

        local function on_boss_death(killed, killer)
            local boss = IsBoss(killed)
            BossThreat.stop(boss)
            local uid = GetType(killed)
            local x, y = GetUnitX(killed), GetUnitY(killed)

            TimerList[BOSS_ID]:stopAllTimers(killed)

            -- Flush the killing blow before the alive-only polling loop stops.
            -- A one-shot may also kill the boss before its aggro event opens the UI.
            check_multiboard(boss, true)

            -- rewards
            RewardXPGold(killed, killer)
            boss:reward(x, y)
            if AshenVanguardServices then
                AshenVanguardServices.clearBossBounty(boss, false)
            end

            local delay = BOSS_RESPAWN_TIME

            if IsUnitIdType(uid, UNIT_TYPE_HERO) == false then
                delay = delay // 2
            end

            if unique_boss_death[uid] then
                if unique_boss_death[uid]() then
                    return
                end
            end

            delay = delay * boss.respawn_modifier

            if not boss.disable_respawn then
                TQ:callDelayed(3., spawn_select_difficulty, boss, killed, CHAOS_MODE)
                TQ:callDelayed(delay, boss_respawn, uid, CHAOS_MODE)
            end
        end

        for difficulty, name in ipairs({'Normal', 'Hard', 'Impossible'}) do
            NPCInteractions.add(FourCC('n00B'), {key = 'boss_difficulty_' .. difficulty, name = name,
                icon = difficulty == 3 and 'ReplaceableTextures\\CommandButtons\\BTNInfernal.blp'
                    or 'ReplaceableTextures\\CommandButtons\\BTNHoldPosition.blp',
                keep_open = true,
                detail = difficulty == 3 and 'Double Hard stats and stronger skills.' or 'Vote for the next respawn.',
                available = function(_, npc) return Unit[npc].boss ~= nil, 'Boss unavailable.' end,
                run = function(pid, npc) Unit[npc].boss:vote(pid, difficulty, npc) end})
        end

        local function boss_safe_zone(u)
            local boss = IsBoss(u)
            SetUnitXBounded(u, boss.loc_x)
            SetUnitYBounded(u, boss.loc_y)
        end

        ---@type fun(index: integer, loc_x: number, loc_y: number, facing: number, id: integer, name: string, level: integer, crystal: integer, leash: number): unit
        function Boss.create(index, loc_x, loc_y, facing, id, name, level, crystal, leash)
            local self = setmetatable({
                index = index,
                loc_x = loc_x,
                loc_y = loc_y,
                facing = facing,
                difficulty = 1,
                respawn_modifier = 1,
                id = id,
                name = name,
                level = level,
                crystal = crystal,
                leash = leash,
                total_damage = 0,
                damage = __jarray(0),
                difficulty_vote = {},
                evergreen = false,
                first_drop = true,
                returning = false,
                nearby_count = 0,
                nearby_linger_generation = 0,
                nearby_linger_target = nil,
                party_bonus_damage = 0,
                party_bonus_str = 0,
                target = nil,
                threat = 100,
                time = 0,
            }, mt)

            thistype[index] = self
            self.unit = CreateUnit(PLAYER_BOSS, id, loc_x, loc_y, facing)

            SetHeroLevel(self.unit, level, false)
            apply_prechaos_balance(self.unit)
            SetUnitCreepGuard(self.unit, true)

            -- boss spell casting
            EVENT_ON_STRUCK_FINAL:register_unit_action(self.unit, BossAI)
            EVENT_ON_UNIT_DEATH:register_unit_action(self.unit, on_boss_death)

            EVENT_ON_AGGRO:register_unit_action(self.unit, start_boss_threat)

            -- bosses deal an additional 1 damage to hit based units
            Unit[self.unit].hit_damage = 2

            -- safe zone logic
            EVENT_ON_ENTER_SAFE_AREA:register_unit_action(self.unit, boss_safe_zone)

            -- logic for killing zeppelins
            self:setup_range_event()

            return self.unit
        end

        ---@param hero_level integer
        ---@return boolean
        function thistype:isQuestRelevant(hero_level)
            return self.evergreen or math.abs(hero_level - self.level) <= 20
        end

        local function on_click(pid, boss)
            boss = IsBoss(boss)
            local mb = MULTIBOARD
            local boss_mb = mb.BOSS
            if boss then
                if not boss_mb.viewing[pid] or boss_mb.viewing[pid].unit ~= boss.unit then
                    boss_mb.viewing[pid] = boss
                    boss_mb.available[pid] = true
                    boss_mb.update_items(Player(pid - 1))
                    boss_mb.close_items(Player(pid - 1), true)
                    boss_mb:display(pid)
                    boss_mb:update()
                end
            elseif mb.lookingAt[pid] == boss_mb.index then
                if boss_mb.viewing[pid] and not IsUnitInRange(Hero[pid], boss_mb.viewing[pid].unit, NEARBY_BOSS_RANGE) then
                    boss_mb.viewing[pid] = nil
                    boss_mb.available[pid] = false
                    mb.bodies[mb.previousMb[pid]]:display(pid)
                end
            end
        end

        do
            local U = User.first
            while U do
                -- on select show multiboard
                EVENT_ON_SELECT:register_action(U.id, on_click)
                U = U.next
            end
        end

        local function valid_target()
            local u = GetFilterUnit()
            local pid = GetPlayerId(GetOwningPlayer(u)) + 1

            return pid <= PLAYER_CAP and
            UnitAlive(u) and
            IsUnitVisible(u, PLAYER_BOSS) and
            GetUnitAbilityLevel(u, ABIL_AVUL) == 0 and
            GetUnitAbilityLevel(u, ABIL_ALOC) == 0
        end

        function thistype:switch_target(unit, delay)
            if unit then
                self.target = unit
            else -- find proximity
                local ug = CreateGroup()
                MakeGroupInRange(BOSS_ID, ug, GetUnitX(self.unit), GetUnitY(self.unit), 1800., Filter(valid_target))
                local size = BlzGroupGetSize(ug)
                if size > 1 then -- atleast two units
                    local rand
                    repeat
                        rand = BlzGroupUnitAt(ug, random(0, size - 1))
                    until rand ~= self.target.unit

                    self.target = Unit[rand]
                elseif size <= 0 then
                    self.target = nil
                end
                DestroyGroup(ug)
            end

            if self.target then
                MULTIBOARD.BOSS:update()
                TQ:callDelayed(delay or 0., IssueTargetOrderById, self.unit, ORDER_ID_SMART, self.target.unit)
            end
        end

        function thistype:vote(pid, difficulty_level, selector)
            local voter = User[pid - 1]
            local hero = Hero[pid]
            local x = selector and GetUnitX(selector) or self.loc_x
            local y = selector and GetUnitY(selector) or self.loc_y
            if not voter or not hero or
                not BossDifficulty.names[difficulty_level] or
                not IsUnitInRangeXY(hero, x, y, NEARBY_BOSS_RANGE) then
                return
            end
            self.difficulty_vote[pid] = difficulty_level
            local U = User.first

            DisplayTextToForce(FORCE_PLAYING, voter.nameColored .. " has selected " .. BossDifficulty.names[difficulty_level] .. " difficulty for |cffffcc00" .. self.name .. "|r")

            local vote_count = {0, 0, 0}
            while U do
                local vote = self.difficulty_vote[U.id]
                local nearby_hero = Hero[U.id]
                -- Missing votes abstain; players elsewhere cannot block the group.
                if BossDifficulty.names[vote] and nearby_hero and
                    IsUnitInRangeXY(nearby_hero, x, y, NEARBY_BOSS_RANGE) then
                    vote_count[vote] = vote_count[vote] + 1
                end

                U = U.next
            end

            local winner = BossDifficulty.majority(vote_count)
            if winner then
                self.difficulty = winner
                self.respawn_modifier = winner == 1 and 1. or .75
                DisplayTextToForce(FORCE_PLAYING, self.name .. " difficulty level has been set to: |cffffcc00" .. BossDifficulty.names[winner] .. "|r")
            end
        end

        local function boss_drop_multiplier(boss, x, y)
            local best = 1.
            local user = User.first
            while user do
                local hero = Hero[user.id]
                if hero and UnitAlive(hero) and
                    IsUnitInRangeXY(hero, x, y, NEARBY_BOSS_RANGE) and
                    GetHeroLevel(hero) >= boss.level then
                    local unit = Unit[hero]
                    local multiplier = math.max(0., unit.drop_rate) *
                                           math.max(0., unit.boss_drop_rate)
                    if multiplier > best then
                        best = multiplier
                    end
                end
                user = user.next
            end
            return best * math.max(0., Unit[boss.unit].boss_drop_rate)
        end

        function thistype:getDropMultiplier()
            return boss_drop_multiplier(self, GetUnitX(self.unit),
                                        GetUnitY(self.unit))
        end

        ---Returns per-roll chance, chance of at least one equipment drop, and
        ---the effective nearby-player multiplier. Chances are normalized 0..1.
        function thistype:getEquipmentDropChance()
            local multiplier = self:getDropMultiplier()
            local per_roll, overall =
                DropTable:getBossEquipmentChance(self, multiplier)
            return per_roll, overall, multiplier
        end

        ---Refreshes the drop presentation for every player currently viewing
        ---this boss, including before its combat multiboard timer has started.
        function thistype:refreshDropUI()
            local mb = MULTIBOARD and MULTIBOARD.BOSS
            if not mb or not mb.update_items then return end
            local user = User.first
            while user do
                if mb.viewing[user.id] == self then
                    mb.update_items(user.player)
                end
                user = user.next
            end
        end

        function thistype:reward(x, y)
            local drop_multiplier = boss_drop_multiplier(self, x, y)
            DropTable:rollBossDrops(self, x, y, drop_multiplier)

            local count = self.crystal * self.difficulty ---@type integer 

            if count > 0 then
                local U = User.first

                while U do
                    if IsUnitInRangeXY(Hero[U.id], x, y, NEARBY_BOSS_RANGE) and GetHeroLevel(Hero[U.id]) >= self.level then
                        AddCurrency(U.id, CRYSTAL, count)
                        FloatingTextUnit("+" .. (count) .. (count == 1 and " Crystal" or " Crystals"), Hero[U.id], 2.1, 80, 90, 9, 70, 150, 230, 0, false)
                    end

                    U = U.next
                end
            end
        end

        local function expire_nearby_linger(boss, generation, count)
            if boss.nearby_linger_generation == generation then
                boss.nearby_count = count
                boss.nearby_linger_target = nil
            end
        end

        local function update_nearby_count(boss, count)
            if count >= boss.nearby_count then
                boss.nearby_count = count

                if boss.nearby_linger_target then
                    boss.nearby_linger_generation = boss.nearby_linger_generation + 1
                    boss.nearby_linger_target = nil
                end
            elseif boss.nearby_linger_target ~= count then
                boss.nearby_linger_generation = boss.nearby_linger_generation + 1
                boss.nearby_linger_target = count
                TQ:callDelayed(5., expire_nearby_linger, boss, boss.nearby_linger_generation, count)
            end
        end

        local function update_party_scaling(boss, bossUnit)
            local extra_players = (CHAOS_MODE and max(0, boss.nearby_count - 1)) or 0
            local damage = R2I(BlzGetUnitBaseDamage(boss.unit, 0) * 0.2 * extra_players)
            local strength = R2I(bossUnit.str * 0.2 * extra_players)

            if damage ~= boss.party_bonus_damage then
                bossUnit.bonus_damage = bossUnit.bonus_damage - boss.party_bonus_damage + damage
                boss.party_bonus_damage = damage
            end

            if strength ~= boss.party_bonus_str then
                bossUnit.bonus_str = bossUnit.bonus_str - boss.party_bonus_str + strength
                boss.party_bonus_str = strength
            end
        end

        ---@type fun(boss: Boss)
        local function return_boss(boss)
            if UnitAlive(boss.unit) and not CHAOS_LOADING then
                if IsUnitInRangeXY(boss.unit, boss.loc_x, boss.loc_y, 100.) then
                    Unit[boss.unit].overmovespeed = nil
                    SetUnitPathing(boss.unit, true)
                    UnitRemoveAbility(boss.unit, FourCC('Amrf'))
                    boss.returning = false
                    boss.time = 0.
                else
                    if GetUnitCurrentOrder(boss.unit) ~= ORDER_ID_MOVE then
                        IssuePointOrder(boss.unit, "move", boss.loc_x, boss.loc_y)
                    end
                    Buff.dispelAll(boss.unit)
                    TQ:callDelayed(0.25, return_boss, boss)
                end
            end
        end

        local function periodic()
            -- boss regeneration / player scaling / reset
            for i = BOSS_OFFSET, #Boss do
                local boss = Boss[i]

                if boss and UnitAlive(boss.unit) then
                    local bossUnit = Unit[boss.unit]

                    -- death knight / legion exception
                    if boss.id ~= FourCC('H04R') and boss.id ~= FourCC('H040') then
                        if IsUnitInRangeXY(boss.unit, boss.loc_x, boss.loc_y, boss.leash) == false and GetUnitAbilityLevel(boss.unit, FourCC('Amrf')) == 0 then
                            boss.returning = true
                            if AshenVanguardServices then
                                AshenVanguardServices.clearBossBounty(boss, true)
                            end
                            bossUnit.regen_max = 16 -- 16 percent
                            bossUnit.overmovespeed = 750
                            UnitAddAbility(boss.unit, FourCC('Amrf'))
                            SetUnitPathing(boss.unit, false)
                            TQ:callDelayed(0.25, return_boss, boss)
                        end
                    end

                    -- determine number of nearby heroes
                    local numplayers = 0
                    local U = User.first
                    while U do
                        if IsUnitInRange(Hero[U.id], boss.unit, NEARBY_BOSS_RANGE) then
                            numplayers = numplayers + 1
                        end
                        U = U.next
                    end

                    update_nearby_count(boss, numplayers)
                    update_party_scaling(boss, bossUnit)

                    local hp = 1

                    -- calculate hp regeneration
                    if GetWidgetLife(boss.unit) <= hp * 0.15 then -- 15 percent hp double regen
                        hp = 2
                    end

                    if CHAOS_MODE then
                        hp = hp * (0.01 + 0.04 * boss.nearby_count) -- 0.04 percent per player
                    else
                        -- Preserve pre-tuning healing per second in combat;
                        -- larger health pools should not create a regen wall.
                        hp = hp * 0.2 * boss.nearby_count / (PRECHAOS_HEALTH[boss.id] or 1.)
                    end

                    if numplayers == 0 then -- out of combat
                        hp = 2 -- 2 percent
                    end

                    if numplayers == 0 and boss.time > 0. and
                        AshenVanguardServices then
                        AshenVanguardServices.clearBossBounty(boss, true)
                    end

                    -- non-returning hp regeneration
                    if GetUnitAbilityLevel(boss.unit, FourCC('Amrf')) == 0 and hp ~= bossUnit.regen_max then
                        bossUnit.regen_max = hp
                    end
                end
            end
        end

        -- refresh boss regen, threat, etc.
        TQ:callPeriodically(1., nil, periodic)

        function thistype:setup_range_event()
            -- clean up trigger event
            if self.trigger then
                DestroyTrigger(self.trigger)
            end
            self.trigger = CreateTrigger()
            if CHAOS_MODE then
                -- TriggerRegisterUnitInRange(self.trigger, self.unit, 900., kill_zeppelin_factory(self.unit))
            end
        end

        function thistype:revive()
            BossThreat.stop(self)
            self.unit = CreateUnit(PLAYER_BOSS, self.id, self.loc_x, self.loc_y, self.facing)
            self.returning = false
            self.target, self.time, self.threat = nil, 0., 100
            self.nearby_count = 0
            self.nearby_linger_generation = self.nearby_linger_generation + 1
            self.nearby_linger_target = nil
            self.party_bonus_damage = 0
            self.party_bonus_str = 0
            EVENT_ON_STRUCK_FINAL:register_unit_action(self.unit, BossAI)
            EVENT_ON_UNIT_DEATH:register_unit_action(self.unit, on_boss_death)
            EVENT_ON_AGGRO:register_unit_action(self.unit, start_boss_threat)
            EVENT_ON_ENTER_SAFE_AREA:register_unit_action(self.unit, boss_safe_zone)
            SetUnitCreepGuard(self.unit, true)
            Unit[self.unit].hit_damage = 2

            -- self:setup_range_event()

            SetHeroLevel(self.unit, self.level, false)
            BossDifficulty.apply(self.unit, self.difficulty)
            apply_prechaos_balance(self.unit)
            DisplayTimedTextToForce(FORCE_PLAYING, 20, "|cffffcc00" .. self.name .. " has revived.|r")

            -- reset multiboard data
            local U = User.first
            while U do
                self.damage[U.id] = 0
                U = U.next
            end
            self.total_damage = 0
        end
    end

    ---@type fun(pt: PlayerTimer): boolean
    function StompPeriodic(pt)
        pt.dur = pt.dur - 1

        if pt.dur > 0 then
            MakeGroupInRange(BOSS_ID, pt.ug, GetUnitX(pt.source), GetUnitY(pt.source), 300., Condition(FilterEnemy))

            DestroyEffect(AddSpecialEffect("Abilities\\Spells\\Human\\Thunderclap\\ThunderClapCaster.mdl", GetUnitX(pt.source), GetUnitY(pt.source)))

            for target in each(pt.ug) do
                DamageTarget(pt.source, target, pt.dmg, ATTACK_TYPE_NORMAL, MAGIC, pt.name)
            end

            return true
        end

        return false
    end

    local function boss_tp(target, x, y)
        SetUnitXBounded(target, x)
        SetUnitYBounded(target, y)
        SetUnitVertexColor(target, BlzGetUnitIntegerField(target, UNIT_IF_TINTING_COLOR_RED), BlzGetUnitIntegerField(target, UNIT_IF_TINTING_COLOR_GREEN), BlzGetUnitIntegerField(target, UNIT_IF_TINTING_COLOR_BLUE), 255)
        PauseUnit(target, false)
        BlzSetUnitFacingEx(target, 270.)
    end

    ---@type fun(target: unit, dur: number)
    function BossTeleport(target, dur)
        local guy = (CHAOS_MODE and Boss[BOSS_LEGION].unit) or Boss[BOSS_DEATH_KNIGHT].unit
        local msg = (CHAOS_MODE and "Shadow Step") or "Death March"
        local pid = GetPlayerId(GetOwningPlayer(target)) + 1 ---@type integer 

        if CHAOS_MODE then
            BlzStartUnitAbilityCooldown(guy, FourCC('A0AV'), 2040. - (User.AmountPlaying * 240))
        else
            BlzStartUnitAbilityCooldown(guy, FourCC('A0AU'), 2040. - (User.AmountPlaying * 240))
        end

        if UnitAlive(guy) then
            FloatingTextUnit(msg, guy, 1.75, 100, 0, 12, 154, 38, 158, 0, true)
            PauseUnit(guy, true)
            local x, y = GetUnitX(target), GetUnitY(target)
            TQ:callDelayed(dur, boss_tp, guy, x, y)
            Fade(guy, dur - 0.6, true)
            local dummy = Dummy.create(x, y, 0, 0, dur)
            BlzSetUnitSkin(dummy.unit, GetUnitTypeId(guy))
            SetUnitVertexColor(dummy.unit, BlzGetUnitIntegerField(dummy.unit, UNIT_IF_TINTING_COLOR_RED), BlzGetUnitIntegerField(dummy.unit, UNIT_IF_TINTING_COLOR_GREEN), BlzGetUnitIntegerField(dummy.unit, UNIT_IF_TINTING_COLOR_BLUE), 0)
            Fade(dummy.unit, dur, false)
            BlzSetUnitFacingEx(dummy.unit, 270.)
            PauseUnit(dummy.unit, true)
            if dur >= 4 then
                PlaySound("Sound\\Interface\\CreepAggroWhat1.flac")
                if CHAOS_MODE then
                    DisplayTimedTextToForce(FORCE_PLAYING, 20., "|cffffcc00Legion:|r There is no escape " .. User[pid - 1].nameColored .. "..")
                else
                    DisplayTimedTextToForce(FORCE_PLAYING, 20., "|cffffcc00Death Knight:|r Prepare yourself " .. User[pid - 1].nameColored .. "!")
                end
            end
        end
    end

    ---@return boolean
    function ShadowStepExpire(called)
        local ug  = CreateGroup()
        local g   = CreateGroup()
        local guy = (CHAOS_MODE and Boss[BOSS_LEGION].unit) or Boss[BOSS_DEATH_KNIGHT].unit

        GroupEnumUnitsInRect(ug, MAIN_MAP.rect, Condition(ischar))
        GroupEnumUnitsInRect(g, gg_rct_Town_Main, Condition(ischar))

        for i = BOSS_OFFSET, #Boss do
            GroupEnumUnitsInRangeEx(BOSS_ID, g, Boss[i].loc_x, Boss[i].loc_y, 2000., Condition(ischar))
        end

        if BlzGroupGetSize(g) > 0 then
            BlzGroupRemoveGroupFast(g, ug)
        end

        GroupEnumUnitsInRange(g, GetUnitX(guy), GetUnitY(guy), 1500., Condition(ischar))

        -- if there are no nearby players and there exists a valid player to teleport to on the map
        if BlzGroupGetSize(ug) > 0 and BlzGroupGetSize(g) == 0 then
            guy = BlzGroupUnitAt(ug, GetRandomInt(0, BlzGroupGetSize(ug) - 1))

            if guy then
                local sfx = AddSpecialEffect("war3mapImported\\BlackSmoke.mdx", GetUnitX(guy), GetUnitY(guy))
                BlzSetSpecialEffectTimeScale(sfx, 0.75)
                BlzSetSpecialEffectScale(sfx, 1.)
                TQ:callDelayed(3., DestroyEffect, sfx)

                BossTeleport(guy, 4.)
            end
        end

        DestroyGroup(ug)
        DestroyGroup(g)

        if not called then
            HUNT_TIMER = TQ:callDelayed(2040. - (User.AmountPlaying * 240), ShadowStepExpire)
        end

        return false
    end

    local function BossWander()
        local x ---@type number 
        local y ---@type number 
        local x2 ---@type number 
        local y2 ---@type number 
        local count = 0 ---@type integer 
        local id    = (CHAOS_MODE and BOSS_LEGION) or BOSS_DEATH_KNIGHT

        if CHAOS_LOADING then
            return
        end

        --dk / legion
        if GetUnitTypeId(Boss[id].unit) ~= 0 and UnitAlive(Boss[id].unit) then
            repeat
                x = GetRandomReal(MAIN_MAP.minX, MAIN_MAP.maxX)
                y = GetRandomReal(MAIN_MAP.minY, MAIN_MAP.maxY)
                x2 = GetUnitX(Boss[id].unit)
                y2 = GetUnitY(Boss[id].unit)
                count = count + 1

            until LineContainsRect(x2, y2, x, y, -4000, -3000, 4000, 5000) == false and IsTerrainWalkable(x, y) and DistanceCoords(x, y, x2, y2) > 2500.

            IssuePointOrder(Boss[id].unit, "patrol", x, y)
        end

        if UnitAlive(udg_SPONSOR) then
            x = GetRandomReal(GetRectMinX(gg_rct_Town_Main) + 500, GetRectMaxX(gg_rct_Town_Main) - 500)
            y = GetRandomReal(GetRectMinY(gg_rct_Town_Main) + 500, GetRectMaxY(gg_rct_Town_Main) - 500)

            IssuePointOrder(udg_SPONSOR, "move", x, y)
        end
    end

    local illusions = {}

    ---@return boolean
    local function PositionLegionIllusions()
        local u = GetSummonedUnit()

        if GetUnitTypeId(u) == FourCC('H04R') and IsUnitIllusion(u) then
            illusions[#illusions + 1] = u
            SetUnitPathing(u, false)
            UnitAddAbility(u, FourCC('Amrf'))
        end

        if #illusions >= 7 then
            local j = 0 -- adjusts distance if valid spot cannot be found
            local count = 0
            local x2 = 0.
            local y2 = 0.
            local x = Boss[BOSS_LEGION].loc_x
            local y = Boss[BOSS_LEGION].loc_y
            local rand = random(0, 359)

            repeat
                x2 = x + (700 - j) * cos(bj_DEGTORAD * rand)
                y2 = y + (700 - j) * sin(bj_DEGTORAD * rand)

                rand = random(0, 359)
                count = count + 1

                if count > 150 then
                    j = j + 50
                end
            until IsTerrainWalkable(x2, y2) and
                not IsProtectedArea(x2, y2)

            SetUnitXBounded(Boss[BOSS_LEGION].unit, x2)
            SetUnitYBounded(Boss[BOSS_LEGION].unit, y2)
            SetUnitPathing(Boss[BOSS_LEGION].unit, false)
            SetUnitPathing(Boss[BOSS_LEGION].unit, true)
            BlzSetUnitFacingEx(Boss[BOSS_LEGION].unit, bj_RADTODEG * math.atan(y2 - y, x2 - x))
            IssuePointOrder(Boss[BOSS_LEGION].unit, "attack", x, y)

            for i = 1, #illusions do
                local target = illusions[i]
                x2 = x + (700 - j) * cos(bj_DEGTORAD * (rand + i * 45))
                y2 = y + (700 - j) * sin(bj_DEGTORAD * (rand + i * 45))

                SetUnitXBounded(target, x2)
                SetUnitYBounded(target, y2)
                BlzSetUnitFacingEx(target, bj_RADTODEG * math.atan(y2 - y, x2 - x))
                IssuePointOrder(target, "attack", x, y)
            end
        end

        return false
    end

    ---@type fun(target: unit, source: unit, amount: table, amount_after_red: number, damage_type: damagetype)
    function BossAI(target, source, amount, amount_after_red, damage_type)
        local pid = GetPlayerId(GetOwningPlayer(source)) + 1
        local boss = IsBoss(target)

        -- keep track of boss damage
        boss.damage[pid] = boss.damage[pid] + amount_after_red
        boss.total_damage = boss.total_damage + amount_after_red
    end

    local t = CreateTrigger()

    TriggerRegisterPlayerUnitEvent(t, PLAYER_BOSS, EVENT_PLAYER_UNIT_SUMMON, nil)
    TriggerAddCondition(t, Filter(PositionLegionIllusions))

    TQ:callPeriodically(15., nil, BossWander)
    HUNT_TIMER = TQ:callDelayed(2040. - (User.AmountPlaying * 240), ShadowStepExpire)

end, Debug and Debug.getLine())
