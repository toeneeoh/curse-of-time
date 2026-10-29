-- Shared respawn tuning. Warning times and animations remain readable.
OnInit.global('BossDifficulty', function()
    BossDifficulty = {}
    BossDifficulty.names = {'Normal', 'Hard', 'Impossible'}
    function BossDifficulty.majority(votes)
        local total = (votes[1] or 0) + (votes[2] or 0) + (votes[3] or 0)
        for level = 1, 3 do if (votes[level] or 0) > total / 2 then return level end end
    end
    function BossDifficulty.startCooldown(unit, id, duration)
        BlzStartUnitAbilityCooldown(unit, id, duration * (Unit[unit].boss_skill_cooldown or 1.))
    end
    function BossDifficulty.apply(unit, difficulty)
        local data = Unit[unit]
        local multiplier = difficulty == 3 and 4. or difficulty == 2 and 2. or 1.
        local health = data.hp
        data.boss_difficulty = difficulty
        data.boss_skill_power = difficulty == 3 and 1.5 or 1.
        data.boss_skill_duration = difficulty == 3 and 1.5 or 1.
        data.boss_skill_cooldown = difficulty == 3 and .75 or 1.
        if multiplier > 1 then
            local base_damage = BlzGetUnitBaseDamage(unit, 0)
            data.str = data.str * multiplier
            -- Strength need not supply all of a boss's health, especially creeps.
            data.bonus_hp = data.bonus_hp + health * multiplier - data.hp
            BlzSetUnitBaseDamage(unit, base_damage * multiplier, 0)
            if data.bonus_damage ~= nil then data.bonus_damage = data.bonus_damage end
            data.mm = data.mm * multiplier
            Buff.dispelAll(unit)
        end
        if difficulty == 3 then
            local index, ability = 0, BlzGetUnitAbilityByIndex(unit, 0)
            while ability do
                local id = BlzGetAbilityId(ability)
                if Spells[id] or id == FourCC('A064') then
                    local levels = BlzGetAbilityIntegerField(ability, ABILITY_IF_LEVELS)
                    SetUnitAbilityLevel(unit, id, math.min(levels, GetUnitAbilityLevel(unit, id) + 1))
                    for level = 0, levels - 1 do
                        for _, field in ipairs({ABILITY_RLF_DURATION_NORMAL, ABILITY_RLF_DURATION_HERO}) do
                            local value = BlzGetAbilityRealLevelField(ability, field, level)
                            if value > 0 then BlzSetAbilityRealLevelField(ability, field, level, value * 1.5) end
                        end
                        -- Holy Light is a native cast rather than CastSpell.
                        if id == FourCC('A0FI') then
                            local value = BlzGetAbilityRealLevelField(ability, ABILITY_RLF_COOLDOWN, level)
                            BlzSetAbilityRealLevelField(ability, ABILITY_RLF_COOLDOWN, level, value * .75)
                            value = BlzGetAbilityRealLevelField(ability, ABILITY_RLF_AMOUNT_HEALED_DAMAGED_HHB1, level)
                            BlzSetAbilityRealLevelField(ability, ABILITY_RLF_AMOUNT_HEALED_DAMAGED_HHB1, level, value * 1.5)
                        end
                    end
                end
                index = index + 1; ability = BlzGetUnitAbilityByIndex(unit, index)
            end
            -- These two passives are scripted and have no native potency field.
            if GetUnitAbilityLevel(unit, FourCC('A0BH')) > 0 then data.evasion = math.min(75., data.evasion + 25.) end
            if GetUnitAbilityLevel(unit, FourCC('A04A')) > 0 then data.mr = data.mr * (.55 / .7) end
        end
        SetWidgetLife(unit, data.hp)
    end
end, Debug and Debug.getLine())
