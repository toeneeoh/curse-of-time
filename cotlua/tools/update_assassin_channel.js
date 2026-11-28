// Author Channel settings in object data. Warcraft can crash when Ncl5 is
// written through BlzSetAbilityBooleanLevelField while learning a hero skill.
// node cotlua/tools/update_assassin_channel.js <editable-map-directory> [--apply]
'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { objects, encodeObjects, int, hash } = require('./overworld_native');

const targets = new Set(['A0BG', 'A00T']); // Shadow Shuriken, Blink Strike
const settings = { Ncl1: [2, 1], Ncl5: [0, 5] };

function updateChannel(input) {
    const data = objects(input, true);
    const found = new Set();
    for (const record of data.tables.flat()) {
        if (!targets.has(record.id)) continue;
        assert(record.base === 'ANcl' && !found.has(record.id), 'Unexpected Channel object ' + record.id);
        found.add(record.id);
        const ranks = record.fields.find(field => field.field === 'alev')?.value;
        assert(Number.isInteger(ranks) && ranks > 0, 'Missing rank count for ' + record.id);

        const fields = record.fields.map(field => field.bytes);
        for (const [name, [type, column]] of Object.entries(settings)) {
            const existing = new Map();
            for (const [index, field] of record.fields.entries()) {
                if (field.field !== name) continue;
                assert(field.type === type && field.column === column && field.level >= 1
                    && field.level <= ranks && !existing.has(field.level), 'Unexpected field ' + record.id + '.' + name);
                existing.set(field.level, index);
                if (field.value !== 0) {
                    const entry = Buffer.from(field.bytes);
                    entry.writeInt32LE(0, 16);
                    fields[index] = entry;
                }
            }
            for (let rank = 1; rank <= ranks; rank++) {
                if (existing.has(rank)) continue;
                fields.push(Buffer.concat([Buffer.from(name), int(type), int(rank), int(column),
                    int(0), Buffer.from(record.id)]));
            }
        }
        record.bytes = Buffer.concat([record.header, int(fields.length), ...fields]);
    }
    assert(found.size === targets.size, 'Missing Assassin Channel objects');
    return encodeObjects(data);
}

if (require.main === module) {
    const [directory, option] = process.argv.slice(2);
    assert(directory && (!option || option === '--apply'), 'Expected an editable map directory and optional --apply');
    const file = path.join(directory, 'war3map.w3a');
    const input = fs.readFileSync(file);
    const updated = updateChannel(input);
    const skin = objects(fs.readFileSync(path.join(directory, 'war3mapSkin.w3a')), true);
    for (const record of skin.tables.flat()) {
        assert(!targets.has(record.id) || !record.fields.some(field => Object.hasOwn(settings, field.field)),
            'A skin override changes the Channel settings for ' + record.id);
    }
    if (input.equals(updated)) {
        console.log('Assassin Channel settings are current on every rank.');
    } else if (option === '--apply') {
        const backup = path.resolve(__dirname, '../../output/assassin-channel-backup', hash(input) + '.w3a');
        fs.mkdirSync(path.dirname(backup), { recursive: true });
        if (!fs.existsSync(backup)) fs.writeFileSync(backup, input, { flag: 'wx' });
        assert(fs.readFileSync(file).equals(input), 'Object data changed during preparation');
        const temporary = file + '.' + process.pid + '.tmp';
        fs.writeFileSync(temporary, updated, { flag: 'wx' });
        try {
            fs.renameSync(temporary, file);
        } finally {
            if (fs.existsSync(temporary)) fs.unlinkSync(temporary);
        }
        assert(fs.readFileSync(file).equals(updated), 'Object data write did not verify');
        console.log('Updated Channel settings on every rank of Shadow Shuriken and Blink Strike.');
    } else {
        console.log('Shadow Shuriken and Blink Strike need Channel settings updated. Use --apply to update the object data.');
    }
}

module.exports = { updateChannel };
