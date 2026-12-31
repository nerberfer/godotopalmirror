"""Authored first-person swings (shape "track3d" in WeaponMovesets.SHAPES), keyframed here and previewed in Blender.

Each key gives where the grip is (camera space, metres, Godot axes: x right, y up, -z forward; the game's weapon
camera: FOV 34, grip about 1.2-1.4 m out) and which way the haft points: either as (angle, turn): tipped angle deg
from upright (+ forward and down) in a vertical plane turned turn deg toward the crosshair, or as ("dir", azimuth,
elevation): azimuth deg from straight ahead (+ right), elevation deg up from level. Each key is then posed on a
jointed arm (shoulder, elbow, forearm roll, wrist), every joint inside a person's range, as close to the key as that
arm gets with the striking side leading; the swing is animated joint by joint between the keys and baked for the
game every STEP. So the arm can always really do it: the forearm never rolls over, the wrist never folds back, and
the elbow stays where the shoulder puts it. The motion reads after Mordhau's one-handed weapons: a wind-up that
coils the weapon back, one long fast release through the target, and a follow-through that carries on past it.

In game (MeleeCombo._track_u), the wind-up runs keys 0 -> "cock" while blending in from the last pose, the active
frames run "cock" -> "strike" (accelerating), the follow-through the rest; hits count from hit_from() on, wherever
the weapon's striking point (edge middle, spike tip) really is on screen.

Run (needs numpy and scipy; render also needs the bpy module: pip install bpy):
  python3 swings.py                 prints every swing's literal
  python3 swings.py apply           writes them into scripts/Player/weapon_movesets.gd
  python3 swings.py check           prints, per key, where the striking point is on screen (-1..1, 0 = crosshair)
  python3 swings.py render NAME [N] renders N POV frames of one hatchet swing with the game's models (preview/)"""
import math, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, 'preview')
M = os.path.join(HERE, '..', '..', '..', 'assets', 'models') + os.sep
MOVESETS = os.path.join(HERE, '..', '..', '..', 'scripts', 'Player', 'weapon_movesets.gd')
FOV = 34.0
# per head: the fist turned on the haft (yaw relative to the model; Offhand3D.GRIP_FIX), which resting fist (REST_H),
# the striking point in the model's frame, and whether the swing keeps the inside of the fist off the player
# (Weapon3D.strike_local at scale 0.9)
HEADS = {
    "hatchet": {"yaw": 55.0, "grip": "hammer", "strike": (0.163, 0.358, 0.0), "wrist": 60.0},
    "maul": {"yaw": 55.0, "grip": "hammer", "strike": (0.0, 0.709, 0.0), "palm": True},
    "pick": {"yaw": 135.0, "grip": "hammer", "strike": (0.208, 0.404, 0.0),    # the hammer grip; head turned -80 on the haft
             "back": (-0.100, 0.352, 0.0),                              # the back spike (Weapon3D: blade_a)
             "top": (0.0, 0.484, 0.0),                                  # the top spike (Weapon3D.TOP_SPIKE)
             "wrist": 250.0},                                           # a relaxed grip: the wrist kept near straight
    # the sickle is held a little way up its short grip ("hand": metres from the model's grip point; Weapon3D.HAND_Y).
    # Its points here are measured from the hand: the middle of the inner (cutting) edge, and the point of the blade.
    "sickle": {"yaw": 55.0, "grip": "hammer", "hand": 0.18, "strike": (0.038, 0.400, 0.0), "top": (0.120, 0.486, 0.0),
               "wrist": 60.0},
    # the spear is held a third of the way up its shaft, in a handshake grip: the wrist dropped to the little-finger
    # side ("wrist_rest": bend, to the side, deg) so the shaft runs on from the forearm, thumb on top. The fist still
    # wraps the shaft square on. The point is its strike, at the very tip.
    "spear": {"yaw": 90.0, "grip": "hammer", "strike": (0.0, 0.70, 0.0), "wrist": 250.0, "wrist_rest": (0.0, 28.0)},
}
SWINGS = {
    # Hatchet. Cleave: lifted by the right shoulder and chopped diagonally down across to the low left, the bit leading.
    "cleave": {"rear": (("dir", 140, 62), (0.29, 0.18, -1.12), 60, (-0.5, -0.3, -0.8)), "from_rest": True, "head": "hatchet", "turn": [(0.0, 0.0), (0.3, 75.0)],
               "cock": 0.3, "strike": 0.72, "fill": 0.05, "grip_w": 1000,
               "wrist_at": [(0.3, -10, -20), (0.5, -10, -15), (0.66, -5, 15), (1.0, 0, 20)],   # the head laid back, then snapped over into the cut
               "keys": [
        (0.0, (-10, -5), (0.3, -0.2, -1.2)),
        (0.3, ("dir", 60, 78), (0.3, 0.04, -0.98), 60, (-0.3, -0.6, -0.7)),        # hauled right back over the right shoulder, the elbow folded, the bit rolled to face the cut
        (0.5, ("dir", 10, 55), (0.25, 0.04, -1.22), 250, (-0.35, -0.85, -0.4)),    # the arm driving out
        (0.62, ("dir", -10, 22), (0.14, -0.08, -1.36), 300, (-0.4, -0.9, 0.0)),    # the bit driven down through the crosshair at full reach
        (0.72, ("dir", -24, -14), (0.05, -0.3, -1.3), 300, (-0.4, -0.9, 0.2)),    # already at the bottom of the view as the cut ends
        (1.0, ("dir", -30, -32), (0.01, -0.42, -1.24), 200, (-0.4, -0.85, 0.3)),   # right on through and off the bottom of the view, inside the shield
    ]},
    # Riser: a palm-down backhand. Out of the chop the forearm turns over, back of the hand up, with the hatchet laid
    # across to the left and rolled a little in the fingers so the bit faces the cut; the arm then sweeps out to the
    # right from the elbow, the head whipping across the front, and the hand rolls open as it carries on round.
    "riser": {"rear": (("dir", -135, 20), (-0.2, 0.02, -1.1), 300, (0.3, 0.2, -0.9)), "whip": True, "head": "hatchet", "after": "cleave", "turn": [(0.0, 75.0), (0.3, 60.0)], "palm": (0.0, -1.0, 0.0),
              "wrist_at": [(0.32, 0, -22), (0.5, 0, -15), (0.68, 0, 15), (1.0, 0, 28)],     # the head trailing the wrist, then thrown out ahead of it
              "elbow": 0.45, "wrist": 160.0, "cock": 0.32, "strike": 0.72, "fill": 0.05, "keys": [
        (0.0, ("dir", -30, -32), (0.01, -0.42, -1.24), 200),
        (0.32, ("dir", -125, 12), (-0.2, -0.08, -1.05), 300, (0.3, 0.2, -0.9)),     # palm down, laid right back across to the left above the shield
        (0.46, ("dir", -85, 13), (0.0, -0.09, -1.27), 300, (0.6, 0.3, -0.7)),
        (0.58, ("dir", -36, 16), (0.2, -0.08, -1.36), 300, (0.8, 0.3, -0.5)),       # the head whipping across the crosshair at full reach
        (0.72, ("dir", -32, 16), (0.52, -0.07, -1.3), 300, (0.9, 0.2, 0.1)),        # right on out to the far side
        (0.86, ("dir", -25, 13), (0.7, -0.08, -1.2), 200, (0.9, 0.2, 0.2)),         # the follow-through carried flat out wide, under the minimap
        (1.0, ("dir", -18, 10), (0.8, -0.09, -1.12), 100, (0.9, 0.2, 0.2)),         # and off the right of the view, still palm down
    ]},
    # Hatchet finisher: a heavy one-handed overhead. Wound up with the head back over the right shoulder, whipped
    # over the top and down into the crosshair edge first, carried on down below the view.
    "splitter": {"rear": (("dir", 175, 62), (0.25, 0.26, -1.12), 60, (0.0, -0.3, -0.95)), "finisher": True, "head": "hatchet", "after": "riser", "turn": [(0.0, 60.0), (0.22, 90.0)],
                 "wrist_at": [(0.22, -10, -20), (0.48, -10, -15), (0.66, -5, 15), (1.0, 0, 20)], "cock": 0.22, "strike": 0.72,
                 "fill": 0.05, "keys": [
        (0.0, ("dir", -18, 10), (0.8, -0.09, -1.12), 100),                          # out of the backhand, out wide on the right
        (0.22, ("dir", 30, 75), (0.27, 0.22, -1.16), 60, (0.0, -0.3, -0.95)),       # rolled on round so the bit faces down the chop, up over the right shoulder
        (0.48, ("dir", 16, 58), (0.21, 0.14, -1.24), 250, (0.0, -0.8, -0.6)),        # over the top
        (0.65, ("dir", -3, 15), (0.1, -0.1, -1.25), 300, (0.0, -0.95, -0.3)),      # impact: the bit into the crosshair
        (0.8, ("dir", -3, -15), (0.1, -0.3, -1.22), 300, (0.0, -0.9, 0.4)),
        (1.0, ("dir", 0, -30), (0.12, -0.42, -1.25), 40, (0.0, -0.8, 0.6)),        # follow-through: on down below the view
    ]},
    # Hatchet movement attacks. Running cut (dash): held out level on the right as you run in, chopped flat across them
    # at chest height, the bit leading, and carried round behind on the left.
    "running_cut": {"rear": (("dir", 60, 5), (0.57, -0.07, -0.98), 600, (-0.5, 0.0, -0.87)), "from_rest": True, "head": "hatchet", "palm": (0.1, 0.9, 0.4), "elbow": 0.6, "elbow_up": -0.7, "cock": 0.28, "strike": 0.74, "fill": 0.05,
                    "turn": [(0.0, 0.0), (0.28, 30.0)],     # let round a little in the fist as it is drawn back, so the head lies flat to the ground through the cut
                    "hold": 1500, "grip_w": 1500, "wrist_at": [(0.28, -25, -22), (0.5, -20, -15), (0.68, -5, 10), (1.0, 0, 28)], "bend_at": [(0.28, 105), (0.62, 50), (1.0, 90)], "keys": [
        (0.0, (-10, -5), (0.3, -0.2, -1.2)),
        (0.28, ("dir", 56, 3), (0.55, -0.08, -1.0), 600, (-0.5, 0.0, -0.87)),      # drawn right back out wide on the right, level, the wrist laid back
        (0.46, ("dir", 44, 3), (0.41, -0.08, -1.24), 600, (-0.8, 0.0, -0.6)),      # the hand drives in first
        (0.6, ("dir", -8, 3), (0.19, -0.07, -1.36), 600, (-1.0, 0.0, 0.0)),        # flat across the crosshair, the arm out long, the haft and the bit both level
        (0.74, ("dir", -60, 3), (-0.04, -0.07, -1.26), 600, (-0.7, 0.0, 0.7)),
        (1.0, ("dir", -94, 3), (-0.17, -0.07, -1.1), 600, (0.0, 0.0, 1.0)),        # carried level right round and off the left of the view, the hand kept clear of the shield
    ]},
    # Hock (slide): from out wide on the right, a long chop slanting down across the legs and off the bottom of the view.
    "hock": {"rear": (("dir", 68, 30), (0.52, 0.02, -1.0), 600, (-0.45, -0.15, -0.88)), "from_rest": True, "head": "hatchet", "palm": (0.1, 0.9, 0.4), "elbow": 0.5, "elbow_up": -0.75, "cock": 0.28, "strike": 0.74,
             "turn": [(0.0, 0.0), (0.28, 30.0)],            # let round a little in the fist, so the head lies near flat to the ground
             "grip_w": 1000, "wrist_at": [(0.28, -25, -22), (0.5, -20, -15), (0.68, -5, 10), (1.0, 0, 28)], "hit": 0.45, "fill": 0.05, "keys": [
        (0.0, (-10, -5), (0.3, -0.2, -1.2)),
        (0.28, ("dir", 64, 26), (0.5, -0.0, -1.04), 600, (-0.45, -0.15, -0.88)),   # cocked right out wide on the right
        (0.46, ("dir", 44, 16), (0.38, -0.08, -1.26), 600, (-0.8, -0.15, -0.55)),
        (0.6, ("dir", -8, 2), (0.2, -0.2, -1.33), 600, (-1.0, -0.15, 0.0)),        # one long slant down across the legs, the head near flat
        (0.76, ("dir", -34, -12), (0.08, -0.33, -1.26), 600, (-0.8, -0.15, 0.55)),
        (1.0, ("dir", -44, -24), (0.03, -0.44, -1.2), 600, (-0.5, -0.15, 0.85)),   # on down off the bottom of the view, just right of the shield
    ]},
    # Felling (air): hauled right back overhead as you fall, rolled a quarter turn so the bit faces down, and driven
    # straight down through the crosshair and on below the view.
    "felling": {"rear": (("dir", 150, 62), (0.2, 0.2, -1.12), 60), "from_rest": True, "head": "hatchet", "turn": [(0.0, 0.0), (0.3, 90.0)], "cock": 0.3, "strike": 0.72, "fill": 0.05,
                "wrist_at": [(0.3, -10, -20), (0.5, -10, -15), (0.66, -5, 15), (1.0, 0, 20)],
                "grip_w": 1000, "keys": [     # the hand comes down one upright line and the head another just inside it: neither drifts across
        (0.0, (-10, -5), (0.3, -0.2, -1.2)),
        (0.3, ("dir", -18, 76), (0.18, 0.2, -1.16), 60, (0.0, -0.3, -0.95)),       # straight up overhead, the head tipped back
        (0.5, ("dir", -17, 56), (0.19, 0.13, -1.24), 250, (0.0, -0.8, -0.6)),      # over the top
        (0.65, ("dir", -19, 15), (0.195, -0.1, -1.27), 300, (0.0, -0.95, -0.3)),   # the bit into the crosshair
        (0.8, ("dir", -20, -15), (0.19, -0.3, -1.23), 300, (0.0, -0.9, 0.4)),
        (1.0, ("dir", -21, -32), (0.19, -0.44, -1.24), 40, (0.0, -0.8, 0.6)),      # straight on down below the view
    ]},
    # Mace (a flanged head: any side strikes, so the face barely matters, and the forearm runs where it wants).
    # Smash: the one-handed mace overhead, high right down through the centre.
    "slam": {"from_rest": True, "palm": (-1.0, 0.0, 0.0), "head": "maul", "cock": 0.24, "strike": 0.74, "keys": [
        (0.0, (-10, -5), (0.28, -0.16, -1.3), 8),
        (0.24, ("dir", 158, 55), (0.36, 0.02, -1.3), 8),   # up and back over the right shoulder
        (0.48, (0, 18), (0.28, 0.08, -1.35), 8),      # over the top
        (0.66, (62, 24), (0.17, -0.25, -1.35), 8),   # impact on the crosshair
        (1.0, (85, 26), (0.14, -0.48, -1.4), 8),      # carried on down
    ]},
    # Cross smash: wound up beside the right shoulder, hauled down across the front through the crosshair to the low left.
    "cross_smash": {"from_rest": True, "palm": (-1.0, 0.0, 0.0), "head": "maul", "grip_w": 1000,
                    "wrist_at": [(0.3, -10, -20), (0.5, -10, -15), (0.66, -5, 15), (1.0, 0, 20)],   # the head trails the wrist, then is thrown through
                    "cock": 0.3, "strike": 0.72, "fill": 0.05, "keys": [
        (0.0, (-10, -5), (0.28, -0.16, -1.3), 8),
        (0.3, ("dir", 75, 62), (0.42, 0.04, -1.0), 8),         # out beside the right shoulder, the head back and high
        (0.5, ("dir", 28, 50), (0.34, 0.03, -1.22), 8),
        (0.62, ("dir", -6, 22), (0.2, -0.08, -1.36), 8),       # through the crosshair on the diagonal
        (0.72, ("dir", -26, -10), (0.08, -0.28, -1.3), 8),
        (1.0, ("dir", -34, -30), (0.02, -0.42, -1.24), 8),     # carried on down to the low left, off the bottom of the view
    ]},
    # Haymaker: drawn back out to the right with the elbow wide, then the whole arm hauls the mace flat across through
    # the crosshair on one plane, the head leading, and on round to the left.
    "wide": {"whip": True, "palm": (-0.55, 0.55, 0.6), "palm_w": 600,   # the palm behind the haft, facing the way it swings: the head rides above the hand
             "head": "maul", "after": "cross_smash", "wrist": 60.0, "elbow": 1.1, "elbow_up": -0.7, "cock": 0.24,
             "strike": 0.7, "fill": 0.05, "hold": 1500, "grip_w": 1500,
             "wrist_at": [(0.24, -25, -22), (0.5, -20, -15), (0.68, -5, 10), (1.0, 0, 28)],   # laid back by the head's weight, let go through the hit
             "bend_at": [(0.24, 105), (0.62, 50), (1.0, 95)],                               # the elbow drives out into it and folds after
             "keys": [
        (0.0, ("dir", -34, -30), (0.02, -0.42, -1.24), 8),
        (0.24, ("dir", 32, 40), (0.54, -0.28, -1.08), 8),
        (0.45, ("dir", 26, 37), (0.38, -0.29, -1.3), 8),
        (0.58, ("dir", -5, 33), (0.18, -0.28, -1.38), 8),
        (0.7, ("dir", -45, 31), (0.02, -0.28, -1.32), 8),
        (0.8, ("dir", -66, 30), (-0.08, -0.29, -1.24), 8),
        (1.0, ("dir", -84, 29), (-0.17, -0.31, -1.14), 8),
    ]},
    # Earthshaker: on up from the high left and over the top, slammed straight down in front.
    "earthshaker": {"finisher": True, "palm": (-1.0, 0.0, 0.0), "head": "maul", "after": "wide", "cock": 0.25, "strike": 0.74, "keys": [
        (0.0, ("dir", -75, 8), (-0.1, -0.18, -1.28), 8),    # where the haymaker ended
        (0.25, ("dir", 169, 72), (0.1, 0.15, -1.25), 8),     # overhead, head tipped back
        (0.47, ("dir", 5, 85), (0.06, 0.24, -1.25), 8),      # straight up
        (0.66, ("dir", 0, 5), (0.05, -0.15, -1.4), 8),       # slammed down level in front
        (1.0, ("dir", 0, -20), (0.07, -0.42, -1.4), 8),
    ]},
    # War pick (the spike leads; one-handed like the hatchet). Peck: high right, spiked down onto the crosshair.
    "peck": {"from_rest": True, "head": "pick", "cock": 0.2, "strike": 0.7, "keys": [
        (0.0, (-10, -5), (0.27, -0.14, -1.2)),
        (0.2, (-60, -20), (0.3, 0.0, -1.2)),
        (0.45, (0, 18), (0.26, 0.06, -1.25)),
        (0.62, (45, 32), (0.16, -0.1, -1.2)),
        (1.0, (70, 32), (0.14, -0.4, -1.3), 40),
    ]},
    # Cross: a backhand with the back spike. The peck's follow-through carries on round and up past the left
    # shoulder, then the pick comes back across and down from high on the left, gathering speed, the back spike
    # driven forward into them and on down to the right. (Swept flat, the spike would only meet them side on.)
    "cross": {"head": "pick", "after": "peck", "back": True, "whip": True, "cock": 0.28, "strike": 0.72, "keys": [
        (0.0, (70, 32), (0.14, -0.4, -1.3), 40),                       # where the peck ended
        (0.14, ("dir", -50, 15), (0.0, -0.2, -1.25), 120),             # rising across
        (0.28, ("dir", -140, 40), (-0.12, 0.06, -1.15), 250),          # up and back past the left shoulder
        (0.46, ("dir", -70, 45), (-0.08, 0.04, -1.3), 250, (0.6, -0.3, -0.75)),
        (0.62, ("dir", 15, 35), (0.0, -0.2, -1.3), 250, (0.3, -0.6, -0.75)),   # back spike on, into them
        (1.0, ("dir", 50, 10), (0.15, -0.35, -1.3), 30),               # carried on down to the right
    ]},
    # Pry (pick finisher): a spear-style stab with the top spike. Out of the backhand the pick is drawn back with
    # the palm turned in, straight down to the hip (the elbow stays tucked where the backhand left it, so nothing spins),
    # then driven up and in along the haft (which stays tipped up about 40 degrees: with the elbow under the hand the haft
    # cannot lie level, and asking for that made the head snap over at the end), front spike down.
    "pry": {"finisher": True, "head": "pick", "after": "cross", "top": True, "wrist": 250.0, "wrist_rest": (0.0, 28.0), "palm": (-0.95, 0.0, 0.3),
            "cock": 0.3, "strike": 0.7, "hit": 0.62, "fill": 0.05,
            "keys": [
        (0.0, ("dir", 70, 12), (0.25, -0.1, -1.3), 20),          # where the backhand ended
        (0.3, ("dir", -13, 40), (0.25, -0.85, -0.85), 8),        # dropped straight back to the hip, the top spike tipped up at them
        (0.55, ("dir", -13, 40), (0.165, -0.57, -1.19), 8),
        (0.7, ("dir", -13, 40), (0.08, -0.29, -1.53), 600, (0.3, -0.6, -0.75)),  # driven up along the haft: top spike into the crosshair, front spike down
        (1.0, ("dir", -13, 40), (0.08, -0.3, -1.51), 1500, (0.3, -0.6, -0.75)),
    ]},
    # Pick movement attacks. Puncture (dash): a running jab with the top spike, the pick drawn right back and punched
    # straight out along the haft, front spike down.
    "puncture": {"from_rest": True, "head": "pick", "top": True, "wrist": 250.0, "wrist_rest": (0.0, 28.0), "palm": (-0.5, -0.85, 0.0), "cock": 0.3, "strike": 0.7, "hit": 0.62, "keys": [
        (0.0, (-10, -5), (0.3, -0.2, -1.2)),
        (0.3, ("dir", -27, 12), (0.57, -0.35, -1.02), 8),     # turned palm down and drawn back, the top spike pointed in at them
        (0.55, ("dir", -26, 12), (0.43, -0.265, -1.32), 8),
        (0.7, ("dir", -25, 12), (0.29, -0.18, -1.62), 8),     # punched out along the haft, top spike in on the crosshair
        (1.0, ("dir", -25, 12), (0.3, -0.19, -1.58), 8),
    ]},
    # Ankle (slide): a low jab with the top spike, drawn right back and punched straight out into their legs.
    "ankle": {"from_rest": True, "head": "pick", "top": True, "wrist": 250.0, "wrist_rest": (0.0, 28.0), "palm": (-0.5, -0.85, 0.0), "cock": 0.3, "strike": 0.7, "hit": 0.62, "keys": [
        (0.0, (-10, -5), (0.3, -0.2, -1.2)),
        (0.3, ("dir", -27, 2), (0.57, -0.3, -1.02), 8),       # turned palm down and drawn back, the top spike dipped at their legs
        (0.55, ("dir", -26, 2), (0.43, -0.25, -1.32), 8),
        (0.7, ("dir", -25, 2), (0.29, -0.2, -1.62), 8),       # punched out low, top spike in below the crosshair
        (1.0, ("dir", -25, 2), (0.3, -0.2, -1.58), 8),
    ]},
    # Crown (air): the peck from higher up, lifted right overhead as you fall and plunged steeply down, front spike first.
    "crown": {"from_rest": True, "head": "pick", "cock": 0.2, "strike": 0.7, "keys": [
        (0.0, (-10, -5), (0.27, -0.14, -1.2)),
        (0.2, (-65, -20), (0.3, 0.06, -1.2)),
        (0.45, (0, 18), (0.26, 0.1, -1.25)),
        (0.62, (45, 32), (0.16, -0.1, -1.2)),
        (1.0, (72, 32), (0.14, -0.44, -1.3), 40),
    ]},

    # Mace movement attacks. Battering (dash): a palm-down stab. The wrist drops so the haft runs on from the forearm,
    # back of the hand up, and the head is driven straight out along it.
    "battering": {"from_rest": True, "wrist": 250.0, "wrist_rest": (0.0, 28.0), "palm": (-0.8, -0.6, 0.0), "head": "maul", "cock": 0.3, "strike": 0.7, "hit": 0.62, "keys": [
        (0.0, (-10, -5), (0.28, -0.16, -1.3), 8),
        (0.3, ("dir", -27, 12), (0.57, -0.35, -1.02), 8),   # turned palm down and drawn back, the head pointed in at them
        (0.55, ("dir", -26, 12), (0.43, -0.265, -1.32), 8),
        (0.7, ("dir", -25, 12), (0.29, -0.18, -1.62), 8),    # driven out along the haft, the head into them
        (1.0, ("dir", -25, 12), (0.3, -0.19, -1.58), 8),    # and on a little
    ]},
    # Rise (slide): an uppercut in a handshake grip. The arm reaches out low with the thumb on top and the haft running
    # on from the forearm, then the head is lifted straight up through them, the palm turned in the whole way.
    "rise": {"from_rest": True, "wrist": 900.0, "wrist_rest": (0.0, 25.0), "palm": (-0.9, 0.0, -0.3), "palm_w": 800, "elbow": 0.75,
             "head": "maul", "cock": 0.3, "strike": 0.72, "fill": 0.05, "hold": 5000, "keys": [
        (0.0, (-10, -5), (0.28, -0.16, -1.3), 8),
        (0.3, ("dir", -8, 8), (0.248, -0.7, -1.6), 8),     # reached out low, the head right down in front (the elbow still bent)
        (0.42, ("dir", -8, 24), (0.24, -0.55, -1.59), 8),
        (0.52, ("dir", -8, 38), (0.228, -0.4, -1.54), 8),   # straight up through the crosshair
        (0.62, ("dir", -8, 50), (0.213, -0.29, -1.48), 8),
        (0.72, ("dir", -8, 62), (0.196, -0.19, -1.41), 8),  # still driving as it passes head height
        (0.86, ("dir", -8, 74), (0.178, -0.08, -1.32), 8),
        (1.0, ("dir", -8, 82), (0.165, -0.01, -1.27), 8),   # carried up high
    ]},
    # Meteor drop (air): the smash from higher up, hauled right back overhead and brought straight down.
    "meteor_drop": {"from_rest": True, "palm": (-1.0, 0.0, 0.0), "head": "maul", "cock": 0.24, "strike": 0.74, "keys": [
        (0.0, (-10, -5), (0.28, -0.16, -1.3), 8),
        (0.24, ("dir", 158, 55), (0.36, 0.06, -1.3), 8),    # up and back over the right shoulder
        (0.48, (0, 18), (0.28, 0.12, -1.35), 8),            # over the top
        (0.66, (62, 24), (0.17, -0.25, -1.35), 8),          # impact on the crosshair
        (1.0, (88, 26), (0.14, -0.52, -1.4), 8),            # carried on down
    ]},
    # ---- Spear: held one-handed a third of the way up, the point always leading. Jab: drawn back to the hip with the
    # shaft levelled at them and punched straight out along it.
    "jab": {"from_rest": True, "head": "spear", "palm": (-0.95, 0.0, 0.3), "cock": 0.3, "strike": 0.7, "hit": 0.62, "keys": [
        (0.0, (-10, -5), (0.3, -0.2, -1.2)),
        (0.3, ("dir", -9, 26), (0.3, -0.7, -0.65), 8),        # drawn back to the hip, the point already on them
        (0.55, ("dir", -7, 17.5), (0.205, -0.43, -1.075), 8),
        (0.7, ("dir", -5, 9), (0.11, -0.16, -1.5), 8),     # the point in on the crosshair
        (1.0, ("dir", -5, 9), (0.11, -0.16, -1.46), 8),      # and on a little
    ]},
    # Overhand: out of the jab the hand comes back up beside the head, the point dipped at them, and drives down
    # and forward onto the crosshair from above.
    "overhand": {"head": "spear", "after": "jab", "palm": (-0.95, 0.0, 0.3), "cock": 0.32, "strike": 0.72, "hit": 0.64, "keys": [
        (0.0, ("dir", -5, 9), (0.11, -0.16, -1.46), 8),
        (0.32, ("dir", -16, -8), (0.5, -0.02, -0.92), 8),   # pulled back higher by the chest, the point dipped
        (0.55, ("dir", -15.5, -7.5), (0.375, -0.06, -1.22), 8),
        (0.72, ("dir", -15, -7), (0.25, -0.1, -1.52), 8),   # driven down onto the crosshair
        (1.0, ("dir", -15, -7), (0.25, -0.1, -1.48), 8),
    ]},
    # Crescent cut (finisher): the shaft swung out level to the right and the head led flat across the whole front
    # at full reach, right to left.
    "spear_cut": {"finisher": True, "whip": True, "palm": (-0.55, 0.55, 0.6), "palm_w": 600, "head": "spear", "after": "overhand", "elbow": 0.6, "elbow_up": -0.7, "cock": 0.3,
                  "strike": 0.76, "fill": 0.05, "hold": 1500, "grip_w": 1500, "wrist": 100.0,
                  "wrist_at": [(0.3, -30, 8), (0.5, -25, 10), (0.68, -5, 25), (1.0, 0, 30)],
                  "bend_at": [(0.3, 105), (0.64, 45), (1.0, 90)],
                  "keys": [
        (0.0, ("dir", -15, -5), (0.25, -0.1, -1.42), 8),
        (0.15, ("dir", 12, 0), (0.3, -0.08, -1.3), 40),
        (0.3, ("dir", 32, 34), (0.52, -0.3, -1.05), 60),
        (0.48, ("dir", 10, 34), (0.32, -0.32, -1.32), 150),
        (0.6, ("dir", 4, 34), (0.14, -0.3, -1.38), 300),
        (0.68, ("dir", -35, 34), (0.03, -0.29, -1.32), 300),
        (0.76, ("dir", -68, 34), (-0.08, -0.28, -1.22), 300),
        (1.0, ("dir", -90, 33), (-0.2, -0.28, -1.1), 150),
    ]},
    # Spear movement attacks. Lunge (dash): the jab drawn further back and driven out to the full length of the arm.
    "lunge": {"from_rest": True, "head": "spear", "palm": (-0.95, 0.0, 0.3), "cock": 0.3, "strike": 0.7, "hit": 0.62, "keys": [
        (0.0, (-10, -5), (0.3, -0.2, -1.2)),
        (0.3, ("dir", -10, 26), (0.3, -0.7, -0.62), 8),
        (0.55, ("dir", -7, 17.5), (0.195, -0.435, -1.09), 8),
        (0.7, ("dir", -5, 9), (0.11, -0.16, -1.5), 8),      # right out at full reach
        (1.0, ("dir", -5, 9), (0.11, -0.16, -1.46), 8),
    ]},
    # Low stab (slide): the point dipped and stabbed low into their legs.
    "vault_stab": {"from_rest": True, "head": "spear", "palm": (-0.95, 0.0, 0.3), "cock": 0.3, "strike": 0.7, "hit": 0.62, "keys": [
        (0.0, (-10, -5), (0.3, -0.2, -1.2)),
        (0.3, ("dir", -10, -3), (0.3, -0.2, -0.9), 8),      # drawn back, the point a little dipped
        (0.55, ("dir", -8, -4), (0.215, -0.16, -1.22), 8),
        (0.7, ("dir", -6, -5), (0.13, -0.12, -1.54), 8),     # in just under the crosshair
        (1.0, ("dir", -6, -6), (0.13, -0.12, -1.5), 8),
    ]},
    # Fall thrust (air): raised overhead and the head chopped straight down the centre.
    "fall_thrust": {"from_rest": True, "head": "spear", "elbow": 0.8, "cock": 0.3, "strike": 0.72, "fill": 0.05, "keys": [
        (0.0, (-10, -5), (0.3, -0.2, -1.2)),
        (0.3, ("dir", 30, 78), (0.3, 0.1, -1.18), 60),      # up over the right shoulder
        (0.5, ("dir", 5, 50), (0.2, 0.04, -1.3), 150),
        (0.65, ("dir", -3, 14), (0.1, -0.14, -1.28), 300),  # the head down through the crosshair
        (0.8, ("dir", -3, -18), (0.1, -0.34, -1.22), 300),
        (1.0, ("dir", 0, -32), (0.12, -0.46, -1.25), 40),   # on down below the view
    ]},
    # Stab down (down): lifted with the point tipped under, and driven steeply down in front of the feet.
    "stab_down": {"from_rest": True, "head": "spear", "palm": (-0.95, 0.0, 0.3), "cock": 0.3, "strike": 0.7, "hit": 0.62, "hold": 5000, "keys": [
        (0.0, (-10, -5), (0.3, -0.2, -1.2)),
        (0.3, ("dir", -6, -22), (0.38, 0.0, -1.02), 8),     # lifted, the point tipped down
        (0.55, ("dir", -6, -22), (0.35, -0.11, -1.3), 8),
        (0.7, ("dir", -6, -22), (0.32, -0.225, -1.57), 8),    # driven down
        (1.0, ("dir", -6, -23), (0.32, -0.24, -1.54), 8),
    ]},
    # ---- Sickle: quick draw cuts with the inner edge, the point leading in. Four moves that run on from each other:
    # a forehand slash (high right to low left, palm down), a backhand (the hand turned palm up so the inner edge
    # leads back across, low left to high right), a reach, hook and pull in to the right hip, then one wide flat
    # backhand sweep across the whole front.
    "fore": {"from_rest": True, "head": "sickle", "cock": 0.3, "strike": 0.72, "fill": 0.05, "keys": [
        (0.0, (-10, -5), (0.3, -0.2, -1.2)),
        (0.3, ("dir", 45, 50), (0.37, 0.0, -1.24), 150, (-0.75, -0.45, -0.5)),     # raised by the right shoulder, blade back
        (0.5, ("dir", 15, 45), (0.3, -0.02, -1.25), 250, (-0.8, -0.5, -0.3)),
        (0.62, ("dir", -22, 18), (0.16, -0.11, -1.2), 250, (-0.8, -0.6, 0.0)),    # inner edge through the crosshair
        (0.8, ("dir", -55, 0), (-0.02, -0.26, -1.2), 150, (-0.6, -0.7, 0.4)),
        (1.0, ("dir", -70, -8), (-0.1, -0.32, -1.2), 60, (-0.4, -0.7, 0.6)),      # drawn through to low on the left
    ]},
    "back": {"head": "sickle", "after": "fore", "turn": [(0.0, 0.0), (0.3, -150.0)], "palm": (-0.7, 0.1, 0.7), "elbow": 0.45,
             "cock": 0.32, "strike": 0.72, "fill": 0.05, "keys": [
        (0.0, ("dir", -70, -8), (-0.1, -0.32, -1.2), 60),
        (0.32, ("dir", -55, 8), (-0.3, -0.27, -1.14), 300, (0.9, 0.3, -0.3)),      # rolled over in the fingers, low and wide on the left
        (0.48, ("dir", -25, 11), (-0.16, -0.22, -1.24), 300, (1.0, 0.2, 0.0)),
        (0.6, ("dir", 10, 14), (0.02, -0.17, -1.26), 300, (1.0, 0.2, 0.0)),        # inner edge back across the crosshair
        (0.72, ("dir", 42, 17), (0.2, -0.13, -1.22), 300, (0.9, 0.2, 0.4)),        # and on out past it
        (0.86, ("dir", 62, 19), (0.3, -0.12, -1.2), 200, (0.8, 0.2, 0.5)),
        (1.0, ("dir", 72, 20), (0.34, -0.12, -1.18), 200, (0.8, 0.2, 0.5)),         # out to the right
    ]},
    # Crescent: the backhand leaves the sickle out on the right, so it rolls back over in the fingers there and comes
    # straight through in one wide flat forehand sweep across the whole front, the inner edge leading all the way.
    "crescent": {"head": "sickle", "after": "back", "turn": [(0.0, -150.0), (0.3, 0.0)], "palm": (0.1, 0.9, 0.4), "elbow": 0.9, "elbow_up": -0.6, "cock": 0.3, "strike": 0.76, "fill": 0.05, "keys": [
        (0.0, ("dir", 72, 20), (0.34, -0.12, -1.18), 200),
        (0.3, ("dir", 62, 10), (0.44, -0.12, -1.2), 60, (-0.6, 0.0, -0.8)),       # right out wide on the right, level
        (0.42, ("dir", 38, 10), (0.36, -0.12, -1.28), 150, (-0.9, 0.0, -0.4)),
        (0.53, ("dir", 5, 10), (0.2, -0.11, -1.3), 300, (-1.0, 0.0, 0.0)),         # flat through the crosshair
        (0.65, ("dir", -40, 10), (-0.02, -0.1, -1.25), 300, (-0.9, 0.0, 0.4)),
        (0.76, ("dir", -78, 10), (-0.2, -0.08, -1.16), 300, (-0.6, 0.0, 0.8)),     # the whole front swept before the cut is spent
        (1.0, ("dir", -100, 8), (-0.3, -0.06, -1.06), 150, (-0.2, 0.0, 0.98)),     # carried level round to the left
    ]},
    # Reap (finisher): a hooking chop. From the end of the sweep on the left the sickle is heaved up and over, rolling in
    # the fingers until the point faces straight down, reared right back over the right shoulder, then brought down point
    # first through the crosshair and on below the view.
    "reap": {"finisher": True, "head": "sickle", "after": "crescent", "turn": [(0.0, 0.0), (0.3, 90.0)], "elbow": 0.4,
             "cock": 0.34, "strike": 0.74, "hit": 0.5, "fill": 0.05, "keys": [
        (0.0, ("dir", -100, 8), (-0.3, -0.06, -1.06), 150),
        (0.34, ("dir", 30, 82), (0.25, 0.2, -1.16), 60, (0.0, -0.3, -0.95)),       # reared back over the right shoulder, the head tipped behind
        (0.5, ("dir", 5, 50), (0.16, 0.08, -1.3), 1000, (0.0, -0.8, -0.6)),        # over the top, point first
        (0.62, ("dir", -5, 15), (0.08, -0.1, -1.25), 1500, (0.0, -1.0, -0.1)),     # down through the crosshair, point straight down
        (0.74, ("dir", -6, -12), (0.08, -0.26, -1.22), 1500, (0.0, -1.0, 0.1)),
        (1.0, ("dir", -6, -32), (0.1, -0.44, -1.2), 400, (0.0, -0.9, 0.4)),        # carried straight on down below the view
    ]},
    # Sickle movement attacks. Passing cut (dash): held out level on the right as you run in, drawn flat across them
    # and left trailing behind on the left.
    "passing": {"from_rest": True, "head": "sickle", "cock": 0.28, "strike": 0.74, "fill": 0.05, "keys": [
        (0.0, (-10, -5), (0.3, -0.2, -1.2)),
        (0.28, ("dir", 58, 15), (0.4, -0.12, -1.27), 15, (-0.6, -0.1, -0.8)),    # out level on the right
        (0.48, ("dir", 30, 15), (0.34, -0.12, -1.3), 120, (-0.9, 0.0, -0.4)),
        (0.6, ("dir", -20, 12), (0.14, -0.1, -1.25), 300, (-1.0, 0.0, 0.0)),       # flat across the crosshair
        (0.74, ("dir", -60, 8), (-0.1, -0.12, -1.2), 300, (-0.8, 0.0, 0.6)),
        (1.0, ("dir", -95, 0), (-0.26, -0.16, -1.1), 100, (-0.3, 0.0, 0.95)),      # trailing out behind on the left
    ]},
    # Hamstring (slide): swung out low on the right and cut flat across the legs, a hand above the floor.
    "hamstring": {"from_rest": True, "head": "sickle", "cock": 0.28, "strike": 0.74, "hit": 0.45, "fill": 0.05, "keys": [
        (0.0, (-10, -5), (0.3, -0.2, -1.2)),
        (0.28, ("dir", 58, 0), (0.4, -0.26, -1.27), 15, (-0.6, -0.1, -0.8)),      # out low on the right
        (0.48, ("dir", 30, 2), (0.34, -0.27, -1.3), 120, (-0.9, 0.0, -0.4)),
        (0.6, ("dir", -20, 2), (0.14, -0.27, -1.25), 300, (-1.0, 0.0, 0.0)),       # flat across the legs
        (0.74, ("dir", -60, 2), (-0.1, -0.27, -1.2), 300, (-0.8, 0.0, 0.6)),
        (1.0, ("dir", -95, 0), (-0.26, -0.28, -1.1), 100, (-0.3, 0.0, 0.95)),
    ]},
    # Falling reap (air): lifted high overhead, hooked steeply down the front of them and pulled in.
    "fall_reap": {"from_rest": True, "head": "sickle", "cock": 0.3, "strike": 0.74, "fill": 0.05, "keys": [
        (0.0, (-10, -5), (0.3, -0.2, -1.2)),
        (0.3, ("dir", 160, 50), (0.3, 0.12, -1.2), 15, (0.0, 0.5, -0.85)),        # up and back overhead
        (0.48, ("dir", 10, 70), (0.2, 0.12, -1.3), 120, (0.0, -0.3, -0.95)),       # over the top
        (0.62, ("dir", -8, 18), (0.06, -0.12, -1.2), 300, (0.0, -0.95, -0.3)),     # inner edge down through the crosshair
        (0.74, ("dir", -8, -20), (0.06, -0.3, -1.15), 300, (0.0, -0.9, 0.45)),
        (1.0, ("dir", -5, -40), (0.1, -0.4, -1.05), 100, (0.0, -0.6, 0.8)),        # hooked down and pulled in
    ]},
    # ---- Grapple strikes: struck off the hook's reel, each unlike the weapon's other five moves.
    # Sickle, rip: from low on the right, hooked up through them and out over the left shoulder, inner edge leading.
    "rip": {"from_rest": True, "head": "sickle", "hold": 1500, "cock": 0.28, "strike": 0.74, "hit": 0.45, "fill": 0.05, "keys": [
        (0.0, (-10, -5), (0.3, -0.2, -1.2)),
        (0.28, ("dir", 48, -14), (0.42, -0.42, -1.2), 60, (-0.6, 0.35, -0.7)),      # dropped low and wide on the right
        (0.46, ("dir", 26, 0), (0.32, -0.34, -1.3), 200, (-0.8, 0.5, -0.3)),
        (0.6, ("dir", -8, 20), (0.15, -0.18, -1.3), 300, (-0.8, 0.6, 0.0)),         # up through the crosshair
        (0.74, ("dir", -38, 40), (0.04, -0.04, -1.24), 300, (-0.7, 0.6, 0.4)),
        (1.0, ("dir", -58, 54), (-0.04, 0.02, -1.16), 100, (-0.5, 0.6, 0.6)),       # out high on the left
    ]},
    # Hatchet, boarding chop: hauled back over the left shoulder on the way in, chopped down across to the low right.
    "boarding": {"from_rest": True, "whip": True, "head": "hatchet", "turn": [(0.0, 0.0), (0.3, 60.0)], "elbow": 0.45, "wrist": 160.0, "hold": 1500,
                 "cock": 0.3, "strike": 0.74, "fill": 0.05, "keys": [
        (0.0, (-10, -5), (0.3, -0.2, -1.2)),
        (0.3, ("dir", -110, 48), (-0.14, 0.04, -1.08), 250, (0.4, 0.1, -0.9)),      # back over the left shoulder
        (0.48, ("dir", -62, 40), (0.02, 0.02, -1.28), 250, (0.6, -0.3, -0.7)),
        (0.61, ("dir", -12, 16), (0.18, -0.1, -1.36), 300, (0.75, -0.6, -0.3)),     # the bit down through the crosshair
        (0.74, ("dir", 18, -8), (0.38, -0.25, -1.3), 300, (0.75, -0.65, 0.1)),
        (1.0, ("dir", 32, -24), (0.5, -0.4, -1.2), 100, (0.7, -0.7, 0.2)),          # on down to the low right
    ]},
    # Spear, joust: couched. The point stays on them the whole way in and the shaft is driven through at full reach.
    "joust": {"from_rest": True, "head": "spear", "palm": (-0.95, 0.0, 0.3), "cock": 0.3, "strike": 0.7, "hit": 0.5, "keys": [
        (0.0, (-10, -5), (0.3, -0.2, -1.2)),
        (0.3, ("dir", -14, 8), (0.36, -0.36, -0.92), 8),      # tucked in level at the side, the point already on them
        (0.55, ("dir", -10, 7), (0.24, -0.25, -1.24), 8),
        (0.7, ("dir", -6, 6), (0.12, -0.14, -1.56), 8),       # driven on through
        (1.0, ("dir", -6, 6), (0.12, -0.14, -1.54), 8),
    ]},
    # War pick, flank spike: swung in level from the right, the front spike buried in their side.
    "flank": {"from_rest": True, "head": "pick", "elbow": 0.6, "elbow_up": -0.7, "hold": 1500, "cock": 0.28, "strike": 0.72, "fill": 0.05, "keys": [
        (0.0, (-10, -5), (0.3, -0.2, -1.2)),
        (0.28, ("dir", 60, 14), (0.54, -0.1, -1.02), 200, (-0.5, 0.0, -0.87)),
        (0.46, ("dir", 42, 12), (0.4, -0.1, -1.24), 300, (-0.8, 0.0, -0.6)),
        (0.6, ("dir", 2, 10), (0.2, -0.11, -1.34), 300, (-1.0, 0.0, 0.0)),          # the spike level into them
        (0.72, ("dir", -30, 8), (0.05, -0.14, -1.28), 300, (-0.9, 0.0, 0.4)),
        (1.0, ("dir", -52, 2), (-0.04, -0.22, -1.18), 150, (-0.7, -0.2, 0.7)),
    ]},
    # Mace, wrecking swing: a backhand hauled flat from far out on the left right across the front.
    "wreck": {"from_rest": True, "whip": True, "head": "maul", "elbow": 0.6, "cock": 0.3, "strike": 0.74, "fill": 0.05, "hold": 1500, "keys": [
        (0.0, (-10, -5), (0.28, -0.16, -1.3), 8),
        (0.3, ("dir", -100, 26), (-0.2, -0.18, -1.08), 8),    # wound right round to the left
        (0.46, ("dir", -62, 26), (-0.04, -0.2, -1.26), 8),
        (0.6, ("dir", -8, 24), (0.18, -0.2, -1.38), 8),       # flat through the crosshair
        (0.74, ("dir", 36, 20), (0.44, -0.2, -1.28), 8),
        (1.0, ("dir", 48, 17), (0.52, -0.21, -1.22), 8),       # carried on round to the right
    ]},
}


def _rot_y(deg):
    import numpy as np
    c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


def _point(name):
    """The striking point in the model's frame: the edge middle / front spike tip, the back of the head, or the
    spike on top of it."""
    hd = HEADS[SWINGS[name]["head"]]
    sw = SWINGS[name]
    return hd["top"] if sw.get("top") else hd["back"] if sw.get("back") else hd["strike"]


def _axis(h):
    """Haft direction (toward the head) and the way its head moves when the angle grows (the vertical form)."""
    import numpy as np
    if h[0] == "dir":
        az, el = math.radians(h[1]), math.radians(h[2])
        return np.array([math.sin(az) * math.cos(el), math.sin(el), -math.cos(az) * math.cos(el)]), None
    a = math.radians(h[0])
    return (_rot_y(h[1]) @ np.array([0, math.cos(a), -math.sin(a)]),
            _rot_y(h[1]) @ np.array([0, -math.sin(a), -math.cos(a)]))


# The arm the weapon is held in (camera space, the forearm's own scale): a shoulder, an upper arm and a forearm, and
# joints that only turn as far as a person's do. Every swing is posed and animated joint by joint, so whatever the
# weapon does, a real arm can do it, in between the keys too: no forearm rolling over, no wrist folding back.
SHOULDER = {"hammer": (0.8, -1.0, 0.2)}       # per grip
UPPER, FORE = 1.2, 0.9
WRIST = (-0.027, -0.0054, -0.036)      # the wrist, off the grip, in the fist's frame (the hand model's forearm joint)
# joint ranges (deg): shoulder turn (+ across to the left), raise, roll of the upper arm; elbow bend; forearm roll
# (pronation / supination, 0 = the resting roll); wrist bend across the palm / back, to the thumb / little finger
LIMITS = [(-100, 45), (-70, 170), (-80, 80), (0, 145), (-75, 75), (-60, 60), (-25, 30)]
KEEP = [8.0, 8.0, 150.0, 8.0, 80.0, 25.0, 25.0]   # how much each joint resists turning from key to key
WRIST_W = 3.0      # a bent wrist looks strained: keep it near straight
ROLL_W = 100.0     # ... and the fist turning about the forearm (per 90 deg, squared)
STEP = 0.04        # the baked swing: one key every this much of the swing (joint-space curve sampled)
# The fist at rest (camera space columns, from the game), per grip, the grip there, and the elbow the forearm runs
# back to (Offhand3D.GRIP_FIX / ELBOW). At rest the forearm is unrolled and the wrist straight: that fixes how the fist sits
# on the forearm, and so the middle of every joint's range.
REST_H = {"hammer": [(-0.317786, 0.234781, 0.918635), (-0.207521, 0.928145, -0.309000), (-0.925174, -0.288832, -0.246230)]}
REST_G = (0.415785, -0.322730, -1.349997)
REST_ELBOW = {"hammer": (1.1, -0.8, -0.95)}


def _R(axis, deg):
    import numpy as np
    c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    if axis == 'x':
        return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])
    if axis == 'y':
        return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


def _arc(a, b):
    """The shortest rotation taking unit a to unit b (matrix)."""
    import numpy as np
    v = np.cross(a, b); c = float(a @ b); s = np.linalg.norm(v)
    if s < 1e-9:
        return np.eye(3)
    k = v / s; K = np.array([[0, -k[2], k[1]], [k[2], 0, -k[0]], [-k[1], k[0], 0]])
    return np.eye(3) + K * s + K @ K * (1 - c)


def _hand_fix(an, roll0):
    """The fist in the forearm's frame (forearm frame: -z runs out to the wrist): its own forearm line back up z."""
    import numpy as np
    return _R('z', roll0) @ _arc(np.array(an) / np.linalg.norm(an), np.array([0.0, 0, 1]))


def fk(q, C, grip):
    """Joint angles -> (grip, fist basis, elbow), camera space."""
    import numpy as np
    az, el, hum, bend, pron, wf, wd = q
    Rs = _R('y', az) @ _R('x', el) @ _R('z', hum)
    S = np.array(SHOULDER[grip])
    E = S + Rs @ np.array([0, 0, -UPPER])
    Rf = Rs @ _R('x', bend)
    W = E + Rf @ np.array([0, 0, -FORE])
    H = Rf @ _R('z', pron) @ _R('x', wf) @ _R('y', wd) @ C
    return W - H @ np.array(WRIST), H, E


def _solve(cost, q0):
    import numpy as np
    from scipy.optimize import minimize
    best = None
    rng = np.random.default_rng(1)
    starts = [np.array(q0, float)] + [np.array([rng.uniform(lo, hi) for lo, hi in LIMITS]) for _ in range(6)]
    for st in starts:
        r = minimize(cost, st, method='L-BFGS-B', bounds=LIMITS)
        if best is None or r.fun < best.fun:
            best = r
    return best.x


_C = {}


def rest_arm(grip):
    """The shoulder, upper-arm roll and elbow bend that put the elbow at REST_ELBOW and the wrist at rest."""
    import numpy as np
    from scipy.optimize import minimize
    if grip not in _C:
        H0 = np.array(REST_H[grip]).T
        w0 = np.array(REST_G) + H0 @ np.array(WRIST); e0 = np.array(REST_ELBOW[grip])
        S = np.array(SHOULDER[grip])

        def cost(q):
            Rs = _R('y', q[0]) @ _R('x', q[1]) @ _R('z', q[2])
            E = S + Rs @ np.array([0, 0, -UPPER]); W = E + Rs @ _R('x', q[3]) @ np.array([0, 0, -FORE])
            return np.sum((E - e0) ** 2) + np.sum((W - w0) ** 2)
        best = min((minimize(cost, [0, 0, h, 60], method='L-BFGS-B', bounds=LIMITS[:4]) for h in range(-80, 81, 40)),
                   key=lambda r: r.fun)
        _C[grip] = list(best.x) + [0.0, 0.0, 0.0]
    return _C[grip]


def hand_fix(head):
    """How the fist sits on the forearm for this head's grip: as it does at rest, with the forearm unrolled."""
    import numpy as np
    grip = HEADS[head]["grip"]
    q = rest_arm(grip)
    Rf = _R('y', q[0]) @ _R('x', q[1]) @ _R('z', q[2]) @ _R('x', q[3])
    return Rf.T @ np.array(REST_H[grip]).T


def _turn(sw, t):
    """How far the weapon is turned in the fist at t, deg about the haft ("turn": [(t, deg), ...], eased from one to
    the next; before the first and after the last it holds). A sickle is rolled in the fingers between a forehand
    and a backhand, so the inner edge can lead either way with the arm where it naturally goes."""
    tk = sw.get("turn")
    if not tk:
        return 0.0
    if t <= tk[0][0]:
        return float(tk[0][1])
    for (t0, a), (t1, b) in zip(tk, tk[1:]):
        if t <= t1:
            f = (t - t0) / (t1 - t0)
            f = f * f * (3 - 2 * f)
            return a + (b - a) * f
    return float(tk[-1][1])


def _sched(tk, t):
    """A value keyed over the swing ([(t, v...), ...]) at t: eased from one key to the next, held outside them."""
    if t <= tk[0][0]:
        return [float(v) for v in tk[0][1:]]
    for k0, k1 in zip(tk, tk[1:]):
        if t <= k1[0]:
            f = (t - k0[0]) / (k1[0] - k0[0])
            f = f * f * (3 - 2 * f)
            return [x + (y - x) * f for x, y in zip(k0[1:], k1[1:])]
    return [float(v) for v in tk[-1][1:]]


def _filled(sw):
    """The swing's keys, with in-betweens added ("fill": one about every this much of the swing) from the first
    key after the start on: the hand along a smooth curve through the authored keys and the haft turning evenly
    between them. Joints run on their own from one key to the next bow the weapon's path; with keys this close a
    flat sweep stays flat."""
    ks = sw["keys"]
    step = sw.get("fill")
    if not step:
        return ks

    def cr(p0, p1, p2, p3, f):
        return 0.5 * ((2 * p1) + (-p0 + p2) * f + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f * f + (-p0 + 3 * p1 - 3 * p2 + p3) * f ** 3)
    out = [ks[0]]
    for i in range(1, len(ks)):
        a, b = ks[i - 1], ks[i]
        if i >= 2 and a[1][0] == "dir" and b[1][0] == "dir":
            pa = ks[i - 2] if i >= 3 and ks[i - 2][1][0] == "dir" else a
            pb = ks[i + 1] if i + 1 < len(ks) and ks[i + 1][1][0] == "dir" else b
            n = int(math.ceil((b[0] - a[0]) / step - 1e-6))
            for j in range(1, n):
                f = j / n
                g = tuple(cr(pa[2][c], a[2][c], b[2][c], pb[2][c], f) for c in range(3))
                h = ("dir", cr(pa[1][1], a[1][1], b[1][1], pb[1][1], f), cr(pa[1][2], a[1][2], b[1][2], pb[1][2], f))
                lw = (a[3] if len(a) > 3 else 60.0) * (1 - f) + (b[3] if len(b) > 3 else 60.0) * f
                key = (a[0] + (b[0] - a[0]) * f, h, g, lw)
                if len(a) > 4 and len(b) > 4:
                    ld = [a[4][c] * (1 - f) + b[4][c] * f for c in range(3)]
                    nn = math.sqrt(sum(c * c for c in ld)) or 1.0
                    key += (tuple(c / nn for c in ld),)
                out.append(key)
        out.append(b)
    return out


_SOLVED = {}


def joints(name):
    """Each authored key as joint angles: the grip and haft as close to the key as the arm gets them, the striking
    side leading the motion, the joints as little turned from the last key (and from the middle of their ranges) as
    they can be. A swing that carries on from another starts in that one's last pose exactly."""
    if name in _SOLVED:
        return _SOLVED[name]
    import numpy as np
    sw = SWINGS[name]
    hd = HEADS[sw["head"]]
    yaw = hd["yaw"]
    C = hand_fix(sw["head"])
    side = -1.0 if sw.get("back") else 1.0
    wr0 = sw.get("wrist_rest", hd.get("wrist_rest", (0.0, 0.0)))     # the wrist angles this head is held at (bend, to the side)
    reach = float(np.linalg.norm(_point(name)))
    sp = np.array(_point(name))
    # the inside of the fist (the curled fingers: the hand model's +x), in the weapon's frame
    palm = _rot_y(yaw) @ np.array([1.0, 0, 0]) if hd.get("palm") or "palm" in sw else None
    palm_to = np.array(sw["palm"]) if "palm" in sw else None
    ks = _filled(sw)
    tips = [np.array(k[2]) + _axis(k[1])[0] * reach for k in ks]
    mid = np.array([(lo + hi) / 2 for lo, hi in LIMITS]); rng = np.array([hi - lo for lo, hi in LIMITS])
    grip = hd["grip"]
    rest = np.array(rest_arm(grip))
    qs = []
    prev = None
    if sw.get("after"):
        prev = joints(sw["after"])[-1]
    for i, key in enumerate(ks):
        t, h, g = key[:3]
        lw = key[3] if len(key) > 3 else 60.0
        y_t, lead = _axis(h)
        if len(key) > 4:             # the way the striking point should face here, given outright
            lead = np.array(key[4], float)
        if lead is None:             # the way the head is travelling here; wound up, the way it is about to go
            lead = tips[min(i + 1, len(ks) - 1)] - tips[i if t == sw["cock"] else max(i - 1, 0)]
        lead = lead - y_t * (lead @ y_t); lead = lead / (np.linalg.norm(lead) or 1.0)
        g_t = np.array(g)
        if i == 0 and (prev is not None or sw.get("from_rest")):   # carried on from the last swing, or
            prev = prev if prev is not None else rest                    # lifted out of the resting pose
            qs.append(prev); continue
        prev = prev if prev is not None else rest
        H_prev = fk(prev, C, grip)[1]
        last = i == len(ks) - 1 and sw.get("finisher")

        yk = yaw + _turn(sw, t)          # the weapon may be turned in the fist for this part of the swing
        palm_k = _rot_y(yk) @ np.array([1.0, 0, 0]) if palm is not None else None

        def cost(q, prev=prev, H_prev=H_prev, last=last, yk=yk, palm=palm_k, t=t):
            gp, H, E = fk(q, C, grip)
            P = H @ _R('y', yk).T
            c = sw.get("grip_w", 400) * np.sum((gp - g_t) ** 2) + 150 * (1 - P[:, 1] @ y_t) + 0.3 * lw * (1 - side * (P[:, 0] @ lead))
            c += sw.get("hold", 800) * np.sum((gp + P[:, 1] * reach - tips[i]) ** 2)    # the head where the key has it, above all
                                                                        # ("hold": how hard; raise it to keep a stroke's line true)
            c += 4000 * max(0.0, HEAD_CLEAR + 0.05 + (gp + P @ sp)[2]) ** 2   # and never into the player's face
            if palm is not None:     # the open palm turned to the player reads wrong: it faces away or side on
                if hd.get("palm"):
                    c += 300 * max(0.0, float((P @ palm) @ (-gp / np.linalg.norm(gp))) - 0.2) ** 2
                if palm_to is not None and t <= sw.get("palm_until", 1.0):      # ... or the way the swing turns it (for as long as it holds it so)
                    c += sw.get("palm_w", 150) * (1 - float((P @ palm) @ palm_to))
            wr = _sched(sw["wrist_at"], t) if "wrist_at" in sw else wr0   # the wrist laid back, then let go through the hit
            c += 2.0 * np.sum(((q - mid) / rng) ** 2) + sw.get("wrist", hd.get("wrist", WRIST_W)) * (((q[5] - wr[0]) / 60) ** 2 + ((q[6] - wr[1]) / 30) ** 2) + 2.0 * (q[4] / 75) ** 2
            if "bend_at" in sw:      # the elbow folded and straightened where the swing asks: the arm driving the head
                c += sw.get("bend_w", 60.0) * ((q[3] - _sched(sw["bend_at"], t)[0]) / 60) ** 2
            # turning the upper arm or forearm over between keys is what reads as twisting: what shows is the
            # fist turning about the forearm, so that costs the most
            c += np.sum(KEEP * ((q - prev) / rng) ** 2) + ROLL_W * (_roll_about(H, H_prev, gp - E) / 90.0) ** 2
            if "elbow" in sw:        # the elbow kept out to the side the arm hangs on, so the forearm comes in from there
                c += 300 * max(0.0, sw["elbow"] - E[0]) ** 2
            if "elbow_up" in sw:     # ... and no lower than this, so it does not drop and lift again mid-swing
                c += 300 * max(0.0, sw["elbow_up"] - E[1]) ** 2
            if "elbow_under" in sw:  # ... or no higher: the elbow dropped under the hand turns the palm in to the left
                c += sw.get("elbow_w", 300) * max(0.0, E[1] - sw["elbow_under"]) ** 2
            if last:                 # a finisher ends near the resting pose it goes back to
                c += np.sum(KEEP * ((q - rest) / rng) ** 2) * 2.0
            return c
        q = _solve(cost, prev)
        qs.append(q); prev = q
    _SOLVED[name] = qs
    return qs


def _roll_about(H, H0, axis):
    """How far (deg) the fist turned from H0 to H about the given axis (the forearm)."""
    import numpy as np
    R = H @ H0.T
    ang = math.acos(np.clip((np.trace(R) - 1) / 2, -1, 1))
    ax = np.array([R[2, 1] - R[1, 2], R[0, 2] - R[2, 0], R[1, 0] - R[0, 1]])
    n = np.linalg.norm(ax)
    if n < 1e-9:
        return 0.0
    return math.degrees(ang) * float(ax / n @ (axis / np.linalg.norm(axis)))


def _hermite(ts, qs, u):
    """Joint angles at u: a cubic through the keys (Catmull-Rom tangents, none at the ends), kept in range."""
    import numpy as np
    n = len(ts)
    i = 0
    while i < n - 2 and u > ts[i + 1]:
        i += 1
    t0, t1 = ts[i], ts[i + 1]
    k = min(max((u - t0) / (t1 - t0), 0.0), 1.0)
    p0, p1 = np.array(qs[i]), np.array(qs[i + 1])
    m0 = (p1 - np.array(qs[i - 1])) / (t1 - ts[i - 1]) * (t1 - t0) if i > 0 else (p1 - p0) * 0.0
    m1 = (np.array(qs[i + 2]) - p0) / (ts[i + 2] - t0) * (t1 - t0) if i + 2 < n else (p1 - p0) * 0.0
    h00 = 2 * k ** 3 - 3 * k ** 2 + 1; h10 = k ** 3 - 2 * k ** 2 + k; h01 = -2 * k ** 3 + 3 * k ** 2; h11 = k ** 3 - k ** 2
    q = h00 * p0 + h10 * m0 + h01 * p1 + h11 * m1
    return np.array([min(max(v, lo), hi) for v, (lo, hi) in zip(q, LIMITS)])


def keys(name):
    """The swing baked for the game: a key every STEP of the way along the joint-space curve (grip, haft, edge,
    elbow), so the game's own smoothing between them follows what the arm does."""
    import numpy as np
    sw = SWINGS[name]
    yaw = HEADS[sw["head"]]["yaw"]
    C = hand_fix(sw["head"])
    ts = [k[0] for k in _filled(sw)]
    qs = joints(name)
    us = sorted(set([round(i * STEP, 4) for i in range(int(round(1 / STEP)) + 1)] + ts))
    out = []
    for u in us:
        q = _hermite(ts, qs, u)
        g, H, E = fk(q, C, HEADS[sw["head"]]["grip"])
        turn = _turn(sw, u)
        P = H @ _R('y', yaw + turn).T
        out.append({"t": u, "grip": [float(c) for c in g], "axis": [float(c) for c in P[:, 1]],
                    "edge": [float(c) for c in P[:, 0]], "elbow": [float(c) for c in E],
                    "q": list(q) + ([turn] if "turn" in sw else [])})
    return out


HEAD_CLEAR = 0.9  # the head never comes nearer the camera than this (m): it would clip into the player
HIT_NEAR = 0.25    # hits count once the striking point comes within this of the crosshair (x half-height of
                   # the view): up close a big enemy fills the screen, and the weapon over your head isn't touching it


def _strike_ndc(name, k):
    import numpy as np
    sp = np.array(_point(name))
    tw = math.tan(math.radians(FOV / 2))
    y = np.array(k["axis"]); x = np.array(k["edge"]); z = np.cross(x, y)
    c = np.array(k["grip"]) + np.c_[x, y, z] @ sp
    return np.array([c[0] / -c[2] / tw, c[1] / -c[2] / tw])


def hit_from(name):
    """Where hits start counting: the first point after the wind-up where the striking point, on its way in,
    comes within HIT_NEAR of the crosshair (keys sampled straight between)."""
    import numpy as np
    sw = SWINGS[name]
    if "hit" in sw:              # a stab comes straight in along the view: on screen it is "there" all the way
        return sw["hit"]
    ks = keys(name)
    pts = [(k["t"], _strike_ndc(name, k)) for k in ks]
    for (t0, a), (t1, b) in zip(pts, pts[1:]):
        if t1 <= sw["cock"]:
            continue
        for i in range(41):
            f = i / 40
            if np.linalg.norm(a + (b - a) * f) <= HIT_NEAR:
                return round(max(t0 + (t1 - t0) * f, sw["cock"]), 2)
    return sw["strike"]


WAVY = 15.0        # a stroke whose heading turns back this far (deg) against its main bend reads as wavy


def swerve(name, ds=0.2):
    """How far (deg) the striking point's fast stroke turns back against its main bend on screen: 0 for a straight
    line or a plain arc, more the more it snakes. A stroke that wanders by accident reads as wavy in play, so `apply`
    and `wavy` name every swing over WAVY. That is a prompt to look, never a bar: a stroke that bends on purpose (a
    whip that flattens through the target and steepens out, like the pick's backhand) is a good animation. Mark it
    "whip": True in its swing and it is listed as meant; nothing stops it being applied either way. Fixes: put the keys' own head positions on one line or arc, add "fill"
    (in-between keys), raise "hold" (how hard the head is kept on its key)."""
    import numpy as np
    sw = SWINGS[name]
    ks = [k for k in keys(name) if k["t"] >= sw["cock"] - 1e-6]
    T = np.array([k["t"] for k in ks]); P = np.array([_strike_ndc(name, k) for k in ks])
    seg = np.linalg.norm(np.diff(P, axis=0), axis=1); sp = seg / np.diff(T)
    i = int(np.argmax(sp)); a = b = i          # the fast part: from the top speed out to 30% of it either side
    while a > 0 and sp[a - 1] > 0.3 * sp.max():
        a -= 1
    while b < len(sp) - 1 and sp[b + 1] > 0.3 * sp.max():
        b += 1
    Q = P[a:b + 2]; s = np.r_[0, np.cumsum(seg[a:b + 1])]
    if s[-1] < 3 * ds:           # a stab: the point hardly moves on screen
        return 0.0
    g = np.linspace(0, s[-1], int(s[-1] / ds) + 1)
    R = np.c_[np.interp(g, s, Q[:, 0]), np.interp(g, s, Q[:, 1])]
    e = np.diff(R, axis=0); t = np.degrees(np.diff(np.unwrap(np.arctan2(e[:, 1], e[:, 0]))))
    return float(min(t[t > 0].sum(), -t[t < 0].sum()))


WOBBLE = 4.0       # ... and so does a haft that tips back this far (deg) against the way it is turning, mid-stroke


def wobble(name):
    """How far (deg) the haft's angle on screen turns back against its main turn over the fast part of the stroke, and how
    far the hand doubles back on itself (screen half-heights, the larger of x and y). The head can ride a true line
    while the hand under it darts about (the arm changing its mind between keys: an elbow coming off straight, the
    upper arm rolling over): that shows as the weapon wiggling. 0, 0 for a clean stroke."""
    import numpy as np
    sw = SWINGS[name]
    ks = [k for k in keys(name) if k["t"] >= sw["cock"] - 1e-6]
    tw = math.tan(math.radians(FOV / 2))
    G = np.array([[k["grip"][0] / -k["grip"][2] / tw, k["grip"][1] / -k["grip"][2] / tw] for k in ks])
    H = np.array([_strike_ndc(name, k) for k in ks])
    T = np.array([k["t"] for k in ks])
    sp = np.linalg.norm(np.diff(H, axis=0), axis=1) / np.diff(T)
    i = int(np.argmax(sp)); a = b = i          # the fast part of the stroke, as in swerve()
    while a > 0 and sp[a - 1] > 0.3 * sp.max():
        a -= 1
    while b < len(sp) - 1 and sp[b + 1] > 0.3 * sp.max():
        b += 1
    G = G[a:b + 2]; H = H[a:b + 2]
    ang = np.degrees(np.unwrap(np.arctan2(H[:, 0] - G[:, 0], H[:, 1] - G[:, 1])))

    def back(v):
        d = np.diff(v)
        return float(min(d[d > 0].sum(), -d[d < 0].sum()))
    return back(ang), max(back(G[:, 0]), back(G[:, 1]))


def wavy(names=None):
    """Print each swing's swerve; returns the names over WAVY."""
    bad = []
    for n in (names or SWINGS):
        w = swerve(n); wb, hb = wobble(n)
        flag = w > WAVY or wb > WOBBLE
        meant = bool(SWINGS[n].get("whip"))
        print("%-13s swerve %5.1f  haft tips back %4.1f  hand doubles back %.2f%s" % (
            n, w, wb, hb, "   (whip: meant)" if flag and meant else "   <-- look at this one" if flag else ""))
        if flag and not meant:
            bad.append(n)
    return bad


def clearance(name):
    """Keys whose head comes nearer the camera than HEAD_CLEAR."""
    import numpy as np
    sp = np.array(_point(name))
    bad = []
    for k in keys(name):
        y = np.array(k["axis"]); x = np.array(k["edge"]); z = np.cross(x, y)
        c = np.array(k["grip"]) + np.c_[x, y, z] @ sp
        if -c[2] < HEAD_CLEAR:
            bad.append((k["t"], round(float(-c[2]), 2)))
    return bad


def check(name):
    """Where the striking point is on screen at each key (x, y: -1..1 of the half-height; 0, 0 = the crosshair)."""
    import numpy as np
    sp = np.array(_point(name))
    tw = math.tan(math.radians(FOV / 2))
    prev = None
    for k in keys(name):
        y = np.array(k["axis"]); x = np.array(k["edge"]); z = np.cross(x, y)
        c = np.array(k["grip"]) + np.c_[x, y, z] @ sp
        g = np.array(k["grip"])
        B = np.c_[x, y, z]
        roll = 0.0
        if prev is not None:
            py, px = prev[:, 1], prev[:, 0]
            ax = np.cross(py, y); sn = np.linalg.norm(ax)
            if sn > 1e-6:
                ax /= sn; a0 = math.atan2(sn, float(py @ y))
                px = px * math.cos(a0) + np.cross(ax, px) * math.sin(a0) + ax * (ax @ px) * (1 - math.cos(a0))
            roll = math.degrees(math.acos(np.clip(px @ x, -1, 1)))
        prev = B
        print("  roll %3.0f" % roll, end="")
        print("  t=%.2f  strike (%+.2f %+.2f)  grip (%+.2f %+.2f)  elbow %s" % (k["t"], c[0] / -c[2] / tw, c[1] / -c[2] / tw,
              g[0] / -g[2] / tw, g[1] / -g[2] / tw, " ".join("%+.2f" % e for e in k["elbow"])))


def rear_joints(name):
    """A swing's "rear" key (haft, grip[, lw[, lead]]) as joint angles: where the arm goes on to from the cocked pose
    while a strike is held (a charge), reared right back for a hard hit. Solved on from the cock, so it is the same
    arm shape drawn further back. None for a swing without one."""
    sw = SWINGS[name]
    if "rear" not in sw:
        return None
    tmp = {k: v for k, v in sw.items() if k not in ("fill", "finisher", "hit", "rear", "whip")}
    tmp["keys"] = [k for k in sw["keys"] if k[0] <= sw["cock"] + 1e-6] + [(1.0,) + tuple(sw["rear"])]
    for k in ("wrist_at", "bend_at"):        # held at the cock: the wrist stays laid back and the elbow folded, not let go
        if k in tmp:
            tmp[k] = [(0.0,) + tuple(_sched(tmp[k], sw["cock"]))]
    SWINGS["__rear"] = tmp
    try:
        q = list(joints("__rear")[-1])
    finally:
        del SWINGS["__rear"]
        _SOLVED.pop("__rear", None)
    return q + ([_turn(sw, sw["cock"])] if "turn" in sw else [])


def gd_literal(name):
    v = lambda a: 'Vector3(%.3f, %.3f, %.3f)' % tuple(a)
    sw = SWINGS[name]
    rear = rear_joints(name)
    extra = ', "back": 1' if sw.get("back") else ', "top": 1' if sw.get("top") else ''
    if rear is not None:
        extra += ', "rear": [%s]' % ', '.join('%.2f' % a for a in rear)
    rows = ['"track": {"cock": %.2f, "strike": %.2f, "hit": %.2f%s},' % (sw["cock"], sw["strike"], hit_from(name), extra),
            '"track3d": [   # authored in tools/models/swings/swings.py: camera-space grip, haft, edge, elbow; joints (ArmRig)']
    hand = HEADS[sw["head"]].get("hand", 0.0)     # the game's keys hold the model's grip point, below the hand
    for k in keys(name):
        g = [c - a * hand for c, a in zip(k['grip'], k['axis'])]
        rows.append('\t{"t": %.2f, "grip": %s, "axis": %s, "edge": %s, "elbow": %s, "q": [%s]},' % (
            k['t'], v(g), v(k['axis']), v(k['edge']), v(k['elbow']), ', '.join('%.2f' % a for a in k['q'])))
    return '\n'.join(rows) + '\n],'


def apply():
    """Write every swing into its shape in weapon_movesets.gd (replacing what was there)."""
    s = open(MOVESETS).read()
    for name in SWINGS:
        m = re.search(r'\n\t"%s": \{[^\n]*\n' % re.escape(name), s)
        if not m:
            raise SystemExit("no shape " + name)
        end = s.index('\n\t},', m.end())
        body = s[m.end():end]
        body = re.sub(r'\t\t"track": \{[^\n]*\n', '', body)
        body = re.sub(r'\t\t"track3d": \[.*?\n\t\t\],(\n|$)', '', body + '\n', flags=re.S)
        lit = ''.join('\t\t' + l + '\n' for l in gd_literal(name).split('\n'))
        s = s[:m.end()] + body.rstrip('\n') + '\n' + lit.rstrip('\n') + s[end:]
    open(MOVESETS, 'w').write(s)
    arm_data()
    bad = [n for n in SWINGS if not SWINGS[n].get("whip") and (swerve(n) > WAVY or wobble(n)[0] > WOBBLE)]
    if bad:
        print("Strokes to look at (see swerve(); mark a meant one \"whip\": True): " + ", ".join(bad))


def arm_data():
    """The arm's measurements, the fist on the forearm and the resting joints, into ArmRig (arm_rig.gd)."""
    import numpy as np
    v = lambda a: 'Vector3(%.6f, %.6f, %.6f)' % tuple(a)
    C = np.array(hand_fix("pick"))       # every head is held in the hammer grip
    rest = rest_arm("hammer")
    lines = ['const SHOULDER := %s' % v(SHOULDER["hammer"]), 'const UPPER := %.6f' % UPPER, 'const FORE := %.6f' % FORE,
             'const WRIST := %s' % v(WRIST),
             'const FIX := Basis(%s, %s, %s)' % (v(C[:, 0]), v(C[:, 1]), v(C[:, 2])),
             'const REST := [%s]' % ', '.join('%.6f' % a for a in rest),
             'const LIMITS := [%s]' % ', '.join('Vector2(%d, %d)' % lh for lh in LIMITS)]
    path = os.path.join(os.path.dirname(MOVESETS), 'arm_rig.gd')
    s = open(path).read()
    a = s.index('\n', s.index('# --- generated by swings.py')) + 1
    b = s.index('# --- end generated ---')
    open(path, 'w').write(s[:a] + '\n'.join(lines) + '\n' + s[b:])


def render(name, N):
    import bpy
    if SWINGS[name]["head"] != "hatchet":
        raise SystemExit("render: hatchet swings only (the preview rig has the short haft)")
    HAND_YAW = HEADS["hatchet"]["yaw"]
    from mathutils import Vector, Matrix, Quaternion
    KEYS = keys(name)
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    G = bpy.data.objects.new('GodotSpace', None); sc.collection.objects.link(G)
    G.rotation_euler = (math.radians(90), 0, 0)          # Godot (y-up) space inside Blender (z-up)

    def imp(path, parent):
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=path)
        new = [o for o in bpy.data.objects if o not in before]
        w = bpy.data.objects.new('wrap', None); sc.collection.objects.link(w)
        w.parent = parent; w.rotation_euler = (math.radians(-90), 0, 0)   # undo the importer's y-up -> z-up
        for o in new:
            if o.parent is None:
                o.parent = w
        return w, new

    pivot = bpy.data.objects.new('pivot', None); sc.collection.objects.link(pivot); pivot.parent = G
    model = bpy.data.objects.new('model', None); sc.collection.objects.link(model); model.parent = pivot
    model.location = (0, 0.36, 0)                         # the grip sits on the pivot
    imp(M + 'weapons/haft_wood.glb', model); imp(M + 'weapons/head_hatchet.glb', model)
    hand = bpy.data.objects.new('hand', None); sc.collection.objects.link(hand); hand.parent = pivot
    hand.rotation_mode = 'QUATERNION'
    hand.rotation_quaternion = Quaternion((0, 1, 0), math.radians(HAND_YAW))
    hw, hnew = imp(M + 'hands/hand_guardian_r.glb', hand)
    fore = [o for o in hnew if o.name.startswith('Forearm')][0]
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); sc.collection.objects.link(cam); cam.parent = G
    cam.data.sensor_fit = 'VERTICAL'; cam.data.angle = math.radians(34); cam.data.clip_start = 0.05
    sc.camera = cam
    for rot, e, col in (((-38, -35, 0), 3.0, (1, 0.82, 0.62)), ((-15, 150, 0), 1.4, (0.55, 0.65, 1.0))):
        l = bpy.data.objects.new('l', bpy.data.lights.new('l', 'SUN')); sc.collection.objects.link(l); l.parent = G
        l.rotation_euler = [math.radians(a) for a in rot]; l.data.energy = e; l.data.color = col
    sc.world = bpy.data.worlds.new('w')
    bg = [n for n in sc.world.node_tree.nodes if n.type == 'BACKGROUND']
    if bg: bg[0].inputs['Color'].default_value = (0.45, 0.36, 0.3, 1)
    else: sc.world.color = (0.45, 0.36, 0.3)
    for m in bpy.data.materials:
        for n in (m.node_tree.nodes if m.use_nodes else []):
            if n.type == 'BSDF_PRINCIPLED': n.inputs['Metallic'].default_value = min(n.inputs['Metallic'].default_value, 0.3)
    sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = 12; sc.cycles.use_denoising = False
    sc.render.resolution_x, sc.render.resolution_y = 960, 540
    sc.render.film_transparent = False
    S = 0.95
    # drop the black outline shells (Cycles can't cull them like the game does)
    import bmesh
    for o in [o for o in bpy.data.objects if o.type == 'MESH']:
        idx = [i for i, sl in enumerate(o.material_slots) if sl.material and sl.material.name.lower().startswith('outline')]
        if idx:
            bm = bmesh.new(); bm.from_mesh(o.data)
            bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index in idx], context='FACES')
            bm.to_mesh(o.data); bm.free()
    ARM_R = Vector((-0.18, -0.42, -1.0)).normalized()
    WR = Vector((-0.03, -0.006, -0.04))
    fore_rest = fore.matrix_basis.copy()

    def basis(axis, edge):
        y = Vector(axis).normalized(); x = Vector(edge); x = (x - y * x.dot(y)).normalized(); z = x.cross(y)
        return Matrix((x, y, z)).transposed()

    def key_at(t):
        ks = KEYS
        for i in range(len(ks) - 1):
            if ks[i]['t'] <= t <= ks[i + 1]['t']:
                a, b = ks[i], ks[i + 1]; k = (t - a['t']) / (b['t'] - a['t']); k = k * k * (3 - 2 * k)
                qa = basis(a['axis'], a['edge']).to_quaternion(); qb = basis(b['axis'], b['edge']).to_quaternion()
                lp = lambda u, v: Vector(u).lerp(Vector(v), k)
                return lp(a['grip'], b['grip']), qa.slerp(qb, k), lp(a['elbow'], b['elbow'])
        a = ks[-1]; return Vector(a['grip']), basis(a['axis'], a['edge']).to_quaternion(), Vector(a['elbow'])

    for f in range(N):
        t = f / (N - 1)
        g, q, elbow = key_at(t)
        pivot.matrix_basis = Matrix.LocRotScale(g, q, Vector((S, S, S)))
        fore.matrix_basis = fore_rest
        bpy.context.view_layer.update()
        # aim the forearm (pivoting at the wrist) at the elbow
        Gm = G.matrix_world
        wrist_w = fore.matrix_world.translation
        arm_now = (hand.matrix_world.to_3x3() @ ARM_R).normalized()
        want = ((Gm @ elbow) - wrist_w).normalized()
        rq = arm_now.rotation_difference(want)
        mw = fore.matrix_world.copy()
        new = Matrix.Translation(wrist_w) @ rq.to_matrix().to_4x4() @ Matrix.Translation(-wrist_w) @ mw
        fore.matrix_world = new
        bpy.context.view_layer.update()
        sc.render.filepath = os.path.join(OUT, 'frame_%02d.png' % f)
        bpy.ops.render.render(write_still=True)



if __name__ == '__main__':
    cmd = sys.argv[1] if len(sys.argv) > 1 else ''
    if cmd == 'render':
        render(sys.argv[2], int(sys.argv[3]) if len(sys.argv) > 3 else 9)
    elif cmd == 'apply':
        apply()
    elif cmd == 'wavy':
        wavy(sys.argv[2:])
    elif cmd == 'check':
        for n in (sys.argv[2:] or SWINGS):
            print(n, "head too near the camera at %s" % clearance(n) if clearance(n) else ""); check(n)
    else:
        for n in SWINGS:
            print(n); print(gd_literal(n))
