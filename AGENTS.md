# Repository workflow

- Commit completed changes regularly in coherent groups, especially before more
  than 50 outstanding files accumulate. Run the checks relevant to each change.
- Keep progress reports focused on completed work, findings, and material limits.
  Once the owner has established a constraint, follow it without repeatedly
  announcing what is being omitted.
- The owner packages beta maps. Work on sources and editable assets unless a
  build or packaging step is explicitly requested.
- Keep release notes in the changelog and durable maintenance instructions in
  the existing docs. Use commits or task reports for one-off investigations.
- Prefer in-game verification for Warcraft UI, input, visuals and multiplayer.
  Keep standalone tests focused on regressions they can catch reliably.

# Map terrain and scenery

- Terrain textures pack different surfaces into variation slots. Treat the
  texture index and variation selector as inseparable; do not paint by rawcode
  or randomize variations without a verified atlas mapping.
- Preserve Xallarath's visible doodad placements, models, rotation and scale.
  Repairs there are limited to pathing and invisible height-simulation objects.
- Doodad geometry uses object default scale (`ddes`) multiplied by placed XYZ
  scale. Include posed model transforms and authored fixed-rotation settings.
- Height/pathing diagrams do not validate in-game textures or scenery visuals.
