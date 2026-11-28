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
   character. For desktop automation, use a windowed client and check the
   layout when it changes. Batch predictable inputs and check the outcome of
   each batch. Record the failing step, screenshot and fresh log.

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

### Fast single-player route

Use one local build per source revision. Group checks by hero, location and
fixture. Do town panels, bundle pickup and combat effects on the same hero
before repicking. Group save checks together so they need one restart. Use
normal movement when the route, pathing or discoverability is under review.

After entering the overworld, `-testscene <name> <token> near` moves the hero
and frames a known location. Leave off `near` to pan with the hero in place,
for example to verify that the Huntsman card still shows out of range.
`hellfire` pans to the boss arena. Use `-vision` when the area is still fogged.
Leave any church, dungeon or cinematic camera before using these anchors.
The log reports the requested camera target and actual hero position. Confirm
the selected unit or effect through its own checkpoint.

| Scene | Repeatable setup | Checkpoint |
| --- | --- | --- |
| `town` | Use `-lvl 20` for unspent points and `-loottest 8 I01V` for a clickable bundle. | Hover a long spell, leave it, open the bundle and select an item. Check the stat icon returns and the blue border follows selection. |
| `huntsman` | Pan from `anvil` for the distant case. Use `near` to retry in range. | Q adds Trolls and clicking W adds Tuskarr. The locked D action leaves the tracker unchanged. Check one tooltip and the tracker. |
| `mystic` | Select the Mystic Merchant. | The shop opens and the inspection card clears. |
| `anvil` | Use `-invtest`, `-sp 25`, `-sc 10` and `near`. Try level 20 and then level 500. | Unsocket reports the pickup level first. At level 500 cancel once, then confirm and check the gem, Platinum and Crystals. |
| `hellfire` | Pan with vision. Select Hellfire Magi after the Huntsman and the Mystic Merchant, then select the hero again. | Chain Lightning appears with the correct tooltip. The hero regains the native command card. |

For a camera jump, send the command and wait for a fresh scene token while
keeping the same game session and fixture.

```powershell
# In Warcraft chat: -testscene anvil anvil01 near
pwsh -File cotlua/tools/read_runtime_log.ps1 -WaitFor '[TEST_SCENE] token=anvil01 ' -TimeoutSeconds 5
```

Record the timestamp just before sending Print Screen. The capture reader
waits for a new, complete PNG and returns its path. Use one calibration shot
per client size and UI scale. At 1440×780, the card columns were approximately
1028/1084/1140/1197 and rows 632/689/746 in the client image. The window click
offset was +1/+31 px. Recheck after a resize, UI scale change or relaunch. If
window input fails after a relaunch, reconnect to the new window and retry a
read-only probe before continuing the route.

```powershell
$captureStart = [datetime]::UtcNow
# Send Print Screen to Warcraft here.
pwsh -File cotlua/tools/read_smoke_capture.ps1 -WrittenAfter $captureStart
```

Record **setup**, **input to checkpoint** and **settling or restart** times
separately. If the setup or input interval dominates, batch the same route
again before adding a delay. Use a few timed captures for short effects, and
record a brief clip when animation speed or timing is the question.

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
  stay intact. Inspect a rolled jewel in Item Details and compare the values
  to its normal hover. Socket one Forgotten jewel and verify that adding a
  second to the same piece or to another equipped piece is rejected. Test a
  recipe with a full inventory where an ingredient slot is freed, then verify
  the output and balances.
- **Inventory and saves.** On a disposable hero, run `-invtest` on a development
  map and keep its printed slot list. Open Details for the three-socket
  Medallion of Courage. Scroll over the text and drag the scrollbar to the last
  gem, then open a short description and check that scroll controls are hidden.
  Drag between inventory, backpack and stash, then use `-save` and wait for
  **Save verified**. Change an item or its
  charges and save again. Restart Warcraft, use `-load`, and verify the newest
  state, including slot gaps, stash rows, sockets, rolls and zero/partial
  charges. Colosseum tickets should be absent. Check first-save and repeat-save
  logs for `read_mode=immutable` and committed generations.
- **Multiplayer.** From the guest, start the tutorial, select a hero, move and
  switch selection. Use potions, drag items, open a shop and try simultaneous
  trades or saves. Repeat with roles swapped. Compare host and guest logs and
  resulting items, currency and character state.

### Scarab expedition checks

In a development map, type `-scarab` or `-help scarab` for the checklist. Type
`-scarab test` followed by a number or name for the steps and expected results.

| Test | What to verify |
| --- | --- |
| `1` or `lantern` | Darkness warning, poison ramp, reset when relit. |
| `2` or `party` | Separation and reunion, voluntary handoff, bearer penalty, and automatic handoff on death. Requires two players. |
| `3` or `rooms` | Seed replay, passage travel, and cleared packs staying cleared. |
| `4` or `boss` | King slam warning and dodge, brood waves and population cap. |
| `5` or `expedition` | Guide invulnerability, ready check, nest handoff, rewards, full inventory fallback, and the post-victory exit. |

Use `-scarab tools` for the preview and diagnostic commands. `-scarab guide`
takes your hero to the guide after the Chaos transition. Run test 5 through the
guide for rewards and completion. Use `-novision` before checking darkness.

On a test Assassin, `-scarab build` sets level 500, learns the hero skills, fills
the tome budget, and equips perfect pre-Scarab gear with legal sockets and two
Legendary Flasks. Unspent attributes go to Strength and Agility in a 1:4 ratio.
Existing allocations and automatic plans are respected. Displaced gear and
flasks go into free backpack slots. Use a disposable character for benchmarking.

### Visual gameplay passes

Run the first pass through each route at normal speed with the player's usual
camera and settings. Use test shortcuts to reach later progression and replay
specific moments. Include a smaller window or a different UI scale on a repeat
pass when readability is at issue.

| Player and route | What to observe |
| --- | --- |
| **First session.** Start a fresh profile and pick a hero with the tutorial on. Find the fountain and Huntsman, complete the Troll hunt, equip the first drop, allocate stats and return to town. | Record the first missed prompt, wrong turn or unnecessary panel close. Can the player tell which direction to go, why the plus appeared and when the quest is ready to turn in? Compare a melee hero and a ranged caster. |
| **Returning player.** Reload a stocked character, find an old item, swap gear, unsocket or refine, make a purchase and return through a waypoint. | Check whether version, item changes, prices, blocked actions and the next destination read quickly. Try with an already crowded HUD. Record repeated trips and inputs separately from aesthetic issues. |
| **Loot and combat.** Play a single target, a dense pack and a boss while using potions, movement skills and active/passive effects. Let drops reach the bundle threshold during the fight. | Check whether loot, damage numbers and spell effects obscure danger or the character. Compare how quickly players notice a new bundle and find the item they want. Watch for effects that vanish before the result or linger after it. |
| **Exploration and difficulty.** Enter Chaos, find a faction and its waypoint, then run Scarab, Eclipse and one Impossible boss. Walk the Xallarath route and both side paths. | Check path boundaries, destination cues and camera framing. Time the warning before a boss hit and record whether its source and safe space are readable. Look for places players can skip a tier because the next route is clearer than the intended one. |

For each issue, keep the player goal, first observable point of friction, a
screenshot or clip, and one suggested change. Flag a missed action or combat
cue separately from a preference about color, spacing or effect size. Compare
suggestions against a repeat of the same route before changing the map.

### Release acceptance

1. **Build a production candidate.** Run **Warcraft: Package Production** in
   the builder workspace, or run the command below from the source repository.
   Open the resulting archive from `builder/dist/release` as an ordinary player.
   The build report includes the checksum, public channel and removed imports.
   Check character creation, game commands and Scarab entry in this archive.
2. **Verify NPC cards and real merchandise shops.** The service-stock cleanup
   removes the obsolete native stock and prunes its unreferenced service item
   records. Use the cleanup command below without `--apply` for a preview.
   To update the editable data, close World Editor and pass `--apply`.
   Original object files are backed up to `output/service-shop-object-backup`.
3. **Sign off persistence and multiplayer on the candidate.** Host the map in
   Warcraft multiplayer and use a disposable public-channel profile. The normal
   production rules disable saves in single-player mode. Save twice and reload
   the newest complete generation after exiting Warcraft. Try one corrupt
   slot, a mismatched profile, an interrupted write, and restoration from a
   matching backup. Healthy slots must
   remain usable, and a failed save must preserve the previous generation and
   explain the failure. Check that beta saves are rejected. Validate migration
   with a prior-version fixture when available. In a two-client session, swap
   host and guest roles and check rapid moves, bundle pickup, shops and saves.
   Compare resulting items, charges and balances. See [Persistence format](PERSISTENCE_FORMAT.md).
4. **Sign off the advertised progression.** In a normal hero session, verify
   the tutorial and first hunt, the transition into Chaos, and waypoint return.
   Run Scarab from the level-450 guide through the ready check, crawl, nest,
   rewards and exit. Split from the lantern until poison ramps, then regroup.
   Check voluntary handoff and bearer death, and verify that the nest handoff
   and defeat restore sight and camera. Finish the Eclipse hunt and obtain a
   matching drop or craft. Check that Impossible applies on the next respawn with stronger
   skills. Walk Xallarath's bridge and both platforms, destroy the gates, and
   check that ambush units spawn on the walking surface. Verify full-backpack
   crafting and boss bundle pickup through the normal UI.
5. **Freeze the candidate.** Rerun the affected checks after any change to the
   archive. Release the verified checksum with the changelog and save/backup
   instructions. Save loss, repeatable desyncs and progression softlocks block
   release. Track visual polish and balance tuning separately unless they hide
   a necessary cue or make a required encounter impractical.

```powershell
node cotlua/tools/package_map.js --release
node cotlua/tools/clean_legacy_shop_objects.js ../builder/CoTN-RPG-1.36.w3x
```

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
