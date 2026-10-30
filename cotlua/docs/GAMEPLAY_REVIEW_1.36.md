# Gameplay and systems review — October 30, 2026

This was a cursory source review across the gameplay families, content hooks,
UI and supporting services. It included the hero/boss lifecycle and ability
hooks, targeted implementation reads and the existing regression fixtures.
It is not an exhaustive line-by-line review of every ability or an engine
playtest. Changes below address demonstrated failures and useful gaps without
retuning the roster or progression from assumptions.

## Completed improvements

| Area | Finding | Result |
| --- | --- | --- |
| Currency and purchases | Converting the whole platinum balance into gold can overflow Warcraft's signed integers. Some services also ignored available platinum. | Gold-price payment quotes use denominations directly. Stash rows, stat resets, flask services and backpack upgrades share the check; payments return exact change. |
| Flask recharge | Percentage arithmetic produced incorrect gold rounding with Warcraft's single-precision numbers. | Recharge rates and gold-only perk discounts use integer quotient/remainder calculations. |
| Faction contracts | A bad active objective had no abandonment route; old confirmation prompts could accept expired offers. | Clicking the active contract opens confirmation to abandon. The player can choose another current offer, preserving the offer rotation and paid reroll rules. Stale prompts and invalid progress increments are rejected. |
| Goddess portal | Repeated copies of one key counted toward the three-key objective. | Three distinct keys are required, with unique-key progress feedback. |
| Struggle rewards | Converting forms could destroy the old reward before a replacement was granted, lose its higher rank or discard sockets. | Grant replacement first, preserve the better rank and keep the reward/claim on failure. Socketed rings require socket removal before conversion. |
| PvP | Duel membership mixed player handles and IDs; arena selection, teleport locks and delayed cleanup were inconsistent. | Sessions track IDs and hero identity. Both duelists receive countdown protection and teleport locks. EXIT forfeits a duel; finish, leave and repick clean up the session. Old callbacks cannot alter a replacement hero. FFA spawn search is bounded. |
| Help and controls | Help described Prestige, ordinary camera input failed, invalid inspection/pre-hero commands reached unsafe paths, and votekick selection/voting could stall. | Named help topics and a direct command list cover current systems. Camera input and command validation are repaired. Votekick displays its selector, blocks duplicate source/target votes and expires after 60 seconds. |
| Regression coverage | Desktop Lua arithmetic hid engine-number failures and several fixtures assumed double precision. | The dual-runtime runner now offers `--all`. Float-only tolerances account for the actual runtime while preserving integer, lifecycle and state assertions. |

Implementation commits: `76e32e5` (payments), `610a7b0` (quests/rewards),
`df404da` (PvP) and `e5a5910` (help, commands and recharge).
Player-facing entries are in [the changelog](../../CHANGELOG_1.36.md).

## Coverage and useful next expansions

The following is an implementation backlog, not a claim these ideas are already
shipped or all are release blockers. Native acceptance gates remain in
[RELEASE_READINESS_1.36.md](RELEASE_READINESS_1.36.md) and
[RELEASE_TASKS.md](RELEASE_TASKS.md).

| System family reviewed | Current conclusion | Useful next improvement |
| --- | --- | --- |
| Hero roster, summons, buffs and combat stats | Reviewed the 19 hero implementations through their ability/lifecycle hooks, plus shared damage, resources, cooldowns and status handling. Existing Assassin, Bloodzerker, scaling and buff fixtures remain relevant. | Add scenario coverage for summon ownership, stance transitions, repeated dispel/refresh and interrupted casts on the less-tested heroes. Use native solo/boss runs before numerical buffs. |
| Bosses, respawns and difficulty | Reviewed boss hooks and shared difficulty scaling. Impossible and native ability levels already have source tests. | Record each boss's Impossible telegraphs, retargeting and rewards in-engine. Arkaden's reused equipment pool is an opportunity for a more distinct reward identity. |
| Levels, XP, gold sharing, stats and perks | Existing progression and allocation paths have fixtures. High-balance purchase/reset failures are fixed in this review. | Measure reward and effective-power gains around level 100, Chaos entry and Eclipse. Compare builds before changing the 24,980 level-point budget. |
| Story quests, headhunter and faction objectives | Distinct goddess keys and safe contract selection/abandonment are fixed. Existing headhunter/selection tests still pass. | Surface contract/event progress more directly in the tracker; review solo availability of rotating objectives. |
| Factions, mining, events and projects | Reviewed the shared lifecycle and Cave Voyager, Stormwatch and Ashen hooks. | Improve event discoverability and participation feedback, then measure objective effort against faction rewards. Avoid adding more simultaneous periodic work without profiling. |
| Scarab and dungeon parties | Ready checks, party lifecycle, crawl/boss cleanup and seeded layouts have dedicated fixtures. | First validate full-bag rewards, repeated runs, wipes, resurrection and disconnects. Extra room encounters can follow once that loop is stable. |
| Colosseum and Infinite Struggle | Existing scaling, hazards, checkpoints and reward suites cover the source logic. Struggle conversion is now safer. | Collect currency/Honor per minute by level and party size; expand challenge variety after payout and run-length evidence. |
| Overworld, Chaos routes and Eclipse | Reviewed spawn/reward hooks and the current release region/quest/item set. | Use actual farm routes to assess tier skipping and density. Region edits must preserve packed texture variations and the Xallarath scenery constraints. |
| Waypoints, town and world services | Per-game discovery, walk-in travel and arrival suppression already exist. | Native-test walk-in/out boundaries, party teleport targeting and NPC interaction; improve destination availability feedback if testers miss unlocks. |
| Ground loot, bundles and item lifecycle | The data-backed bundle system, lifetime handling and existing asset/loot tests provide the current foundation. | Profile a long dense session before changing pooling or expiry structures. Consider optional filters for a large bundle, preserving inspect/bind behavior. |
| Inventory, stash, sockets and potions | Reviewed item creation, level/socket propagation, services and existing movement/load tests. | Search/filter or batch stash operations could improve large collections; they must use authoritative item identities and preserve pending drag reconciliation. |
| Shops, crafting and reward transactions | Purchase affordability and recharge arithmetic are improved. | Add recipe pinning/component-location summaries. Audit general crafting grant failures for rollback before extending multi-item crafting transactions. |
| PvP and player lifecycle | Fixed selection, membership, countdown, forfeits, queue cancellation and stale callbacks. | Run two-client matches, including repick/disconnect and FFA joins/leaves. Matchmaking or normalized gear would need a separate design decision. |
| Save/load and character/profile progression | Current public-baseline schema, verification, migration registry and corruption tests are in place. This review reruns them on both number layouts. | Complete native disk/rejoin and multiplayer acceptance, including failure recovery and a future-public-schema migration fixture. |
| HUD, tooltips, tutorial, dialogs and commands | Reviewed integration points and repaired current help/command failures. Existing tooltip, inspection, inventory and tutorial tests cover the affected paths. | Native-test overlapping tooltips, keyboard focus and tutorial replay on different aspect ratios. |
| Networking, scheduling and performance | Source fixtures can check bounded work, cleanup and synchronized decisions; they cannot prove a desync-free native session. | Record frame times, active handles and host/guest item agreement during dense loot, events and rapid UI input. Prioritize measured hot paths. |
| Bootstrap, development and release tooling | Architecture checks pass. A production build with physical exclusion of developer code/assets remains a separate tracked task. | Complete RBUILD and inspect the owner's candidate archive before public release. |

Recommended order: native save/multiplayer acceptance and the repaired PvP loop;
then contract/event discoverability and crafting transaction resilience; then
recipe/stash convenience and encounter/reward expansion using playtest metrics.

## Verification

Run all standalone Lua regressions on both supported number layouts:

```text
python cotlua/tools/check_persistence_runtimes.py --all --lua32 <Lua 5.3 -DLUA_32BITS> --lua64 <desktop Lua>
```

The runner verifies integer/float widths before executing suites and preserves
individual logs under `output/gameplay-number-runtimes/`. The LuaLS executable
can report script failures with exit code zero, so the runner also rejects
tracebacks and assertion failures in output.

The completed review has 79 Lua suites on each layout, nine JavaScript asset/
native-data suites, error diagnostics across 314 source modules and the static
architecture check (307 manifest entries, 305 named initializers). Warcraft
natives are mocked in host tests. These results do not establish native combat
balance, visual correctness, disk persistence or multiplayer synchronization.
