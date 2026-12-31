extends Node
## Sound effects and ambience (autoload "Sfx").
##
##   Sfx.play("jump")                      2D, for the player's own sounds
##   Sfx.play_at("hit_flesh", world_pos)   3D, placed in the dungeon (falls off, pans)
##   Sfx.play_ambience("sandstone")        the floor's ambience loop (crossfades)
##
## The sounds come from the Opal Mirror Sound Forge: export the library there and unzip it
## over audio/ (res://audio/sfx/<category>/<name>.wav). The ambience loops are kept as OGG
## (smaller; converted from the Forge's WAVs). A couple of sounds the Forge doesn't have
## yet are built by tools/sfx_synth.py into assets/audio/sfx.
##
## Each name below lists its files: a play picks one (never the same twice in a row, so
## two files alternate) and nudges its pitch. Files peak at -3 dBFS, so the dB column is
## the mix.
##
## Buses (made here): Master <- SFX (dungeon reverb), Master <- Ambience.
## Settings: "volume" drives Master, "ambience_volume" the Ambience bus.

const F := "res://audio/sfx/"
const L := "res://assets/audio/sfx/"

## name: [files, volume dB, pitch jitter (+/- fraction)]
const SOUNDS := {
	# --- melee ---
	"whoosh_light": [[F + "combat/swing_light.wav"], -3.0, 0.07],
	"whoosh_heavy": [[F + "combat/swing_heavy.wav"], -2.0, 0.05],
	"whoosh_thrust": [[F + "combat/thrust.wav"], -3.0, 0.07],
	"hit_flesh": [[F + "combat/hit_flesh.wav"], -1.0, 0.07],
	"hit_crystal": [[F + "combat/hit_crystal.wav"], -1.0, 0.07],
	"hit_stone": [[F + "combat/hit_stone.wav"], -1.0, 0.07],
	"crit_hit": [[F + "combat/crit_hit.wav"], -3.0, 0.04],
	"glance": [[F + "combat/hit_stone.wav"], -2.0, 0.08],
	"glance_thunk": [[F + "combat/glance_thunk.wav"], 1.0, 0.06],   # a Glance hit: the blade bounces off (make_combo_sfx.py)
	"spatter": [[L + "spatter_1.wav", L + "spatter_2.wav", L + "spatter_3.wav"], -10.0, 0.1],
	"block": [[F + "combat/block.wav"], -2.0, 0.05],
	"perfect_block": [[F + "combat/perfect_block.wav"], 0.0, 0.03],
	# pitched wood taps at the click moment, a Shepard climb: each step a half step up, the 12th
	# wrapping to the 1st unheard (tools/audio/make_combo_sfx.py; MeleeCombo._tick_n)
	"combo_tick_0": [[F + "combat/combo_tick_0.wav"], -12.0, 0.0],
	"combo_tick_1": [[F + "combat/combo_tick_1.wav"], -12.0, 0.0],
	"combo_tick_2": [[F + "combat/combo_tick_2.wav"], -12.0, 0.0],
	"combo_tick_3": [[F + "combat/combo_tick_3.wav"], -12.0, 0.0],
	"combo_tick_4": [[F + "combat/combo_tick_4.wav"], -12.0, 0.0],
	"combo_tick_5": [[F + "combat/combo_tick_5.wav"], -12.0, 0.0],
	"combo_tick_6": [[F + "combat/combo_tick_6.wav"], -12.0, 0.0],
	"combo_tick_7": [[F + "combat/combo_tick_7.wav"], -12.0, 0.0],
	"combo_tick_8": [[F + "combat/combo_tick_8.wav"], -12.0, 0.0],
	"combo_tick_9": [[F + "combat/combo_tick_9.wav"], -12.0, 0.0],
	"combo_tick_10": [[F + "combat/combo_tick_10.wav"], -12.0, 0.0],
	"combo_tick_11": [[F + "combat/combo_tick_11.wav"], -12.0, 0.0],
	"kill_ready": [[F + "combat/kill_ready.wav"], -9.0, 0.03],     # your next hit kills it (make_kill_sfx.py)
	"kill_finish": [[F + "combat/kill_finish.wav"], -2.0, 0.03],   # ...and that hit landing (KillBurst)
	"combo_encore_0": [[F + "combat/combo_encore_0.wav"], -11.0, 0.0],  # a timed finisher: "ba-ding" on the climb's note
	"combo_encore_1": [[F + "combat/combo_encore_1.wav"], -11.0, 0.0],
	"combo_encore_2": [[F + "combat/combo_encore_2.wav"], -11.0, 0.0],
	"combo_encore_3": [[F + "combat/combo_encore_3.wav"], -11.0, 0.0],
	"combo_encore_4": [[F + "combat/combo_encore_4.wav"], -11.0, 0.0],
	"combo_encore_5": [[F + "combat/combo_encore_5.wav"], -11.0, 0.0],
	"combo_encore_6": [[F + "combat/combo_encore_6.wav"], -11.0, 0.0],
	"combo_encore_7": [[F + "combat/combo_encore_7.wav"], -11.0, 0.0],
	"combo_encore_8": [[F + "combat/combo_encore_8.wav"], -11.0, 0.0],
	"combo_encore_9": [[F + "combat/combo_encore_9.wav"], -11.0, 0.0],
	"combo_encore_10": [[F + "combat/combo_encore_10.wav"], -11.0, 0.0],
	"combo_encore_11": [[F + "combat/combo_encore_11.wav"], -11.0, 0.0],
	# the combo beat (ComboGroove): drums a string plays over the music bed. Balanced by measured
	# loudness (A-weighted, loudest 100 ms; Drayton, Dec 18 2026: the bass was by far the most
	# noticeable part, at 7-15 dB over the rest): kick, snare, bass and crash now land within
	# 2 dB of each other, a little over the tick, the hats 5 dB under. Then all up 4-6 dB (the kick
	# 2: it is near full scale already) once the dings went: swings and hits, 13-17 dB louder,
	# drowned the instruments (Drayton)
	"groove_kick": [[F + "combat/groove_kick.wav"], -1.0, 0.0],
	"groove_snare": [[F + "combat/groove_snare.wav"], -6.0, 0.0],
	"groove_hat": [[F + "combat/groove_hat.wav"], -6.0, 0.0],
	"groove_crash": [[F + "combat/groove_crash.wav"], -15.0, 0.0],
	"groove_bass": [[F + "combat/groove_bass.wav"], -10.0, 0.0],
	"groove_pluck": [[F + "combat/groove_pluck.wav"], -17.0, 0.0],   # long-string layers, a few dB under the drums
	"groove_tom": [[F + "combat/groove_tom.wav"], -6.0, 0.0],
	"groove_stab": [[F + "combat/groove_stab.wav"], -15.0, 0.0],
	"combo_on_beat": [[F + "combat/combo_on_beat.wav"], -10.0, 0.0],  # padded knock: a timed click or a move on the beat
	"combo_miss": [[F + "combat/combo_miss.wav"], -5.0, 0.04],       # a mistimed click
	"flawless": [[F + "combat/flawless.wav"], -13.0, 0.0],             # a Flawless hit's own note (Sfx.flawless)
	"combo_heart": [[F + "combat/combo_heart.wav"], -4.0, 0.0],      # the combo timer's last seconds
	"combo_over": [[F + "combat/combo_over.wav"], -9.0, 0.0],        # a combo of 3 or more was lost: a soft falling note
	"guard_break": [[F + "combat/guard_break.wav"], 0.0, 0.03],
	"shield_bash": [[F + "combat/shield_bash.wav"], -1.0, 0.05],
	"reflect": [[F + "combat/reflect.wav"], -1.0, 0.04],
	"ward_shatter": [[F + "combat/ward_shatter.wav"], -1.0, 0.04],
	"grapple_fire": [[F + "combat/grapple_fire.wav"], -4.0, 0.05],
	"grapple_hit": [[F + "combat/grapple_hit.wav"], -3.0, 0.05],
	"grapple_zip": [[F + "combat/grapple_zip.wav"], -4.0, 0.04],
	# --- movement ---
	"footstep": [[F + "movement/footstep_stone.wav", F + "movement/footstep_stone_alt.wav"], -14.0, 0.06],
	"jump": [[F + "movement/jump.wav"], -9.0, 0.05],
	"air_jump": [[F + "movement/double_jump.wav"], -7.0, 0.05],
	"land_light": [[F + "movement/land_soft.wav"], -8.0, 0.06],
	"land_heavy": [[F + "movement/land_heavy.wav"], -4.0, 0.05],
	"fall_damage": [[F + "movement/fall_damage.wav"], -2.0, 0.04],
	"dash": [[F + "movement/dash.wav"], -7.0, 0.05],
	"air_dash": [[F + "movement/air_dash.wav"], -7.0, 0.05],
	"slide": [[F + "movement/slide.wav"], -8.0, 0.04],
	"wall_jump": [[F + "movement/wall_jump.wav"], -7.0, 0.05],
	"wall_jump_chain": [[F + "movement/wall_jump_chain.wav"], -7.0, 0.05],
	"mantle": [[F + "movement/mantle.wav"], -8.0, 0.05],
	"wall_bonk": [[L + "wall_bonk_1.wav", L + "wall_bonk_2.wav", L + "wall_bonk_3.wav"], -4.0, 0.06],
	"vent_launch": [[F + "movement/vent_launch.wav"], -3.0, 0.04],
	"void_fall": [[F + "movement/void_fall.wav"], -2.0, 0.02],
	"meteor_plunge": [[F + "movement/meteor_plunge.wav"], -3.0, 0.03],
	"meteor_land": [[F + "movement/meteor_slam.wav"], 0.0, 0.03],
	# --- player ---
	"hurt": [[F + "player/hurt.wav"], -3.0, 0.06],
	"death": [[F + "player/death.wav"], 0.0, 0.0],
	"last_stand": [[F + "player/last_stand.wav"], 0.0, 0.0],
	"close_call": [[F + "player/close_call.wav"], -3.0, 0.04],
	"heal": [[F + "player/heal.wav"], -5.0, 0.02],
	# --- spells ---
	"arcane_bolt": [[F + "spells/arcane_bolt.wav"], -4.0, 0.05],
	"firebolt": [[F + "spells/firebolt.wav"], -3.0, 0.05],
	"frost_shards": [[F + "spells/frost_shards.wav"], -3.0, 0.05],
	"chain_spark": [[F + "spells/chain_spark.wav"], -3.0, 0.05],
	"stone_fist": [[F + "spells/stone_fist.wav"], -2.0, 0.04],
	"blink": [[F + "spells/blink.wav"], -3.0, 0.04],
	"ward_cast": [[F + "spells/ward_cast.wav"], -3.0, 0.03],
	# --- enemies ---
	"enemy_hurt": [[F + "enemy/enemy_hurt.wav"], -10.0, 0.1],
	"enemy_death": [[F + "enemy/enemy_death.wav"], -3.0, 0.08],
	"golem_stomp": [[F + "enemy/golem_stomp.wav"], -2.0, 0.05],
	"burrow": [[F + "enemy/burrow.wav"], -4.0, 0.06],
	"spore_puff": [[F + "enemy/spore_puff.wav"], -4.0, 0.06],
	"puffer_swell": [[F + "enemy/puffer_swell.wav"], -1.0, 0.0],   # a dead Spore Puffer swelling to burst (make_enemy_sfx.py)
	# the Sporemother (make_puffer_boss_sfx.py)
	"spore_stick": [[F + "enemy/spore_stick.wav"], -4.0, 0.0],
	"spore_tick": [[F + "enemy/spore_tick.wav"], -5.0, 0.0],
	"spore_overripe": [[F + "enemy/spore_overripe.wav"], 0.0, 0.03],
	"spore_throw": [[F + "enemy/spore_throw.wav"], -2.0, 0.03],
	"spore_swallow": [[F + "enemy/spore_swallow.wav"], -3.0, 0.0],
	"cap_break": [[F + "enemy/cap_break.wav"], -2.0, 0.05],
	"mother_wave_go": [[F + "enemy/mother_wave_go.wav"], 0.0, 0.03],
	"mother_land": [[F + "enemy/mother_land.wav"], 0.0, 0.03],
	"mother_ring": [[F + "enemy/mother_ring.wav"], -2.0, 0.03],
	"mother_sag": [[F + "enemy/mother_sag.wav"], -2.0, 0.0],
	"mother_swell": [[F + "enemy/mother_swell.wav"], 0.0, 0.0],
	"mother_pop": [[F + "enemy/mother_pop.wav"], 0.0, 0.0],
	"mother_fill": [[F + "enemy/mother_fill.wav"], -2.0, 0.0],
	"web_launch": [[F + "enemy/web_launch.wav"], -5.0, 0.06],   # Spore Puffer's web spores leaving the mouth (make_enemy_sfx.py)
	"web_snap": [[F + "enemy/web_snap.wav"], -3.0, 0.08],         # the spore web snapped by a dash, a swing or a wall
	"wisp_bolt": [[F + "enemy/wisp_bolt.wav"], -5.0, 0.08],
	"wisp_shard": [[F + "enemy/wisp_shard.wav"], -5.0, 0.08],      # Crystal Wisp (make_enemy_sfx.py): one Shard volley shard leaving
	"wisp_ring_catch": [[F + "enemy/wisp_ring_catch.wav"], -5.0, 0.04],   # the Ring saw's ring docking
	"wisp_grounded": [[F + "enemy/wisp_grounded.wav"], 1.0, 0.06],   # knocked out of the air by an air strike
	"wisp_blink": [[F + "enemy/wisp_blink.wav"], -5.0, 0.04],      # folding away to blink
	"wisp_glint": [[F + "enemy/wisp_glint.wav"], -10.0, 0.03],     # the glint where it will reappear
	"ring_stop": [[F + "enemy/ring_stop.wav"], 0.0, 0.03],         # the Unbroken Wisp (make_wisp_boss_sfx.py): a ring struck still
	"ring_start": [[F + "enemy/ring_start.wav"], -3.0, 0.03],      # one turning again
	"ring_spent": [[F + "enemy/ring_spent.wav"], -3.0, 0.0],
	"wisp_crash": [[F + "enemy/wisp_crash.wav"], 0.0, 0.0],
	"wisp_rise": [[F + "enemy/wisp_rise.wav"], -2.0, 0.0],
	"vine_lash": [[F + "enemy/vine_lash.wav"], -4.0, 0.06],
	"vine_chomp": [[F + "enemy/vine_chomp.wav"], 0.0, 0.05],      # Vine Lasher's trap biting into the floor (make_enemy_sfx.py)
	# the Sand Sentry (make_enemy_sfx.py): its eye spitting the bolt, the arc let go, stone and throat when hurt, its death
	"sentry_spit": [[F + "enemy/sentry_spit.wav"], -4.0, 0.06],
	"sentry_gaze": [[F + "enemy/sentry_gaze.wav"], -3.0, 0.04],
	"sentry_hurt": [[F + "enemy/sentry_hurt_0.wav", F + "enemy/sentry_hurt_1.wav", F + "enemy/sentry_hurt_2.wav"], -7.0, 0.06],
	"sentry_death": [[F + "enemy/sentry_death.wav"], -3.0, 0.04],
	# the Unblinking Sentry, the sandstone boss (make_sentry_boss_sfx.py): its eyes called, straining, shut, open again
	"eye_call_high": [[F + "enemy/eye_call_high.wav"], -2.0, 0.0],
	"eye_call_mid": [[F + "enemy/eye_call_mid.wav"], -2.0, 0.0],
	"eye_call_low": [[F + "enemy/eye_call_low.wav"], -1.0, 0.0],
	"eye_strain": [[F + "enemy/eye_strain.wav"], -4.0, 0.03],
	"eye_shut": [[F + "enemy/eye_shut.wav"], -1.0, 0.02],
	"eye_open": [[F + "enemy/eye_open.wav"], -3.0, 0.04],
	"sentry_gust": [[F + "enemy/sentry_gust.wav"], 1.0, 0.0],
	"sentry_blinded": [[F + "enemy/sentry_blinded.wav"], 0.0, 0.0],
	"opal_pillar": [[F + "enemy/opal_pillar.wav"], -2.0, 0.06],    # Opalbuster's thrown crystal growing into a pillar (make_enemy_sfx.py)
	"wall_ring": [[F + "enemy/wall_ring.wav"], -3.0, 0.0],        # one of the Opalbuster boss's walls ringing before its beam (make_opal_boss_sfx.py)
	"opal_crash": [[F + "enemy/opal_crash.wav"], 0.0, 0.05],      # the Wrecker charge slamming into a pillar
	# the Opalbuster's body and voice (make_opal_sfx.py; Drayton, Dec 21 2026: the old sounds made it cartoonish)
	"opal_hurt": [[F + "enemy/opal_hurt_0.wav", F + "enemy/opal_hurt_1.wav", F + "enemy/opal_hurt_2.wav"], -6.0, 0.06],
	"opal_death": [[F + "enemy/opal_death.wav"], -3.0, 0.04],
	"opal_growl": [[F + "enemy/opal_growl_0.wav", F + "enemy/opal_growl_1.wav"], -3.0, 0.08],
	"opal_step": [[F + "enemy/opal_step_0.wav", F + "enemy/opal_step_1.wav", F + "enemy/opal_step_2.wav"], -5.0, 0.08],
	"opal_knuckle": [[F + "enemy/opal_knuckle_0.wav", F + "enemy/opal_knuckle_1.wav", F + "enemy/opal_knuckle_2.wav"], -5.0, 0.08],
	# a hit wearing down a Geodeback shell plate, and a stone of it cracking off (PlateShell; make_enemy_sfx.py).
	# Levels A-weighted: hit_stone is ~15 dB under hit_flesh, which is why plate hits felt weak (Drayton, Dec 21 2026)
	"geo_plate_hit": [[F + "enemy/geo_plate_hit.wav"], 8.0, 0.06],
	"geo_stone_fall": [[F + "enemy/geo_stone_fall.wav"], 2.0, 0.1],
	"toad_leap": [[F + "enemy/toad_leap.wav"], -9.0, 0.08],
	"toad_slurp": [[F + "enemy/toad_slurp.wav"], -5.5, 0.05],       # Toad tongue wind-up (make_enemy_sfx.py)
	"toad_croak": [[F + "enemy/toad_croak.wav"], -5.0, 0.05],       # Toad hop wind-up
	"toad_tongue": [[F + "enemy/toad_tongue.wav"], -3.0, 0.05],      # the tongue firing
	"toad_spring": [[F + "enemy/toad_spring.wav"], -7.0, 0.05],      # the first hop leaving the ground
	"toad_swish": [[F + "enemy/toad_swish.wav"], -5.0, 0.05],       # Toad swipe wind-up
	"mossback_dart": [[F + "enemy/mossback_dart.wav"], -1.0, 0.03],      # the Gulping Mossback's tongue firing straight (make_toad_boss_sfx.py)
	"mossback_tug": [[F + "enemy/mossback_tug.wav"], -3.0, 0.08],      # you strain at its tongue
	"mossback_caught": [[F + "enemy/mossback_caught.wav"], -3.0, 0.03],
	"mossback_ripe": [[F + "enemy/mossback_ripe.wav"], -4.0, 0.03],      # the real pull, Exposed: swing
	"mossback_smash": [[F + "enemy/mossback_smash.wav"], 1.0, 0.03],      # its jaws smashed open
	"mossback_chomp": [[F + "enemy/mossback_chomp.wav"], 0.0, 0.03],
	"mossback_spit": [[F + "enemy/mossback_spit.wav"], -1.0, 0.03],
	"mossback_lash": [[F + "enemy/mossback_lash.wav"], -1.0, 0.03],      # its tongue whipping across
	"mossback_fling": [[F + "enemy/mossback_fling.wav"], -2.0, 0.03],
	"mossback_land": [[F + "enemy/mossback_land.wav"], -2.0, 0.03],
	"mossback_death": [[F + "enemy/mossback_death.wav"], 0.0, 0.03],
	"mossback_hurt": [[F + "enemy/mossback_hurt_0.wav", F + "enemy/mossback_hurt_1.wav"], -8.0, 0.08],
	"elder_swing": [[F + "enemy/elder_swing.wav"], -1.0, 0.03],      # the Elder Burrower's neck going by
	"elder_hauled": [[F + "enemy/elder_hauled.wav"], -3.0, 0.03],      # a counter wrenching it out of the sand
	"elder_beach": [[F + "enemy/elder_beach.wav"], 0.0, 0.03],      # dragged right out
	"elder_dive": [[F + "enemy/elder_dive.wav"], -3.0, 0.03],      # back into the floor
	"elder_rumble": [[F + "enemy/elder_rumble.wav"], -1.0, 0.03],      # the ground swelling before a leap, and before the plain Burrower erupts
	"elder_leap": [[F + "enemy/elder_leap.wav"], -1.0, 0.03],      # the leap
	"elder_death": [[F + "enemy/elder_death.wav"], 0.0, 0.03],
	# the Thorn Hydra, a Grotto boss (make_hydra_sfx.py; its wind-up cues and the taut neck's hum are played by AbHydra and HydraBoss)
	"hydra_stick": [[F + "enemy/hydra_stick.wav"], -1.0, 0.06],
	"hydra_cut": [[F + "enemy/hydra_cut.wav"], 0.0, 0.03],
	"hydra_grow": [[F + "enemy/hydra_grow.wav"], -3.0, 0.04],
	"hydra_bloom": [[F + "enemy/hydra_bloom.wav"], 0.0, 0.0],
	"hydra_shut": [[F + "enemy/hydra_shut.wav"], -2.0, 0.0],
	"hydra_part": [[F + "enemy/hydra_part.wav"], -4.0, 0.05],
	"hydra_roar": [[F + "enemy/hydra_roar.wav"], 0.0, 0.0],
	"hydra_hedge": [[F + "enemy/hydra_hedge.wav"], -1.0, 0.0],
	"hydra_snap": [[F + "enemy/hydra_snap.wav"], 0.0, 0.0],
	"hydra_death": [[F + "enemy/hydra_death.wav"], 0.0, 0.02],
	"scarab_buzz": [[F + "enemy/scarab_buzz.wav"], -6.0, 0.05],       # dive wind-up (tools/audio/make_enemy_sfx.py)
	"scarab_ram": [[F + "enemy/scarab_ram.wav"], -6.0, 0.06],         # the dive leaving
	"scarab_crash": [[F + "enemy/scarab_crash.wav"], -6.0, 0.08],     # ploughing to a stop after it
	"scarab_hurt": [[F + "enemy/scarab_hurt_0.wav", F + "enemy/scarab_hurt_1.wav", F + "enemy/scarab_hurt_2.wav"], -9.0, 0.08],
	"sunroller_pass": [[F + "enemy/sunroller_pass.wav"], -4.0, 0.05],     # the Scarab Queen going by (AbSunPass)
	"sunroller_thud": [[F + "enemy/sunroller_thud.wav"], -4.0, 0.05],     # landing, and falling on its back
	"sunroller_bat": [[F + "enemy/sunroller_bat.wav"], -5.0, 0.03],       # the shovel into the ball (AbSunBall)
	"sunball_hit": [[F + "enemy/sunball_hit.wav"], -5.0, 0.02],           # your weapon into it
	"sunball_burst": [[F + "enemy/sunball_burst.wav"], -3.0, 0.05],
	"sunroller_hurt": [[F + "enemy/sunroller_hurt_0.wav", F + "enemy/sunroller_hurt_1.wav"], -8.0, 0.08],
	"sunroller_death": [[F + "enemy/sunroller_death.wav"], -3.0, 0.03],
	"scarab_death": [[F + "enemy/scarab_death.wav"], -4.0, 0.06],
	"sand_blast": [[F + "enemy/sand_blast.wav"], -4.0, 0.04],        # Sentry Sandblast: wind-up hiss + burst
	"quake_roll": [[F + "enemy/quake_roll.wav"], 0.0, 0.03],      # the Geodeback's quake: the slam and ring after ring going out
	"sand_wave_slam": [[F + "enemy/sand_wave_slam.wav"], -4.0, 0.05],  # Burrower's head into the sand, the wave rolling off
	"crystal_eruption": [[F + "world/crystal_eruption.wav"], -2.0, 0.05],
	# --- pickups ---
	"coin": [[F + "pickup/coin_0.wav", F + "pickup/coin_1.wav", F + "pickup/coin_2.wav", F + "pickup/coin_3.wav"], -13.0, 0.015],   # make_coin_sfx.py
	"coin_drop": [[F + "pickup/coin_drop_0.wav", F + "pickup/coin_drop_1.wav", F + "pickup/coin_drop_2.wav"], -12.0, 0.06],   # one hitting the floor
	"coins_gain": [[F + "pickup/coins_gain.wav"], -9.0, 0.03],       # a handful at once: salvage
	"shard": [[F + "pickup/shard.wav"], -13.0, 0.1],
	"part": [[F + "pickup/part.wav"], -5.0, 0.04],
	"equip": [[F + "pickup/equip.wav"], -6.0, 0.04],
	"flask_raise": [[F + "pickup/flask_raise.wav"], -7.0, 0.04],
	"flask_drink": [[F + "pickup/flask_drink.wav"], -5.0, 0.03],
	"potion_refill": [[F + "pickup/potion_refill.wav"], -5.0, 0.04],
	# --- world ---
	"chest_open": [[F + "world/chest_open.wav"], -3.0, 0.04],
	"chest_open_vault": [[F + "world/chest_open_vault.wav"], -2.0, 0.0],
	"chest_clear_bronze": [[F + "world/chest_clear_bronze.wav"], -2.0, 0.0],
	"chest_clear_silver": [[F + "world/chest_clear_silver.wav"], -2.0, 0.0],
	"chest_clear_gold": [[F + "world/chest_clear_gold.wav"], -2.0, 0.0],
	"gate_open": [[F + "world/gate_open.wav"], -2.0, 0.0],      # the boss pit's portcullises rising (make_enemy_sfx.py)
	"gate_shut": [[F + "world/gate_shut.wav"], -2.0, 0.0],      # ... and slamming down for the boss fight
	"mirror_awaken": [[F + "world/mirror_awaken.wav"], -2.0, 0.0],
	"mirror_slumber": [[F + "world/mirror_slumber.wav"], -5.0, 0.0],
	"mirror_enter": [[F + "world/mirror_enter.wav"], -2.0, 0.0],
	"breakable_smash": [[F + "world/breakable_smash.wav"], -3.0, 0.08],
	"crumble_block": [[F + "world/crumble_block.wav"], -3.0, 0.06],
	"merchant_open": [[F + "world/merchant_open.wav"], -4.0, 0.03],      # the cloak thrown open, and shut (make_merchant_sfx.py)
	"merchant_close": [[F + "world/merchant_close.wav"], -7.0, 0.03],
	"merchant_buy": [[F + "world/merchant_buy.wav"], -4.0, 0.03],
	"merchant_reroll": [[F + "world/merchant_reroll.wav"], -4.0, 0.03],
	"workbench_make": [[F + "world/workbench_make.wav"], -4.0, 0.03],            # (make_workbench_sfx.py)
	# --- UI ---
	"ui_select": [[F + "ui/select.wav"], -8.0, 0.03],
	"ui_back": [[F + "ui/back.wav"], -8.0, 0.03],
	"ui_hover": [[F + "ui/hover.wav"], -14.0, 0.05],
	"inventory_open": [[F + "ui/inventory_open.wav"], -7.0, 0.03],
	"map_open": [[F + "ui/map_open.wav"], -7.0, 0.03],
	"skill_unlock": [[F + "ui/skill_unlock.wav"], -4.0, 0.0],
	"skill_node": [[F + "ui/skill_node.wav"], -9.0, 0.0],            # a path lighting up (make_skill_sfx.py)
	"skill_notable": [[F + "ui/skill_notable.wav"], -2.5, 0.0],
	"skill_key": [[F + "ui/skill_key.wav"], -1.0, 0.0],
	"skill_wild": [[F + "ui/skill_wild.wav"], -2.0, 0.0],
	"skill_fusion": [[F + "ui/skill_fusion.wav"], -1.0, 0.0],
	"opal_chest_open": [[F + "ui/opal_chest_open.wav"], -5.0, 0.0],     # the pool's chests (make_opal_chest_sfx.py)
	"opal_reel_tick": [[F + "ui/opal_reel_tick.wav"], -9.0, 0.03],
	"opal_reveal_1": [[F + "ui/opal_reveal_1.wav"], -5.0, 0.0],
	"opal_reveal_2": [[F + "ui/opal_reveal_2.wav"], -4.5, 0.0],
	"opal_reveal_3": [[F + "ui/opal_reveal_3.wav"], -3.5, 0.0],
	"opal_reveal_4": [[F + "ui/opal_reveal_4.wav"], -2.5, 0.0],
	"skill_undo": [[F + "ui/skill_undo.wav"], -7.0, 0.0],
}

## LevelTheme id -> ambience loop. Anything else gets the generic dungeon drone.
const AMBIENCE := {
	"sandstone": F + "ambience/sandstone_halls.ogg",
	"amethyst": F + "ambience/amethyst_caverns.ogg",
	"grotto": F + "ambience/mossy_grotto.ogg",
	"ember": F + "ambience/ember_depths.ogg",
	"frost": F + "ambience/frost_vault.ogg",
	"crypt": F + "ambience/bone_crypt.ogg",
	"": F + "ambience/dungeon_drone.ogg",
}
const AMBIENCE_DB := -10.0
const AMBIENCE_FADE := 2.5

## Enemy scene name (part of it) -> what a blade sounds like hitting it.
const HIT_MATERIAL := {"opalbuster": "hit_crystal", "geodeback": "hit_crystal", "wisp": "hit_crystal"}

## Fired for every sound played (name). Used by tests/combat_harness.
signal played(sname: String)

const POOL_2D := 10
const POOL_3D := 16

var _streams := {}
var _last := {}
var _pool2d: Array[AudioStreamPlayer] = []
var _pool3d: Array[AudioStreamPlayer3D] = []
var _host3d: Node3D = null
var _amb: Array[AudioStreamPlayer] = []      # two, for crossfades
var _amb_on := 0
var _amb_path := ""
var _amb_tween: Tween = null                 # the crossfade in progress (the bed's lift waits for it)
var _amb_theme := ""                         # the theme last asked for (to switch the bed on and off)
var _fight: Array[AudioStreamPlayer] = []
var groove = null                            # the music system in use: director or classic (Game.music_v2)
var classic: ComboGroove = null              # the combo beat (Game.combo_groove)
var director: MusicDirector = null           # the music (Game.music_v2)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_make_buses()
	for sname in SOUNDS:
		var list: Array[AudioStream] = []
		for path in SOUNDS[sname][0]:
			if ResourceLoader.exists(path):
				list.append(load(path))
		_streams[sname] = list
	for i in POOL_2D:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool2d.append(p)
	for i in 2:
		var a := AudioStreamPlayer.new()
		a.bus = "Ambience"
		a.volume_db = -80.0
		add_child(a)
		_amb.append(a)
	for i in 2:
		var f := AudioStreamPlayer.new()       # the combo beat's fight layers (low, high)
		f.bus = "Ambience"
		f.volume_db = -80.0
		add_child(f)
		_fight.append(f)
	classic = ComboGroove.new()
	add_child(classic)
	director = MusicDirector.new()
	add_child(director)
	groove = director if Game.music_v2 else classic
	Game.settings_changed.connect(_apply_volume)
	_apply_volume()
	get_tree().node_added.connect(_on_node_added)


func _make_buses() -> void:
	if AudioServer.get_bus_index("SFX") == -1:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, "SFX")
		AudioServer.set_bus_send(i, "Master")
		var verb := AudioEffectReverb.new()       # a stone dungeon, kept subtle
		verb.predelay_msec = 22.0
		verb.predelay_feedback = 0.25
		verb.room_size = 0.55
		verb.damping = 0.65
		verb.spread = 0.9
		verb.hipass = 0.12
		verb.dry = 1.0
		verb.wet = 0.16
		AudioServer.add_bus_effect(i, verb)
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -0.5
		AudioServer.add_bus_effect(0, lim)
	if AudioServer.get_bus_index("Ambience") == -1:
		AudioServer.add_bus()
		var j := AudioServer.bus_count - 1
		AudioServer.set_bus_name(j, "Ambience")
		AudioServer.set_bus_send(j, "Master")


func _apply_volume() -> void:
	var v := float(Game.settings.get("volume", 0.8))
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.0001)))
	AudioServer.set_bus_mute(0, v <= 0.001)
	var a := float(Game.settings.get("ambience_volume", 0.7))
	var ai := AudioServer.get_bus_index("Ambience")
	AudioServer.set_bus_volume_db(ai, linear_to_db(maxf(a, 0.0001)))
	AudioServer.set_bus_mute(ai, a <= 0.001)


func _pick(sname: String) -> AudioStream:
	var list: Array = _streams.get(sname, [])
	if list.is_empty():
		return null
	var i := randi() % list.size()
	if list.size() > 1 and i == int(_last.get(sname, -1)):
		i = (i + 1) % list.size()
	_last[sname] = i
	return list[i]


func _pitch(sname: String, pitch: float) -> float:
	var j := float(SOUNDS[sname][2])
	return pitch * (1.0 + randf_range(-j, j))


## While a string is playing the combo beat, every other sound dips a little so the instruments
## and the music come through (Drayton: they drowned in the player's and enemies' attack sounds).
## For the whole fight, not only during a string (Drayton: the music got tuned out between strings).
## Enemy sounds never dip: they warn you (Drayton: careful of enemy cues being overpowered); the
## music dips under them instead (ComboGroove.cue_dip).
func _duck(sname: String) -> float:
	if groove == null:
		return 0.0
	if sname.begins_with("groove_"):
		return groove.groove_dip()
	if sname.begins_with("combo_") or _enemy_cue(sname) or not (groove.in_fight() or groove.playing()):
		return 0.0
	return ComboGroove.DUCK_DB


## An enemy's body sounds (footfalls, growls): not cues, so no music dip, and dropped rather than heard
## everywhere when every 3D player is busy.
const AMBIENT := ["opal_step", "opal_knuckle", "opal_growl"]
const NOT_CUES := ["enemy_hurt", "enemy_death", "opal_hurt", "opal_death", "scarab_crash", "scarab_hurt", "scarab_death",
		"sentry_hurt", "sentry_death", "sunroller_thud", "sunroller_hurt", "sunroller_death", "sunball_hit", "sunball_burst"]


## An enemy's own sound (from audio/sfx/enemy/), not the sound of hurting or killing one.
func _enemy_cue(sname: String) -> bool:
	return sname not in NOT_CUES and sname not in AMBIENT and str(SOUNDS[sname][0][0]).contains("/enemy/")


func _cue_dip(sname: String, s: AudioStream) -> void:
	if groove and _enemy_cue(sname):
		groove.cue_dip(s.get_length())


## A sound heard as your own (no position). Returns the player (for fade_out), or null.
func play(sname: String, vol_db: float = 0.0, pitch: float = 1.0) -> AudioStreamPlayer:
	var s := _pick(sname)
	if s == null:
		return null
	played.emit(sname)
	_cue_dip(sname, s)
	var p := _free_2d()
	p.stream = s
	p.volume_db = float(SOUNDS[sname][1]) + vol_db + _duck(sname)
	p.pitch_scale = _pitch(sname, pitch)
	p.play()
	return p


## A Flawless hit's note, a step up for each (`n`) this combo. Like the ticks' Shepard climb it sounds in several octaves under one
## fixed loudness curve, so it goes on rising however long the combo is without ever getting shrill (Drayton, Dec 28 2026).
const FLAWLESS_MIDI := 72                   # the note the file rings
const FLAWLESS_OCTAVES := Vector2i(52, 88)  # midi: the lowest and highest it sounds at
const FLAWLESS_MID := 68.0                  # ...loudest here, FLAWLESS_FALL dB down an octave away, four times that at two
const FLAWLESS_FALL := 7.0
func flawless(n: int) -> void:
	var note: int = director.flawless_note(n)
	var m := FLAWLESS_OCTAVES.x + posmod(note - FLAWLESS_OCTAVES.x, 12)
	while m < FLAWLESS_OCTAVES.y:
		play("flawless", -FLAWLESS_FALL * pow((m - FLAWLESS_MID) / 12.0, 2.0), pow(2.0, (m - FLAWLESS_MIDI) / 12.0))
		m += 12


## A sound out in the world. Falls off with distance and pans.
func play_at(sname: String, pos: Vector3, vol_db: float = 0.0, pitch: float = 1.0) -> void:
	var s := _pick(sname)
	if s == null:
		return
	var p := _free_3d()
	if p == null:
		if sname not in AMBIENT:
			play(sname, vol_db - 3.0, pitch)
		return
	played.emit(sname)
	_cue_dip(sname, s)
	p.stream = s
	p.global_position = pos
	p.volume_db = float(SOUNDS[sname][1]) + vol_db + _duck(sname)
	p.pitch_scale = _pitch(sname, pitch)
	p.play()


func play_later(sname: String, delay: float, vol_db: float = 0.0, pitch: float = 1.0) -> void:
	get_tree().create_timer(delay, false).timeout.connect(play.bind(sname, vol_db, pitch))


func fade_out(p: AudioStreamPlayer, stream: AudioStream, time: float = 0.12) -> void:
	if p == null or not p.playing or p.stream != stream:
		return
	var tw := create_tween()
	tw.tween_property(p, "volume_db", p.volume_db - 30.0, time)
	tw.tween_callback(func():
		if p.stream == stream:
			p.stop())


## The sound of a blade hitting this enemy: crystal, stone or flesh.
func hit_sound(enemy: Node) -> String:
	var n := String(enemy.scene_file_path).get_file().to_lower()
	for k in HIT_MATERIAL:
		if n.contains(k):
			return HIT_MATERIAL[k]
	return "hit_flesh"


# ---------------- ambience ----------------

## Crossfade to a LevelTheme's ambience loop ("" = the generic drone).
func play_ambience(theme_id: String, fresh := true) -> void:
	_amb_theme = theme_id
	if fresh and not Game.carried:
		groove.stop()                               # a new floor or run: no beat carries over (but with a combo)
	Game.carried = false
	if Game.music_v2:
		# the music plays its own synced pieces in place of the floor's ambience loop
		_quiet_classic()
		director.start()
		return
	director.halt()
	var path: String = AMBIENCE.get(theme_id, AMBIENCE[""])
	var db := AMBIENCE_DB
	if Game.combo_groove and ResourceLoader.exists(ComboGroove.BED):
		# the combo beat's music bed replaces the floor's ambience loop: those are tonal too, each
		# in its own key, and would clash with it
		path = ComboGroove.BED
		db = ComboGroove.BED_DB
	if path == _amb_path or not ResourceLoader.exists(path):
		return
	_amb_path = path
	_start_fight(path == ComboGroove.BED)
	var stream: AudioStream = load(path)
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	var old := _amb[_amb_on]
	_amb_on = 1 - _amb_on
	var cur := _amb[_amb_on]
	cur.stream = stream
	cur.volume_db = -60.0
	cur.play()
	var tw := create_tween().set_parallel()
	_amb_tween = tw
	tw.tween_property(cur, "volume_db", db, AMBIENCE_FADE)
	if old.playing:
		tw.tween_property(old, "volume_db", -60.0, AMBIENCE_FADE)
		tw.chain().tween_callback(old.stop)


## Switch between the combo beat's bed and the floor's own ambience (Game.combo_groove changed).
func refresh_ambience() -> void:
	if _amb_path != "" or director._running:
		play_ambience(_amb_theme, false)


## Switch between the music, the classic combo beat and plain ambience (the F1 menu's Music row).
func switch_music() -> void:
	groove.stop()
	groove = director if Game.music_v2 else classic
	if not Game.music_v2:
		director.halt()
		_amb_path = ""
	play_ambience(_amb_theme, false)


## A music stinger: "mirror" as the exit mirror wakes, "chest", "vault".
func stinger(kind: String) -> void:
	if groove == director:
		director.stinger(kind)


## Fade out the classic bed, its fight layers and the floor loop (the music took over).
func _quiet_classic() -> void:
	_amb_path = ""
	_start_fight(false)
	for a in _amb:
		if a.playing:
			var tw := create_tween()
			tw.tween_property(a, "volume_db", -60.0, AMBIENCE_FADE)
			tw.tween_callback(a.stop)


## Lift the music bed `db` over its resting level (ComboGroove, while a string is going).
func bed_lift(db: float) -> void:
	if _amb_path != ComboGroove.BED or (_amb_tween and _amb_tween.is_running()):
		return
	_amb[_amb_on].volume_db = ComboGroove.BED_DB + db


## Where the music bed is in its loop (s); 0 when it isn't playing.
func bed_position() -> float:
	var cur := _amb[_amb_on]
	if _amb_path != ComboGroove.BED or not cur.playing:
		return 0.0
	return cur.get_playback_position()


## The fight layers run silently in step with the bed (same length, started with it), so they
## are in its harmony whenever the fight fades them in.
func _start_fight(on: bool) -> void:
	for i in _fight.size():
		var f := _fight[i]
		var path: String = ComboGroove.FIGHT[i]
		if not on or not ResourceLoader.exists(path):
			f.stop()
			continue
		var stream: AudioStream = load(path)
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
		f.stream = stream
		f.volume_db = -80.0
		f.play()


## The fight layers' loudness as linear gains (0 = silent), from ComboGroove.
func fight_levels(low: float, high: float) -> void:
	var g := [low, high]
	for i in _fight.size():
		if _fight[i].playing:
			_fight[i].volume_db = linear_to_db(maxf(float(g[i]), 0.0001))


func stop_ambience() -> void:
	_amb_path = ""
	groove.stop()
	director.halt()
	_start_fight(false)
	for a in _amb:
		if a.playing:
			var tw := create_tween()
			tw.tween_property(a, "volume_db", -60.0, 1.2)
			tw.tween_callback(a.stop)


# ---------------- UI: every button gets hover / press sounds ----------------

func _on_node_added(n: Node) -> void:
	if n is BaseButton:
		var b := n as BaseButton
		b.mouse_entered.connect(func():
			if not b.disabled:
				play("ui_hover"))
		b.pressed.connect(func():
			var t := (b as Button).text.to_lower() if b is Button else ""
			play("ui_back" if (t.begins_with("back") or t.begins_with("close") or t.begins_with("resume")) else "ui_select"))


# ---------------- pools ----------------

func _free_2d() -> AudioStreamPlayer:
	for p in _pool2d:
		if not p.playing:
			return p
	return _pool2d[0]


func _free_3d() -> AudioStreamPlayer3D:
	var host := get_tree().get_first_node_in_group("Dungeon") as Node3D
	if host == null:
		return null
	if host != _host3d:
		_host3d = host
		_pool3d.clear()
		for i in POOL_3D:
			var p := AudioStreamPlayer3D.new()
			p.bus = "SFX"
			p.unit_size = 4.0
			p.max_distance = 40.0
			p.attenuation_filter_cutoff_hz = 9000.0
			p.attenuation_filter_db = -12.0
			host.add_child(p)
			_pool3d.append(p)
	for p in _pool3d:
		if not p.playing:
			return p
	return _pool3d[0]
