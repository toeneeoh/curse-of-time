--[[
    commands.lua

    A library that defines player chat commands
]]

OnInit.final("Commands", function(Require)
    Require('Users')
    Require('Profile')
    Require('Frames')
    Require('HelpText')
    Require('Tutorial')
    Require('Dungeons')
    Require('DungeonReadyView')

    local vote_yay  = 0
    local vote_nay  = 0
    local vk_target = 0
    local vk_source = 0
    local HINT_PLAYERS = {}

    IS_AUTO_ATTACK_OFF = {} ---@type boolean[] 
    IS_BASE_DESTROYED  = {} ---@type boolean[] 
    IS_TAUNT_DISABLED  = {} ---@type boolean[]

    local VOTING_TYPE = 0
    local vote_generation = 0
    local I_VOTED     = {} ---@type boolean[] 

    local CMD_LIST
    local votekick_panel_click
    local roll_function

    function GetCommandList() -- TODO: use?
        return CMD_LIST
    end

    CMD_LIST = {
        ["-commands"] = function(p, pid, args)
            DisplayTimedTextToPlayer(p, 0, 0, 60, COMMAND_HELP)
        end,
        ["-stats"] = function(p, pid, args)
            local tpid = pid
            if args[2] then tpid = tonumber(args[2]) end
            if not tpid or tpid % 1 ~= 0 or tpid < 1 or tpid > PLAYER_CAP then
                DisplayTextToPlayer(p, 0, 0, 'Choose a valid player number.')
                return
            end
            local unit = Hero[tpid] or PLAYER_SELECTED_UNIT[tpid]
            if not unit or GetUnitTypeId(unit) == 0 then
                DisplayTextToPlayer(p, 0, 0, 'That player has no unit to inspect.')
                return
            end
            STAT_WINDOW.display(unit, pid)
        end,
        ["-clear"] = function(p, pid, args)
            if p == GetLocalPlayer() then
                ClearTextMessages()
            end
        end,
        ["-suicide"] = function(p, pid, args)
            reselect(Hero[pid])
            KillUnit(Hero[pid])
        end,
        ["-proficiency"] = function(p, pid, args)
            for i, _ in ipairs(PROF) do
                DisplayTimedTextToPlayer(p, 0, 0, 30, TYPE_NAME[i] .. ((HasProficiency(pid, PROF[i]) and " - |cff00ff33Y|r") or " - |cffFF0909X|r"))
            end
        end,
        ["-tome"] = function(p, pid, args)
            local unit = Unit[Hero[pid]]
            local stats = unit.str + unit.agi + unit.int

            DisplayTextToPlayer(p, 0, 0, "|cffffcc00Total Stats:|r " .. stats)
            DisplayTextToPlayer(p, 0, 0, "|cffffcc00Tome Cap:|r " .. TomeCap(GetHeroLevel(Hero[pid])))
        end,
        ["-ready"] = function(p, pid, args)
            Dungeon.setReady(pid, true)
            DungeonReadyView.open(pid)
        end,
        ["-dungeon"] = function(p, pid, args)
            DungeonReadyView.open(pid)
        end,
        ["-color"] = function(p, pid, args)
            local num = tonumber(args[2])

            if num and num % 1 == 0 and OriginalHex[num] then
                User[p].color = ConvertPlayerColor(num - 1)
                User[p].hex = OriginalHex[num]
                User[p]:colorUnits()
                User[p].nameColored = OriginalHex[num] .. GetPlayerName(p) .. "|r"
                SetPlayerColor(p, ConvertPlayerColor(num - 1))
            end
        end,
        ["-roll"] = function(p, pid, args)
            roll_function(pid)
        end,
        ["-p"] = function(p, pid, args)
            if GetCurrency(pid, PLATINUM) > 0 then
                AddCurrency(pid, PLATINUM, -1)
                AddCurrency(pid, GOLD, 1000000)
                DisplayTimedTextToPlayer(p, 0, 0, 10, PLATINUM_TAG .. (GetCurrency(pid, PLATINUM)))
            else
                DisplayTimedTextToPlayer(p, 0, 0, 20, "You need 1 Platinum Coin to buy this")
            end
        end,
        ["-cam"] = function(p, pid, args)
            local zoom = args[2] and tonumber(args[2])
            local lock = args[3] and args[3]:lower() == 'l'
            if not zoom and args[2] then
                local digits = args[2]:match('^(%d+)[lL]$')
                zoom, lock = tonumber(digits), digits ~= nil
            end
            if not zoom or zoom ~= zoom or zoom == math.huge or zoom == -math.huge then
                DisplayTextToPlayer(p, 0, 0, 'Use -cam <zoom> [l], with zoom from 100 to 3000.')
                return
            end
            SetCameraZoom(pid, MathClamp(zoom, 100, 3000))
            if lock then SetCameraLocked(pid, true) end
        end,
        ["-hotkeys"] = function(p, pid, args) ChangeHotkeys(pid) end,
        ["-zml"] = function(p, pid, args, cmd)
            SetCameraZoom(pid, 2500)
            SetCameraLocked(pid, true)
        end,
        ["-lock"] = function(p, pid, args)
            SetCameraLocked(pid, true)
        end,
        ["-unlock"] = function(p, pid, args)
            SetCameraLocked(pid, false)
        end,
        ["-new"] = function(p, pid, args)
            if args[2] and args[2]:lower() == "profile" then
                Profile.new(pid)
            else
                Tutorial.prompt(pid)
            end
        end,
        ["-info"] = function(p, pid, args)
            DisplayTimedTextToPlayer(p, 0, 0, 60, GetHelpText(args[2]))
        end,
        ["-unstuck"] = function(p, pid, args)
            if GetLocalPlayer() == p then
                ShowInterface(false, 0)
                EnableUserControl(false)
                EnableOcclusion(false)
            end
            TimerQueue:callDelayed(0.5, function()
                if GetLocalPlayer() == p then
                    ShowInterface(true, 0)
                    EnableUserControl(true)
                    EnableOcclusion(true)
                end
            end)
        end,
        ["-st"] = function(p, pid, args)
            if Profile[pid] then
                Profile[pid]:saveCooldown()
            end
        end,
        ["-restime"] = function(p, pid, args)
            if RECHARGE_COOLDOWN[pid] <= 0. then
                DisplayTimedTextToPlayer(p, 0, 0, 20, "You can recharge.")
            else
                DisplayTimedTextToPlayer(p, 0, 0, 20, (RECHARGE_COOLDOWN[pid]) .. " seconds until you can recharge again.")
            end
        end,
        ["-autosave"] = function(p, pid, args)
            if Profile[pid] then
                Profile[pid]:toggleAutoSave()
            end
        end,
        ["-votekick"] = function(p, pid, args)
            if VOTING_TYPE == 0 and User.AmountPlaying > 2 then
                local dw = DialogWindow.create(pid, "Votekick a player", votekick_panel_click) ---@type DialogWindow
                local U = User.first

                while U do

                    if pid ~= U.id then
                        dw:addButton(U.nameColored, U.id)
                    end

                    U = U.next
                end
                dw:display()
            end
        end,
        ["-repick"] = function(p, pid, args)
            if Profile[pid] then
                if Profile[pid]:getSlotsUsed() >= MAX_SLOTS then
                    DisplayTimedTextToPlayer(p, 0, 0, 30.0, "You cannot save more than " .. MAX_SLOTS .. " heroes!")
                else
                    Profile[pid]:repick()
                end
            end
        end,
        ["-hints"] = function(p, pid, args)
            if TableHas(HINT_PLAYERS, pid) then
                TableRemove(HINT_PLAYERS, pid)
                DisplayTimedTextToPlayer(p, 0, 0, 10, "Hints turned off.")
            else
                HINT_PLAYERS[#HINT_PLAYERS + 1] = pid
                DisplayTimedTextToPlayer(p, 0, 0, 10, "Hints turned on.")
            end
        end,
    }

    --alternate syntax
    CMD_LIST["-help"] = CMD_LIST["-info"]
    CMD_LIST["-cl"] = CMD_LIST["-clear"]
    CMD_LIST["-clr"] = CMD_LIST["-clear"]

    CMD_LIST["-pf"] = CMD_LIST["-proficiency"]
    CMD_LIST["-prof"] = CMD_LIST["-proficiency"]

    CMD_LIST["-r"] = CMD_LIST["-ready"]

    CMD_LIST["-zm"] = CMD_LIST["-zml"]

    CMD_LIST["-newprofile"] = function(p, pid, args) Profile.new(pid) end
    CMD_LIST["-tutorial"] = function(p, pid, args) Tutorial.prompt(pid) end

    CMD_LIST["-savetime"] = CMD_LIST["-st"]

    CMD_LIST["-rt"] = CMD_LIST["-restime"]

    CMD_LIST["-nohints"] = CMD_LIST["-hints"]

local function ResetVote()
    vote_yay = 0
    vote_nay = 0

    for i = 1, PLAYER_CAP do
        I_VOTED[i] = false
    end
end

local function votekick()
    ResetVote()
    VOTING_TYPE = 2
    vote_generation = vote_generation + 1
    local generation = vote_generation
    TimerQueue:callDelayed(60., function()
        if generation ~= vote_generation or VOTING_TYPE ~= 2 then return end
        VOTING_TYPE = 0
        vote_generation = vote_generation + 1
        BlzFrameSetVisible(VOTING_BACKDROP, false)
        DisplayTextToForce(FORCE_PLAYING, 'Votekick expired without enough votes.')
    end)
    vote_yay = 1
    vote_nay = 1
    DisplayTimedTextToForce(FORCE_PLAYING, 30, "Voting to kick player " .. User[vk_target - 1].nameColored .. " has begun.")
    BlzFrameSetTexture(VOTING_BACKDROP, "war3mapImported\\afkUI_3.dds", 0, true)

    local id = GetPlayerId(GetLocalPlayer()) + 1

    if id ~= vk_target and id ~= vk_source then
        BlzFrameSetVisible(VOTING_BACKDROP, true)
    end
end

---@return boolean
votekick_panel_click = function()
    local pid   = GetPlayerId(GetTriggerPlayer()) + 1
    local dw    = DialogWindow[pid]
    local index = dw:getClickedIndex(GetClickedButton())

    if index ~= -1 then
        if VOTING_TYPE == 0 then
            vk_target = dw.data[index]
            vk_source = pid
            votekick()
        end

        dw:destroy()
    end

    return false
end

---@return boolean
local function VotingMenu()
    local pid = GetPlayerId(GetTriggerPlayer()) + 1 ---@type integer 

    if VOTING_TYPE == 2 and pid ~= vk_target and pid ~= vk_source and not I_VOTED[pid] then
        I_VOTED[pid] = true
        return true
    end

    return false
end

local function check_vote()
    if VOTING_TYPE == 2 then
        if (vote_yay + vote_nay) >= User.AmountPlaying then
            VOTING_TYPE = 0
            vote_generation = vote_generation + 1
            BlzFrameSetVisible(VOTING_BACKDROP, false)

            if vote_yay > vote_nay then
                DisplayTextToForce(FORCE_PLAYING, User[vk_target - 1].nameColored .. " has been kicked from the game.")
                CustomDefeatBJ(Player(vk_target - 1), "You were vote kicked.")
            else
                DisplayTextToForce(FORCE_PLAYING, "Votekick vote failed.")
            end
        end
    end
end

local function VoteYes()
    vote_yay = vote_yay + 1

    check_vote()

    if GetLocalPlayer() == GetTriggerPlayer() then
        BlzFrameSetEnable(BlzGetTriggerFrame(), false)
        BlzFrameSetEnable(BlzGetTriggerFrame(), true)
        BlzFrameSetVisible(VOTING_BACKDROP, false)
    end
end

local function VoteNo()
    vote_nay = vote_nay + 1

    check_vote()

    if GetLocalPlayer() == GetTriggerPlayer() then
        BlzFrameSetEnable(BlzGetTriggerFrame(), false)
        BlzFrameSetEnable(BlzGetTriggerFrame(), true)
        BlzFrameSetVisible(VOTING_BACKDROP, false)
    end
end

local rolls = {}
local roll_cd = nil

local function reset_roll()
    local results = {}

    for i = 1, PLAYER_CAP do
        if rolls[i] then
            results[#results + 1] = {roll = rolls[i], player = i}
        end
        rolls[i] = nil
    end

    table.sort(results, function(a, b) return a.roll > b.roll end)

    DisplayTimedTextToForce(FORCE_PLAYING, 20., "Roll results:")
    for _, v in ipairs(results) do
        DisplayTimedTextToForce(FORCE_PLAYING, 20., User[v.player - 1].nameColored .. ": |cffffcc00" .. v.roll .. "|r")
    end
    roll_cd = nil
end

---@param pid integer
roll_function = function(pid)
    if not rolls[pid] then
        rolls[pid] = math.random(0, 100)
        DisplayTimedTextToForce(FORCE_PLAYING, 20., User[pid - 1].nameColored .. " rolled a |cffffcc00" .. rolls[pid] .. "|r!")
    end

    if not roll_cd then
        roll_cd = TimerQueue:callDelayed(20., reset_roll)
    end
end

local hero_commands = {}
for _, command in ipairs({'-suicide', '-tome', '-pf', '-proficiency', '-prof'}) do
    hero_commands[CMD_LIST[command]] = true
end

---@type fun(): boolean
local function CustomCommands()
    local cmd = GetEventPlayerChatString() ---@type string 
    local p = GetTriggerPlayer() 
    local pid = GetPlayerId(p) + 1 ---@type integer 
    local args = {}

    --propogate args table
    for arg in cmd:gmatch("%S+") do
        args[#args + 1] = arg
    end

    local command = args[1] and CMD_LIST[args[1]:lower()]
    if command then
        if hero_commands[command] and not Hero[pid] then
            DisplayTextToPlayer(p, 0, 0, 'Choose an active hero before using this command.')
        else
            command(p, pid, args, cmd)
        end
    end

    return false
end

    local commands = CreateTrigger()
    local u = User.first

    while u do
        TriggerRegisterPlayerChatEvent(commands, u.player, "-", false)
        u = u.next
    end

    TriggerAddCondition(commands, Condition(CustomCommands))

    local votingSelectYes = CreateTrigger()
    local votingSelectNo = CreateTrigger()

    TriggerAddCondition(votingSelectYes, Condition(VotingMenu))
    TriggerAddAction(votingSelectYes, VoteYes)
    BlzTriggerRegisterFrameEvent(votingSelectYes, VOTING_BUTTON_FRAME, FRAMEEVENT_CONTROL_CLICK)

    TriggerAddCondition(votingSelectNo, Condition(VotingMenu))
    TriggerAddAction(votingSelectNo, VoteNo)
    BlzTriggerRegisterFrameEvent(votingSelectNo, VOTING_BUTTON_FRAME2, FRAMEEVENT_CONTROL_CLICK)
end, Debug and Debug.getLine())
