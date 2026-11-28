-- Selection-specific armor and portrait health presentation.
OnInit.final("NpcInfoPanel", function(Require)
    Require('Frames')
    Require('FrameHelpersSelection')
    Require('NpcPresentation')
    Require('UnitTable')

    NpcInfoPanel = {}
    local armor = BlzGetFrameByName("SimpleInfoPanelIconArmor", 2)
    local parent = BlzFrameGetParent(armor)
    local gate = BlzCreateFrameByType("SIMPLEFRAME", "NpcArmorVisibility", parent, "", 0)
    BlzFrameSetAllPoints(gate, parent)
    BlzFrameSetParent(armor, gate)
    local detail = BlzGetFrameByName("SimpleInfoPanelUnitDetail", 0)
    local armor_hidden, health_hidden = false, false

    -- Called by the existing native-stat-panel timer. Local selection is used
    -- solely for frame visibility; it never drives unit mutations or timers.
    function NpcInfoPanel.refresh()
        local selected = GetMainSelectedUnit()
        local npc = NpcPresentation.isNPC(selected)
        local hide_armor = npc and BlzFrameIsVisible(detail)
        if hide_armor ~= armor_hidden then
            armor_hidden = hide_armor
            -- The engine can show/hide the armor frame on selection; it does
            -- not control this wrapper, so the whole row stays hidden for NPCs.
            BlzFrameSetVisible(gate, not hide_armor)
        end
        -- Reading Unit through its metatable would create gameplay state locally.
        local data = selected and rawget(Unit, selected)
        local hide_health = (npc and BlzIsUnitInvulnerable(selected)) or (data and data.hidehp) == true
        if hide_health ~= health_hidden then
            health_hidden = hide_health
            BlzFrameSetVisible(HIDE_HEALTH_FRAME, hide_health)
        end
    end
end, Debug and Debug.getLine())
