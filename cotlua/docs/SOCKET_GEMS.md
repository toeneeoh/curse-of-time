# Socket gems and the Anvil

Implemented October 30, 2026 in `ac2dda2`. This expands the socket choices available around
Chaos entry; the existing Forgotten gems and Struggle Gem keep their roles.

The Evil Shopkeeper previously offered eleven pre-Chaos equipment items and a
30-platinum mystery flask in Chaos. He now also sells the 22 **Cut Gems** below
for 50 platinum and 5 crystals each during Chaos. They have fixed properties, require level
175 and cannot be refined. Socketing still uses upgradable equipment targets.

The Anvil offers Upgrade Item, Unsocket Gem and Refine Gem. Faction shops sell
Basic Chisels for 100 Faction Points; the Evil Shopkeeper sells Advanced Chisels
for 100 crystals during Chaos. Each inserts one gem and is consumed only after success.
Basic Chisels require an empty item; Advanced Chisels permit sockets one to
three. Removal returns one gem intact for 10 platinum and 5 crystals, requires a compatible
free backpack slot and does not return the chisel used for insertion. Its NPC
tooltip shows the price in a separate icon row; payment still occurs only after
the final confirmation.

## Rolls and acquisition

Chaos enemies of level 175+ independently roll for a gem: 1% for ordinary
enemies and 5% for hero-type elites, multiplied by the killer's drop rate.
Bosses have a separate previewed gem reward: 25% per difficulty step, multiplied
by the boss reward drop multiplier and capped at 100%. This does not replace an
equipment roll. All these drops use the existing data-backed loot/bundle path
and ordinary ten-minute expiry.

A dropped gem has one property 70% of the time and two distinct properties 30%
of the time. Each property is selected uniformly from the pool. Two-property
jewels cap each property's maximum at 75% of its single-property maximum,
rounded down. Their individual minimums remain the same.

Each property uses the lower of two uniform 0–63 quality rolls. This gives a
6.25% chance of reaching the top quarter of quality; the exact maximum quality
occurs in one of 4,096 input pairs. Actual displayed values also follow the
standard item stat rounding. Holding Alt shows each property's range.

| Property | Single-property roll range | Fixed Cut Gem |
| --- | --- | --- |
| Strength, Agility or Intelligence | 20–240 | 100 |
| Health | 200–2,400 | 1,000 |
| Mana | 100–1,200 | 500 |
| Damage | 150–1,800 | 750 |
| Armor | 3–36 | 15 |
| Health regeneration | 5–60 | 25 |
| Mana regeneration | 1–12 | 5 |
| Movement speed | 2–24 | 10 |
| Evasion | 1–4% | 2% |
| Physical resistance | 1–4% | 2% |
| Magic resistance | 1–4% | 2% |
| Spell Power | 1–8% | 3% |
| Spell Area | 1–8% | 3% |
| Spell Duration | 1–8% | 3% |
| Critical Chance | 1–4% | 2% |
| Critical Damage | 2–16% | 6% |
| Base Attack Speed | 1–6% | 2% |
| Status Resistance | 1–8% | 3% |
| Gold Find | 1–10% | 4% |
| Drop Chance | 1–6% | 2% |

Drop Chance adds to the hero's general item-drop multiplier; it also participates
in boss reward calculations through that multiplier. It is separate from the
boss-only drop bonus. Mana regeneration now has an item-stat applicator, so
Clarity gems provide an actual flat regeneration bonus.

These are starting balance values. Near-perfect drops should remain interesting,
while fixed purchases provide a usable baseline. Measure observed gems/hour,
refinement spending and the appeal of flat attributes versus utility gems before
adjusting them. Cooldown acceleration, XP, damage multipliers and critical
multipliers are outside this initial pool.

## Refinement and persistence

Only loose dropped gems can be refined; remove a socketed gem first. The first
refinement locks one of its properties. Later attempts can reroll only that
property, using the same quality weighting as drops. The other property and the
gem's identity stay intact. A confirmed roll replaces the old value even if it
is lower. For single-stat gems, cost is 25 platinum and 3 crystals times the
attempt number, capped at 250 platinum and 30 crystals per attempt. Two-stat
jewels cost twice as much: 50 platinum/6 crystals initially, up to 500 platinum/
60 crystals. The monetary part also accepts gold at one million per platinum.
Gold/platinum charges return exact change; the crystal charge is separate.

Prices were revised against [the source-based earnings audit](SOCKET_ECONOMY_AUDIT.md).
Basic Chisels use faction progression rather than crystals. Full three-socket
gear uses six Basic and twelve Advanced Chisels: 600 Faction Points and 1,200
crystals before the gems themselves.

The selection UI uses the existing paginated DialogWindow and its keyboard-focus
handling. Every final operation rechecks the living hero, Anvil range, carried
item identity, property/socket, quoted state and currency. Failed socket removal
refunds the exact gold/platinum balances and the crystal charge. Full bags reject removal before payment.

The 275 definitions cover 22 fixed purchases, 22 rolled single-stat gems and all
231 unordered pairs. They reuse the existing `I02Q` native carrier and standard
rarity world models. They do not reuse the Struggle Gem carrier or require new
object-editor items/assets. Stable logical IDs are `501–522`, `601–622` and
`2000 + highIndex * 32 + lowIndex`. Append pool entries; never reorder or reuse
them. The pair stride reserves indexes below 32.

Ordinary saved item quality stores the stat rolls. The existing extensible item
state vector stores `[locked stat index, attempt count]`; untouched gems have an
empty vector. Definition validation rejects invalid locks/counts and upgrade
levels before character reconstruction, including nested sockets. Future item
subsystems can use the optional `validate_saved` definition hook as well.

## Verification and next steps

`tools/test_socketables.lua` runs the actual parser, definitions, stat calculation,
tooltip builder, item codec, character DTO, socket mutations, services, dialogs,
catalog registration and drop routes with mocked natives. It covers fixed vendor
rolls, distinct pairs, weighted quality, save/load of loose/stashed/socketed gems,
invalid saved state, payment/refund, full bags, stale confirmations, three-socket
insertion and reversal of equipped bonuses. Run on both supported number layouts.

Native checks remain: visit the Anvil and roaming shop, acquire a gem through
ordinary combat, insert/remove/refine it with equipment worn, save/rejoin with
all three sockets and test host/guest operations and full bags.

The unused wizard-tower area would suit a later Enchanter with equipment
reforging and donor-based property transfers. That would give it a distinct role
from the Anvil's sockets/upgrades and Potion Master's flask crafting. Establish
these gem economics before adding another reforge economy or moving services.
