-- The expedition guide uses the shared NPC menu and existing dungeon ready check.
OnInit.final('ScarabEntranceShop', function(Require)
    Require('ScarabDungeon')
    Require('NPCInteractions')
    local dungeon = DUNGEON_SCARAB
    ScarabEntrance = {}
    local guide
    function ScarabEntrance.activate()
        if not CHAOS_MODE then return end
        if guide then return guide end
        -- Campaign Medivh replaces the former Marketplace placeholder.
        guide = CreateUnit(Player(PLAYER_NEUTRAL_PASSIVE), FourCC('nmed'),
            dungeon.queue_x, dungeon.queue_y, 270.)
        BlzSetUnitName(guide, 'Scarab Expedition')
        UnitAddAbility(guide, ABIL_AVUL)
        NPCInteractions.bind(guide, {{
            key = 'assemble_scarab', name = 'Scarab Tunnels',
            level_requirement = dungeon.level,
            icon = 'ReplaceableTextures\\CommandButtons\\BTNCarrionScarabs.blp',
            detail = 'Assemble an expedition.',
            available = function(pid)
                if not CHAOS_MODE or CHAOS_LOADING then return false, 'Requires Chaos.' end
                if not dungeon:isEligible(pid) then return false, 'Move closer to the entrance.' end
                if dungeon.started then return false, 'In progress.' end
                return dungeon:canStart()
            end,
            run = function(pid)
                local ok, reason = dungeon:queue(pid)
                if not ok then DisplayTextToPlayer(Player(pid - 1), 0, 0, reason or 'Dungeon unavailable.') end
            end,
        }}, 750.)
        return guide
    end
    if CHAOS_MODE and not CHAOS_LOADING then ScarabEntrance.activate() end
end, Debug and Debug.getLine())
