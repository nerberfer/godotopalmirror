# Combo beat: handoff notes

How the combat music works today, where everything lives, and what was tried. Written Dec 18 2026
for whoever picks this up next. The code's own header (`scripts/Audio/combo_groove.gd`) is the
reference for details; this file is the map.

It is still a trial. `Game.combo_groove` turns it off (F1, Player tab, Music: "Ambience only"), and the old
sounds come back: the floor's ambience loop and the climbing combo ticks.

## The idea

The music bed has no drums. The player's melee string adds them: the longer the string, the more
instruments. Around that sit fight layers that follow how hot the fight is, so the music builds
across a fight instead of per string (Drayton asked for this after looking at Doom 2016).

## Files

| What | Where |
|---|---|
| All the logic | `scripts/Audio/combo_groove.gd` (`ComboGroove`, reached as `Sfx.groove`) |
| Music players, ducking, enemy-cue dips | `scripts/Audio/sfx.gd` (`play_ambience`, `_start_fight`, `fight_levels`, `bed_lift`, `_duck`, `_cue_dip`) |
| Where the combo calls in | `scripts/Player/melee_combo.gd`: `Sfx.groove.tick(...)` at each click cue, and `Sfx.groove.primed` / `alive` set every physics frame |
| Enemy cue dip | `scripts/Enemies/abilities/enemy_ability.gd` (`play_cue`) |
| Toggle | `Game.combo_groove`, Music row in `scripts/UI/sandbox_ui.gd` |
| Music bed and fight layers | `audio/music/dungeon_bed.ogg`, `fight_low.ogg`, `fight_high.ogg` |
| Drum and instrument samples | `audio/sfx/combat/groove_*.wav` (`groove_crash` is unused) |
| Generator for all of the above | `tools/audio/make_groove.py` |
| Test | `tools/qa/groove_test.gd` |

## How it works

**The bed.** `dungeon_bed.ogg`: G Phrygian, a drone, slow chords, a sparse melody, 87 s, loops
without a seam. It replaces the floor's ambience loop while the trial is on. It plays on the
Ambience bus, so the player's ambience slider is its volume. `CHORDS` in `combo_groove.gd` is the
bed's chord table by playback time; the bass, pluck and stab read it to stay in harmony. If the bed
is regenerated with different chords, update that table.

**Ticks.** A tick is the click moment of a swing that can chain. `MeleeCombo` calls
`tick(n, encore, beat, vol)` with the tick's place in the string. Ticks do three things: raise the
rung (how many instruments play), add heat, and nudge the clock.

**The ladder** (`*_FROM` constants; rung = the tick's place in the string plus rungs kept from the
last string):

| Rung | Adds |
|---|---|
| 1 | kick on the beat |
| 2 | bass on the bed's chord, off-beat hats |
| 3 | snare on every other beat |
| 4 | faster hats |
| 5 | pluck on the off-beat |
| 6 | two-tom pickup into the beat |
| 7 | pluck arpeggio |
| 8 | held root-and-fifth stab |

The first two ticks of a fresh string also play a pitched ding in the bed's scale (`TICK_UNTIL`);
an Encore-able finisher plays its "ba-ding".

**The clock.** Drums are not fired by swings. A clock (`_beat`, `_t`) runs at the string's
measured pace and plays kick, bass, snare and stab on its downbeats (`_downbeat`, `_strike`) and
the hats, plucks and toms on eighths (`_eighth`). Each tick pulls the clock `NUDGE` 40% of the way
toward itself, at most a quarter beat (`PULL_MAX`), eased in by running up to 12% fast or slow
(`SLEW`), and moves the tempo halfway to the measured pace (`TEMPO_FOLLOW`). The clock restarts
hard on a hit only when nothing would be disturbed: no clock running, a string starting over the
idle groove, or the second hit of a string that had no pace yet (`_guess`).

**Pace.** The moveset's "beat" is shorter than real chained swings, so the pace is the median gap
between ticks (`_gaps`, `_pace`), carried from string to string. A gap counts only within
`PACE_LO`..`PACE_HI` of the pace. Measured with the timed bot: sickle 1.06 s, spear 1.32,
hatchet 1.37, pick 1.50, mace 1.64.

**Live, idle, stopped.** A string is live while ticks keep coming (`LIVE_FOR` 1.5 beats), a swing
is playing, or a move is primed (`alive`, `primed`, set by `MeleeCombo`). When it ends in a fight
the clock keeps going as an idle groove: hats and a soft bass pulse, no kick or snare. The next
timed hit takes the beat back. After `IDLE_MAX` 12 s, or when the fight ends, it winds down with
two toms and fading hats. `stop()` clears everything; `Sfx` calls it on the main menu and on each
new floor.

**Kept rungs.** A new string within `KEEP_SOON` 2.5 beats of the last tick carries on climbing.
A longer pause (while idle, or within `KEEP_TIME` 6 s) costs `KEEP_DROP` 1 rung.

**Fight layers.** `fight_low` fades in while any enemy has noticed the player (not in
`EnemyWander`; the dummy doesn't count) or a string is going. `fight_high` follows heat: ticks add
`HEAT_TICK`, it cools over time, and a crowd of three or more keeps a floor under it. Both loops
are as long as the bed and start with it, silent, so they are always in its harmony.

**Fast weapons.** Quarter-beat layers (fast hats, arpeggio, idle in-between hats) only play while
a quarter beat is at least `QUARTER_MIN` 0.3 s. Today that drops them on the sickle only.

**Mix.** The bed lifts `FIGHT_LIFT` in a fight and `BED_LIFT` during a string. Every other sound
dips `DUCK_DB` for the whole fight. Enemy cues (`audio/sfx/enemy/` except hurt and death) never
dip; the music dips under them instead (`CUE_DIP`, `CUE_DIP_GROOVE`, up to `CUE_DIP_MAX` 2 s).
The master bus has a limiter at -0.5 dB.

## Regenerating audio

```
python3 tools/audio/make_groove.py audio/sfx/combat audio/music          # everything
python3 tools/audio/make_groove.py audio/sfx/combat audio/music layers   # pluck, tom, stab only
python3 tools/audio/make_groove.py audio/sfx/combat audio/music fight    # fight layers only
```

Music comes out as `.wav`. Convert to ogg and delete the wav:
`ffmpeg -i x.wav -c:a libvorbis -q:a 5 x.ogg`. Then follow the import rules in `CLAUDE.md`
(commit the `.import` files as Godot 4.8 writes them, open the real editor once, check
`git status` is clean).

## Testing

- `godot --headless --path . -s tools/qa/groove_test.gd` runs the timed and mixed bots and prints
  every tick and drum sound with its time.
- The bots' strings are short and never Encore, so the higher rungs, the idle groove and the
  clock's behaviour under uneven hits have only been checked with throwaway scripts that call
  `Sfx.groove.tick(...)` directly at scripted times and log `Sfx.played`. There is no permanent
  test for those yet; one would be a good first addition.
- Levels were set from A-weighted measurements of rendered audio, not by ear (Claude can't hear).
  Raw RMS misleads: low sounds measure loud and hear quiet.

## What Drayton has said (so it isn't re-tried)

- First pad (bells, i VI III VII) was "very hopeful and magical"; he wants retro dungeon crawler,
  still ambient. Pitch-sweeping "water drips" read as sci-fi.
- In-key ticks alone "miss the original point of making the combos into a beat over the track".
- Layers must come in early: an average string is 3-5 moves.
- A crash on an Encore-able finisher "breaks up the beat awkwardly". Removed.
- The dings overpowered the rest, so they fade out after the second tick.
- Drums stretched to uneven click gaps "sound bad". Snapping specials to half beats would delay
  them after the click; not taken.
- The music stopping and starting through a fight felt choppy: hence the idle groove. A fixed
  slow pulse in the fight layers was offered and not taken.
- Every swing restarting the beat felt choppy and inconsistent: hence the clock. He chose
  "a clock that follows you" over a fixed clock or snapping each hit's drums to a clock.
- Fast weapons sounded frantic, especially the hats. He chose a density cap over half-time drums
  or softer hats.
- Losing two rungs on every miss was too punishing.
- Music should be clearly audible in combat, but enemy wind-up cues must never be buried.
- Noah suggested VCV Rack for making sounds. Nothing here depends on how the samples are made:
  any tool works if the files keep their names, the bed stays in G Phrygian (or `KEY`, `SCALE`,
  `BASS_ROOT` and `CHORDS` are updated), and the fight layers stay the bed's length.

## Open and untested

- Only checked by measurement and scripted ticks; the feel under the new clock has had one
  playtest round at most. `NUDGE`, `SLEW` and `LIVE_FOR` are first guesses.
- Spear and hatchet sit just above the fast-weapon cap (quarters of about 0.33 s).
- No per-floor music: one bed for every theme.
- Arcanist spell casts and grapples don't tick, so they don't feed the beat.
- `groove_crash.wav` is unused and could be deleted.

Demos from along the way (outside the repo): `/mnt/project-files/combat-music/`.
