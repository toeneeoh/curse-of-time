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
        guide = CreateUnit(Player(PLAYER_NEUTRAL_PASSIVE), FourCC('hrif'),
            dungeon.queue_x, dungeon.queue_y, 270.)
        BlzSetUnitName(guide, 'Delver Bram')
        SetUnitAcquireRange(guide, 0.)
        BlzSetUnitWeaponBooleanField(guide, UNIT_WEAPON_BF_ATTACKS_ENABLED, 0, false)
        UnitAddAbility(guide, ABIL_AVUL)
        SetUnitInvulnerable(guide, true)
        NPCInteractions.bind(guide, {{
            key = 'assemble_scarab', name = 'Scarab Tunnels',
            level_requirement = dungeon.level,
            icon = 'ReplaceableTextures\\CommandButtons\\BTNCarrionScarabs.blp',
            detail = 'Follow the expedition lantern through poisonous darkness and defeat the Scarab King.\n'
                .. 'Enemies take 10 percentage points less damage per player, up to 60%. '
                .. 'Each additional player adds 200,000 attack damage to tunnel enemies and broodlings, '
                .. 'and 20% of the King\'s base attack damage.\n'
                .. 'Nearby eligible heroes join. All players must be ready before starting.',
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
