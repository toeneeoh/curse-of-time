-- Session-owned PvP state. Player IDs, hero identities and delayed work agree.
OnInit.final("PVP", function(Require)
    Require('Users')
    Require('Events')
    Require('ItemEventRegistry')
    Require('NPCInteractions')
    Require('SimpleButton')
    Require('TimerQueue')
    Require('Profile')
    Require('UnitTable')

    PVP = {}
    local FFA = 1
    local arenas, members, queued, queue_heroes = {{}, {}, {}}, {}, {}, {}
    local spawn = {[2] = {gg_rct_Arena1Spawn1, gg_rct_Arena1Spawn2, 270, 90},
        [3] = {gg_rct_Arena3Spawn1, gg_rct_Arena3Spawn2, 0, 180}}
    local on_death
    local exit_button = SimpleButton.create(BlzGetOriginFrame(ORIGIN_FRAME_WORLD_FRAME, 0),
        'war3mapImported\\ExitButton.blp', .03, .015, FRAMEPOINT_TOP, FRAMEPOINT_TOP, 0., .015)
    BlzFrameClearAllPoints(exit_button.frame)
    BlzFrameSetPoint(exit_button.frame, FRAMEPOINT_CENTER, BlzGetOriginFrame(ORIGIN_FRAME_WORLD_FRAME, 0), FRAMEPOINT_CENTER, 0, -.154)
    BlzFrameSetVisible(exit_button.frame, false)

    local function say(pid, text) DisplayTextToPlayer(Player(pid - 1), 0, 0, text) end
    local function show_exit(pid, flag)
        if GetLocalPlayer() == Player(pid - 1) then BlzFrameSetVisible(exit_button.frame, flag) end
    end
    local function current(record)
        return record and members[record.pid] == record and Hero[record.pid] == record.hero
            and GetUnitTypeId(record.hero) ~= 0
    end
    local function eligible(pid)
        local hero, profile = Hero[pid], Profile[pid]
        return hero and UnitAlive(hero) and not Unit[hero].busy and not members[pid]
            and not (profile and profile.save_pending)
            and IsUnitInRangeXY(hero, -1900., 1100., 1000.)
    end
    local function refresh_alliances()
        local user = User.first
        while user do
            local other = user.next
            while other do
                local a, b = members[user.id], members[other.id]
                local enemies = a and b and a.session == b.session
                local state = enemies and bj_ALLIANCE_UNALLIED or bj_ALLIANCE_ALLIED_VISION
                SetPlayerAllianceStateBJ(user.player, other.player, state)
                SetPlayerAllianceStateBJ(other.player, user.player, state)
                other = other.next
            end
            user = user.next
        end
    end
    local function temporary_invulnerability(record, enabled)
        if enabled then
            if GetUnitAbilityLevel(record.hero, ABIL_AVUL) == 0 then
                record.invulnerable = true
                UnitAddAbility(record.hero, ABIL_AVUL)
            end
        elseif record.invulnerable then
            UnitRemoveAbility(record.hero, ABIL_AVUL)
            record.invulnerable = false
        end
    end
    local function release(record, heal)
        if members[record.pid] ~= record then return end
        members[record.pid] = nil
        if record.session.arena == FFA then
            for index, member in ipairs(record.session.players) do
                if member == record then table.remove(record.session.players, index); break end
            end
            if #record.session.players == 0 then arenas[FFA] = {} end
        end
        EVENT_ON_FATAL_DAMAGE:unregister_unit_action(record.hero, on_death)
        show_exit(record.pid, false)
        if Hero[record.pid] == record.hero and GetUnitTypeId(record.hero) ~= 0 then
            temporary_invulnerability(record, false)
            PauseUnit(record.hero, false)
            SetUnitAnimation(record.hero, 'stand')
            DisableBackpackTeleports(record.pid, false)
            if heal then SetWidgetLife(record.hero, BlzGetUnitMaxHP(record.hero)) end
            MoveHero(record.pid, TOWN_CENTER_X, TOWN_CENTER_Y)
        end
    end
    local function finish(session, heal)
        if session.closed then return end
        session.closed = true
        for _, record in ipairs(session.players) do release(record, heal) end
        if arenas[session.arena] == session then arenas[session.arena] = {} end
        refresh_alliances()
    end
    function PVP.getArena(pid) return members[pid] and members[pid].session.arena or nil end
    function PVP.getQueuedArena(pid) return queued[pid] end
    function PVP.leave(pid)
        queued[pid], queue_heroes[pid] = nil, nil
        local record = members[pid]
        if not record then return false end
        if record.session.arena == FFA then
            release(record, true)
            refresh_alliances()
        else
            finish(record.session, true)
        end
        return true
    end
    local function join(session, pid)
        local record = {pid = pid, hero = Hero[pid], session = session}
        queued[pid], queue_heroes[pid] = nil, nil
        members[pid] = record
        session.players[#session.players + 1] = record
        CleanupSummons(Player(pid - 1))
        DisableBackpackTeleports(pid, true)
        EVENT_ON_FATAL_DAMAGE:register_unit_action(record.hero, on_death)
        show_exit(pid, true)
        return record
    end
    local function countdown(session, seconds)
        if session.closed then return end
        for _, record in ipairs(session.players) do
            if not current(record) or not UnitAlive(record.hero) then finish(session, false); return end
        end
        if seconds == 0 then
            for _, record in ipairs(session.players) do
                temporary_invulnerability(record, false)
                PauseUnit(record.hero, false)
                say(record.pid, 'FIGHT!')
                SoundHandler('Sound\\Interface\\GameFound.wav', false, Player(record.pid - 1), nil)
            end
            session.fighting = true
            return
        end
        for _, record in ipairs(session.players) do
            say(record.pid, seconds .. '...')
            SoundHandler('Sound\\Interface\\BattleNetTick.wav', false, Player(record.pid - 1), nil)
        end
        TimerQueue:callDelayed(1., countdown, session, seconds - 1)
    end
    local function watch_queue(pid, ticket)
        if queue_heroes[pid] ~= ticket then return end
        if not eligible(pid) or Hero[pid] ~= ticket.hero then
            queued[pid], queue_heroes[pid] = nil, nil
            say(pid, 'You have left the PvP queue. Return to the arena entrance to join again.')
        else
            TimerQueue:callDelayed(1., watch_queue, pid, ticket)
        end
    end
    function PVP.queue(pid, arena)
        if type(arena) ~= 'number' or arena % 1 ~= 0 or arena < 1 or arena > 3 then return false, 'Choose a valid arena.' end
        if not eligible(pid) then return false, 'A living, available hero must be near the arena entrance.' end
        if arena == FFA then
            local x, y
            for _ = 1, 64 do
                local px = GetRandomReal(GetRectMinX(gg_rct_Arena2), GetRectMaxX(gg_rct_Arena2))
                local py = GetRandomReal(GetRectMinY(gg_rct_Arena2), GetRectMaxY(gg_rct_Arena2))
                if IsTerrainWalkable(px, py) then x, y = px, py; break end
            end
            if not x then return false, 'No safe arena spawn is available. Try again shortly.' end
            local session = arenas[FFA]
            if not session.players then session = {arena = FFA, players = {}, fighting = true}; arenas[FFA] = session end
            join(session, pid)
            MoveHero(pid, x, y)
            refresh_alliances()
            say(pid, 'Use EXIT to leave the arena.')
            return true
        end
        if arenas[arena].players then return false, 'This arena is occupied.' end
        local opponent
        local user = User.first
        while user do
            if user.id ~= pid and queued[user.id] == arena then
                if queue_heroes[user.id] and queue_heroes[user.id].hero == Hero[user.id]
                    and eligible(user.id) then opponent = user.id; break end
                queued[user.id], queue_heroes[user.id] = nil, nil
            end
            user = user.next
        end
        if not opponent then
            if queued[pid] ~= arena or not queue_heroes[pid] or queue_heroes[pid].hero ~= Hero[pid] then
                queued[pid], queue_heroes[pid] = arena, {hero = Hero[pid]}
                TimerQueue:callDelayed(1., watch_queue, pid, queue_heroes[pid])
            end
            say(pid, 'Waiting for an opponent. Stay near the arena entrance.')
            return true
        end
        local session = {arena = arena, players = {}}
        arenas[arena] = session
        local a, b = join(session, pid), join(session, opponent)
        local positions = spawn[arena]
        local first, second = positions[1], positions[2]
        if GetRandomInt(0, 1) == 1 then first, second = second, first end
        for i, record in ipairs({a,b}) do
            local rect = i == 1 and first or second
            temporary_invulnerability(record, true)
            MoveHero(record.pid, GetRectCenterX(rect), GetRectCenterY(rect))
            BlzSetUnitFacingEx(record.hero, positions[i + 2])
            PauseUnit(record.hero, true)
            say(record.pid, 'Use EXIT to forfeit the duel.')
        end
        refresh_alliances()
        countdown(session, 3)
        return true
    end
    on_death = function(killed, killer, amount)
        local pid = GetPlayerId(GetOwningPlayer(killed)) + 1
        local record = members[pid]
        if not current(record) or record.hero ~= killed then return end
        local session = record.session
        if record.finishing or session.finishing then amount.value = 0; return end
        if not session.fighting then amount.value = 0; return end
        amount.value = 0
        record.finishing = true
        if session.arena ~= FFA then session.finishing = true end
        UnitRemoveBuffs(killed, true, true)
        Buff.dispelAll(killed)
        for _, participant in ipairs(session.arena == FFA and {record} or session.players) do
            if current(participant) then
                temporary_invulnerability(participant, true)
                PauseUnit(participant.hero, true)
            end
        end
        SetUnitAnimation(killed, 'death')
        local user = User[pid - 1]
        DisplayTextToForce(FORCE_PLAYING, (user and user.nameColored or 'A hero') .. ' was defeated in PvP.')
        TimerQueue:callDelayed(3., function()
            if not current(record) then return end
            if session.arena == FFA then release(record, true); refresh_alliances()
            else finish(session, true) end
        end)
    end
    exit_button:onClick(function()
        local pid = GetPlayerId(GetTriggerPlayer()) + 1
        if GetLocalPlayer() == Player(pid - 1) then
            local frame = BlzGetTriggerFrame()
            BlzFrameSetEnable(frame, false)
            BlzFrameSetEnable(frame, true)
        end
        PVP.leave(pid)
    end)
    NPCInteractions.add(FourCC('H03B'), {key = 'enter_pvp', name = 'PvP Arenas',
        icon = 'ReplaceableTextures\\CommandButtons\\BTNUndeadCaptureFlag.blp', run = function(pid)
        local dw = DialogWindow.create(pid, 'Choose an arena.', function(dialog, index)
            if index ~= -1 then
                local ok, reason = PVP.queue(pid, index)
                if not ok then say(pid, reason) end
                dialog:destroy()
            end
            return false
        end)
        dw:addButton('Wastelands [FFA]')
        dw:addButton('Pandaren Forest [Duel]')
        dw:addButton('Ice Cavern [Duel]')
        dw:display()
    end})
    local user = User.first
    while user do
        EVENT_ON_CLEANUP:register_action(user.id, PVP.leave)
        user = user.next
    end
end, Debug and Debug.getLine())
