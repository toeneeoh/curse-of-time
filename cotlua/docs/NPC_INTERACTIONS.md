# NPC interactions

NPC quests, entrances and services use `NPCInteractions`, with a single pooled
`NPCInteractionView`. Selecting a nearby NPC shows custom icon buttons anchored
to the twelve native command-card slots. Names, requirements and costs appear
in hover tooltips. Eleven actions fit on one card, with Close in the final slot.
Larger lists use nine action slots plus Previous, Next and Close. Escape also
closes the card. Opening a service dialog or dungeon ready check dismisses it
automatically. Ordinary merchandise shops still open directly.

The card hides when the hero leaves interaction range and returns on re-entry
while that NPC remains selected. It uses the controller's explicit range checks;
the frames do not inherit native shop purchase behavior. A visibility wrapper
gates the entire named `CommandBarFrame` while the custom card is visible, then
restores it on close, range loss or selection changes. Reforged's origin buttons
sit inside outer `CommandButton_N` mouse listeners; hiding just the inner buttons
leaves those listeners intercepting hover and clicks. The native hierarchy stays
intact inside the gated bar. See the author's [frame hierarchy notes](https://www.hiveworkshop.com/threads/ui-originframes.316034/page-3).
Spell View excludes these NPCs so its inspection overlay cannot cover their actions.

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
| Anvil | Upgrade, Basic/Advanced Chisels, unsocket and refine |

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
    icon = 'ReplaceableTextures\\CommandButtons\\BTNTalkToMe.blp',
    detail = 'Short explanation or cost.',
    available = function(pid, npc)
        return GetHeroLevel(Hero[pid]) >= 100, 'Requires level 100.'
    end,
    run = function(pid, npc)
        -- Synchronized gameplay. Revalidate any later confirmation separately.
    end,
})
```

`name`, `icon`, `detail` and optional `visible` accept functions of `(pid, npc)`.
`available` returns a boolean and a reason when unavailable. These callbacks
must be read-only: the local view evaluates them. The default range is 1,000.
`NPCInteractions.bind(unit, actions, range)` overrides type actions for one unit.
Set `keep_open = true` for repeatable controls or progress enquiries.

Each synchronized selection captures the NPC, hero, definition and a per-player
serial. Clicks send only `serial:revision:action_key`; they never serialize unit
handle IDs or execute gameplay locally. The controller rechecks identity, life,
visibility, range and availability, then consumes the revision before execution.
Reselecting, closing or replacing the hero invalidates stale requests. Shared
rewards still need a shared claim guard, as used by Naga chests. Later dialogs
retain their own final-state validation. The Anvil reuses ShopQuote and
ShopTransaction, including authoritative currency checks and existing prices.

## Verification

`test_npc_interactions.lua` exercises the actual controller/view with mocked
natives: replay rejection, range/identity/state checks, player isolation,
instance overrides, all twelve native anchors, eleven-action and paged layouts,
fixed frame allocation, local-only clicks, range visibility, native-button
restoration, focus release, selection changes and Close/Escape behavior.
`test_npc_content.lua` exercises actual currency, Naga chest, trainer and Horde
actions and audits the converted modules for leftover fake-item handlers.
Existing dungeon, Scarab, headhunter, key-quest, PvP and socket suites use the
new entry points.

Native acceptance is still required: check row/tooltip layout, guide art,
selection behavior and suppressed native catalogs; exercise each NPC in both
world phases and simultaneous host/guest clicks, especially a chest claim,
ticket opening, difficulty vote and Anvil transaction.
