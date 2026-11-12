# Spell effects, inspection and Forgotten One — November 12, 2026

## Blade Spin and Blood Leap

The imported `war3mapImported/Ephemeral Slash Jade.mdx` is present in the
editable map, as is its `Textures/Flare.blp` dependency. Its sole sequence is
non-looping Stand, from 1000 to 2000 ms. The old code selected half speed and
immediately called DestroyEffect, without explicitly playing Stand. There is
no Death animation to use as a destruction burst.

Spin now explicitly plays Stand at 0.5 speed and schedules destruction after
two seconds. Both directional effects keep their scale, height and facing;
damage, target counting and timing are unchanged.

The legacy SD reference for `ThunderClapCaster.mdx` has a 90700–92000 ms Stand
and an unused `nothing` interval, with no Death sequence. Blood Leap used the
same immediate-destruction pattern. It now explicitly plays Stand at normal
speed and cleans up after 1.4 seconds. The real landing and interrupted-leap
callbacks are exercised by `test_assassin_combo.lua`, including impact damage,
radius, movement restoration and delayed effect disposal. The reference model
is evidence about its animation layout, not an in-game rendering capture.

## Spell View

Spell View's SIMPLEFRAME parent preferred `CommandBarFrame`. NPCInteractionView
now reparents that native bar beneath its visibility gate; the engine can also
hide the bar for inspected enemies. Showing a child inspection frame cannot
override a hidden ancestor.

Spell View's simple frames now use ConsoleUI directly. They retain their native
command-slot anchors and their own visibility rules: NPC actions and visible
native command buttons still take priority, while the normal inspection overlay
uses its independent GameUI parent. `test_runtime_spell_view.lua` models parent
visibility and verifies NPC-to-enemy restoration and enemy tooltip hovering
while the native command bar is hidden. Native UI acceptance remains necessary.

## Forgotten One (`n08M`): unresolved renderer observation

The owner confirms two shadows in Classic/SD, persisting while idle. The current
editable map's object records show:

| Source | Setting |
| --- | --- |
| `war3map.w3u` | Custom `n08M` derives from `nfor` (Faceless One); no extra shadow fields |
| `war3mapSkin.w3u` | Model `Units\Creeps\ForgottenOne\ForgottenOne.mdl`, scale 0.9 |
| Skin shadow dimensions | Width 425, height 425, offsets X/Y 210 |
| Inherited legacy SD UnitUI | `unitShadow=Shadow`, no building shadow |

There is no map-local ForgottenOne model override. The overworld spawn path
creates one `n08M` directly and does not change its skin. No Lua code explicitly
adds a second shadow for this unit. Its A0AJ ability can summon tentacles, but
that is not evidence that a second idle shadow belongs to one.

The legacy SD ForgottenOne reference contains two textured geosets, no separate
shadow texture/geoset identified by this inspection, one sound event object,
and four particle emitters. Their visibility tracks are zero throughout Stand:
two are Birth-only and two Death-only. Those particles cannot explain a
persistent idle shadow. The unshaded geoset maps to the eye area of the texture;
it is not evidence of a baked shadow. The earlier possibility of a model/dust
shadow has therefore not been confirmed.

The available CASC reader could not open the installed 3.0.1 client storage
(zero storage handle / file-not-found). Its initial wrappers also interpret
native boolean returns incorrectly, so a successful PowerShell exit alone is
not evidence that installed assets were read. Binary findings above use the
available legacy SD MPQs, not the current client's model. Scratch references
and decoded texture are under ignored `output/spell-shadow-audit/`.

Do not remove the unit's only configured shadow or alter its model on this
evidence. A native visual comparison is still needed: capture idle `n08M`
beside stock `nfgo` (Forgotten One) on the same dry ground in SD, with neither
selected. The existing development command `-ally <rawcode>` can create both
without another object-editor entry. If stock `nfgo` also doubles, isolate the
client/model/render settings; if only `n08M` doubles, compare custom shadow/skin
initialization. A screenshot identifying the two shapes is needed to choose
that next step reliably.
