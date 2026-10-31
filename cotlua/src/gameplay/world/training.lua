-- Training choices are Lua state on each trainer, with no inventory dummy items.
OnInit.final('Training', function(Require)
    Require('MainMap')
    Require('Events')
    Require('NPCInteractions')
    Require('Units')

    local choices, current = {[0] = {}, [1] = {}}, {[0] = 1, [1] = 1}
    local index = 0
    while UnitData[index] do
        local id = UnitData[index]
        local mode = UnitData[id].mode
        if choices[mode] then choices[mode][#choices[mode] + 1] = id end
        index = index + 1
    end
    local regions = {[0] = gg_rct_PrechaosTrainingSpawn, [1] = gg_rct_ChaosTrainingSpawn}
    local function inArena(pid, mode)
        return RectContainsCoords(regions[mode], GetUnitX(Hero[pid]), GetUnitY(Hero[pid]))
    end
    local function on_death(killed, killer)
        RewardXPGold(killed, killer)
        TimerQueue:callDelayed(3., RemoveUnit, killed)
    end
    for mode = 0, 1 do
        local flag = mode
        local trainer = CreateUnit(Player(PLAYER_NEUTRAL_PASSIVE), FourCC('h001'), flag == 0 and 26205. or 29415., 252., 270.)
        local function selected() return choices[flag][current[flag]] end
        local function available(pid) return inArena(pid, flag), 'Enter the training arena first.' end
        NPCInteractions.bind(trainer, {
            {key = 'train_spawn', keep_open = true,
                name = function() return 'Train: ' .. GetObjectName(selected()) end,
                icon = function() return BlzGetAbilityIcon(selected()) end,
                available = available,
                run = function()
                    local r = regions[flag]
                    local u = CreateUnit(PLAYER_CREEP, selected(), GetRandomReal(GetRectMinX(r), GetRectMaxX(r)),
                        GetRandomReal(GetRectMinY(r), GetRectMaxY(r)), GetRandomReal(0, 359))
                    EVENT_ON_UNIT_DEATH:register_unit_action(u, on_death)
                end},
            {key = 'train_previous', name = 'Previous Enemy', keep_open = true,
                icon = 'ReplaceableTextures\\CommandButtons\\BTNCycleLeft.blp',
                available = function(pid) return inArena(pid, flag) and current[flag] > 1, 'First enemy in this tier.' end,
                run = function() current[flag] = current[flag] - 1 end},
            {key = 'train_next', name = 'Next Enemy', keep_open = true,
                icon = 'ReplaceableTextures\\CommandButtons\\BTNCycleRight.blp',
                available = function(pid) return inArena(pid, flag) and current[flag] < #choices[flag], 'Last enemy in this tier.' end,
                run = function() current[flag] = current[flag] + 1 end},
            {key = 'train_exit', name = 'Leave Training', available = available,
                icon = 'ReplaceableTextures\\CommandButtons\\BTNCancel.blp',
                run = function(pid)
                    local group = CreateGroup()
                    GroupEnumUnitsInRect(group, regions[flag], Condition(ishostile))
                    if not FirstOfGroup(group) then
                        MoveHero(pid, GetRectCenterX(gg_rct_Training_Exit), GetRectCenterY(gg_rct_Training_Exit))
                        reselect(Hero[pid])
                    else DisplayTextToPlayer(Player(pid - 1), 0, 0, 'You must kill all enemies before leaving!') end
                    DestroyGroup(group)
                end},
        })
    end
    NPCInteractions.add(FourCC('H03B'), {key = 'enter_training', name = 'Training Arena',
        icon = 'ReplaceableTextures\\CommandButtons\\BTNHoldPosition.blp',
        available = function(pid)
            return RectContainsCoords(MAIN_MAP.rect, GetUnitX(Hero[pid]), GetUnitY(Hero[pid])), 'Return to the overworld first.'
        end,
        run = function(pid)
            local region = GetHeroLevel(Hero[pid]) < 160 and gg_rct_PrechaosTraining_Vision or gg_rct_ChaosTraining_Vision
            MoveHero(pid, GetRandomReal(GetRectMinX(region), GetRectMaxX(region)), GetRandomReal(GetRectMinY(region), GetRectMaxY(region)))
            reselect(Hero[pid])
        end})
end, Debug and Debug.getLine())
