# Active legacy code review — November 9, 2026

Baseline: `07e47cb`. The sweep inventories manifest-loaded sources and surviving
Git line history, then reviews the older systems and their shared dependencies.
This is a broad structural/source review with targeted implementation changes,
not an exhaustive manual review of all abilities or an engine performance test.

## Scope and findings

The initial manifest contained 300 first-party files. Excluding configuration,
bootstrap and development tools leaves 282 runtime files / 72,901 lines.
Twenty-seven retained pre-2025 lines, totaling 5,258 lines. The oldest surviving
history starts in April 2024. Rewrites/copies can hide older origins, so blame
age is a prioritization aid, not a quality score or proof of original authorship.

The largest surviving concentrations before this sweep were:

| Module | Pre-2025 lines / total | Review result |
| --- | ---: | --- |
| `content/shops/recipe.lua` | 604 / 803 | Consolidated 93 recipe rows and shared category definitions; registration output frozen. |
| `gameplay/world/boss.lua` | 549 / 943 | Removed threat-loop ownership from the HUD; larger encounter/presentation coupling remains. |
| `ui/hud/multiboard.lua` | 489 / 964 | Now observes threat ticks rather than modifying encounter time/targets. |
| `framework/ui/glue_button.lua` | 480 / 731 | Existing local cooldown/handle isolation retained; further frame caching should follow profiling. |
| `gameplay/persistence/profile.lua` | 417 / 1,639 | Large mixed browser/lifecycle/DTO module; avoid another persistence rewrite before native acceptance. |
| `ui/hud/frames.lua` | 359 / 372 | Native layout code remains engine-sensitive; changes need aspect-ratio/UI-scale acceptance. |
| `gameplay/world/quests.lua` | 293 / 767 | Recent NPC migration remains in place; quest definitions/state/rewards can be separated later. |
| `gameplay/players/hotkeys.lua` | 273 / 546 | Selection refresh now shares the input coalescer. Rebinding logic remains a distinct future extraction. |
| `gameplay/players/commands.lua` | 245 / 418 | Recent validation fixes retained; production command separation remains a release gate. |
| `gameplay/world/drop_table.lua` | 193 / 701 | Drop interfaces already extracted; use dense-session metrics before changing loot lifetime structures. |
| `gameplay/abilities/spells.lua` | 188 / 596 | Tooltip compilation, dispatch and runtime spell state still share a module. |
| `framework/events/events.lua` | 164 / 271 | Replaced per-trigger allocation and unsafe live-list iteration. |
| `gameplay/combat/damage.lua` | 150 / 367 | Extracted armor math and eliminated unused native reads from prediction. |
| `framework/scheduling/player_timer.lua` | 131 / 357 | Added schedule ownership and constant-time removal; repaired cleanup/replacement edge cases. |

Newer large modules also matter: item runtime, potion definitions, inventory,
shop UI and Colosseum contain substantial mixed responsibilities. Their recent
line dates do not make them cheaper or safer to change.

## Completed refactors

| Commit | Change | Behavioral/performance evidence |
| --- | --- | --- |
| `531400d` | Immutable event membership lists; per-event weak recursion guards; shared diagnostics/metrics dispatch. | Unregistering during a unit callback no longer skips later callbacks or dispatches nil. Registration/removal preserves the existing between-dispatch swap order. Player snapshots need no per-trigger copy. |
| `c40213e` | Timer schedule generations, detach-before-cleanup, idempotent destruction, packed-list reverse indexes. | Self-destruction/replacement cannot queue a ghost tick, destroy the replacement or stall recursive player cleanup. Removal no longer scans the list. |
| `8351a67` | Shared selection-refresh coalescer used by mouse and hotkey paths. | Twenty selection notifications plus mouse release queue one refresh; host/guest replay retains identical gameplay decisions with different local UI selections. |
| `c8cc494` | Pure armor math separated from native damage adaptation. | `ApplyArmorMult`: pure prediction uses 0 native reads, magic 1, physical 3; previously all used 3. These are prediction-helper counts, not total reads for an entire damage event. Arithmetic order remains unchanged. |
| `3a33a7e` | Gameplay-owned `BossThreat` service; multiboard subscribes read-only. | One tick chain per active encounter; death/respawn invalidates stale work. HUD callback failure cannot stop combat timing. Live cadence/retarget timing retained. |
| `ac372b8` | Named smith identities, shared category specs and structured recipe registrations. | Exact ordered fingerprint retains all 569 calls: 2 shops, 23 categories, 279 offers, 138 prices, 127 component lists. No catalog/balance changes. This is an initialization/readability improvement, not a steady-state speed claim. |

Public event/timer/selection APIs remain available. The removed
`MULTIBOARD.BOSS:threat` entry point was used only by the boss module and now
belongs to gameplay. Stable save IDs and public feature-section layouts remain
unchanged. Architecture documentation now describes the actual public save
format and immutable storage rather than the obsolete beta decoder.

### Event allocation measurement

Actual dispatcher source, 50,000 triggers per scenario, Warcraft-layout host
Lua, garbage collection paused during each measured loop:

| Scenario | Before allocated KiB | After allocated KiB |
| --- | ---: | ---: |
| Unit event without subscribers | 4,296.938 | 0.000 |
| Unit event with one subscriber | 4,296.945 | 0.172 |
| Player event with one subscriber | 3,515.695 | 0.070 |

This isolates Lua registry allocations; DebugUtils and actual subscribers may
allocate independently. Host timings are diagnostic and are not in-game FPS or
multiplayer performance evidence. The recipe regression verifies ordering as
well as values so descriptor initialization is not silently reordered.

## Recommended next tasks

These are prioritized follow-ups, not additional unimplemented promises in the
completed refactor. Release acceptance remains in [RELEASE_TASKS.md](RELEASE_TASKS.md).

| Priority | Task | Evidence and completion criteria |
| --- | --- | --- |
| **P0 — first source fix** | Make ordinary crafting/purchases atomic. | `gameplay/shops/transaction.lua` deducts currency and consumes components before `PlayerAddItemById`, then consumes stock without checking its return. Failure injection returning nil leaves gold at 90/100, consumes the component/stock and reports `can_buy=true`. Stage/validate the result or roll back the exact source items, charges, rolls and sockets. Cover full bags, grant failure, partial stacks and output placement. Keep virtual service transactions separate. |
| **P0 — release gate** | Finish public save/reload and multiplayer acceptance. | Only a cursory native save has been reported. Record changed second save, client restart/load, sparse/maximal inventory/stash/sockets, corrupted records, recovery and host/guest agreement. Do not redesign the working storage format as a substitute for this evidence. |
| **P0 — release gate** | Implement the explicit production build target. | Root still loads development code that enables beta settings/commands. Physically exclude development modules/commands/assets while preserving shared assets and production diagnostics; inspect the owner's candidate archive and verify guest command rejection. |
| **P1** | Continue splitting boss lifecycle, encounters and presentation. | Boss threat is now isolated, but `boss.lua` still contains respawns/rewards, nearby-player HUD decisions, teleport ambush and special encounters. Introduce presentation notifications and encounter-specific modules; retain difficulty/drop/targeting tests and native Impossible checks. |
| **P1** | Give the full damage pipeline a scenario fixture before further optimization. | Current coverage isolates armor and selected prefix/scaling paths. Add deterministic nested damage, evasion/crit, after-reduction mutation, fatal prevention, dummy attribution and hit-count health scenarios. Then separate logging/display from calculation without changing RNG/event ordering. |
| **P1** | Remove obsolete native service-NPC catalogs. | Converted NPCs still retain object-editor stock lists beneath the custom card. Clear only converted service catalogs/legacy abilities, preserve merchandise shops and test native selection/hotkeys/tooltips. This is already tracked in RNPC. |
| **P2** | Profile and then reduce HUD/shop refresh work. | Retained rendering modules still combine descriptor generation, formatting and frame writes. Measure open/closed HUD, crowded loot, boss contributors, currency changes and rapid drag/swap. Cache only immutable descriptors and dirty presentation values, with current identity/sync guarantees intact. |
| **P2** | Extract item, spell and quest responsibilities incrementally. | Separate item state/stat application/serialization, spell tooltip compilation/dispatch, and quest definitions/progress/rewards. Move one responsibility at a time with frozen catalog/DTO fixtures; do not split merely by file length. |
| **P2** | Bound shared random sampling and clarify framework filters. | `pickN` retries until it finds enough distinct indexes and cannot finish if asked for more than the pool contains. Define invalid-input behavior and bounded sampling before expanding pools. `framework/wc3/groups.lua` also mixes generic enumeration with Hero/dummy/player gameplay filters; move those policies to gameplay behind compatible wrappers. |

Recommended execution order: atomic crafting next, native persistence/multiplayer
acceptance and production configuration as the release-critical track, then
boss/damage separation. Use measured profiles to choose between further UI,
loot and item-runtime optimization.

## Reproducing the review

```text
python cotlua/tools/audit_legacy_code.py --cutoff 2025-01-01 --json output/legacy-review/inventory.json
lua cotlua/tools/benchmark_event_dispatch.lua [old-or-current-events.lua] [iterations]
python cotlua/tools/check_persistence_runtimes.py --all --lua32 <warcraft-layout-lua> --lua64 <desktop-lua>
powershell cotlua/tools/check_architecture.ps1
```

The baseline had 85 passing suites on both verified number layouts. The expanded
run passes all 90 suites on both number layouts, including event dispatch,
player-timer lifecycle, armor, boss threat and frozen recipes. LuaLS reports no
errors across 323 modules; architecture checks pass 316 manifest entries and
314 named initializers. Native Warcraft combat, visual layout and multiplayer
acceptance remain necessary after these host checks. No engine FPS claim is inferred from the
allocation benchmark.
