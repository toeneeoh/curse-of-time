'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { objects, encodeObjects, int, hash } = require('./overworld_native');

const legacyStock = {
    n02Q: 'I00L',
    n02S: 'I08L I09H I0OV',
    h059: 'I0ER I0EW',
    h036: 'I07D I058 I05F I04U I04V I05B I05L I05E I0GD I05K I05M',
    h03A: 'I04M I092 I049 I03G I05N I022',
    h009: 'I03H I09J I03C I02A I03I I0GE I03J I02G I039 I0Q1 I1EQ',
    n0A1: 'I00Y',
    n01O: 'I0JO I0NO',
    n00B: 'I05V I05W I1IM',
    n006: 'I100',
};
const selectorAbilities = new Set(['Aneu', 'Anei', 'Asid', 'Asud']);
const unitFiles = ['war3map.w3u', 'war3mapSkin.w3u'];
const itemFiles = ['war3map.w3t', 'war3mapSkin.w3t'];

function stringField(field, value) {
    return Buffer.concat([
        field.bytes.subarray(0, 8), Buffer.from(value + '\0'), field.bytes.subarray(-4),
    ]);
}

function cleanStock(data) {
    for (const row of data.tables.flat()) {
        if (!Object.hasOwn(legacyStock, row.id)) continue;
        const removed = new Set(legacyStock[row.id].split(' '));
        const stock = row.fields.find(field => field.field === 'usei' && field.type === 3);
        const updatedStock = stock?.value.split(',').filter(id => id && !removed.has(id)).join(',');
        const fields = row.fields.map(field => {
            if (field === stock) return stringField(field, updatedStock);
            // For hybrid NPCs, retain any remaining native stock and its controls.
            if (field.field === 'uabi' && field.type === 3 && updatedStock === '') {
                const abilities = field.value.split(',').filter(id => id && !selectorAbilities.has(id));
                return stringField(field, abilities.join(','));
            }
            return field.bytes;
        });
        row.bytes = Buffer.concat([row.header, int(fields.length), ...fields]);
    }
    return encodeObjects(data);
}

function readLua(directory) {
    return fs.readdirSync(directory, { withFileTypes: true }).flatMap(entry => {
        const name = path.join(directory, entry.name);
        if (entry.isDirectory()) return readLua(name);
        return entry.isFile() && entry.name.endsWith('.lua') ? [fs.readFileSync(name)] : [];
    });
}

function prepareCleanup(mapDir, sourceDir = path.resolve(__dirname, '../src')) {
    const changes = new Map([...unitFiles, ...itemFiles].map(name => {
        const file = path.join(mapDir, name);
        return [name, { name, file, input: fs.readFileSync(file) }];
    }));
    for (const name of unitFiles) {
        const change = changes.get(name);
        change.output = cleanStock(objects(change.input));
    }

    const references = [
        ...readLua(sourceDir),
        ...unitFiles.map(name => changes.get(name).output),
        ...fs.readdirSync(mapDir, { withFileTypes: true })
            .filter(e => e.isFile() && !changes.has(e.name)
                && /(?:\.w3[a-z]|\.doo|\.lua|\.j|\.wct|\.wtg|\.slk|\.txt)$/i.test(e.name))
            .map(e => fs.readFileSync(path.join(mapDir, e.name))),
    ];
    const itemData = itemFiles.map(name => objects(changes.get(name).input));
    const itemRows = itemData.flatMap(data => data.tables.flat());
    const removedItems = [];
    for (const id of Object.values(legacyStock).flatMap(stock => stock.split(' '))) {
        const expectedBase = id === 'I100' ? 'rde4' : 'rspd';
        const rows = itemRows.filter(row => row.id === id);
        if (rows.length === 0 || rows.some(row => row.base !== expectedBase)) continue;
        if (references.some(buffer => buffer.includes(id))) continue;
        if (itemRows.some(row => row.id !== id && (row.base === id || row.fields.some(
            field => typeof field.value === 'string' && field.value.includes(id))))) continue;
        removedItems.push(id);
    }
    const obsolete = new Set(removedItems);
    for (let i = 0; i < itemFiles.length; i++) {
        const data = itemData[i];
        data.tables[1] = data.tables[1].filter(row => !obsolete.has(row.id));
        changes.get(itemFiles[i]).output = encodeObjects(data);
    }
    return { changes: [...changes.values()], removedItems };
}

function applyCleanup(result) {
    const backupDir = path.resolve(__dirname, '../../output/service-shop-object-backup');
    const changes = result.changes.filter(change => !change.input.equals(change.output));
    for (const change of changes) {
        assert(fs.readFileSync(change.file).equals(change.input), 'Map changed: ' + change.file);
    }
    fs.mkdirSync(backupDir, { recursive: true });
    for (const change of changes) {
        const backup = path.join(backupDir, change.name + '.' + hash(change.input) + '.bak');
        if (!fs.existsSync(backup)) fs.writeFileSync(backup, change.input, { flag: 'wx' });
        assert(fs.readFileSync(backup).equals(change.input), 'Backup mismatch: ' + backup);
    }
    const written = [];
    try {
        for (const change of changes) {
            assert(fs.readFileSync(change.file).equals(change.input), 'Map changed: ' + change.file);
            written.push(change);
            fs.writeFileSync(change.file, change.output);
            assert(fs.readFileSync(change.file).equals(change.output), 'Write mismatch: ' + change.file);
        }
    } catch (error) {
        for (const change of written.reverse()) fs.writeFileSync(change.file, change.input);
        throw error;
    }
}

if (require.main === module) {
    const [mapDir, apply] = process.argv.slice(2);
    assert(mapDir && (!apply || apply === '--apply') && process.argv.length <= 4,
        'Usage: node clean_legacy_shop_objects.js <editable-map-directory> [--apply]');
    const result = prepareCleanup(mapDir);
    if (apply) applyCleanup(result);
    for (const { name, input, output } of result.changes) {
        console.log(name + (input.equals(output) ? ' is current' : apply ? ' updated' : ' would change'));
    }
    console.log('Retired service item records: ' + (result.removedItems.join(', ') || 'none'));
}

module.exports = { prepareCleanup };
