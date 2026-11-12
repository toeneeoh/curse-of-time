# Socket economy audit — October 30, 2026

The original socket prices were too low. They were not anchored to the game's
exponential gold curve or to boss crystal income. This audit uses current
reward code, current authored overworld populations and levels from the editable
map's object data. It changes socket prices, not the underlying reward economy.

These are **source-derived scenarios**, not observed earnings. One platinum is
one million gold. Rates are solo, without Gold Find, loot sales or perk reward
bonuses. Native clearing/route measurements are still needed to refine them.

## Overworld earnings

The probe executes the real `Progression` and `RewardXPGold` code, then the real
`AwardGold` with its random multiplier fixed at the mean of 1.0. Ordinary gold
retains the curve `(floor(20 + 13 * level * 1.4^(level/20)))^0.94`.

Repeatable quest turn-ins add half their accumulated base gold, multiplied by
both contribution quality and recipient quality. The table assumes continuous
turn-ins, as with Huntsman's Favor. Without that perk or frequent returns to the
Huntsman, some kills earn no quest contribution and actual quest income falls.

For each current spawn family, a loop clears its authored population and then
travels between packs/around the route. The scenarios use:

| Scenario | Effective kills per combat second | Travel per loop |
| --- | ---: | ---: |
| Relaxed | 1 | 180 seconds |
| Moderate | 2 | 100 seconds |
| Quick | 4 | 60 seconds |

Travel includes moving away from killed packs so their respawns can occur.
Respawns start after 20 seconds and remain blocked within 800 range of eligible
player units. None of these scenarios assumes standing on one pack and killing
it repeatedly. Quest-added extra spawns, competition, death, inventory trips and
bad pathing are excluded. Populations range from 31 Demons to 110 Voids; Eclipse
has 40 Ravagers. Effective kills/hour therefore varies with route density.

Approximate **platinum/hour**, including continuous quest turn-ins:

| Hero level | Target route | Relaxed | Moderate | Quick |
| --- | --- | ---: | ---: | ---: |
| 50 | Hellspawn, levels 52–54 | 1.4 | 2.5 | 4.4 |
| 100 | Dragons, levels 95–102 | 3.4 | 6.3 | 10.8 |
| 175 | Demons, levels 176–178 | 18.7 | 34.2 | 58.4 |
| 200 | Horrors, levels 196–205 | 63.1 | 117.3 | 205.3 |
| 220 | Despairs, levels 220–221 | 105.8 | 197.1 | 346.7 |
| 240 | Abyssals, levels 239–242 | 151.8 | 282.4 | 495.8 |
| 260 | Voids, levels 258–262 | 257.5 | 481.8 | 853.6 |
| 280 | Nightmares, level 280 | 183.0 | 335.6 | 575.2 |
| 300 | Hellspawn, levels 299–302 | 266.4 | 488.4 | 837.3 |
| 320 | Existences, levels 320–321 | 368.8 | 675.3 | 1,155.5 |
| 340 | Astrals, level 340 | 532.1 | 974.3 | 1,667.3 |
| 360 | Dimensionals, levels 360–362 | 835.3 | 1,531.3 | 2,625.1 |
| 400 | Eclipse, level 400 | 1,707.2 | 3,129.9 | 5,365.5 |
| 450 | Eclipse, level 400 | 1,143.6 | 2,096.6 | 3,594.2 |
| 500 | Eclipse, level 400 | 1,138.1 | 2,086.6 | 3,577.0 |

The moderate Eclipse loop is 40 kills every 120 seconds: 1,200 kills/hour.
The moderate Horror loop is 81 kills every 140.5 seconds: about 2,075/hour.
This explains why using a single kills/hour assumption understates dense routes.
It also exposes an uneven cash progression: 110 Voids can outpay 40 Nightmares
under the same clear/travel assumptions, despite Nightmares' higher level.
Route density matters alongside the reward curve.

At level 400, moderate Eclipse killing alone pays about 2,087 platinum/hour;
continuous quests add about 1,043. At level 200, the corresponding Horror values
are about 78 and 39. Add 50% Gold Find and these totals rise by approximately
50%; add 100% and they approximately double. The ±10% gold award randomness
mostly averages out across an hour.

Direct kill gold currently has **no overlevel penalty**: the level multiplier
in `RewardXPGold` affects XP, while `AwardGold` receives unpenalized gold. Quest
gold does fall with overleveling, through both quality factors. Consequently a
level-500 character farming Eclipse still earns substantial gold. Prices based
only on hero level or XP penalties would misrepresent that income.

## Crystal income and other sources

Chaos boss crystals are `base crystals * difficulty`, awarded in full to each
eligible nearby hero whose level meets the boss's level. Gold is shared by
eligible party size; these scenarios are solo. Boss gold scales with difficulty
squared; crystal income scales once with difficulty.

The loop includes all eleven currently registered Chaos bosses once the hero
qualifies. It assumes 30/60/90 seconds combat on Normal/Hard/Impossible and 45
seconds travel per boss. Repeat visits respect the 600-second hero boss respawn,
reduced to 450 seconds on Hard/Impossible. These estimates require being able to
clear every eligible boss at that speed, and exclude first-clear windfalls and
difficulty-selection delays.

| Hero level | Normal crystals/hour | Hard crystals/hour | Impossible crystals/hour | Minutes for 100 crystals on Hard |
| --- | ---: | ---: | ---: | ---: |
| 200 | 5.7 | 14.1 | 20.0 | 425 |
| 250 | 34.3 | 84.7 | 120.0 | 71 |
| 300 | 68.6 | 164.6 | 192.0 | 36 |
| 340 | 202.7 | 289.5 | 337.8 | 21 |
| 360 | 240.0 | 342.9 | 400.0 | 18 |
| 400+ | 270.5 | 386.5 | 450.9 | 16 |

Only Demon Prince qualifies at level 200; the crystal reward itself starts at
level 190. A single-boss route is limited mainly by respawn time. At level 400,
Hard rotations also pay about 837 platinum/hour, compared with about 3,130 from
moderate Eclipse grinding. Crystal and cash farming have distinct incentives.

Other repeatable sources provide useful bounds:

- **Colosseum:** the current formations average six enemies per ordinary wave.
  Base expected coins over 20 waves are 44, including four five-coin bosses.
  At four complete clears/hour, estimated base payouts are 2 / 9 / 61 / 131 /
  230 / 356 platinum/hour at levels 50 / 100 / 200 / 300 / 400 / 500. This excludes
  bonus coins, Honor bonuses and Gold Find. Fifteen-minute clears are assumed;
  the source already contains roughly 7.25 minutes of inter-wave/start waits.
- **Cave Voyager guardians:** each pays `5,000 + recipientLevel² * 100` gold.
  At an assumed 20 successful guardian kills/hour this is 80 / 180 / 320 / 500
  platinum/hour at levels 200 / 300 / 400 / 500, before Gold Find. Their health
  scales substantially; this is a scenario, not an assured solo rate. Deposit
  counts/respawns limit supply, and ancient ambush progress persists across
  interrupted mining. Each eligible nearby Voyager receives the full award.
- **Scarab:** completion alone awards 100 crystals and about 42.8 platinum,
  before Gold Find. Ordinary level-450 enemies add about 4.28 platinum each.
  For illustration, a 20-minute clear with 100 qualifying kills would yield
  about 1,413 platinum/hour and 300 crystals/hour. The 100 kills and 20 minutes
  are explicit assumptions; the guaranteed completion reward is the firm anchor.
- **Loot sales:** excluded. Any saleable drops increase net receipts, so the
  estimates are not a maximum-income claim. Consumables and other spending are
  also excluded: these are gross rewards, not profit after expenses.

## Revised prices

| Purchase/service | Revised price | Reason |
| --- | --- | --- |
| Fixed single-stat gem | 50 platinum + 5 crystals | A dependable fallback with a real cost at Chaos entry; late-game purchases still need a boss resource. |
| Basic Chisel | 100 Faction Points | Faction-shop acquisition; the Anvil's former 15-platinum offer was removed on November 12, 2026. |
| Advanced Chisel | **100 crystals** | Full socketing draws on boss/dungeon progression rather than a few seconds of ordinary farming. |
| Remove one gem intact | 10 platinum + 5 crystals | Less costly than replacing a valuable gem; the insertion chisel remains consumed. |
| Refine single-stat gem, attempt 1 | 25 platinum + 3 crystals | A meaningful first attempt, rather than a negligible gold fee. |
| Refine single-stat gem, attempt 10+ | 250 platinum + 30 crystals | Costs increase by the starting price each attempt, capped at step ten. |
| Refine two-stat jewel | Twice the single-stat price | 50 platinum/6 crystals initially, up to 500 platinum/60 crystals. |

Gold may cover the monetary portion of Anvil services at the normal exchange
rate. Crystal charges are checked before spending; failed removal refunds all
currencies. Confirmations display platinum plus crystals.

Six items with three sockets each require six Basic and twelve Advanced Chisels:
600 Faction Points and **1,200 crystals**, before purchasing gems or refining. At the
modeled level-400 Hard route that is about three hours of crystal farming. One
Advanced Chisel corresponds to one Scarab completion reward.

These choices give early drops a practical first-socket path and reserve complete
three-socket optimization for a sustained investment. High-end refinement remains
a cash sink as well as a crystal sink. It does not become free simply because
Eclipse gold rises faster than character power.

## Reproduce and validate

```text
node cotlua/tools/audit_socket_economy.js <editable-map-directory> <Lua-5.3-executable>
```

`audit_socket_rewards.lua` runs the real reward functions. The JavaScript audit
reads current native unit levels, source spawn counts, boss registrations,
respawn constants and Colosseum formations. Full scenario data goes to
`output/socket-economy/earnings.json`. It reads the editable map without modifying
it. The audit was run with the Warcraft 32-bit number-layout interpreter.

Before further tuning, record ten-minute farm samples at Chaos entry, Void,
Dimensional and Eclipse tiers: kills, quest turn-ins, Gold Find, platinum gained,
crystals gained, party size and time spent traveling. Include boss rotations and
Scarab separately. Compare those observations to the scenario assumptions, then
adjust the shared price constants in `Socketables` and rerun socket transactions
on both number layouts.
