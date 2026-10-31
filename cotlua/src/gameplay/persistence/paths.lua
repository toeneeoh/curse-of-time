OnInit.global("PersistencePaths", function(Require)
    Require('Variables')
    Require('Users')

    ---@type fun(pid: integer, slot: integer): string
    function GetCharacterPath(pid, slot)
        return MAP_NAME .. "\\" .. User[pid - 1].name .. "\\slot" .. slot .. ".pld"
    end

    ---@type fun(pid: integer): string
    function GetProfilePath(pid)
        return MAP_NAME .. "\\" .. User[pid - 1].name .. "\\profile.pld"
    end

    function GetSaveHistoryRoot(pid)
        return MAP_NAME .. "\\" .. User[pid - 1].name .. "\\history"
    end
end)
