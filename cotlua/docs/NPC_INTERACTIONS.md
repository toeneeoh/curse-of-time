# NPC interactions

NPC quests, entrances and services use `NPCInteractions`, with a single pooled
`NPCInteractionView`. Selecting a nearby NPC shows custom icon buttons anchored
to the twelve native command-card slots. Names, requirements and costs appear
in hover tooltips. All twelve actions fit on one card; larger lists use ten
action slots plus Previous and Next. The card stays open while that NPC remains
selected, including after an action or while a service dialog/ready check is
open. There is no Close button or Escape dismissal. Ordinary merchandise shops
still open directly.

The twelve slots use **Q W E R / A S D F / Z X C V**, shown on their icons and
in tooltip titles. When a menu needs pages, C/V are Previous/Next. Grid input
shares the pointer activation path and synchronized action packet. Held-key
repeat and key-up do not activate again; disabled actions and active native
confirmation dialogs send no request. While an NPC remains selected, its
unmodified grid keys take priority over custom gameplay bindings. Modified
bindings and key-rebinding dialogs keep their existing precedence.

Leaving interaction range or dying greys out the actions and explains the
requirement in their tooltips; the card keeps covering the native shop. It uses
the controller's explicit range checks, including revalidation when a request
arrives. A replacement hero gets a new session token so earlier requests remain
invalid. Selecting something else, or losing the NPC itself, releases the card.
A shared `NativeCommandCard` visibility wrapper gates the entire named
`CommandBarFrame`. NPC actions and Spell View each hold their own local hide
claim; a refresh or close releases only its caller's claim. The native bar is
visible only when neither overlay owns it.
Reforged's origin buttons sit inside outer `CommandButton_N` mouse listeners;
hiding just the inner buttons leaves those listeners intercepting hover and
clicks. The native hierarchy stays intact inside the gated bar. See the author's
[frame hierarchy notes](https://www.hiveworkshop.com/threads/ui-originframes.316034/page-3).
Spell View excludes these NPCs, registered merchandise shops, native sellers
and controllable units. Enemy inspection no longer depends on the native button
visibility flags: those can outlive a selection even when their ancestors are
hidden. Its independent frames remain visible while the shared gate suppresses
the native outer mouse listeners behind them.

All mandatory level requirements use the shared `level_requirement` field,
rendered as the first body line and checked again on execution. This includes
hunts, headhunter bounties, the Horde, both brother quests, dungeon entrances and
the Chaos transition. The line remains present when met and is not repeated in
an unavailable reason. Hunt tooltips retain all 23 original quest descriptions
and their current kill goals, including Unbroken 29 and Centaurs 56. Titles are
left-aligned at full width without the template's centered/scaled spacing.
Tooltips grow upward above the command card. Infinite Struggle describes entry,
party level range, checkpoints and unclaimed-reward loss. Level labels match items:
`|cffff0000Level Requirement: |r` followed by the white level value, even when
the requirement is met. An unavailable reason already in the description is
not repeated or wrapped in a conflicting color. Unavailable action icons use
the same `CommandButtonsDisabled/DIS` textures as item buttons, including when
out of range, while the controls remain hoverable for inspecting requirements.
The five headhunter bounties use their original head-item icons directly, without waiting
for an item to drop or reading an uninitialized item-data icon field.

## Converted interactions

| NPC | Actions |
| --- | --- |
| Scarab Expedition | Scarab ready check; Chaos and level 450 required |
| Chaos portal | Azazoth ready check; living boss and level 360 required |
| Vashj | Naga dungeon ready check |
| Naga treasure chests | Party rewards and next floor; one shared claim per chest |
| Colosseum Director | Colosseum ticket entry and Infinite Struggle |
| Militia | Pre-Chaos Horde quest and Key of Valor reward |
| Angel | Goddesses' Keys quest |
| Evil Shopkeeper's Brother | Shopkeeper bounty, Omega P's Pick, gossip |
| Headhunter | All five head bounties, plus the Devourer hunt |
| Huntsman / Chaos Huntsman | All 23 repeatable hunts, including Eclipse |
| Savior | Training and PvP arena choices |
| Trainers | Selected enemy, previous/next enemy, spawn and exit |
| Boss difficulty selectors | Normal, Hard and Impossible votes |
| Pre-Chaos portal | Enter the gods' arena or confirm the transition to Chaos |
| Chaos Merchant | 3 platinum → 1 crystal; 1 crystal → 500,000 gold |
| Anvil | Upgrade, unsocket and refine |

The Scarab guide is now a Medivh unit instead of a Marketplace. Type-bound NPCs
have their native Sell Items/Sell Units abilities removed after initialization
and on selection. Instance bindings do the same immediately. Existing object
records may remain in the map, but no NPC action uses their item rawcodes.
`ITEM_LOOKUP` now contains only the three key pickups and two currency pickups.

## Adding content

```lua
Require('NPCInteractions')
NPCInteractions.add(FourCC('n02Q'), {
    key = 'example_action', -- stable string, unique within this NPC type
    name = 'Action name',
    level_requirement = 100,
    icon = 'ReplaceableTextures\\CommandButtons\\BTNTalkToMe.blp',
    detail = 'Short explanation or cost.',
    run = function(pid, npc)
        -- Synchronized gameplay. Revalidate any later confirmation separately.
    end,
})
```

`name`, `icon`, `detail`, `level_requirement` and optional `visible` accept
functions of `(pid, npc)`. Put level thresholds in `level_requirement` instead
of embedding them in descriptions or availability strings.
`available` returns a boolean and a reason when unavailable. These callbacks
must be read-only: the local view evaluates them. The default range is 1,000.
`NPCInteractions.bind(unit, actions, range)` overrides type actions for one unit.
All actions retain the card until selection changes; no per-action flag is needed.

Each synchronized selection captures the NPC, hero, definition and a per-player
serial. Clicks send only `serial:revision:action_key`; they never serialize unit
handle IDs or execute gameplay locally. The controller rechecks identity, life,
visibility, range and availability, then consumes the revision before execution.
Reselecting, deselecting or replacing the hero invalidates stale requests. Shared
rewards still need a shared claim guard, as used by Naga chests. Later dialogs
retain their own final-state validation. The Anvil reuses ShopQuote and
ShopTransaction, including authoritative currency checks and existing prices.
An action's optional currency-indexed `cost` is presentation only; the shared
tooltip renders nonzero amounts in a horizontal icon row beneath its title.
Unsocket displays 10 Platinum and 5 Crystals there, while its existing final
SocketServices confirmation owns payment. Pooled price frames collapse for free
actions and page controls without allocating frames during local refreshes.
Basic Chisels remain at faction shops; the Advanced Chisel is a Chaos-only Evil
Shopkeeper offer for 100 Crystals.

## Verification

`test_npc_interactions.lua` exercises the actual controller/view with mocked
natives: replay rejection, range/identity/state checks, player isolation,
instance overrides, all twelve native anchors, twelve-action and paged layouts,
fixed frame allocation, local-only clicks, persistent disabled range/death states,
requirement highlighting, upward tooltip anchors, pooled currency rows and
unchanged-price frame-write suppression, independent NPC/Spell View hide claims,
native-button restoration and focus release.
`test_hunt_presentation.lua` checks all 23 descriptions and live progress text;
`test_headhunter_quests.lua` also checks all five bounty icons.
`test_npc_content.lua` exercises actual currency, Naga chest, trainer and Horde
actions, checks Struggle's entry description and audits the converted modules
for leftover fake-item handlers. `test_socket_workshop_catalog.lua` runs actual
catalog registration, NPC rows, quoting and purchases to verify exactly three
Anvil actions, display-only Unsocket prices, and the Advanced Chisel's Chaos
visibility, price and failed-grant handling at the Evil Shopkeeper.
Existing dungeon, Scarab, headhunter, key-quest, PvP and socket suites use the
new entry points.

`test_npc_hotkey_routing.lua` executes the real central key dispatcher and NPC
routing with separate local clients: all twelve slots, held-key suppression,
modifier/rebinding precedence, binding restoration after deselection and the
same shared routing decisions with local-only requests. The pooled-view test
also covers matching click/keyboard packets, C/V pagination, disabled/modal
guards, hotkey labels and the corrected title alignment/scale.

Native acceptance is still required: check row/tooltip layout, guide art,
selection behavior and suppressed native catalogs; exercise each NPC in both
world phases and simultaneous host/guest clicks, especially a chest claim,
ticket opening, difficulty vote and Anvil transaction.
Check grid shortcuts with chat/edit focus, confirmation dialogs, held keys,
modified/custom bindings, all twelve slots, and repeated C/V page changes.
