OnInit.final("WaypointView", function(Require)
    Require('Waypoints')
    Require('OverworldSites')
    Require('Frames')
    Require('Hotkeys')
    Require('SimpleButton')

    local W, UI = Waypoints, {}
    -- These fields are presentation only; shared travel validation never reads them.
    local origin, generation, serial
    local parent = BlzGetOriginFrame(ORIGIN_FRAME_GAME_UI, 0)
    local frame = BlzCreateFrame("EscMenuBackdrop", parent, 0, 0)
    BlzFrameSetAbsPoint(frame, FRAMEPOINT_CENTER, .4, .34)
    BlzFrameSetSize(frame, .275, .175)
    BlzFrameSetLevel(frame, 60)
    BlzFrameSetVisible(frame, false)
    local sound = CreateSound("Sound\\Interface\\MouseClick1.wav", false, false, false, 0, 0, "")
    local rows = {}
    function UI.close(pid)
        if GetLocalPlayer() ~= Player(pid - 1) then return end
        origin, generation, serial = nil, nil, nil
        BlzFrameSetVisible(frame, false)
    end
    function UI.refresh(pid)
        if GetLocalPlayer() ~= Player(pid - 1) or not origin then return end
        if generation ~= W.getGeneration(pid) or not W.isNear(pid, origin) then UI.close(pid); return end
        serial = W.getSerial(pid)
        for index, site in ipairs(OverworldSites) do
            local unlocked = W.isUnlocked(pid, index)
            local suffix = index == origin and " (Here)" or not unlocked and " (Undiscovered)" or ""
            BlzFrameSetText(rows[index], (unlocked and "|cffffffff" or "|cff888888") .. site.name .. suffix .. "|r")
            BlzFrameSetEnable(rows[index], W.canTravel(pid, origin, index))
        end
    end
    function UI.open(pid, index)
        if GetLocalPlayer() ~= Player(pid - 1) then return end
        origin, generation, serial = index, W.getGeneration(pid), W.getSerial(pid)
        UI.refresh(pid)
        BlzFrameSetVisible(frame, origin ~= nil)
        if not GetSoundIsPlaying(sound) then StartSound(sound) end
    end
    for index = 1, #OverworldSites do
        local destination = index
        local button = BlzCreateFrameByType("GLUETEXTBUTTON", "", frame, "ScriptDialogButton", 0)
        rows[index] = button
        BlzFrameSetPoint(button, FRAMEPOINT_TOPLEFT, frame, FRAMEPOINT_TOPLEFT, .025, -.025 - (index - 1) * .032)
        BlzFrameSetSize(button, .225, .027)
        local trigger = CreateTrigger()
        BlzTriggerRegisterFrameEvent(trigger, button, FRAMEEVENT_CONTROL_CLICK)
        TriggerAddAction(trigger, function()
            local pid = GetPlayerId(GetTriggerPlayer()) + 1
            if GetLocalPlayer() ~= Player(pid - 1) then return end
            local clicked = BlzGetTriggerFrame()
            BlzFrameSetEnable(clicked, false)
            BlzFrameSetEnable(clicked, true)
            if not origin or not W.canTravel(pid, origin, destination) then return end
            if not GetSoundIsPlaying(sound) then StartSound(sound) end
            BlzSendSyncData("waypoint", generation .. ":" .. serial .. ":" .. origin .. ":" .. destination)
        end)
    end
    SimpleButton.create(frame, "ReplaceableTextures\\CommandButtons\\BTNCancel.blp", .018, .018,
        FRAMEPOINT_TOPRIGHT, FRAMEPOINT_TOPRIGHT, -.007, -.007, function()
            local pid = GetPlayerId(GetTriggerPlayer()) + 1
            if GetLocalPlayer() == Player(pid - 1) then
                if not GetSoundIsPlaying(sound) then StartSound(sound) end
                UI.close(pid)
            end
            return false
        end, "Close", FRAMEPOINT_BOTTOM, FRAMEPOINT_TOP, 0., .01)
    AddToEsc(UI.close)
    W.registerView(UI)
end, Debug and Debug.getLine())
