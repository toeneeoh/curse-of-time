# 1.36 release-readiness review

Reviewed October 29, 2026 against source commit `86cea90` and the current editable
map. This review identifies remaining work; it does not change gameplay or
package a map. In-game checks below are outstanding evidence for this review,
not a claim that testers have never exercised those features.

The owner subsequently selected Scarab, a post-Dimensional Chaos tier and
Impossible boss respawns for release. These routes are now implemented; the
remaining work is stabilization, native verification and release configuration.
Persistence baseline and regression evidence were updated October 30, 2026.
The subsequent [gameplay review](GAMEPLAY_REVIEW_1.36.md) covers the system
families, implemented economy/quest/PvP/control improvements and expansion
opportunities. Its host checks do not close the native gates below.

## November 9 source follow-up

The [active legacy-code review](LEGACY_CODE_REVIEW_2026_11_09.md) inventories the
current manifest and records six completed refactor groups plus a prioritized
follow-up list. Current verification supersedes the older Lua counts below:

| Check | Current result | Limit |
| --- | --- | --- |
| Standalone Lua regressions | **90 / 90 pass on both number layouts** | Warcraft natives are mocked; not native performance or multiplayer acceptance. |
| LuaLS error diagnostics | **323 modules, no errors** | Static verification. |
| Architecture | **316 manifest entries / 314 named initializers pass** | Static source/resource checks. |
| Frozen recipe catalog | **All 569 registration calls unchanged** | Preserves initialization order, prices, categories, offers and components. |
| Event allocation benchmark | **Under 1 KiB versus 3.4–4.2 MiB before, per 50,000 triggers** | Host registry-only allocation measurement; not in-game FPS. |

A new confirmed follow-up is ordinary crafting/purchase grant-failure handling:
currency/components/stock can be consumed even when no output item is granted.
See **RCRAFT** in [RELEASE_TASKS.md](RELEASE_TASKS.md). Production configuration,
native save/reload, host/guest acceptance and content playtests remain open.

## Earlier checks (October 30)

This historical snapshot is retained for traceability; use the November 9 results
and the task list above for the current source state.

| Check | Result | Limit |
| --- | --- | --- |
| Standalone Lua regressions | **83 / 83 pass on both number layouts** | Native APIs are mocked; includes cached FileIO readback/rollback, NPC interactions and migration, socket gems/services, economy, quests, PvP and commands alongside public-format persistence, migrations, corruption and recovery. |
| Persistence number-layout checks | **10 / 10 suites on both 32-bit and 64-bit Lua** | Checks signed bitfields and float layout; does not execute Warcraft natives. |
| JavaScript regression/asset suites | **9 / 9 pass** | Includes native-region preservation, new release objects, waypoint imports and Scarab render chunks; no engine rendering. |
| LuaLS error diagnostics | **320 modules, no errors** | Static diagnostics do not execute Warcraft. |
| Static architecture check | **313 manifest entries / 311 named initializers pass** | Separate from the in-game `ArchitectureTests.run()` suite. |
| Installed High Priestess assets | Current | Does not verify in-game rendering. |
| Installed crescent waypoint assets/imports | Current | Does not verify runtime placement/pathing. |
| Teleport native targeting and resolved tooltip | Current | Ward/hero targeting still requires an engine pass. |
| Five requested boss icons | Correct in effective skin data | Their absence from gameplay-only records is normal editor field separation. |

The shop-catalog fixture now supplies `FactionConsumables` and verifies the
town Clearing Charge offer. Xallarath's isolated spell fixture now loads the
shared difficulty helper. Both previously incomplete fixtures pass.

Original audit logs are under `output/release-audit/`; new feature checks are
under `output/release-content-regressions/`; persistence checks are under
`output/release-save-regressions/` (ignored scratch logs).
The complete October 30 dual-runtime pass is under
`output/gameplay-number-runtimes/`; rerun it with
`tools/check_persistence_runtimes.py --all` and both interpreter paths.

## Release gates

### R1 — Establish a production configuration (confirmed gap)

`bootstrap/root.lua` unconditionally loads `devtools/dev.lua`. That initializer:

- Sets `DEV_ENABLED = true`, overriding the production default.
- Changes the save namespace to `CoT Nevermore BETA` and selects save channel 2.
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

### R2 — Validate the selected expansion content (implemented; native pass required)

The level-450 Scarab entrance now connects the seeded crawl, gathered-party nest
entry, normal lamp/challenge/leave controls, boss reset/completion and rewards.
Graves remain eligible for resurrection; expired graves, departures, partial
entries and closing runs release the party and restore room state. Completion
awards the existing perk milestone, crystals/gold/XP and personal Chaos Flasks;
unclaimed shared donor drops return to the entrance.

Eclipse Reach adds forty level-400 Ravagers, a movable editor region, a repeatable
Huntsman quest, nine component drops and five level-410 crafted sets. Equipment
IDs have character/stash round-trip coverage within the existing save format.
Chaos Abyssals relinquish the western rectangles; prechaos regions are preserved.

Impossible is the third boss-respawn choice: twice Hard's health/attack scaling,
guaranteed skill damage/cooldown/duration enhancements and available native
ability-level upgrades. It uses three equipment rolls and difficulty-3 rewards.

Validate these without development shortcuts: solo and full-party Scarab entry,
approach gathering, wipe/resurrection, full inventories, repeated runs and
disconnects; Eclipse routes, quest/crafting/save/load and farming pace; every
respawning boss's Impossible skills, native levels, aggro/retarget and rewards.
Offline checks cannot establish the final visual layout or combat balance.

References: `SCARAB_EXPEDITION.md`, `ECLIPSE_REACH.md`, `IMPOSSIBLE_BOSSES.md`.

Sources: `src/content/dungeons/scarab.lua`,
`src/content/shops/scarab_entrance.lua`,
`src/gameplay/dungeons/scarab/crawl.lua`,
`src/gameplay/dungeons/scarab/boss.lua`, `src/devtools/dev.lua`.

### R3 — Record a current-format save/load pass (required live evidence)

The first public format is now a new baseline with no beta/previous-map import.
It has strict feature sections, owner/integrity checks, version history,
outdated/corrupt slot status, migration consent, verified backups/writes and
specific failure/recovery messages. Future public schemas have an explicit
migration registry; host fixtures exercise that path before a second public
version exists. Corrupt character slots retain their authenticated perk credit
until explicitly deleted.

The remaining gate is actual disk persistence, reconstruction, migration UI and
failure handling in Warcraft. The full matrix is tracked under **RSAVE** in
[RELEASE_TASKS.md](RELEASE_TASKS.md); **RBUILD** there tracks physical exclusion
of every developer command/module/asset from production. Format details and
feature-extension rules are in [PERSISTENCE_FORMAT.md](PERSISTENCE_FORMAT.md).

Use the documented `-invtest` fixture in a test build, then save, leave and reload
in a fresh game. Check equipment bonuses as well as the visible items:

- All three socket slots, nested socket values, and charged/empty items.
- Sparse inventory/backpack slots, stack sizes and unlocked stash rows.
- Runtime flask identity, quality/affixes and partial/empty charges.
- Colosseum tickets omitted from both inventory and stash saves.
- Purchased/assigned stat points, unspent balance, allocation ratio/carry,
  automation access and reset behavior.
- Fixed and rolled socket gems, refined-property locks/attempt counts and all
  three sockets; Anvil removal/refinement and subsequent saves. See
  [SOCKET_GEMS.md](SOCKET_GEMS.md).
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

- Keep the now-clean host regression baseline required for the candidate.
- Run the actual in-game architecture assertions on the chosen candidate and
  investigate every `ARCH TEST FAILED` line; the static architecture check is
  not that runtime suite.
- Reconcile release notes against implemented/acquirable content. The baseline
  audit still documents Arkaden's proposed unique rewards versus its current
  reused drop pool; the source pool remains `I02O/I02C/I02B/I036`.
- Keep current public Scarab instructions linked separately from the historical
  design/prototype documents; the current entrance requires 450 in Chaos.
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

- The broader density revision in `CHAOS_DENSITY_REVIEW.md`, beyond the western
  territory reclaimed for the implemented Eclipse tier.
- Additional Scarab mechanics beyond the two implemented boss skills.
- Further faction consumables, cosmetic polish and unrelated hero redesigns.
- Broad refactors or implementing every historical TODO in vendor/design files.

## Suggested sequence

1. Keep the selected Scarab, Eclipse and Impossible scope fixed during testing.
2. Establish the production configuration and preserve the clean test baseline.
3. Obtain save/load and multiplayer/in-game architecture evidence on one candidate.
4. Finish the current-world route pass and targeted progression/economy tuning.
5. Update the final notes and run the affected checks after the last fixes.

A candidate that clears those gates is near release without waiting for all the
future content in the design documents.
