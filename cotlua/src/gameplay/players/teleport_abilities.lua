OnInit.final("TeleportAbilities", function(Require)
    Require('MainMap')
    Require("Spells")
    Require('Perks')
    Require('ExpeditionTools')
    Require('Pathing')

    local FPS_32 = FPS_32

    TELEPORT = Spell.define('A02J')
    do
        local thistype = TELEPORT

        local function valid_target(pid, target)
            if not target or not UnitAlive(target) or IsUnitHidden(target)
                or not IsUnitAlly(target, Player(pid - 1)) then return false end
            local owner_id = GetPlayerId(GetOwningPlayer(target)) + 1
            return (Hero[owner_id] == target or ExpeditionTools.isWaypoint(target))
                and RectContainsUnit(MAIN_MAP.rect, target)
        end
        local function valid_origin(pid, hero)
            return hero ~= nil and Hero[pid] == hero and UnitAlive(hero)
                and not IsUnitHidden(hero) and RectContainsUnit(MAIN_MAP.rect, hero)
        end

        function thistype.preCast(pid, tpid, caster, target, x, y, targetX, targetY)
            if not valid_origin(pid, Hero[pid]) or not valid_target(pid, target)
                or Unit[Hero[pid]].busy then
                IssueImmediateOrderById(caster, ORDER_ID_STOP)
                DisplayTimedTextToPlayer(Player(pid - 1), 0, 0, 5.,
                    'Teleport requires a living allied hero or Expedition Waypoint in the overworld.')
            end
        end

        local function on_expire(pt)
            if not valid_origin(pt.pid, pt.source) or Backpack[pt.pid] ~= pt.backpack
                or not valid_target(pt.pid, pt.target) then return end
            local x, y = GetUnitX(pt.target), GetUnitY(pt.target)
            for _, offset in ipairs({{96, 0}, {-96, 0}, {0, 96}, {0, -96}, {0, 0}}) do
                local tx, ty = x + offset[1], y + offset[2]
                if RectContainsCoords(MAIN_MAP.rect, tx, ty) and IsTerrainWalkable(tx, ty) then
                    SetUnitPosition(pt.source, tx, ty)
                    SetUnitPosition(pt.backpack, GetUnitX(pt.source), GetUnitY(pt.source))
                    DestroyEffect(AddSpecialEffect("Abilities\\Spells\\Human\\MassTeleport\\MassTeleportTarget.mdl", tx, ty))
                    return
                end
            end
            DisplayTextToPlayer(Player(pt.pid - 1), 0., 0., 'The teleport destination is blocked.')
        end

        ---@type fun(pid: integer, u: unit, dur: number)
        local function teleport(pid, u, dur)
            local hero, backpack = Hero[pid], Backpack[pid]
            -- Recheck at effect time; preCast alone cannot protect triggered
            -- casts or a target that dies between the native spell events.
            if not backpack or not valid_origin(pid, hero) or not valid_target(pid, u)
                or Unit[hero].busy then return end
            local pt = TimerList[pid]:add()
            local x, y = GetUnitX(u), GetUnitY(u)
            pt.source, pt.target, pt.backpack = hero, u, backpack

            Unit[hero].busy = true
            BlzPauseUnitEx(backpack, true)
            pt.onRemove = function()
                if Hero[pid] == hero then Unit[hero].busy = false end
                if Backpack[pid] == backpack then BlzPauseUnitEx(backpack, false) end
            end
            pt.sfx = AddSpecialEffect("Abilities\\Spells\\Human\\MassTeleport\\MassTeleportTo.mdl", x, y)
            DestroyEffect(AddSpecialEffectTarget("Abilities\\Spells\\Human\\MassTeleport\\MassTeleportCaster.mdl", backpack, "origin"))

            pt:after(dur, on_expire)
        end

        function thistype:onCast()
            if self.ablev > 1 then
                teleport(self.pid, self.target, 3 - self.ablev * .25)
            else
                teleport(self.pid, self.target, 3)
            end
        end
    end

    TELEPORT_HOME = Spell.define('A0FV')
    do
        local thistype = TELEPORT_HOME

        function thistype.preCast(pid, tpid, caster, target, x, y, targetX, targetY)
            local r = GetRectFromCoords(x, y)

            if not (r == MAIN_MAP.rect or r == gg_rct_Cave or r == gg_rct_Gods_Arena or r == gg_rct_Tavern) then
                IssueImmediateOrderById(caster, ORDER_ID_STOP)
                DisplayTimedTextToPlayer(Player(pid - 1), 0, 0, 5., "You can't teleport here.")
            end
        end

        ---@type fun(pt: PlayerTimer): boolean
        local function periodic(pt)
            pt.dur = pt.dur - FPS_32

            BlzSetSpecialEffectTime(pt.sfx, math.max(0, 1. - pt.dur / pt.time))

            if pt.dur >= 0 then
                return true
            end

            Unit[pt.source].busy = false
            PauseUnit(pt.source, false)
            PauseUnit(Backpack[pt.pid], false)
            MoveHero(pt.pid, TOWN_CENTER_X, TOWN_CENTER_Y)
            BlzSetSpecialEffectTimeScale(pt.sfx, 5.)
            BlzPlaySpecialEffect(pt.sfx, ANIM_TYPE_DEATH)

            return false
        end

        ---@param pid integer
        ---@param dur number
        local function teleport(pid, caster, dur)
            local pt = TimerList[pid]:add()

            Unit[caster].busy = true
            PauseUnit(Backpack[pid], true)
            PauseUnit(caster, true)

            pt.source = caster
            pt.dur = dur
            pt.time = dur
            pt.sfx = AddSpecialEffect("war3mapImported\\Progressbar.mdl", GetUnitX(caster), GetUnitY(caster))

            BlzSetSpecialEffectZ(pt.sfx, BlzGetUnitZ(caster) + 200.0)
            BlzSetSpecialEffectTimeScale(pt.sfx, 0.001)
            BlzSetSpecialEffectColorByPlayer(pt.sfx, Player(4))
            pt:startLoop(FPS_32, periodic)
        end

        function thistype:onCast()
            local duration = self.ablev > 1 and 11 - self.ablev or 12
            local reduction = math.min(.50, Perks.getBonuses(self.pid).home_channel or 0.)
            teleport(self.pid, self.caster, math.max(1., duration * (1. - reduction)))
        end
    end
end, Debug and Debug.getLine())

