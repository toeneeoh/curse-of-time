# Spell effects, inspection and Forgotten One — November 12, 2026

Effect playback is handled per model. The source does not replace the native
AddSpecialEffect or DestroyEffect functions with a global Stand/Death policy.
The existing immediate-destruction pattern for appropriate one-shot models
remains valid; the fixes here target the named models' actual sequences.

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

The initial fix moved Spell View's SIMPLEFRAME parent out of CommandBarFrame.
The owner still reported no enemy spells: the remaining Update guard returned
before reading the selection whenever any native command-button flag was
visible. The prior mock tied that flag to ancestor visibility and missed this
case. Reparenting alone was insufficient; visible native outer listeners could
also intercept hover over an otherwise drawn inspection button.

Selection and control now determine card ownership. Enemy and unshared allied
combat units show Spell View; owned/shared-control units, NPC actions, registered
shops and native Sell Items/Sell Units merchants retain their own interfaces.
There is no native-button visibility veto. A shared NativeCommandCard module
owns the single gate around CommandBarFrame. NPC cards and Spell View each
release only their own hide claim, keeping native outer mouse listeners hidden
while either overlay is active. Inspection's simple frames stay under ConsoleUI,
and its regular frames stay under GameUI, outside that gate.

`test_runtime_spell_view.lua` keeps all native command flags true independently
of ancestor visibility. It runs native ability enumeration, runtime bindings,
hover/cooldown updates, NPC-to-enemy switching, ownership/shared-control changes,
merchant selection and deselection. `test_npc_interactions.lua` also loads the
real gate and tests both interleavings of NPC/Spell View claims. This is host
regression evidence; native rendering and input still require in-game acceptance.

## Oblivion Guard Meteor

The two-second destruction delay in Meteor predates these recent fixes:
`058961e3`, March 21, 2026. The legacy SD InfernalBirth model has only Birth
(23000–26133 ms), with its thunderclap impact event at 24000 ms. It has no Stand
or Death sequence. Meteor now explicitly plays Birth at `1 / 0.9` speed, so the
model's one-second impact lands with the unchanged 0.9-second damage/teleport
callback. Destruction occurs after three seconds, covering the approximately
2.82-second scaled Birth. Damage, stun, area, scale, facing and movement timing
remain unchanged. `test_oblivion_meteor.lua` executes the actual callbacks,
including delayed cleanup and exactly one impact. This is model-specific Birth
playback, not an application of the Spin/Thunderclap Stand fix.

## Forgotten One

Investigation closed at the owner's request on November 12, 2026.
