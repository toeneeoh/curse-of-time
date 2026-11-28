OnInit.final("BuffsHeroesAssassin", function(Require)
    Require('BuffSystem')
    Require('UnitTable')
    Require('SpellTools')

    local Unit = Unit
    local ghost_collision = FourCC('Aeth')

    ---@class MarkedForDeathDebuff : Buff
    MarkedForDeathDebuff = Buff.new()
    do
        local thistype = MarkedForDeathDebuff
        thistype.NAME            = "Marked for Death"
        thistype.DESC            = "This unit has -^$ms% movespeed"
        thistype.ICON            = "ReplaceableTextures\\CommandButtons\\BTNSacrificialSkull.blp"
        thistype.DISPEL_TYPE     = BUFF_NEGATIVE
        thistype.STACK_TYPE      = BUFF_STACK_PARTIAL

        function thistype:onRemove()
            local u = Unit[self.target]
            if self.changed_pathing and UnitAlive(self.target) then
                SetUnitPathing(self.target, true)
            end

            u.ms_percent = u.ms_percent + self.ms

            self.sfx.scale = 0
            u:removeEffect(self.sfx)
        end

        function thistype:onApply()
            local u = Unit[self.target]
            -- Ghost units already overlap other units and need their terrain
            -- pathing. Resetting pathing can bring their native collision back.
            self.changed_pathing = GetUnitAbilityLevel(self.target, ghost_collision) == 0
            if self.changed_pathing then SetUnitPathing(self.target, false) end

            self.ms = 0.5 * (math.min(1, u.ms_percent))
            self.sfx = u:addEffect("Abilities\\Spells\\Human\\Banish\\BanishTarget.mdl", "chest")

            u.ms_percent = u.ms_percent - self.ms
        end
    end

    ---@class SmokebombBuff : Buff
    ---@field evasion number
    SmokebombBuff = Buff.new()
    do
        local thistype = SmokebombBuff
        thistype.NAME            = "Smoke Bomb"
        thistype.ICON            = "ReplaceableTextures\\CommandButtons\\BTNSmokeBomb1.blp"
        thistype.DESC            = "This unit has +$evasion% evasion"
        thistype.AURA            = true
        thistype.DISPEL_TYPE     = BUFF_POSITIVE
        thistype.STACK_TYPE      = BUFF_STACK_PARTIAL

        function thistype:onRemove()
            Unit[self.target].evasion = Unit[self.target].evasion - self.evasion
        end

        function thistype:onApply()
            self.evasion = 18 + GetUnitAbilityLevel(self.source, SMOKEBOMB.id) * 2

            Unit[self.target].evasion = Unit[self.target].evasion + self.evasion
        end
    end

    ---@class SmokebombVeilBuff : Buff
    SmokebombVeilBuff = Buff.new()
    do
        local thistype = SmokebombVeilBuff
        thistype.NAME = "Smoke Veil"
        thistype.ICON = "ReplaceableTextures\\CommandButtons\\BTNSmokeBomb1.blp"
        thistype.DESC = "This unit has +100% evasion"
        thistype.DISPEL_TYPE = BUFF_POSITIVE
        thistype.STACK_TYPE = BUFF_STACK_PARTIAL
        function thistype:onApply()
            Unit[self.target].evasion = Unit[self.target].evasion + 100
        end
        function thistype:onRemove()
            Unit[self.target].evasion = Unit[self.target].evasion - 100
        end
    end

    ---@class SmokebombDebuff : Buff
    SmokebombDebuff = Buff.new()
    do
        local thistype = SmokebombDebuff
        thistype.NAME            = "Smoke Bomb"
        thistype.ICON            = "ReplaceableTextures\\CommandButtons\\BTNSmokeBomb1.blp"
        thistype.DESC            = "This unit has -^$ms% movespeed"
        thistype.DISPEL_TYPE     = BUFF_NEGATIVE
        thistype.STACK_TYPE      = BUFF_STACK_PARTIAL

        function thistype:onRemove()
            Unit[self.target].ms_percent = Unit[self.target].ms_percent + self.ms
        end

        function thistype:onApply()
            self.ms = (0.28 + 0.02 * GetUnitAbilityLevel(self.source, SMOKEBOMB.id)) * (math.min(1, Unit[self.target].ms_percent))

            Unit[self.target].ms_percent = Unit[self.target].ms_percent - self.ms
        end
    end

    ---@class BlinkStrikeBuff : Buff
    BlinkStrikeBuff = Buff.new()
    do
        local thistype = BlinkStrikeBuff
        thistype.NAME            = "Blink Strike"
        thistype.ICON            = "ReplaceableTextures\\CommandButtons\\BTNBlinkStrike1.blp"
        thistype.DESC            = "This unit has +$evasion% evasion"
        thistype.DISPEL_TYPE     = BUFF_POSITIVE
        thistype.STACK_TYPE      = BUFF_STACK_PARTIAL

        function thistype:onRemove()
            Unit[self.target]:removeEffect(self.sfx)
            Unit[self.target].evasion = Unit[self.target].evasion - self.evasion
        end

        function thistype:onApply()
            self.evasion = 30
            self.sfx = Unit[self.target]:addEffect("war3mapImported\\Windwalk.mdx", "origin")
            Unit[self.target].evasion = Unit[self.target].evasion + self.evasion
        end
    end

end, Debug and Debug.getLine())
