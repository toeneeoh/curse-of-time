# Overworld encampments, waypoints and Xallarath terrain

Initial investigation and first implementation: October 24, 2026.
The first terrain/scenery pass has been applied to the editable map. The design
notes below explain the audit and choices; implementation details follow.

## Implemented first pass

- Cave Voyagers: recessed quarry courtyard, rock perimeter, mine, lumber shed
  and supplies. Stormwatch: stone-walled observatory courtyard with a central
  tower. Ashen Vanguard: timber enclosure, lodge/supply buildings and grass
  around the dirt paths. Each has a broad south entrance and a distinct outline.
- 97 new scenery instances; 134 replaceable ambient trees, rubble and blockers
  cleared from courtyards/entrances. 1,015 terrain vertices and 5,214 native
  pathing cells changed. Other pathing flags and unrelated placements are
  preserved, including original instance overrides and terrain-doodad records.
- Leaders and quartermasters moved into their courtyards. The camp footprints
  do not intersect the authored overworld creep/boss spawn rectangles checked
  in the editable map's region definitions.
- Four selectable, Neutral Passive building waypoints: town plus the camps.
  Town starts discovered; faction pads unlock personally within 450 units.
  Discovery resets on character cleanup/load and does not enter save data.
  Faction membership remains separate from waypoint discovery.
- Travel validates hero identity, character generation, request serial, origin
  proximity, discovery, life and control state in synchronized gameplay. Arrival
  checks use the existing pathing probe, with nearby courtyard fallbacks. The
  hero, backpack and permanent summons travel together; UI/camera are local.
- Xallarath's original decorative bridge became a walkable destructible. Its
  center moved 75 units on both axes, Z changed from -85.4 to 245, and its
  placed scale changed from (1,1,1) to (2.9,1.8,1). This spans the gap from the
  northern approach to the existing 3x platform. Underlying terrain and the
  landfall are graded below the model deck; walkability follows the measured
  deck/arena and excludes rails, unsupported edges and the overworld boundary.

All new asset footprints use evaluated Stand-pose bones, then the instance's
per-axis scale, rotation and translation. In particular, the timber fence's
Stand pose rotates its long axis relative to the model axes; the perimeter
fits that posed long axis rather than the raw model extent. Existing ambient
clearance also includes the instance's placed scale.

### Source, application and verification

- `cotlua/assets/overworld/layout.json`: sites, scenery transforms/footprints,
  removals and Xallarath route measurements.
- `cotlua/assets/overworld/model_footprints.json`: evaluated local footprints,
  bounds and source-model hashes.
- `cotlua/assets/overworld/native_patch.json`: compressed native outputs with
  exact before/after hashes for all six edited files. This deliberately refuses
  to overwrite a map with later, unrelated native edits.
- `cotlua/src/config/overworld_sites.lua`: generated coordinates shared by
  factions and waypoint gameplay/UI.
- `MeasureOverworldModels.java`: evaluate model Stand poses with Retera's Model
  Studio libraries. Its output feeds `build_overworld_layout.js`, which stages
  changes without writing the input map. Regeneration requires the original
  audited native files, retained in `output/overworld-backup/` after application.
- `apply_overworld_layout.js <map-directory> [--check]`: validate every input,
  keep original backups, apply prepared native data, then verify hashes. A
  second application is a no-op. This has already been applied to the active
  editable map.
- `preview_overworld_layout.js [native-directory]`: produce diagnostic maps
  under `output/overworld/`: `quarry.png`, `observatory.png`, `lodge.png`, and
  `xallarath.png`. These show terrain, walkability and scaled footprints.
- `test_overworld_layout.js <map-directory>`: native format round trips,
  unrelated-data preservation, pathing-flag preservation, new placement IDs,
  normal-unit clearance from each entrance to its services, Xallarath approach
  to boss connectivity, patch idempotence and unexpected-input rejection.
- `test_waypoints.lua`: actual gameplay/UI modules in two isolated client
  environments; discovery isolation, local-only presentation, deferred sync,
  duplicate/stale requests, death/control/range checks, blocked landfalls,
  backpack/summon recall and character cleanup. Native APIs are mocked.

Offline route checks include a one-cell clearance margin around the moving
unit. They do not simulate Warcraft's runtime destructible walk surfaces,
projectiles or camera. In-game verification is still needed for bridge seams,
walkable-model height selection, scenery appearance, summon/boss pursuit and
multiplayer interaction. The diagrams are diagnostic previews, not game renders.

## Editable data and current layout

The active editable map is `B:/cothub/builder/CoTN-RPG-1.36.w3x`.
Its native files are accessible:

- `war3map.w3e`: version 12, 481 x 481 terrain vertices, 128-unit spacing.
  Ground heights, cliff layers, ground textures and water are editable together.
- `war3map.wpm`: 1920 x 1920 native pathing cells, 32-unit spacing.
- `war3map.doo`: version 13, 10,878 placed doodads/destructibles plus 687
  special terrain doodads. The diagnostic reader consumed the entire file,
  including its instance override payloads and terrain-doodad tail.
- `war3map.w3d`/`war3mapSkin.w3d` and `war3map.w3b`/`war3mapSkin.w3b`:
  authored model, pathing-texture and walkable-destructible settings.

These are distinct layers. A decorative wall does not necessarily block movement;
a pathing blocker does not supply a raised walking surface. Placed objects can
also contribute pathing independently of the native pathing grid.

### Placed asset size

Use each instance's actual X/Y/Z scale, then its rotation and world position
when measuring model geometry. Vertical scaling applies to local floor heights
as well as horizontal footprint size. The platform/bridge surface measurements
below already include these transforms: the platform is placed at 3x scale,
and the bridge at 1x, each with its own rotation.

Terrain boundaries, camp clearances and bridge approaches must follow the
transformed geometry. Include an asset when its scaled footprint overlaps the
work area even if its origin lies outside it. Check native pathing footprints
separately against the visible geometry. For animated or internally transformed
models, resolve those model transforms before deriving a final floor surface.

The overworld region is approximately (-16,384, -16,416) to (16,352, 16,384).
The rest of the terrain file also contains the separate dungeon/minigame areas.
Changes should be bounded to the intended overworld areas.

Current faction leader locations come from the faction definition modules:

| Faction | Leader location | Proposed encampment character |
| --- | --- | --- |
| Cave Voyagers | (15,000, 10,500) | Quarry/foothill camp recessed into rock, mine entrance, timber supports and a sheltered supply yard. |
| Stormwatch | (0, 15,400) | Walled hilltop observatory with a clear approach, weather instruments and a compact courtyard. |
| Ashen Vanguard | (-8,800, -13,124) | Fortified hunting lodge with palisades, rocky boundaries, trophies and an expedition staging area. |

Each current quartermaster is 500 units east of its leader. These locations are
starting anchors, not finalized camp footprints. In particular, the northern
and northeastern hubs have little room toward the overworld edge; their
courtyards may need to shift inward. Stormwatch is also near Thanatos's region.

## Encampment proposal

Use the Rogue Encampment reference as spatial guidance: compact, identifiable
interiors enclosed by believable scenery, with one obvious main entrance.
Give each faction its own silhouette and ground palette rather than three
copies of the town. A secondary narrow entrance can be added where it improves
existing travel routes.

Arrange leader, quartermaster and waypoint around a readable courtyard. Reuse
the current faction regions where practical, placing the enclosure into the
landscape rather than drawing a circular wall around the current NPCs.
Check nearby creep/boss spawn regions and travel corridors before fixing the
entrance and perimeter. The three camps should punctuate the overworld; other
cleared space can become approaches, trails and terrain transitions.

Produce a terrain/placement draft for all three footprints before detailing
them, so their size and entrances can be compared on one map.

## Waypoint proposal

Recommended initial behavior, pending the owner's choice:

- Four travel nodes: town and one in each faction courtyard.
- Town starts unlocked. A hero discovers faction pads by visiting them.
- Discovery lasts for the current game and is not added to character saves.
- Interacting with a nearby pad opens the destination list. Unvisited
  destinations remain visible but disabled with a discovery explanation.
- Travel connects unlocked pads, including faction-to-faction travel.
- Faction membership continues to govern faction services; discovery governs
  waypoint travel.

This gives established games a travel advantage while avoiding permanent
waypoint progression for the first version. Persistence can be added later if
rediscovery proves repetitive. Per-character versus party-shared discovery is
still a design choice; personal discovery is the simpler initial rule.

Implementation should use synchronized destination validation/movement with
local UI and camera updates, following the existing interface architecture.
Validate that the hero is alive and still at the origin pad when travel is
committed. Reserve clear arrival positions in the camp layouts.

## Xallarath findings and repair approach

The boss spawn rectangle centers on (16,080, -16,048).
The area contains the Firelands platform/bridge, lava planes, cave pieces,
walls and columns. The relevant original support assets are:

- `B00O` / XallPlatform: `Firelands_Raid_Ragnaros_Platform_Phase0.mdx`.
  It is already authored as a walkable destructible, with an empty pathing
  texture. Its placed transform is approximately (15,876, -15,755, 81), scale 3.
- `D08J` / XallPlatformBridge: `Firelands_Mainbridge_Complete.mdx`.
  It is a decorative doodad with an empty authored pathing texture, placed
  around (14,949, -14,952, -85.4), scale 1.

At the boss spawn XY, the underlying terrain evaluates to Z=337 and an upward
triangle of the platform surface evaluates to approximately Z=441.17. This
104-unit difference is not by itself proof of a bug: the platform supplies a
separate walkable surface. It does demonstrate why model origins cannot be
used as target terrain heights, or why the area should not simply be flattened.

The diagnostic found native pathing and placed ground blockers in the wider
area. It has not identified an active custom image specifically covering the
Xallarath arena. The known Hill1, town and cave pathing images are assigned to
other locations. Any older image should be traced before it is replaced.

Repair in this order:

1. Delineate the intended entrance, bridge deck, combat floor and inaccessible
   lava/ledge areas from the placed geometry. Separate floor faces from walls,
   columns and decorative undersides.
2. Check the full arena footprint against the bottom/right overworld boundary.
3. Reconcile the entrance and bridge with their actual walking surfaces. Use
   walkable bridge/support geometry where a raised surface is required.
4. Adjust underlying terrain heights and transition slopes to support the
   scenery without exposing terrain through bridges or flattening lava gaps.
5. Rebuild the appropriate pathing cells, textures and blocker placements
   together so entrances are continuous and visual ledges are blocked.
6. Verify in Warcraft with ordinary movement, summon following, boss pursuit,
   projectiles, ground effects and camera views at the approach seams.

The recommended first physical edit is a bounded Xallarath repair, followed by
the three camp drafts and then the waypoint implementation.

## Diagnostic artifacts and format references

Read-only inspection output is under `output/terrain-audit/`:
`overworld-labelled.png`, `xallarath-labelled.png`, `data.json` and `floors.json`.
The PNGs are diagnostic maps, not screenshots from Warcraft. The Xallarath
overlay shows upward platform/bridge geometry, native unwalkable cells and
placed blocker centers; it is not a complete navigation simulation.

Terrain version 12 reference:
[WC3MapSpecification](https://github.com/ChiefOfGxBxL/WC3MapSpecification/blob/master/Terrain/12.md).
The placement transform interpretation was cross-checked against the
[MDX viewer's doodad renderer](https://github.com/flowtsohg/mdx-m3-viewer/blob/master/src/viewer/handlers/w3x/doodad.ts).
