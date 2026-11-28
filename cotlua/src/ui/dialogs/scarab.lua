-- Compact objective and lantern status. Only the sync receiver changes gameplay.
OnInit.final('ScarabExpeditionView', function(Require)
    Require('ScarabDungeon')
    Require('Frames')
    Require('FactionView')
    Require('FrameHelpers')
    Require('PlayerSync')
    Require('TimerQueue')
    local dungeon = DUNGEON_SCARAB
    local frame = BlzCreateFrame('ListBoxWar3', BlzGetFrameByName('ConsoleUIBackdrop', 0), 0, 0)
    BlzFrameSetLevel(frame, 15)
    BlzFrameSetEnable(frame, false); BlzFrameSetVisible(frame, false)
    local hint = BlzCreateFrameByType('TEXT', '', frame, '', 0)
    BlzFrameSetPoint(hint, FRAMEPOINT_TOPLEFT, frame, FRAMEPOINT_TOPLEFT, .012, -.01)
    BlzFrameSetSize(hint, .256, .023)
    BlzFrameSetTextAlignment(hint, TEXT_JUSTIFY_TOP, TEXT_JUSTIFY_LEFT)
    BlzFrameSetScale(hint, .9); BlzFrameSetEnable(hint, false)
    local lantern_status = BlzCreateFrameByType('TEXT', '', frame, '', 0)
    BlzFrameSetPoint(lantern_status, FRAMEPOINT_TOPLEFT, frame, FRAMEPOINT_TOPLEFT, .012, -.031)
    BlzFrameSetSize(lantern_status, .256, .017)
    BlzFrameSetTextAlignment(lantern_status, TEXT_JUSTIFY_MIDDLE, TEXT_JUSTIFY_LEFT)
    BlzFrameSetScale(lantern_status, .85)
    BlzFrameSetEnable(lantern_status, false)
    local function send(pass)
        local player, clicked = GetTriggerPlayer(), BlzGetTriggerFrame()
        BlzFrameSetEnable(clicked, false); BlzFrameSetEnable(clicked, true)
        if player == GetLocalPlayer() then
            local pid = GetPlayerId(player) + 1
            local view = dungeon:view(pid)
            if view and pass and view.can_pass then
                local ally = GetMainSelectedUnit()
                local target = ally and GetPlayerId(GetOwningPlayer(ally)) + 1
                if target and target ~= pid and Hero[target] == ally then
                    BlzSendSyncData('scarab_run', 'pass:' .. view.id .. ':' .. target)
                else
                    DisplayTimedTextToPlayer(player, 0., 0., 6., 'Select a nearby expedition hero to pass the lantern.')
                end
            elseif view and not pass and view.action then
                BlzSendSyncData('scarab_run', view.action .. ':' .. view.id)
            end
        end
        return false
    end
    local function button(pass)
        local control = BlzCreateFrameByType('GLUETEXTBUTTON', '', frame, 'ScriptDialogButton', NextFrameCreateContext())
        BlzFrameSetSize(control, .12, .025)
        local trigger = CreateTrigger(); BlzTriggerRegisterFrameEvent(trigger, control, FRAMEEVENT_CONTROL_CLICK)
        TriggerAddCondition(trigger, Condition(function() return send(pass) end))
        return control
    end
    local advance, pass = button(false), button(true)
    BlzFrameSetText(pass, 'Pass Lantern')
    local last_height, last_pair, last_anchor
    TimerQueue:callPeriodically(.25, nil, function()
        local view = dungeon:view(GetPlayerId(GetLocalPlayer()) + 1)
        BlzFrameSetVisible(frame, view ~= nil)
        if not view then return end
        local anchor = BlzFrameIsVisible(FACTION_EVENT_HUD) and FACTION_EVENT_HUD or RESOURCE_BAR
        if anchor ~= last_anchor then
            last_anchor = anchor
            BlzFrameClearAllPoints(frame)
            BlzFrameSetPoint(frame, FRAMEPOINT_TOP, anchor, FRAMEPOINT_BOTTOM, 0., -.012)
        end
        BlzFrameSetText(hint, view.objective)
        local has_action, can_pass = view.action ~= nil, view.can_pass == true
        local status = view.lantern_status or ''
        BlzFrameSetVisible(lantern_status, status ~= '')
        BlzFrameSetText(lantern_status, status)
        BlzFrameSetVisible(advance, has_action)
        BlzFrameSetVisible(pass, can_pass)
        if has_action then BlzFrameSetText(advance, view.label) end
        local paired = has_action and can_pass
        if paired ~= last_pair then
            last_pair = paired
            for _, control in ipairs({advance, pass}) do
                BlzFrameClearAllPoints(control)
                local x = paired and (control == advance and -.065 or .065) or 0.
                BlzFrameSetPoint(control, FRAMEPOINT_BOTTOM, frame, FRAMEPOINT_BOTTOM, x, .007)
            end
        end
        local height = (status ~= '' and .053 or .034) + ((has_action or can_pass) and .029 or 0.)
        if height ~= last_height then
            last_height = height
            BlzFrameSetSize(frame, .28, height)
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
