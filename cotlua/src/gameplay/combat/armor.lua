-- Pure armor math shared by damage prediction and the native damage event.
OnInit.global('Armor', function()
    Armor = {}
    function Armor.apply(amount, armor)
        -- Keep subtraction after the incoming multiplier: rearranging this to
        -- amount / (1 + armor * .05) changes single-precision combat rounding.
        if armor >= 0. then return amount - amount * (0.05 * armor / (1. + 0.05 * armor)) end
        return amount * (2. - 0.94 ^ -armor)
    end
    function Armor.multiplier(armor)
        return Armor.apply(1., armor)
    end

    function Armor.penetrationMultiplier(armor, penetration)
        local reduced = math.min(armor, armor - armor * penetration * 0.01)
        return Armor.multiplier(reduced) / Armor.multiplier(armor)
    end
end)
