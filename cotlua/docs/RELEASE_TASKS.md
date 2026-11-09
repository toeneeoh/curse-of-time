# Release tasks

The current source review and ordered follow-ups are in
[LEGACY_CODE_REVIEW_2026_11_09.md](LEGACY_CODE_REVIEW_2026_11_09.md).

## RCRAFT — Atomic ordinary purchases and crafting

Status: **Open; recommended next source task**.

The ordinary path in `gameplay/shops/transaction.lua` consumes currency and
components before granting the result, then consumes stock without checking the
returned item. A nil-grant failure injection confirmed lost inputs/stock with a
successful quote result. This is a failure-path finding, not a claim normal
purchases always fail.

- Stage/validate output creation or provide rollback preserving exact source
  items, charges, random rolls, refinements and sockets.
- Commit currency, components, output placement and stock as one authoritative
  operation; return an explicit failure without reporting success on grant error.
- Cover full bags with consumed slots, charged components, creation/placement
  failure, repeated requests, stock limits and host/guest agreement.
- Preserve virtual service transactions and their existing final confirmations.

## RNPC — Shared NPC interaction acceptance

Status: **Source implementation complete; native acceptance pending**.

The legacy NPC fake-item actions have been converted, including the pre-Chaos
Horde quest. Test every entry in [NPC_INTERACTIONS.md](NPC_INTERACTIONS.md) in
Warcraft. Check the 4×3 command-card icon grid, twelve-action and paged layouts,
requirements/cost tooltips, original hunt flavor text, click sounds, focus release,
selection changes, native button restoration, disabled range/death states, and opening the
existing service dialogs/ready checks. Native shop buttons must not appear for
these service NPCs. Verify actual merchandise shops still open normally.
Hover and click every occupied slot after repeatedly switching between a hero
and NPC; the native outer command-button listeners must not intercept input.
Actions, range loss and Escape must leave the selected NPC card visible; check
all five headhunter bounty icons and one item-style requirement line per hunt
(red label, white value, including the level-one Troll hunt). Locked/out-of-range
actions must use disabled item-style icons while still showing hover tooltips.
The old object-editor NPC catalog lists still need cleanup; they must remain
suppressed by the card until that data cleanup is complete.

In multiplayer, test simultaneous Naga chest claims, Colosseum ticket opening,
Chaos confirmation, boss votes and Anvil purchases. Move away, die or repick
while a menu/dialog is open and confirm the old request cannot grant anything.
Check the Scarab guide model and both world phases, plus the complete Horde
quest through the Key of Valor reward.

## RBUILD — Create and verify a production release build

Status: **Open**. Required before the first public release.

- Add an explicit production build target with release metadata and a stable
  production save namespace. Keep beta saves in a separate, rejected channel.
- Exclude every development command, developer hotkey, test harness, profiling
  tool and development-only module from the emitted script, including their
  registration and initialization paths. A false runtime flag is insufficient.
- Classify imports as gameplay or development-only. Build the transitive asset
  closure from native object/skin data, Lua, FDF/TOC, models and their textures.
  Exclude development-only previews, sample models, test icons and unused assets
  without removing assets shared with gameplay.
- Retain player-facing errors and necessary production diagnostics through a
  production logging module rather than a dependency on development tools.
- Inspect the finished archive for excluded modules, commands, assets and beta
  save overrides. Test a normal guest's attempts to use developer commands and
  hotkeys, plus a full gameplay asset/hero-selection smoke pass.
- Record source revision, client version, save-format/release IDs, archive hash,
  size and verification results. The owner controls release packaging.

## RSAVE — First-release persistence acceptance

Owner reported that saving works in a cursory test on 2026-10-31. Full repeat-save,
client restart/load and multiplayer acceptance below still needs recorded results.

Status: **Source implementation complete; native acceptance pending**.

The first public format is a new baseline; beta and older-version data are not
migration inputs. Future public releases must retain registered, tested migration
paths, stable section/field IDs, an explicit confirmation flow and backups.

Required evidence includes a fresh-game disk save/reload, sparse inventories and
stash rows, sockets and runtime flasks, all progression features, malformed and
truncated files, wrong-owner files, corrupted profile/character data, and an
older-public-version migration exercise. Verify messages and slot status as well
as gameplay state. Repeat in multiplayer with host and guest state agreement.

Implemented format, extension policy and recovery limits:
[PERSISTENCE_FORMAT.md](PERSISTENCE_FORMAT.md).

The host suites exercise the actual codec, DTOs, loader, menu callbacks and
storage service: `test_save_format`, `test_profile_record`, `test_profile_flow`,
`test_save_storage`, `test_save_journal`, `test_save_startup`, `test_save_reconstruction`, plus the
existing character/inventory/perk/stat suites. These use mocked Warcraft APIs;
they do not close the native acceptance gate.
Require the two number-layout checks in `tools/check_persistence_runtimes.py`:
the first desktop-only pass missed Warcraft's 32-bit unsigned-word rejection.

Record these native results for the candidate revision:

- First save with no profile, second save with backups, exit/rejoin, all forty
  slots and a maximally filled socketed inventory/stash. Verify production and
  beta directories stay separate, and beta/previous-map codes fail cleanly.
- Check the runtime `FILE_IO` probe reports `immutable`; reproduce a
  fresh level-one save over old beta files and a changed second save during the
  same game. Confirm both survive a client restart. Cached reads must not be
  accepted as write verification. Confirm canonical originals and prior history
  are unchanged, and a same-client rematch discovers the newest generation.
- Edit/truncate a disposable profile, then one disposable character: profile
  corruption must load nothing; character corruption must show a reserved slot
  and leave other characters/perk credit available. Try wrong-owner and mixed
  backup files. Restore the complete matching backup and retry.
- Load a fixture from the preceding **public** schema/release: inspect the
  Outdated label/version, cancel with no file changes, accept with backup, then
  rejoin and verify version history and all inventory/progression values.
- Test unwritable files and interrupted transfer, full backup/write readback,
  uncommitted-record isolation, damaged commit and timeout messages. Confirm no
  success message, cooldown penalty or
  second write when recovery is uncertain. Test simultaneous host/guest saves
  and selection/migration/deletion without state disagreement.
