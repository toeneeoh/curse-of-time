# Release tasks

The current source review and ordered follow-ups are in
[LEGACY_CODE_REVIEW_2026_11_09.md](LEGACY_CODE_REVIEW_2026_11_09.md).

## RVISUAL — Spell effects and inspection

Blade Spin/Blood Leap Stand playback and Spell View selection/visibility rules
are fixed in source with host regressions. Native-test active/passive Spin,
landing Leap, hero→enemy→NPC→enemy and shop→enemy switching, enemy/ally spell
hovering, shared-control grant/revocation and deselection. Native button flags
must not suppress enemy inspection; native mouse listeners must remain gated
while an overlay is active. Meteor now explicitly plays its
Birth-only effect with impact aligned to the existing 0.9s gameplay delay;
native-check the falling meteor and impact tail too. Findings are in
[the effect review](SPELL_EFFECT_AND_SHADOW_REVIEW_2026_11_12.md).

## RCRAFT — Atomic ordinary purchases and crafting

Status: **Source implementation complete; native acceptance pending**.

Ordinary purchases now create their result and prepare delivery before spending
inputs. Placement/uniqueness checks use the post-consumption inventory. Stack
merges use post-consumption charges; overflow remains owned ground loot, as for
previous purchases. A rejected creation, native powerup pickup or ground-loot
registration returns a delivery error without spending currency/components/stock.
Inventory delivery uses the prevalidated, non-rejecting slot commit shared with
InventoryService. Fully consumed components are destroyed without intermediate
inventory notifications; one final notification publishes the completed state.
Reentrant purchase attempts are rejected while applying a transaction. Virtual
offers and services retain their existing authority/confirmation behavior.

`test_shop_transactions.lua` executes actual quote/transaction, uniqueness,
slot-commit and destruction code with mocked allocation/presentation. It covers
exact input/roll/refinement/socket preservation on creation/delivery failures,
full bags with freed slots, charged ingredients, merges/overflow, native/logical
output levels, powerup receipts, currencies, stock exhaustion, repeat/reentrant
requests, services and matching two-client replay with different native handles.
The real creation fixture also rejects nil native allocations and metadata
samples without consuming a synchronized identity. All 91 suites pass on both
verified number layouts; these host checks do not validate Warcraft UI/native
behavior or prove live multiplayer agreement.

Native acceptance: purchase/craft with full and partial inventories, charged
components, socketed/refined gear, limited equipment, logical socketables and
owned overflow/bundles. Confirm equipped stats and ability carriers update once,
failure/success feedback matches the result, finite stock cannot oversell, and
simultaneous host/guest purchases produce identical inventories and balances.

## RNPC — Shared NPC interaction acceptance

Status: **Source implementation complete; native acceptance pending**.

The legacy NPC fake-item actions have been converted, including the pre-Chaos
Horde quest. Test every entry in [NPC_INTERACTIONS.md](NPC_INTERACTIONS.md) in
Warcraft. Check the 4×3 command-card icon grid, twelve-action and paged layouts,
requirements/cost tooltips, original hunt flavor text, click sounds, focus release,
selection changes, native button restoration, disabled range/death states, and opening the
existing service dialogs/ready checks. Native shop buttons must not appear for
these service NPCs. Verify actual merchandise shops still open normally.
Check the shared first-line level requirement across hunts, bounties, Horde/
brother quests, dungeon entrances and Chaos, both below and above the threshold.
Titles must be left-aligned at full width. Test QWER/ASDF/ZXCV on all twelve
slots and C/V on paged menus; disabled/modal actions, key-up and held-key repeat
must not send extra requests. Check chat/edit focus and custom key rebinding.
Hover and click every occupied slot after repeatedly switching between a hero
and NPC; the native outer command-button listeners must not intercept input.
Actions, range loss and Escape must leave the selected NPC card visible; check
all five headhunter bounty icons and one item-style requirement line per hunt
(red label, white value, including the level-one Troll hunt). Locked/out-of-range
actions must use disabled item-style icons while still showing hover tooltips.
Check Unbroken (29) and Centaurs (56) requirements above their full flavor text,
Infinite Struggle's entry/checkpoint description, and that long tooltips grow
upward without covering the command card. The Anvil must expose exactly Upgrade,
Unsocket and Refine; Unsocket's 10 Platinum/5 Crystal icon row must not charge
until final confirmation. Check the 100-Crystal Advanced Chisel at the Evil
Shopkeeper only during Chaos, and Basic Chisels at faction shops.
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
