// Bake the reviewed armor reductions into OE base armor, preserving other bytes.
// node cotlua/tools/update_prechaos_armor.js <editable-map-directory> [--apply]
'use strict';
const fs = require('node:fs'), path = require('node:path'), assert = require('node:assert/strict');
const N = require('./overworld_native');
const manifest = require('../assets/balance/prechaos_armor.json');
const targets = new Map(manifest.units.map(unit => [unit.id, unit]));
function transform(input) {
    const data = N.objects(input), found = new Set();
    for (const record of data.tables.flat()) {
        const unit = targets.get(record.id);
        if (!unit) continue;
        assert(!found.has(record.id), 'Duplicate armor target ' + record.id);
        found.add(record.id);
        const fields = record.fields.filter(field => field.field === 'udef');
        assert(fields.length === 1 && fields[0].type === 0, 'Expected one integer base armor: ' + record.id);
        const armor = fields[0];
        assert([unit.original_base, unit.base].includes(armor.value), 'Owner armor changed; review before replacing ' + record.id);
        if (armor.value === unit.base) continue;
        const replacement = Buffer.concat([Buffer.from('udef'), N.int(0), N.int(unit.base), armor.bytes.subarray(-4)]);
        record.bytes = Buffer.concat([record.header, N.int(record.fields.length),
            ...record.fields.map(field => field === armor ? replacement : field.bytes)]);
    }
    for (const id of targets.keys()) assert(found.has(id), 'Missing armor target ' + id);
    return N.encodeObjects(data);
}
function prepare(directory) {
    const file = path.join(directory, 'war3map.w3u');
    const input = fs.readFileSync(file), output = transform(input);
    const skinFile = path.join(directory, 'war3mapSkin.w3u'), skin = fs.readFileSync(skinFile);
    for (const record of N.objects(skin).tables.flat()) {
        assert(!targets.has(record.id) || !record.fields.some(field => field.field === 'udef'),
            'Skin overrides base armor for ' + record.id);
    }
    const misc = fs.readFileSync(path.join(directory, 'war3mapMisc.txt'), 'utf8');
    assert(Number(misc.match(/^AgiDefenseBonus=(.+)$/m)?.[1]) === manifest.armor_per_agility,
        'Agility armor constant changed; review the authored bases');
    assert(transform(output).equals(output), 'Armor patch is not idempotent');
    return {file, input, output, skinFile, skin};
}
if (require.main === module) {
    assert(process.argv[2], 'Editable map directory required');
    const update = prepare(process.argv[2]);
    const changed = !update.input.equals(update.output);
    if (process.argv.includes('--apply') && changed) {
        const backup = path.resolve(__dirname, '../../output/prechaos-armor-backup');
        fs.mkdirSync(backup, {recursive: true});
        const snapshot = path.join(backup, N.hash(update.input) + '.w3u');
        if (!fs.existsSync(snapshot)) fs.writeFileSync(snapshot, update.input);
        assert(fs.readFileSync(update.file).equals(update.input) && fs.readFileSync(update.skinFile).equals(update.skin),
            'Object data changed during preparation');
        fs.writeFileSync(update.file, update.output);
        assert(prepare(process.argv[2]).input.equals(update.output), 'Authored armor verification failed');
    }
    console.log(`${process.argv.includes('--apply') ? 'Verified' : 'Preview'}: ${changed ? '11 reviewed base-armor edits' : 'object armor current'}`);
    for (const unit of manifest.units) {
        const agilityArmor = unit.agility * manifest.armor_per_agility;
        console.log(`${unit.id} ${unit.name}: base ${unit.original_base} -> ${unit.base}; spawn armor ${(unit.base + agilityArmor).toFixed(2)}`);
    }
}
module.exports = {transform, prepare, manifest};
