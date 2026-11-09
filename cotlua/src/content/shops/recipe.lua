--[[
    recipe.lua

    Sets up shops and crafting recipes for items
]]

OnInit.final("Recipe", function(Require)
    Require('Units')
    Require('ShopRegistry')
    Require('ShopCatalog')
    Require('Prices')
    Require('Items')
    Require('MiningMaterials')
    Require('BossEquipment')

    -- Category order defines the existing UI filter masks. Both smiths share the
    -- first eleven entries; only the town smith has a Sets category.
    local category_specs = {
        {key = 'sword', icon = "ReplaceableTextures\\CommandButtons\\BTNThoriumMelee.blp", name = "Sword"},
        {key = 'heavy', icon = "ReplaceableTextures\\CommandButtons\\BTNImprovedStrengthOfTheMoon.tga", name = "Heavy"},
        {key = 'dagger', icon = "ReplaceableTextures\\CommandButtons\\BTNDaggerOfEscape.blp", name = "Dagger"},
        {key = 'bow', icon = "ReplaceableTextures\\CommandButtons\\BTNScoutsBow.blp", name = "Bow"},
        {key = 'staff', icon = "ReplaceableTextures\\CommandButtons\\BTNWitchDoctorAdept.blp", name = "Staff"},
        {key = 'plate', icon = "ReplaceableTextures\\CommandButtons\\BTNAdvancedMoonArmor.blp", name = "Plate"},
        {key = 'fullplate', icon = "ReplaceableTextures\\CommandButtons\\BTNArmorGolem.blp", name = "Fullplate"},
        {key = 'leather', icon = "ReplaceableTextures\\CommandButtons\\BTNLeatherUpgradeOne.blp", name = "Leather"},
        {key = 'cloth', icon = "ReplaceableTextures\\CommandButtons\\BTNMantleOfIntelligence.blp", name = "Cloth"},
        {key = 'Shield', icon = "ReplaceableTextures\\CommandButtons\\BTNHumanArmorUpTwo.blp", name = "Shield"},
        {key = 'misc', icon = "ReplaceableTextures\\CommandButtons\\BTNCrystalBall.blp", name = "Miscellaneous"},
        {key = 'sets', icon = "ReplaceableTextures\\CommandButtons\\BTNManaShield.blp", name = "Sets"},
    }
    local function add_categories(shop, count)
        local masks = {}
        for index = 1, count do
            local category = category_specs[index]
            masks[category.key] = ShopAddCategory(shop, category.icon, category.name)
        end
        return masks
    end

    -- Keep price -> offer -> components in its original order: creating recipe
    -- descriptors can preload native item data, so registration order matters.
    local function add_recipe(shop, row)
        SetItemPrice(row.item, row.price)
        ShopAddItem(shop, row.item, row.categories)
        ItemAddComponents(row.item, row.components)
    end

    local sword, heavy, dagger, bow, staff, plate, fullplate, leather, cloth, Shield, misc, sets
    local town_smith = FourCC('n02C')  ---@type integer -- town smith
    local reclusive_smith = FourCC('n09D')  ---@type integer -- reclusive blacksmith

    -- savior's sword
    SetItemPrice('I02B:0', 20000)
    -- savior's armor
    SetItemPrice('I02C:0', 20000)
    -- runic white bow
    SetItemPrice('I0EY:0', 20000)
    -- runic white blade
    SetItemPrice('I074:0', 20000)
    -- mystic staff
    SetItemPrice('I03U:0', 20000)
    -- mysterious cloak
    SetItemPrice('I07F:0', 20000)
    -- vengeful paladin's hammer
    SetItemPrice('I03P:0', 20000)
    -- paladin's holy book
    SetItemPrice('I0F9:0', 20000)
    -- dwarven axe
    SetItemPrice('I079:0', 20000)
    -- dwarven warhammer
    SetItemPrice('I0FC:0', 20000)
    -- old broken gods scepter
    SetItemPrice('I00A:0', 80000)
    -- godslayer set
    SetItemPrice('I0JR:0', 100000)
    -- dwarven set
    SetItemPrice('I08K:0', 100000)
    -- dragoon set
    SetItemPrice('I0F4:0', 100000)
    -- mystic set
    SetItemPrice('I0F5:0', 100000)
    -- paladin set
    SetItemPrice('I012:0', 150000)
    -- aura of gods
    SetItemPrice('I04J:0', 400000)

    CreateShop(town_smith, 1000.)
    CreateShop(reclusive_smith, 1000.)

    local masks = add_categories(town_smith, #category_specs)
    sword = masks.sword
    heavy = masks.heavy
    dagger = masks.dagger
    bow = masks.bow
    staff = masks.staff
    plate = masks.plate
    fullplate = masks.fullplate
    leather = masks.leather
    cloth = masks.cloth
    Shield = masks.Shield
    misc = masks.misc
    sets = masks.sets
    add_categories(reclusive_smith, #category_specs - 1)

    -- ursa components
    ShopAddItem(town_smith, 'I06T:0', sword)
    ShopAddItem(town_smith, 'I034:0', heavy)
    ShopAddItem(town_smith, 'I0FG:0', dagger)
    ShopAddItem(town_smith, 'I06R:0', bow)
    ShopAddItem(town_smith, 'I0FT:0', staff)
    ShopAddItem(town_smith, 'I035:0', plate)
    ShopAddItem(town_smith, 'I0FQ:0', fullplate)
    ShopAddItem(town_smith, 'I0FO:0', leather)
    ShopAddItem(town_smith, 'I07O:0', cloth)

    -- ursa sets
    -- sword
    add_recipe(town_smith, {item = 'I0H5:0', price = 2000, categories = sets + sword + plate,
        components = "I06T I06T I06T I035 I035 I034"})
    -- heavy
    add_recipe(town_smith, {item = 'I0H6:0', price = 2000, categories = sets + heavy + fullplate,
        components = "I0FQ I0FQ I0FQ I034 I034 I035"})
    -- dagger
    add_recipe(town_smith, {item = 'I0H7:0', price = 2000, categories = sets + dagger + leather,
        components = "I0FG I0FG I0FG I0FO I0FO I0FO"})
    -- bow
    add_recipe(town_smith, {item = 'I0H8:0', price = 2000, categories = sets + bow + leather,
        components = "I06R I06R I06R I0FO I0FO I0FO"})
    -- staff
    add_recipe(town_smith, {item = 'I0H9:0', price = 2000, categories = sets + staff + cloth,
        components = "I0FT I0FT I0FT I07O I07O I07O"})

    -- ogre components
    ShopAddItem(town_smith, 'I08B:0', sword)
    ShopAddItem(town_smith, 'I08I:0', heavy)
    ShopAddItem(town_smith, 'I08F:0', dagger)
    ShopAddItem(town_smith, 'I08E:0', bow)
    ShopAddItem(town_smith, 'I0FE:0', staff)
    ShopAddItem(town_smith, 'I0FD:0', plate)
    ShopAddItem(town_smith, 'I08R:0', fullplate)
    ShopAddItem(town_smith, 'I07Y:0', leather)
    ShopAddItem(town_smith, 'I07W:0', cloth)

    -- ogre sets
    -- sword
    add_recipe(town_smith, {item = 'I0HA:0', price = 8000, categories = sets + sword + plate,
        components = "I08B I08B I08B I0FD I0FD I08I"})
    -- heavy
    add_recipe(town_smith, {item = 'I0HB:0', price = 8000, categories = sets + heavy + fullplate,
        components = "I08R I08R I08R I08I I08I I0FD"})
    -- dagger
    add_recipe(town_smith, {item = 'I0HC:0', price = 8000, categories = sets + dagger + leather,
        components = "I08F I08F I08F I07Y I07Y I07Y"})
    -- bow
    add_recipe(town_smith, {item = 'I0HD:0', price = 8000, categories = sets + bow + leather,
        components = "I08E I08E I08E I07Y I07Y I07Y"})
    -- staff
    add_recipe(town_smith, {item = 'I0HE:0', price = 8000, categories = sets + staff + cloth,
        components = "I0FE I0FE I0FE I07W I07W I07W"})

    -- unbroken components
    ShopAddItem(town_smith, 'I02E:0', sword)
    ShopAddItem(town_smith, 'I023:0', heavy)
    ShopAddItem(town_smith, 'I011:0', dagger)
    ShopAddItem(town_smith, 'I00S:0', bow)
    ShopAddItem(town_smith, 'I00Z:0', staff)
    ShopAddItem(town_smith, 'I01W:0', plate)
    ShopAddItem(town_smith, 'I0FS:0', fullplate)
    ShopAddItem(town_smith, 'I0FY:0', leather)
    ShopAddItem(town_smith, 'I0FR:0', cloth)

    -- unbroken sets
    -- sword
    add_recipe(town_smith, {item = 'I0HF:0', price = 32000, categories = sets + sword + plate,
        components = "I02E I02E I02E I01W I01W I023"})
    -- heavy
    add_recipe(town_smith, {item = 'I0HG:0', price = 32000, categories = sets + heavy + fullplate,
        components = "I0FS I0FS I0FS I023 I023 I01W"})
    -- dagger
    add_recipe(town_smith, {item = 'I0HH:0', price = 32000, categories = sets + dagger + leather,
        components = "I011 I011 I011 I0FY I0FY I0FY"})
    -- bow
    add_recipe(town_smith, {item = 'I0HI:0', price = 32000, categories = sets + bow + leather,
        components = "I00S I00S I00S I0FY I0FY I0FY"})
    -- staff
    add_recipe(town_smith, {item = 'I0HJ:0', price = 32000, categories = sets + staff + cloth,
        components = "I00Z I00Z I00Z I0FR I0FR I0FR"})

    -- magnataur components
    ShopAddItem(town_smith, 'I06J:0', sword)
    ShopAddItem(town_smith, 'I06I:0', heavy)
    ShopAddItem(town_smith, 'I06L:0', dagger)
    ShopAddItem(town_smith, 'I06K:0', bow)
    ShopAddItem(town_smith, 'I07H:0', staff)
    ShopAddItem(town_smith, 'I01Q:0', plate)
    ShopAddItem(town_smith, 'I01N:0', fullplate)
    ShopAddItem(town_smith, 'I019:0', leather)
    ShopAddItem(town_smith, 'I015:0', cloth)

    -- magnataur sets
    -- sword
    add_recipe(town_smith, {item = 'I0HK:0', price = 100000, categories = sets + sword + plate,
        components = "I06J I06J I06J I01Q I01Q I06I"})
    -- heavy
    add_recipe(town_smith, {item = 'I0HL:0', price = 100000, categories = sets + heavy + fullplate,
        components = "I01N I01N I01N I06I I06I I01Q"})
    -- dagger
    add_recipe(town_smith, {item = 'I0HM:0', price = 100000, categories = sets + dagger + leather,
        components = "I06L I06L I06L I019 I019 I019"})
    -- bow
    add_recipe(town_smith, {item = 'I0HN:0', price = 100000, categories = sets + bow + leather,
        components = "I06K I06K I06K I019 I019 I019"})
    -- staff
    add_recipe(town_smith, {item = 'I0HO:0', price = 100000, categories = sets + staff + cloth,
        components = "I07H I07H I07H I015 I015 I015"})

    -- devourer components
    ShopAddItem(town_smith, 'I009:0', sword)
    ShopAddItem(town_smith, 'I006:0', heavy)
    ShopAddItem(town_smith, 'I00W:0', dagger)
    ShopAddItem(town_smith, 'I02W:0', bow)
    ShopAddItem(town_smith, 'I02V:0', staff)
    ShopAddItem(town_smith, 'I013:0', plate)
    ShopAddItem(town_smith, 'I017:0', fullplate)
    ShopAddItem(town_smith, 'I01P:0', leather)
    ShopAddItem(town_smith, 'I02I:0', cloth)

    -- devourer sets
    -- sword
    add_recipe(town_smith, {item = 'I04R:0', price = 200000, categories = sets + sword + plate,
        components = "I009 I009 I009 I013 I013 I017"})
    -- heavy
    add_recipe(town_smith, {item = 'I04K:0', price = 200000, categories = sets + heavy + fullplate,
        components = "I006 I006 I006 I017 I017 I013"})
    -- dagger
    add_recipe(town_smith, {item = 'I047:0', price = 200000, categories = sets + dagger + leather,
        components = "I00W I00W I00W I01P I01P I01P"})
    -- bow
    add_recipe(town_smith, {item = 'I02J:0', price = 200000, categories = sets + bow + leather,
        components = "I02W I02W I02W I01P I01P I01P"})
    -- staff
    add_recipe(town_smith, {item = 'I04P:0', price = 200000, categories = sets + staff + cloth,
        components = "I02V I02V I02V I02I I02I I02I"})

    -- godslayer set
    ShopAddItem(town_smith, 'I0JR:0', sets + plate)
    ItemAddComponents('I0JR:0', "I02B I02C I02O")

    -- dwarven set
    ShopAddItem(town_smith, 'I08K:0', sets + fullplate)
    ItemAddComponents('I08K:0', "I079 I0FC I07B")

    -- dragoon set
    ShopAddItem(town_smith, 'I0F4:0', sets + leather)
    ItemAddComponents('I0F4:0', "I0EY I074 I04N I0EX")

    -- forgotten mystic set
    ShopAddItem(town_smith, 'I0F5:0', sets + cloth)
    ItemAddComponents('I0F5:0', "I03U I07F I0F3")

    -- paladin set
    ShopAddItem(town_smith, 'I012:0', sets + Shield)
    ItemAddComponents('I012:0', "I03P I0FX I0C0 I0F9")

    -- aura of gods
    ShopAddItem(town_smith, 'I04J:0', sets + misc)
    ItemAddComponents('I04J:0', "I00A I030 I04I I031 I02Z")

    -- demon components
    ShopAddItem(town_smith, 'I06S:0', sword)
    ShopAddItem(town_smith, 'I04T:0', heavy)
    ShopAddItem(town_smith, 'I06U:0', dagger)
    ShopAddItem(town_smith, 'I06O:0', bow)
    ShopAddItem(town_smith, 'I06Q:0', staff)
    ShopAddItem(town_smith, 'I073:0', plate)
    ShopAddItem(town_smith, 'I075:0', fullplate)
    ShopAddItem(town_smith, 'I06Z:0', leather)
    ShopAddItem(town_smith, 'I06W:0', cloth)

    -- demon sets
    -- sword
    add_recipe(town_smith, {item = 'I0CK:0', price = 250000, categories = sets + sword + plate,
        components = "I06S I06S I06S I073 I073 I04T"})
    -- heavy
    add_recipe(town_smith, {item = 'I0BN:0', price = 250000, categories = sets + heavy + fullplate,
        components = "I075 I075 I075 I04T I04T I073"})
    -- dagger
    add_recipe(town_smith, {item = 'I0BO:0', price = 250000, categories = sets + dagger + leather,
        components = "I06U I06U I06U I06Z I06Z I06Z"})
    -- bow
    add_recipe(town_smith, {item = 'I0CU:0', price = 250000, categories = sets + bow + leather,
        components = "I06O I06O I06O I06Z I06Z I06Z"})
    -- staff
    add_recipe(town_smith, {item = 'I0CT:0', price = 250000, categories = sets + staff + cloth,
        components = "I06Q I06Q I06Q I06W I06W I06W"})

    -- horror components
    ShopAddItem(town_smith, 'I07M:0', sword)
    ShopAddItem(town_smith, 'I07A:0', heavy)
    ShopAddItem(town_smith, 'I07L:0', dagger)
    ShopAddItem(town_smith, 'I07P:0', bow)
    ShopAddItem(town_smith, 'I077:0', staff)
    ShopAddItem(town_smith, 'I07E:0', plate)
    ShopAddItem(town_smith, 'I07I:0', fullplate)
    ShopAddItem(town_smith, 'I07G:0', leather)
    ShopAddItem(town_smith, 'I07C:0', cloth)
    ShopAddItem(town_smith, 'I07K:0', misc)
    ShopAddItem(town_smith, 'I05D:0', Shield)

    -- horror sets
    -- sword
    add_recipe(town_smith, {item = 'I0CV:0', price = 500000, categories = sets + sword + plate,
        components = "I07M I07M I07M I07E I07E I07A I07A"})
    -- heavy
    add_recipe(town_smith, {item = 'I0C2:0', price = 500000, categories = sets + heavy + fullplate,
        components = "I07I I07I I07I I07A I07A I07E I05D"})
    -- dagger
    add_recipe(town_smith, {item = 'I0C1:0', price = 500000, categories = sets + dagger + leather,
        components = "I07L I07L I07L I07G I07G I07G I07K"})
    -- bow
    add_recipe(town_smith, {item = 'I0CW:0', price = 500000, categories = sets + bow + leather,
        components = "I07P I07P I07P I07G I07G I07G I07K"})
    -- staff
    add_recipe(town_smith, {item = 'I0CX:0', price = 500000, categories = sets + staff + cloth,
        components = "I077 I077 I077 I07C I07C I07C I07K"})

    -- despair components
    ShopAddItem(town_smith, 'I07V:0', sword)
    ShopAddItem(town_smith, 'I07X:0', heavy)
    ShopAddItem(town_smith, 'I07Z:0', dagger)
    ShopAddItem(town_smith, 'I07R:0', bow)
    ShopAddItem(town_smith, 'I07T:0', staff)
    ShopAddItem(town_smith, 'I087:0', plate)
    ShopAddItem(town_smith, 'I089:0', fullplate)
    ShopAddItem(town_smith, 'I083:0', leather)
    ShopAddItem(town_smith, 'I081:0', cloth)
    ShopAddItem(town_smith, 'I05P:0', misc)

    -- despair sets
    -- sword
    add_recipe(town_smith, {item = 'I0CY:0', price = {gold = 500000, platinum = 1, crystal = 1}, categories = sets + sword + plate,
        components = "I07V I07V I07V I087 I087 I07X"})
    -- heavy
    add_recipe(town_smith, {item = 'I0BQ:0', price = {gold = 500000, platinum = 1, crystal = 1}, categories = sets + heavy + fullplate,
        components = "I089 I089 I089 I07X I07X I087"})
    -- dagger
    add_recipe(town_smith, {item = 'I0BP:0', price = {gold = 500000, platinum = 1, crystal = 1}, categories = sets + dagger + leather,
        components = "I07Z I07Z I07Z I083 I083 I083"})
    -- bow
    add_recipe(town_smith, {item = 'I0CZ:0', price = {gold = 500000, platinum = 1, crystal = 1}, categories = sets + bow + leather,
        components = "I07R I07R I07R I083 I083 I083"})
    -- staff
    add_recipe(town_smith, {item = 'I0D3:0', price = {gold = 500000, platinum = 1, crystal = 1}, categories = sets + staff + cloth,
        components = "I07T I07T I07T I081 I081 I081"})

    -- abyssal components
    ShopAddItem(town_smith, 'I06A:0', sword)
    ShopAddItem(town_smith, 'I06D:0', heavy)
    ShopAddItem(town_smith, 'I06B:0', dagger)
    ShopAddItem(town_smith, 'I06C:0', bow)
    ShopAddItem(town_smith, 'I09N:0', staff)
    ShopAddItem(town_smith, 'I09X:0', plate)
    ShopAddItem(town_smith, 'I0A0:0', fullplate)
    ShopAddItem(town_smith, 'I0A2:0', leather)
    ShopAddItem(town_smith, 'I0A5:0', cloth)

    -- abyssal sets
    -- sword
    add_recipe(town_smith, {item = 'I0C9:0', price = {platinum = 4, crystal = 2}, categories = sets + sword + plate,
        components = "I06A I06A I06A I09X I09X I06D"})
    -- heavy
    add_recipe(town_smith, {item = 'I0C8:0', price = {platinum = 4, crystal = 2}, categories = sets + heavy + fullplate,
        components = "I0A0 I0A0 I0A0 I06D I06D I09X"})
    -- dagger
    add_recipe(town_smith, {item = 'I0C7:0', price = {platinum = 4, crystal = 2}, categories = sets + dagger + leather,
        components = "I06B I06B I06B I0A2 I0A2 I0A2"})
    -- bow
    add_recipe(town_smith, {item = 'I0C6:0', price = {platinum = 4, crystal = 2}, categories = sets + bow + leather,
        components = "I06C I06C I06C I0A2 I0A2 I0A2"})
    -- staff
    add_recipe(town_smith, {item = 'I0C5:0', price = {platinum = 4, crystal = 2}, categories = sets + staff + cloth,
        components = "I09N I09N I09N I0A5 I0A5 I0A5"})

    -- void components
    ShopAddItem(town_smith, 'I08C:0', sword)
    ShopAddItem(town_smith, 'I08D:0', heavy)
    ShopAddItem(town_smith, 'I08J:0', dagger)
    ShopAddItem(town_smith, 'I08H:0', bow)
    ShopAddItem(town_smith, 'I08G:0', staff)
    ShopAddItem(town_smith, 'I08S:0', plate)
    ShopAddItem(town_smith, 'I08U:0', fullplate)
    ShopAddItem(town_smith, 'I08O:0', leather)
    ShopAddItem(town_smith, 'I08M:0', cloth)
    ShopAddItem(town_smith, 'I055:0', misc)
    ShopAddItem(town_smith, 'I04Y:0', misc)
    ShopAddItem(town_smith, 'I08N:0', misc)
    ShopAddItem(town_smith, 'I04W:0', Shield)

    -- void sets
    -- sword
    add_recipe(town_smith, {item = 'I0D7:0', price = {platinum = 9, crystal = 3}, categories = sets + sword + plate,
        components = "I08C I08C I08C I08S I08S I08D I055"})
    -- heavy
    add_recipe(town_smith, {item = 'I0C4:0', price = {platinum = 9, crystal = 3}, categories = sets + heavy + fullplate,
        components = "I08U I08U I08U I08D I08D I08S I04W"})
    -- dagger
    add_recipe(town_smith, {item = 'I0C3:0', price = {platinum = 9, crystal = 3}, categories = sets + dagger + leather,
        components = "I08J I08J I08J I08O I08O I08O I055"})
    -- bow
    add_recipe(town_smith, {item = 'I0D5:0', price = {platinum = 9, crystal = 3}, categories = sets + bow + leather,
        components = "I08H I08H I08H I08O I08O I08O I055"})
    -- staff
    add_recipe(town_smith, {item = 'I0D6:0', price = {platinum = 9, crystal = 3}, categories = sets + staff + cloth,
        components = "I08G I08G I08G I08M I08M I08M I04Y"})

    -- nightmare components
    ShopAddItem(town_smith, 'I09P:0', sword)
    ShopAddItem(town_smith, 'I09V:0', heavy)
    ShopAddItem(town_smith, 'I09R:0', dagger)
    ShopAddItem(town_smith, 'I09S:0', bow)
    ShopAddItem(town_smith, 'I09T:0', staff)
    ShopAddItem(town_smith, 'I0A7:0', plate)
    ShopAddItem(town_smith, 'I0A9:0', fullplate)
    ShopAddItem(town_smith, 'I0AC:0', leather)
    ShopAddItem(town_smith, 'I0AB:0', cloth)

    -- nightmare sets
    -- sword
    add_recipe(town_smith, {item = 'I0CB:0', price = {platinum = 16, crystal = 6}, categories = sets + sword + plate,
        components = "I09P I09P I09P I09P I0A7 I0A7 I09V"})
    -- heavy
    add_recipe(town_smith, {item = 'I0CA:0', price = {platinum = 16, crystal = 6}, categories = sets + heavy + fullplate,
        components = "I0A9 I0A9 I0A9 I09V I09V I09V I0A7"})
    -- dagger
    add_recipe(town_smith, {item = 'I0CD:0', price = {platinum = 16, crystal = 6}, categories = sets + dagger + leather,
        components = "I09R I09R I09R I09R I0AC I0AC I0AC"})
    -- bow
    add_recipe(town_smith, {item = 'I0CE:0', price = {platinum = 16, crystal = 6}, categories = sets + bow + leather,
        components = "I09S I09S I09S I09S I0AC I0AC I0AC"})
    -- staff
    add_recipe(town_smith, {item = 'I0CF:0', price = {platinum = 16, crystal = 6}, categories = sets + staff + cloth,
        components = "I09T I09T I09T I09T I0AB I0AB I0AB"})

    -- hell components
    ShopAddItem(town_smith, 'I05G:0', sword)
    ShopAddItem(town_smith, 'I08W:0', heavy)
    ShopAddItem(town_smith, 'I08Z:0', dagger)
    ShopAddItem(town_smith, 'I091:0', bow)
    ShopAddItem(town_smith, 'I093:0', staff)
    ShopAddItem(town_smith, 'I097:0', plate)
    ShopAddItem(town_smith, 'I098:0', leather)
    ShopAddItem(town_smith, 'I05H:0', fullplate)
    ShopAddItem(town_smith, 'I095:0', cloth)
    ShopAddItem(town_smith, 'I05I:0', misc)

    -- hell sets
    -- sword
    add_recipe(town_smith, {item = 'I0D8:0', price = {platinum = 25, crystal = 10}, categories = sets + sword + plate,
        components = "I05G I05G I05G I097 I097 I08W I05I"})
    -- heavy
    add_recipe(town_smith, {item = 'I0BW:0', price = {platinum = 25, crystal = 10}, categories = sets + heavy + fullplate,
        components = "I05H I05H I05H I08W I08W I08W I097"})
    -- dagger
    add_recipe(town_smith, {item = 'I0BU:0', price = {platinum = 25, crystal = 10}, categories = sets + dagger + leather,
        components = "I08Z I08Z I08Z I098 I098 I098 I05I"})
    -- bow
    add_recipe(town_smith, {item = 'I0DK:0', price = {platinum = 25, crystal = 10}, categories = sets + bow + leather,
        components = "I091 I091 I091 I098 I098 I098 I05I"})
    -- staff
    add_recipe(town_smith, {item = 'I0DJ:0', price = {platinum = 25, crystal = 10}, categories = sets + staff + cloth,
        components = "I093 I093 I093 I093 I095 I095 I095"})

    -- existence components
    ShopAddItem(town_smith, 'I09K:0', sword)
    ShopAddItem(town_smith, 'I09M:0', heavy)
    ShopAddItem(town_smith, 'I09I:0', dagger)
    ShopAddItem(town_smith, 'I09G:0', bow)
    ShopAddItem(town_smith, 'I09E:0', staff)
    ShopAddItem(town_smith, 'I09U:0', plate)
    ShopAddItem(town_smith, 'I09W:0', fullplate)
    ShopAddItem(town_smith, 'I09Q:0', leather)
    ShopAddItem(town_smith, 'I09O:0', cloth)

    -- existence sets
    -- sword
    add_recipe(town_smith, {item = 'I0DX:0', price = {platinum = 40, crystal = 15}, categories = sets + sword + plate,
        components = "I09K I09K I09K I09K I09U I09U I09M"})
    -- heavy
    add_recipe(town_smith, {item = 'I0BT:0', price = {platinum = 40, crystal = 15}, categories = sets + heavy + fullplate,
        components = "I09W I09W I09W I09M I09M I09M I09U"})
    -- dagger
    add_recipe(town_smith, {item = 'I0BR:0', price = {platinum = 40, crystal = 15}, categories = sets + dagger + leather,
        components = "I09I I09I I09I I09I I09Q I09Q I09Q"})
    -- bow
    add_recipe(town_smith, {item = 'I0DL:0', price = {platinum = 40, crystal = 15}, categories = sets + bow + leather,
        components = "I09G I09G I09G I09G I09Q I09Q I09Q"})
    -- staff
    add_recipe(town_smith, {item = 'I0DY:0', price = {platinum = 40, crystal = 15}, categories = sets + staff + cloth,
        components = "I09E I09E I09E I09E I09O I09O I09O"})

    -- astral components
    ShopAddItem(town_smith, 'I0A3:0', sword)
    ShopAddItem(town_smith, 'I0A6:0', heavy)
    ShopAddItem(town_smith, 'I0A1:0', dagger)
    ShopAddItem(town_smith, 'I0A4:0', bow)
    ShopAddItem(town_smith, 'I09Z:0', staff)
    ShopAddItem(town_smith, 'I0AL:0', plate)
    ShopAddItem(town_smith, 'I0AN:0', fullplate)
    ShopAddItem(town_smith, 'I0AA:0', leather)
    ShopAddItem(town_smith, 'I0A8:0', cloth)

    -- astral sets
    -- sword
    add_recipe(town_smith, {item = 'I0E0:0', price = {platinum = 75, crystal = 30}, categories = sets + sword + plate,
        components = "I0A3 I0A3 I0A3 I0A3 I0AL I0AL I0A6"})
    -- heavy
    add_recipe(town_smith, {item = 'I0BM:0', price = {platinum = 75, crystal = 30}, categories = sets + heavy + fullplate,
        components = "I0AN I0AN I0AN I0A6 I0A6 I0A6 I0AL"})
    -- dagger
    add_recipe(town_smith, {item = 'I0DZ:0', price = {platinum = 75, crystal = 30}, categories = sets + dagger + leather,
        components = "I0A1 I0A1 I0A1 I0A1 I0AA I0AA I0AA"})
    -- bow
    add_recipe(town_smith, {item = 'I059:0', price = {platinum = 75, crystal = 30}, categories = sets + bow + leather,
        components = "I0A4 I0A4 I0A4 I0A4 I0AA I0AA I0AA"})
    -- staff
    add_recipe(town_smith, {item = 'I0E1:0', price = {platinum = 75, crystal = 30}, categories = sets + staff + cloth,
        components = "I09Z I09Z I09Z I09Z I0A8 I0A8 I0A8"})

    -- dimensional components
    ShopAddItem(town_smith, 'I0AO:0', sword)
    ShopAddItem(town_smith, 'I0AQ:0', heavy)
    ShopAddItem(town_smith, 'I0AT:0', dagger)
    ShopAddItem(town_smith, 'I0AR:0', bow)
    ShopAddItem(town_smith, 'I0AW:0', staff)
    ShopAddItem(town_smith, 'I0AY:0', plate)
    ShopAddItem(town_smith, 'I0B0:0', fullplate)
    ShopAddItem(town_smith, 'I0B2:0', leather)
    ShopAddItem(town_smith, 'I0B3:0', cloth)

    -- dimensional sets
    -- sword
    add_recipe(town_smith, {item = 'I0CG:0', price = {platinum = 135, crystal = 55}, categories = sets + sword + plate,
        components = "I0AO I0AO I0AO I0AO I0AY I0AY I0AQ"})
    -- heavy
    add_recipe(town_smith, {item = 'I0FH:0', price = {platinum = 135, crystal = 55}, categories = sets + heavy + fullplate,
        components = "I0B0 I0B0 I0B0 I0AQ I0AQ I0AQ I0AY"})
    -- dagger
    add_recipe(town_smith, {item = 'I0CI:0', price = {platinum = 135, crystal = 55}, categories = sets + dagger + leather,
        components = "I0AT I0AT I0AT I0AT I0B2 I0B2 I0B2"})
    -- bow
    add_recipe(town_smith, {item = 'I0FI:0', price = {platinum = 135, crystal = 55}, categories = sets + bow + leather,
        components = "I0AR I0AR I0AR I0AR I0B2 I0B2 I0B2"})
    -- staff
    add_recipe(town_smith, {item = 'I0FZ:0', price = {platinum = 135, crystal = 55}, categories = sets + staff + cloth,
        components = "I0AW I0AW I0AW I0AW I0B3 I0B3 I0B3"})
    -- Eclipse components and sets (one progression step above Dimensionals).
    ShopAddItem(town_smith, 'I0OL:0', sword)
    ShopAddItem(town_smith, 'I0OM:0', heavy)
    ShopAddItem(town_smith, 'I0ON:0', dagger)
    ShopAddItem(town_smith, 'I0OO:0', bow)
    ShopAddItem(town_smith, 'I0OP:0', staff)
    ShopAddItem(town_smith, 'I0OQ:0', plate)
    ShopAddItem(town_smith, 'I0OR:0', fullplate)
    ShopAddItem(town_smith, 'I0OS:0', leather)
    ShopAddItem(town_smith, 'I0OT:0', cloth)
    for _, key in ipairs({'I0OY:0', 'I0OZ:0', 'I0NX:0', 'I0NY:0', 'I0NZ:0'}) do
        SetItemPrice(key, {platinum = 225, crystal = 90})
    end
    ShopAddItem(town_smith, 'I0OY:0', sets + sword + plate)
    ItemAddComponents('I0OY:0', 'I0OL I0OL I0OL I0OL I0OQ I0OQ I0OM')
    ShopAddItem(town_smith, 'I0OZ:0', sets + heavy + fullplate)
    ItemAddComponents('I0OZ:0', 'I0OR I0OR I0OR I0OM I0OM I0OM I0OQ')
    ShopAddItem(town_smith, 'I0NX:0', sets + dagger + leather)
    ItemAddComponents('I0NX:0', 'I0ON I0ON I0ON I0ON I0OS I0OS I0OS')
    ShopAddItem(town_smith, 'I0NY:0', sets + bow + leather)
    ItemAddComponents('I0NY:0', 'I0OO I0OO I0OO I0OO I0OS I0OS I0OS')
    ShopAddItem(town_smith, 'I0NZ:0', sets + staff + cloth)
    ItemAddComponents('I0NZ:0', 'I0OP I0OP I0OP I0OP I0OT I0OT I0OT')

    -- cheese shield
    -- call ShopAddItem(reclusive_smith, 'I01Y:0', misc)
    add_recipe(reclusive_smith, {item = 'I038:0', price = 100, categories = misc,
        components = "I01Y"})

    -- hydra weapons
    SetItemPrice('I02N:0', 5000)
    SetItemPrice('I072:0', 5000)
    SetItemPrice('I06Y:0', 5000)
    SetItemPrice('I070:0', 5000)
    SetItemPrice('I071:0', 5000)
    ShopAddItem(reclusive_smith, 'I02N:0', sword)
    ShopAddItem(reclusive_smith, 'I072:0', heavy)
    ShopAddItem(reclusive_smith, 'I06Y:0', dagger)
    ShopAddItem(reclusive_smith, 'I070:0', bow)
    ShopAddItem(reclusive_smith, 'I071:0', staff)

    ItemAddComponents('I02N:0', "I07N")
    ItemAddComponents('I072:0', "I07N")
    ItemAddComponents('I06Y:0', "I07N")
    ItemAddComponents('I070:0', "I07N")
    ItemAddComponents('I071:0', "I07N")

    -- iron golem fist
    -- call ShopAddItem(reclusive_smith, 'I02Q:0', misc)

    add_recipe(reclusive_smith, {item = 'I046:0', price = 75000, categories = misc,
        components = "I02Q I02Q I02Q I02Q I02Q I02Q"})

    -- dragon armor
    SetItemPrice('I048:0', 10000)
    SetItemPrice('I02U:0', 10000)
    SetItemPrice('I064:0', 10000)
    SetItemPrice('I02P:0', 10000)
    ShopAddItem(reclusive_smith, 'I048:0', plate)
    ShopAddItem(reclusive_smith, 'I02U:0', fullplate)
    ShopAddItem(reclusive_smith, 'I064:0', leather)
    ShopAddItem(reclusive_smith, 'I02P:0', cloth)

    ItemAddComponents('I048:0', "I05Z I05Z I056")
    ItemAddComponents('I02U:0', "I05Z I05Z I056")
    ItemAddComponents('I064:0', "I05Z I05Z I056")
    ItemAddComponents('I02P:0', "I05Z I05Z I056")

    -- dragon weapons
    SetItemPrice('I033:0', 10000)
    SetItemPrice('I0BZ:0', 10000)
    SetItemPrice('I02S:0', 10000)
    SetItemPrice('I032:0', 10000)
    SetItemPrice('I065:0', 10000)
    ShopAddItem(reclusive_smith, 'I033:0', sword)
    ShopAddItem(reclusive_smith, 'I0BZ:0', heavy)
    ShopAddItem(reclusive_smith, 'I02S:0', dagger)
    ShopAddItem(reclusive_smith, 'I032:0', bow)
    ShopAddItem(reclusive_smith, 'I065:0', staff)

    ItemAddComponents('I033:0', "I04X I04X I056")
    ItemAddComponents('I0BZ:0', "I04X I04X I056")
    ItemAddComponents('I02S:0', "I04X I04X I056")
    ItemAddComponents('I032:0', "I04X I04X I056")
    ItemAddComponents('I065:0', "I04X I04X I056")

    -- bloody armor
    SetItemPrice('I0N4:0', {crystal = 1})
    SetItemPrice('I00X:0', {crystal = 1})
    SetItemPrice('I0N5:0', {crystal = 1})
    SetItemPrice('I0N6:0', {crystal = 1})
    ShopAddItem(reclusive_smith, 'I0N4:0', plate)
    ShopAddItem(reclusive_smith, 'I00X:0', fullplate)
    ShopAddItem(reclusive_smith, 'I0N5:0', leather)
    ShopAddItem(reclusive_smith, 'I0N6:0', cloth)

    ItemAddComponents('I0N4:0', "I04Q")
    ItemAddComponents('I00X:0', "I04Q")
    ItemAddComponents('I0N5:0', "I04Q")
    ItemAddComponents('I0N6:0', "I04Q")

    -- bloody weapons
    SetItemPrice('I03F:0', {crystal = 1})
    SetItemPrice('I04S:0', {crystal = 1})
    SetItemPrice('I020:0', {crystal = 1})
    SetItemPrice('I016:0', {crystal = 1})
    SetItemPrice('I0AK:0', {crystal = 1})
    ShopAddItem(reclusive_smith, 'I03F:0', sword)
    ShopAddItem(reclusive_smith, 'I04S:0', heavy)
    ShopAddItem(reclusive_smith, 'I020:0', dagger)
    ShopAddItem(reclusive_smith, 'I016:0', bow)
    ShopAddItem(reclusive_smith, 'I0AK:0', staff)

    ItemAddComponents('I03F:0', "I04Q")
    ItemAddComponents('I04S:0', "I04Q")
    ItemAddComponents('I020:0', "I04Q")
    ItemAddComponents('I016:0', "I04Q")
    ItemAddComponents('I0AK:0', "I04Q")

    -- chaotic necklace
    add_recipe(reclusive_smith, {item = 'I050:0', price = {platinum = 10, crystal = 10}, categories = misc,
        components = "I04Z I04Z I04Z I04Z I04Z I04Z"})

    -- drum of war
    add_recipe(reclusive_smith, {item = 'I0NJ:0', price = 100000, categories = sets + misc,
        components = "I04J I00H"})

    -- demon golem fist
    add_recipe(reclusive_smith, {item = 'I0OF:0', price = 100000, categories = misc,
        components = "I046 I04Q"})

    -- chaos shield
    add_recipe(reclusive_smith, {item = 'I01J:0', price = 1000000, categories = misc,
        components = "I0BY I09Y I0BX:5 I0AI I0AH I08N"})

    -- absolute items
    add_recipe(reclusive_smith, {item = 'I0NA:0', price = 50000, categories = fullplate,
        components = "I02U I0N9 I0N9"})

    add_recipe(reclusive_smith, {item = 'I0NB:0', price = 50000, categories = heavy,
        components = "I033 I0N8 I0N8"})

    add_recipe(reclusive_smith, {item = 'I0NC:0', price = 50000, categories = bow,
        components = "I032 I0N7 I0N7"})

    add_recipe(reclusive_smith, {item = 'I0ND:0', price = 50000, categories = dagger,
        components = "I02S I0N7 I0N7"})

    add_recipe(reclusive_smith, {item = 'I0NE:0', price = 50000, categories = staff,
        components = "I065 I0N7 I0N8"})

    add_recipe(reclusive_smith, {item = 'I0NF:0', price = 50000, categories = sword,
        components = "I0BZ I0N8 I0N8"})

    add_recipe(reclusive_smith, {item = 'I0NI:0', price = 50000, categories = cloth,
        components = "I02P I0N9 I0N9"})

    add_recipe(reclusive_smith, {item = 'I0NG:0', price = 50000, categories = plate,
        components = "I048 I0N9 I0N9"})

    add_recipe(reclusive_smith, {item = 'I0NH:0', price = 50000, categories = leather,
        components = "I064 I0N9 I0N9"})

    -- Forgotten sockets use logical component identities. The native handle
    -- behind a runtime item must never decide which material a recipe sees.
    add_recipe(reclusive_smith, {item = 'I0O1:0', price = {platinum = 75, crystal = 30}, categories = misc,
        components = "@mineral_ironstone @mineral_ironstone @mineral_ironstone @mineral_prismatic_ore @mineral_prismatic_ore @mineral_forgotten_crystal @heart_of_the_forgotten:8"})

    add_recipe(reclusive_smith, {item = 'I0OB:0', price = {platinum = 75, crystal = 30}, categories = misc,
        components = "@mineral_ironstone @mineral_prismatic_ore @mineral_prismatic_ore @mineral_prismatic_ore @mineral_forgotten_crystal @mineral_forgotten_crystal @heart_of_the_forgotten:8"})

    add_recipe(reclusive_smith, {item = 'I0CH:0', price = {platinum = 75, crystal = 30}, categories = misc,
        components = "@mineral_ironstone @mineral_ironstone @mineral_prismatic_ore @mineral_prismatic_ore @mineral_forgotten_crystal @mineral_forgotten_crystal @heart_of_the_forgotten:8"})
end, Debug and Debug.getLine())
