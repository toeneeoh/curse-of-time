# Overworld camps and Xallarath support

Updated October 24, 2026 after the owner's in-game review. The first terrain
pass was incorrect: it painted packed custom texture slots as ordinary tiles,
and converted/moved a bridge that should have stayed in place. The corrective
native patch has been applied to `B:/cothub/builder/CoTN-RPG-1.36.w3x`.

## Terrain constraints

This map overrides terrain textures with atlases that store different surfaces
in variation slots, bypassing the original tileset limit. A rawcode such as
`Adrd` does not identify one surface with interchangeable visual variations.
Replacing a tile index while retaining its old variation selects unrelated
surfaces or empty atlas cells. The previous colored diagnostic maps did not
render those atlases and failed to expose this problem.

The correction restores **every original texture/variation selector**, water
value, terrain flag and cliff byte throughout the map. Only the two ground
height bytes of 541 vertices change, in the quarry and Stormwatch enclosures.
Ashen Vanguard and Xallarath retain their original terrain records completely.
The height-writing API now rejects texture arguments. Future painting needs a
verified atlas/selector mapping and an actual texture-aware visual check.

## Faction courtyards

- Cave Voyagers: original ground textures, a substantial raised rock/earth
  perimeter, mine, lumber shed and supply crates. The perimeter target rises
  384 units above the 128-unit courtyard, retaining higher existing terrain.
- Stormwatch: original ground textures, a stone enclosure using the map's
  authored wall variants, observatory tower and tent. The earth boundary rises
  up to 256 units above the courtyard. The octagonal outline uses wall axes
  matching the authored 0/90/135/225-degree fixed rotations.
- Ashen Vanguard: original ground textures and heights, with a continuous
  timber fence rather than an artificial perimeter mound. Fence mesh height is
  approximately 320–372 units, with a small base overlap into the ground.
- Courtyards retain broad south entrances, clear waypoint/service positions
  and the existing faction leader/quartermaster arrangement.

The revised placements reuse **existing authored scenery IDs**, including
their model paths, colors, default scales and rotation policies. The nine new
scenery definitions from the failed pass are removed. There are 100 new camp
scenery placements and 134 ambient removals. No removed object is referenced
by the map script. Camp footprints avoid the authored creep/boss spawn regions
checked in the editable map's region definitions.

### Actual rendered size

For a doodad, multiply each instance's XYZ scale by its object-data **default
scale (`ddes`)**, then apply the placed rotation and translation to its posed
mesh. Destructibles do not use that doodad multiplier. The bridge's default
scale is **2.5**, and the reused quarry rock's default scale is **10**.

The earlier audit incorrectly relied on a viewer implementation that omitted
default scale. A separate implementation explicitly applies it:
[Warsmash's doodad creation](https://github.com/Retera/WarsmashModEngine/blob/main/core/src/com/etheller/warsmash/viewer5/handlers/w3x/War3MapViewer.java#L728).
Authored map settings are the source for the multipliers used here.

`MeasureOverworldModels.java` evaluates visible Stand-pose geometry and skeletal
transforms with Retera's Model Studio libraries. The timber fence's posed long
axis is diagonal relative to model X/Y; placements fit that long axis. Geometry
and raster clearances use the complete rendered scale, not editor instance
scale alone.

## Xallarath: protected visible placements

The original `D08J` bridge record is restored **byte-for-byte**: type, skin,
position, Z, rotation, XYZ scale, flags and instance data. Its original decorative
type and default 2.5x scale remain. The selectable `B0XB` conversion and its
definition are removed. Its forced fixed rotation was also wrong.

All other original visible scenery and every Xallarath terrain record remain
byte-exact. Only native pathing and invisible walking-height helpers are in scope.
The existing `B00O` arena support remains untouched. The audited original file
contains no small invisible platforms along this bridge route; 461 stock `OTis`
helpers now cover the bridge, arena transition, and two protruding side paths.

The helpers are the stock **non-selectable invisible platforms**, placed on a
64-unit grid. Their heights follow upward bridge/stair mesh faces, including
the bridge's default scale. The stock small platform's local floor offset
(approximately 1.9479) is subtracted from placement Z. No visible bridge or
platform is moved, rotated, resized or converted. Walkability follows the
existing deck and arena and excludes the decorative sides and unsupported edges.

The north and west branches use the existing `D0DH` column caps (default scale
7), `D08F` floors (default scale 2), and `D0DB` room mesh (default scale 0.2).
Only upward floor faces in the expected height band are used. Narrow floor
seams may be bridged where opposing surfaces agree in height. Gate, ambush,
and heavy-summon positions are generated in `src/config/xallarath_layout.lua`;
each has a path to the boss with clearance for a normal 32-radius unit.

The old remote barracks is replaced by two War Gates. Each starts with three
defenders and adds two every 25 seconds, capped at six living defenders per
gate. Destroying both gates removes Xallarath's invulnerability and unpauses
him. Waves stop while the lair is empty, with summoned armies removed after
30 seconds of abandonment. Gate progress lasts until the boss dies; a new
boss spawn starts a fresh siege. Ambushes cap at six and heavy summons at four.
`tools/test_xallarath_siege.lua` exercises the actual service and spell handlers
with mocked Warcraft APIs, including death/respawn and stale timer cleanup.

## Waypoints

Four Neutral Passive building waypoints connect town and the three
camps. Walking into a waypoint's editor rectangle opens travel and discovers
that waypoint for the character. Walking out closes travel. Town starts discovered.
Discovery resets on character cleanup/load and does not enter saves. Faction
membership remains separate from travel access.

All four use the owner's Crescent Moon circle model, with a looping Stand and
three custom textures installed at their authored paths. Empty sequence bounds
are repaired from the model extent to prevent culling. See `assets/waypoint/README.md`.

The Region Palette contains **Waypoint Town**, **Waypoint Cave Voyagers**,
**Waypoint Stormwatch**, and **Waypoint Ashen Vanguard**. Their initial bounds
are 256 by 256. Move them in the editor to move the model and its arrival point;
resize them to adjust the walk-in/out area. Retain the names so the generated
`gg_rct_Waypoint_*` globals remain stable. Faction leaders and other scenery do
not move with these rectangles.

`config/overworld_sites.lua` reads each rectangle's center after native
`CreateRegions` has run. Travel lands exactly at that center; a blocked center
cancels travel instead of using an off-center fallback. The arrival menu stays
closed until the hero physically leaves that region and reenters. Temporary
busy, paused or hidden states do not release this suppression. Closing manually
also lasts until reentry. Departure and arrival use the backpack Teleport's
classic Mass Teleport caster/target effects.

`tools/update_waypoint_regions.js <map-directory> [--check]` adds missing native
version-7 regions and updates their rect declarations in editable `war3map.lua`.
Existing positions and sizes are retained on repeat runs, and unrelated region
records/script remain byte-exact. Saving the map in the editor regenerates these
declarations normally. The utility is separate from terrain patch application.
`assets/overworld/sites.json` seeds missing regions only; it does not override
the editor's runtime placement. Source metadata can be regenerated independently
with `node -e "require('./cotlua/tools/build_overworld_layout').writeSites()"`.

Travel validates hero identity, character generation, request serial, origin
proximity, discovery, life and control state in synchronized gameplay. Arrival
checks use the existing pathing probe at the exact waypoint center. Hero, backpack
and permanent summons travel together; presentation and camera are local.

## Sources and checks

- `assets/overworld/layout.json`: site coordinates, placed geometry, ambient
  removals, invisible supports and Xallarath measurements.
- `assets/overworld/model_footprints.json`: posed local hulls/bounds and model
  hashes. Actual placements also record the object default-scale multiplier.
- `assets/overworld/native_patch.json`: compressed native outputs and exact
  original/current/known-previous hashes. Application refuses unrecognized edits.
  It also includes the five boss icons and foot movement for the two ambusher
  unit types in native unit/skin Object Editor data, so a later application
  cannot restore their old presentation or flying heights.
- `src/config/overworld_sites.lua`: coordinates shared with factions/waypoints.
- `tools/build_overworld_layout.js`: stages from the original audit. When the
  input is a recognized previous output, it recovers original bytes from
  `output/overworld-backup/` before regenerating. It does not accumulate edits.
- `tools/apply_overworld_layout.js <map-directory> [--check]`: validates all
  inputs, backs up changed files, writes prepared outputs, then verifies hashes.
- `tools/test_overworld_layout.js <map-directory>`: packed texture/variation
  preservation, water/cliff metadata, untouched Xallarath terrain/scenery,
  authored default scales, original bridge identity, invisible-only height
  helpers, fence/earth heights, unit-clearance connectivity and guarded writes.
- `tools/test_waypoints.lua`: actual service/UI modules in two isolated client
  environments, covering walk-in/out, manual close/reentry, editor relocation
  and resizing, discovery isolation, local presentation, deferred sync,
  duplicate/stale visits, death/control/area gates, blocked arrivals,
  companions and character cleanup. Warcraft APIs are mocked.
- `tools/test_waypoint_regions.js <map-directory>`: native region round trip,
  stable IDs, preserved unrelated records, owner-edited positions/sizes,
  generated-script isolation, and idempotent installation.
- `tools/preview_overworld_layout.js`: **height/pathing diagrams only** under
  `output/overworld/`. These deliberately do not imitate the custom ground
  textures. They cannot validate appearance in Warcraft.

Native data checks pass. Warcraft visual and movement testing is still needed
for scenery appearance, platform-height precedence, bridge seams, pursuit and
multiplayer interaction. Offline raster connectivity is not an engine test.
