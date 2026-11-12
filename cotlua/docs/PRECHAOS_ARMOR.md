# Authored prechaos armor — November 12, 2026

The eleven outlier reductions now live in the editable map's `war3map.w3u`
base-armor (`udef`) fields. `Boss` no longer applies an `armor_percent` penalty
on creation or respawn. The independent derived-health increases and absolute
combat regeneration remain intact.

The values preserve the previous spawn-armor targets to within 0.5 armor, the
rounding limit of the object editor's integer base-armor field. Calculation
includes the boss's Agility at its existing spawn level and the map's 0.03
armor per Agility; taking half the raw base alone would change the balance.

| Boss | Original base | Authored base | Expected normal spawn armor |
| --- | ---: | ---: | ---: |
| Minotaur | 360 | 172 | 188.05 |
| Forgotten Mystic | 300 | 133 | 166.21 |
| Hellfire Magi | 340 | 150 | 189.66 |
| Last Dwarf | 450 | 201 | 249.00 |
| Vengeful Test Paladin | 1020 | 303 | 349.53 |
| Dragoon | 285 | 78 | 207.48 |
| Death Knight | 224 | -27 | 251.79 |
| The Goddesses | 650 | -142 | 350.30 |
| Hate | 650 | 285 | 350.19 |
| Love | 220 | 31 | 188.17 |
| Arkaden | 997 | 347 | 350.00 |

Death Knight and The Goddesses already get more than their target armor from
Agility alone. Their negative integer base offsets that native contribution at
the authored spawn level; the resulting armor remains positive and has no
scripted red bonus/debuff. Revisit these offsets if their level, Agility or the
map's Agility-to-armor constant changes. The original lower-armor bosses and
all Chaos definitions retain their original object fields.

The reviewed inputs are in `assets/balance/prechaos_armor.json`.
`node cotlua/tools/update_prechaos_armor.js <editable-map-directory>` previews or
verifies the asset; add `--apply` to author it. The updater checks known original
or current values, rejects skin overrides and unexpected Agility armor settings,
backs up the exact input under ignored `output/prechaos-armor-backup/`, and
preserves every other record/field byte. Repeated application is idempotent.

`test_prechaos_armor_objects.js` verifies v1/v2/v3 object formats, byte
preservation, expected effective armor, stale owner edits and idempotence.
`test_prechaos_balance.lua` verifies health, regen and spawn/respawn behavior
without a runtime armor multiplier. The actual edited-map comparison found
exactly eleven `udef` changes and no other field/record changes.

Native acceptance: inspect initial and respawned bosses, confirm normal armor
has no unexplained red penalty, and compare Normal/Hard/Impossible behavior and
legitimate combat debuffs. These are source/asset checks, not a native screenshot.
