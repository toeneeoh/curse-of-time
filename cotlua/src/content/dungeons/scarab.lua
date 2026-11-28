-- Public expedition lifecycle: crawl, party handoff, nest, rewards and exit.
OnInit.final('ScarabDungeon', function(Require)
    Require('Dungeons')
    Require('ScarabCrawl')
    Require('ScarabBoss')
    Require('ScarabRewards')
    Require('PlayerLifecycle')
    Require('TimerQueue')
    Require('UnitTable')
    Require('Events')

    DUNGEON_SCARAB = Dungeon.define('scarab_crawl')
    local dungeon = DUNGEON_SCARAB
    dungeon.name, dungeon.level, dungeon.chaos_only = 'Scarab Tunnels', 450, true
    dungeon.queue_x, dungeon.queue_y = 16000., 6311.
    dungeon.managed_entry = true
    local run, generation
    generation = 0
    function dungeon:canStart()
        if not CHAOS_MODE or CHAOS_LOADING then return false, 'The Scarab Expedition opens in Chaos.' end
        if run or not ScarabBoss.canStart() then return false, 'A Scarab expedition is already in progress.' end
        if not ScarabCrawl.canStart() then return false, 'The tunnels are unavailable. Try again shortly.' end
        return true
    end
    ScarabCrawl.setPrepared(true)

    local function close(expected)
        if run ~= expected then return end
        run = nil -- Nested departure callbacks cannot close a newer run.
        ScarabRewards.returnLoot(expected, dungeon.queue_x, dungeon.queue_y)
        ScarabBoss.stop()
        ScarabCrawl.stop()
        dungeon.players = {}
        dungeon:destroy()
    end
    local function departed(pid)
        local current, member = run, run and run.members[pid]
        if not member or current.transferring then return end
        current.members[pid] = nil
        TableRemove(dungeon.players, pid)
        member.data.busy = false
        if Hero[pid] == member.hero then DisableBackpackTeleports(pid, false) end
        EVENT_GRAVE_DEATH:unregister_unit_action(member.hero, dungeon.playerDeath)
        EVENT_ON_REVIVE:unregister_unit_action(member.hero, dungeon.playerRevive)
        if #dungeon.players == 0 then
            -- Timers may still be iterating room/arena members in this callback.
            TimerQueue:callDelayed(0., close, current)
        end
    end
    ScarabCrawl.subscribeLeave(departed)
    ScarabBoss.subscribeLeave(departed)
    function dungeon:leave(pid, relocate)
        local member = run and run.members[pid]
        if not member then return false end
        ScarabCrawl.leave(pid, relocate)
        ScarabBoss.leave(pid, relocate)
        departed(pid)
        if relocate ~= false and Hero[pid] == member.hero then
            -- MoveHero also moves a live grave; leaving while dead remains safe.
            MoveHero(pid, member.x, member.y)
            if Backpack[pid] then
                SetUnitXBounded(Backpack[pid], member.x); SetUnitYBounded(Backpack[pid], member.y)
            end
        end
        return true
    end
    dungeon.playerDeath = function(hero)
        dungeon:leave(GetPlayerId(GetOwningPlayer(hero)) + 1, false)
    end
    dungeon.playerRevive = function(hero)
        local pid = GetPlayerId(GetOwningPlayer(hero)) + 1
        local member = run and run.members[pid]
        if member and member.hero == hero then
            member.data.busy = true
            DisableBackpackTeleports(pid, true)
        end
    end
    local function abort(current, reason)
        DisplayTextToTable(dungeon.players, reason or 'Unable to enter the Scarab expedition.')
        current.transferring = false
        for pid = 1, PLAYER_CAP do if current.members[pid] then dungeon:leave(pid) end end
        close(current)
    end
    function dungeon:onStart()
        generation = generation + 1
        local current = {id = generation, members = {}, phase = 'crawl'}
        run = current
        -- Record the whole party before entry so a partial failure rolls back
        -- both entered and not-yet-entered members, including event registrations.
        for _, pid in ipairs(self.players) do
            local hero = Hero[pid]
            current.members[pid] = {hero = hero, data = Unit[hero], x = GetUnitX(hero), y = GetUnitY(hero)}
            EVENT_ON_REVIVE:register_unit_action(hero, self.playerRevive)
        end
        for _, pid in ipairs(self.players) do
            local ok, reason = ScarabCrawl.enter(pid, nil, true)
            if not ok then abort(current, reason); return end
            current.members[pid].data.busy = true
            DisableBackpackTeleports(pid, true)
        end
        DisplayTextToTable(self.players, 'Stay near the expedition lantern. Darkness poison grows stronger every second. '
            .. 'Gather at passages so the bearer can lead you through. Clear the Scarab\'s approach, then gather there to enter the nest.')
    end
    local function can_enter_nest(pid)
        if not run or run.phase ~= 'crawl' or not run.members[pid] then return false end
        for id in pairs(run.members) do if not ScarabCrawl.atApproach(id) then return false end end
        return true
    end
    function dungeon:act(pid, action, id)
        local current = run
        if not current or id ~= current.id or not current.members[pid] or Hero[pid] ~= current.members[pid].hero then return false end
        if action == 'exit' and current.phase == 'complete' then return self:leave(pid) end
        if not UnitAlive(Hero[pid]) then return false end
        if action == 'nest' and can_enter_nest(pid) then
            current.transferring = true
            for _, member_pid in ipairs(self.players) do
                -- Restore crawl sight and camera before the arena saves its own view.
                ScarabCrawl.leave(member_pid, false)
                local ok, reason = ScarabBoss.enter(member_pid, true)
                if not ok then abort(current, reason); return false end
            end
            ScarabCrawl.stop()
            current.transferring, current.phase = false, 'arena'
            return true
        elseif action == 'challenge' and current.phase == 'arena' then
            return ScarabBoss.fight(pid)
        end
        return false
    end
    function dungeon:passLantern(pid, id, target)
        if not run or run.id ~= id or run.phase ~= 'crawl' or not run.members[pid]
            or ScarabCrawl.lanternBearer() ~= pid then return false end
        if not run.members[target] then return false, 'Select a nearby member of your expedition.' end
        return ScarabCrawl.passLantern(pid, target)
    end
    function dungeon:view(pid)
        if not run or not run.members[pid] then return nil end
        if run.phase == 'crawl' then
            local ready = can_enter_nest(pid)
            return {id = run.id, objective = ready and 'The party is ready to enter the nest.' or ScarabCrawl.objective(),
                lantern_status = ScarabCrawl.lanternStatus(pid),
                can_pass = #self.players > 1 and ScarabCrawl.lanternBearer() == pid and UnitAlive(Hero[pid]),
                action = ready and 'nest' or nil, label = 'Enter Nest'}
        end
        if run.phase == 'complete' then
            return {id = run.id, objective = 'Victory! Collect the loot before leaving.', action = 'exit', label = 'Exit'}
        end
        if ScarabBoss.state(pid) == 'staged' and UnitAlive(Hero[pid]) then
            return {id = run.id, objective = 'Challenge the Scarab King when the party is ready.',
                action = 'challenge', label = 'Challenge Scarab'}
        end
    end
    ScarabCrawl.subscribeKill(function(unit, killer)
        if run and run.phase == 'crawl' then ScarabRewards.kill(run, unit, killer) end
    end)
    ScarabBoss.subscribeDefeat(function(unit)
        local current = run
        if not current or current.phase ~= 'arena' then return end
        current.phase = 'complete'
        local party = {}
        for _, pid in ipairs(dungeon.players) do party[#party + 1] = pid end
        ScarabRewards.complete(current, unit, party, dungeon.queue_x, dungeon.queue_y)
        DisplayTextToTable(party, 'Expedition complete! Your Chaos Flask has been awarded. Collect the remaining drops within two minutes, or they will return to the expedition entrance.')
        TimerQueue:callDelayed(120., function()
            if run ~= current then return end
            for pid = 1, PLAYER_CAP do if current.members[pid] then dungeon:leave(pid) end end
            close(current)
        end)
    end)
    for pid = 1, PLAYER_CAP do EVENT_ON_CLEANUP:register_action(pid, function(id) dungeon:leave(id, false) end) end
end, Debug and Debug.getLine())
