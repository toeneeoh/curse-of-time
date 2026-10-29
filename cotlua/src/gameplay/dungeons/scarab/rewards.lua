-- Rewards are enabled only for a registered public expedition.
OnInit.final('ScarabRewards', function(Require)
    Require('PotionService')
    Require('LootService')
    Require('Perks')
    Require('Currency')
    Require('Progression')
    ScarabRewards = {}
    function ScarabRewards.kill(run, unit, killer)
        if not killer then return false end
        local pid = GetPlayerId(GetOwningPlayer(killer)) + 1
        if not run.members[pid] or Hero[pid] ~= run.members[pid].hero then return false end
        RewardXPGold(unit, killer)
        return true
    end
    function ScarabRewards.complete(run, boss, party, exit_x, exit_y)
        if run.rewarded then return false end
        run.rewarded, run.loot = true, {}
        for _, pid in ipairs(party) do
            local member = run.members[pid]
            if member and Hero[pid] == member.hero then
                local quality = Progression.getLevelDifferenceMultiplier(GetHeroLevel(member.hero), 450)
                AwardGold(pid, GOLD_TABLE[450] * 10., false)
                AwardXP(pid, EXPERIENCE_TABLE[450] * 50. * member.data.xp_rate * .01 * quality)
                AddCurrency(pid, CRYSTAL, 100)
                Perks.completeMilestone(pid, 'scarab')
                local flask = PotionService.create(PotionService.CHAOS_FLASK_KEY, exit_x, exit_y)
                if flask then
                    flask.pid, flask.owner = pid, Player(pid - 1)
                    if not flask:equip() then
                        LootService.add(flask)
                        DisplayTextToPlayer(Player(pid - 1), 0, 0, 'Your inventory is full. Your bound Chaos Flask is waiting at the Scarab Expedition entrance.')
                    end
                end
            end
        end
        for index = 1, 2 do
            local item = LootService.from(PotionService.createChaosDonor,
                GetUnitX(boss) + (index - 1) * 96., GetUnitY(boss), 600.)
            if item then run.loot[#run.loot + 1] = item end
        end
        return true
    end
    function ScarabRewards.returnLoot(run, x, y)
        for _, item in ipairs(run.loot or {}) do
            if item.alive and item.loot_id then
                LootService.detach(item)
                item.x, item.y = x, y
                local lifetime
                if not item.owner then lifetime = 600. end
                LootService.add(item, lifetime)
            end
        end
        run.loot = {}
    end
end, Debug and Debug.getLine())
