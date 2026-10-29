--[[
    units.lua

    A library that spawns units and does any necessary setup related to units.
    Sets up creeps, bosses, NPCs, etc.
]]

OnInit.final("Units", function(Require)
    Require('BossSchema')
    Require('EvilShopkeeperShop')
    Require('Boss')
    Require('Items')
    Require('LootService')
    Require('Damage')
    Require('BossAbilities')
    Require('Shopkeeper')
    Require('Events')
    Require('TimerQueue')
    Require('Users')

    UnitData = {}
    OverworldCreeps = {}

    local GROUP_SCALING_RANGE = 1800.
    local HEALTH_PER_EXTRA_PLAYER = 0.5
    local DAMAGE_PER_EXTRA_PLAYER = 0.15
    local GROUP_SCALING_RESET_DELAY = 5.

    ---@param creep unit
    ---@param party_size integer
    local function apply_group_scaling(creep, party_size)
        local data = Unit[creep]
        local previous_max = math.max(1., data.hp)
        local health_fraction = math.max(0., math.min(1.,
            GetWidgetLife(creep) / previous_max))
        local extra_players = math.max(0, party_size - 1)
        local health_multiplier = (1. + HEALTH_PER_EXTRA_PLAYER * extra_players)
            * (data.overworld_rare_health_multiplier or 1.)
        local damage_multiplier = (1. + DAMAGE_PER_EXTRA_PLAYER * extra_players)
            * (data.overworld_rare_damage_multiplier or 1.)

        data.bonus_hp = data.overworld_base_bonus_hp
            + data.overworld_base_hp * (health_multiplier - 1.)
        data.dm = data.overworld_base_dm * damage_multiplier
        data.overworld_party_size = party_size
        SetWidgetLife(creep, data.hp * health_fraction)
    end

    ---@param creep unit
    local function reset_group_scaling(creep)
        if not UnitAlive(creep) then return end

        local data = Unit[creep]
        if data.target then
            TimerQueue:callDelayed(GROUP_SCALING_RESET_DELAY,
                reset_group_scaling, creep)
            return
        end

        apply_group_scaling(creep, 1)
        data.overworld_scaling_reset_pending = false
    end

    ---@param creep unit
    ---@return integer
    local function count_nearby_eligible_players(creep)
        local count = 0
        local creep_level = GetUnitLevel(creep)
        local user = User.first

        while user do
            local hero = Hero[user.id]
            if hero and UnitAlive(hero)
                and IsUnitInRange(hero, creep, GROUP_SCALING_RANGE)
                and GetHeroLevel(hero) >= creep_level - 20 then
                count = count + 1
            end
            user = user.next
        end

        return math.max(1, count)
    end

    ---@param creep unit
    local function scale_overworld_engagement(creep)
        local data = Unit[creep]
        local party_size = count_nearby_eligible_players(creep)

        -- Scaling may increase as players join, but never falls during combat.
        if party_size > data.overworld_party_size then
            apply_group_scaling(creep, party_size)
        end

        if data.overworld_party_size > 1
            and not data.overworld_scaling_reset_pending then
            data.overworld_scaling_reset_pending = true
            TimerQueue:callDelayed(GROUP_SCALING_RESET_DELAY,
                reset_group_scaling, creep)
        end
    end

    ---@param creep unit
    local function initialize_overworld_creep(creep)
        local data = Unit[creep]
        data.overworld_base_hp = data.hp
        data.overworld_base_bonus_hp = data.bonus_hp
        data.overworld_base_dm = data.dm
        data.overworld_party_size = 1
        data.overworld_scaling_reset_pending = false
        EVENT_ON_AGGRO:register_unit_action(creep, scale_overworld_engagement)
        -- Register before damage is applied so a coordinated opening AoE cannot
        -- bypass the health scaling by killing an idle pack in one frame.
        EVENT_ON_STRUCK:register_unit_action(creep, scale_overworld_engagement)
    end

    ---@param creep unit
    ---@return boolean
    function OverworldCreeps.isRegular(creep)
        if not creep or not UnitAlive(creep)
            or GetOwningPlayer(creep) ~= PLAYER_CREEP
            or not UnitData[GetUnitTypeId(creep)] then
            return false
        end
        local data = Unit[creep]
        return data.overworld_base_hp ~= nil and not data.overworld_rare
    end

    ---@param creep unit
    ---@param health_multiplier number
    ---@param damage_multiplier number
    ---@return boolean
    function OverworldCreeps.promoteRare(creep, health_multiplier, damage_multiplier)
        if not OverworldCreeps.isRegular(creep) then return false end
        local data = Unit[creep]
        data.overworld_rare = true
        data.overworld_rare_health_multiplier = health_multiplier
        data.overworld_rare_damage_multiplier = damage_multiplier
        apply_group_scaling(creep, data.overworld_party_size or 1)
        SetWidgetLife(creep, data.hp)
        return true
    end

    ---@param creep unit
    function OverworldCreeps.restore(creep)
        if not creep or GetUnitTypeId(creep) == 0 then return end
        local data = Unit[creep]
        if not data.overworld_rare then return end
        data.overworld_rare = nil
        data.overworld_rare_health_multiplier = nil
        data.overworld_rare_damage_multiplier = nil
        if UnitAlive(creep) then
            apply_group_scaling(creep, data.overworld_party_size or 1)
        end
    end

    ---@return boolean
    local function respawn_filter()
        local u = GetFilterUnit()

        return IsUnitEnemy(u, PLAYER_CREEP) and
            UnitAlive(u) and
            GetUnitTypeId(u) ~= BACKPACK and
            not IsDummy(u) and
            GetUnitAbilityLevel(u, ABIL_ALOC) == 0 and
            GetPlayerId(GetOwningPlayer(u)) <= PLAYER_CAP
    end

    -- Editor-moved spawn regions must never trap map initialization in a loop.
    local function spawn_point(spawn)
        for _ = 1, 256 do
            local region = SelectGroupedRegion(spawn)
            local x = GetRandomReal(GetRectMinX(region), GetRectMaxX(region))
            local y = GetRandomReal(GetRectMinY(region), GetRectMaxY(region))
            if IsTerrainWalkable(x, y) then return x, y end
        end
        return nil
    end

    ---@type fun(uid: integer, x: number, y: number, flag: boolean)
    local function on_respawn(uid, x, y, flag)
        if CHAOS_MODE == flag then
            local ug = CreateGroup()

            GroupEnumUnitsInRange(ug, x, y, 800., Condition(respawn_filter))
            local occupied = FirstOfGroup(ug) ~= nil
            DestroyGroup(ug)

            -- Hidden units retain collision in Warcraft III. Keep only the
            -- respawn request while players are nearby so an invisible creep
            -- cannot block movement or accumulate in a heavily farmed camp.
            if occupied then
                TimerQueue:callDelayed(1., on_respawn, uid, x, y, flag)
                return
            end

            OverworldCreeps.spawn(uid, x, y)
        end
    end

    local function on_death(killed, killer)
        local uid = GetUnitTypeId(killed)
        local x, y = GetUnitX(killed), GetUnitY(killed)

        SetUnitPathing(killed, false)
        RewardItem(killed, killer)
        RewardXPGold(killed, killer)
        TimerQueue:callDelayed(20.0, on_respawn, uid, x, y, CHAOS_MODE)
    end

    local function on_enter_safe_zone(u)
        local uid = GetUnitTypeId(u)
        local x, y = spawn_point(UnitData[uid].spawn)
        if x then SetUnitPosition(u, x, y) end
    end

    -- Shared by initial populations, respawns and repeatable quest extras.
    -- Every regular creep retains rewards, party scaling and safe-zone logic.
    function OverworldCreeps.spawn(id, x, y)
        local definition = UnitData[id]
        if not definition then return nil end
        if not x then x, y = spawn_point(definition.spawn) end
        if not x then return nil end
        local creep = CreateUnit(PLAYER_CREEP, id, x, y, GetRandomInt(0, 359))
        initialize_overworld_creep(creep)
        EVENT_ON_UNIT_DEATH:register_unit_action(creep, on_death)
        EVENT_ON_ENTER_SAFE_AREA:register_unit_action(creep, on_enter_safe_zone)
        return creep
    end

    local UNIT_COUNT = 0
    local function setup_unit(id, count, spawn, chaos)
        UnitData[id] = {
            count = count,
            spawn = spawn,
            mode = chaos,
        }
        UnitData[UNIT_COUNT] = id
        UNIT_COUNT = UNIT_COUNT + 1
    end

    setup_unit(FourCC('n0tt'), 18, 1, 0) -- ice troll trapper
    setup_unit(FourCC('n0tb'), 10, 1, 0) -- ice troll berserker
    setup_unit(FourCC('n0ts'), 10, 2, 0) -- tuskarr sorc
    setup_unit(FourCC('n0tw'), 11, 2, 0) -- tuskarr warrior
    setup_unit(FourCC('n0tc'), 9, 2, 0)  -- tuskarr chieftain
    setup_unit(FourCC('n0ss'), 18, 3, 0) -- spider seer
    setup_unit(FourCC('n0sl'), 18, 3, 0) -- spider lord
    setup_unit(FourCC('n0uw'), 35, 4, 0) -- ursa warrior 
    setup_unit(FourCC('n0us'), 22, 4, 0) -- ursa shaman
    setup_unit(FourCC('n0po'), 20, 5, 0) -- polar bear
    setup_unit(FourCC('n0dm'), 16, 5, 0) -- dire mammoth
    setup_unit(FourCC('n01G'), 50, 6, 0) -- ogre overlord
    setup_unit(FourCC('o01G'), 40, 6, 0) -- tauren
    setup_unit(FourCC('n0ub'), 18, 7, 0) -- unbroken deathbringer
    setup_unit(FourCC('n0ut'), 15, 7, 0) -- unbroken trickster
    setup_unit(FourCC('n0ud'), 12, 7, 0) -- unbroken darkweaver
    setup_unit(FourCC('n0hs'), 25, 8, 0) -- lesser hellfire
    setup_unit(FourCC('n0hh'), 30, 8, 0) -- lesser hellhound
    setup_unit(FourCC('n027'), 25, 9, 0) -- centaur lancer
    setup_unit(FourCC('n024'), 20, 9, 0) -- centaur ranger
    setup_unit(FourCC('n028'), 15, 9, 0) -- centaur mage
    setup_unit(FourCC('n01M'), 45, 10, 0) -- magnataur destroyer
    setup_unit(FourCC('n08M'), 20, 10, 0) -- forgotten one
    setup_unit(FourCC('n01H'), 4, 11, 0) -- ancient hydra
    setup_unit(FourCC('n02P'), 18, 12, 0) -- frost dragon
    setup_unit(FourCC('n01R'), 18, 12, 0) -- frost drake
    setup_unit(FourCC('n099'), 1, 14, 0) -- frost elder
    setup_unit(FourCC('n00C'), 7, 13, 0) -- medean berserker
    setup_unit(FourCC('n02L'), 15, 13, 0) -- medean devourer
    -- CHAOS
    setup_unit(FourCC('n033'), 20, 1, 1) -- demon
    setup_unit(FourCC('n034'), 11, 1, 1) -- demon wizard
    setup_unit(FourCC('n03C'), 24, 15, 1) -- horror young
    setup_unit(FourCC('n03A'), 46, 15, 1) -- horror mindless
    setup_unit(FourCC('n03B'), 11, 15, 1) -- horror leader
    setup_unit(FourCC('n03F'), 62, 18, 1) -- despair
    setup_unit(FourCC('n01W'), 30, 18, 1) -- despair wizard
    setup_unit(FourCC('n00X'), 19, 16, 1) -- abyssal beast
    setup_unit(FourCC('n08N'), 34, 16, 1) -- abyssal guardian
    setup_unit(FourCC('n00W'), 34, 16, 1) -- abyssal spirit
    setup_unit(FourCC('n030'), 30, 17, 1) -- void seeker
    setup_unit(FourCC('n031'), 40, 17, 1) -- void keeper
    setup_unit(FourCC('n02Z'), 40, 17, 1) -- void mother
    setup_unit(FourCC('n020'), 22, 9, 1) -- nightmare creature
    setup_unit(FourCC('n02J'), 18, 9, 1) -- nightmare spirit
    setup_unit(FourCC('n03E'), 18, 8, 1) -- spawn of hell
    setup_unit(FourCC('n03D'), 16, 8, 1) -- death dealer
    setup_unit(FourCC('n03G'), 6, 8, 1) -- lord of plague
    setup_unit(FourCC('n03J'), 24, 13, 1) -- denied existence
    setup_unit(FourCC('n01X'), 13, 13, 1) -- deprived existence
    setup_unit(FourCC('n03M'), 24, 12, 1) -- astral being
    setup_unit(FourCC('n01V'), 13, 12, 1) -- astral entity
    setup_unit(FourCC('n026'), 22, 7, 1) -- dimensional planewalker
    setup_unit(FourCC('n03T'), 18, 7, 1) -- dimensional planeshifter
    setup_unit(FourCC('n0EC'), 40, 19, 1) -- eclipse ravager, level 400

    ---@param flag integer
    function SpawnCreeps(flag)
        for i = 0, UNIT_COUNT - 1 do
            local id = UnitData[i]
            local index = UnitData[id]

            if index.mode == flag then
                for _ = 1, index.count do
                    if not OverworldCreeps.spawn(id) then
                        print('No walkable spawn point for ' .. GetObjectName(id))
                        break
                    end
                end
            end
        end
    end

    -- angel
    god_angel = CreateUnit(Player(PLAYER_NEUTRAL_PASSIVE), FourCC('n0A1'), -1841., -14858., 325.)
    ShowUnit(god_angel, false)

    -- zeknen
    zeknen = CreateUnit(PLAYER_BOSS, FourCC('O01A'), -1886., -27549., 225.)
    SetHeroLevel(zeknen, 150, false)
    PauseUnit(zeknen, true)
    UnitAddAbility(zeknen, ABIL_AVUL)
    EVENT_ON_UNIT_DEATH:register_unit_action(zeknen, function()
        SetCinematicScene(Boss[BOSS_LIFE].id, GetPlayerColor(Player(PLAYER_NEUTRAL_PASSIVE)), "Goddess of Life", "You are foolish to challenge us in our realm. Prepare yourself.", 9, 7)

        DestroyEffect(AddSpecialEffect("Abilities\\Spells\\Items\\TomeOfRetraining\\TomeOfRetrainingCaster.mdl", GetUnitX(Boss[BOSS_HATE].unit), GetUnitY(Boss[BOSS_HATE].unit)))
        DestroyEffect(AddSpecialEffect("Abilities\\Spells\\Human\\Resurrect\\ResurrectCaster.mdl", GetUnitX(Boss[BOSS_HATE].unit), GetUnitY(Boss[BOSS_HATE].unit)))
        DestroyEffect(AddSpecialEffect("Abilities\\Spells\\Human\\Resurrect\\ResurrectTarget.mdl", GetUnitX(Boss[BOSS_HATE].unit), GetUnitY(Boss[BOSS_HATE].unit)))
        DestroyEffect(AddSpecialEffect("Abilities\\Spells\\Items\\TomeOfRetraining\\TomeOfRetrainingCaster.mdl", GetUnitX(Boss[BOSS_LOVE].unit), GetUnitY(Boss[BOSS_LOVE].unit)))
        DestroyEffect(AddSpecialEffect("Abilities\\Spells\\Human\\Resurrect\\ResurrectCaster.mdl", GetUnitX(Boss[BOSS_LOVE].unit), GetUnitY(Boss[BOSS_LOVE].unit)))
        DestroyEffect(AddSpecialEffect("Abilities\\Spells\\Human\\Resurrect\\ResurrectTarget.mdl", GetUnitX(Boss[BOSS_LOVE].unit), GetUnitY(Boss[BOSS_LOVE].unit)))
        DestroyEffect(AddSpecialEffect("Abilities\\Spells\\Items\\TomeOfRetraining\\TomeOfRetrainingCaster.mdl", GetUnitX(Boss[BOSS_KNOWLEDGE].unit), GetUnitY(Boss[BOSS_KNOWLEDGE].unit)))
        DestroyEffect(AddSpecialEffect("Abilities\\Spells\\Human\\Resurrect\\ResurrectCaster.mdl", GetUnitX(Boss[BOSS_KNOWLEDGE].unit), GetUnitY(Boss[BOSS_KNOWLEDGE].unit)))
        DestroyEffect(AddSpecialEffect("Abilities\\Spells\\Human\\Resurrect\\ResurrectTarget.mdl", GetUnitX(Boss[BOSS_KNOWLEDGE].unit), GetUnitY(Boss[BOSS_KNOWLEDGE].unit)))
        ShowUnit(Boss[BOSS_HATE].unit, true)
        ShowUnit(Boss[BOSS_LOVE].unit, true)
        ShowUnit(Boss[BOSS_KNOWLEDGE].unit, true)
        PauseUnit(Boss[BOSS_HATE].unit, true)
        PauseUnit(Boss[BOSS_LOVE].unit, true)
        PauseUnit(Boss[BOSS_KNOWLEDGE].unit, true)
        UnitAddAbility(Boss[BOSS_HATE].unit, ABIL_AVUL)
        UnitAddAbility(Boss[BOSS_LOVE].unit, ABIL_AVUL)
        UnitAddAbility(Boss[BOSS_KNOWLEDGE].unit, ABIL_AVUL)
        TimerQueue:callDelayed(7., SpawnGods)
    end)

    -- sponsor
    BlzSetUnitMaxHP(udg_SPONSOR, 1)
    BlzSetUnitMaxMana(udg_SPONSOR, 0)
    UnitAddItemById(udg_SPONSOR, FourCC('I0ML'))
    UnitAddItemById(udg_SPONSOR, FourCC('I0MH'))
    UnitAddItemById(udg_SPONSOR, FourCC('I0MI'))
    UnitAddItemById(udg_SPONSOR, FourCC('I0MJ'))
    UnitAddItemById(udg_SPONSOR, FourCC('I0MK'))
    UnitAddItemById(udg_SPONSOR, FourCC('I0MG'))
    -- town paladin
    local aggro = nil
    local wander = nil
    local townpaladin = CreateUnit(Player(PLAYER_TOWN), FourCC('H01T'), -176.3, 666, 90.)
    SetHeroLevel(townpaladin, 100, false)
    BlzSetUnitMaxMana(townpaladin, 0)

    local function paladin_enrage(b)
        if b then
            local ug = CreateGroup()
            GroupEnumUnitsInRange(ug, GetUnitX(townpaladin), GetUnitY(townpaladin), 250., Condition(isplayerunit))

            for target in each(ug) do
                DamageTarget(townpaladin, target, 20000., ATTACK_TYPE_NORMAL, PHYSICAL, "Enrage")
            end

            if GetUnitAbilityLevel(townpaladin, FourCC('Bblo')) == 0 then
                Dummy.create(GetUnitX(townpaladin), GetUnitY(townpaladin), FourCC('A041'), 1):cast(GetOwningPlayer(townpaladin), "bloodlust", townpaladin)
            end

            -- unally all players
            local U = User.first
            while U do
                SetPlayerAllianceStateBJ(U.player, Player(PLAYER_TOWN), bj_ALLIANCE_UNALLIED)
                SetPlayerAllianceStateBJ(Player(PLAYER_TOWN), U.player, bj_ALLIANCE_UNALLIED)
                U = U.next
            end

            BlzSetHeroProperName(townpaladin, "|cff990000BUZAN THE FEARLESS|r")
            UnitAddBonus(townpaladin, BONUS_DAMAGE, 5000)
            DestroyGroup(ug)
        else
            if aggro then
                TimerQueue:disableCallback(aggro)
                aggro = nil
            end
            UnitRemoveAbility(townpaladin, FourCC('Bblo'))
            BlzSetHeroProperName(townpaladin, "|c00F8A48BBuzan the Fearless|r")
            UnitAddBonus(townpaladin, BONUS_DAMAGE, -5000)
            IssueImmediateOrderById(townpaladin, ORDER_ID_STOP)

            -- ally all players
            local U = User.first
            while U do
                SetPlayerAllianceStateBJ(U.player, Player(PLAYER_TOWN), bj_ALLIANCE_ALLIED)
                SetPlayerAllianceStateBJ(Player(PLAYER_TOWN), U.player, bj_ALLIANCE_ALLIED)
                U = U.next
            end
        end
    end

    local function paladin_wander()
        if not aggro then
            local x = GetRandomReal(GetRectMinX(gg_rct_Town_Vision) + 750, GetRectMaxX(gg_rct_Town_Vision) - 750)
            local y = GetRandomReal(GetRectMinY(gg_rct_Town_Vision) + 750, GetRectMaxY(gg_rct_Town_Vision) - 750)

            IssuePointOrder(townpaladin, "move", x, y)
        end

        wander = TimerQueue:callDelayed(15., paladin_wander)
    end

    local function paladin_on_struck(target, source, amount, amount_after_red, damage_type)
        if aggro then
            TimerQueue:disableCallback(aggro)
            aggro = TimerQueue:callDelayed(10., paladin_enrage, false)
        elseif amount_after_red >= 100. and math.random(0, 1) == 0 then
            aggro = TimerQueue:callDelayed(10., paladin_enrage, false)
            paladin_enrage(true)

            if GetUnitCurrentOrder(target) ~= OrderId("attack") or GetUnitCurrentOrder(target) ~= OrderId("smart") then
                IssueTargetOrder(target, "attack", source)
            end
        end
    end

    local function paladin_on_kill(killer, killed)
        paladin_enrage(false)
    end

    wander = TimerQueue:callDelayed(15., paladin_wander)
    EVENT_ON_STRUCK_FINAL:register_unit_action(townpaladin, paladin_on_struck)
    EVENT_ON_KILL:register_unit_action(townpaladin, paladin_on_kill)
    EVENT_ON_UNIT_DEATH:register_unit_action(townpaladin, function(u)
        TimerQueue:disableCallback(wander)
        LootService.create(FourCC('I01Y'), GetUnitX(u), GetUnitY(u)) -- cheese
    end)

    -- minigame banners
    local banners = {}

    for i = 1, 4 do
        local s = AddSpecialEffect("Doodads\\LordaeronSummer\\Props\\BannerHuman\\BannerHuman0.mdl", GetRectCenterX(_G["gg_rct_ColoBanner" .. i]), GetRectCenterY(_G["gg_rct_ColoBanner" .. i]))
        local yaw = (math.fmod(i, 2) == 0 and 0) or bj_PI
        BlzSetSpecialEffectYaw(s, yaw)
        banners[i] = s
    end

    KILL_BANNERS = function()
        for i = 1, #banners do
            HideEffect(banners[i])
        end
        banners = nil
    end

    -- special prechaos "bosses"

    -- pinky
    pinky = CreateUnit(PLAYER_CREEP, FourCC('O019'), 11528., 8168., 180.)
    SetHeroLevel(pinky, 100, false)
    UnitAddItemById(pinky, FourCC('I02Y'))
    EVENT_ON_UNIT_DEATH:register_unit_action(pinky, function(u)
        LootService.create(FourCC('I02Y'), GetUnitX(u), GetUnitY(u)) -- pinky pick
    end)
    -- bryan
    bryan = CreateUnit(PLAYER_CREEP, FourCC('H043'), 11528., 7880., 180.)
    SetHeroLevel(bryan, 100, false)
    UnitAddItemById(bryan, FourCC('I02X'))
    EVENT_ON_UNIT_DEATH:register_unit_action(bryan, function(u)
        LootService.create(FourCC('I02X'), GetUnitX(u), GetUnitY(u)) -- bryan pick
    end)
    -- ice troll
    ice_troll = CreateUnit(PLAYER_CREEP, FourCC('O00T'), 15833., 4382., 254.)
    SetHeroLevel(ice_troll, 100, false)
    UnitAddItemById(ice_troll, FourCC('I03Z'))
    EVENT_ON_UNIT_DEATH:register_unit_action(ice_troll, function(u)
        LootService.create(FourCC('I040'), GetUnitX(u), GetUnitY(u)) -- key of redemption
        LootService.create(FourCC('I03Z'), GetUnitX(u), GetUnitY(u)) -- da's dingo
    end)

    -- kroresh
    kroresh = CreateUnit(PLAYER_CREEP, FourCC('N01N'), 17000., -19000., 0.)
    SetHeroLevel(kroresh, 120, false)
    UnitAddItemById(kroresh, FourCC('I0BZ'))
    UnitAddItemById(kroresh, FourCC('I064'))
    UnitAddItemById(kroresh, FourCC('I04B'))
    EVENT_ON_UNIT_DEATH:register_unit_action(kroresh, function(u)
        LootService.create(FourCC('I04B'), GetUnitX(u), GetUnitY(u), 600.) -- jewel of the horde
    end)
    -- zeknen
    UnitAddItemById(zeknen, FourCC('I03Y'))
    Unit[zeknen].mr = Unit[zeknen].mr * 0.5

    -- prechaos bosses

    -- Minotaur
    local boss = Boss.create(BOSS_TAUREN, -11692., -12774., 45., FourCC('O002'), "Minotaur", 75,
    0, 2000)
    -- Forgotten Mystic
    boss = Boss.create(BOSS_MYSTIC, -15435., -14354., 270., FourCC('H045'), "Forgotten Mystic", 100,
    0, 2000)
    Unit[boss].mr = Unit[boss].mr * 0.5
    -- Hellfire Magi
    boss = Boss.create(BOSS_HELLFIRE, GetRectCenterX(gg_rct_Hell_Boss_Spawn), GetRectCenterY(gg_rct_Hell_Boss_Spawn), 315., FourCC('U00G'), "Hellfire Magi", 100,
    0, 2000)
    Unit[boss].mr = Unit[boss].mr * 0.5
    -- Last Dwarf
    boss = Boss.create(BOSS_DWARF, 11520., 15466., 225., FourCC('H01V'), "Last Dwarf", 100,
    0, 2000)
    Unit[boss].mr = Unit[boss].mr * 0.5
    -- Vengeful Test Paladin
    boss = Boss.create(BOSS_PALADIN, GetRectCenterX(gg_rct_Dark_Soul_Boss_Spawn), GetRectCenterY(gg_rct_Dark_Soul_Boss_Spawn), 270., FourCC('H02H'), "Vengeful Test Paladin", 140,
    0, 2000)
    Unit[boss].mr = Unit[boss].mr * 0.5
    -- Dragoon
    boss = Boss.create(BOSS_DRAGOON, GetRectCenterX(gg_rct_Thanatos_Boss_Spawn), GetRectCenterY(gg_rct_Thanatos_Boss_Spawn), 320., FourCC('O01B'), "Dragoon", 100,
    0, 2000)
    Unit[boss].mr = Unit[boss].mr * 0.5
    -- Death Knight
    boss = Boss.create(BOSS_DEATH_KNIGHT, 6932., -14177., 0., FourCC('H040'), "Death Knight", 120,
    0, 2000)
    -- Siren of the Tides
    boss = Boss.create(BOSS_VASHJ, -12375., -1181., 0., FourCC('H020'), "Siren of the Tides", 75,
    0, 2000)
    Unit[boss].mr = Unit[boss].mr * 0.5
    -- Super Fun Happy Yeti
    boss = Boss.create(BOSS_YETI, 15816., 6250., 180., FourCC('n02H'), "Super Fun Happy Yeti", 0,
    0, 2000)
    -- King of Ogres
    boss = Boss.create(BOSS_OGRE, -5242., -15630., 135., FourCC('n03L'), "King of Ogres", 0,
    0, 2000)
    -- Nerubian Empress
    boss = Boss.create(BOSS_NERUBIAN, GetRectCenterX(gg_rct_Demon_Prince_Boss_Spawn), GetRectCenterY(gg_rct_Demon_Prince_Boss_Spawn), 315., FourCC('n02U'), "Nerubian Empress", 0,
    0, 2000)
    -- Giant Polar Bear
    boss = Boss.create(BOSS_POLAR_BEAR, -16040., 6579., 45., FourCC('n0pb'), "Giant Polar Bear", 0,
    0, 2000)
    -- The Goddesses
    boss = Boss.create(BOSS_LIFE, -1840., -27400., 230., FourCC('H04Q'), "The Goddesses", 180,
    0, 2000)
    Unit[boss].mr = Unit[boss].mr * 0.5
    -- Hate
    boss = Boss.create(BOSS_HATE, -1977., -27116., 230., FourCC('E00B'), "Hate", 180,
    0, 2000)
    Unit[boss].mr = Unit[boss].mr * 0.5
    -- Love
    boss = Boss.create(BOSS_LOVE, -1560., -27486., 230., FourCC('E00D'), "Love", 180,
    0, 2000)
    Unit[boss].mr = Unit[boss].mr * 0.5
    -- Knowledge
    boss = Boss.create(BOSS_KNOWLEDGE, -1689., -27210., 230., FourCC('E00C'), "Knowledge", 180,
    0, 2000)
    Unit[boss].mr = Unit[boss].mr * 0.5
    -- Arkaden
    boss = Boss.create(BOSS_ARKADEN, -1413., -15846., 90., FourCC('H00O'), "Arkaden", 140,
    0, 2000)
    Unit[boss].mr = Unit[boss].mr * 0.5
    local function arkaden_death()
        SetUnitAnimation(god_angel, "birth")
        ShowUnit(god_angel, true)
        DestroyEffect(AddSpecialEffect("Abilities\\Spells\\Human\\Resurrect\\ResurrectTarget.mdl", GetUnitX(god_angel), GetUnitY(god_angel)))
        SetCinematicScene(GetUnitTypeId(god_angel), GetPlayerColor(Player(PLAYER_NEUTRAL_PASSIVE)), "Angel", "Halt! Before proceeding you must bring me the 3 keys to unlock the seal and face the gods in their domain.", 8, 7)
    end
    EVENT_ON_UNIT_DEATH:register_unit_action(boss, arkaden_death)

    -- start death march cooldown
    BlzStartUnitAbilityCooldown(Boss[BOSS_DEATH_KNIGHT].unit, FourCC('A0AU'), 2040. - (User.AmountPlaying * 240))

    ShowUnit(Boss[BOSS_LIFE].unit, false) --gods
    ShowUnit(Boss[BOSS_LOVE].unit, false)
    ShowUnit(Boss[BOSS_HATE].unit, false)
    ShowUnit(Boss[BOSS_KNOWLEDGE].unit, false)

    -- evil shopkeepers
    do
        evilshopkeeperbrother = gg_unit_n02S_0098
        evilshopkeeper = CreateUnit(Player(PLAYER_NEUTRAL_PASSIVE), FourCC('n01F'), 7284., -13177., 270.)
        EVENT_ON_UNIT_DEATH:register_unit_action(evilshopkeeper, function(u)
            LootService.create(FourCC('I045'), GetUnitX(u), GetUnitY(u)) -- bloodstained cloak
        end)
        MoveShopkeeper()
    end

    -- spawn prechaos enemies
    SpawnCreeps(0)

    -- ALICE exclusions
    ALICE_ExcludeTypes(BACKPACK, GRAVE)
end, Debug and Debug.getLine())
