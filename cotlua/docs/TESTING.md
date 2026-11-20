# Testing

## Warcraft III

1. Launch Warcraft III with **Play** in the signed-in Battle.net app. In
   Warcraft's **Single Player → Custom Game** browser, open `Maps/Test` and
   choose `_warcraft_vscode_test.w3x`. The last **Warcraft: Run Map** already
   copied its archive here. The in-game browser avoids the direct
   `-loadfile` launch that can repeatedly prompt for sign-in.
   [Warcraft III bug report and workaround](https://us.forums.blizzard.com/en/warcraft3/t/the-login-window-pops-up-every-time-while-test-map/38413)
2. To test new source, use **Warcraft: Pack Map** in the builder project's
   Debug configuration. Copy the new archive into `Maps/Test` with the
   commands below, then reopen the map browser. Keep the same game session
   for quick iterations. Record the map revision and client version.
3. Use a test profile. Check the save namespace before writing or deleting a
   character. Check the screen after each action. For desktop automation, use a
   windowed client, locate controls in fresh screenshots and send input while
   the game is focused. Record the failing step, screenshot and fresh log.

From the source repository root:

```powershell
$testMaps = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'Warcraft III\Maps\Test'
New-Item -ItemType Directory -Path $testMaps -Force | Out-Null
Copy-Item -LiteralPath '../builder/.build/_warcraft_vscode_test.w3x' -Destination $testMaps
```

Single-player is the default for smoke tests. Host/guest checks need a second
compatible client and can be run separately before release.

To build, stage, and launch from PowerShell, close Warcraft and pass its
executable path. If prompted, complete Battle.net sign-in. The script waits
for a fresh map startup record. Omit `-GameExe` to build and stage for the
in-game browser, or pass `-Archive` to reuse a specific build.

```powershell
pwsh -File cotlua/tools/start_smoke_map.ps1 -GameExe 'B:\Warcraft III\_retail_\x86_64\Warcraft III.exe'
```

```powershell
pwsh -File cotlua/tools/read_runtime_log.ps1
pwsh -File cotlua/tools/read_runtime_log.ps1 -MapName 'CoT Nevermore BETA' -PlayerSlot 2
```

The log reader prints the file's last write time and recent decoded entries.
Check for a fresh `[RUN]` line, `[ERROR]` or `[EARLY_ERROR]`, and `[SAVE_IO]`.
The runtime log is written when `DEV_LOG_ENABLED` and local file writes are
available. Keep a copy before restarting the map, which resets the local log.

To verify keyboard input without a screenshot, enter `-printc cut1` in a local
development game. Look for a new `[PRINT] 1668641841` entry in the runtime log.
The new entry confirms the game received the input and ran the chat handler.

For gameplay checks, use `-teststate <unique-token>` through the in-game chat
before and after the input being tested. Use a different token for each query
so the log reader cannot match an earlier result. For example, after sending
`-teststate town01`, wait for its matching snapshot. The waiter prints the
matching line and fails on timeout.

For Computer Use, open chat with Return, send the entire command with
`app.typeText()`, then press Return again. Use the log waiter for completion
instead of a fixed delay.

```powershell
pwsh -File cotlua/tools/read_runtime_log.ps1 -WaitFor '[TEST_STATE] token=town01 ' -TimeoutSeconds 5
```

The snapshot reports the selected unit type and the hero's level, position,
life, mana and current order. Unit types are hexadecimal rawcodes and
`hero=none` means no hero exists yet. Use the fields to check the expected
change. For visual checks, press Print Screen in the windowed client and read
the new file in `Documents/Warcraft III/ScreenShots`. Warcraft saves the game
client area even if desktop capture times out. Account for the title bar when
using its image coordinates for window clicks. After the map loads, press a key
at Warcraft's continue prompt and wait for the intro to finish. Send the first
probe once the lobby is visible.

### Smoke checks

- **Hero startup and flask hotkey.** Create a disposable profile and use
  `-go assassin` at hero selection. A snapshot should show a selected level-one
  Assassin (`45303032`). Use `-lvl 2` and verify level two. Injure the hero
  with `-hurt 50`, take a fresh snapshot, press `3`, and take another
  snapshot. Health should recover by more than passive regeneration accounts for.
- **NPCs and HUD.** Select the Huntsman, hover actions, and try QWER / ASDF /
  ZXCV and C/V on pages. Check a locked or distant action, typing in chat,
  selecting a hero, inspecting an enemy spell and switching back to the NPC.
  Verify tooltips, disabled icons and the same outcome from click and hotkey.
- **Card ownership.** Switch from a hero to a hostile caster, the Huntsman,
  a merchandise shop, and back to the hostile caster. Verify spells reappear,
  hover targets match their icons, and the command card returns to the hero.
  Keep unspent stat points visible while checking long spell tooltips.
- **Combat visuals.** Record short clips of active and passive Blade Spin,
  Blood Leap landing, and Oblivion Guard Meteor. Check each effect against
  its impact or damage timing. Check Blink Strike at both ends and repeat
  casts to inspect cleanup. Compare other spells using ThunderClapCaster or
  InfernalBirth if the same effect appears absent.
- **Crafting.** At the Anvil, check the Upgrade, Unsocket and Refine buttons,
  and the Unsocket cost row. Cancel once and verify the items and currency
  stay intact. Test a recipe with a full inventory where an ingredient slot
  is freed, then verify the output and balances.
- **Inventory and saves.** On a disposable hero, run `-invtest` on a development
  map and keep its printed slot list. Drag between inventory, backpack and
  stash, then use `-save` and wait for **Save verified**. Change an item or its
  charges and save again. Restart Warcraft, use `-load`, and verify the newest
  state, including slot gaps, stash rows, sockets, rolls and zero/partial
  charges. Colosseum tickets should be absent. Check first-save and repeat-save
  logs for `read_mode=immutable` and committed generations.
- **Multiplayer.** From the guest, start the tutorial, select a hero, move and
  switch selection. Use potions, drag items, open a shop and try simultaneous
  trades or saves. Repeat with roles swapped. Compare host and guest logs and
  resulting items, currency and character state.

### Release checks still open

- Create a production build target with the public save namespace. Verify the
  emitted archive excludes development commands, hotkeys, modules and assets.
  Check normal guest permissions, hero selection and imported visuals.
- Test persistence with a disposable full profile, corrupt and mismatched
  records, an interrupted write and full-backup restoration. Check that the
  newest complete generation survives restart, blocked saves report a reason,
  and a damaged character leaves healthy slots usable. Verify beta rejection
  and the version/confirmation flow with a prior public schema fixture when one
  exists. See [Persistence format](PERSISTENCE_FORMAT.md).
- Exercise full-inventory crafting, bundle pickup, both faction phases and
  waypoints, Scarab/Eclipse progression, Impossible boss skills and Xallarath
  paths. Check effects and terrain in the actual client.
- Remove native Object Editor stock lists for converted service NPCs and verify
  that merchandise shops still open.

## Offline

Run the manifest check for source changes and both Lua number layouts for
persistence changes.

```powershell
pwsh -File cotlua/tools/check_architecture.ps1
python cotlua/tools/check_persistence_runtimes.py --lua32 <lua32.exe> --lua64 <lua64.exe>
```

Use Lua 5.3 built with `-DLUA_32BITS` for the Warcraft layout. The desktop
runner accepts regular Lua or the Lua Language Server executable. The script
checks both number layouts before running the save tests.
