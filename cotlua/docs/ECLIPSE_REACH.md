# Eclipse Reach

Eclipse Ravagers are level-400 Chaos enemies, following level-360 Dimensionals.
Forty spawn in the movable **Eclipse Reach** editor region. The initial region
occupies the western Ursa/Abyssal territory. Only Chaos Abyssals lose those
western spawn rectangles; prechaos Ursa placement stays unchanged.

Initial solo values are 1.4 million health, 420 armor, 90,000 base damage and a
0.45-second attack interval. Normal overworld party scaling, rare promotion,
respawns, reward formulas, ground loot and faction kill credit apply.

The nine drops cover five weapons and four armor types, require level 400 and
start with 35% more primary equipment stats than their Dimensional equivalents.
Five level-410 set recipes use seven Eclipse components and cost 225 Platinum /
90 Crystals. Crit, Spell Power and movement penalties retain the previous set's
values. Eclipse sets share their own one-set equipment limit. The Chaos
Huntsman offers a repeatable quest from level 390.

All fourteen native equipment IDs fit the current 13-bit save offset. Character
and stash codec regressions cover identity, upgrade level and quality. Initial,
respawned and quest-added regular creeps share the same reward, party-scaling
and safe-zone registration. Blocked spawn regions use bounded attempts.

`assets/overworld/eclipse.json` owns the native templates and initial region.
Install additions into the editable map with:

```powershell
node cotlua/tools/update_release_content.js B:/cothub/builder/CoTN-RPG-1.36.w3x
node cotlua/tools/test_release_content.js B:/cothub/builder/CoTN-RPG-1.36.w3x
```

The installer preserves existing terrain, pathing, doodad placements and editor
region moves. It backs up changed source files under ignored `output/`.
Source and native-data tests do not establish live balance: compare farming
speed against Dimensionals and check the western area's accessibility in game.
