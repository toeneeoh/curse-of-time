# Crescent Moon waypoint

Supplied by the owner in `B:/wc3assets/crescent moon circle.zip`, October 29, 2026.
The archive contains `vfx_patchouli_quietmoon2a.mdx` and three custom BLP textures.
The originals here are byte-for-byte copies. No author or license text was
included in the archive.

`tools/update_waypoint_assets.js` installs a derived
`war3mapImported/CrescentMoonWaypoint.mdx` and the three textures at the exact
paths referenced by the model. The seven other referenced textures are stock
Warcraft assets, verified in the game archives; `Textures/Flare.blp` is also
already imported by this map.

Both Stand and Death animation bounds were empty. The derived model fills only
those empty bounds from the authored model extent. Geometry, materials,
animation timing, looping, particles and texture paths remain unchanged.

The `nWPT` unit uses this model at 0.8 scale. The shared unit is used by town and
all three faction waypoints. Models spawn at the centers of the four
`Waypoint ...` editor regions. Walking into/out of those rectangles opens/closes
travel. Move or resize them using the Region Palette, retaining their names.

Install assets before applying the regenerated native layout patch:

```powershell
node cotlua/tools/update_waypoint_assets.js <editable-map-directory>
node cotlua/tools/apply_overworld_layout.js <editable-map-directory>
```
