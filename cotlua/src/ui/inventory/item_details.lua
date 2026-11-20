-- Item details presentation. Item runtime supplies display data only.

OnInit.final("ItemDetails", function(Require)
    Require('Frames')
    Require('Hotkeys')
    Require('SimpleButton')

    local WIDTH = 0.31
    local HEIGHT = 0.35
    local HEADER_HEIGHT = 0.06
    local PADDING = 0.018
    local VIEW_HEIGHT = HEIGHT - HEADER_HEIGHT - 0.018
    local VIEW_WIDTH = WIDTH - PADDING * 2.
    local SCROLLBAR_WIDTH = 0.012
    local SCROLL_TEXT_WIDTH = VIEW_WIDTH - SCROLLBAR_WIDTH - 0.004

    local frame = BlzCreateFrame("ListBoxWar3", BlzGetFrameByName("ConsoleUIBackdrop", 0), 0, 0)
    local icon = BlzCreateFrameByType("BACKDROP", "", frame, "", 0)
    local title = BlzCreateFrame("TitleText", frame, 0, 0)
    local text = BlzCreateFrameByType("TEXT", "", frame, "", 0)
    local scroll_input = BlzCreateFrameByType("BUTTON", "", frame, "", 0)
    local scrollbar = BlzCreateFrameByType("SLIDER", "", frame, "QuestMainListScrollBar", 0)
    local lines = {}
    local first, last_first = 1, 1

    BlzFrameSetAbsPoint(frame, FRAMEPOINT_TOP, 0.41, 0.52)
    BlzFrameSetSize(frame, WIDTH, HEIGHT)
    BlzFrameSetEnable(frame, false)
    BlzFrameSetLevel(frame, 20)

    BlzFrameSetSize(icon, 0.038, 0.038)
    BlzFrameSetPoint(icon, FRAMEPOINT_TOPLEFT, frame, FRAMEPOINT_TOPLEFT, PADDING, -0.014)
    BlzFrameSetEnable(icon, false)

    BlzFrameSetPoint(title, FRAMEPOINT_LEFT, icon, FRAMEPOINT_RIGHT, 0.010, 0.)
    BlzFrameSetSize(title, WIDTH - 0.05, 0.)
    BlzFrameSetTextAlignment(title, TEXT_JUSTIFY_MIDDLE, TEXT_JUSTIFY_LEFT)
    BlzFrameSetScale(title, 0.8)
    BlzFrameSetEnable(title, false)

    BlzFrameSetPoint(scroll_input, FRAMEPOINT_TOPLEFT, frame, FRAMEPOINT_TOPLEFT, PADDING, -HEADER_HEIGHT)
    BlzFrameSetSize(scroll_input, SCROLL_TEXT_WIDTH, VIEW_HEIGHT)
    BlzFrameSetLevel(scroll_input, 21)
    BlzFrameSetVisible(scroll_input, false)
    BlzFrameClearAllPoints(scrollbar)
    BlzFrameSetPoint(scrollbar, FRAMEPOINT_TOPRIGHT, frame, FRAMEPOINT_TOPRIGHT, -PADDING, -HEADER_HEIGHT)
    BlzFrameSetSize(scrollbar, SCROLLBAR_WIDTH, VIEW_HEIGHT)
    BlzFrameSetStepSize(scrollbar, 1.)
    BlzFrameSetLevel(scrollbar, 22)
    BlzFrameSetVisible(scrollbar, false)

    BlzFrameSetPoint(text, FRAMEPOINT_TOPLEFT, frame, FRAMEPOINT_TOPLEFT, PADDING, -HEADER_HEIGHT)
    BlzFrameSetFont(text, "MasterFont", 0.010, 0)
    BlzFrameSetTextAlignment(text, TEXT_JUSTIFY_TOP, TEXT_JUSTIFY_LEFT)
    BlzFrameSetEnable(text, false)
    BlzFrameSetVisible(frame, false)

    ItemDetails = {}

    function ItemDetails.hide(pid)
        if GetLocalPlayer() == Player(pid - 1) then
            BlzFrameSetVisible(frame, false)
        end
    end

    local function close()
        local clicked = BlzGetTriggerFrame()
        BlzFrameSetEnable(clicked, false)
        BlzFrameSetEnable(clicked, true)
        ItemDetails.hide(GetPlayerId(GetTriggerPlayer()) + 1)
    end

    SimpleButton.create(frame, "ReplaceableTextures\\CommandButtons\\BTNCancel.blp", 0.018, 0.018,
        FRAMEPOINT_TOPRIGHT, FRAMEPOINT_TOPRIGHT, -0.018, -0.018, close,
        "Close", FRAMEPOINT_BOTTOM, FRAMEPOINT_TOP, 0., 0.01)
    AddToEsc(ItemDetails.hide)

    local function show_lines(from, to)
        BlzFrameSetText(text, table.concat(lines, "|n", from, to))
        return BlzFrameGetHeight(text) <= VIEW_HEIGHT
    end

    local function refresh()
        local last = first
        while last < #lines and show_lines(first, last + 1) do
            last = last + 1
        end
        show_lines(first, last)
    end

    local function scroll_to(line)
        line = math.max(1, math.min(line, last_first))
        if first == line then return end
        first = line
        refresh()
    end

    local wheel_trigger = CreateTrigger()
    BlzTriggerRegisterFrameEvent(wheel_trigger, scroll_input, FRAMEEVENT_MOUSE_WHEEL)
    BlzTriggerRegisterFrameEvent(wheel_trigger, scrollbar, FRAMEEVENT_MOUSE_WHEEL)
    TriggerAddAction(wheel_trigger, function()
        if GetLocalPlayer() ~= GetTriggerPlayer() or not BlzFrameIsVisible(frame) or last_first == 1 then return end
        local delta = BlzGetTriggerFrameValue()
        if delta == 0. then return end
        local clicked = BlzGetTriggerFrame()
        BlzFrameSetEnable(clicked, false)
        BlzFrameSetEnable(clicked, true)
        scroll_to(first + (delta < 0. and 1 or -1))
        BlzFrameSetValue(scrollbar, last_first - first + 1)
    end)

    local slider_trigger = CreateTrigger()
    BlzTriggerRegisterFrameEvent(slider_trigger, scrollbar, FRAMEEVENT_SLIDER_VALUE_CHANGED)
    TriggerAddAction(slider_trigger, function()
        if GetLocalPlayer() == GetTriggerPlayer() and BlzFrameIsVisible(frame) and BlzFrameIsVisible(scrollbar) then
            scroll_to(last_first + 1 - math.floor(BlzFrameGetValue(scrollbar) + 0.5))
        end
    end)

    function ItemDetails.show(pid, name, item_icon, description)
        if GetLocalPlayer() ~= Player(pid - 1) then
            return
        end

        BlzFrameSetText(title, "|cffffffff" .. name .. "|r")
        BlzFrameSetTexture(icon, item_icon, 0, true)

        lines = {}
        for line in (description .. "|n"):gmatch("(.-)|n") do
            lines[#lines + 1] = line
        end
        BlzFrameSetVisible(frame, true)
        BlzFrameSetVisible(scroll_input, false)
        BlzFrameSetVisible(scrollbar, false)
        BlzFrameSetSize(text, VIEW_WIDTH, 0.)
        first, last_first = 1, 1
        if show_lines(1, #lines) then return end

        BlzFrameSetSize(text, SCROLL_TEXT_WIDTH, 0.)
        -- Stop at the last full viewport, with the final socket or stat in view.
        last_first = #lines
        while last_first > 1 and show_lines(last_first - 1, #lines) do
            last_first = last_first - 1
        end
        refresh()
        if last_first > 1 then
            BlzFrameSetMinMaxValue(scrollbar, 1., last_first)
            BlzFrameSetValue(scrollbar, last_first)
            BlzFrameSetVisible(scroll_input, true)
            BlzFrameSetVisible(scrollbar, true)
        end
    end
end, Debug and Debug.getLine())
