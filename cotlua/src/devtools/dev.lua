--[[
    dev.lua

    A library used for debugging and testing.
]] OnInit.final("Dev", function(Require)
    Require('HeroDefinitions')
    Require('BossSchema')
    DEV_ENABLED = true
    SAVE_CHANNEL = 2
    MAP_NAME = "CoT Nevermore BETA"
    EXTRA_DEBUG = false
    BUDDHA_MODE = {} ---@type boolean[]
    DEBUG_COUNT = 0
    WEATHER_OVERRIDE = 0

    local BOOST_OFF = false

    Require('GameStatus')
    GAME_STATE = (GAME_STATE == 0) and 2 or GAME_STATE -- keep game state as replay if replay

    Require('TimerQueue')
    Require('Variables')
    Require('Items')
    Require('LootService')
    Require('ItemHelpers')
    Require('RuntimeItemDefinitions')
    Require('PotionService')
    Require('CooldownAcceleration')
    Require('Perks')
    Require('FactionMining')
    Require('MiningMaterials')
    Require('FactionEvents')
    Require('FactionConsumables')
    Require('AshenVanguard')
    Require('BalanceHarness')
    Require('ScarabCrawl')
    Require('ScarabKitPreview')
    Require('ScarabBoss')
    Require('ScarabLayout')
    Require('ScarabDungeon')
    Require('DevInventoryLoadout')
    Require('DevRuntimeLog')
    local pack, find, lower = string.pack, string.find, string.lower
    local searchable = {} ---@type boolean[]
    local dev_cmds, wipe_item_stats, find_item, event_setup

    -- Outdoor camera anchors from the town and Spell View smoke routes.
    local test_scenes = {
        town = {x = -690., y = -238.},
        huntsman = {x = 657.75, y = -158.17},
        mystic = {x = 592.76, y = 705.56},
        anvil = {x = 679., y = 3296.},
    }

    local function valid_test_token(token)
        return token and #token <= 24 and token:match("^[%w_-]+$") ~= nil
    end

    local scarab_checks = {
        {key = 'lantern', title = 'Lantern and poison', steps = {
            'Use -novision, then -scarab start 42 on a living hero.',
            'Once you arrive, use -lamp off. Check for the darkness warning and increasing damage each second.',
            'Use -scarab visibility to check the poison rate (2% up to 10% max health/sec).',
            'Use -lamp on. Damage should stop and the poison should reset. Clean up with -scarab stop.',
        }},
        {key = 'party', title = 'Party split and bearer handoff', steps = {
            'Use -novision, then start a two-player expedition through the guide (see -scarab test 5).',
            'Check the overhead marker and Expedition Lantern buff (+25% damage taken, 300 movement speed).',
            'Select the other hero nearby and click Pass Lantern. Check that the buff transfers and the previous bearer regains their speed.',
            'Try passing from across the room or to a nonmember.',
            'Split up within the chamber. Check that the bearer waits at a passage while an ally is away.',
            'Gather at the same passage. The bearer leads the whole party into the next chamber.',
            'Regroup to clear the poison. On a disposable hero, check that bearer death passes the lantern automatically.',
        }},
        {key = 'rooms', title = 'Seed, doors, and encounter persistence', steps = {
            'Use -novision, then -scarab start 42. Check bends and dead ends for exposed terrain beyond the black backdrop.',
            'Wait just inside a passage on arrival. New packs should be further in and should start engaging after you advance.',
            'Explore several chambers. Use -scarab visibility for the junction count. Packs should be spread out in larger caverns.',
            'Walk through a passage, defeat a pack, then leave and revisit the chamber.',
            'Check that defeated enemies stay gone. Use -scarab status for the seed, progress, and approach.',
            'Check that the Slam and Acid Pool warnings show textured circles. Move the lantern and check that the flask lands at the spot first marked.',
            'Use -scarab stop, then start seed 42 again after pathing restores. Compare entrances and forks.',
            'Stop and start without a seed. Use -scarab status to check that the new run rolled a seed.',
        }},
        {key = 'boss', title = 'Scarab King practice', steps = {
            'From outside an expedition, use -scarabboss enter, then -scarabboss fight.',
            'Check the slam warning. Dodge behind the King or outside the marked cone.',
            'Watch the brood waves. Up to six spawn per wave, with at most twelve alive.',
            'Use -scarabboss status for the fight state and -scarabboss stop to reset. Use the full run to test rewards.',
        }},
        {key = 'expedition', title = 'Full expedition, rewards, and exit', steps = {
            'On a test hero, use -enterchaos and wait. Use -scarab build on Assassin, or select your hero and use -lvl 450.',
            'Use -scarab guide to reach the expedition.',
            'Try attacking Delver Bram. He should take no damage. Select him, choose Scarab Tunnels, and ready up.',
            'Check that everyone must be ready to start, and that the crawl has no objective panel or exit button.',
            'Clear the approach and gather the party. Choose Enter Nest, then Challenge Scarab.',
            'Check the flask, milestone and shared drops. Leave a drop behind and check for it at the guide.',
            'After victory, use Exit. Repeat with full carried slots to check the bound flask at the guide.',
        }},
    }
    local function show_scarab_checks(player, topic)
        local lines = {'|cffffcc00Scarab test checklist|r'}
        for index, check in ipairs(scarab_checks) do
            if topic == check.key or topic == tostring(index) then
                DisplayTimedTextToPlayer(player, 0., 0., 30.,
                    '|cffffcc00' .. check.title .. '|r\n' .. table.concat(check.steps, '\n'))
                return
            end
            lines[#lines + 1] = index .. '. ' .. check.title .. '   (-scarab test ' .. index .. ')'
        end
        if topic then lines[#lines + 1] = 'Unknown test. Pick a number from the list.' end
        lines[#lines + 1] = 'More commands: -scarab tools'
        DisplayTimedTextToPlayer(player, 0., 0., 25., table.concat(lines, '\n'))
    end

    local function go_to_scarab_guide(player, pid)
        local hero = Hero[pid]
        if not hero or not UnitAlive(hero) or IsUnitPaused(hero) then
            return 'Enter the world on a living hero first.'
        end
        if Unit[hero].busy then return 'Leave the current encounter before moving to the guide.' end
        local dungeon = DUNGEON_SCARAB
        local available, reason = dungeon:canStart()
        if not available then return reason end
        local x, y = dungeon.queue_x, dungeon.queue_y - 180.
        MoveHero(pid, x, y)
        local backpack = Backpack[pid]
        if backpack then
            SetUnitXBounded(backpack, x)
            SetUnitYBounded(backpack, y)
        end
        PanCameraToTimedForPlayer(player, x, dungeon.queue_y, 0.)
        return 'Select Delver Bram and choose Scarab Tunnels.'
    end

    local help_table = {
        ["nocd"] = "Toggles spell and item cooldowns off",
        ["cd"] = "Toggles spell and item cooldowns on",
        ["nocost"] = "Toggles spell and item mana costs off",
        ["cost"] = "Toggles spell and item mana costs on",
        ["sight"] = "Sets your hero's sight radius to #. usage: -sight [0-1800]",
        ["dummycount"] = "Prints the number of dummies in the dummy pool",
        ["vision"] = "Reveals the whole map",
        ["novision"] = "Reenables fog of war",
        ["sp"] = "Set the amount of platinum you have to #. usage: -sp [#]",
        ["sc"] = "Set the amount of crystals you have to #. usage: -sc [#]",
        ["sh"] = "Set the amount of honor you have to #. usage: -sh [#]",
        ["perks"] = "Set the temporary Perk Point total to #. usage: -perks [#]",
        ["rewardmetrics"] = "Print reward HUD counters, or reset them with -rewardmetrics reset.",
        ["levelmetrics"] = "Print level-up timing stages, or reset them with -levelmetrics reset.",
        ["teststate"] = "Log a read-only snapshot of your hero and selection. Usage: -teststate [unique token]",
        ["testscene"] = "Frame a smoke test location. Usage: -testscene town|huntsman|mystic|anvil|hellfire <token> [near]. The near option moves your hero; Hellfire is camera only.",
        ["balance"] = "Balance tools: -balance items, -balance start [seconds] [label], -balance stop, -balance snapshot [label], or -balance equip [average|perfect] [six rawcodes].",
        ["sf"] = "Set the amount of faction points you have to #. usage: -sf [#]",
        ["factionrep"] = "Set the active faction's lifetime Faction Points to #. usage: -factionrep [#]",
        ["leavefaction"] = "Immediately leave your active faction while preserving its progress.",
        ["mining"] = "Spawn a common, rich, or rare deposit beside your hero. usage: -mining [common|rich|rare]",
        ["minerals"] = "Give each mining material for recipe testing. usage: -minerals [amount]",
        ["factionevent"] = "Immediately start the next hourly faction event.",
        ["momentum"] = "Add lobby Faction Momentum to your active faction. usage: -momentum [#]",
        ["bounty"] = "Give yourself a Vanguard Bounty consumable.",
        ["potion"] = "Spawn potion test drops. usage: -potion [all|legendary|chaos|donor|prefixes|suffixes|corrosive|voltaic|overflow|...]",
        ["invtest"] = "Populate free slots with a save/load test loadout: equipped/socketed items, partially charged and empty items, backpack stacks, four stash rows and unsaveable tickets. usage: -invtest",
        ["lvl"] = "Set the selected hero's level to #. usage: -lvl [1-500]",
        ["str"] = "Set the selected hero's strength to #. usage: -str [#]",
        ["agi"] = "Set the selected hero's agility to #. usage: -agi [#]",
        ["int"] = "Set the selected hero's intelligence to #. usage: -int [#]",
        ["statusresist"] = "Set the selected unit's Status Resistance percentage. usage: -statusresist [0-75]",
        ["accel"] = "Accelerate the selected unit's cooldowns. usage: -accel [seconds per second] [duration]",
        ["g"] = "Set the amount of gold you have to #. usage: -g [#]",
        ["day"] = "Set the time of day to morning.",
        ["night"] = "Set the time of day to midnight.",
        ["si"] = "Search for an item by name. usage: -si [Azazoth]",
        ["gi"] = "Give the selected unit an item by id #. usage: -gi [#]",
        ["hero"] = "Spawns an allied hero with player id # and hero type #. usage: -hero [#] [#]. Potentially buggy",
        ["enterchaos"] = "Triggers the transition into chaos",
        ["shopkeeper"] = "Pings the location of the evil shopkeeper",
        ["setweather"] = "Randomly changes the weather with no second argument or changes it to id #. usage: -setweather [#]",
        ["noborders"] = "Allows you to view the entire map",
        ["bossrespawn"] = "Toggles 5 second boss respawn time on/off",
        ["heal"] = "Fully restores the health and mana of the selected unit.",
        ["hp"] = "Sets the maximum health of the selected unit. usage: -hp [#]",
        ["armor"] = "Sets the armor of the selected unit. usage: -armor [#]",
        ["armortype"] = "Sets the armor type of the selected unit. usage: -armortype [0-7]",
        ["boost"] = "Toggles the spellboost +/-10% variance on/off",
        ["hurt"] = "Damages the selected unit by a percent #. usage: hurt [1-100]",
        ["buddha"] = "Prevents your hero from dying",
        ["tp"] = "Teleports the selected unit to your cursor's position.",
        ["dmg"] = "Sets the base damage of the selected unit to #. usage: -dmg [#]",

        ["shadowstep"] = "Forces legion / death knight to cast shadow step / death march.",

        ["anim"] = "Plays the animation of the selected unit by id #. usage: -anim [#] (usually 0-10, depends on number of animations)",

        ["itemlevel"] = "Sets the level of the item in your hero's first slot to #. usage: -itemlevel [#]",
        ["maxlevel"] = "Sets the level of the item in your hero's first slot to its maximum.",
        ["itemset"] = "Sets the formula of the item in your hero's first slot. usage: -itemset [tier 1][damage 5|10=2>2%150@2][spellboost*5]. see -help syntax for more item formula info.",
        ["itemformula"] = "Prints the current formula of the item in your hero's first slot.",
        ["restock"] = "Moves the evil shopkeeper to a random location and refreshes his stock.",

        ["syntax"] = [[[tier #] - tier name (0-24)|n[req #] - level requirement
[upg #] - max number of item upgrades for enhancer
[type #] - proficiency (0-all, 1-plate, 2-fullplate, 3-leather, 4-cloth, 5-shield, 6-heavy, 7-sword, 8-dagger, 9-bow, 10-staff)
[limit #] - multiple item restriction (1 - can only have one, 2+ special error messages)
[cost #] - upgrade item price
other keywords: armor, str, agi, int, regen, damage, spellboost, cd (crit damage), cc (crit chance), health, mana, dr, mr, ms, evasion, bat, gold, statusresist

modifiers:
* - stat is fixed per level // for stuff like spellboost and damage resist that has linear scaling
| - value range
= - flat scaling per level
> - flat scaling per rarity
% - percent scaling per level (default is 100%) // this one is ignorable
@ - unlocks at specified level
# - ability id"]],
        ["go"] = "Lazy command to pick a hero quickly"
    }

    local function BUDDHA(target, source, amount) amount.value = 0. end

    local function NOCOST(source)
        if not Unit[source].nomanaregen then
            SetUnitState(source, UNIT_STATE_MANA,
                         GetUnitState(source, UNIT_STATE_MAX_MANA))
        end
    end

    local function reset_cd(source) UnitResetCooldown(source) end

    local function NOCD(source) TimerQueue:callDelayed(0.1, reset_cd, source) end

    -- Six legal, non-conflicting level-400 pieces for a solo Vampire baseline.
    -- The build favors dagger damage, sustain, and mobility without relying on
    -- the legacy level-400 divine items that predate the current item formulas.
    local vampire_colosseum_loadout = {
        FourCC('I0CI'), -- Dimensional Set Dagger
        FourCC('I0BE'), -- Azazoth's Doom Dagger
        FourCC('I0BK'), -- Azazoth's Leather Armor
        FourCC('I0OB'), -- Torture Jewel
        FourCC('I04E'), -- Thanatos's Wings
        FourCC('I0MR') -- Thanatos's Boots of Rift Walking
    }

    local function grant_vampire_colosseum_loadout(pid)
        local hero = Hero[pid]

        if not hero or GetUnitTypeId(hero) ~= HERO_VAMPIRE then
            DisplayTextToPlayer(Player(pid - 1), 0., 0.,
                                "Select Vampire before using -test; no test items were created.")
            return
        end

        local equipped = 0
        for _, item_id in ipairs(vampire_colosseum_loadout) do
            local itm = ItemRuntime.create(item_id, GetUnitX(hero),
                                           GetUnitY(hero))
            local max_level = ItemData[item_id][ITEM_UPGRADE_MAX]

            if max_level > 0 then itm:lvl(max_level) end

            PlayerAddItem(pid, itm)
            if itm.equipped then equipped = equipped + 1 end
        end

        DisplayTextToPlayer(Player(pid - 1), 0., 0.,
                            "Vampire Colosseum loadout equipped: " .. equipped ..
                                "/6 items.")
    end

    local boost_mt = {
        __index = function(tbl, key)
            return (1. + Unit[Hero[key]].spellboost)
        end,
        __newindex = function() end
    }

    -- lookup table
    dev_cmds = {
        ["nocd"] = function(p, pid, args)
            if EVENT_ON_ORDER:register_unit_action(Hero[pid], NOCD) then
                DisplayTextToPlayer(Player(pid - 1), 0, 0, "No cd enabled")
            else
                EVENT_ON_ORDER:unregister_unit_action(Hero[pid], NOCD)
                DisplayTextToPlayer(Player(pid - 1), 0, 0, "No cd disabled")
            end

            if EVENT_ON_ORDER:register_unit_action(Backpack[pid], NOCD) then
            else
                EVENT_ON_ORDER:unregister_unit_action(Backpack[pid], NOCD)
            end
        end,
        ["nocost"] = function(p, pid, args)
            if EVENT_ON_ORDER:register_unit_action(Hero[pid], NOCOST) then
                DisplayTextToPlayer(Player(pid - 1), 0, 0, "No cost enabled")
            else
                EVENT_ON_ORDER:unregister_unit_action(Hero[pid], NOCOST)
                DisplayTextToPlayer(Player(pid - 1), 0, 0, "No cost disabled")
            end
        end,
        ["statusresist"] = function(p, pid, args)
            local target = PLAYER_SELECTED_UNIT[pid] or Hero[pid]
            local data = target and Unit[target] or nil
            if not data then return end

            data.status_resist_flat = math.max(0., S2R(args[2] or "0"))
            DisplayTextToPlayer(p, 0., 0., "Status Resistance: " ..
                                    RealToString(data.status_resist * 100.) ..
                                    "%")
        end,
        ["accel"] = function(p, pid, args)
            local target = PLAYER_SELECTED_UNIT[pid] or Hero[pid]
            local rate = math.max(0., S2R(args[2] or "2"))
            local duration = math.max(0., S2R(args[3] or "6"))
            if not target or not CooldownAcceleration.apply(target, rate,
                                                             duration) then
                return
            end

            DisplayTextToPlayer(p, 0., 0., "Cooldown Acceleration: +" ..
                                    RealToString(rate) .. " sec/sec for " ..
                                    RealToString(duration) .. " seconds")
        end,
        ["sight"] = function(p, pid, args)
            local r = 400.

            if args[2] then r = S2I(args[2]) end

            BlzSetUnitRealField(Hero[pid], UNIT_RF_SIGHT_RADIUS, r)
        end,
        ["dummycount"] = function(p, pid, args) print(DUMMY_COUNT) end,
        ["vision"] = function(p, pid, args)
            FogMaskEnable(false)
            FogEnable(false)
        end,
        ["novision"] = function(p, pid, args)
            FogMaskEnable(true)
            FogEnable(true)
        end,
        ["sp"] = function(p, pid, args)
            SetCurrency(pid, PLATINUM, S2I(args[2]))
        end,
        ["sc"] = function(p, pid, args)
            SetCurrency(pid, CRYSTAL, S2I(args[2]))
        end,
        ["sh"] = function(p, pid, args) Honor.setTotal(pid, S2I(args[2])) end,
        ["perks"] = function(p, pid, args)
            local amount = math.max(0, S2I(args[2]))
            Perks.setDevPoints(pid, amount)
            DisplayTextToPlayer(p, 0., 0.,
                                "Temporary Perk Point total: " .. amount)
        end,
        ["rewardmetrics"] = function(p, pid, args)
            local metrics = RuntimeMetrics.rewards
            if args[2] == "reset" then
                for key in pairs(metrics) do metrics[key] = 0 end
                DisplayTextToPlayer(p, 0., 0., "Reward metrics reset.")
                return
            end
            DisplayTextToPlayer(p, 0., 0.,
                                "Reward metrics: gold=" .. metrics.gold_events ..
                                    " xp=" .. metrics.xp_events .. " quests=" ..
                                    metrics.quest_updates .. " hud flushes=" ..
                                    metrics.hud_flushes .. " text tags removed=" ..
                                    metrics.world_text_tags_removed ..
                                    " currency writes saved=" ..
                                    metrics.currency_writes_saved ..
                                    " XP refreshes saved=" ..
                                    metrics.xp_rate_refreshes_saved)
        end,
        ["levelmetrics"] = function(p, pid, args)
            local metrics = RuntimeMetrics.leveling
            if args[2] == "reset" then
                for key, value in pairs(metrics) do
                    metrics[key] = type(value) == "number" and 0 or value
                end
                DisplayTextToPlayer(p, 0., 0., "Level metrics reset.")
                return
            end
            local divisor = math.max(1, metrics.events)
            local award_divisor = math.max(1, metrics.leveling_awards)
            DisplayTextToPlayer(p, 0., 0., string.format(
                                    "Level metrics: events=%d avg=%.2fms max=%.2fms | XP level awards=%d avg=%.2fms max=%.2fms",
                                    metrics.events,
                                    metrics.total_time / divisor * 1000.,
                                    metrics.max_time * 1000.,
                                    metrics.leveling_awards,
                                    metrics.leveling_award_time / award_divisor *
                                        1000.,
                                    metrics.max_leveling_award_time * 1000.))
            DisplayTextToPlayer(p, 0., 0., string.format(
                                    "Stages avg: hero event %.2fms, backpack %.2fms, items %.2fms, stat sync %.2fms, stat event %.2fms, finish %.2fms",
                                    metrics.hero_event_time / divisor * 1000.,
                                    metrics.backpack_time / divisor * 1000.,
                                    metrics.item_time / divisor * 1000.,
                                    metrics.stat_sync_time / divisor * 1000.,
                                    metrics.stat_event_time / divisor * 1000.,
                                    metrics.finish_time / divisor * 1000.))
        end,
        ["sf"] = function(p, pid, args)
            SetCurrency(pid, FACTION, S2I(args[2]))
        end,
        ["factionrep"] = function(p, pid, args)
            local faction = Faction.getFaction(pid)
            if faction then
                Faction.setReputation(pid, faction.id, S2I(args[2]))
            else
                DisplayTextToPlayer(p, 0., 0., "Join a faction first.")
            end
        end,
        ["mining"] = function(p, pid, args)
            local kind = args[2] or "common"
            local hero = Hero[pid]
            if not FactionMining.spawn(kind, GetUnitX(hero) + 250.,
                                       GetUnitY(hero)) then
                DisplayTextToPlayer(p, 0., 0.,
                                    "Unable to spawn deposit. Check its placeholder rawcode.")
            end
        end,
        ["factionevent"] = function(p, pid)
            if not FactionEvents.startNow(pid) then
                DisplayTextToPlayer(p, 0., 0.,
                                    "Unable to start the faction event.")
            end
        end,
        ["leavefaction"] = function(p, pid)
            if Faction.leaveForTesting(pid) then
                DisplayTextToPlayer(p, 0., 0.,
                                    "You left your faction. Its progress was preserved.")
            else
                DisplayTextToPlayer(p, 0., 0., "You are not in a faction.")
            end
        end,
        ["minerals"] = function(_p, pid, args)
            local amount = math.max(1, args[2] and S2I(args[2]) or 25)
            MiningMaterials.grant(pid, MiningMaterials.IRONSTONE, amount)
            MiningMaterials.grant(pid, MiningMaterials.PRISMATIC_ORE, amount)
            MiningMaterials.grant(pid, MiningMaterials.FORGOTTEN_CRYSTAL,
                                  amount)
        end,
        ["momentum"] = function(p, pid, args)
            local faction = Faction.getFaction(pid)
            if not faction or not Faction.addMomentum(
                faction.id, S2I(args[2]) or 0) then
                DisplayTextToPlayer(p, 0., 0.,
                                    "Your active faction has no project yet.")
            end
        end,
        ["bounty"] = function(p, pid)
            if not FactionConsumables.create(
                FactionConsumables.VANGUARD_BOUNTY_KEY, pid) then
                DisplayTextToPlayer(p, 0., 0.,
                                    "Unable to create a Vanguard Bounty.")
            end
        end,
        ["potion"] = function(p, pid, args)
            local choice = lower(args[2] or "all")
            local hero = Hero[pid]
            local x, y = GetUnitX(hero), GetUnitY(hero)
            local keys = PotionService.getChaosDonorKeys()

            local function spawn(key, offset)
                return PotionService.create(key, x + 150. + 90. * offset,
                                            y, 600.)
            end

            if choice == "legendary" then
                spawn(PotionService.LEGENDARY_CHAOS_KEY, 0)
            elseif choice == "chaos" then
                spawn(PotionService.CHAOS_FLASK_KEY, 0)
            elseif choice == "donor" then
                PotionService.createChaosDonor(x + 150., y, 600.)
            elseif choice == "prefixes" or choice == "suffixes" then
                local kind = choice == "prefixes" and "prefix" or "suffix"
                for index, key in ipairs(
                    PotionService.getChaosDonorKeys(kind)) do
                    spawn(key, index - 1)
                end
            elseif choice == "all" then
                local catalog = {
                    PotionService.GREATER_HEALTH_KEY,
                    PotionService.GREATER_MANA_KEY,
                    PotionService.SUPERIOR_HEALTH_KEY,
                    PotionService.SUPERIOR_MANA_KEY,
                    PotionService.GRAND_HEALTH_KEY,
                    PotionService.GRAND_MANA_KEY,
                    PotionService.STONEBLOOD_KEY,
                    PotionService.TEMPEST_KEY,
                    PotionService.HUNTERS_KEY,
                    PotionService.LEGENDARY_CHAOS_KEY,
                    PotionService.CHAOS_FLASK_KEY
                }
                for _, key in ipairs(keys) do catalog[#catalog + 1] = key end
                for index, key in ipairs(catalog) do spawn(key, index - 1) end
            else
                local found
                for _, key in ipairs(keys) do
                    if key:find(choice, 1, true) then
                        found = spawn(key, 0)
                        break
                    end
                end
                if not found then
                    DisplayTextToPlayer(p, 0., 0., help_table.potion)
                end
            end
        end,
        ["lvl"] = function(p, pid, args)
            if GetHeroLevel(PLAYER_SELECTED_UNIT[pid]) > S2I(args[2]) then
                UnitStripHeroLevel(PLAYER_SELECTED_UNIT[pid], GetHeroLevel(
                                       PLAYER_SELECTED_UNIT[pid]) - S2I(args[2]))
            else
                SetHeroLevel(PLAYER_SELECTED_UNIT[pid], S2I(args[2]), false)
            end
            ExperienceControl(pid)
        end,
        ["lamp"] = function(p, pid, args)
            local action = string.lower(args[2] or 'toggle')
            if action ~= 'on' and action ~= 'off' and action ~= 'toggle' then
                DisplayTextToPlayer(p, 0, 0, 'Use -lamp [on|off].'); return
            end
            local enabled
            if action ~= 'toggle' then enabled = action == 'on' end
            local _, text
            if ScarabKitPreview.containsPlayer(pid) then _, text = ScarabKitPreview.setLamp(pid, enabled)
            else _, text = ScarabCrawl.setLamp(pid, enabled) end
            DisplayTextToPlayer(p, 0, 0, text)
        end,
        ["scarab"] = function(p, pid, args)
            local action = string.lower(args[2] or "help")
            if action == 'help' or action == 'test' then
                show_scarab_checks(p, args[3] and string.lower(args[3]))
                return
            end
            local success, text
            local seed
            if action == 'start' or action == 'graph' or action == 'kitseed' or action == 'kitfloors' then
                seed = args[3] and tonumber(args[3])
                if args[3] and (not seed or seed ~= seed or math.abs(seed) >= 2147483647 or seed % 1 ~= 0) then
                    DisplayTextToPlayer(p, 0, 0, "Scarab seed must be an integer between -2147483646 and 2147483646.")
                    return
                end
                if action ~= 'start' then seed = seed or 1 end
            end
            if action == 'guide' then
                text = go_to_scarab_guide(p, pid)
            elseif action == 'build' then
                success, text = BalanceHarness.equipAssassin(pid)
            elseif action == 'tools' then
                text = table.concat({
                    'Crawl: -scarab start [seed] (random by default), status, visibility, n/e/s/w, leave, stop, graph [seed], encounters on/off.',
                    'Light: -lamp on/off. Staging: -scarab ready. Public run: -scarab guide after entering Chaos.',
                    'Assassin benchmark: -scarab build. Leave space in the backpack for existing gear.',
                    'Cave-kit preview: -scarab kit [scale] [lift], kitseed [seed] [rooms], kitfloors [seed] [floors].',
                    'Preview travel: -scarab descend [hole], n/e/s/w, kitstatus, kitleave, kitstop. Boss controls: -scarabboss.',
                }, '\n')
            elseif action == "encounters" then
                local mode = string.lower(args[3] or '')
                if mode ~= 'on' and mode ~= 'off' then
                    DisplayTextToPlayer(p, 0, 0, "Use -scarab encounters [on|off] before starting a run.")
                    return
                end
                success, text = ScarabCrawl.setEncounters(mode == 'on')
            elseif action == "kit" then success, text = ScarabKitPreview.enter(pid,tonumber(args[3]),tonumber(args[4]))
            elseif action == "kitseed" then
                if args[4] and not tonumber(args[4]) then text = 'Room count must be a number.'
                else success, text = ScarabKitPreview.enterSeeded(pid,seed,tonumber(args[4])) end
            elseif action == "kitfloors" then
                if args[4] and not tonumber(args[4]) then text = 'Floor count must be a number.'
                else success, text = ScarabKitPreview.enterFloors(pid,seed,tonumber(args[4])) end
            elseif action == "descend" then success, text = ScarabKitPreview.travel(pid,args[3] or '1')
            elseif action == "kitleave" then ScarabKitPreview.leave(pid); text = 'Left the cave-kit preview.'
            elseif action == "kitstop" then ScarabKitPreview.stop(); text = 'Cave-kit preview stopped; restoring pathing.'
            elseif action == "kitstatus" then text = ScarabKitPreview.status()
            elseif action == "ready" then success, text = ScarabCrawl.setPrepared(true)
            elseif action == "start" then
                success, text = ScarabCrawl.enter(pid, seed)
                if success and (not IsFogEnabled() or not IsFogMaskEnabled()) then
                    DisplayTextToPlayer(p, 0., 0., '[Dev] Fog is off. Use -novision to verify tunnel visibility.')
                end
            elseif action == "leave" then ScarabCrawl.leave(pid); text = "Left the Scarab crawl."
            elseif action == "stop" then ScarabCrawl.stop(); text = "Scarab crawl stopped; restoring pathing."
            elseif action == "status" then text = ScarabCrawl.status()
            elseif action == "visibility" then text = ScarabCrawl.visibility(pid)
            elseif action == "graph" then
                local graph = ScarabLayout.generate(seed)
                text = "Scarab seed " .. seed .. ": " .. #graph.rooms .. " connected logical chambers."
            elseif action == "n" or action == "e" or action == "s" or action == "w" then
                if ScarabKitPreview.containsPlayer(pid) then success, text = ScarabKitPreview.travel(pid,action)
                else success, text = ScarabCrawl.travel(pid, action) end
            else show_scarab_checks(p, action); return end
            if text then DisplayTextToPlayer(p, 0, 0, text) end
        end,
        ["scarabboss"] = function(p, pid, args)
            local action = string.lower(args[2] or 'help')
            local success, text
            if action == 'enter' then success, text = ScarabBoss.enter(pid)
            elseif action == 'fight' then success, text = ScarabBoss.fight(pid)
            elseif action == 'anim' then success, text = ScarabBoss.previewAnimation(pid, string.lower(args[3] or ''))
            elseif action == 'leave' then ScarabBoss.leave(pid); text = 'Left the Scarab arena.'
            elseif action == 'stop' then ScarabBoss.stop(); text = 'Scarab boss prototype stopped.'
            elseif action == 'status' then text = ScarabBoss.status()
            else text = 'Use -scarabboss enter / fight / status / leave / stop, or -scarabboss anim [name] while staged. Development encounter; no rewards.' end
            DisplayTextToPlayer(p, 0, 0, text)
        end,
        ["str"] = function(p, pid, args)
            Unit[PLAYER_SELECTED_UNIT[pid]].str = S2I(args[2])
        end,
        ["agi"] = function(p, pid, args)
            Unit[PLAYER_SELECTED_UNIT[pid]].agi = S2I(args[2])
        end,
        ["int"] = function(p, pid, args)
            Unit[PLAYER_SELECTED_UNIT[pid]].int = S2I(args[2])
        end,
        ["g"] = function(p, pid, args)
            SetCurrency(pid, GOLD, S2I(args[2]))
        end,
        ["day"] = function(p, pid, args) SetTimeOfDay(5.95) end,
        ["night"] = function(p, pid, args) SetTimeOfDay(18.01) end,
        ["si"] = function(p, pid, args)
            local search = ""

            for i = 2, #args do search = search .. args[i] .. " " end
            search = search:gsub("%s+$", "")

            find_item(search, pid)
        end,
        ["gi"] = function(p, pid, args)
            if args[2] then
                local itm = ItemRuntime.create(FourCC(args[2]),
                                               GetUnitX(Hero[pid]),
                                               GetUnitY(Hero[pid]))
                local min_lvl = IMaxBJ(0,
                                       ItemData[FourCC(args[2])][ITEM_UPGRADE_MAX] -
                                           ITEM_MAX_LEVEL_VARIANCE)
                itm:lvl(min_lvl)
                PlayerAddItem(pid, itm)
            end
        end,
        ["hero"] = function(p, pid, args)
            local id = S2I(args[2])
            local type = S2I(args[3])

            if id <= PLAYER_CAP and GetPlayerSlotState(Player(id - 1)) ~=
                PLAYER_SLOT_STATE_PLAYING and type and type ~= 0 then
                if not User[id - 1] then User.create(id - 1) end

                if not Profile[id] then
                    Profile[id] = Profile.create(id)
                    event_setup(id)
                else
                    PlayerCleanup(id)
                end

                SelectHero(id, SAVE_UNIT_TYPE[type])
            end
        end,
        ["sharecontrol"] = function(p, pid, args)
            SetPlayerAlliance(Player(S2I(args[2]) - 1), p,
                              ALLIANCE_SHARED_CONTROL, true)
        end,
        ["enterchaos"] = function(p, pid, args)
            OpenGodsPortal()
            BeginChaos()
        end,
        ["settime"] = function(p, pid, args)
            Profile[pid].hero.time = S2I(args[2])
        end,
        ["punchingbags"] = function(p, pid, args)
            local max = S2I(args[2])

            for i = 0, S2I(args[2]) do
                local r = bj_PI * 2 * i / max
                CreateUnit(PLAYER_CREEP, FourCC('h02D'),
                           GetUnitX(Hero[pid]) + math.cos(r) * 30 * i / max,
                           GetUnitY(Hero[pid]) + math.sin(r) * 30 * i / max,
                           270.)
            end
        end,
        ["shopkeeper"] = function(p, pid, args)
            PingMinimap(GetUnitX(evilshopkeeper), GetUnitY(evilshopkeeper), 3)
        end,
        ["setweather"] = function(p, pid, args)
            local w = (args[2] and S2I(args[2])) or 0

            WEATHER_OVERRIDE = w
            WEATHER_PERIODIC()
        end,

        ["getrate"] = function(p, pid, args)
            local rate = args[2]

            if rate then
                rate = FourCC(rate)

                for i = 1, ItemDrops[rate][100] do
                    print(ItemDrops[rate][i .. "%"])
                end
            end
        end,
        ["noborders"] = function(p, pid, args)
            if GetLocalPlayer() == p then
                SetCameraField(CAMERA_FIELD_ROTATION, 90., 0)
                SetCameraBounds(WorldBounds.minX, WorldBounds.minY,
                                WorldBounds.minX, WorldBounds.maxY,
                                WorldBounds.maxX, WorldBounds.maxY,
                                WorldBounds.maxX, WorldBounds.minY)
            end
            SetMinimapTexture(pid, "war3mapImported\\minimap_noborders.dds")
        end,
        ["bossrespawn"] = function(p, pid, args)
            args[2] = args[2] or 5

            BOSS_RESPAWN_TIME = args[2]
            print("Boss respawn time set to " .. args[2] .. " seconds")
        end,
        ["pause"] = function(p, pid, args) PauseUnit(Hero[pid], true) end,
        ["unpause"] = function(p, pid, args) PauseUnit(Hero[pid], false) end,
        ["setfirestorm"] = function(p, pid, args)
            firestormRate = S2I(args[2])
        end,
        ["horde"] = function(p, pid, args)
            for _ = 0, 39 do
                CreateUnit(PLAYER_CREEP, FourCC('n07R'), GetUnitX(Hero[pid]),
                           GetUnitY(Hero[pid]), GetRandomReal(0, 359))
            end
        end,
        ["kill"] = function(p, pid, args)
            DamageTarget(Hero[pid], PLAYER_SELECTED_UNIT[pid],
                         BlzGetUnitMaxHP(PLAYER_SELECTED_UNIT[pid]) * 2.,
                         ATTACK_TYPE_NORMAL, PURE, "Kill")
        end,
        ["ally"] = function(p, pid, args)
            CreateUnit(p, FourCC(args[2]), GetUnitX(Hero[pid]),
                       GetUnitY(Hero[pid]) - 300., GetRandomReal(0, 359))
        end,
        ["setowner"] = function(p, pid, args)
            SetUnitOwner(PLAYER_SELECTED_UNIT[pid], Player(S2I(args[2])), true)
        end,
        ["enemy"] = function(p, pid, args)
            CreateUnit(PLAYER_CREEP, FourCC(args[2]), GetUnitX(Hero[pid]),
                       GetUnitY(Hero[pid]) - 300., GetRandomReal(0, 359))
        end,
        ["donation"] = function(p, pid, args)
            print("weather rate: " .. R2S(donation))
        end,
        ["help"] = function(p, pid, args)
            if args[2] == 'scarab' then show_scarab_checks(p); return end
            local text = ""

            if help_table[args[2]] then
                text = help_table[args[2]]
            else
                for key, _ in pairs(dev_cmds) do
                    text = text .. "-" .. key .. " "
                end
            end

            DisplayTextToPlayer(p, 0, text:len() ^ 0.05 - 0.8, text)
        end,
        ["killall"] = function(p, pid, args)
            local ug = CreateGroup()

            GroupEnumUnitsInRect(ug, WorldBounds.rect, nil)

            for target in each(ug) do KillUnit(target) end

            DestroyGroup(ug)
        end,
        ["print"] = function(p, pid, args) print(StringHash(args[2])) end,
        ["printc"] = function(p, pid, args) print(FourCC(args[2])) end,
        ["testscene"] = function(p, pid, args)
            local name, token, mode = args[2], args[3], args[4]
            local scene = test_scenes[name]
            if (not scene and name ~= 'hellfire') or not valid_test_token(token)
                or (mode and (mode ~= 'near' or name == 'hellfire')) or args[5] then
                DisplayTextToPlayer(p, 0., 0., help_table.testscene)
                return
            end

            for slot = 0, PLAYER_CAP - 1 do
                local player = Player(slot)
                if player ~= p and GetPlayerController(player) == MAP_CONTROL_USER
                    and GetPlayerSlotState(player) == PLAYER_SLOT_STATE_PLAYING then
                    DisplayTextToPlayer(p, 0., 0., 'Use -testscene in a solo development game.')
                    return
                end
            end

            local hero = Hero[pid]
            if not hero or not UnitAlive(hero) or IsUnitPaused(hero) then
                DisplayTextToPlayer(p, 0., 0., 'Enter the world on a living hero before using -testscene.')
                return
            end

            local x = scene and scene.x or GetRectCenterX(gg_rct_Hell_Boss_Spawn)
            local y = scene and scene.y or GetRectCenterY(gg_rct_Hell_Boss_Spawn)
            if mode == 'near' then
                IssueImmediateOrder(hero, 'stop')
                SetUnitPosition(hero, x, y)
            end
            PanCameraToTimedForPlayer(p, x, y, 0.)
            if GetLocalPlayer() == p then
                DevLog.write('TEST_SCENE', string.format('token=%s scene=%s camera=%.2f,%.2f hero=%.2f,%.2f',
                    token, name, x, y, GetUnitX(hero), GetUnitY(hero)))
            end
        end,
        ["teststate"] = function(p, pid, args)
            local token = args[2]
            if not valid_test_token(token) then
                DisplayTimedTextToPlayer(p, 0., 0., 8., help_table.teststate)
                return
            end
            if not DevLog.enabled then
                DisplayTimedTextToPlayer(p, 0., 0., 8., "Enable the runtime log to use -teststate.")
                return
            end
            if GetLocalPlayer() ~= p then return end

            local hero, selected = Hero[pid], PLAYER_SELECTED_UNIT[pid]
            local selection = selected and GetUnitTypeId(selected) or 0
            local state = string.format("token=%s selected=%08x", token, selection)
            local hero_type = hero and GetUnitTypeId(hero) or 0
            if hero_type == 0 then
                DevLog.write("TEST_STATE", state .. " hero=none")
                return
            end

            local order = GetUnitCurrentOrder(hero)
            DevLog.write("TEST_STATE", state .. string.format(
                " hero=%08x hero_selected=%d level=%d x=%.2f y=%.2f hp=%.2f mana=%.2f order=%d",
                hero_type, selected == hero and 1 or 0, GetHeroLevel(hero),
                GetUnitX(hero), GetUnitY(hero), GetWidgetLife(hero),
                GetUnitState(hero, UNIT_STATE_MANA), order))
        end,
        ["test"] = function(p, pid, args)
            SetCurrency(pid, GOLD, 9999999)
            SetCurrency(pid, PLATINUM, 9999)
            SetCurrency(pid, CRYSTAL, 9999)
            Honor.setTotal(pid, 9999)
            SetCurrency(pid, FACTION, 9999)
            SetHeroLevel(Hero[pid], 400, false)
            -- Keep normal visibility for dungeon/light testing. Use -vision
            -- explicitly when a fully revealed map is needed.
            ExperienceControl(pid)
            grant_vampire_colosseum_loadout(pid)
        end,
        ["balance"] = function(p, pid, args)
            local action = args[2] or "snapshot"

            if action == "items" then
                BalanceHarness.exportItems(pid)
            elseif action == "start" then
                local duration = tonumber(args[3]) or 60.
                local label = #args >= 4 and table.concat(args, " ", 4) or nil
                BalanceHarness.start(pid, duration, label)
            elseif action == "stop" then
                BalanceHarness.stop(pid)
            elseif action == "snapshot" then
                local label = #args >= 3 and table.concat(args, " ", 3) or nil
                BalanceHarness.snapshot(pid, label)
            elseif action == "equip" then
                local ids = {}
                for index = 4, #args do
                    ids[#ids + 1] = args[index]
                end
                BalanceHarness.equip(pid, args[3] or "", ids)
            else
                DisplayTextToPlayer(p, 0., 0., help_table.balance)
            end
        end,
        ["heal"] = function(p, pid, args)
            SetWidgetLife(PLAYER_SELECTED_UNIT[pid],
                          BlzGetUnitMaxHP(PLAYER_SELECTED_UNIT[pid]))
            SetUnitState(PLAYER_SELECTED_UNIT[pid], UNIT_STATE_MANA,
                         BlzGetUnitMaxMana(PLAYER_SELECTED_UNIT[pid]))
        end,
        ["ms"] = function(p, pid, args)
            args[2] = args[2] and S2I(args[2]) or GetUnitMoveSpeed(Hero[pid])

            Unit[Hero[pid]].overmovespeed = args[2]
        end,
        ["yeah"] = function(p, pid, args)
            print((StringHash(GetLocalizedString("TRIGSTR_001"))))
        end,
        ["invul"] = function(p, pid, args)
            if GetUnitAbilityLevel(PLAYER_SELECTED_UNIT[pid], ABIL_AVUL) > 0 then
                UnitRemoveAbility(PLAYER_SELECTED_UNIT[pid], ABIL_AVUL)
            else
                UnitAddAbility(PLAYER_SELECTED_UNIT[pid], ABIL_AVUL)
            end
        end,
        ["colo"] = function(p, pid, args) ColoPlayerCount = S2I(args[2]) end,
        ["hp"] = function(p, pid, args)
            SetWidgetLife(PLAYER_SELECTED_UNIT[pid], S2I(args[2]))
            BlzSetUnitMaxHP(PLAYER_SELECTED_UNIT[pid], S2I(args[2]))
        end,
        ["armor"] = function(p, pid, args)
            BlzSetUnitArmor(PLAYER_SELECTED_UNIT[pid], S2I(args[2]))
        end,
        ["armortype"] = function(p, pid, args)
            BlzSetUnitIntegerField(PLAYER_SELECTED_UNIT[pid],
                                   UNIT_IF_DEFENSE_TYPE, S2I(args[2]))
        end,
        ["boost"] = function(p, pid, args)
            if BOOST_OFF then
                DisplayTextToPlayer(p, 0, 0, "Boost enabled.")
                setmetatable(BOOST, nil)
            else
                DisplayTextToPlayer(p, 0, 0, "Boost disabled.")
                local U = User.first
                while U do
                    BOOST[U.id] = nil
                    U = U.next
                end
                setmetatable(BOOST, boost_mt)
            end

            BOOST_OFF = not BOOST_OFF
        end,
        ["hurt"] = function(p, pid, args)
            local u = PLAYER_SELECTED_UNIT[pid]
            if not u then return end

            local maxHP = BlzGetUnitMaxHP(u)
            local percent = S2I(args[2])
            local damage = math.floor(maxHP * percent * 0.01 + 0.5)

            local currentHP = GetWidgetLife(u)
            local newHP = currentHP - damage

            if newHP < 1.0 then
                newHP = 1.0
            elseif newHP > maxHP then
                newHP = maxHP
            else
                newHP = math.floor(newHP + 0.5)
            end

            SetWidgetLife(u, newHP)
        end,
        ["buddha"] = function(p, pid, args)
            if BUDDHA_MODE[pid] then
                EVENT_ON_FATAL_DAMAGE:unregister_unit_action(Hero[pid], BUDDHA)
                DisplayTextToPlayer(p, 0, 0, "Buddha disabled.")
                BUDDHA_MODE[pid] = false
            else
                EVENT_ON_FATAL_DAMAGE:register_unit_action(Hero[pid], BUDDHA)
                DisplayTextToPlayer(p, 0, 0, "Buddha enabled.")
                BUDDHA_MODE[pid] = true
            end
        end,
        ["saveall"] = function(p, pid, args)
            local U = User.first
            while U do
                Profile[pid]:save()
                U = U.next
            end
        end,
        ["tp"] = function(p, pid, args)
            SetUnitPosition(PLAYER_SELECTED_UNIT[pid], GetMouseX(pid),
                            GetMouseY(pid))
        end,
        ["extradebug"] = function(p, pid, args)
            EXTRA_DEBUG = not EXTRA_DEBUG
        end,
        ["astar"] = function(p, pid, args)
            A_STAR_PATHING = not A_STAR_PATHING
        end,
        ["currentorder"] = function(p, pid, args)
            print((GetUnitCurrentOrder(PLAYER_SELECTED_UNIT[pid])))
            print(OrderId2String(GetUnitCurrentOrder(PLAYER_SELECTED_UNIT[pid])))
        end,
        ["currenttarget"] = function(p, pid, args)
            local target = Unit[PLAYER_SELECTED_UNIT[pid]].target

            print((target and GetUnitName(target)) or "no target")
        end,
        ["dmg"] = function(p, pid, args)
            BlzSetUnitBaseDamage(PLAYER_SELECTED_UNIT[pid], S2I(args[2]), 0)
        end,
        ["getitemabilstring"] = function(p, pid, args)
            print((ItemData[Profile[pid].hero.items[1]][ITEM_ABILITY .. "data"]))
        end,
        ["getitemdata"] = function(p, pid, args)
            print((ItemData[Profile[pid].hero.items[1]][S2I(args[2])]))
        end,
        ["itemdata"] = function(p, pid, args)
            SetItemUserData(Profile[pid].hero.items[1].obj, S2I(args[2]))
        end,
        ["anim"] = function(p, pid, args)
            SetUnitAnimationByIndex(PLAYER_SELECTED_UNIT[pid], S2I(args[2]))
        end,
        ["shadowstep"] = function(p, pid, args) ShadowStepExpire(true) end,
        ["rotate"] = function(p, pid, args)
            BlzSetUnitFacingEx(PLAYER_SELECTED_UNIT[pid], S2R(args[2]))
        end,
        ["position"] = function(p, pid, args)
            print(R2S(GetUnitX(PLAYER_SELECTED_UNIT[pid])) .. " " ..
                      R2S(GetUnitY(PLAYER_SELECTED_UNIT[pid])))
        end,
        ["skills"] = function(p, pid, args)
            print(BlzGetAbilityStringLevelField(
                      BlzGetUnitAbilityByIndex(Hero[pid], S2I(args[2])),
                      ABILITY_SLF_TOOLTIP_NORMAL, 0))
            print(BlzGetAbilityStringField(
                      BlzGetUnitAbilityByIndex(Hero[pid], S2I(args[2])),
                      ABILITY_SF_NAME))
            print(pack(">I4", BlzGetAbilityId(
                           BlzGetUnitAbilityByIndex(Hero[pid], S2I(args[2])))))
        end,
        ["invtest"] = function(p, pid)
            local ok, report = DevInventoryLoadout.populate(pid)
            if ok then
                for _, line in ipairs(report) do DisplayTimedTextToPlayer(p, 0., 0., 30., line) end
            else
                DisplayTimedTextToPlayer(p, 0., 0., 15., report)
            end
        end,
        ["loottest"] = function(p, pid, args)
            local hero = Hero[pid]
            if not hero then return end
            local count = math.max(1, math.min(1000, math.floor(tonumber(args[2]) or 8)))
            local id = args[3] and #args[3] == 4 and FourCC(args[3]) or FourCC('I01V')
            if id == LootService.PROXY_ID or IsDummyCastItem(id) then return end
            for _ = 1, count do LootService.create(id, GetUnitX(hero) + 120., GetUnitY(hero), 600.) end
            DisplayTextToPlayer(p, 0., 0., "Created " .. count .. " test loot entries. Use -lootstats for object counts.")
        end,
        ["lootstats"] = function(p)
            local stats = LootService.getMetrics()
            DisplayTextToPlayer(p, 0., 0., string.format("Loot: %d records, %d bundles, %d individual proxies, %d expiry entries.",
                stats.records, stats.piles, stats.proxies, stats.expiry))
        end,
        ["makeitem"] = function(p, pid, args)
            ItemRuntime.create(FourCC('I0OX'), 0, 0)
        end,
        ["itemtest"] = function(p, pid, args)
            ItemRuntime.create(FourCC('I0OX'), 0, 0, 10)
        end,
        ["FourCC"] = function(p, pid, args) print(FourCC(args[2])) end,
        ["itemlevel"] = function(p, pid, args)
            Profile[pid].hero.items[1]:lvl(S2I(args[2]))
        end,
        ["maxlevel"] = function(p, pid, args)
            Profile[pid].hero.items[1]:lvl(
                ItemData[Profile[pid].hero.items[1].id][ITEM_UPGRADE_MAX])
        end,
        ["itemset"] = function(p, pid, args)
            local items = Profile[pid].hero.items
            items[1]:drop()
            wipe_item_stats(items[1].id)
            local text = ""
            for i = 2, #args do text = text .. args[i] .. " " end
            ParseItemTooltip(items[1].obj, text)
            items[1]:update()
            items[1]:equip()
        end,
        ["mousecoords"] = function(p, pid, args)
            local mouse_x = BlzPixelToFrameX(BlzGetMouseScreenPosX())
            local mouse_y = BlzPixelToFrameY(BlzGetMouseScreenPosY())

            print(mouse_x .. " " .. mouse_y)
        end,
        ["itemprint"] = function(p, pid, args)
            print(BlzGetItemExtendedTooltip(UnitItemInSlot(Hero[pid], 0)))
        end,
        ["itemformula"] = function(p, pid, args)
            print(ItemData[GetItemTypeId(UnitItemInSlot(Hero[pid], 0))].tooltip)
        end,
        ["mode"] = function(p, pid, args)
            print(GetLocalizedString("ASSET_MODE"))
        end,
        ["ablev"] = function(p, pid, args)
            print(GetUnitAbilityLevel(Hero[pid], FourCC(args[2])))
        end,
        ["shunpo"] = function(p, pid, args)
            ShowUnit(PLAYER_SELECTED_UNIT[pid], false)
            ShowUnit(PLAYER_SELECTED_UNIT[pid], true)
        end,
        ["pathable"] = function(p, pid, args)
            if IsTerrainWalkable(GetMouseX(pid), GetMouseY(pid)) then
                print("yeah")
            end
        end,
        ["heropos"] = function(p, pid, args)
            print(R2S(GetUnitX(Hero[pid])))
            print(R2S(GetUnitY(Hero[pid])))
        end,
        ["setskin"] = function(p, pid, args)
            CosmeticTable[User[p].name][S2I(args[2])] = S2I(args[3])
        end,
        ["setaura"] = function(p, pid, args)
            CosmeticTable[User[p].name][S2I(args[2]) + DONATOR_AURA_OFFSET] =
                S2I(args[3])
        end,
        ["id2char"] = function(p, pid, args)
            print(GetObjectName(SAVE_UNIT_TYPE[S2I(args[2])]))
        end,
        ["addspell"] = function(p, pid, args)
            UnitAddAbility(PLAYER_SELECTED_UNIT[pid], FourCC(args[2]))
        end,
        ["removespell"] = function(p, pid, args)
            UnitRemoveAbility(PLAYER_SELECTED_UNIT[pid], FourCC(args[2]))
        end,
        ["restock"] = function(p, pid, args) MoveShopkeeper() end,
        ["host"] = function(p, pid, args)
            local host = DetectHost()

            if host then
                print("The host is " .. User[host].nameColored)
            end
        end,
        ["keys"] = function(p, pid, args)
            for index = 8, 255 do
                local trigger = CreateTrigger()
                TriggerAddAction(trigger, function()
                    print("OsKey:", index, "meta", BlzGetTriggerPlayerMetaKey())
                end)
                local key = ConvertOsKeyType(index)
                for metaKey = 0, 15, 1 do
                    BlzTriggerRegisterPlayerKeyEvent(trigger, p, key, metaKey,
                                                     true)
                    BlzTriggerRegisterPlayerKeyEvent(trigger, p, key, metaKey,
                                                     false)
                end
            end
        end,
        ["handlecount"] = function(p, pid, args)
            local t = CreateTrigger()
            local i = GetHandleId(t)
            DestroyTrigger(t)
            print(i - 0x100000)
        end,
        ["gc"] = function()
            ---@diagnostic disable-next-line: undefined-global
            print(GC)
        end,

        ["benchmark"] = function(p, pid, args)
            iterations = (args[2] and S2I(args[2])) or 1000

            local Allied = function(object, p)
                return IsUnitAlly(object, p)
            end

            local print_name = function(object)
                print(GetUnitName(object))
            end

            local s = os.clock()
            for _ = 1, iterations do
                ALICE_ForAllObjectsInRangeDo(print_name, 0, 0, 500., "unit",
                                             Allied, Player(0))
                --
            end
            local e = os.clock()

            local time = e - s
            print(string.format("Function time: %.4f seconds", time))
        end,

        ["benchmark2"] = function(p, pid, args)
            iterations = (args[2] and S2I(args[2])) or 1000

            local Allied = function()
                local u = GetFilterUnit()

                return IsUnitAlly(u, p)
            end

            local s = os.clock()
            for _ = 1, iterations do
                local ug = CreateGroup()
                MakeGroupInRange(pid, ug, 0., 0., 500., Filter(Allied))
                DestroyGroup(ug)
                --
            end
            local e = os.clock()

            local time = e - s
            print(string.format("Function time: %.4f seconds", time))
        end,

        ["go"] = function(p, pid, args)
            if not Profile[pid] then
                DisplayTextToPlayer(p, 0., 0., 'Start or load a test profile before choosing a hero.')
                return
            end
            local hero = (args[2]) or "oblivion"

            for _, v in pairs(HERO_STATS) do
                if v.name then
                    local name = v.name:lower()

                    if name:find(hero, nil, true) then
                        SelectHero(pid, v.id)
                        break
                    end
                end
            end
        end
    }

    ---@param id integer
    wipe_item_stats = function(id)
        for i = 1, 30 do
            ItemData[id][i] = 0
            ItemData[id][i .. "range"] = 0
            ItemData[id][i .. "fpl"] = 0
            ItemData[id][i .. "fpr"] = 0
            ItemData[id][i .. "percent"] = 0
            ItemData[id][i .. "unlock"] = 0
            ItemData[id][i .. "fixed"] = 0
            ItemData[id][i .. "id"] = 0
            ItemData[id][i .. "data"] = 0
        end
    end

    ---@param pid integer
    event_setup = function(pid)
        local index = User.AmountPlaying
        MULTIBOARD.MAIN:addRows(1)
        MULTIBOARD.MAIN:get(index, 1).text = {
            0.02, 0, 0.09, MULTIBOARD.ICON_SIZE
        }
        MULTIBOARD.MAIN:get(index, 2).icon = {
            0.11, 0, MULTIBOARD.ICON_SIZE, MULTIBOARD.ICON_SIZE
        }
        MULTIBOARD.MAIN:get(index, 3).icon = {
            0.13, 0, MULTIBOARD.ICON_SIZE, MULTIBOARD.ICON_SIZE
        }
        MULTIBOARD.MAIN:get(index, 4).text = {
            0.15, 0, 0.08, MULTIBOARD.ICON_SIZE
        }
        MULTIBOARD.MAIN:get(index, 5).text = {
            0.23, 0, 0.03, MULTIBOARD.ICON_SIZE
        }
        MULTIBOARD.MAIN:get(index, 6).text = {
            0.26, 0, 0.03, MULTIBOARD.ICON_SIZE
        }
        MULTIBOARD.MAIN:refresh()

        local boss = MULTIBOARD.BOSS
        boss:addRows(1, false)
        local offset = pid + 3
        boss:get(offset, 1).icon = {0.02, 0.004, 0.015, 0.015}
        boss:get(offset, 2).text = {0.04, 0.002, 0.05, 0.0175}
        boss:get(offset, 3).text = {0.15, 0.002, 0.05, 0.0175}
        boss:showRow(offset, false)

        -- alliance setup
        SetPlayerAllianceStateBJ(Player(PLAYER_TOWN), Player(pid - 1),
                                 bj_ALLIANCE_ALLIED)
        SetPlayerAlliance(Player(pid - 1), Player(PLAYER_NEUTRAL_PASSIVE),
                          ALLIANCE_SHARED_SPELLS, true)

        -- Include simulated hero players, but never share their vision with enemies.
        for i = 0, PLAYER_CAP - 1 do
            for i2 = 0, bj_MAX_PLAYER_SLOTS - 1 do
                if i ~= i2 then
                    SetPlayerAlliance(Player(i), Player(i2),
                                      ALLIANCE_SHARED_VISION, i2 < PLAYER_CAP)
                    SetPlayerAlliance(Player(i), Player(i2),
                                      ALLIANCE_SHARED_CONTROL, false)
                end
            end
        end
    end

    local function preload_items()
        local count = 0 ---@type integer
        local itm ---@type item

        -- I000 to I0SX
        for i = 0, 9000 do
            local name = GetObjectName(CUSTOM_ITEM_OFFSET + i)
            if name ~= "Default string" and name ~= "" then
                itm = CreateItem(CUSTOM_ITEM_OFFSET + i, 30000., 30000.)
                if GetItemType(itm) ~= ITEM_TYPE_POWERUP and GetItemType(itm) ~=
                    ITEM_TYPE_CAMPAIGN then searchable[i] = true end
                SetWidgetLife(itm, 1.)
                RemoveItem(itm)
            end

            count = count + 1

            -- ignore non word/digit characters
            if count == 10 then
                i = i + 7
            elseif count == 36 then
                i = i + 6
            elseif count == 62 then
                i = i + 181
                count = 0
            end
        end

        preload_items = function() end
    end

    local function SearchPage(self, index, data)
        local pid = self.pid

        if index ~= -1 then
            local selection = data or self.data[index]
            local itm
            local min_lvl = 0

            if type(selection) == "table" and selection.runtime_item then
                itm = RuntimeItemDefinitions.create(selection.runtime_item,
                                                    GetUnitX(Hero[pid]),
                                                    GetUnitY(Hero[pid]))
                if itm then
                    min_lvl = IMaxBJ(0, itm.data[ITEM_UPGRADE_MAX] -
                                         ITEM_MAX_LEVEL_VARIANCE)
                end
            else
                itm = ItemRuntime.create(selection, GetUnitX(Hero[pid]),
                                         GetUnitY(Hero[pid]))
                min_lvl = IMaxBJ(0, ItemData[selection][ITEM_UPGRADE_MAX] -
                                     ITEM_MAX_LEVEL_VARIANCE)
            end

            if not itm then return false end
            itm:lvl(min_lvl)
            if itm.type == TYPE_POTION_INDEX then
                PotionService.refreshItem(itm)
            end
            PlayerAddItem(pid, itm)

            self:destroy()
        end

        return false
    end

    ---@param search string
    ---@param pid integer
    find_item = function(search, pid)
        local itemCode = "" ---@type string
        local id = 0 ---@type integer
        local name = "" ---@type string
        local count = 0 ---@type integer
        local dw = DialogWindow.create(pid, "Select an item", SearchPage)

        preload_items()

        for _, definition in ipairs(RuntimeItemDefinitions.getAll()) do
            local runtime_item_code = definition.code or
                                          ("@" .. definition.key)
            local searchable_name = lower(
                                        definition.name .. " " .. definition.key ..
                                            " " .. runtime_item_code)
            if find(searchable_name, lower(search)) then
                dw:addButton(runtime_item_code .. " - " .. definition.name,
                             {runtime_item = definition.key}, definition.icon)
            end
        end

        -- I000 to I0SX
        for i = 0, 9000 do
            id = CUSTOM_ITEM_OFFSET + i
            itemCode = pack(">I4", id)
            name = GetObjectName(id)
            if searchable[i] and find(lower(name), lower(search)) then
                dw:addButton(itemCode .. " - " .. name, id,
                             BlzGetAbilityIcon(id))
            end

            if dw.count >= DialogWindow.BUTTON_MAX then break end

            count = count + 1

            -- ignore non word/digit characters
            if count == 10 then
                i = i + 7
            elseif count == 36 then
                i = i + 6
            elseif count == 62 then
                i = i + 181
                count = 0
            end
        end

        dw:display()
    end

    local function dev_commands()
        local p = GetTriggerPlayer()
        local pid = GetPlayerId(p) + 1 ---@type integer
        local args = {}

        -- propogate args table
        for arg in GetEventPlayerChatString():gmatch("%S+") do
            args[#args + 1] = arg
        end

        if dev_cmds[args[1]:sub(2)] then
            dev_cmds[args[1]:sub(2)](p, pid, args)
        end
    end

    -- profiler.lua-ish
    local clock = os.clock

    Profiler = {
        enabled = false,
        data = {},
        threshold = 0.0, -- seconds; set >0 to only log "slow" stuff
        live_output = false
    }

    local data = Profiler.data

    function Profiler.clear() for k in pairs(data) do data[k] = nil end end

    function Profiler.start()
        Profiler.enabled = true
        Profiler.clear()
    end

    function Profiler.stop()
        Profiler.enabled = false
        return data
    end

    function Profiler.time(name, fn, ...)
        if not Profiler.enabled then return fn(...) end

        local t0 = clock()
        local results = table.pack(fn(...))
        local dt = clock() - t0

        local entry = data[name]
        if not entry then
            entry = {total = 0.0, count = 0, max = 0.0}
            data[name] = entry
        end
        entry.total = entry.total + dt
        entry.count = entry.count + 1
        if dt > entry.max then entry.max = dt end

        if Profiler.live_output and dt >= (Profiler.threshold or 0.0) then
            DisplayTimedTextToPlayer(Player(0), 0, 0, 5, string.format(
                                         "[prof] %s: %.4f s", name, dt))
        end

        return table.unpack(results, 1, results.n)
    end

    function Profiler.dump(top_n)
        top_n = top_n or 10

        -- flatten into array to sort
        local arr = {}
        for name, e in pairs(data) do
            arr[#arr + 1] = {
                name = name,
                total = e.total,
                count = e.count,
                max = e.max,
                average = e.total / math.max(1, e.count)
            }
        end

        table.sort(arr, function(a, b) return a.total > b.total end)

        for i = 1, math.min(top_n, #arr) do
            local e = arr[i]
            DisplayTimedTextToPlayer(Player(0), 0, 0, 10,
                                     string.format(
                                         "[prof] #%d %s total=%.4f max=%.4f avg=%.6f count=%d",
                                         i, e.name, e.total, e.max, e.average,
                                         e.count))
        end
    end

    local devcmd = CreateTrigger()

    for i = 0, PLAYER_CAP - 1 do
        TriggerRegisterPlayerChatEvent(devcmd, Player(i), "-", false)
    end

    TriggerAddAction(devcmd, dev_commands)

    local function teleport(pid, is_down)
        if is_down then
            local u = PLAYER_SELECTED_UNIT[pid]
            SetUnitXBounded(u, GetMouseX(pid))
            SetUnitYBounded(u, GetMouseY(pid))
        end
    end
    RegisterHotkeyToFunc('P', "Dev Teleport", teleport)

    Require("HeroSelect")

    local setup = function(x, y)
        local pid = 1
        local p = Player(0)

        if not Profile[pid] then
            Profile[pid] = Profile.create(pid)
            Profile[pid].brand_new = true
            Profile[pid].new_char = true

            SetupDefaultHotkeys(pid)
        end

        dev_cmds["go"](p, pid, {"go", "vampire"})

        SetUnitXBounded(Hero[pid], x)
        SetUnitYBounded(Hero[pid], y)
        PanCameraToTimedForPlayer(p, x, y, 0)
    end

    --- start somewhere
    --TimerQueue:callDelayed(1., setup, 0, 0)

end, Debug and Debug.getLine())
