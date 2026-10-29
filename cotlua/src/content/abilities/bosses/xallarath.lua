OnInit.final("Xallarath", function(Require)
    Require('BossDifficulty')
    Require('BossSchema')
    Require("Spells")
    Require("SpellTools")
    Require('XallarathSiege')
    Require('XallarathLayout')

    local TQ = TimerQueue
    local distance = MISSILE_DISTANCE
    local FOCUS_FIRE_ID = FourCC('A02G')
    local FIREBALL_ID = FourCC('A02V')

    local REINFORCEMENTS = Spell.define("A01I")
    do
        local thistype = REINFORCEMENTS

        local function onStruck(target)
            if GetWidgetLife(target) <= BlzGetUnitMaxHP(target) * 0.5 and XallarathSiege.canReinforce(target) then
                if CastSpell(target, thistype.id, 0., 3, 1.) then
                    FloatingTextUnit(thistype.tag, target, 1.75, 100, 0, 12, 255, 0, 0, 0, true)
                    for _, post in ipairs(XallarathLayout.outposts) do
                        DestroyEffect(AddSpecialEffect("Abilities\\Spells\\Demon\\DarkPortal\\DarkPortalTarget.mdl", post.summon.x, post.summon.y))
                    end
                    TQ:callDelayed(2., XallarathSiege.spawnReinforcements, target)
                end
            end
        end

        function thistype.onSetup(u)
            EVENT_ENEMY_AI:register_unit_action(u, onStruck)
        end
    end

    local UNSTOPPABLE_FORCE = Spell.define("A01J")
    do
        local thistype = UNSTOPPABLE_FORCE

        local function periodic(pt)
            local ug = CreateGroup()

            GroupEnumUnitsInRange(ug, GetUnitX(pt.source), GetUnitY(pt.source), 400., Condition(isplayerunit))

            for target in each(ug) do
                if IsUnitInGroup(target, pt.ug) == false then
                    GroupAddUnit(pt.ug, target)
                    DamageTarget(pt.source, target, 50000000., ATTACK_TYPE_NORMAL, MAGIC, thistype.tag)
                end
            end

            DestroyGroup(ug)

            pt.angle = math.atan(pt.y - GetUnitY(pt.source), pt.x - GetUnitX(pt.source))

            if IsUnitInRangeXY(pt.source, pt.x, pt.y, 125.) or DistanceCoords(pt.x, pt.y, GetUnitX(pt.source), GetUnitY(pt.source)) > 2500. then
                SetUnitPathing(pt.source, true)
                PauseUnit(pt.source, false)
                IssueImmediateOrder(pt.source, "stand")
                DestroyEffect(AddSpecialEffect("Abilities\\Spells\\Human\\Thunderclap\\ThunderClapCaster.mdl", pt.x + 200, pt.y))
                DestroyEffect(AddSpecialEffect("Abilities\\Spells\\Human\\Thunderclap\\ThunderClapCaster.mdl", pt.x - 200, pt.y))
                DestroyEffect(AddSpecialEffect("Abilities\\Spells\\Human\\Thunderclap\\ThunderClapCaster.mdl", pt.x, pt.y + 200))
                DestroyEffect(AddSpecialEffect("Abilities\\Spells\\Human\\Thunderclap\\ThunderClapCaster.mdl", pt.x, pt.y - 200))

                return false
            else
                SetUnitPathing(pt.source, false)
                SetUnitXBounded(pt.source, GetUnitX(pt.source) + 55 * math.cos(pt.angle))
                SetUnitYBounded(pt.source, GetUnitY(pt.source) + 55 * math.sin(pt.angle))

                return true
            end
        end

        local function onStruck(target)
            local ug = CreateGroup()
            GroupEnumUnitsInRange(ug, GetUnitX(target), GetUnitY(target), 1500., Condition(isplayerAlly))

            if BlzGroupGetSize(ug) > 0 then
                if CastSpell(target, thistype.id, 2.5, 1, 1.) then
                    FloatingTextUnit(thistype.tag, target, 1.75, 100, 0, 12, 255, 0, 0, 0, true)
                    local u = BlzGroupUnitAt(ug, GetRandomInt(0, BlzGroupGetSize(ug) - 1))
                    local dummy = Dummy.create(GetUnitX(u), GetUnitY(u), 0, 0, 4.).unit
                    SetUnitScale(dummy, 10., 10., 10.)
                    BlzSetUnitFacingEx(dummy, 270.)
                    BlzSetUnitSkin(dummy, FourCC('e01F'))
                    SetUnitVertexColor(dummy, 200, 200, 0, 255)
                    local pt = TimerList[BOSS_ID]:add(target)
                    pt.x = GetUnitX(u)
                    pt.y = GetUnitY(u)
                    pt.ug = CreateGroup()
                    pt.angle = math.atan(GetUnitY(u) - GetUnitY(target), GetUnitX(u) - GetUnitX(target))
                    pt.source = target
                    BlzSetUnitFacingEx(target, pt.angle * bj_RADTODEG)
                    TQ:callDelayed(2.5, pt.startLoop, pt, FPS_32, periodic)
                end
            end

            DestroyGroup(ug)
        end

        function thistype.onSetup(u)
            EVENT_ENEMY_AI:register_unit_action(u, onStruck)
        end
    end

    local AMBUSH = Spell.define("A02B")
    do
        local thistype = AMBUSH

        local missile_template = {
            selfInteractions = {
                CAT_MoveAutoHeight,
                CAT_Orient2D,
                distance,
            },
            interactions = {
                unit = CAT_UnitCollisionCheck2D,
            },
            identifier = "missile",
            friendlyFire = false,
            collisionRadius = 90.,
            visualZ = 65.,
            onUnitCollision = CAT_UnitImpact2D,
            onUnitCallback = function(self, enemy)
                DamageTarget(self.source, enemy, self.damage, ATTACK_TYPE_NORMAL, MAGIC, "Fireball")
            end,
        }
        missile_template.__index = missile_template

        ---@type fun(pt: PlayerTimer): boolean
        local function fireball(pt)
            if UnitAlive(pt.source) and XallarathSiege.isCurrent(pt.caster) then
                local x = GetUnitX(pt.source)
                local y = GetUnitY(pt.source)

                MakeGroupInRange(BOSS_ID, pt.ug, x, y, 4000., Condition(FilterEnemy))

                local size = BlzGroupGetSize(pt.ug)

                if size > 0 then
                    if CastSpell(pt.source, FIREBALL_ID, 0.75, 5, 1.) then
                        local target = BlzGroupUnitAt(pt.ug, GetRandomInt(0, size - 1))
                        local x2, y2 = GetUnitX(target), GetUnitY(target)
                        local angle = math.atan(y2 - y, x2 - x)
                        local dist = DistanceCoords(x2, y2, x, y) + 500.

                        local missile = setmetatable({}, missile_template)
                        missile.x = x
                        missile.y = y
                        missile.visual = AddSpecialEffect("Abilities\\Weapons\\RedDragonBreath\\RedDragonMissile.mdl", x, y)
                        BlzSetSpecialEffectScale(missile.visual, 1.8)
                        missile.speed = 225.
                        missile.vx = missile.speed * math.cos(angle)
                        missile.vy = missile.speed * math.sin(angle)
                        missile.source = pt.source
                        missile.owner = PLAYER_BOSS
                        missile.damage = 3000000.
                        missile.dist = dist

                        ALICE_Create(missile)
                    end
                end

                return true
            end

            return false
        end

        ---@type fun(pt: PlayerTimer): boolean
        local function focus_fire(pt)
            if UnitAlive(pt.source) and XallarathSiege.isCurrent(pt.caster) then
                local x, y = GetUnitX(pt.source), GetUnitY(pt.source)
                if pt.target == nil then
                    local ug = CreateGroup()
                    MakeGroupInRange(BOSS_ID, ug, x, y, 4000., Condition(FilterEnemy))

                    local size = BlzGroupGetSize(ug)

                    if size > 0 then
                        pt.target = BlzGroupUnitAt(ug, GetRandomInt(0, size - 1))
                        IssueTargetOrder(pt.source, "attack", pt.target)

                        if not pt.lfx then
                            pt.lfx = AddLightningEx("RLAS", false, x, y, BlzGetUnitZ(pt.source) + 50.,
                                GetUnitX(pt.target), GetUnitY(pt.target), BlzGetUnitZ(pt.target) + 50.)
                        else
                            MoveLightningEx(pt.lfx, false, x, y, BlzGetUnitZ(pt.source) + 50., GetUnitX(pt.target), GetUnitY(pt.target), BlzGetUnitZ(pt.target) + 50.)
                        end
                    end

                    DestroyGroup(ug)

                    return true
                else
                    if not UnitAlive(pt.target) or not IsUnitVisible(pt.target, PLAYER_BOSS) or UnitDistance(pt.source, pt.target) > 4000. then
                        pt.target = nil
                        pt.time = 0.
                        pt.agi = 0
                        MoveLightningEx(pt.lfx, false, 30000., 30000., 0., 30000., 30000., 0.)
                        IssueImmediateOrderById(pt.source, ORDER_ID_STOP)
                        UnitSetBonus(pt.source, BONUS_ATTACK_SPEED, -8.)
                        BossDifficulty.startCooldown(pt.source, FOCUS_FIRE_ID, 0.001)
                    else
                        pt.time = pt.time + FPS_32
                        MoveLightningEx(pt.lfx, false, x, y, BlzGetUnitZ(pt.source) + 50., GetUnitX(pt.target), GetUnitY(pt.target), BlzGetUnitZ(pt.target) + 50.)

                        CastSpell(pt.source, FOCUS_FIRE_ID, 5., 0, 1.)

                        if pt.time >= 5 then
                            DamageTarget(pt.source, pt.target, 0.001, ATTACK_TYPE_NORMAL, PHYSICAL, "Focus Fire")
                            IssueTargetOrder(pt.source, "attack", pt.target)
                            UnitSetBonus(pt.source, BONUS_ATTACK_SPEED, 8.)
                            BlzSetUnitFacingEx(pt.source, bj_RADTODEG * math.atan(GetUnitY(pt.target) - y, GetUnitX(pt.target) - x))
                        end
                    end

                    return true
                end
            end

            return false
        end

        local function spawn_archer(caster, x, y)
            local pt = TimerList[BOSS_ID]:add()
            pt.source = CreateUnit(PLAYER_BOSS, FourCC('o001'), x, y, 0.)
            pt.caster = caster
            if not XallarathSiege.trackAmbusher(caster, pt.source) then pt:destroy(); return end
            SetUnitFlyHeight(pt.source, 0., 0.)
            SetUnitPosition(pt.source, x, y)
            UnitApplyTimedLife(pt.source, FourCC('BTLF'), 90.)
            pt:startLoop(FPS_32, focus_fire)
        end

        local function spawn_mage(caster, x, y)
            local pt = TimerList[BOSS_ID]:add()
            pt.source = CreateUnit(PLAYER_BOSS, FourCC('o000'), x, y, 0.)
            pt.caster = caster
            if not XallarathSiege.trackAmbusher(caster, pt.source) then pt:destroy(); return end
            pt.ug = CreateGroup()
            SetUnitFlyHeight(pt.source, 0., 0.)
            SetUnitPosition(pt.source, x, y)
            UnitApplyTimedLife(pt.source, FourCC('BTLF'), 90.)
            pt:startLoop(1., fireball)
        end

        local function onStruck(target)
            if GetWidgetLife(target) <= BlzGetUnitMaxHP(target) * 0.9 and XallarathSiege.canAmbush(target) then
                if CastSpell(target, thistype.id, 0., 3, 1.) then
                    for index, post in ipairs(XallarathLayout.outposts) do
                        for slot, point in ipairs(post.spawns) do
                            local spawn = (index + slot) % 2 == 0 and spawn_archer or spawn_mage
                            spawn(target, point.x, point.y)
                        end
                    end
                end
            end
        end

        function thistype.onSetup(u)
            XallarathSiege.bindBoss(u)
            EVENT_ENEMY_AI:register_unit_action(u, onStruck)
        end
    end
end, Debug and Debug.getLine())
