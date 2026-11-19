# Lua architecture

The Warcraft compiler loads `cotlua/src/root.lua`, `config.lua` and `main.lua`.
Their implementations and the ordered source manifest live in `src/bootstrap/`.
Named `OnInit` resources declare initialization dependencies.

- `framework/` wraps Warcraft natives and provides shared utilities.
- `gameplay/` owns synchronized state, orders and transactions.
- `content/` registers quests, units, spells, shops and recipes.
- `ui/` renders state and sends requests to gameplay.
- `config/` owns stable rawcodes and schemas. Preserve released save IDs and
  section meanings. See [Persistence format](docs/PERSISTENCE_FORMAT.md).
- `vendor/` contains third-party libraries. Keep adaptations small.

Use snake_case filenames and matching PascalCase initializer names. Put shared
logic with the module that owns the state. Trigger and timer callbacks already
run through DebugUtils with source-mapped errors. Return a reason for expected
gameplay rejection and let DebugUtils report unexpected exceptions.

## Multiplayer input

Local-player branches may change frames, tooltips, local sound and camera.
Handle allocation, game RNG, shared timers, orders and gameplay mutations
must run in the same order on all clients. Shared selection listeners use
the triggering player's selection events. `GetMainSelectedUnit()` is a local
presentation query.

Send one complete request for a local UI action. The synchronized handler
validates the sender, current target and request identity before mutating
state. Inventory moves validate the source instance; NPC actions validate the
selection serial, revision, hero, range and availability. UI previews may
update locally while the result is pending. A failed or stale request restores
the authoritative view. Review any new native call in a local branch for
shared side effects, including lazy allocation and callbacks.

Run the manifest and dependency check and use the in-game scenarios in
[Testing](docs/TESTING.md).

## Map tools

The scripts in `cotlua/tools/` update the separate editable map. Keep terrain
and pathing constraints in [AGENTS.md](../AGENTS.md). The High Priestess source
model comes from the owner's `priest1.mdx`; `build_hero_sprite.js` regenerates
its selection sprite, and `update_high_priestess.js` installs the models,
textures and hero-glow repair.

On a development map, `-balance items` exports the item and hero catalogs for
`analyze_balance.ps1`. Pass `-DataDirectory` for the map's actual save
namespace. Reports default to ignored `output/`.
