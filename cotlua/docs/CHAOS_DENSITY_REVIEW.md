# Chaos density and the next enemy tier

Audit of the editable map on October 24, 2026. This is a proposed balance/layout
pass; the counts and spawn regions below have **not** been changed in gameplay.
The clearing charges, deployable waypoints and Teleport restrictions are
implemented separately.

## What is uneven today

There are **595 regular Chaos creeps** across ten families. These figures exclude
bosses, siege armies, faction events and dungeon spawns. Enemy counts come from
`gameplay/world/units.lua`; levels are native Object Editor values.

| Family | Levels | Count | Walkable area, millions | Enemies / million |
| --- | --- | ---: | ---: | ---: |
| Demons | 176–178 | 31 | 18.25 | 1.70 |
| Horrors | 196–205 | 81 | 49.43 | 1.64 |
| Despairs | 220–221 | 92 | 33.87 | 2.72 |
| Abyssals | 239–242 | 87 | 63.76 | 1.36 |
| Voids | 258–262 | 110 | 87.70 | 1.25 |
| Nightmares | 280 | 40 | 35.66 | 1.12 |
| Hellspawn | 299–302 | 40 | 34.51 | 1.16 |
| Existences | 320–321 | 37 | 6.68 | 5.54 |
| Astrals | 340 | 37 | 17.02 | 2.17 |
| Dimensionals | 360–362 | 40 | 34.01 | 1.18 |

Area is the union of native WPM walkable samples on a 64-unit grid. It excludes
neither individual destructible footprints nor runtime occupancy, and does not
prove reachability. Overlapping rectangles are counted once in the family area.
The off-map Existence cave is a different environment from the outdoor fields;
its high density is a tuning concern, not sufficient evidence to nerf it alone.

The current spawner chooses a rectangle with equal probability and then retries
random coordinates inside that rectangle until it finds walkable terrain. This
has three consequences:

- Small rectangles can become disproportionately dense. The small Demon region
  gets roughly the same ten creeps as the region with over twice its area.
- Despair rectangles overlap. They add density in the overlap as well as
  receiving 92 creeps overall; the smaller rectangle gets half that population.
- The initial retry loop has no maximum. A newly blocked region can stall map
  setup rather than falling back or deferring its spawns.

Respawns are fixed to the death coordinates, not the original spawn location.
Kiting therefore gradually relocates a farm. They already defer within 800 range
of players, so reducing counts without considering farm routes could introduce
long empty stretches. A later sampler change should retain intended pack
spacing and an appropriate number of packs per leveling loop.

## Proposed first pass

| Family | Count now → proposed | Change |
| --- | --- | --- |
| Demons | 31 → 31 | Balance population by usable area; retain an accessible starting farm. |
| Horrors | 81 → 81 | Keep both routes; avoid adding more enemies to the whole northern band. |
| Despairs | 92 → 64 | 44 melee / 20 casters; remove the rectangle overlap and organize packs. |
| Abyssals | 87 → 72 | 16 beasts / 28 guardians / 28 spirits in the eastern core and Abyssal-only pocket. |
| Voids | 110 → 96 | 26 seekers / 35 keepers / 35 mothers; retain regions 1–5 and the Void-only pocket. |
| Nightmares | 40 → 48 | 26 creatures / 22 spirits; strengthen a currently sparse intermediate tier. |
| Hellspawn | 40 → 48 | 22 spawn / 19 dealers / 7 plague lords; preserve enemy variety. |
| Existences | 37 → 37 initially | Measure cave clear rate and XP/minute before changing its population. |
| Astrals | 37 → 37 | Already a compact field; improve pack distribution before adding count. |
| Dimensionals | 40 → 52 | 28 walkers / 24 shifters; improve the last existing outdoor leveling loop. |
| New tier | 0 → 48 | Three complementary enemies, initially around levels 380–400. |

That is **566 existing-tier creeps plus 48 new-tier creeps = 614 total**. Adding
a complete tier would raise the overall regular Chaos population by only 19
creeps (about 3.2%). These are starting budgets for playtesting, not measured
combat balance.

Retire `Ursa_Abyssal_4`, `_5` and `_6` **from the Chaos group only**. Their
connected western area supplies approximately **24.8 million walkable units**
for the new tier, roughly x −16,160 to −8,288 and y 3,360 to 8,928. The lower
rectangles meet through the bend at `_4`; this makes a more coherent territory
than reusing several unrelated vacant pockets. The same rectangles stay in the
prechaos Ursa group. Do not change the shared native regions globally.

Compressing Voids out of `_6` and `_7` releases roughly another 20.9 million
walkable units for transitions and future content. The eastern `_7` pocket is
also a viable smaller alternative near Dimensionals, but at roughly 10.9 million
units it would make 48 enemies a much denser farm. The western Abyssal territory
is the stronger starting candidate.

The candidate must be checked against actual trees, scenery collision, travel
lanes and event/mining spawn placement in game. These measurements do not
authorize terrain painting or imply that every sampled square is available.

## Discouraging tier skipping

Density alone cannot guarantee this. The XP system already permits enemies up
to 20 levels above a hero and grants up to 50% bonus XP at that difference. Many
Chaos families are approximately 20 levels apart, so strong builds can move to
the next family as soon as it becomes eligible. Item rewards, armor, spell
matchups, quest turn-ins and actual kill speed all matter.

The first test should compare XP/minute, gold/minute, travel time and deaths
for the intended tier versus the next eligible one, using both physical and
spell builds. The proposed pass removes the overloaded Despair farm, preserves
an intentional outdoor density around 1.5–2.2 enemies per million units, and
gives Nightmares, Hellspawn and Dimensionals fuller routes. If the next tier
still dominates, tune the specific matchup or the +20-level XP bonus rather
than adding a new hard progression lock.

For the new family, start with a durable melee enemy, a telegraphed ranged
enemy and a limited support enemy. Initial native base HP around 1.1–1.5 million
is a reasonable test range versus Dimensionals' 675,000–800,000; favor health
and mechanics over another large armor jump. Keep armor near 350–420 initially.
Add a corresponding repeatable quest, faction contract eligibility and an
explicit drop table together so this is a complete progression step. Final
damage, rewards, models and equipment progression still need to be designed.

## Before applying the layout pass

Use a shared Chaos-specific spawn configuration, with bounded placement attempts
and selection weighted by reachable usable space. Store each creep's home point
for respawns and apply the same exclusions on initial placement, respawn and
safe-zone returns. Centralize those rules so faction camps and future enemy
territories cannot be repopulated by an old code path.

Prechaos has smaller density differences outdoors (roughly 1.0–2.2 per million
for the main families). Hydra and Frost Elder pockets are special encounters;
their small rectangles make density an unsuitable comparison. Leave their
counts alone during the Chaos pass.

Reproduce the numbers with:

```powershell
node cotlua/tools/audit_overworld_density.js B:/cothub/builder/CoTN-RPG-1.36.w3x
```

Full prechaos/Chaos species counts, native stats and per-rectangle measurements
are recorded in `assets/overworld/density_audit.json`. The audit only reads the
editable map and writes the repository report.
