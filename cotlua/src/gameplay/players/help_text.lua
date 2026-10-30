OnInit.global("HelpText", function()
    INFO_STRING = {
        [0] = "Use -help <topic> or -info <number>.\nTopics: respawns (1), bosses (2), town (3), hardcore (4), perks (5), proficiency (6), save (7), stats (8), inventory (9), waypoints (10), factions (11), arenas (12), sockets (13).\nUse -commands for the command list.",
        "Overworld enemies attempt to respawn 20 seconds after death. Respawns wait while a player hero or unit is within 800 range.",
        "Boss respawns offer Normal, Hard and Impossible. Hard doubles base health/attack scaling and spell damage. Impossible doubles Hard's health/attack scaling again and strengthens existing skills. Hero bosses respawn after 10 minutes; non-hero bosses after 5 minutes.",
        "Town protects heroes from roaming enemies and returns intruders to their spawn. Town services include stash storage, allocation resets and merchants.",
        "Hardcore death without resurrection ends that character's current session. Hardcore saves have a 30-minute cooldown and require the church when saving manually. A verified save starts the cooldown; a failed save does not. Hardcore characters earn six Perk Points per milestone, compared with four in Softcore.",
        "Perk Points come from character milestones and apply across the profile. Connected nodes provide offensive, defensive, party and Legacy bonuses. The early Legacy automation node enables stat allocation by ratio.",
        "Items show proficiency requirements. Heroes lacking the required proficiency receive 75% of most item stats. Use -pf to view your hero's proficiencies.",
        "Use -save and wait for Save verified before leaving. In a fresh game, use -load to choose a character. -st shows the save cooldown; -autosave toggles automatic saving. Backups are under CustomMapData/CoT Nevermore/BACKUP. Older public characters require migration confirmation; beta saves cannot be imported.",
        "The attribute icon opens stat allocation. Each point adds one base stat. Levels grant eight points early, with larger awards after 100, totaling 24,980 at level 500. Buy additional points at the Magic Merchant. Bulk allocation and town resets are available; resetting costs 100 gold per level.",
        "Inventory includes equipment, two potion slots and a backpack. Drag to move or swap items. Personal stash storage is available in town and saves with the character. Nearby ground drops form an item bundle at eight items; open it to inspect and take the contents.",
        "Walk into a discovered waypoint to open its destinations and walk out to close it. Teleport arrivals stay closed until you walk out and enter again. Discoveries last for this game. Expedition Waystones create a replaceable, destructible waypoint usable by allied backpack Teleport.",
        "Factions unlock in Chaos. Join a faction for contracts, rank rewards, shops and events. Click your active contract to abandon it with confirmation and choose another current offer. Paid rerolls change the offers; completed rotations unlock on the next refresh. Changing faction has a ten-minute cooldown.",
        "Use -dungeon for dungeon readiness and -ready to mark yourself ready near an entrance. Every nearby participant must be ready. The Colosseum awards Honor; Infinite Struggle checkpoints can secure reward progress. The PvP merchant offers FFA and two duel arenas; EXIT leaves FFA or forfeits a duel.",
        "In Chaos, the Evil Shopkeeper sells fixed single-stat gems for 50 Platinum and 5 Crystals; enemies can drop gems with one or two rolled properties. Gems require level 175. The Anvil sells Basic Chisels for 15 Platinum and Advanced Chisels for 100 Crystals. Basic inserts into an empty item; Advanced allows up to three sockets. Each insertion consumes one chisel. Removing a gem intact costs 10 Platinum and 5 Crystals. Refinement locks one chosen property; rolls may improve or worsen. Prices start at 25 Platinum and 3 Crystals, rising with attempts; two-stat jewels cost double. Purchased gems cannot be refined.",
    }
    local topics = {respawns=1, bosses=2, town=3, hardcore=4, perks=5, proficiency=6,
        save=7, stats=8, inventory=9, waypoints=10, factions=11, arenas=12, sockets=13}
    function GetHelpText(topic)
        if topic == nil then return INFO_STRING[0] end
        local index = tonumber(topic) or (type(topic) == 'string' and topics[topic:lower()])
        if type(index) == 'number' and index % 1 == 0 and INFO_STRING[index] then return INFO_STRING[index] end
        return 'Unknown help topic.\n' .. INFO_STRING[0]
    end
    COMMAND_HELP = "Characters: -save, -load, -repick, -new profile, -tutorial, -autosave, -st\nInformation: -help <topic>, -info <number>, -stats [player], -pf, -tome, -restime\nParty: -dungeon, -ready, -roll, -votekick\nControls: -hotkeys, -cam <zoom>, -lock, -unlock, -zml, -unstuck, -clear, -hints\nCurrency: -p converts one platinum coin into gold."
end, Debug and Debug.getLine())
