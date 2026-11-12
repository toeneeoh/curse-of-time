-- Shared local visibility of the native command bar and its mouse listeners.
OnInit.final('NativeCommandCard', function(Require)
    Require('Frames')

    local bar = BlzGetFrameByName('CommandBarFrame', 0)
    local gate = BlzCreateFrameByType('SIMPLEFRAME', 'NativeCommandCardGate',
        BlzGetFrameByName('ConsoleUI', 0), '', 0)
    BlzFrameSetParent(bar, gate)
    BlzFrameSetVisible(gate, true)
    local hidden_by = {}

    NativeCommandCard = {}

    ---Call from local presentation code. Each overlay releases only its own
    ---claim, so an NPC refresh cannot uncover native input over Spell View.
    ---@param owner string
    ---@param hidden boolean
    function NativeCommandCard.setHidden(owner, hidden)
        if (hidden_by[owner] == true) == hidden then return end
        hidden_by[owner] = hidden and true or nil
        BlzFrameSetVisible(gate, next(hidden_by) == nil)
    end
end, Debug and Debug.getLine())
