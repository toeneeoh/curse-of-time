-- Early-Chaos gems. Stable logical IDs and ordinary quality rolls also work
-- while stored as bundle records or nested inside another item's save data.
OnInit.final("Socketables", function(Require)
    Require('RuntimeItemDefinitions')
    Require('Items')
    Require('StatSchema')

    Socketables = {
        LEVEL = 175,
        VENDOR_PRICE = {platinum = 50, crystal = 5},
        ADVANCED_CHISEL_PRICE = {crystal = 100},
        UNSOCKET_GOLD = 10000000, UNSOCKET_CRYSTALS = 5,
        REFINE_GOLD_STEP = 25000000, REFINE_CRYSTAL_STEP = 3,
        REFINE_MAX_STEPS = 10,
    }
    local S = Socketables
    local icon = 'ReplaceableTextures\\CommandButtons\\BTNShardOfPower.blp'
    -- IDs are authored save identities: append entries, never reorder/reuse.
    -- key, label, stat, minimum, maximum, fixed vendor value
    S.stats = {
        {'might', 'Might', ITEM_STRENGTH, 200, 4000, 800},
        {'finesse', 'Finesse', ITEM_AGILITY, 200, 4000, 800},
        {'wisdom', 'Wisdom', ITEM_INTELLIGENCE, 200, 4000, 800},
        {'vitality', 'Vitality', ITEM_HEALTH, 200, 2400, 1000},
        {'insight', 'Insight', ITEM_MANA, 100, 1200, 500},
        {'force', 'Force', ITEM_DAMAGE, 150, 1800, 750},
        {'guarding', 'Guarding', ITEM_ARMOR, 3, 36, 15},
        {'renewal', 'Renewal', ITEM_REGENERATION, 5, 60, 25},
        {'clarity', 'Clarity', ITEM_MANA_REGENERATION, 1, 12, 5},
        {'haste', 'Haste', ITEM_MOVESPEED, 2, 24, 10},
        {'elusion', 'Elusion', ITEM_EVASION, 1, 4, 2},
        {'fortitude', 'Fortitude', ITEM_DAMAGE_RESIST, 1, 4, 2},
        {'warding', 'Warding', ITEM_MAGIC_RESIST, 1, 4, 2},
        {'sorcery', 'Sorcery', ITEM_SPELL_POWER, 1, 16, 5},
        {'reach', 'Reach', ITEM_SPELL_AREA, 1, 8, 3},
        {'continuance', 'Continuance', ITEM_SPELL_DURATION, 1, 8, 3},
        {'precision', 'Precision', ITEM_CRIT_CHANCE, 1, 4, 2},
        {'ruin', 'Ruin', ITEM_CRIT_DAMAGE, 2, 16, 6},
        {'celerity', 'Celerity', ITEM_BASE_ATTACK_SPEED, 1, 6, 2},
        {'resolve', 'Resolve', STATUS_RESISTANCE, 1, 8, 3},
        {'avarice', 'Avarice', ITEM_GOLD_GAIN, 1, 10, 4},
        {'fortune', 'Fortune', ITEM_DROP_CHANCE, 1, 6, 2},
    }
    assert(#S.stats < 32, 'Socket stat IDs exceed their reserved pair stride.')
    local vendors, singles, pairs_by_index = {}, {}, {}
    local pair_names = {finesse_sorcery = 'Spellblade Jewel'}

    local function formula(entry, fixed, paired)
        local syntax = STAT_TAG[entry[3]].syntax
        if fixed then return '[' .. syntax .. '*' .. entry[6] .. ']' end
        local maximum = paired and math.max(entry[4] + 1, math.floor(entry[5] * .75)) or entry[5]
        return '[' .. syntax .. '*' .. entry[4] .. '|' .. maximum .. ']'
    end
    local function define(id, key, name, entries, fixed)
        local formulas, properties = {}, {}
        for _, entry in ipairs(entries) do
            formulas[#formulas + 1] = formula(entry, fixed, #entries == 2)
            properties[#properties + 1] = entry[3]
        end
        return RuntimeItemDefinitions.define('socket_' .. key, {
            id = id, carrier = 'I02Q', name = name, icon = icon,
            item_type = 12, display_rarity = fixed and 1 or #entries,
            tooltip = '[tier 12] [type 12] [req ' .. S.LEVEL .. '] [nocraft 1] [cost*100000] '
                .. table.concat(formulas, ' ') .. '|n|n|cff808080'
                .. (fixed and 'A precisely cut gem. Its property is fixed and cannot be refined.'
                    or 'A wild-cut gem. Refine one chosen property at the Anvil; a new roll may be better or worse.') .. '|r',
            metadata = {socket_gem = true, fixed = fixed, properties = properties},
            validate_saved = function(saved)
                if ((saved.id >> 13) & 0x7F) ~= 0 then return false end
                local state = saved.state or {}
                if #state == 0 then return true end
                if fixed or #state ~= 2 or type(state[2]) ~= 'number' or state[2] % 1 ~= 0
                    or state[2] < 1 or state[2] > 1000000 then return false end
                for _, stat in ipairs(properties) do if state[1] == stat then return true end end
                return false
            end,
            append_stats = function(item, text, alt_text)
                local stat = item.persistent_state[1]
                if stat and stat ~= 0 then
                    local line = '|nRefinement locked: ' .. STAT_TAG[stat].tag .. ' (' .. item.persistent_state[2] .. ' attempts)'
                    text[#text + 1], alt_text[#alt_text + 1] = line, line
                end
            end,
        })
    end
    for i, entry in ipairs(S.stats) do
        vendors[i] = define(500 + i, 'cut_' .. entry[1], 'Cut Gem of ' .. entry[2], {entry}, true)
        singles[i] = define(600 + i, entry[1], 'Gem of ' .. entry[2], {entry}, false)
        pairs_by_index[i] = {}
        for j = 1, i - 1 do
            local other = S.stats[j]
            local key = other[1] .. '_' .. entry[1]
            pairs_by_index[i][j] = define(2000 + i * 32 + j, key,
                pair_names[key] or (other[2] .. ' and ' .. entry[2] .. ' Jewel'), {other, entry}, false)
        end
    end

    function S.getVendorDefinitions() return vendors end
    function S.getVendorTooltip(index)
        local entry = S.stats[index]
        return 'Level Requirement: ' .. S.LEVEL .. '|n+' .. entry[6] .. (STAT_TAG[entry[3]].item_suffix or STAT_TAG[entry[3]].suffix or '')
            .. ' ' .. STAT_TAG[entry[3]].tag .. '|n|nFixed property. Requires a chisel to socket into equipment. Cannot be refined.'
    end
    function S.getProperties(item)
        local definition = item and item.runtime_definition
        local meta = definition and definition.metadata
        return meta and meta.socket_gem and meta.properties or nil
    end
    function S.isRolled(item)
        local definition = item and item.runtime_definition
        return S.getProperties(item) ~= nil and not definition.metadata.fixed
    end
    -- Taking the lower of two independent rolls makes excellent gems unusual.
    function S.rollQuality() return math.min(GetRandomInt(0, 63), GetRandomInt(0, 63)) end
    function S.createDrop(x, y, expire)
        local first = GetRandomInt(1, #singles)
        local definition = singles[first]
        if GetRandomInt(1, 100) <= 30 then
            local second = GetRandomInt(1, #singles - 1)
            if second >= first then second = second + 1 end
            definition = pairs_by_index[math.max(first, second)][math.min(first, second)]
        end
        local item = RuntimeItemDefinitions.create(definition, x, y, expire)
        if not item then return nil end
        for _, stat in ipairs(S.getProperties(item)) do
            item.quality[item.data.quality_index[stat]] = S.rollQuality()
        end
        item:update(true)
        return item
    end
    function S.createVendor(index, pid)
        local hero = Hero[pid]
        if not vendors[index] or not hero then return false end
        local item = RuntimeItemDefinitions.create(vendors[index], GetUnitX(hero), GetUnitY(hero))
        if not item then return false end
        PlayerAddItem(pid, item)
        return true
    end
end, Debug and Debug.getLine())
