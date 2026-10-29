# Public Scarab expedition

The Scarab Expedition appears in Chaos at (16000, 6311). Entry requires a living,
available level-450 hero nearby. The ordinary dungeon ready check enrolls the
party in one seeded, 32-room crawl. No developer command is required.

Walk through room exits to explore. The expedition controls include a lamp
toggle, **Enter Nest**, **Challenge Scarab** and **Leave**, as appropriate for
the current phase. Find the approach, clear its enemies and gather every
remaining party member there before entering the nest together.

The Scarab King uses Frontal Slam and Brood Discharge. Its existing fixed cone,
warning, capped summons, pursuit and party scaling are retained. Parties can
challenge when ready and retry after a wipe/reset if a resurrection succeeds.
Additional skills in the earlier design documents remain proposals.

Graves keep their expedition membership during the normal resurrection window.
Revival restores the backpack teleport restriction immediately. Expired graves,
manual exit, cleanup/disconnect and hero replacement release membership. The
last departure closes the encounter and restores recycled room pathing, camera,
sight and lighting state. Partial crawl/arena entry failures roll back the party.

Enemies use separate level-450 creep templates, avoiding low-level spider quest
credit. Their first death awards normal kill XP/gold; recycling or revisiting
rooms does not award kills again. Successful completion grants each enrolled
character:

- The existing Scarab perk milestone (once per character).
- 100 Crystals, gold worth ten level-450 normal kills, and base XP worth fifty
  kills, with the recipient's normal XP rate and level adjustment.
- A personal, bound Chaos Flask. Full inventories send it to the expedition
  entrance, where it remains available to its owner.

Two shared Chaos affix-donor flasks drop in the arena. After two minutes, or
when everyone leaves, unclaimed donors return to the expedition entrance. A
completed run cannot award again; another run generates a new crawl.

Install the native creep templates with `tools/update_release_content.js`.
The normal source manifest loads the expedition and its sync-only frame controls.
The older kit/boss commands remain useful for isolated development tests, but
they do not award expedition rewards.

Offline tests cover room persistence, retained graves, arena reset/defeat,
partial-entry rollback, stale actions/timers, inventory-full rewards and frame
sync requests. The release still needs a native solo/party/full-lobby pass for
rendering, pathing, shared vision, combat balance and long-session cleanup.
