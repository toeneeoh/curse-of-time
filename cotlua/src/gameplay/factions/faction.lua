-- Faction membership, units, quest selection, and quest state.

OnInit.final("Faction", function(Require)
    Require('Events')
    Require('Buffs')
    Require('Boss')
    Require('FactionShop')
    Require('Currency')
    Require('Profile')
    Require('ResourceChanges')
    Require('RewardNotifications')
    Require('TimerQueue')
    Require('Users')
    Require('Variables')
    Require('Weather')

    local faction_leader_type = FourCC('n000')
    local faction_shop_types = {
        FourCC('n004'), -- Cave Voyagers
        FourCC('n0P0'), -- Stormwatch
        FourCC('n0P1')  -- Ashen Vanguard
    }
    local player_faction = {}
    local pending_faction = {}
    local selection_requests = {}
    ---@class FactionViewAdapter
    ---@field onSelected fun(faction: Faction, pid: integer)
    ---@field promptJoin fun(faction: Faction, pid: integer, callback: fun(pid: integer): boolean): boolean
    ---@field promptSwitch fun(current: Faction, faction: Faction, pid: integer, callback: fun(pid: integer): boolean): boolean
    ---@field display fun(faction: Faction, pid: integer)
    ---@field close fun(pid: integer)
    ---@field refreshFaction fun(faction: Faction, pid: integer)
    ---@field refreshQuest fun(pid: integer, index: integer, quest: Quest)
    ---@field refreshBulletin fun(pid: integer)
    ---@field promptQuest fun(quest: Quest, pid: integer, callback: fun(pid: integer): boolean): boolean
    ---@field questAccepted fun(pid: integer, accepted: Quest, quests: Quest[])
    ---@field refreshProgress fun(pid: integer, quest: Quest, progress: integer)
    ---@field questCompleted fun(pid: integer, quest: Quest)
    ---@field refreshRotation fun(pid: integer)
    local view ---@type FactionViewAdapter?

    ---@class Faction
    ---@field name string
    ---@field id integer
    ---@field desc string
    ---@field quests Quest[]
    ---@field buff Buff
    ---@field icon string
    ---@field leader unit
    ---@field shop unit
    ---@field momentum_reward_name? string
    Faction = {}
    Faction.__index = Faction

    ---@class Quest
    ---@field id integer
    ---@field name string
    ---@field desc string
    ---@field icon string
    ---@field diff integer
    ---@field kind string
    ---@field goal integer
    ---@field faction_points integer
    ---@field reputation integer
    ---@field min_rank integer
    ---@field accept_action? fun(pid: integer, quest: Quest)
    ---@field end_action? fun(pid: integer, quest: Quest, completed: boolean)
    Quest = {}
    Quest.__index = Quest
    Quest.quests = {}

    local quest_count = 1
    local pending_quest = {}
    local pending_abandon = {}
    local active_quest = {}
    local quest_progress = __jarray(0)
    local quest_unique_progress = {}
    local completed_offers = {}
    local quest_refresh_timer = {}
    local faction_switch_timer = {}
    local reroll_used = {}
    local rotation_completed = {}
    local quest_completion_actions = {}
    local faction_momentum = __jarray(0)
    local momentum_rewards = {}
    local momentum_reward_names = {}
    local QUEST_REFRESH_PERIOD = 1800.
    local QUEST_REROLL_COST = 5
    local FACTION_SWITCH_COOLDOWN = 600.
    local FACTION_MOMENTUM_GOAL = 100
    local QUEST_MOMENTUM_REWARD = 5
    local schedule_quest_refresh

    local FACTION_RANK_THRESHOLDS = { 0, 100, 250, 450, 700, 1000, 1400, 1900, 2500, 3200 }

    local function hero_data(pid)
        local profile = Profile[pid]
        return profile and profile.hero
    end

    local function ensure_faction_balances(hero)
        hero.faction_point_balances = hero.faction_point_balances or __jarray(0)
        return hero.faction_point_balances
    end

    ---@param pid integer
    ---@param faction_id? integer
    ---@return integer
    function Faction.getPoints(pid, faction_id)
        local hero = hero_data(pid)
        local faction = player_faction[pid]
        faction_id = faction_id or (faction and faction.id) or 0
        if not hero or faction_id <= 0 then
            return 0
        end
        return ensure_faction_balances(hero)[faction_id] or 0
    end

    ---@param pid integer
    ---@param faction_id integer
    ---@return integer
    function Faction.getReputation(pid, faction_id)
        local hero = hero_data(pid)
        return hero and hero.faction_reputation and hero.faction_reputation[faction_id] or 0
    end

    ---@param reputation integer
    ---@return integer
    function Faction.getRank(reputation)
        local rank = 1
        for index = 2, #FACTION_RANK_THRESHOLDS do
            if reputation < FACTION_RANK_THRESHOLDS[index] then
                break
            end
            rank = index
        end
        return rank
    end

    ---@return integer
    function Faction.getMaxRank()
        return #FACTION_RANK_THRESHOLDS
    end

    ---@param reputation integer
    ---@return integer?
    function Faction.getNextRankThreshold(reputation)
        return FACTION_RANK_THRESHOLDS[Faction.getRank(reputation) + 1]
    end

    ---@param action fun(pid: integer, faction: Faction, quest: Quest)
    function Faction.registerQuestCompletionAction(action)
        quest_completion_actions[#quest_completion_actions + 1] = action
    end

    ---Registers a lobby-only faction project. Momentum is deliberately not
    ---saved so completing a project rewards groups that remain together.
    ---@param faction_id integer
    ---@param reward_name string
    ---@param action fun(faction: Faction): boolean?
    function Faction.registerMomentumReward(faction_id, reward_name, action)
        if faction_id <= 0 or type(action) ~= "function" then return false end
        momentum_rewards[faction_id] = action
        momentum_reward_names[faction_id] = reward_name
        if Faction[faction_id] then
            Faction[faction_id].momentum_reward_name = reward_name
        end
        return true
    end

    function Faction.getMomentum(faction_id)
        return faction_momentum[faction_id] or 0
    end

    function Faction.getMomentumGoal()
        return FACTION_MOMENTUM_GOAL
    end

    function Faction.hasMomentumReward(faction_id)
        return momentum_rewards[faction_id] ~= nil
    end

    ---@param faction_id integer
    ---@param amount integer
    ---@return boolean, boolean completed
    function Faction.addMomentum(faction_id, amount)
        local faction = Faction[faction_id]
        local reward = momentum_rewards[faction_id]
        amount = math.max(0, math.floor(amount or 0))
        if not faction or not reward or amount <= 0 then return false, false end

        local total = math.min(FACTION_MOMENTUM_GOAL,
                               Faction.getMomentum(faction_id) + amount)
        faction_momentum[faction_id] = total
        local completed = false
        if total >= FACTION_MOMENTUM_GOAL then
            local applied = reward(faction)
            if applied ~= false then
                faction_momentum[faction_id] = 0
                completed = true
                DisplayTextToForce(FORCE_PLAYING,
                    "|cff80ff80Faction project completed:|r " ..
                        (faction.momentum_reward_name or faction.name))
            end
        end

        if view then
            local user = User.first
            while user do
                if player_faction[user.id] == faction then
                    view.refreshFaction(faction, user.id)
                end
                user = user.next
            end
        end
        return true, completed
    end

    ---Temporarily shares a faction's rank-scaled blessing with allied heroes
    ---who do not already belong to that faction.
    ---@param pid integer
    ---@param faction_id integer
    ---@param shared_buff Buff
    ---@param duration number
    ---@return boolean, integer
    function Faction.shareBlessing(pid, faction_id, shared_buff, duration)
        local faction = player_faction[pid]
        local source = Hero[pid]
        if not faction or faction.id ~= faction_id or not source then
            return false, 0
        end

        local rank = Faction.getRank(Faction.getReputation(pid, faction_id))
        local owner = Player(pid - 1)
        local shared = 0
        local user = User.first
        while user do
            local target = Hero[user.id]
            local target_faction = player_faction[user.id]
            if user.id ~= pid and target and UnitAlive(target) and
                IsPlayerAlly(user.player, owner) and
                (not target_faction or target_faction.id ~= faction_id) then
                shared_buff:add(source, target, rank):duration(duration)
                shared = shared + 1
            end
            user = user.next
        end
        return shared > 0, shared
    end

    local function refresh_faction_buff(pid, faction)
        local hero = Hero[pid]
        local active_buff = hero and faction.buff:get(nil, hero)
        if active_buff then
            active_buff:remove()
            faction.buff:add(hero, hero)
        end
    end

    ---@param pid integer
    ---@param amount integer
    function Faction.addReputation(pid, amount)
        local faction = player_faction[pid]
        local hero = hero_data(pid)
        if not faction or not hero or amount <= 0 then
            return
        end

        hero.faction_reputation = hero.faction_reputation or __jarray(0)
        local old_reputation = hero.faction_reputation[faction.id] or 0
        local old_rank = Faction.getRank(old_reputation)
        local reputation = math.min(100000, old_reputation + amount)
        hero.faction_reputation[faction.id] = reputation
        local rank = Faction.getRank(reputation)

        if rank > old_rank then
            refresh_faction_buff(pid, faction)
            DisplayTextToPlayer(Player(pid - 1), 0., 0., "|cffffcc00Faction rank increased:|r "
                .. faction.name .. " Rank " .. rank)
        end
        if view then
            view.refreshFaction(faction, pid)
        end
    end

    ---Sets a faction's saved reputation, primarily for development tools.
    ---@param pid integer
    ---@param faction_id integer
    ---@param amount integer
    function Faction.setReputation(pid, faction_id, amount)
        local hero = hero_data(pid)
        if not hero or not Faction[faction_id] then return false end
        hero.faction_reputation = hero.faction_reputation or __jarray(0)
        hero.faction_reputation[faction_id] = math.max(0, math.min(100000, amount))
        if player_faction[pid] == Faction[faction_id] then
            refresh_faction_buff(pid, player_faction[pid])
            if view then
                view.refreshFaction(player_faction[pid], pid)
            end
        end
        return true
    end

    ---@param adapter FactionViewAdapter
    function Faction.bindView(adapter)
        view = adapter
    end

    ---@return boolean
    function Faction.isViewBound()
        return view ~= nil
    end

    ---@param pid integer
    ---@return Faction?
    function Faction.getFaction(pid)
        return player_faction[pid]
    end

    ---@param faction Faction
    ---@param pid integer
    local function display_faction(faction, pid)
        Quest.setup(pid)
        if view then
            view.display(faction, pid)
            view.refreshFaction(faction, pid)
        end
    end

    local function clear_quest_state(pid)
        if active_quest[pid] then
            active_quest[pid]:on_end(pid, false)
        end
        pending_quest[pid] = nil
        pending_abandon[pid] = nil
        active_quest[pid] = nil
        quest_progress[pid] = 0
        quest_unique_progress[pid] = nil
        Quest.quests[pid] = nil
        completed_offers[pid] = nil
        reroll_used[pid] = nil
        rotation_completed[pid] = nil
        if quest_refresh_timer[pid] then
            TimerQueue:disableCallback(quest_refresh_timer[pid])
            quest_refresh_timer[pid] = nil
        end
    end

    local function finish_switch_cooldown(pid)
        faction_switch_timer[pid] = nil
    end

    local function start_switch_cooldown(pid)
        if faction_switch_timer[pid] then
            TimerQueue:disableCallback(faction_switch_timer[pid])
        end
        faction_switch_timer[pid] = TimerQueue:callDelayed(
            FACTION_SWITCH_COOLDOWN, finish_switch_cooldown, pid)
    end

    ---@param pid integer
    ---@return number
    function Faction.getSwitchRemaining(pid)
        local callback = faction_switch_timer[pid]
        return callback and (TimerQueue:getRemaining(callback) or 0.) or 0.
    end

    ---@param pid integer
    ---@return boolean
    local function join_faction(pid)
        local faction = pending_faction[pid]
        if not faction then return false end
        if not CHAOS_MODE then
            pending_faction[pid] = nil
            DisplayTextToPlayer(Player(pid - 1), 0., 0.,
                "Factions become available after the world enters Chaos.")
            return false
        end

        player_faction[pid] = faction
        local hero = hero_data(pid)
        if hero then
            hero.faction_id = faction.id
            hero.faction_reputation = hero.faction_reputation or __jarray(0)
            SetCurrency(pid, FACTION, ensure_faction_balances(hero)[faction.id] or 0)
        end
        pending_faction[pid] = nil
        DisplayTextToForce(
            FORCE_PLAYING,
            User[pid - 1].nameColored .. " has joined the " .. faction.name .. "!"
        )
        schedule_quest_refresh(pid)
        display_faction(faction, pid)
        faction.buff:add(Hero[pid], Hero[pid])
        Weather.refreshUnit(Hero[pid])
        start_switch_cooldown(pid)
        return false
    end

    ---@param pid integer
    ---@return boolean
    local function switch_faction(pid)
        local faction = pending_faction[pid]
        local current = player_faction[pid]
        pending_faction[pid] = nil
        if not faction or not current or faction == current or not Hero[pid] then
            return false
        end

        local remaining = Faction.getSwitchRemaining(pid)
        if remaining > 0. then
            DisplayTextToPlayer(Player(pid - 1), 0., 0.,
                "You may change factions again in " .. math.ceil(remaining / 60.)
                    .. " minute" .. (remaining > 60. and "s." or "."))
            return false
        end

        local hero = hero_data(pid)
        if not hero then return false end
        ensure_faction_balances(hero)[current.id] = GetCurrency(pid, FACTION)
        local current_buff = current.buff:get(nil, Hero[pid])
        if current_buff then current_buff:remove() end
        clear_quest_state(pid)

        player_faction[pid] = faction
        hero.faction_id = faction.id
        hero.faction_reputation = hero.faction_reputation or __jarray(0)
        SetCurrency(pid, FACTION, ensure_faction_balances(hero)[faction.id] or 0)
        schedule_quest_refresh(pid)
        display_faction(faction, pid)
        faction.buff:add(Hero[pid], Hero[pid])
        Weather.refreshUnit(Hero[pid])
        start_switch_cooldown(pid)
        DisplayTextToForce(FORCE_PLAYING, User[pid - 1].nameColored
            .. " has joined the " .. faction.name .. "!")
        return false
    end

    ---@param selected unit
    ---@param pid integer
    local function on_faction_selected(selected, pid)
        local faction = Faction[selected]
        if not faction or not Hero[pid]
            or not IsUnitInRange(faction.leader, Hero[pid], 1000.) then
            return
        end

        -- Native selection, mouse release and UI refresh can report the same
        -- click separately. Commit the interaction once, without delaying it.
        if selection_requests[pid] and selection_requests[pid].unit == selected then return end
        local request = {unit = selected}
        selection_requests[pid] = request
        TimerQueue:callDelayed(.25, function()
            if selection_requests[pid] == request then selection_requests[pid] = nil end
        end)

        if view then
            view.onSelected(faction, pid)
        end

        if not CHAOS_MODE then
            DisplayTextToPlayer(Player(pid - 1), 0., 0.,
                "Factions become available after the world enters Chaos.")
            return
        end

        local current = player_faction[pid]
        if not current then
            if view and view.promptJoin(faction, pid, join_faction) then
                pending_faction[pid] = faction
            end
        elseif current ~= faction then
            local remaining = Faction.getSwitchRemaining(pid)
            if remaining > 0. then
                DisplayTextToPlayer(Player(pid - 1), 0., 0.,
                    "You may change factions again in " .. math.ceil(remaining / 60.)
                        .. " minute" .. (remaining > 60. and "s." or "."))
            elseif view and view.promptSwitch(current, faction, pid, switch_faction) then
                pending_faction[pid] = faction
            end
        else
            display_faction(current, pid)
        end
    end

    ---@param id integer
    ---@param name string
    ---@param x number
    ---@param y number
    ---@param buff Buff
    ---@param desc string
    ---@param icon string?
    ---@return Faction
    function Faction.create(id, name, x, y, buff, desc, icon)
        local shop_type = faction_shop_types[id]
        local self = setmetatable({
            id = id,
            leader = CreateUnit(Player(PLAYER_NEUTRAL_PASSIVE), faction_leader_type, x, y, 270.),
            shop = CreateUnit(Player(PLAYER_NEUTRAL_PASSIVE), shop_type,
                              x + 500., y, 270.),
            name = name,
            quests = {},
            buff = buff,
            icon = icon or buff.ICON,
            desc = desc,
            momentum_reward_name = momentum_reward_names[id],
        }, Faction)

        BlzSetUnitName(self.shop, name .. " Quartermaster")

        EVENT_ON_UNIT_SELECT:register_unit_action(self.leader, on_faction_selected)
        Faction[self.leader] = self
        Faction[id] = self
        return self
    end

    ---@param quest Quest
    function Faction:addQuest(quest)
        self.quests[#self.quests + 1] = quest
    end

    ---@param difficulty integer
    ---@param pid integer
    ---@param excluded_id? integer
    ---@return Quest
    function Faction:pickQuest(difficulty, pid, excluded_id)
        local potential_quests = {}
        local fallback_quests = {}
        local rank = Faction.getRank(Faction.getReputation(pid, self.id))
        for index = 1, #self.quests do
            local quest = self.quests[index]
            if quest.diff == difficulty and rank >= quest.min_rank then
                fallback_quests[#fallback_quests + 1] = quest
                if quest.id ~= excluded_id then
                    potential_quests[#potential_quests + 1] = quest
                end
            end
        end
        if #potential_quests == 0 then
            potential_quests = fallback_quests
        end
        return potential_quests[math.random(1, #potential_quests)]
    end

    ---@param pid integer
    function Faction:refreshQuests(pid, unlock_reroll)
        if unlock_reroll ~= false then
            reroll_used[pid] = false
            rotation_completed[pid] = false
            completed_offers[pid] = {}
        end
        for difficulty = 1, 3 do
            local previous = Quest.quests[pid][difficulty]
            local excluded_id = unlock_reroll == false and previous and previous.id or nil
            local quest = self:pickQuest(difficulty, pid, excluded_id)
            Quest.quests[pid][difficulty] = quest
            if view then
                view.refreshQuest(pid, difficulty, quest)
            end
        end
        if active_quest[pid] and view then
            view.refreshProgress(pid, active_quest[pid], quest_progress[pid])
        end
        if view then
            view.refreshBulletin(pid)
            view.refreshRotation(pid)
        end
    end

    ---@param name string
    ---@param desc string
    ---@param icon string
    ---@param difficulty integer
    ---@param kind string
    ---@param goal integer
    ---@param faction_points integer
    ---@param reputation integer
    ---@param min_rank? integer
    ---@return Quest
    function Quest.create(name, desc, icon, difficulty, kind, goal, faction_points, reputation, min_rank)
        local self = setmetatable({
            id = quest_count,
            name = name,
            desc = desc,
            icon = icon,
            diff = difficulty,
            kind = kind,
            goal = goal,
            faction_points = faction_points,
            reputation = reputation,
            min_rank = min_rank or 1,
        }, Quest)
        Quest[quest_count] = self
        quest_count = quest_count + 1
        return self
    end

    ---@param pid integer
    function Quest:on_accept(pid)
        quest_progress[pid] = 0
        quest_unique_progress[pid] = {}
        if self.accept_action then
            self.accept_action(pid, self)
        end
        if view then
            view.refreshProgress(pid, self, 0)
        end
    end

    ---@param pid integer
    ---@param completed boolean
    function Quest:on_end(pid, completed)
        if self.end_action then
            self.end_action(pid, self, completed)
        end
    end

    ---@param pid integer
    function Quest.setup(pid)
        if not Quest.quests[pid] then
            Quest.quests[pid] = {}
            local faction = Faction.getFaction(pid)
            if faction then
                faction:refreshQuests(pid)
            end
        end
    end

    local function refresh_player_quests(pid)
        quest_refresh_timer[pid] = nil
        local faction = Faction.getFaction(pid)
        if faction then
            quest_refresh_timer[pid] = TimerQueue:callDelayed(
                QUEST_REFRESH_PERIOD, refresh_player_quests, pid)
            faction:refreshQuests(pid)
        end
    end

    schedule_quest_refresh = function(pid)
        if quest_refresh_timer[pid] then
            TimerQueue:disableCallback(quest_refresh_timer[pid])
        end
        quest_refresh_timer[pid] = TimerQueue:callDelayed(
            QUEST_REFRESH_PERIOD, refresh_player_quests, pid)
    end

    ---@param pid integer
    ---@return boolean
    local function accept_quest(pid)
        local quest = pending_quest[pid]
        if not quest then return false end
        pending_quest[pid] = nil
        if not player_faction[pid] or active_quest[pid] or rotation_completed[pid]
            or not Quest.quests[pid] or Quest.quests[pid][quest.diff] ~= quest then
            DisplayTextToPlayer(Player(pid - 1), 0., 0., 'This contract offer has changed. Choose a current offer.')
            return false
        end

        active_quest[pid] = quest
        pending_quest[pid] = nil
        if view then
            view.questAccepted(pid, quest, Quest.quests[pid])
        end
        quest:on_accept(pid)
        StartSoundForPlayerBJ(Player(pid - 1), bj_questDiscoveredSound)
        if view and player_faction[pid] then
            view.refreshFaction(player_faction[pid], pid)
        end
        return false
    end

    local function complete_quest(pid, quest)
        quest:on_end(pid, true)
        active_quest[pid] = nil
        quest_progress[pid] = 0
        quest_unique_progress[pid] = nil
        completed_offers[pid] = completed_offers[pid] or {}
        completed_offers[pid][quest.id] = true
        rotation_completed[pid] = true
        AddCurrency(pid, FACTION, quest.faction_points)
        Faction.addReputation(pid, quest.reputation)
        DisplayTextToPlayer(Player(pid - 1), 0., 0., "|cffffcc00Faction quest complete:|r "
            .. quest.name .. "\n+" .. quest.faction_points .. " Faction Points")
        StartSoundForPlayerBJ(Player(pid - 1), bj_questCompletedSound)
        if view then
            view.questCompleted(pid, quest)
            view.refreshFaction(player_faction[pid], pid)
        end
        for index = 1, #quest_completion_actions do
            quest_completion_actions[index](pid, player_faction[pid], quest)
        end
        local faction = player_faction[pid]
        if faction then
            Faction.addMomentum(faction.id, QUEST_MOMENTUM_REWARD)
        end
    end

    ---Advances the active quest when an existing game activity reports progress.
    ---@param pid integer
    ---@param kind string
    ---@param amount? number
    function Quest.progress(pid, kind, amount)
        local quest = active_quest[pid]
        if not quest or quest.kind ~= kind then
            return false
        end

        amount = amount or 1
        if type(amount) ~= 'number' or amount <= 0 or amount >= math.huge or amount ~= amount then return false end
        local old_progress = quest_progress[pid]
        local progress = old_progress + math.min(quest.goal - old_progress, amount)
        quest_progress[pid] = progress
        -- Fractional progress is retained for normalized kill/healing goals,
        -- but presentation only needs to refresh when the visible integer moves.
        if view and (math.floor(progress) ~= math.floor(old_progress)
            or progress >= quest.goal) then
            view.refreshProgress(pid, quest, progress)
            view.refreshFaction(player_faction[pid], pid)
        end
        if progress >= quest.goal then
            complete_quest(pid, quest)
        end
        return true
    end

    ---Advances a quest only once for each distinct objective key.
    ---@param pid integer
    ---@param kind string
    ---@param key integer|string
    function Quest.progressUnique(pid, kind, key)
        local quest = active_quest[pid]
        if not quest or quest.kind ~= kind or key == nil then
            return false
        end
        local seen = quest_unique_progress[pid]
        if not seen then
            seen = {}
            quest_unique_progress[pid] = seen
        end
        if seen[key] then
            return false
        end
        seen[key] = true
        return Quest.progress(pid, kind)
    end

    ---@param pid integer
    ---@return Quest?
    ---@return integer
    function Quest.getActive(pid)
        return active_quest[pid], quest_progress[pid]
    end

    ---@param progress number
    ---@return string
    function Quest.formatProgress(progress)
        return tostring(math.floor((progress or 0.) + 0.0001))
    end

    ---@param pid integer
    ---@return number
    function Quest.getRotationRemaining(pid)
        local callback = quest_refresh_timer[pid]
        return callback and (TimerQueue:getRemaining(callback) or 0.) or 0.
    end

    ---@param pid integer
    ---@return boolean
    function Quest.canReroll(pid)
        return player_faction[pid] ~= nil
            and reroll_used[pid] ~= true
            and rotation_completed[pid] ~= true
            and GetCurrency(pid, FACTION) >= QUEST_REROLL_COST
    end

    ---@return integer
    function Quest.getRerollCost()
        return QUEST_REROLL_COST
    end

    ---Cancels the active quest and immediately rolls a new set of offers.
    ---@param pid integer
    ---@return boolean
    function Quest.reroll(pid)
        local faction = player_faction[pid]
        if not faction then
            return false
        end
        if reroll_used[pid] then
            DisplayTextToPlayer(Player(pid - 1), 0., 0.,
                "You have already rerolled this quest rotation.")
            return false
        end
        if rotation_completed[pid] then
            DisplayTextToPlayer(Player(pid - 1), 0., 0.,
                "Your faction quest is complete. New quests arrive with the next rotation.")
            return false
        end
        if GetCurrency(pid, FACTION) < QUEST_REROLL_COST then
            DisplayTextToPlayer(Player(pid - 1), 0., 0., "You need "
                .. QUEST_REROLL_COST .. " Faction Points to reroll quests.")
            return false
        end

        AddCurrency(pid, FACTION, -QUEST_REROLL_COST)
        reroll_used[pid] = true
        if active_quest[pid] then
            active_quest[pid]:on_end(pid, false)
        end
        active_quest[pid] = nil
        pending_quest[pid] = nil
        quest_progress[pid] = 0
        quest_unique_progress[pid] = nil
        -- A reroll changes the current offers without postponing the next
        -- scheduled rotation. That rotation unlocks the button again.
        faction:refreshQuests(pid, false)
        if view then
            view.refreshFaction(faction, pid)
            view.refreshRotation(pid)
        end
        return true
    end

    ---Leaves the current contract without rerolling offers or changing the rotation.
    function Quest.abandon(pid, expected)
        local quest = active_quest[pid]
        if not quest or (expected and expected ~= quest) then return false end
        active_quest[pid], pending_quest[pid], pending_abandon[pid] = nil, nil, nil
        quest_progress[pid], quest_unique_progress[pid] = 0, nil
        quest:on_end(pid, false)
        if view then
            for index, offer in ipairs(Quest.quests[pid] or {}) do view.refreshQuest(pid, index, offer) end
            view.refreshFaction(player_faction[pid], pid)
            view.refreshRotation(pid)
        end
        DisplayTextToPlayer(Player(pid - 1), 0., 0., 'Contract abandoned: ' .. quest.name .. '. Choose another available offer.')
        return true
    end

    local function abandon_quest(pid)
        local pending = pending_abandon[pid]
        pending_abandon[pid] = nil
        if not pending or pending.hero ~= Hero[pid] then return false end
        return Quest.abandon(pid, pending.quest)
    end

    ---@param pid integer
    ---@param index integer
    function Quest.select(pid, index)
        if type(index) ~= 'number' or index % 1 ~= 0 or index < 1 or index > 3 then return end
        local active = active_quest[pid]
        if active and active.diff == index then
            if view and view.promptAbandon and view.promptAbandon(active, pid, abandon_quest) then
                pending_abandon[pid] = {quest = active, hero = Hero[pid]}
            end
            return
        end
        local quest = Quest.quests[pid] and Quest.quests[pid][index]
        if quest and not active_quest[pid] and not rotation_completed[pid]
            and not (completed_offers[pid] and completed_offers[pid][quest.id])
            and view and view.promptQuest(quest, pid, accept_quest) then
            pending_quest[pid] = quest
        end
    end

    local QUEST_DIFF_EASY = 1
    local QUEST_DIFF_MEDIUM = 2
    local QUEST_DIFF_HARD = 3
    local generic_quests = {
        Quest.create(
            "Thinning the Ranks",
            "Defeat 50 level-appropriate enemies. Enemies below your level grant reduced progress.\n\n|cffffcc00Reward:|r 5 Faction Points",
            "ReplaceableTextures\\CommandButtons\\BTNOrcMeleeUpOne.blp",
            QUEST_DIFF_EASY,
            "kill_units", 50, 5, 5
        ),
        Quest.create(
            "Field Medic",
            "Restore health equal to 500% of allied heroes' Max Health. Only effective healing on another player's hero counts.\n\n|cffffcc00Reward:|r 10 Faction Points",
            "ReplaceableTextures\\CommandButtons\\BTNHeal.blp",
            QUEST_DIFF_MEDIUM,
            "heal_allies", 500, 10, 10
        ),
        Quest.create(
            "Apex Predators",
            "Help defeat 3 bosses within 20 levels of your hero. Endgame bosses always count.\n\n|cffffcc00Reward:|r 20 Faction Points",
            "ReplaceableTextures\\CommandButtons\\BTNMarkOfFire.blp",
            QUEST_DIFF_HARD,
            "kill_bosses", 3, 20, 20
        ),
    }

    ---Adds the faction-neutral quest pool to a faction's themed objectives.
    function Faction:addGenericQuests()
        for index = 1, #generic_quests do
            self:addQuest(generic_quests[index])
        end
    end

    local function on_rewarded_kill(pid, killed, _killer, quality, boss)
        Quest.progress(pid, "kill_units", quality)
        -- Requiring different unit types already prevents one-pack farming.
        -- A reward-quality cutoff would leave high-level heroes without four
        -- eligible overworld families, so variety hunts count every rewarded
        -- enemy type once.
        Quest.progressUnique(pid, "distinct_enemy_types", GetUnitTypeId(killed))
        local boss_data = boss and IsBoss(killed)
        if boss_data and Hero[pid]
            and boss_data:isQuestRelevant(GetHeroLevel(Hero[pid])) then
            Quest.progress(pid, "kill_bosses")
            Quest.progressUnique(pid, "distinct_bosses", boss_data.id)
        end
    end

    local function on_effective_heal(source, target, amount)
        if not source or not target then return end
        local pid = GetPlayerId(GetOwningPlayer(source)) + 1
        local target_pid = GetPlayerId(GetOwningPlayer(target)) + 1
        if pid > PLAYER_CAP or target_pid > PLAYER_CAP or pid == target_pid
            or target ~= Hero[target_pid] or not IsUnitAlly(target, Player(pid - 1)) then
            return
        end

        local max_health = math.max(1., BlzGetUnitMaxHP(target))
        Quest.progress(pid, "heal_allies", amount / max_health * 100.)
    end

    RewardNotifications.registerKillAction(on_rewarded_kill)
    ResourceChanges.registerHealAction(on_effective_heal)

    local function restore_faction(pid, hero)
        pending_faction[pid] = nil
        active_quest[pid] = nil
        quest_progress[pid] = 0
        Quest.quests[pid] = nil
        hero.faction_reputation = hero.faction_reputation or __jarray(0)
        local balances = ensure_faction_balances(hero)
        local has_new_balance = false
        for faction_id = 1, 6 do
            if (balances[faction_id] or 0) > 0 then
                has_new_balance = true
                break
            end
        end
        -- Saves created before faction-specific balances used one shared field.
        if not has_new_balance and (hero.faction_points or 0) > 0 then
            local legacy_faction = (hero.faction_id or 0) > 0 and hero.faction_id or 1
            balances[legacy_faction] = hero.faction_points
        end
        player_faction[pid] = Faction[hero.faction_id or 0]
        local faction = player_faction[pid]
        if faction then
            SetCurrency(pid, FACTION, balances[faction.id] or 0)
            schedule_quest_refresh(pid)
            Quest.setup(pid)
            faction.buff:add(Hero[pid], Hero[pid])
        else
            -- The HUD/shop currency represents only the active faction. Keep
            -- saved balances inaccessible until that faction is joined.
            SetCurrency(pid, FACTION, 0)
        end
    end

    local function clear_player(pid)
        selection_requests[pid] = nil
        player_faction[pid] = nil
        pending_faction[pid] = nil
        clear_quest_state(pid)
        if faction_switch_timer[pid] then
            TimerQueue:disableCallback(faction_switch_timer[pid])
            faction_switch_timer[pid] = nil
        end
    end

    ---Leaves the active faction without a switch cooldown. Development only.
    ---Saved reputation and the faction's unspent point balance are preserved.
    ---@param pid integer
    ---@return boolean
    function Faction.leaveForTesting(pid)
        if not DEV_ENABLED then return false end
        local faction = player_faction[pid]
        local hero = hero_data(pid)
        if not faction or not hero or not Hero[pid] then return false end

        ensure_faction_balances(hero)[faction.id] = GetCurrency(pid, FACTION)
        hero.faction_id = 0
        local buff = faction.buff:get(nil, Hero[pid])
        if buff then buff:remove() end
        clear_player(pid)
        SetCurrency(pid, FACTION, 0)
        Weather.refreshUnit(Hero[pid])
        if view then view.close(pid) end
        return true
    end

    local function on_currency_changed(pid, currency, amount)
        if currency ~= FACTION then return end
        local faction = player_faction[pid]
        local hero = hero_data(pid)
        if faction and hero then
            ensure_faction_balances(hero)[faction.id] = amount
        end
    end

    Profile.registerHeroLoadedAction(restore_faction)
    RegisterCurrencyChangedAction(on_currency_changed)
    local user = User.first
    while user do
        EVENT_ON_CLEANUP:register_action(user.id, clear_player)
        user = user.next
    end
end, Debug and Debug.getLine())
