# Public-release persistence

The upcoming 1.36 release is public release ID **1**, profile schema **1**, and
character schema **1**. No beta or earlier-map migration is registered. Public
saves use channel 1 and `CoT Nevermore`; development saves use channel 2 and
`CoT Nevermore BETA`. The production build must exclude the development
initializer and commands; see [RBUILD](RELEASE_TASKS.md).

## Files and integrity

Profile and character record files contain `COTN SAVE 1`, a newline, then one
`COT1:` code. The shared parser reads the code from that container; it no longer
reads a blank profile title as save data. Missing files differ from empty,
malformed, oversized and unreadable files. `COTN EMPTY 1` is an explicit empty
record used by verified deletion because FileIO cannot remove files. Records
now live under `history/records`; the older canonical `profile.pld`/`slotN.pld`
paths are only read when no history exists. See the storage layout below.

The codec uses canonical unsigned 32-bit varints and unpadded base64url. Warcraft
represents bit patterns with bit 31 set as **signed** 32-bit integers; validators
accept those raw item/hash words without accepting negative gameplay counts.
The same wire bytes are used on desktop Lua, whose integers are normally 64-bit.
Never use `value <= 0xFFFFFFFF` as a range check: that literal is `-1` in Warcraft.
Use `SaveFormat.word` for raw bitfields and `SaveFormat.integer` for bounded
nonnegative fields. It is
bounded at 8,000 values and 50,000 encoded characters. No decompression, random
seed changes, beta decoding or inferred positional tails are involved. The
envelope contains an exact-player-name SHA-256 identity and HMAC-SHA-256 over
the envelope body. Profiles retain the full SHA-256 of each occupied slot.

The implementation follows [RFC 6234](https://www.rfc-editor.org/rfc/rfc6234)
and is checked against [RFC 4231](https://www.rfc-editor.org/rfc/rfc4231) vectors.
The key is shipped with the map: this protects against damage, accidental mixing
of files and casual edits, **not a hostile modified client**. Offline saves
cannot supply server-authoritative authenticity, prevent deliberate rollback,
or make Warcraft's executable Preload-file mechanism safe for untrusted files.

## Record layout

Every integer record begins with:

`magic, schema, kind, saved_release, created_release, channel, section_count`

Each section is `id, section_version, required_flag, value_count, values...`.
Duplicate IDs, absent required sections, unknown required features, unsupported
versions, invalid values, truncation and trailing data are rejected. Unknown
optional sections are retained when saving or migrating. Optional means the
feature is safe to preserve without interpreting it; gameplay-critical state
must be required.

| Record | Section ID | Contents |
| --- | --- | --- |
| Profile | 1 | Slot count, occupied flags, hardcore/milestone summaries, eight-word SHA-256 fingerprints |
| Profile | 2 | Counted hotkey identity/key pairs, independent of registration order |
| Profile | 3 | Total playtime, earned perk budget, reset availability, counted allocation words |
| Character | 1 | Hero ID, mode, level, three stats, currencies, playtime, Teleport/Reveal levels, backpack appearance |
| Character | 2 | All 26 inventory/backpack/potion slot records, including empty slots |
| Character | 3 | Summon essence, Struggle best/claimed waves, milestone mask, XP into level |
| Character | 4 | Faction identity, six reputation values, six point balances |
| Character | 5 | Unlocked row count and all 36 stash slot records |
| Character | 6 | Stat-allocation model version and all twelve allocation values |

An occupied item is `id, stats, extra, state_count, state..., socket_count`,
followed by each socket's `id, stats, extra, state_count, state...`. Empty slots
contain only zero. Counts and state values are validated, never truncated or
clamped while reading. Item state supports up to sixteen values, with at most
three sockets. Unsaved Colosseum tickets remain intentional empty slots.

Logical item definitions may provide `validate_saved(saved)` for their own state
vector and packed-field constraints. Character catalog validation calls this for
inventory, stash and nested sockets before construction. Socket gems use it to
validate the refined-property lock and attempt count; their existing quality
fields retain rolled values. See [SOCKET_GEMS.md](SOCKET_GEMS.md).

Hero/rawcode indexes, logical item IDs, perk bit indexes, cosmetic indexes and
section IDs are permanent public identifiers. Hotkey identities are derived
from their registered names; retain those names or migrate their IDs explicitly.

## Loading and errors

Profile validation completes before input registrations or profile installation.
Character validation completes before gameplay construction. The item/logical
catalogs and cosmetics initialize before startup loading. Items are staged before
creating a hero; failed reconstruction removes the staging items instead of
silently dropping missing items or sockets.

- A missing profile offers a normal first-profile start. Invalid profiles block
  character loading and explain the fault and matching-backup recovery.
- A bad, missing or unsupported character stays visible and occupies its slot.
  Its tooltip explains why it cannot load; it cannot be silently overwritten.
- Other valid characters remain usable. Authenticated per-slot milestone
  summaries preserve earned profile perks when one character is unavailable.
  Explicitly deleting that slot removes its contribution.
- Current characters show their saved version. Older public records show
  **Outdated** and require **Back up and migrate** confirmation before loading.
  Their original creation version is retained. Newer releases are rejected with
  an instruction to use the matching/newer map.
- Transfers are chunked, bounded, replay-guarded and time out. Local read failures
  and oversized files send explicit results rather than leaving startup waiting.

## Verified writes and recovery

Warcraft's Preloader can return cached script contents after a file is
overwritten. Reading the original for backup and then calling the former
`SaveAsserted` could therefore reject a valid first save as an old-file
mismatch. This behavior is also documented by the
[FileIO author](https://www.hiveworkshop.com/threads/fileio-lua-optimized.347049/).

FileIO now verifies a new scratch filename after first checking that missing-file
reads are not cached. Saving uses **immutable** files, so it does not depend on
refreshing an already loaded script. `SaveAsserted` refuses any existing or
previously read filename, even when its expected contents match. Development
logs report `FILE_IO read_mode=immutable` and `SAVE_IO` generation commits or
verification mismatch paths/lengths, without character payloads. Scratch probes
live under `CustomMapData/CoTFileIO`.

Normal saves, migrations and deletions use `SaveStorage`. Each player folder
contains a `history` directory:

- `records/<unique-transaction>-<slot>.pld` stores an immutable profile (slot 0)
  or character. Only changed records are written; untouched records are reused.
- `commitN.pld` contains the complete set of record references, their SHA-256
  fingerprints, the owner, map channel and generation number. The manifest is
  authenticated and strictly bounded. As with the save codec, client-side
  authentication detects corruption; it cannot secure a modified client.
- Generations are consecutive. Startup finds the newest marker with exponential
  and binary search, then validates it. An invalid newest commit stops loading;
  it never silently falls back to an older character. A missing/damaged character
  record remains unavailable while other valid characters can still be used.

A transaction first copies the previous complete generation to a unique
`BACKUP/<player>/<transaction>/` folder and verifies every copied file. Journal
backups include their own `history/commit1.pld` and independent record copies;
references never point outside the backup folder. Damaged/missing records retain
their original expected hashes, so copying a damaged slot cannot disguise it as
valid. Before the first journal save, original canonical profile/slot files are
backed up as-is. They are never overwritten. This storage layout does not add a
beta save converter: normal format/channel validation still rejects beta data.

New character/profile records are written and verified on their first reads.
The commit marker is written and verified **last**, publishing them together.
Earlier files are never rewritten for verification or rollback. A failed record
write leaves the previous commit active and permits a retry with new filenames.
A failed commit verification or uncertain timeout locks saving for that session;
a partial newest marker is reported as damaged after restart. Uncommitted orphan
records are ignored. Explicitly starting a new profile can append a new complete
generation beyond a damaged commit without removing the damaged originals.

The local disk result is synchronized with its player and transaction ID. Only
its matching ACK changes cached codes, fingerprints, deletion/migration state or
displays success. Pending saves prevent conflicting profile replacement, loading,
repicking and concurrent writes. Failed normal saves do not start the Hardcore
cooldown; failed autosaves retry after 30 seconds when recovery is not uncertain.

For recovery, close Warcraft and replace the **whole player folder** with the
contents of one matching backup transaction folder. Do not merge it with newer
history or mix individual characters from another generation. Restart Warcraft
after restoring files so its script cache cannot retain the replaced contents.
Backups preserve damaged originals as evidence; they are not automatic repair.

`test_file_io` executes actual generated preload Lua, cryptography, journal and
storage with four cached/uncached reader models. It covers old beta originals,
repeated saves, same-client module reload and commit failures. Storage/manifest
suites cover portable backup restoration, partial writes, per-character and
manifest corruption, explicit profile replacement, remote-client isolation,
matching ACKs, timeouts and logarithmic discovery through the generation limit.
Native acceptance still requires an initial save, a changed second save,
restart/reload and simultaneous host/guest saves on the supported client.

## Adding a saved feature after release

1. Increment `SAVE_RELEASE`, set its display name, and append the historical name
   to `SaveFormat.releases`. Never change released IDs or the stable namespace.
2. Assign a new section ID, or explicitly revise an existing section. Add its
   writer and complete semantic validation in the character/profile DTO. Keep
   unrelated sections independent. Do not append an uncounted positional tail.
3. For a required feature or changed interpretation, increment the applicable
   schema and register `SaveFormat.registerMigration(kind, old_schema, convert)`.
   The converter receives a private record, supplies explicit defaults/converts
   sections, increments its schema by exactly one, and retains release history.
   Keep all prior converters so release 1 can progress through every step.
4. Keep converters deterministic and free of natives, disk access, RNG and
   gameplay changes. Migration happens in memory for validation/preview; disk
   replacement and gameplay load still require confirmation and a verified
   transaction. Never register a beta converter.
5. Add frozen previous-public-version fixtures, full-state expectations,
   multi-step migration, cancel/failure/backup cases and current-format round
   trips. Test that invalid/unsupported input does not partly apply state.
6. Run the live acceptance matrix in [RELEASE_TASKS.md](RELEASE_TASKS.md) in a
   fresh Warcraft session and with a guest. Offline tests do not establish native
   disk limits, rendering or multiplayer behavior.

The host suites cover integrity vectors and fuzzing, record/section validation,
sparse/socket/charge/flask DTOs, stable hotkeys, future migrations, browser
consent/status, startup disk containers, staged reconstruction and verified
storage failure handling. The manual [inventory fixture](INVENTORY_SAVE_TEST.md)
remains the native save/load acceptance route.

## Number-layout regression checks

Run `tools/check_persistence_runtimes.py --lua32 <lua32.exe> --lua64 <lua64.exe>`
from the repository root. The runner verifies both integer and float layouts
before running twelve persistence suites on each, and writes scratch logs under
`output/persistence-number-runtimes/`. It supports the LuaLS executable as the
desktop script runner. Desktop-only checks cannot detect Warcraft's signed-word
and single-precision differences.

The verified Warcraft-layout interpreter was built from the official
[Lua 5.3.6 archive](https://www.lua.org/ftp/lua-5.3.6.tar.gz), with SHA-256
`fc5fd69bb8736323f026672b1b7235da613d7177e72558893a0bdcd320466d60`.
Compile `src/*.c` except `luac.c`, passing `-DLUA_32BITS`; the local MinGW command
also uses `-O2 -lm`. Keep its sources and executable in ignored scratch storage,
not the map. The numeric configuration is described in the
[official Lua manual](https://www.lua.org/manual/5.3/manual.html#2.1).
