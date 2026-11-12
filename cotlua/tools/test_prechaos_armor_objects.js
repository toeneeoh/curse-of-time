'use strict';
const assert = require('node:assert/strict');
const N = require('./overworld_native');
const {transform, manifest} = require('./update_prechaos_armor');
function field(name, value, end = 'END!') {
    return Buffer.concat([Buffer.from(name), N.int(0), N.int(value), Buffer.from(end)]);
}
function fixture(version) {
    const records = manifest.units.map(unit => Buffer.concat([
        Buffer.from('Hpal' + unit.id), ...(version === 3 ? [N.int(2), N.int(7), N.int(9)] : []),
        N.int(2), field('udef', unit.original_base), field('uhpm', 12345),
    ]));
    records.push(Buffer.concat([Buffer.from('HpalH04R'), ...(version === 3 ? [N.int(0)] : []), N.int(1), field('udef', 9999)]));
    return Buffer.concat([N.int(version), N.int(0), N.int(records.length), ...records]);
}
for (const version of [1, 2, 3]) {
    const original = fixture(version), updated = transform(original);
    const before = N.objects(original).tables.flat(), after = N.objects(updated).tables.flat();
    assert.equal(before.length, after.length);
    for (let index = 0; index < before.length; index++) {
        const a = before[index], b = after[index], unit = manifest.units.find(unit => unit.id === a.id);
        if (!unit) {assert.deepEqual(b.bytes, a.bytes); continue;}
        assert.deepEqual(b.header, a.header);
        assert.deepEqual(b.fields.filter(field => field.field !== 'udef').map(field => field.bytes),
            a.fields.filter(field => field.field !== 'udef').map(field => field.bytes));
        assert.equal(b.fields.find(field => field.field === 'udef').value, unit.base);
        assert.deepEqual(b.fields[0].bytes.subarray(-4), a.fields[0].bytes.subarray(-4));
        const agilityArmor = unit.agility * manifest.armor_per_agility;
        const previous = unit.original_base + agilityArmor;
        assert(previous > 300);
        const desired = Math.min(previous * .5, 350);
        assert(Math.abs(unit.base + agilityArmor - desired) <= manifest.rounding_tolerance,
            unit.id + ' changed effective spawn armor beyond integer OE rounding');
    }
    assert.deepEqual(transform(updated), updated);
    const altered = Buffer.from(original), offset = altered.indexOf(Buffer.from('udef')) + 8;
    altered.writeInt32LE(123456, offset);
    assert.throws(() => transform(altered), /Owner armor changed/);
}
assert.throws(() => transform(Buffer.concat([N.int(3), N.int(0), N.int(0)])), /Missing armor target/);
console.log('PASS: v1/v2/v3 authored prechaos armor, exact unrelated-byte/Chaos preservation, Agility-adjusted spawn targets, idempotence and stale-owner-data rejection.');
