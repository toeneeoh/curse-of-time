# Impossible respawns

Impossible is the third choice on a defeated boss's difficulty selector.
Nearby players vote; abstentions do not block a choice, and a three-way split
keeps the current difficulty until a strict majority agrees.

Compared with Normal, Impossible has four times health, Strength and base
attack damage, plus a four-times magic damage multiplier. This doubles Hard
again. Impossible then empowers skills deterministically:

- Scripted and attributed native spell damage gains another 50%, including
  physical and pure skills. Basic attacks and already-scaled damage are excluded.
- Scripted cooldowns and AI/post-cast spacing are 25% shorter, including
  hardcoded/shared cooldowns and utility spells without a native cooldown.
- Native and scripted buff/debuff durations are 50% longer, before target
  Status Resistance. Telegraphed warning times are preserved.
- Existing native abilities gain one level when another level exists. The
  Slaughter Queen's two-level abilities are clamped to their real level range.
- Holy Light has stronger healing and shorter native cooldowns; Dragoon evasion
  rises to 75%, and Hellfire Magi's resistance passive rises from 30% to 45%.

Rewards use difficulty 3: three equipment rolls, triple crystals/XP and the
existing gold formula. Respawn time remains Hard's 7.5 minutes (non-hero bosses
retain their existing shorter base timer).

`BossDifficulty.startCooldown` is the common entry point for scripted boss
cooldowns. New boss skills should use it or `CastSpell` so difficulty tuning
cannot be bypassed by a literal cooldown. The offline regression executes
actual tuning, nearby voting, native-level limits and the damage pipeline's
attribution/scaling guards; live multiplayer encounter testing remains needed.
