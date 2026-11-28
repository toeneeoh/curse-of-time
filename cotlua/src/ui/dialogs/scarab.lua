-- Contextual expedition actions. Only the sync receiver changes gameplay.
OnInit.final('ScarabExpeditionView', function(Require)
    Require('ScarabDungeon')
    Require('ScarabCrawl')
    Require('Frames')
    Require('FrameHelpers')
    Require('PlayerSync')
    Require('TimerQueue')
    local dungeon = DUNGEON_SCARAB
    local parent = BlzGetFrameByName('ConsoleUIBackdrop', 0)
    local center_x, bottom_y = .4, .157
    local function local_view(player)
        local pid = GetPlayerId(player) + 1
        if ScarabCrawl.lanternBearer() ~= pid then return dungeon:view(pid) end
        local ally = GetMainSelectedUnit()
        local target = ally and GetPlayerId(GetOwningPlayer(ally)) + 1
        return dungeon:view(pid, target and Hero[target] == ally and target or nil)
    end
    local function send(pass)
        local player, clicked = GetTriggerPlayer(), BlzGetTriggerFrame()
        BlzFrameSetEnable(clicked, false); BlzFrameSetEnable(clicked, true)
        if player == GetLocalPlayer() then
            local view = local_view(player)
            if view and pass and view.pass_target then
                BlzSendSyncData('scarab_run', 'pass:' .. view.id .. ':' .. view.pass_target)
            elseif view and not pass and view.action then
                BlzSendSyncData('scarab_run', view.action .. ':' .. view.id)
            end
        end
        return false
    end
    local function button(pass)
        local control = BlzCreateFrameByType('GLUETEXTBUTTON', '', parent, 'ScriptDialogButton', NextFrameCreateContext())
        BlzFrameSetSize(control, .12, .025)
        BlzFrameSetLevel(control, 15)
        BlzFrameSetAbsPoint(control, FRAMEPOINT_BOTTOM, center_x, bottom_y)
        BlzFrameSetVisible(control, false)
        local trigger = CreateTrigger(); BlzTriggerRegisterFrameEvent(trigger, control, FRAMEEVENT_CONTROL_CLICK)
        TriggerAddCondition(trigger, Condition(function() return send(pass) end))
        return control
    end
    local advance, pass = button(false), button(true)
    BlzFrameSetText(pass, 'Pass Lantern')
    local last_label, last_pair
    TimerQueue:callPeriodically(.25, nil, function()
        local view = local_view(GetLocalPlayer())
        local has_action, can_pass = view and view.action ~= nil or false, view and view.pass_target ~= nil or false
        if has_action and view.label ~= last_label then
            last_label = view.label
            BlzFrameSetText(advance, last_label)
        end
        BlzFrameSetVisible(advance, has_action)
        BlzFrameSetVisible(pass, can_pass)
        local paired = has_action and can_pass
        if paired ~= last_pair then
            last_pair = paired
            local offset = paired and .065 or 0.
            BlzFrameClearAllPoints(advance)
            BlzFrameClearAllPoints(pass)
            BlzFrameSetAbsPoint(advance, FRAMEPOINT_BOTTOM, center_x - offset, bottom_y)
            BlzFrameSetAbsPoint(pass, FRAMEPOINT_BOTTOM, center_x + offset, bottom_y)
        end
    end)
    SyncCallback('scarab_run', function()
        local player, data = GetTriggerPlayer(), BlzGetTriggerSyncData()
        local pid = GetPlayerId(player) + 1
        local run_id, target = data:match('^pass:(%d+):(%d+)$')
        if run_id then
            local ok, reason = dungeon:passLantern(pid, tonumber(run_id), tonumber(target))
            if not ok and reason then DisplayTimedTextToPlayer(player, 0., 0., 6., reason) end
        else
            local action, id = data:match('^(%a+):(%d+)$')
            if action then dungeon:act(pid, action, tonumber(id)) end
        end
        return false
    end)
end, Debug and Debug.getLine())
