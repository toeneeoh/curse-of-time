# 1.36 release-readiness review

Reviewed October 29, 2026 against source commit `86cea90` and the current editable
map. This review identifies remaining work; it does not change gameplay or
package a map. In-game checks below are outstanding evidence for this review,
not a claim that testers have never exercised those features.

The main work is stabilization and release configuration. A release candidate
does not need every proposed expansion, but its public routes must be complete
and its inventory/progression state must survive real multiplayer and reloads.

## Checks performed

| Check | Result | Limit |
| --- | --- | --- |
| Standalone Lua regressions | **62 / 63 pass** | Native APIs are mocked. |
| JavaScript regression/asset suites | **8 / 8 pass** | Includes native-region preservation, waypoint imports and Scarab render chunks; no engine rendering. |
| LuaLS error diagnostics | **307 modules, no errors** | Static diagnostics do not execute Warcraft. |
| Static architecture check | **300 manifest entries / 298 named initializers pass** | Separate from the in-game `ArchitectureTests.run()` suite. |
| Installed High Priestess assets | Current | Does not verify in-game rendering. |
| Installed crescent waypoint assets/imports | Current | Does not verify runtime placement/pathing. |
| Teleport native targeting and resolved tooltip | Current | Ward/hero targeting still requires an engine pass. |
| Five requested boss icons | Correct in effective skin data | Their absence from gameplay-only records is normal editor field separation. |

The failing suite is `test_shop_catalog.lua`: it loads the current town catalog
with dependency resolution stubbed out, but does not provide `FactionConsumables`
for the newly added Clearing Charge offer. The production catalog explicitly
requires that dependency. Update the test fixture and verify the added offer;
this failure alone is not evidence of a production shop crash.

Local run details are under `output/release-audit/` (ignored scratch logs).

## Release gates

### R1 — Establish a production configuration (confirmed gap)

`bootstrap/root.lua` unconditionally loads `devtools/dev.lua`. That initializer:

- Sets `DEV_ENABLED = true`, overriding the production default.
- Changes the save namespace to `CoT Nevermore BETA` and installs beta save IDs.
- Forces single-player detection into the multiplayer save state.
- Registers developer chat commands for every player, without an authorization
  check in the dispatch path. These include currency, level, item and teleport
  commands.

`config/variables.lua` already has production defaults, but simply editing its
`DEV_ENABLED` flag does not prevent the later overrides or command registration.
The dedicated beta packager also explicitly requires development commands.

Before public release, establish one explicit release configuration/build path
that excludes or gates these hooks, uses the intended production save namespace
and version constants, and reduces `DEV_LOG_ENABLED` tracing after verification.
Keep useful error reporting. Verify the actual resulting map, including a guest
attempting developer chat commands and the developer teleport hotkey.

Sources: `src/bootstrap/root.lua:182`, `src/devtools/dev.lua`,
`src/config/variables.lua`, builder `tools/package-beta.js`.

### R2 — Decide whether Scarab ships (confirmed incomplete public route)

The level-450 Chaos entrance is public. The crawl explicitly reports that boss
access is unimplemented; its prototype combat has no rewards. The boss is an
independent developer encounter, reached through developer commands. The normal
crawl-to-boss connection and completion/reward loop are absent.

The documented voluntary crawl exit is also `-scarab leave`, currently handled
by the development command dispatcher. Keeping a public entrance while removing
that dispatcher needs a normal return/leave action as well.

Choose one release scope:

- **Defer Scarab:** keep the unfinished entrance out of the public release and
  retain its implementation for development.
- **Ship Scarab:** complete normal entry/exit, crawl-to-boss progression,
  encounter/completion/reset, rewards and acquisition, death/leave recovery,
  and party cleanup. Validate it without development commands.

Deferring it is the shorter route to a release candidate. The new tier above
Dimensionals is not a substitute for completing this public route.

Sources: `src/content/dungeons/scarab.lua`,
`src/content/shops/scarab_entrance.lua`,
`src/gameplay/dungeons/scarab/crawl.lua`,
`src/gameplay/dungeons/scarab/boss.lua`, `src/devtools/dev.lua`.

### R3 — Record a current-format save/load pass (required live evidence)

The offline character, inventory, potion, stat-allocation and perk tests pass.
The code wipe is already explicit; save migration is not required for this release.
The remaining gate is actual disk persistence and reconstruction in Warcraft.

Use the documented `-invtest` fixture in a test build, then save, leave and reload
in a fresh game. Check equipment bonuses as well as the visible items:

- All three socket slots, nested socket values, and charged/empty items.
- Sparse inventory/backpack slots, stack sizes and unlocked stash rows.
- Runtime flask identity, quality/affixes and partial/empty charges.
- Colosseum tickets omitted from both inventory and stash saves.
- Purchased/assigned stat points, unspent balance, allocation ratio/carry,
  automation access and reset behavior.
- Profile perks, milestones, faction/rank/currency/quest progress, and Honor.
- Repick/load/cleanup without stats, buffs, plans or wards leaking to another hero.

Freeze the intended production save IDs and repeat normal save/load through that
configuration. Confirm old formats fail cleanly according to the announced wipe;
do not assume beta-format checks prove production-ID behavior. Check ordinary
progression after reloading, not just that the loader returns successfully.

Reference: `docs/INVENTORY_SAVE_TEST.md`.

### R4 — Complete a current-build multiplayer stability pass (required live evidence)

Run identical map contents on host and guest, including a sustained Chaos session
and a high-density loot workload. Include a full lobby if available. Record the
build identifier, Warcraft client version, player count, test path, errors/desyncs and final item/state
agreement.

The critical interactions are:

- Rapid chained inventory/stash/equipment/potion drags, rejected moves and
  visual rollback while acknowledgements are pending.
- Individual pickup with all six native carriers occupied; repeat after pause,
  death and revival. This specifically validates the replacement for the failed
  multiple-inventory experiment.
- Two players claiming/binding the same bundle entry, partial stacks, full bags,
  page changes, expiry while open, and a player leaving mid-operation.
- Shop/crafting actions and stat purchases/applications/resets while both clients
  are active; compare final equipment, stats, balances and ownership.
- Repeated hero selection, inspection, perk/stat/waypoint windows, Escape and
  hotkeys after clicking controls; no stranded keyboard focus.

Exercise repeated Colosseum/Struggle runs, faction events and boss deaths/respawns
in the same session. Track loot records/proxies/bundles, timers/effects and FPS
over time; after expiry/cleanup the populations should settle rather than grow
without bound. Sound crash mitigation is not an engine-level fix and needs the
same extended session coverage.

References: `docs/LOOT_IMPLEMENTATION.md`,
`docs/INVENTORY_VISUAL_PREDICTION.md`, `docs/SOUND_STABILITY.md`.

### R5 — Validate the current editable world and encounter routes (required live evidence)

The owner has changed native terrain since the stored terrain-patch snapshot.
Do not apply that old patch to restore a supposed release baseline. Validate the
current editable map and its packed texture variations in game.

- Walk town and all three faction approaches; check service access, names,
  fences/walls, sight, pathing and each movable waypoint region.
- Test exact-center waypoint arrivals and blocked-center rejection. Arrival
  must stay dismissed through pauses/busy states until physical exit/reentry.
- Test deployed waypoint ownership, replacement/destruction/character cleanup,
  allied Teleport targeting, and rejection of Jewel of the Horde summons.
- Cross Xallarath's bridge and both side paths with heroes and summons. Verify
  walking heights, ground ambushers and beam placement on the actual meshes.
- Destroy either War Gate first, clear both, fight the boss, abandon/reset,
  kill/respawn, and repeat with multiple players. Check capped armies and cleanup.
- Exercise the other dungeon queues through death, departure, failed readiness,
  changed heroes and repeat entry.

Offline geometry connectivity and asset checks support this test but cannot
verify Warcraft's walking-height precedence or the final scenery appearance.

### R6 — Clean the test baseline and final metadata (confirmed small backlog)

- Update the shop-catalog test fixture, then require a clean full host suite.
- Run the actual in-game architecture assertions on the chosen candidate and
  investigate every `ARCH TEST FAILED` line; the static architecture check is
  not that runtime suite.
- Reconcile release notes against implemented/acquirable content. The baseline
  audit still documents Arkaden's proposed unique rewards versus its current
  reused drop pool; the source pool remains `I02O/I02C/I02B/I036`.
- Refresh stale support text such as the Scarab entry document's old level-500
  requirement; the current entrance requires 450 in Chaos.
- Record the candidate source revision and editable-map/build fingerprint so
  host/guest feedback refers to the same contents. Make final changes in coherent
  commits, and rerun the affected checks.

## Balance pass needed before calling the candidate broadly ready

The existing balance exports/calibration predate several large changes. They
cannot establish the current all-roster balance. Use a fresh all-hero smoke pass
and representative physical, caster and summon progression runs.

Prioritize the areas already raised by testers: early survivability after stat
allocation, prechaos boss health/armor, early Colosseum gold/Honor, Chaos tier
skipping, and the economics of buying/resetting stat points. Check faction
currencies, mining/crafting and event rewards against normal questing. Record
gear, level, clear/kill time and rewards per minute so a fast build does not
become the unexamined baseline for every hero.

For each of the 19 heroes, the short smoke pass should cover learning spells,
percentage-mana cost updates, Alt/tooltips, spell scaling and dying during active
buffs. Recheck Bloodzerker self-death/BAT restoration and Assassin changes on the
actual engine. Exact parity across heroes is not a release criterion; broken
skills, permanent stat loss, progression dead ends and runaway farms are.

## Work that can be deferred

- The proposed post-Dimensional enemy tier and broad density/territory revision.
  `CHAOS_DENSITY_REVIEW.md` is a proposal, not implemented content. It needs enemy
  definitions, rewards/quest progression and playtesting if selected for 1.36.
- Additional Scarab mechanics, if the unfinished public entrance is deferred.
- Further faction consumables, cosmetic polish and unrelated hero redesigns.
- Broad refactors or implementing every historical TODO in vendor/design files.

## Suggested sequence

1. Freeze scope, especially Scarab and the post-Dimensional tier.
2. Establish the production configuration and clear the failing test fixture.
3. Obtain save/load and multiplayer/in-game architecture evidence on one candidate.
4. Finish the current-world route pass and targeted progression/economy tuning.
5. Update the final notes and run the affected checks after the last fixes.

A candidate that clears those gates is near release without waiting for all the
future content in the design documents.
