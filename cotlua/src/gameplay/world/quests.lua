--[[
    quests.lua

    Defines quest behavior and the quest log (F9)
]]

OnInit.final("Quests", function(Require)
    Require('MainMap')
    Require('Progression')
    Require('Perks')
    Require('ItemEventRegistry')
    Require('NPCInteractions')
    Require('Units')
    Require('RewardNotifications')

    QuestRewardItems = __jarray(false)

    local function register_quest_reward(id)
        local item_id = type(id) == "string" and FourCC(id) or id
        QuestRewardItems[item_id] = true
    end

    -- Kill-quest turn-ins add half of the accumulated base XP from their
    -- required kills. Ordinary solo kills pay 1.2 times base XP, making the
    -- quest a substantial ~42% bonus to the combat XP rather than the former
    -- ~7% bonus. Party and overlevel adjustments still apply afterward.
    local KILL_QUEST_XP_SHARE = 0.5

    GODS_QUEST_MARKER = AddSpecialEffectTarget("Abilities\\Spells\\Other\\TalkToMe\\TalkToMe.mdl", god_angel, "overhead")
    Evil_Shopkeeper_Quest_1 = CreateQuestBJ(bj_QUESTTYPE_OPT_UNDISCOVERED, "The Evil Shopkeeper", "The greedy Evil Shopkeeper finally has a bounty on his head! After mercilessly selling stolen n' smuggled items at outrageous prices and double-crossing everyone that simply crossed his path he has finally got the people angry enough to want him dead. Kill him, and put his evil deeds to and end. But be warned! He is tricky.", "ReplaceableTextures\\CommandButtons\\BTNAcolyte.tga")
    Evil_Shopkeeper_Quest_2 = CreateQuestBJ(bj_QUESTTYPE_OPT_UNDISCOVERED, "The Omega P's Pick", "The Leaders of Team P must be stopped, destroy them and bring back both thier picks as proof to recive the ultimate pick of the Team P hordes.", "ReplaceableTextures\\CommandButtons\\BTNPeon.tga")
    Defeat_The_Horde_Quest  = CreateQuestBJ(bj_QUESTTYPE_OPT_UNDISCOVERED, "The Horde", "The Horde has spread and began to grow in numbers by the second.  They lie in wait, patiently waiting unitl their number are enough to take over the land.  Defeat them before they can organize a full scale attack and desimate the nations of your comrades.", "ReplaceableTextures\\CommandButtons\\BTNThrall.tga")

    -- the goddesses' keys
    do
        Key_Quest = CreateQuestBJ(bj_QUESTTYPE_OPT_UNDISCOVERED, "The Goddesses' Keys", "An angel looking figure stops you in your tracks after you defeated the god slayer, telling you to bring him three keys before he opens up a portal to the gods. One key is hidden in a cave, one is earned by protecting town, and one is held by a troll.", "ReplaceableTextures\\CommandButtons\\BTN3M3.blp")
        local keys = 0
        local collected_keys = {}
        local function collect_key(id, description)
            if collected_keys[id] then return end
            collected_keys[id] = true
            keys = keys + 1
            DisplayTextToForce(FORCE_PLAYING, "  - |cff808080" .. description .. "|r (" .. keys .. "/3)")
            StartSound(bj_questItemAcquiredSound)
        end

        ITEM_LOOKUP[FourCC('I040')] = function()
            collect_key(FourCC('I040'), 'Retrieve the Key of Redemption')
        end

        ITEM_LOOKUP[FourCC('I041')] = function()
            collect_key(FourCC('I041'), 'Retrieve the Key of Valor')
        end

        ITEM_LOOKUP[FourCC('I042')] = function()
            collect_key(FourCC('I042'), 'Retrieve the Key of Devotion')
        end

        NPCInteractions.add(FourCC('n0A1'), {key = 'goddess_keys', name = 'The Goddesses’ Keys', keep_open = true,
            icon = 'ReplaceableTextures\\CommandButtons\\BTN3M3.blp',
            detail = function() return 'Collected keys: ' .. keys .. '/3' end,
            run = function(pid)
                if IsQuestCompleted(Key_Quest) == false then
                    if (PlayerHasItemType(pid, FourCC('I04J')) or PlayerHasItemType(pid, FourCC('I0NJ')) or GetHeroLevel(Hero[pid]) >= 240) or keys == 3 then
                        DisplayTextToForce(FORCE_PLAYING, "|cffffcc00The portal to the gods has opened.|r")
                        QuestSetDiscovered(Key_Quest, true)
                        QuestSetCompleted(Key_Quest, true)
                        QuestMessageBJ(FORCE_PLAYING, bj_QUESTMESSAGE_UPDATED, "|cffffcc00QUEST COMPLETED:|r\nThe Goddesses' Keys")
                        DestroyEffect(GODS_QUEST_MARKER)
                        TimerQueue:callDelayed(1., OpenGodsPortal)
                    end
                    if IsQuestDiscovered(Key_Quest) == false then
                        DestroyEffect(GODS_QUEST_MARKER)
                        QuestSetDiscovered(Key_Quest, true)
                        QuestMessageBJ(FORCE_PLAYING, bj_QUESTMESSAGE_DISCOVERED, "|cff322ce1REQUIRED QUEST|r\nThe Goddesses' Keys\n   - Retrieve the three keys")
                    end
                end
            end})
    end

    -- the horde
    do
        local horde_complete

        register_quest_reward('I041')

        HORDE_QUEST_MARKER = AddSpecialEffectTarget("Abilities\\Spells\\Other\\TalkToMe\\TalkToMe.mdl", gg_unit_n02Q_0382, "overhead")

        local function kroresh_death()
            QuestMessageBJ(FORCE_PLAYING, bj_QUESTMESSAGE_COMPLETED, "|cffffcc00OPTIONAL QUEST COMPLETE|r\nThe Horde")
            QuestSetCompleted(Defeat_The_Horde_Quest, true)
            HORDE_QUEST_MARKER = AddSpecialEffectTarget("Abilities\\Spells\\Other\\TalkToMe\\TalkToMe.mdl", gg_unit_n02Q_0382, "overhead")
        end

        ---@return boolean
        local function is_orc()
            local uid = GetUnitTypeId(GetFilterUnit()) ---@type integer 

            return (UnitAlive(GetFilterUnit()) and (uid == FourCC('o01I') or uid == FourCC('o008')))
        end

        local function orc_death(killed)
            local uid = GetUnitTypeId(killed)
            --the horde
            if IsQuestDiscovered(Defeat_The_Horde_Quest) and IsQuestCompleted(Defeat_The_Horde_Quest) == false and (uid == FourCC('o01I') or uid == FourCC('o008')) then --Defeat the Horde
                local ug = CreateGroup()
                GroupEnumUnitsOfPlayer(ug, PLAYER_BOSS, Filter(is_orc))

                if BlzGroupGetSize(ug) == 0 and UnitAlive(kroresh) and GetUnitAbilityLevel(kroresh, ABIL_AVUL) > 0 then
                    UnitRemoveAbility(kroresh, ABIL_AVUL)
                    PingMinimap(14500., -15180., 3)
                    SetCinematicScene(GetUnitTypeId(kroresh), GetPlayerColor(PLAYER_BOSS), "Kroresh Foretooth", "You dare slaughter my men? Damn you!", 5, 4)
                    EVENT_ON_UNIT_DEATH:register_unit_action(kroresh, kroresh_death)
                end

                DestroyGroup(ug)
            end
        end

        local function spawn_orcs()
            if IsQuestCompleted(Defeat_The_Horde_Quest) == false and not CHAOS_MODE then
                local ug = CreateGroup()

                GroupEnumUnitsOfPlayer(ug, PLAYER_BOSS, Filter(is_orc))

                if GetUnitAbilityLevel(kroresh, ABIL_AVUL) > 0 and BlzGroupGetSize(ug) < 32 then
                    --bottom side
                    local u = CreateUnit(PLAYER_BOSS, FourCC('o01I'), 12687, -15414, 45)
                    IssuePointOrder(u, "patrol", 668, -2146)
                    EVENT_ON_UNIT_DEATH:register_unit_action(u, orc_death)
                    u = CreateUnit(PLAYER_BOSS, FourCC('o01I'), 12866, -15589, 45)
                    IssuePointOrder(u, "patrol", 668, -2146)
                    EVENT_ON_UNIT_DEATH:register_unit_action(u, orc_death)
                    u = CreateUnit(PLAYER_BOSS, FourCC('o01I'), 12539, -15589, 45)
                    IssuePointOrder(u, "patrol", 668, -2146)
                    EVENT_ON_UNIT_DEATH:register_unit_action(u, orc_death)
                    u = CreateUnit(PLAYER_BOSS, FourCC('o01I'), 12744, -15765, 45)
                    IssuePointOrder(u, "patrol", 668, -2146)
                    EVENT_ON_UNIT_DEATH:register_unit_action(u, orc_death)
                    --top side
                    u = CreateUnit(PLAYER_BOSS, FourCC('o01I'), 15048, -12603, 225)
                    IssuePointOrder(u, "patrol", 668, -2146)
                    EVENT_ON_UNIT_DEATH:register_unit_action(u, orc_death)
                    u = CreateUnit(PLAYER_BOSS, FourCC('o01I'), 15307, -12843, 225)
                    IssuePointOrder(u, "patrol", 668, -2146)
                    EVENT_ON_UNIT_DEATH:register_unit_action(u, orc_death)
                    u = CreateUnit(PLAYER_BOSS, FourCC('o01I'), 15299, -12355, 225)
                    IssuePointOrder(u, "patrol", 668, -2146)
                    EVENT_ON_UNIT_DEATH:register_unit_action(u, orc_death)
                    u = CreateUnit(PLAYER_BOSS, FourCC('o01I'), 15543, -12630, 225)
                    IssuePointOrder(u, "patrol", 668, -2146)
                    EVENT_ON_UNIT_DEATH:register_unit_action(u, orc_death)

                    if UnitAlive(kroresh) then
                        UnitAddAbility(kroresh, ABIL_AVUL)
                    end
                end

                DestroyGroup(ug)

                TimerQueue:callDelayed(30., spawn_orcs)
            end
        end

        NPCInteractions.add(FourCC('n02Q'), {key = 'horde_quest', name = 'The Horde', keep_open = true,
            icon = 'ReplaceableTextures\\CommandButtons\\BTNGrunt.blp',
            detail = function()
                return IsQuestCompleted(Defeat_The_Horde_Quest) and 'Claim the Key of Valor.'
                    or IsQuestDiscovered(Defeat_The_Horde_Quest) and 'Defeat the Orcs and Kroresh.' or 'Investigate the Horde.'
            end,
            available = function(pid)
                if horde_complete then return false, 'Completed.' end
                return GetHeroLevel(Hero[pid]) >= 100, '|cffff0000Level Requirement: |r100'
            end,
            run = function(pid)
                local p = Player(pid - 1)
                if GetUnitLevel(Hero[pid]) >= 100 then
                    if IsQuestDiscovered(Defeat_The_Horde_Quest) == false then
                        DestroyEffect(HORDE_QUEST_MARKER)
                        QuestSetDiscovered(Defeat_The_Horde_Quest, true)
                        QuestMessageBJ(FORCE_PLAYING, bj_QUESTMESSAGE_DISCOVERED, "|cff322ce1OPTIONAL QUEST|r\nThe Horde")
                        PingMinimap(12577, -15801, 4)
                        PingMinimap(15645, -12309, 4)

                        -- orc setup
                        SetUnitPosition(kroresh, 16100, -16050)
                        BlzSetUnitFacingEx(kroresh, 135.)
                        UnitAddAbility(kroresh, ABIL_AVUL)

                        spawn_orcs()
                    elseif IsQuestCompleted(Defeat_The_Horde_Quest) == false then
                        DisplayTextToPlayer(p, 0, 0, "Militia: The Orcs are still alive!")
                    elseif IsQuestCompleted(Defeat_The_Horde_Quest) == true and not horde_complete then
                        DisplayTextToPlayer(p, 0, 0, "Militia: As promised, the Key of Valor.")
                        PlayerAddItemById(pid, FourCC('I041'))
                        horde_complete = true
                        DestroyEffect(HORDE_QUEST_MARKER)
                    end
                else
                    DisplayTextToPlayer(p, 0, 0, "You must be level |cffffcc00" .. 100 .. "|r to begin this quest.")
                end
            end})
    end

    -- evil shopkeeper necklace quest
    do
        register_quest_reward('I03E')

        NPCInteractions.add(FourCC('n02S'), {key = 'shopkeeper_bounty', name = 'The Evil Shopkeeper', keep_open = true,
            icon = 'ReplaceableTextures\\CommandButtons\\BTNAcolyte.blp',
            detail = 'Bring back his Bloodstained Cloak.',
            available = function(pid) return GetHeroLevel(Hero[pid]) >= 50, '|cffff0000Level Requirement: |r50' end,
            run = function(pid)
                local p = Player(pid - 1)
                local itm
                if IsQuestDiscovered(Evil_Shopkeeper_Quest_1) == false then
                    if GetUnitLevel(Hero[pid]) >= 50 then
                        QuestSetDiscovered(Evil_Shopkeeper_Quest_1, true)
                        QuestMessageBJ(FORCE_PLAYING, bj_QUESTMESSAGE_DISCOVERED, "|cff322ce1OPTIONAL QUEST|r\nThe Evil Shopkeeper")
                    else
                        DisplayTextToPlayer(p, 0, 0, "You must be level |cffffcc00" .. 50 .. "|r to begin this quest.")
                    end
                else
                    itm = GetItemFromPlayer(pid, 'I045')

                    if itm then
                        itm:destroy()
                        PlayerAddItemById(pid, 'I03E')
                        QuestSetCompleted(Evil_Shopkeeper_Quest_1, true)
                        QuestMessageBJ(FORCE_PLAYING, bj_QUESTMESSAGE_COMPLETED, "|cffffcc00OPTIONAL QUEST COMPLETE|r\nThe Evil Shopkeeper")
                    end
                end
            end})
    end

    -- omega pick quest
    do
        register_quest_reward('I043')

        NPCInteractions.add(FourCC('n02S'), {key = 'omega_pick', name = 'Omega P’s Pick', keep_open = true,
            icon = 'ReplaceableTextures\\CommandButtons\\BTNGatherGold.blp',
            detail = 'Bring back both leaders’ picks.',
            available = function(pid) return GetHeroLevel(Hero[pid]) >= 75, '|cffff0000Level Requirement: |r75' end,
            run = function(pid)
                local p = Player(pid - 1)
                local itm
                if IsQuestDiscovered(Evil_Shopkeeper_Quest_2) == false then
                    if GetUnitLevel(Hero[pid]) >= 75 then
                        QuestSetDiscovered(Evil_Shopkeeper_Quest_2, true)
                        QuestMessageBJ(FORCE_PLAYING, bj_QUESTMESSAGE_DISCOVERED, "|cff322ce1OPTIONAL QUEST|r\nOmega P's Pick")
                    else
                        DisplayTextToPlayer(p, 0, 0, "You must be level |cffffcc00" .. 75 .. "|r to begin this quest.")
                    end
                else
                    itm = GetItemFromPlayer(pid, 'I02Y')
                    local itm2 = GetItemFromPlayer(pid, 'I02X')

                    if itm and itm2 then
                        itm:destroy()
                        itm2:destroy()
                        PlayerAddItemById(pid, 'I043')
                        QuestSetCompleted(Evil_Shopkeeper_Quest_2, true)
                        QuestMessageBJ(FORCE_PLAYING, bj_QUESTMESSAGE_COMPLETED, "|cffffcc00OPTIONAL QUEST COMPLETE|r\nOmega P's Pick")
                    end
                end
            end})
    end

    -- shopkeeper gossip
    do
        NPCInteractions.add(FourCC('n02S'), {key = 'shopkeeper_gossip', name = 'Where is your brother?', keep_open = true,
            icon = 'ReplaceableTextures\\CommandButtons\\BTNTalking2.blp',
            run = function()
                local x, y = GetUnitX(evilshopkeeper), GetUnitY(evilshopkeeper)
                local direction = {}

                if x > MAIN_MAP.maxX then -- in tavern
                    DisplayTextToForce(FORCE_PLAYING, "|cffffcc00Evil Shopkeeper's Brother:|r I don't know where he is.")
                else
                    if x < MAIN_MAP.centerX and y > MAIN_MAP.centerY then
                        direction[0] = "|cffffcc00North West|r"
                    elseif x > MAIN_MAP.centerX and y > MAIN_MAP.centerY then
                        direction[0] = "|cffffcc00North East|r"
                    elseif x < MAIN_MAP.centerX and y < MAIN_MAP.centerY then
                        direction[0] = "|cffffcc00South West|r"
                    else
                        direction[0] = "|cffffcc00South East|r"
                    end

                    direction[1] = "|cffffcc00Evil Shopkeeper's Brother:|r My brother is currently heading " .. direction[0] .. " to expand his business."
                    direction[2] = "|cffffcc00Evil Shopkeeper's Brother:|r I last heard that he was spotted traveling " .. direction[0] .. " to negotiate with some suppliers."
                    direction[3] = "|cffffcc00Evil Shopkeeper's Brother:|r My brother is rumored to have traveled " .. direction[0] .. " to seek new markets for his products."
                    direction[4] = "|cffffcc00Evil Shopkeeper's Brother:|r I haven't seen him for a while, but I suspect he might be up " .. direction[0] .. " hunting for rare items to sell."
                    direction[5] = "|cffffcc00Evil Shopkeeper's Brother:|r He is never in one place for too long. He's probably moved " .. direction[0] .. " by now."
                    direction[6] = "|cffffcc00Evil Shopkeeper's Brother:|r If I had to guess, I'd say he is currently located in the " .. direction[0] .. " part of the city."
                    direction[7] = "|cffffcc00Evil Shopkeeper's Brother:|r I'm not sure where he is, but he usually heads " .. direction[0] .. " when he wants to avoid trouble."
                    direction[8] = "|cffffcc00Evil Shopkeeper's Brother:|r I heard that my brother is hiding to the " .. direction[0] .. " of town."
                    direction[9] = "|cffffcc00Evil Shopkeeper's Brother:|r He often travels to the " .. direction[0] .. ", looking for new opportunities to make a profit."
                    direction[10] = "|cffffcc00Evil Shopkeeper's Brother:|r He is always on the move. He could be anywhere, but my guess is he's headed due " .. direction[0] .. "."

                    DisplayTextToForce(FORCE_PLAYING, direction[math.random(1, 10)])
                end

                if SHOPKEEPER_CALLBACK then
                    TimerQueue:disableCallback(SHOPKEEPER_CALLBACK)
                    SHOPKEEPER_CALLBACK = TimerQueue:callDelayed(420., MoveShopkeeper)
                    BlzStartUnitAbilityCooldown(evilshopkeeper, FourCC('A017'), 420.)
                end
            end})
    end

    -- headhunter
    do
        local NERUBIAN_QUEST = 'nerubian_bounty'
        local POLARBEAR_QUEST = 'polar_bear_bounty'

        local REWARDS = {
            --spider armors
            [NERUBIAN_QUEST] = {
                Head = FourCC('I01E'),
                Icon = 'ReplaceableTextures\\CommandButtons\\BTNnerubianSpiderLord.blp',
                Reward = {
                    FourCC('I0B8'),
                    FourCC('I0BA'),
                    FourCC('I0B4'),
                    FourCC('I0B6'),
                },
                Level = 15,
                XP = 2500,
            },
            --polar bear items
            [POLARBEAR_QUEST] = {
                Head = FourCC('I04A'),
                Icon = 'ReplaceableTextures\\CommandButtons\\BTNFrostBear.blp',
                Reward = {
                    FourCC('I0MC'),
                    FourCC('I0MD'),
                    FourCC('I0FB'),
                    FourCC('I05Q'),
                },
                Level = 25,
                XP = 5000,
            },
            --Hydra Head
            ['hydra_bounty'] = {
                Head = FourCC('I044'),
                Icon = 'ReplaceableTextures\\CommandButtons\\BTNGreenHydra.blp',
                Reward = FourCC('I0F8'),
                Level = 50,
                XP = 7500
            },
            --King of Ogres Head
            ['ogre_bounty'] = {
                Head = FourCC('I02M'),
                Icon = 'ReplaceableTextures\\CommandButtons\\BTNBerserk.tga',
                Reward = FourCC('I04C'),
                Level = 50,
                XP = 10000
            },
            --Yeti Head
            ['yeti_bounty'] = {
                Head = FourCC('I05R'),
                Icon = 'ReplaceableTextures\\CommandButtons\\BTNSasquatch.tga',
                Reward = FourCC('I03O'),
                Level = 60,
                XP = 10000
            },
        }

        for _, definition in pairs(REWARDS) do
            if type(definition.Reward) == "table" then
                for _, item_id in ipairs(definition.Reward) do
                    register_quest_reward(item_id)
                end
            else
                register_quest_reward(definition.Reward)
            end
        end

        local function reward_item()
            local pid   = GetPlayerId(GetTriggerPlayer()) + 1 ---@type integer 
            local dw    = DialogWindow[pid] ---@type DialogWindow 
            local index = dw:getClickedIndex(GetClickedButton()) ---@type integer 

            if index ~= -1 then
                PlayerAddItemById(pid, dw.data[index])

                dw:destroy()
            end

            return false
        end

        local function turn_in(pid, id)
            if REWARDS[id].Level <= GetHeroLevel(Hero[pid]) then
                local head = GetItemFromPlayer(pid, REWARDS[id].Head)

                if head then
                    head:destroy()

                    local reward = REWARDS[id].Reward

                    if type(reward) == "table" then
                        local dw = DialogWindow.create(pid, "Choose a reward", reward_item) ---@type DialogWindow
                        dw.cancellable = false

                        for _, v in ipairs(reward) do
                            if HasProficiency(pid, PROF[ItemData[v][ITEM_TYPE]]) then
                                dw:addButton(GetObjectName(v) .. " [" .. TYPE_NAME[ItemData[v][ITEM_TYPE]] .. "]", v)
                            end
                        end

                        dw:display()
                    else
                        PlayerAddItemById(pid, reward)
                    end

                    local XP = REWARDS[id].XP * Unit[Hero[pid]].xp_rate * 0.01
                    AwardXP(pid, XP)
                else
                    DisplayTextToPlayer(Player(pid - 1), 0, 0, "You do not have the head.")
                end
            else
                DisplayTextToPlayer(Player(pid - 1), 0, 0, "You must be level |cffffcc00" .. (REWARDS[id].Level) .. "|r to complete this quest.")
            end
        end

        local names = {nerubian_bounty = 'Nerubian Head', polar_bear_bounty = 'Polar Bear Head',
            hydra_bounty = 'Hydra Head', ogre_bounty = 'King of Ogres Head', yeti_bounty = 'Yeti Head'}
        for _, quest_id in ipairs({'nerubian_bounty', 'polar_bear_bounty', 'hydra_bounty', 'ogre_bounty', 'yeti_bounty'}) do
            local definition = REWARDS[quest_id]
            NPCInteractions.add(FourCC('h03A'), {key = quest_id, name = names[quest_id],
                icon = definition.Icon,
                detail = 'Turn in a head for a reward.',
                available = function(pid)
                    if GetHeroLevel(Hero[pid]) < definition.Level then return false, '|cffff0000Level Requirement: |r' .. definition.Level end
                    return GetItemFromPlayer(pid, definition.Head) ~= nil, 'Bring ' .. names[quest_id] .. '.'
                end,
                run = function(pid) turn_in(pid, quest_id) end})
        end

        -- item preload
        local nerub = REWARDS[NERUBIAN_QUEST].Reward ---@type table
        for i = 1, #nerub do
            ItemRuntime.create(nerub[i], 30000., 30000., 0.01)
        end

        local polarbear = REWARDS[POLARBEAR_QUEST].Reward ---@type table
        for i = 1, #polarbear do
            ItemRuntime.create(polarbear[i], 30000., 30000., 0.01)
        end
    end

    -- kill quests
    do
        local count = 0
        local KillQuest = {}
        local PRECHAOS, CHAOS = 0, 1
        KillQuest[PRECHAOS] = {}
        KillQuest[CHAOS] = {}

        local function target_level(kq)
            if kq.contribution_count == 0 then return 0. end
            return kq.mob_level_total / kq.contribution_count
        end

        local function contribution_quality(kq)
            if kq.contribution_count == 0 then return 1. end
            return kq.quality_total / kq.contribution_count
        end

        local function notify_quest(kq, replaced_text_tag)
            RewardNotifications.quest(kq.id, kq.name, kq.count, kq.goal,
                kq.status, kq.min, target_level(kq), contribution_quality(kq),
                replaced_text_tag)
        end

        local function complete_kill_quest(kq)
            if kq.status ~= "COMPLETE" then return false end

            -- Claim the shared completion before distributing rewards so two
            -- simultaneous item/callback paths cannot award it twice.
            kq.status = "TURNING_IN"
            local min, goal = kq.min, kq.goal
            local target = target_level(kq)
            local minimum_reward_level = math.max(min, target - LEECH_CONSTANT)
            local shared_quality = contribution_quality(kq)
            local recipient_weight = 0.
            local user = User.first

            while user do
                local profile = Profile[user.id]
                local hero = Hero[user.id]
                if profile and profile.playing and hero
                    and GetHeroLevel(hero) >= minimum_reward_level then
                    recipient_weight = recipient_weight
                        + RewardNotifications.questLevelMultiplier(GetHeroLevel(hero), target)
                end
                user = user.next
            end

            local divisor = 0.5 + recipient_weight * 0.5
            user = User.first
            while user do
                local profile = Profile[user.id]
                local hero = Hero[user.id]
                if profile and profile.playing and hero
                    and GetHeroLevel(hero) >= minimum_reward_level then
                    local reward_multiplier = shared_quality
                        * RewardNotifications.questLevelMultiplier(GetHeroLevel(hero), target)
                    DisplayTimedTextToPlayer(user.player, 0, 0, 10,
                        "|c00c0c0c0" .. kq.name .. " quest completed!|r"
                            .. (reward_multiplier < 0.995
                                and " |cffffcc00(" .. math.floor(reward_multiplier * 100. + 0.5)
                                    .. "% reward)|r" or ""))
                    AwardGold(user.id,
                        kq.gold_value * 0.5 * reward_multiplier / divisor, true)
                    local xp = math.floor(kq.xp_value * Unit[hero].xp_rate * 0.01
                        * KILL_QUEST_XP_SHARE * reward_multiplier / divisor)
                    AwardXP(user.id, xp)
                end
                user = user.next
            end

            kq.status = "IN_PROGRESS"
            kq.count = 0
            kq.goal = math.min(goal + 3, 100)
            kq.mob_level_total = 0.
            kq.quality_total = 0.
            kq.contribution_count = 0
            kq.gold_value = 0.
            kq.xp_value = 0.
            notify_quest(kq)

            -- Increase max spawns based on the last unit killed until the
            -- maximum goal is reached.
            if kq.goal < 100 and ModuloInteger(kq.goal, 2) == 0 then
                if OverworldCreeps.spawn(kq.last) then
                    DisplayTimedTextToForce(FORCE_PLAYING, 20.,
                        "An additional " .. GetObjectName(kq.last) .. " has spawned in the area.")
                end
            end
            return true
        end

        local function kill_quest_handler(pid, kq)
            local p = Player(pid - 1)
            local min = kq.min ---@type integer
            local goal = kq.goal ---@type integer

            if GetUnitLevel(Hero[pid]) < min then
                DisplayTimedTextToPlayer(p, 0,0, 10, "You must be level |cffffcc00" .. (min) .. "|r to begin this quest.")
            -- progress
            elseif kq.status == "IN_PROGRESS" then
                DisplayTimedTextToPlayer(p, 0,0, 10, "Killed " .. (kq.count) .. "/" .. (goal) .. " " .. kq.name)
                PingMinimap(GetRectCenterX(kq.region), GetRectCenterY(kq.region), 3)
            -- start quest
            elseif kq.status == "NOT_STARTED" then
                kq.status = "IN_PROGRESS"
                notify_quest(kq)
                DisplayTimedTextToPlayer(p, 0, 0, 10, "|cffffcc00QUEST:|r Kill " .. (goal) .. " " .. kq.name .. " for a reward.")
                PingMinimap(GetRectCenterX(kq.region), GetRectCenterY(kq.region), 5)
            -- completion
            elseif kq.status == "COMPLETE" then
                complete_kill_quest(kq)
            end
        end

        local function setup_kill_quest(id, key, goal, min, name, region, chaos, flavor)
            KillQuest[chaos][count] = id
            local requirement = '|cffff0000Level Requirement: |r' .. min
            local kq = {
                id = id,
                goal = goal,
                min = min,
                name = name,
                region = region,
                count = 0,
                status = "NOT_STARTED",
                mob_level_total = 0.,
                quality_total = 0.,
                contribution_count = 0,
                gold_value = 0.,
                xp_value = 0.,
            }

            count = count + 1
            KillQuest[id] = kq
            local npc = chaos == CHAOS and 'h009' or (key == 'hunt_devourers' and 'h03A' or 'h036')
            NPCInteractions.add(FourCC(npc), {key = key, keep_open = true,
                icon = function() return BlzGetAbilityIcon(id) end,
                detail = function() return requirement .. '\n' .. flavor .. '\nKill ' .. kq.goal .. ' ' .. name .. '.' end,
                name = function()
                    local prefix = kq.status == 'NOT_STARTED' and 'Hunt: ' or kq.status == 'COMPLETE' and 'Claim: ' or ''
                    return prefix .. name .. (kq.status == 'IN_PROGRESS' and (' (' .. kq.count .. '/' .. kq.goal .. ')') or '')
                end,
                available = function(pid) return GetHeroLevel(Hero[pid]) >= min, requirement end,
                run = function(pid) kill_quest_handler(pid, kq) end})
        end

        setup_kill_quest(FourCC('n0tb'), 'hunt_trolls', 15, 1, "Trolls", gg_rct_Troll_Demon_1, PRECHAOS,
            "Kill some trolls to the south to train yourself for stronger foes. Slay them and return to the Huntsman for your reward. Kills required increases each time the quest is completed.")
        setup_kill_quest(FourCC('n0ts'), 'hunt_tuskarr', 20, 3, "Tuskarr", gg_rct_Tuskar_Horror_1, PRECHAOS,
            "Tuskarrs are settled to the north of town. Slay some of them and return to the Huntsman for your reward. Kills required increases each time the quest is completed.")
        setup_kill_quest(FourCC('n0ss'), 'hunt_spiders', 20, 5, "Spiders", gg_rct_Spider_Horror_3, PRECHAOS,
            "There are some aggressive giant spiders to the south-east of town. Slay some of them and return to the Huntsman for your reward. Kills required increases each time the quest is completed.")
        setup_kill_quest(FourCC('n0uw'), 'hunt_ursae', 25, 8, "Ursae", gg_rct_Ursa_Abyssal_2, PRECHAOS,
            "Ursa have a huge chunk of territory to the north of town, and are a threat to villagers. Slay some of them and return to the Huntsman for your reward. Kills required increases each time the quest is completed.")
        setup_kill_quest(FourCC('n0dm'), 'hunt_bears', 20, 12, "Polar Bears & Mammoths", gg_rct_Bear_2, PRECHAOS,
            "Polar Bears have overrun the plains to the northeast of town. Slay some of them and return to the Huntsman for your reward. Kills required increases each time the quest is completed.")
        setup_kill_quest(FourCC('n01G'), 'hunt_taurens', 25, 20, "Taurens & Ogres", gg_rct_OgreTauren_Void_5, PRECHAOS,
            "Taurens and Ogres are a threat in the woods to the southwest of town. Slay some of them and return to the Huntsman for your reward. Kills required increases each time the quest is completed.")
        setup_kill_quest(FourCC('n0ud'), 'hunt_unbroken', 25, 29, "Unbroken", gg_rct_Unbroken_Dimensional_2, PRECHAOS,
            "Unbroken creatures plague the lands to the northeast. Slay some of them and return to the Huntsman for your reward. Kills required increases each time the quest is completed.")
        setup_kill_quest(FourCC('n0hs'), 'hunt_hellspawn', 20, 44, "Hellspawn", gg_rct_Hell_4, PRECHAOS,
            "Hellhounds sometimes attack travelers that wander too far into northwest. Slay some of them and return to the Huntsman for your reward. Kills required increases each time the quest is completed.")
        setup_kill_quest(FourCC('n024'), 'hunt_centaurs', 20, 56, "Centaurs", gg_rct_Centaur_Nightmare_5, PRECHAOS,
            "Centaurs are causing havoc in the forest southwest. Slay some of them and return to the Huntsman for your reward. Kills required increases each time the quest is completed.")
        setup_kill_quest(FourCC('n01M'), 'hunt_magnataurs', 20, 70, "Magnataurs", gg_rct_Magnataur_Despair_1, PRECHAOS,
            "Magnataur Destroyers rule over the cold desolate hills of the east and they attack anyone on sight. Slay some of them and return to the Huntsman for your reward. Kills required increases each time the quest is completed.")
        setup_kill_quest(FourCC('n02P'), 'hunt_dragons', 20, 92, "Dragons", gg_rct_Dragon_Astral_8, PRECHAOS,
            "Frost Dragons and Drakes are nesting in a valley in northeast. Slay some of them and return to the Huntsman for your reward. Kills required increases each time the quest is completed.")
        setup_kill_quest(FourCC('n02L'), 'hunt_devourers', 20, 110, "Devourers", gg_rct_Devourer_entry, PRECHAOS,
            "The most dangerous beasts of Medea are feared even by the gods, and dwell deep within a cave in the southwest.. Slay some of them and return to the Huntsman for your reward. Kills required increases each time the quest is completed.")
        count = 0
        setup_kill_quest(FourCC('n034'), 'hunt_demons', 20, 166, "Demons", gg_rct_Troll_Demon_1, CHAOS,
            "There are some demons creating mayhem to the east of town. Slay some of them and return to the Huntsman for your reward. Kills required increases each time the quest is completed.")
        setup_kill_quest(FourCC('n03A'), 'hunt_horrors', 20, 190, "Horror Beasts", gg_rct_Tuskar_Horror_1, CHAOS,
            "Beasts of Horror are threatening the town from the north. Slay some of them and return to the Huntsman for your reward. Kills required increases each time the quest is completed.")
        setup_kill_quest(FourCC('n03F'), 'hunt_despairs', 20, 210, "Despairs", gg_rct_Magnataur_Despair_1, CHAOS,
            "Bringers of Despair are assembling on the eastern hills. Slay some of them and return to the Huntsman for your reward. Kills required increases each time the quest is completed.")
        setup_kill_quest(FourCC('n08N'), 'hunt_abyssals', 20, 229, "Abyssals", gg_rct_Ursa_Abyssal_2, CHAOS,
            "Abyssal Naga have established their territory northwest. Slay some of them and return to the Huntsman for your reward. Kills required increases each time the quest is completed.")
        setup_kill_quest(FourCC('n031'), 'hunt_voids', 20, 250, "Voids", gg_rct_OgreTauren_Void_5, CHAOS,
            "Voidlings have run over the forest to the southwest. Slay some of them and return to the Huntsman for your reward. Kills required increases each time the quest is completed.")
        setup_kill_quest(FourCC('n020'), 'hunt_nightmares', 20, 270, "Nightmares", gg_rct_Centaur_Nightmare_5, CHAOS,
            "Nightmarish creatures have overrun the depths of the forest to the southwest. Slay some of them and return to the Huntsman for your reward. Kills required increases each time the quest is completed.")
        setup_kill_quest(FourCC('n03D'), 'hunt_chaos_hellspawn', 20, 290, "Hellspawn", gg_rct_Hell_4, CHAOS,
            "Hell is pouring monsters into our world from the northwest. Slay some of them and return to the Huntsman for your reward. Kills required increases each time the quest is completed.")
        setup_kill_quest(FourCC('n03J'), 'hunt_existences', 30, 310, "Existences", gg_rct_Devourer_entry, CHAOS,
            "Dwelling in a cave to the southwest are dangerous entities of Existence. Slay some of them and return to the Huntsman for your reward. Kills required increases each time the quest is completed.")
        setup_kill_quest(FourCC('n03M'), 'hunt_astrals', 20, 330, "Astrals", gg_rct_Dragon_Astral_8, CHAOS,
            "Astral beings roam the valley to the northeast. Slay some of them and return to the Huntsman for your reward. Kills required increases each time the quest is completed.")
        setup_kill_quest(FourCC('n026'), 'hunt_dimensionals', 20, 350, "Dimensionals", gg_rct_Unbroken_Dimensional_2, CHAOS,
            "Fearsome opponents from another dimension have infilitrated our world. Slay some of them and return to the Huntsman for your reward. Kills required increases each time the quest is completed.")
        setup_kill_quest(FourCC('n0EC'), 'hunt_eclipse', 20, 390, "Eclipse Ravagers", gg_rct_Eclipse_Reach, CHAOS,
            "Hunt Eclipse Ravagers in the Eclipse Reach and return to the Huntsman.")

        local function on_death(pid, killed, killer)
            local uid      = GetUnitTypeId(killed)
            local unitType = GetType(uid)
            local kpid     = GetPlayerId(GetOwningPlayer(killer)) + 1
            local kq       = KillQuest[unitType]
            local killer_hero = Hero[kpid]

            if unitType > 0 and kq and kq.status == "IN_PROGRESS" and killer_hero then
                local mob_level = math.max(1, math.min(MAX_LEVEL, GetUnitLevel(killed)))
                local killer_level = GetHeroLevel(killer_hero)
                local quality = RewardNotifications.questLevelMultiplier(killer_level, mob_level)

                kq.count = kq.count + 1
                kq.mob_level_total = kq.mob_level_total + mob_level
                kq.quality_total = kq.quality_total + quality
                kq.contribution_count = kq.contribution_count + 1
                kq.gold_value = kq.gold_value + GOLD_TABLE[mob_level]
                kq.xp_value = kq.xp_value + EXPERIENCE_TABLE[mob_level]
                notify_quest(kq, true)

                if kq.count >= kq.goal then
                    kq.status = "COMPLETE"
                    kq.last = uid
                    notify_quest(kq)
                    local minimum_reward_level = math.max(kq.min,
                        target_level(kq) - LEECH_CONSTANT)
                    if Perks.hasEligibleActiveOwner("huntsmans_favor", minimum_reward_level) then
                        DisplayTimedTextToForce(FORCE_PLAYING, 12,
                            kq.name .. " quest completed and was turned in by Huntsman's Favor.")
                        complete_kill_quest(kq)
                    else
                        DisplayTimedTextToForce(FORCE_PLAYING, 12,
                            kq.name .. " quest completed, talk to the Huntsman for your reward.")
                    end
                end
            end
        end

        EVENT_ON_DEATH:register_action(CREEP_ID, on_death)
    end

    -- F9 info
    CreateQuestBJ(bj_QUESTTYPE_REQ_DISCOVERED, "|c008000ffNevermore|r", [[The Nevermore Series is developed by: Mayday & lcm.

Thanks to previous contributors:
Waugriff
darkchaos
Hotwer
afis
CanFight]], "ReplaceableTextures\\CommandButtons\\BTNTheCaptain.blp")
    CreateQuestBJ(bj_QUESTTYPE_REQ_DISCOVERED, "|c00ff0000Beta Testers|r", [[Special thanks to the Nevermore Beta Testers:
|cff0b6623Kristian
Bud-Bus-|r
|cff7c0a02Ash
Sagmariasus
AruAzif
Orion
AgentCody
Anna Kendrick
Charles Barkley's Tulpa
Peacee'
ReefyPuffs
Saken
Samaki1000
Triggis
Maiev|r]], "ReplaceableTextures\\CommandButtons\\BTNJaina.blp")

    CreateQuestBJ(bj_QUESTTYPE_REQ_DISCOVERED, "Commands", [[-info (displays information submenu)
-new (offers the optional tutorial)
-new profile / -newprofile (starts a new profile)
-hotkeys (changes custom key bindings)
-stats # (displays hero stats)
-cam # (L to lock, i.e. -cam 3000L)
-zm (L to lock, i.e. -zml will set your camera to 2500, locked distance)
-lock (locks camera distance)
-unlock (unlock camera distance so that it can be reset by scroll wheel)
-roll (rolls a number 1-100 for an item)
-suicide (kills your hero if you get stuck)
-clear (clears text on screen)
-pf (proficiencies)
-save (saves your character, this game uses a codeless save system)
-load (loads your profile/heroes to be selected from in your current game)
-autosave (automatically saves your hero every 30 minutes)
-savetime (time until you can save again)
-restime (time until you can recharge your ankh again)
-st (show time until next save)
-hints (enables hint messages)
-nohints (disables hint messages)
-color # (changes your player color)
-unstuck (uhh)
-tome (displays how many tomes can be bought)]]
, "ReplaceableTextures\\PassiveButtons\\PASBTNStatUp.blp")

    CreateQuestBJ(bj_QUESTTYPE_REQ_DISCOVERED, "Colors", [[1 |c00FF0303Red|r
2 |c000042FFBlue|r
3 |c001CE6B9Teal|r
4 |c00540081Purple|r
5 |c00FFFC01Yellow|r
6 |c00fEBA0EOrange|r
7 |c0020C000Green|r
8 |c00E55BB0Pink|r
9 |c00959697Gray|r
10 |c007EBFF1Light Blue|r
11 |c00106246Dark Green|r
12 |c004E2A04Brown|r
13 |cff9B0000Maroon|r
14 |cff0000C3Navy|r
15 |cff00EAFFTurquoise|r
16 |cffBE00FEViolet|r
17 |cffEBCD87Wheat|r
18 |cffF8A48BPeach|r
19 |cffBFFF80Mint|r
20 |cffDCB9EBLavender|r
21 |cff282828Coal|r
22 |cffEBF0FFSnow|r
23 |cff00781EEmerald|r
24 |cffA46F33Peanut|r
25 Black]], "ReplaceableTextures\\PassiveButtons\\PASBTNScatterRockets.blp")
end, Debug and Debug.getLine())
