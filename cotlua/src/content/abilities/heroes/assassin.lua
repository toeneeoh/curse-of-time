OnInit.final("AssassinSpells", function(Require)
    Require('Spells')
    Require('SpellTools')
    Require('Events')
    Require('CombatStatus')

    local TQ = TimerQueue
    local FPS_32 = FPS_32
    local atan = math.atan
    local distance = MISSILE_DISTANCE

    local function configure_quick_cast(unit, id)
        local ability = BlzGetUnitAbility(unit, id)
        if not ability then return end
        for rank = 0, BlzGetAbilityIntegerField(ability, ABILITY_IF_LEVELS) - 1 do
            BlzSetAbilityBooleanLevelField(ability, ABILITY_BLF_DISABLE_OTHER_ABILITIES, rank, false)
            BlzSetAbilityRealLevelField(ability, ABILITY_RLF_FOLLOW_THROUGH_TIME, rank, 0.)
        end
    end

    ---@class SHADOWSHURIKEN : Spell
    ---@field dmg function
    SHADOWSHURIKEN = Spell.define("A0BG")
    do
        local thistype = SHADOWSHURIKEN

        thistype.values = {
            dmg = function(pid) local ablev = GetUnitAbilityLevel(Hero[pid], thistype.id) return (GetHeroAgi(Hero[pid], true) + Unit[Hero[pid]].damage) * (ablev + 5.) * 0.25 end,
        }

        local missile_template = {
            selfInteractions = {
                CAT_MoveAutoHeight,
                CAT_Orient2D,
                distance,
            },
            interactions = {
                unit = CAT_UnitCollisionCheck2D,
            },
            visualZ = 75.,
            identifier = "missile",
            friendlyFire = false,
            collisionRadius = 100.,
            speed = 1800.,
            onUnitCollision = CAT_UnitPassThrough2D,
            onUnitCallback = function(self, enemy)
                DestroyEffect(AddSpecialEffectTarget("Abilities\\Spells\\Other\\Stampede\\StampedeMissileDeath.mdl", enemy, "chest"))
                local debuff = MarkedForDeathDebuff:get(nil, enemy) ---@type Buff

                if debuff and self.mana < 50 then
                    local mana = 6  ---@type integer --percent mana restored per unit hit
                    local percentcap = 50 ---@type integer 

                    --mana restore from bosses
                    if IsUnitType(enemy, UNIT_TYPE_HERO) then
                        mana = 25
                    end

                    debuff:dispel()

                    self.mana = self.mana + mana
                    if self.mana > percentcap then
                        mana = ModuloInteger(self.mana, percentcap)
                    end

                    SetUnitState(self.source, UNIT_STATE_MANA, GetUnitState(self.source, UNIT_STATE_MANA) + BlzGetUnitMaxMana(self.source) * mana * 0.01)

                    if not self.mana_effect then
                        self.mana_effect = true
                        DestroyEffect(AddSpecialEffectTarget("Abilities\\Spells\\Items\\AIma\\AImaTarget.mdl", self.source, "origin"))
                    end
                end
                DamageTarget(self.source, enemy, self.dmg, ATTACK_TYPE_NORMAL, MAGIC, thistype.tag)
            end,
        }
        missile_template.__index = missile_template

        function thistype:onCast()
            --change blade spin to active
            BLADESPIN.ready(self.caster)

            local missile = setmetatable({}, missile_template)
            missile.x = self.x
            missile.y = self.y
            missile.vx = missile.speed * math.cos(self.angle)
            missile.vy = missile.speed * math.sin(self.angle)
            missile.visual = AddSpecialEffect("Abilities\\Weapons\\GlaiveMissile\\GlaiveMissile.mdl", self.x, self.y)
            BlzSetSpecialEffectScale(missile.visual, 1.1)
            BlzSetSpecialEffectColor(missile.visual, 100, 100, 100)
            missile.source = self.caster
            missile.owner = Player(self.pid - 1)
            missile.dmg = self.dmg * BOOST[self.pid]
            missile.dist = 750
            missile.mana = 0

            ALICE_Create(missile)
        end

        local manacost = function(u, key)
            if key == "int" or key == "bonus_mana" or key == "bonus_int" then
                BlzSetUnitAbilityManaCost(u, thistype.id, GetUnitAbilityLevel(u, thistype.id) - 1, R2I(BlzGetUnitMaxMana(u) * 0.05))
            end
        end

        function thistype.onSetup(source)
            configure_quick_cast(source, thistype.id)
        end

        function thistype.onLearn(source)
            thistype.onSetup(source)
            EVENT_STAT_CHANGE:register_unit_action(source, manacost)
        end
    end

    ---@class BLINKSTRIKE : Spell
    ---@field dmg function
    ---@field aoe number
    BLINKSTRIKE = Spell.define("A00T")
    do
        local thistype = BLINKSTRIKE
        thistype.preCast = DASH_PRECAST

        thistype.values = {
            dmg = function(pid) local ablev = GetUnitAbilityLevel(Hero[pid], thistype.id) return ablev * (0.5 * GetHeroAgi(Hero[pid], true) + 0.25 * (Unit[Hero[pid]].damage)) end,
            aoe = 200.,
        }

        function thistype:onCast()
            local ug = CreateGroup()

            --change blade spin to active
            BLADESPIN.ready(self.caster)

            DestroyEffect(AddSpecialEffect("Abilities\\Spells\\NightElf\\Blink\\BlinkCaster.mdl", GetUnitX(self.caster), GetUnitY(self.caster)))
            local sfx = AddSpecialEffect("war3mapImported\\dustwaveanimate2.mdx", self.targetX, self.targetY)
            BlzSetSpecialEffectColor(sfx, 140, 210, 150)
            -- Stand is the intended burst (876 ms); Birth is the alternate
            -- sequence. Play it at 2x, with a 45% larger visual radius.
            BlzSetSpecialEffectScale(sfx, 1.45 * self.aoe * ABOOST[self.pid] / 300.)
            BlzPlaySpecialEffectWithTimeScale(sfx, ANIM_TYPE_STAND, 2.)
            TQ:callDelayed(.6, HideEffect, sfx)
            MakeGroupInRange(self.pid, ug, self.targetX, self.targetY, self.aoe * ABOOST[self.pid], Condition(FilterEnemy))

            for target in each(ug) do
                local debuff = MarkedForDeathDebuff:get(nil, target)

                if debuff then
                    debuff:remove()
                    BlinkStrikeBuff:add(Hero[self.pid], Hero[self.pid]):duration(6.)
                end

                DamageTarget(self.caster, target, self.dmg * BOOST[self.pid], ATTACK_TYPE_NORMAL, MAGIC, thistype.tag)
            end

            SetUnitXBounded(self.caster, self.targetX)
            SetUnitYBounded(self.caster, self.targetY)
            DestroyEffect(AddSpecialEffect("Abilities\\Spells\\NightElf\\Blink\\BlinkTarget.mdl", GetUnitX(self.caster), GetUnitY(self.caster)))

            DestroyGroup(ug)
        end

        local manacost = function(u, key)
            if key == "int" or key == "bonus_mana" or key == "bonus_int" then
                BlzSetUnitAbilityManaCost(u, thistype.id, GetUnitAbilityLevel(u, thistype.id) - 1, R2I(BlzGetUnitMaxMana(u) * 0.15))
            end
        end

        function thistype.onSetup(source)
            configure_quick_cast(source, thistype.id)
        end

        function thistype.onLearn(source)
            thistype.onSetup(source)
            EVENT_STAT_CHANGE:register_unit_action(source, manacost)
        end
    end

    ---@class SMOKEBOMB : Spell
    ---@field aoe number
    ---@field dur number
    SMOKEBOMB = Spell.define("A01E")
    do
        local thistype = SMOKEBOMB

        thistype.values = {
            aoe = 450.,
            dur = 8.,
        }
        local alive_filter = Condition(isalive)

        local function aura(pt)
            MakeGroupInRange(pt.pid, pt.ug, GetUnitX(pt.source), GetUnitY(pt.source), pt.aoe, alive_filter)
            for target in each(pt.ug) do
                if IsUnitAlly(target, Player(pt.pid - 1)) then
                    SmokebombBuff:add(pt.source, target):duration(1.)
                else
                    SmokebombDebuff:add(pt.source, target):duration(1.)
                end
            end
        end

        ---@type fun(pt: PlayerTimer): boolean
        local function periodic(pt)
            pt.dur = pt.dur - .1
            if pt.dur <= .000001 or Hero[pt.pid] ~= pt.source or not UnitAlive(pt.source) then return false end
            BlzSetSpecialEffectPosition(pt.sfx, GetUnitX(pt.source), GetUnitY(pt.source), GetUnitZ(pt.source))
            pt.pulse = pt.pulse + 1
            if pt.pulse == 5 then pt.pulse = 0; aura(pt) end
            return true
        end
        local function onRemove(pt)
            if pt.veil and SmokebombVeilBuff:get(pt.source, pt.source) == pt.veil then pt.veil:remove() end
        end

        function thistype:onCast()
            --change blade spin to active
            BLADESPIN.ready(self.caster)

            TimerList[self.pid]:stopAllTimers(thistype.id)
            local pt = TimerList[self.pid]:add(thistype.id)
            pt.source = self.caster
            pt.aoe = self.aoe * ABOOST[self.pid]
            pt.dur = self.dur * DBOOST[self.pid]
            pt.pulse = 0
            pt.ug = CreateGroup()
            pt.onRemove = onRemove

            pt.sfx = AddSpecialEffect("war3mapImported\\GreySmoke.mdx", GetUnitX(self.caster), GetUnitY(self.caster))
            BlzSetSpecialEffectScale(pt.sfx, 1.5 * ABOOST[self.pid])
            BlzSetSpecialEffectTimeScale(pt.sfx, 1.5)
            pt.veil = SmokebombVeilBuff:add(self.caster, self.caster)
            pt.veil:duration(3.)
            aura(pt)
            pt:startLoop(.1, periodic)
        end

        local manacost = function(u, key)
            if key == "int" or key == "bonus_mana" or key == "bonus_int" then
                BlzSetUnitAbilityManaCost(u, thistype.id, GetUnitAbilityLevel(u, thistype.id) - 1, R2I(BlzGetUnitMaxMana(u) * 0.15))
            end
        end

        function thistype.onLearn(source, ablev, pid)
            EVENT_STAT_CHANGE:register_unit_action(source, manacost)
            manacost(source, "int")
        end
    end

    ---@class DAGGERSTORM : Spell
    ---@field dmg function
    ---@field num number
    DAGGERSTORM = Spell.define("A00P")
    do
        local thistype = DAGGERSTORM

        thistype.values = {
            dmg = function(pid) return GetHeroAgi(Hero[pid], true) * 2. end,
            num = 30.,
        }

        local missile_template = {
            selfInteractions = {
                CAT_MoveAutoHeight,
                CAT_Orient2D,
                distance,
            },
            interactions = {
                unit = CAT_UnitCollisionCheck2D,
            },
            visualZ = 70.,
            identifier = "missile",
            friendlyFire = false,
            collisionRadius = 50.,
            speed = 1500.,
            onUnitCollision = CAT_UnitPassThrough2D,
            onUnitCallback = function(self, enemy)
                DestroyEffect(AddSpecialEffectTarget("Abilities\\Spells\\Other\\Stampede\\StampedeMissileDeath.mdl", enemy, "origin"))
                DamageTarget(self.source, enemy, self.damage, ATTACK_TYPE_NORMAL, MAGIC, thistype.tag)
                self.damage = self.damage - (self.damage * 0.05)
            end,
        }
        missile_template.__index = missile_template

        local function periodic(self)
            if self.count > 0 then
                self.count = self.count - 3

                for _ = 0, 2 do
                    local spawnangle = self.angle + bj_PI + GetRandomReal(bj_PI * -0.15, bj_PI * 0.15) ---@type number
                    local x = self.x + GetRandomReal(70., 200.) * math.cos(spawnangle) ---@type number
                    local y = self.y + GetRandomReal(70., 200.) * math.sin(spawnangle) ---@type number
                    local moveangle = atan(self.targetY - y, self.targetX - x)
                    local missile = setmetatable({}, missile_template)
                    missile.x = x
                    missile.y = y
                    missile.vx = missile.speed * math.cos(moveangle)
                    missile.vy = missile.speed * math.sin(moveangle)
                    missile.visual = AddSpecialEffect("Abilities\\Weapons\\WardenMissile\\WardenMissile.mdl", x, y)
                    BlzSetSpecialEffectScale(missile.visual, 1.15)
                    missile.source = self.caster
                    missile.owner = Player(self.pid - 1)
                    missile.damage = self.dmg * BOOST[self.pid]
                    missile.dist = 1000 + DistanceCoords(self.x, self.y, x, y)

                    ALICE_Create(missile)
                end

                TQ:callDelayed(FPS_32, periodic, self)
            end
        end

        function thistype:onCast()
            --change blade spin to active
            BLADESPIN.ready(self.caster)

            self.count = self.num

            periodic(self)
        end

        local manacost = function(u, key)
            if key == "int" or key == "bonus_mana" or key == "bonus_int" then
                BlzSetUnitAbilityManaCost(u, thistype.id, GetUnitAbilityLevel(u, thistype.id) - 1, R2I(BlzGetUnitMaxMana(u) * 0.25))
            end
        end

        function thistype.onLearn(source, ablev, pid)
            EVENT_STAT_CHANGE:register_unit_action(source, manacost)
        end
    end

    ---@class BLADESPIN : Spell
    ---@field id2 integer
    ---@field times function
    ---@field amdg function
    ---@field aoe number
    ---@field pdmg function
    ---@field count number[]
    ---@field admg function
    BLADESPIN = Spell.define("A0AS", "A0AQ")
    do
        local thistype = BLADESPIN
        thistype.id2 = FourCC("A0AQ")

        thistype.values = {
            times = function(pid, u) return math.max(8 - GetHeroLevel(u) // 100, 5) end,
            pdmg = function(pid, u) return 8. * GetHeroAgi(u, true) end,
            aoe = 350.,
            admg = function(pid, u) return 4. * GetHeroAgi(u, true) end,
        }
        thistype.count = __jarray(0)

        local function manacost(u, key)
            if key == "int" or key == "bonus_mana" or key == "bonus_int" then
                local level = GetUnitAbilityLevel(u, thistype.id)
                if level > 0 then
                    BlzSetUnitAbilityManaCost(u, thistype.id, level - 1, R2I(BlzGetUnitMaxMana(u) * 0.075))
                end
            end
        end

        local function update_level(u, level)
            local rank = math.min(4, level // 100 + 1)
            local id = GetUnitAbilityLevel(u, thistype.id) > 0 and thistype.id or thistype.id2
            SetUnitAbilityLevel(u, id, rank)
            manacost(u, "int")
            thistype:setTooltip(u, id)
        end

        local function show_spin(caster, active)
            local shown = active and thistype.id or thistype.id2
            local replaced = active and thistype.id2 or thistype.id
            if GetUnitAbilityLevel(caster, shown) == 0 then UnitAddAbility(caster, shown) end
            UnitRemoveAbility(caster, replaced)
            update_level(caster, GetHeroLevel(caster))
        end

        function thistype.ready(caster)
            if GetUnitAbilityLevel(caster, thistype.id) == 0 then show_spin(caster, true) end
        end

        ---@type fun(caster: unit, active: boolean)
        local function spin(caster, active)
            local ug = CreateGroup()
            local pid = GetPlayerId(GetOwningPlayer(caster)) + 1

            DelayAnimation(pid, caster, 0.5, 0, 1., true)
            SetUnitTimeScale(caster, 1.75)
            SetUnitAnimationByIndex(caster, 5)

            local x, y = GetUnitX(caster), GetUnitY(caster)

            for i = 0, 1 do
                local sfx = AddSpecialEffect("war3mapImported\\Ephemeral Slash Jade.mdl", x, y)
                BlzSetSpecialEffectZ(sfx, GetUnitZ(caster) + 75.)
                BlzSetSpecialEffectScale(sfx, 1.89 * ABOOST[pid])
                BlzSetSpecialEffectYaw(sfx, (GetUnitFacing(caster) + 180 * i) * bj_DEGTORAD)
                -- This model has only a one-second Stand, no Death sequence.
                -- Immediate destruction skips it; half speed needs two seconds.
                BlzPlaySpecialEffectWithTimeScale(sfx, ANIM_TYPE_STAND, 0.5)
                TQ:callDelayed(2., DestroyEffect, sfx)
            end

            MakeGroupInRange(pid, ug, x, y, thistype.aoe * ABOOST[pid], Condition(FilterEnemy))
            local multiplier = BlzGroupGetSize(ug) == 1 and 1.5 or 1.

            for target in each(ug) do
                DestroyEffect(AddSpecialEffectTarget("Objects\\Spawnmodels\\Critters\\Albatross\\CritterBloodAlbatross.mdl", target, "chest"))
                if active then
                    DamageTarget(caster, target, thistype.admg(pid, caster) * BOOST[pid] * multiplier, ATTACK_TYPE_NORMAL, MAGIC, thistype.tag)
                else
                    DamageTarget(caster, target, thistype.pdmg(pid, caster) * BOOST[pid] * multiplier, ATTACK_TYPE_NORMAL, MAGIC, thistype.tag)
                end
            end

            DestroyGroup(ug)
        end

        local function on_hit(source, target)
            local pid = GetPlayerId(GetOwningPlayer(source)) + 1
            thistype.count[pid] = thistype.count[pid] + 1
        end

        local function on_attack(source, target)
            local pid = GetPlayerId(GetOwningPlayer(source)) + 1
            if thistype.count[pid] >= thistype.times(pid, source) - 1 then
                thistype.count[pid] = 0

                spin(source, false)
            end
        end

        local function on_order(source, target, id)
            if id == ORDER_ID_MANA_SHIELD and GetUnitAbilityLevel(source, thistype.id) > 0 then
                if GetUnitState(source, UNIT_STATE_MANA) >= BlzGetUnitMaxMana(source) * 0.075 then
                    SetUnitState(source, UNIT_STATE_MANA, GetUnitState(source, UNIT_STATE_MANA) - BlzGetUnitMaxMana(source) * 0.075)

                    show_spin(source, false)
                    spin(source, true)
                else
                    UnitRemoveAbility(source, thistype.id)
                    show_spin(source, true)
                end
            end
        end

        function thistype.onSetup(u)
            EVENT_ON_HIT:register_unit_action(u, on_hit)
            EVENT_ON_ATTACK:register_unit_action(u, on_attack)
            EVENT_ON_ORDER:register_unit_action(u, on_order)
            EVENT_STAT_CHANGE:register_unit_action(u, manacost)
            EVENT_HERO_LEVEL_CHANGED:register_unit_action(u, update_level)

            -- Wait until the unit indexer finishes enumerating abilities.
            TQ:callDelayed(0.01, show_spin, u, false)
        end
    end

    ---@class PHANTOMSLASH : Spell
    ---@field dmg function
    ---@field slashing boolean[]
    PHANTOMSLASH = Spell.define("A07Y")
    do
        local thistype = PHANTOMSLASH
        thistype.slashing = {}

        thistype.values = {
            dmg = function(pid) local ablev = GetUnitAbilityLevel(Hero[pid], thistype.id) return GetHeroAgi(Hero[pid], true) * 1.5 * ablev end,
        }

        ---@type fun(pt: PlayerTimer): boolean
        local function periodic(pt)
            local x = GetUnitX(pt.source) + pt.speed * math.cos(pt.angle)
            local y = GetUnitY(pt.source) + pt.speed * math.sin(pt.angle)

            pt.dur = pt.dur - pt.speed

            if pt.dur > 0. and IsTerrainWalkable(x, y) then
                -- movement
                SetUnitXBounded(pt.source, x)
                SetUnitYBounded(pt.source, y)

                local ug = CreateGroup()
                MakeGroupInRange(pt.pid, ug, x, y, 200., Condition(FilterEnemy))

                for target in each(ug) do
                    if not IsUnitInGroup(target, pt.ug) then
                        GroupAddUnit(pt.ug, target)
                        MarkedForDeathDebuff:add(pt.source, target):duration(4.)
                        DamageTarget(pt.source, target, pt.dmg, ATTACK_TYPE_NORMAL, MAGIC, thistype.tag)
                    end
                end

                DestroyGroup(ug)

                return true
            end

            return false
        end

        local function onRemove(self)
            BlzUnitClearOrders(self.source, true)
            BlzUnitDisableAbility(self.source, thistype.id, false, false)

            thistype.slashing[self.pid] = false
            Unit[self.source].evasion = Unit[self.source].evasion - 100
            if Hero[self.pid] == self.source and UnitAlive(self.source) then
                BLADESPIN.ready(self.source)
            end
            SetUnitTimeScale(self.source, 1.)
            SetUnitAnimationByIndex(self.source, 4)
        end

        function thistype:onCast()
            thistype.slashing[self.pid] = true
            Unit[self.caster].evasion = Unit[self.caster].evasion + 100

            BlzUnitDisableAbility(self.caster, thistype.id, true, false)
            SetUnitState(self.caster, UNIT_STATE_MANA, GetUnitState(self.caster, UNIT_STATE_MANA) - BlzGetUnitMaxMana(self.caster) * (.1 - 0.025 * self.ablev))

            local pt = TimerList[self.pid]:add()
            pt.dur = math.min(750., SquareRoot(Pow(self.targetX - self.x, 2) + Pow(self.targetY - self.y, 2)))
            pt.speed = 60.
            pt.dmg = self.dmg * BOOST[self.pid]
            pt.angle = atan(self.targetY - self.y, self.targetX - self.x)
            pt.source = self.caster
            pt.ug = CreateGroup()
            pt.onRemove = onRemove

            TQ:callDelayed(FPS_32, IssueImmediateOrderById, pt.source, ORDER_ID_UNIMMOLATION)
            pt:startLoop(FPS_32, periodic)

            SetUnitTimeScale(self.caster, 1.5)
            SetUnitAnimationByIndex(self.caster, 5)
            BlzSetUnitFacingEx(self.caster, pt.angle * bj_RADTODEG)

            local sfx = AddSpecialEffect("war3mapImported\\ShadowWarrior.mdl", self.x, self.y)
            BlzSetSpecialEffectColorByPlayer(sfx, Player(self.pid - 1))
            BlzSetSpecialEffectYaw(sfx, pt.angle)
            FadeSFX(sfx, true)
            TQ:callDelayed(2., HideEffect, sfx)
            BlzPlaySpecialEffectWithTimeScale(sfx, ANIM_TYPE_ATTACK, 1.5)
        end

        local function on_order(source, target, id)
            if id == ORDER_ID_IMMOLATION and GetUnitAbilityLevel(source, thistype.id) > 0 and not IsUnitStunned(source) then
                local pid = GetPlayerId(GetOwningPlayer(source)) + 1
                local x, y = GetMouseX(pid), GetMouseY(pid)

                if x ~= 0 and y ~= 0 and not thistype.slashing[pid] then
                    local spell = thistype:create(source)
                    spell.targetX = x
                    spell.targetY = y
                    spell.x = GetUnitX(source)
                    spell.y = GetUnitY(source)

                    spell:onCast()
                end
            end
        end

        local manacost = function(u, key)
            if key == "int" or key == "bonus_mana" or key == "bonus_int" then
                local ablev = GetUnitAbilityLevel(u, thistype.id)
                BlzSetUnitAbilityManaCost(u, thistype.id, ablev - 1, R2I(BlzGetUnitMaxMana(u) * (.1 - 0.025 * ablev)))
            end
        end

        function thistype.onLearn(source, ablev, pid)
            EVENT_STAT_CHANGE:register_unit_action(source, manacost)
            EVENT_ON_ORDER:register_unit_action(source, on_order)
        end
    end
end, Debug and Debug.getLine())
