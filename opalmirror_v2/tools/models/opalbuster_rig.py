"""Opalbuster in 3D (Amethyst, floors 5-6), after the sprite (`assets/sprites/opalbuster.png`).

    python3 tools/models/opalbuster_rig.py [out_dir] [--check]     (needs numpy, Pillow, scipy, scikit-image and bpy)

Writes opalbuster.glb (default: assets/models/enemies/).

Drayton, Dec 21 2026: the model before this was the drawing cut into rigid balloons; he asked for a redesign, sculpted. The
body is one skin that bends (`opalbuster_body`), with a horned skull for a face (`opalbuster_face`), and keeps the drawing's
stance and places: a hunched brute leaning to its left, small head sunk between huge shoulders, long arms ending in clubs of
crystal, bowed legs. This file has the skeleton, puts the parts on it and makes the clips.

    Hips                    the pelvis; carries the legs and the trunk
      Torso                 the trunk and the hump; BackShard, the crest of crystal down its back
        Head > Jaw          the face, with HeadCrystals; the jaw drops to roar
        ShoulderR > ForeR   (R = its right, -X, on the viewer's left) upper arm, and forearm with the club; ClubCrystalsR
        ShoulderL > ForeL
    HeldShard               the crystal he knocks out of the floor and hammers at you (scaled to nothing until then)
      LegR > ShinR > FootR, LegL > ShinL > FootL        (feet are planted by a small two-bone solve)
    Body                    the skin, on the twelve joints from Hips to FootL

The model faces +Z with its origin on the floor. Clips (game anims in brackets): idle [walk while standing], walk,
slam [slam], charge_windup [charge_windup], charge [charge], throw [throw], stunned [stunned], leap_windup and
leap_air [the leap's charge_windup and charge], land [land], die, die_heavy.
"""
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import amethyst_kit
import opalbuster_body
import opalbuster_face
import opalbuster_head
from clip_kit import FPS, Curves, jolt
from glb_kit import Anim, Material, Mesh, Node, quat, quat_mul, trs_matrix, write_glb

HERE = os.path.dirname(os.path.abspath(__file__))
M_PER_PX = 0.0225             # the sprite's pixel_size in the scene: the model is the size the sprite was
GROUND = 184.0                # sprite row the feet stand on (the bottom edge of the last row)
CX = 115.0                    # sprite x at the model's x = 0 (between the feet)
OUTLINE = 0.02                # baked hull outline, metres (the game replaces it with its own)
TAU = 2 * math.pi
HEAD_FWD = 7.0                # px the head stands forward of the shoulders, on its neck
HEAD_S = 1.12                 # big enough to lead between those shoulders,
HEAD_SHIFT = (0.0, -0.06, 0.05)   # set lower and further forward (metres), hunched between the shoulders
JAW_REST = 13.0               # degrees the jaw always hangs open past each clip's own pose: it breathes through its mouth

# ---- the joints, in sprite pixels (x, y, z)
J = {
    'Hips': (118, 112, 0), 'Torso': (118, 106, -2),
    'Head': (137, 86, 20 + HEAD_FWD),
    'Jaw': (137, 90, 22 + HEAD_FWD),          # hinged behind the mouth, so it drops down and back
    'ShoulderR': (106, 72, 10), 'ForeR': (81, 100, 15),
    'ShoulderL': (156, 76, 10), 'ForeL': (160, 114, 15),
    'LegR': (95, 114, 0), 'ShinR': (92, 139, 5), 'FootR': (93, 171, 0),
    'LegL': (124, 114, 0), 'ShinL': (141, 143, 5), 'FootL': (132, 171, 0),
    'BackShard': (140, 74, -4), 'HeldShard': (170, 132, 26),
}
PARENT = {'Hips': None, 'Torso': 'Hips', 'Head': 'Torso', 'Jaw': 'Head', 'ShoulderR': 'Torso', 'ForeR': 'ShoulderR',
          'ShoulderL': 'Torso', 'ForeL': 'ShoulderL', 'BackShard': 'Torso', 'HeldShard': None,
          'LegR': 'Hips', 'ShinR': 'LegR', 'FootR': 'ShinR', 'LegL': 'Hips', 'ShinL': 'LegL', 'FootL': 'ShinL'}


def px(p):
    """Sprite pixels (x, y, z) -> model metres."""
    return np.array([(p[0] - CX) * M_PER_PX, (GROUND - p[1]) * M_PER_PX, p[2] * M_PER_PX])


# ===================================================================== the Opalbuster
def build():
    """The skeleton (plain nodes at the joints J), the sculpted body skinned to it, and the rigid parts that ride on it:
    head, jaw and every crystal. A joint's `pts` are the body's points that follow it, in its own space: what the solvers
    and the floor checks go by."""
    root, nodes = Node('Opalbuster'), {}
    for k in ('Hips', 'Torso', 'Head', 'Jaw', 'ShoulderR', 'ForeR', 'ShoulderL', 'ForeL',
              'LegR', 'ShinR', 'FootR', 'LegL', 'ShinL', 'FootL'):
        par = PARENT[k]
        nodes[k] = Node(k, t=tuple(px(J[k]) - (px(J[par]) if par else 0)))
        (nodes[par] if par else root).add(nodes[k])
    skin, sculpt, pts = opalbuster_body.body(opalbuster_body.BONES, OUTLINE)
    root.add(Node('Body', skin, skin=[nodes[b] for b in opalbuster_body.BONES]))
    for b in opalbuster_body.BONES:
        nodes[b].pts = pts[b] - px(J[b])

    mats = opalbuster_head.materials()
    nodes['Head'].mesh, nodes['Jaw'].mesh, crown = opalbuster_face.head(mats, px(J['Jaw']) - px(J['Head']), OUTLINE)
    nodes['Head'].t = nodes['Head'].t + np.asarray(HEAD_SHIFT)      # smaller, lower and further forward: hunched
    nodes['Head'].s = nodes['Head'].s * HEAD_S
    nodes['Head'].add(Node('HeadCrystals', crown))                  # its horns
    roots = []                                                      # where crystals stand on the body, for the light in its skin
    nodes['Torso'].add(Node('BackShard', opalbuster_body.ridge_crystals(sculpt, mats, px(J['Torso']), OUTLINE, roots)))
    # the crystal it tears out of the floor and throws (Drayton, Dec 21 2026): a wall amethyst like the old cave floors'
    # (and like the thrown crystal and the pillar it grows into in game), held in the left fist
    root.add(Node('HeldShard', amethyst('HeldShard', mats), t=(0, 0, 0), s=(0.001,) * 3))         # (in the model's own space: it is never held)
    for sd in 'RL':
        a, b = 'Shoulder' + sd, 'Fore' + sd
        nodes[a].add(Node('ShoulderCrystals' + sd, opalbuster_body.shoulder_crystals(sculpt, mats, sd, px(J[a]), OUTLINE, roots)))
        nodes[b].add(Node('ClubCrystals' + sd, opalbuster_body.club_crystals(sculpt, mats, sd, px(J[b]), OUTLINE, roots)))
    for nd in walk_nodes(root):                                     # a long point goes into the floor the body falls on:
        if nd.name == 'BackShard' or nd.name.startswith('ShoulderCrystals'):     # it doesn't hold the body up
            nd.pts = nd.mesh.stub
    amethyst_kit.soak(skin, sculpt, roots, opalbuster_body.SOAK, opalbuster_body.FOLDS, lambda p: opalbuster_body.on_stone(sculpt, p),
                      opalbuster_body.SOAK_TONES, opalbuster_body.SOAK_SHINES, keep=True)
    return root


def amethyst(name, mats):
    """The crystal he hammers at you: a great six-sided spear, pointed both ends, lying along +z, with splinters at its waist
    (the game's ThrownAmethyst is the same shape, and takes over as he strikes it)."""
    rng = np.random.default_rng(11)
    m = Mesh(name, OUTLINE)
    amethyst_kit.point(m, mats['shard'], (0, 0, -0.1), (0, 0, 1), 0.17, 0.72, 611)
    amethyst_kit.point(m, mats['shard_dark'], (0, 0, 0.0), (0, 0, -1), 0.15, 0.42, 612)
    for k in range(5):
        a = TAU * k / 5 + 0.4
        d = np.array([math.cos(a) * 0.8, math.sin(a) * 0.8, 1.0 if k % 2 else -0.7])
        amethyst_kit.point(m, mats['shard'], (math.cos(a) * 0.05, math.sin(a) * 0.05, -0.08), d / np.linalg.norm(d), 0.065, rng.uniform(0.26, 0.38), 613 + k)
    return m


# ===================================================================== posing
# rest joint places, in metres
HIP = {s: px(J['Leg' + s]) for s in 'RL'}
KNEE = {s: px(J['Shin' + s]) for s in 'RL'}
ANKLE = {s: px(J['Foot' + s]) for s in 'RL'}
L_THIGH = {s: float(np.linalg.norm((KNEE[s] - HIP[s])[1:])) for s in 'RL'}
L_SHIN = {s: float(np.linalg.norm((ANKLE[s] - KNEE[s])[1:])) for s in 'RL'}
STAND = {s: (ANKLE[s][1], ANKLE[s][2]) for s in 'RL'}


def clamp01(x):
    return min(max(x, 0.0), 1.0)


def ease(x):
    x = clamp01(x)
    return x * x * (3 - 2 * x)


def ramp(t, a, b):
    return ease((t - a) / (b - a))


def bump(t, a, b):
    return math.sin(math.pi * clamp01((t - a) / (b - a)))


def snap(t, a, b):
    """Fast in (a quick strike): accelerating, no ease at the end."""
    x = clamp01((t - a) / (b - a))
    return x * x


def lerp(a, b, k):
    return a + (b - a) * k


def leg_ik(side, hips_t, ankle, foot_pitch=0.0):
    """Planar (y-z) two-bone solve: thigh and shin X rotations (offsets from rest) that put the ankle at `ankle`
    (y, z, model space) with the hips moved by hips_t. Knees bend forward. Returns (thigh, shin, foot) degrees."""
    H, K, A = HIP[side], KNEE[side], ANKLE[side]
    lt, ls = L_THIGH[side], L_SHIN[side]
    hip = np.array([H[1] + hips_t[1], H[2] + hips_t[2]])
    d = np.asarray(ankle, float) - hip
    dist = float(np.clip(np.linalg.norm(d), 0.2, lt + ls - 1e-4))
    a1 = math.acos(np.clip((lt ** 2 + dist ** 2 - ls ** 2) / (2 * lt * dist), -1, 1))
    base = math.atan2(d[1], d[0])
    th = base - a1                                    # knee to +Z
    knee = hip + lt * np.array([math.cos(th), math.sin(th)])
    sv = np.asarray(ankle, float) - knee
    sh = math.atan2(sv[1], sv[0])
    th0 = math.atan2(K[2] - H[2], K[1] - H[1])
    sh0 = math.atan2(A[2] - K[2], A[1] - K[1])
    t_off = math.degrees(th - th0)
    s_off = math.degrees(sh - sh0) - t_off
    return t_off, s_off, foot_pitch - t_off - s_off


def legs(f, hips_t, r_ankle, l_ankle, r_pitch=0.0, l_pitch=0.0):
    """Plant both feet: ankles given as (y, z) in model space."""
    for side, an, pitch in (('R', r_ankle, r_pitch), ('L', l_ankle, l_pitch)):
        a, b, c = leg_ik(side, hips_t, an, pitch)
        f['Leg' + side] = {'r': (a, 0, 0)}
        f['Shin' + side] = {'r': (b, 0, 0)}
        f['Foot' + side] = {'r': (c, 0, 0)}


def at(side, dy=0.0, dz=0.0):
    return (ANKLE[side][1] + dy, ANKLE[side][2] + dz)


def base_pose(hips=(0, 0, 0), torso=(0, 0, 0), head=(0, 0, 0), jaw=0.0, arm_r=(0, 0, 0), arm_l=(0, 0, 0),
              fore_r=(0, 0, 0), fore_l=(0, 0, 0), hips_r=(0, 0, 0)):
    return {'Hips': {'t': tuple(hips), 'r': tuple(hips_r)}, 'Torso': {'r': tuple(torso)}, 'Head': {'r': tuple(head)},
            'Jaw': {'r': (jaw + JAW_REST, 0, 0)}, 'ShoulderR': {'r': tuple(arm_r)}, 'ShoulderL': {'r': tuple(arm_l)},
            'ForeR': {'r': tuple(fore_r)}, 'ForeL': {'r': tuple(fore_l)}}


def breathe(t, period=3.0):
    return math.sin(TAU * t / period)


# ---- posing from keys
# Each key is (time, pose, curve into it). A pose names only what moves; the rest carries over from the pose before.
# Channels: hips (xyz m), hips_r, torso, head (xyz deg), jaw, arm_r, arm_l (xyz deg), fore_r, fore_l (deg),
# foot_r, foot_l ((dy, dz) m from the ankle's rest spot, pitch deg).
REST = {'hips': (0, -0.12, -0.03), 'hips_r': (0, 0, 0), 'torso': (13, 0, 0), 'head': (-11, 0, 0), 'jaw': 2.0, 'arm_r': (-12, 0, -4),   # `idle`'s
        'arm_l': (-15, 0, 4), 'fore_r': -10.0, 'fore_l': -10.0, 'foot_r': (0, 0, 0), 'foot_l': (0, 0, 0)}
# overlap: the hips start a move, the trunk follows, then the shoulders, the clubs drag behind and the head and jaw settle
# last (seconds each channel runs behind the keys), so no two parts start or stop together. The left arm trails the right.
LAG = {'hips': -0.035, 'hips_r': -0.035, 'torso': 0.0, 'arm_r': 0.03, 'arm_l': 0.05, 'fore_r': 0.065, 'fore_l': 0.085,
       'head': 0.045, 'jaw': 0.07}


def keyed(keys, hits=(), jolts=(), lag=LAG):
    """fn(t) from [(time, pose, curve)], curve 'ease' (comes to rest at the pose), 'flow' (passes through it: a breakdown
    in the middle of a move, no stop), 'snap' (accelerating: a blow), 'out' (fast then settling) or 'hold'.
    `hits`: times when a blow or a contact lands, where every channel is exactly on its key. `jolts`: (time, strength)
    of the shudders that run up through the body. (Overlap, flow and jolts: Dec 21 2026, from the enemy animation skill;
    before, every joint stopped on the same frame at every key.)"""
    curves = Curves(REST, keys, hits, lag)

    def fn(t):
        q = curves(t)
        j, j2 = sum(jolt(t, at_, k) for at_, k in jolts), sum(jolt(t - 0.04, at_, k) for at_, k in jolts)
        q['torso'] = q['torso'] + np.array([-5.0 * j, 0, 0])
        q['head'] = q['head'] + np.array([9.0 * j2, 0, 2.5 * j2])
        q['jaw'] = q['jaw'] + 9.0 * abs(j2)
        q['fore_r'], q['fore_l'] = q['fore_r'] - 5.0 * j2, q['fore_l'] - 5.0 * j2
        v = {c: tuple(float(x) for x in q[c]) for c in q}
        f = base_pose(hips=v['hips'], hips_r=v['hips_r'], torso=v['torso'], head=v['head'], jaw=v['jaw'][0],
                      arm_r=v['arm_r'], arm_l=v['arm_l'], fore_r=(v['fore_r'][0], 0, 0), fore_l=(v['fore_l'][0], 0, 0))
        fr, fl = v['foot_r'], v['foot_l']
        legs(f, f['Hips']['t'], at('R', fr[0], fr[1]), at('L', fl[0], fl[1]), fr[2], fl[2])
        return f
    return fn


def blend_frames(a, b, k):
    """Frame a turned k of the way into frame b."""
    out = {}
    for n in set(a) | set(b):
        out[n] = {c: tuple(lerp(x, y, k) for x, y in zip(a.get(n, {}).get(c, d), b.get(n, {}).get(c, d)))
                  for c, d in (('t', (0, 0, 0)), ('r', (0, 0, 0)))}
    return out


# ---------------------------------------------------------------- clips
IDLE_T = 6.0


def idle(t):
    """Heavy breathing, two breaths a loop, while its weight rolls slowly from one foot to the other: the chest swells
    first, the shoulders ride up on it, the clubs and the jaw follow a beat later; the head keeps watch, one way and then
    the other, against the sway."""
    w = TAU * t / IDLE_T
    b, b1, b2 = (math.sin(2 * w - d) for d in (0.0, 0.35, 0.8))
    s, s1 = math.sin(w), math.sin(w - 0.5)
    look = 9 * math.sin(w - 0.9) + 4 * math.sin(2 * w + 0.4)
    hips_t = (0.055 * s, -0.13 - 0.018 * b - 0.015 * abs(s), -0.04)
    f = base_pose(hips=hips_t, hips_r=(0, 2 * s, 2.0 * s), torso=(15 + 2.6 * b, -2.5 * s1, -3.0 * s1),
                  head=(-13 - 2.4 * b1, look, -2.5 * s1), jaw=2.5 + 3 * max(0.0, b2),
                  arm_r=(-15 - 2.2 * b1, 0, -7 - 2.2 * b1 - 2 * s1), arm_l=(-19 - 2.2 * b1, 0, 6 + 2.2 * b1 - 2 * s1),
                  fore_r=(-12 + 3 * b2, 0, 0), fore_l=(-12 + 3 * math.sin(2 * w - 1.1), 0, 0))
    legs(f, hips_t, STAND['R'], STAND['L'])
    return f


WALK_T = 0.9
STRIDE = 0.5                  # the ankle's travel either side of its rest spot: 1 m a step, 2.1 m/s at 1x (2.6 m/s at the
STANCE = 0.55                 # scene's model_scale 1.25: its move_ref_speed), so at its 3.4 m/s chase it plays 1.3x
KNUCKLE_LEAN = 30.0           # the knuckle-walk: the trunk pitched this far forward over the clubs (degrees)
KNUCKLE_SINK = 0.28           # the hips this far down
KNUCKLE_X = {'R': -1.3, 'L': 1.4}    # where the fists land either side (the drawing's shoulders aren't symmetric)
KNUCKLE_Y = 0.04              # the club's lowest point this high as it bears down (its crystals bite into the floor)
KNUCKLE_Z = {'R': 0.6, 'L': 0.85}              # the middle of a fist's stance, in front of the hips
KNUCKLE_STRIDE = STRIDE       # each way from the middle: the fists keep pace with the feet
KNUCKLE_STANCE = STANCE
KNUCKLE_LIFT = 0.32
KNUCKLE_LAG = 0.25            # each fist lands a quarter cycle after the foot on its side
KNUCKLE_N = 36                # the arms are solved at this many points round the cycle
ARM_SEEDS = ([-30, 0, 0, -40], [-30, 40, -20, -40], [-10, 0, -10, -80], [-40, 20, 0, 0], [20, 0, 0, -70])   # right arm; mirrored for the left
ELBOW = {'R': (-100.0, 10.0), 'L': (-100.0, 10.0)}  # the elbows' range from the drawing's pose
ELBOW_BACK = 0.15              # m each elbow stays behind the line from shoulder to fist (Drayton, Dec 24 2026: the right one bent
                               # forward, "backwards in a weird way", in the walk and the gallop)
SHOULDER_YAW = 60.0           # and how far a shoulder turns about the arm's own length: past this the arm is wrung round


def foot_cycle(side, u):
    """(y, z, pitch) of an ankle over one walk cycle: 0..STANCE planted and moving back, then the swing forward."""
    u %= 1.0
    if u < STANCE:
        z = STRIDE - 2 * STRIDE * (u / STANCE)
        return ANKLE[side][1], ANKLE[side][2] + 0.04 + z, 6 * (1 - ramp(u, 0.0, 0.12)) - 18 * ramp(u, STANCE - 0.12, STANCE)
    k = (u - STANCE) / (1 - STANCE)
    z = -STRIDE + 2 * STRIDE * ease(k)
    return ANKLE[side][1] + 0.26 * math.sin(math.pi * k ** 0.8), ANKLE[side][2] + 0.04 + z, lerp(-18, 6, ease(k))


def club_cycle(side, u):
    """(x, y, z) of a club's fist over one walk cycle, model space: KNUCKLE_STANCE planted on its crystals and moving
    back at the feet's speed, then lifted and swung forward."""
    u %= 1.0
    x = KNUCKLE_X[side]
    if u < KNUCKLE_STANCE:
        k = u / KNUCKLE_STANCE
        return x, KNUCKLE_Y, KNUCKLE_Z[side] + KNUCKLE_STRIDE * (1 - 2 * k)
    k = (u - KNUCKLE_STANCE) / (1 - KNUCKLE_STANCE)
    return (x * (1 - 0.12 * math.sin(math.pi * k)), KNUCKLE_Y + KNUCKLE_LIFT * math.sin(math.pi * k ** 0.7),
            KNUCKLE_Z[side] + KNUCKLE_STRIDE * (2 * ease(k) - 1))


def aim_fist(f, side, target, floor=0.02):
    """Ways to hold the arm (shoulder xyz and elbow, degrees) that put the club's far end over `target` (model space; its
    y is for the forearm's lowest point, which is what touches the floor) with no part of the forearm under `floor` and
    both joints in their range. The arm has more than one solution: returns [(how badly it misses, angles)]."""
    from scipy.optimize import minimize
    key, fk_ = 'Shoulder' + side, 'Fore' + side
    root = _root()
    tip = _club_tip(side)
    pts = _MESH_PTS[fk_][::max(1, len(_MESH_PTS[fk_]) // 300)]
    goal = np.asarray(target, float)
    lo, hi = ELBOW[side]

    def cost(r, pull):
        g = {**f, key: {**f[key], 'r': tuple(r[:3])}, fk_: {'r': (r[3], 0, 0)}}
        T = fk(root, g)
        W = T[fk_]
        p = (W @ tip)[:3]
        arm, up = p - T[key][:3, 3], W[:3, 3] - T[key][:3, 3]
        ahead = up[2] - arm[2] * float(up @ arm) / float(arm @ arm)      # how far the elbow is in front of that line
        ys = (pts @ W.T)[:, 1]
        under = np.minimum(ys - floor, 0.0)
        return ((p[0] - goal[0]) ** 2 + (p[2] - goal[2]) ** 2 + (ys.min() - goal[1]) ** 2 + 4.0 * float(np.sum(under ** 2)) +
                0.01 * (max(r[3] - hi, 0.0) + max(lo - r[3], 0.0)) ** 2 + 0.01 * max(abs(r[1]) - SHOULDER_YAW, 0.0) ** 2 +
                2.0 * max(ahead + ELBOW_BACK, 0.0) ** 2 +
                pull * float(np.sum((np.asarray(r[:3]) / 10.0) ** 2)))
    out = []
    for q in ARM_SEEDS:
        s0 = np.asarray(q, float) * (1 if side == 'R' else np.r_[1, -1, -1, 1])
        simplex = np.vstack([s0] + [s0 + 8.0 * np.eye(4)[i] for i in range(4)])     # (zeros would start it microscopic)
        res = minimize(cost, s0, args=(0.0001,), method='Nelder-Mead',
                       options={'xatol': 0.05, 'fatol': 1e-8, 'maxiter': 700, 'initial_simplex': simplex})
        out.append((cost(res.x, 0.0), res.x))
    return out


def _solve_point(job):
    kind, n, i, side = job
    p = i / n
    if kind == 'walk':
        return aim_fist(_knuckle_body(p), side, club_cycle(side, p - KNUCKLE_LAG + (0.0 if side == 'R' else 0.5)))
    return aim_fist(_gallop_body(p), side, gallop_club(side, p - (0.0 if side == 'R' else GALLOP_LAG)))


def _smoothest(cands):
    """One way to hold the arm at each point of the cycle: the round of them that turns least from point to point (and
    closes), of those that reach. Picking each point's best on its own made the elbow snap from one to another."""
    def step(a, b):
        return float(np.sum(((a - b) / 10.0) ** 2))
    n, best = len(cands), None
    for a0 in range(len(cands[0])):
        cost, back = {a0: 400.0 * cands[0][a0][0]}, []
        for i in range(1, n):
            new, frm = {}, {}
            for b, (miss, rb) in enumerate(cands[i]):
                k = min(cost, key=lambda a: cost[a] + step(cands[i - 1][a][1], rb))
                new[b], frm[b] = cost[k] + step(cands[i - 1][k][1], rb) + 400.0 * miss, k
            cost = new
            back.append(frm)
        end = min(cost, key=lambda a: cost[a] + step(cands[-1][a][1], cands[0][a0][1]))
        total = cost[end] + step(cands[-1][end][1], cands[0][a0][1])
        if best is None or total < best[0]:
            path = [end]
            for frm in reversed(back):
                path.append(frm[path[-1]])
            best = (total, path[::-1])
    r = np.array([cands[i][k][1] for i, k in enumerate(best[1])])
    return 0.25 * np.roll(r, 1, 0) + 0.5 * r + 0.25 * np.roll(r, -1, 0)      # and the last of the solver's jitter


def _evened(table, passes=3):
    """The round of solutions with the solver's small wobbles evened out: a fist in its swing has room to spare."""
    table = np.asarray(table, float)
    for _ in range(passes):
        table = 0.25 * np.roll(table, 1, 0) + 0.5 * table + 0.25 * np.roll(table, -1, 0)
    return table


def _knuckle_body(p, rest=False):
    """The knuckle-walk's body over one cycle (p 0..1), without the arms; `rest` for the standing pose."""
    if rest:
        f = base_pose(hips=(0, -KNUCKLE_SINK, 0.12), torso=(KNUCKLE_LEAN, 0, 0), head=(-KNUCKLE_LEAN * 0.85, 0, 0), jaw=5)
        legs(f, f['Hips']['t'], STAND['R'], STAND['L'])
        return f
    land = math.cos(2 * TAU * (p - 0.3))               # the hips: high over a planted foot, low just after each landing
    plant = math.cos(2 * TAU * (p - KNUCKLE_LAG - 0.08))   # the shoulders: down just after each fist lands
    sway = math.cos(TAU * (p - 0.27))                  # over the right foot (model -x) while it's planted
    reach = math.cos(TAU * (p - KNUCKLE_LAG + 0.05))   # +1 with the right fist reaching forward
    hips_t = (-0.06 * sway, -KNUCKLE_SINK + 0.05 * land, 0.12)
    ry, zr, pr = foot_cycle('R', p)
    yl, zl, pl = foot_cycle('L', p + 0.5)
    lean = KNUCKLE_LEAN + 4 * max(0.0, -plant)
    # (yaw +: the left side goes back; roll +: the left side up)
    f = base_pose(hips=hips_t, hips_r=(0, 7 * reach, -3 * sway),
                  torso=(lean, 14 * reach, 8 * math.cos(TAU * (p - KNUCKLE_LAG - 0.05))),   # dips onto the fist that lands
                  head=(-lean * 0.85 - 2 * plant, -10 * reach, -4 * sway),
                  jaw=5 + 6 * max(0.0, -plant))
    legs(f, hips_t, (ry, zr), (yl, zl), pr, pl)
    return f


# the Wrecker's gallop: on all fours, the fists landing one just after the other, then the feet, then a moment in the air
GALLOP_N = 24
GALLOP_LAG = 0.09             # the left fist lands this much of the cycle after the right; the feet the other way round
GALLOP_STANCE = 0.3
GALLOP_FEET = 0.45            # the left foot lands here in the cycle
GALLOP_REACH = 0.5            # each way from the middle, while planted


def gallop_club(side, u):
    """(x, y, z) of a fist over the gallop: planted and hauled back under it, then thrown forward, high."""
    u %= 1.0
    x, mid = KNUCKLE_X[side] * 0.9, KNUCKLE_Z[side] + 0.15
    if u < GALLOP_STANCE:
        return x, KNUCKLE_Y, mid + GALLOP_REACH * (1 - 2 * u / GALLOP_STANCE)
    k = (u - GALLOP_STANCE) / (1 - GALLOP_STANCE)
    return x * (1 - 0.1 * math.sin(math.pi * k)), KNUCKLE_Y + 0.55 * math.sin(math.pi * k ** 0.8), mid + GALLOP_REACH * (2 * ease(k) - 1)


def _gallop_body(p):
    """The gallop's body over one cycle (p 0..1), without the arms: the chest plunges onto the fists, the haunches swing
    through under it and drive, the chest rises into the reach."""
    plunge = math.cos(TAU * (p - 0.2))                 # +1 with the weight on the fists
    drive = math.cos(TAU * (p - 0.68))                 # +1 as the feet push off
    hips_t = (0.03 * math.sin(TAU * p), -0.27 + 0.07 * plunge + 0.05 * math.cos(2 * TAU * (p - 0.9)), 0.12 + 0.08 * drive)

    def foot(side, u):
        u %= 1.0
        if u < GALLOP_STANCE:
            k = u / GALLOP_STANCE
            return ANKLE[side][1], ANKLE[side][2] + 0.1 + 0.55 * (1 - 2 * k), lerp(8, -22, ease(k))
        k = (u - GALLOP_STANCE) / (1 - GALLOP_STANCE)
        return ANKLE[side][1] + 0.36 * math.sin(math.pi * k ** 0.85), ANKLE[side][2] + 0.1 + 0.55 * (2 * ease(k) - 1), \
            lerp(-22, 8, k) - 26 * math.sin(math.pi * k)
    yl, zl, pl = foot('L', p - GALLOP_FEET)
    ry, zr, pr = foot('R', p - GALLOP_FEET - GALLOP_LAG)
    lean = 38 + 9 * plunge
    roll = math.sin(TAU * (p - 0.05))                  # onto the fist that lands first, then the other
    f = base_pose(hips=hips_t, hips_r=(0, 4 * roll, 2 * roll), torso=(lean, -5 * roll, -4 * roll),
                  head=(-lean * 0.95 - 6 * math.cos(TAU * (p - 0.27)), 0, 3 * roll), jaw=30 + 8 * math.cos(TAU * (p - 0.3)))
    legs(f, hips_t, (ry, zr), (yl, zl), pr, pl)
    return f


_KNUCKLE = {}
KNUCKLE_CACHE = os.path.join(HERE, 'opalbuster_knuckle.json')   # the solved table, kept while this file and the head's
                                                               # source are unchanged (solving it takes a minute or two)


def _knuckle_table():
    """The arms' solutions round the walk's and the gallop's cycles, KNUCKLE_N and GALLOP_N points."""
    if 'walk' in _KNUCKLE:
        return _KNUCKLE
    import hashlib, json
    src = open(__file__, encoding='utf-8').read()          # (without the clips posed by hand, which it doesn't use)
    src = src[:src.index('# ---- posing from keys')] + src[src.index('\nWALK_T = '):src.index('\nCHARGE_T = ')]
    key = hashlib.sha1(src.encode() + b''.join(
        open(os.path.join(HERE, 'opalbuster_%s.py' % n), 'rb').read() for n in ('head', 'body', 'face')) +
        open(os.path.join(HERE, 'sculpt_kit.py'), 'rb').read()).hexdigest()
    try:
        c = json.load(open(KNUCKLE_CACHE))
        if c.get('key') == key:
            _KNUCKLE.update({k: {sd: np.array(v) for sd, v in c[k].items()} for k in ('walk', 'gallop')})
            return _KNUCKLE
    except (OSError, ValueError, KeyError):
        pass
    from multiprocessing import Pool
    _root()
    jobs = [(kind, n, i, sd) for kind, n in (('walk', KNUCKLE_N), ('gallop', GALLOP_N)) for sd in 'RL' for i in range(n)]
    with Pool() as pool:
        got = dict(zip(jobs, pool.map(_solve_point, jobs, chunksize=4)))
    for kind, n in (('walk', KNUCKLE_N), ('gallop', GALLOP_N)):
        _KNUCKLE[kind] = {sd: _evened(_smoothest([got[(kind, n, i, sd)] for i in range(n)])) for sd in 'RL'}
    json.dump({'key': key, **{c: {sd: np.round(v, 4).tolist() for sd, v in d.items()} for c, d in _KNUCKLE.items()}},
              open(KNUCKLE_CACHE, 'w'))
    return _KNUCKLE


def _arms(f, sol):
    for sd in 'RL':
        f['Shoulder' + sd] = {'r': tuple(sol[sd][:3])}
        f['Fore' + sd] = {'r': (float(sol[sd][3]), 0, 0)}
    return f


def walk(t):
    """A knuckle-walk (Drayton, Dec 21 2026: "the walk needs to be improved", with the threat pass): pitched forward
    over its clubs like a gorilla, it walks on its fists, the crystals biting the floor. Feet and fists in a lateral
    sequence (right foot, right fist, left foot, left fist, a quarter cycle apart), the weight dropping onto each fist
    as it lands (the shoulders dip, the jaw drops with the effort), the shoulders rolling and swinging forward with the
    reaching arm, the hips lower and swaying over the planted foot, the head low, thrust forward and steady."""
    p = (t / WALK_T) % 1.0
    tab = _knuckle_table()['walk']
    x = p * KNUCKLE_N
    i = int(x) % KNUCKLE_N
    j = (i + 1) % KNUCKLE_N
    k = x - int(x)
    return _arms(_knuckle_body(p), {sd: tab[sd][i] * (1 - k) + tab[sd][j] * k for sd in 'RL'})


CHARGE_T = 0.5


def charge(t):
    """The Wrecker's run (Dec 21 2026): a gallop on its clubs, like its knuckle-walk at full tilt (it ran upright on two
    legs before, its arms hardly moving)."""
    p = (t / CHARGE_T) % 1.0
    tab = _knuckle_table()['gallop']
    x = p * GALLOP_N
    i, k = int(x) % GALLOP_N, x - int(x)
    j = (i + 1) % GALLOP_N
    return _arms(_gallop_body(p), {sd: tab[sd][i] * (1 - k) + tab[sd][j] * k for sd in 'RL'})


def charge_windup(t):
    """Head down like a bull, scraping its right foot back twice, then it lunges (strike_at 0.9)."""
    crouch = ramp(t, 0.0, 0.25)
    hips_t = (0.0, -0.16 * crouch, 0.04 * crouch)
    scrape = bump(t, 0.2, 0.45) + bump(t, 0.5, 0.75)
    go = ramp(t, 0.8, 0.95)
    f = base_pose(hips=(hips_t[0], hips_t[1] + 0.04 * go, hips_t[2] + 0.1 * go),
                  torso=(24 * crouch + 6 * go, -9 * crouch, 0), head=(-24 * crouch, 9 * crouch, 0),
                  jaw=10 * crouch + 6 * scrape, arm_r=(20 * crouch, 0, -8 * crouch), arm_l=(-10 * crouch, 0, 10 * crouch),
                  fore_r=(-22 * crouch, 0, 0), fore_l=(-32 * crouch, 0, 0))
    legs(f, f['Hips']['t'], at('R', 0.06 * scrape, -0.05 * crouch - 0.32 * scrape), at('L', 0, 0.12 * crouch),
         -15 * scrape, 0)
    return f


SLAM_AT = 0.9


SLAM_TOP = 0.767
_slam_keys = keyed([
    (0.0, {}, 'ease'),
    # gathers itself: sinks, the clubs dragged back past its hips
    (0.27, {'hips': (0, -0.24, -0.02), 'torso': (28, 0, 0), 'head': (-22, 0, 0), 'jaw': 8, 'arm_r': (22, 0, -12),
            'arm_l': (16, 0, 12), 'fore_r': -12, 'fore_l': -12}, 'ease'),
    # heaves them up, the left foot coming off the floor under it
    (0.5, {'hips': (0, -0.08, -0.06), 'torso': (0, 0, 0), 'head': (-4, 0, 0), 'jaw': 20, 'arm_r': (-92, 0, -24),
           'arm_l': (-84, 0, 22), 'fore_r': -34, 'fore_l': -34, 'foot_l': (0.1, 0.06, -10)}, 'flow'),
    (0.7, {'hips': (0, -0.03, -0.12), 'torso': (-17, 0, 0), 'head': (8, 0, 0), 'jaw': 30, 'arm_r': (-162, 0, -16),
           'arm_l': (-158, 0, 16), 'fore_r': -40, 'fore_l': -40, 'foot_l': (0.2, 0.2, -12)}, 'flow'),
    # the top: still stretching back, never frozen
    (SLAM_TOP, {'hips': (0, -0.05, -0.15), 'torso': (-23, 0, 0), 'head': (12, 0, 0), 'jaw': 34, 'arm_r': (-176, 0, -14),
           'arm_l': (-173, 0, 14), 'fore_r': -48, 'fore_l': -48, 'foot_l': (0.2, 0.28, -10)}, 'ease'),
    # stamps forward and brings everything down with the foot
    (SLAM_AT, {'hips': (0, -0.42, 0.24), 'torso': (40, 0, 0), 'head': (-30, 0, 0), 'jaw': 8, 'arm_r': (-60, 0, 2),
               'arm_l': (-60, 0, -2), 'fore_r': -4, 'fore_l': -4, 'foot_l': (0, 0.36, 0), 'foot_r': (0.05, -0.04, -16)}, 'snap'),
    (SLAM_AT + 0.067, {}, 'hold'),
    (1.12, {'hips': (0, -0.36, 0.2), 'torso': (35, 0, 0), 'head': (-24, 0, 0), 'jaw': 14}, 'out'),
    (1.34, {'hips': (0, -0.34, 0.16), 'torso': (33, 0, 0), 'head': (-26, 0, 0), 'jaw': 16, 'arm_r': (-50, 0, 0),
            'arm_l': (-54, 0, 0)}, 'flow'),
    (1.55, {'hips': (0, -0.12, 0.05), 'torso': (14, 0, 0), 'head': (-10, 0, 0), 'jaw': 6, 'arm_r': (-16, 0, 0),
            'arm_l': (-22, 0, 0), 'foot_l': (0.08, 0.14, -8), 'foot_r': (0, 0, 0)}, 'flow'),
    (1.8, {'hips': (0, 0, 0), 'torso': (2, 0, 0), 'head': (0, 0, 0), 'jaw': 2, 'arm_r': (0, 0, 0), 'arm_l': (0, 0, 0),
           'fore_r': -3, 'fore_l': -3, 'foot_l': (0, 0, 0)}, 'ease'),
], hits=(SLAM_AT, SLAM_AT + 0.067), jolts=((SLAM_AT + 0.067, 1.0),))


def slam(t):
    """Gathers low, heaves both clubs up over its head, stamps forward and brings them down in front of it (strike_at 0.9)."""
    f = _slam_keys(t)
    if t > SLAM_TOP:
        k = 1 - ramp(t, 1.34, 1.6)
        for side, x in (('R', -1.0), ('L', 1.05)):       # the clubs' ends into the floor
            f = _blend_arm(f, side, drive(f, side, t, SLAM_TOP, SLAM_AT, _slam_keys(SLAM_TOP), _slam_keys, (x, CLUB_DOWN, 1.6)), k)
    return f


THROW_AT = 1.2
DIG_AT = 0.42                 # the club bites into the floor (AbThrow throws up grit then: DIG_AT / THROW_AT of its wind-up)
THROW_LEN = 1.8


SPEAR = 1.25                  # the crystal's size (x as built; ThrownAmethyst.SIZE is this times the scene's model_scale)
SPEAR_AT = (0.12, 1.42, 2.0)  # where it hangs as he strikes it


def _spear(t):
    """(where, turn, size) of the crystal: driven up out of the floor by the fist, it spins as it climbs and comes to his
    fist's height, points round at you."""
    u = clamp01((t - DIG_AT) / (THROW_AT - DIG_AT))
    y = lerp(-0.5, SPEAR_AT[1], u) + 3.4 * u * (1 - u) * (1 - 0.35 * u)
    k = 1 - (1 - u) ** 2
    return (SPEAR_AT[0], y, SPEAR_AT[2] - 0.35 * (1 - k)), (-90 - 360 * k + 90 * k, 0, 200 * k), SPEAR * (0.55 + 0.45 * ramp(u, 0, 0.35))


def throw(t):
    """Hammers a crystal at you (Drayton, Dec 24 2026: "the crystal throw attack is pretty janky looking": he had no hands, yet
    tore one up, carried it over his head and threw it). His left fist goes into the floor (DIG_AT) and drives a spear of
    amethyst up out of it; while it spins in the air he winds his right fist all the way back, and hammers it at you (THROW_AT)."""
    f = _throw_keys(t)
    if DIG_AT - 0.16 < t < 0.75:                                                 # the left fist, straight into the floor
        g = drive(f, 'L', t, DIG_AT - 0.16, DIG_AT, _throw_keys(DIG_AT - 0.16), _throw_keys, (0.62, CLUB_DOWN + 0.06, 1.55))
        f = _blend_arm(f, 'L', g, 1 - ramp(t, DIG_AT + 0.08, 0.75))
    if t > 1.06:                                                                 # the right one, right through the crystal
        g = drive(f, 'R', t, 1.06, THROW_AT, _throw_keys(1.06), _throw_keys, SPEAR_AT) if t <= THROW_AT else \
            aim_club(dict(f), 'R', (lerp(SPEAR_AT[0], 1.1, ramp(t, THROW_AT, 1.42)), SPEAR_AT[1] - 0.2 * ramp(t, THROW_AT, 1.42), 1.9))
        f = _blend_arm(f, 'R', g, 1 - ramp(t, 1.36, 1.62))
    if DIG_AT < t < THROW_AT:
        at_, turn, size = _spear(t)
        f['HeldShard'] = {'t': at_, 'r': turn, 's': (size * 1000.0,) * 3}        # (it rests at scale 0.001, hidden)
    else:
        f['HeldShard'] = {'s': (1.0,) * 3}
    return f


def stunned(t):
    """Out on its feet: the whole body rolls round like a drunk's, hips first, the trunk after, the head lolling last,
    the knees buckling as the weight comes over each leg and the clubs dragging."""
    p = TAU * t / 1.6
    s, c = math.sin(p), math.cos(p)
    s1, c1, s2, c2 = math.sin(p - 0.5), math.cos(p - 0.5), math.sin(p - 1.1), math.cos(p - 1.1)
    hips_t = (0.11 * s, -0.17 - 0.05 * abs(s), 0.05 * c)
    f = base_pose(hips=hips_t, hips_r=(0, 4 * c, -3 * s), torso=(18 + 6 * c1, 7 * s1, 9 * s1),
                  head=(22 + 9 * c2, 10 * s2, -16 * s2), jaw=18 + 7 * math.cos(p - 1.5),
                  arm_r=(-9 + 9 * math.sin(p - 0.9), 0, -10 + 7 * s2), arm_l=(-22 + 9 * math.sin(p - 1.2), 0, 10 + 7 * s2),
                  fore_r=(4 + 7 * math.sin(p - 1.5), 0, 0), fore_l=(4 + 7 * math.sin(p - 1.8), 0, 0))
    legs(f, hips_t, at('R', 0, 0.08), at('L', 0, -0.08))
    return f


LEAP_AT = 0.7


LEAP_LEN = 0.6


leap_windup = keyed([
    (0.0, {}, 'ease'),
    (0.3, {'hips': (0, -0.3, 0.02), 'torso': (26, 0, 0), 'head': (-20, 0, 0), 'jaw': 8, 'arm_r': (34, 0, -12),
           'arm_l': (30, 0, 12), 'fore_r': -14, 'fore_l': -14}, 'flow'),
    # the bottom of the crouch, still sinking, the clubs right back
    (0.52, {'hips': (0, -0.46, -0.04), 'torso': (38, 0, 0), 'head': (-34, 0, 0), 'jaw': 14, 'arm_r': (56, 0, -14),
            'arm_l': (52, 0, 14), 'fore_r': -20, 'fore_l': -20}, 'ease'),
    # throws the clubs up and drives off both feet, up onto its toes
    (LEAP_AT, {'hips': (0, 0.1, 0.16), 'torso': (2, 0, 0), 'head': (-4, 0, 0), 'jaw': 26, 'arm_r': (-120, 0, -14),
               'arm_l': (-112, 0, 14), 'fore_r': -20, 'fore_l': -20, 'foot_r': (0.12, -0.05, -26), 'foot_l': (0.12, -0.05, -26)},
     'snap'),
    (0.8, {'arm_r': (-146, 0, -18), 'arm_l': (-140, 0, 18), 'torso': (-6, 0, 0)}, 'out'),
], hits=(LEAP_AT,))


def leap_air(t):
    """In the air: the clubs hauled up over its head for the blow, the legs trailing and treading (a loop)."""
    p = TAU * t / LEAP_LEN
    s, s1, s2 = math.sin(p), math.sin(p - 0.6), math.sin(p - 1.2)
    hips_t = (0, 0.02 * s, 0)
    f = base_pose(hips=hips_t, torso=(-9 + 3 * s, 3 * s1, 0), head=(4 - 3 * s1, 0, 0), jaw=26 + 4 * s2,
                  arm_r=(-154 + 6 * s1, 0, -18 + 3 * s), arm_l=(-150 + 6 * s2, 0, 18 - 3 * s),
                  fore_r=(-34 + 6 * s2, 0, 0), fore_l=(-34 + 6 * math.sin(p - 1.7), 0, 0))
    legs(f, hips_t, at('R', 0.46 + 0.05 * s, 0.2 + 0.05 * s1), at('L', 0.3 - 0.05 * s, -0.22 - 0.05 * s1), 12 + 5 * s, -28 + 5 * s1)
    return f


LAND_AT = 0.067


land = keyed([
    (0.0, {'hips': (0, -0.05, 0), 'torso': (-4, 0, 0), 'head': (4, 0, 0), 'jaw': 26, 'arm_r': (-140, 0, -14), 'arm_l': (-136, 0, 14),
           'fore_r': -26, 'fore_l': -26}, 'ease'),
    # everything comes down at once: clubs, chest, haunches
    (LAND_AT, {'hips': (0, -0.52, 0.14), 'torso': (42, 0, 0), 'head': (-30, 0, 0), 'jaw': 10, 'arm_r': (-62, 0, -4),
               'arm_l': (-58, 0, 4), 'fore_r': -6, 'fore_l': -6}, 'snap'),
    (LAND_AT + 0.067, {}, 'hold'),
    (0.3, {'hips': (0, -0.42, 0.12), 'torso': (36, 0, 0), 'head': (-22, 0, 0), 'jaw': 16, 'arm_r': (-52, 0, -4),
           'arm_l': (-54, 0, 4)}, 'out'),
    # pushes itself up off the clubs, one side after the other
    (0.47, {'hips': (-0.03, -0.18, 0.06), 'torso': (20, -6, -3), 'head': (-14, 4, 0), 'jaw': 8, 'arm_r': (-20, 0, -4),
            'arm_l': (-34, 0, 4)}, 'flow'),
    (0.7, {'hips': (0, -0.02, 0), 'torso': (3, 0, 0), 'head': (0, 0, 0), 'jaw': 2, 'arm_r': (0, 0, 0), 'arm_l': (0, 0, 0),
           'fore_r': -3, 'fore_l': -3}, 'ease'),
], hits=(0.0, LAND_AT, LAND_AT + 0.067), jolts=((LAND_AT + 0.067, 1.0),))


DIE_KNEE = 0.62               # his knee and fist hit the floor
DIE_DOWN = 1.4                # he crashes down (death_thud)
DIE_BREAK = 2.2               # turned to dead stone, he breaks where he lies (EnemyModel.death_break; GolemCollapse has the pieces from there)
_die_keys = keyed([
    (0.0, {}, 'ease'),
    # the blow rocks him back
    (0.15, {'hips': (0.03, -0.06, -0.14), 'torso': (-16, 10, 5), 'head': (-20, 12, 8), 'jaw': 26, 'arm_r': (18, 0, -26), 'arm_l': (12, 0, 24),
            'fore_r': -26, 'fore_l': -20}, 'out'),
    (0.36, {'hips': (-0.06, -0.24, -0.08), 'torso': (12, 14, -8), 'head': (4, 8, 10), 'jaw': 16, 'arm_r': (-24, 0, -20), 'arm_l': (6, 0, 16),
            'fore_r': -20, 'fore_l': -30, 'foot_r': (0.1, -0.2, -20)}, 'flow'),
    # his right leg goes: onto that knee, and he catches himself on his right fist
    (DIE_KNEE, {'hips': (-0.12, -0.7, 0.02), 'hips_r': (0, 0, -7), 'torso': (32, 10, -10), 'head': (14, 4, 8), 'jaw': 8, 'arm_r': (-46, 0, -10),
                'arm_l': (-10, 0, 10), 'fore_r': -6, 'fore_l': -34, 'foot_r': (0.02, -0.52, -38), 'foot_l': (0, 0.16, 0)}, 'snap'),
    (DIE_KNEE + 0.067, {}, 'hold'),
    # heaves himself up once more, head raised for a last roar...
    (0.98, {'hips': (-0.05, -0.55, 0.06), 'hips_r': (0, 0, -3), 'torso': (17, 2, -4), 'head': (-34, -6, 3), 'jaw': 34, 'arm_r': (-40, 0, -14),
            'arm_l': (-44, 0, 16), 'fore_r': -12, 'fore_l': -30}, 'flow'),
    # ... and the arm he stands on folds
    (1.16, {'hips': (-0.1, -0.62, 0.12), 'hips_r': (12, 0, -10), 'torso': (28, 10, -14), 'head': (-12, 4, 6), 'jaw': 22, 'arm_r': (-14, 0, -24),
            'arm_l': (-60, 0, 26), 'fore_r': -44, 'fore_l': -26}, 'flow'),
    (DIE_DOWN, {'hips': (-0.12, -0.9, 0.35), 'hips_r': (68, 0, -20), 'torso': (6, 6, -12), 'head': (-40, 22, 12), 'jaw': 4, 'arm_r': (-60, 0, -70),
                'arm_l': (-120, 0, 34), 'fore_r': -40, 'fore_l': -22}, 'snap'),
    (DIE_DOWN + 0.067, {}, 'hold'),
    # his weight settles, a last breath goes out of him
    (1.75, {'torso': (9, 4, -13), 'head': (-33, 29, 16), 'jaw': 16, 'arm_l': (-116, 0, 38), 'fore_l': -14}, 'out'),
    (2.0, {'torso': (10, 4, -13), 'head': (-30, 31, 17), 'jaw': 6}, 'ease'),
    (DIE_BREAK + 0.1, {}, 'hold'),
], hits=(DIE_KNEE, DIE_KNEE + 0.067, DIE_DOWN, DIE_DOWN + 0.067), jolts=((DIE_KNEE + 0.067, 1.0), (DIE_DOWN + 0.067, 0.8)))


def die(t):
    """His death (Drayton, Dec 24 2026, on the first: "the death animation definitely needs some work"; and the golem's falling apart
    boulder by boulder didn't suit the beast's one body). Rocked back, a knee gives; he heaves himself up on a fist for a last
    roar, the arm folds and he crashes down on his side. The light goes out of him, he turns to dead stone, and breaks up."""
    f = _die_keys(t)
    k = ramp(t, 1.05, DIE_DOWN)
    if k > 0:                                                     # the legs trail out behind him as he goes down
        for n, a in (('LegR', (-38, 0, -8)), ('ShinR', (72, 0, 0)), ('FootR', (30, 0, 0)), ('LegL', (-14, 0, 14)), ('ShinL', (30, 0, 0)), ('FootL', (34, 0, 0))):
            f[n] = {'r': tuple(lerp(x, y, k) for x, y in zip(f[n]['r'], a))}
    return f


def die_heavy(t):
    """A finisher or Flawless kill: knocked off his feet; he is stone before he lands and breaks in the air (death_break_heavy 0.34)."""
    k, up = ramp(t, 0.0, 0.16), math.sin(math.pi * 0.5 * clamp01(t / 0.45))
    f = base_pose(hips=(0.0, 0.34 * up, -0.35 * up), hips_r=(-34 * up, 0, 5 * k), torso=(-22 * k, 8 * k, 4 * k), head=(-30 * k, 6 * k, -8 * k),
                  jaw=34 * k, arm_r=(-52 * up - 10 * k, 0, -46 * up), arm_l=(-40 * up - 14 * k, 0, 52 * up), fore_r=(-30 * k, 0, 0),
                  fore_l=(-38 * k, 0, 0))
    for side, d in (('R', 0.0), ('L', 1.0)):
        f['Leg' + side] = {'r': (-(30 + 22 * d) * up, 0, 0)}
        f['Shin' + side] = {'r': ((36 + 18 * d) * up, 0, 0)}
        f['Foot' + side] = {'r': (24 * up, 0, 0)}
    return f


# The Rampage's timeline (ab_rampage.gd's constants: keep them in step). The overhead slam lands at R_SLAM, the low
# sweep runs R_LOW..+R_SWEEP (the left club, from its own side across to its right), the haymaker R_HIGH..+R_SWEEP
# (the right club, from its right side across), then it overbalances and the game plays `stunned`.
# the throw (see `throw`): plant and stoop, clubs into the floor, rip, haul up the chest, overhead and arched back,
# whip down to the release, follow through, settle
_throw_keys = keyed([
    (0.0, {}, 'ease'),
    # his left fist up beside his head, the weight going back onto his right foot
    (0.26, {'hips': (-0.05, -0.1, -0.08), 'torso': (-6, 20, 4), 'head': (4, -16, 0), 'jaw': 12, 'arm_l': (-138, 0, 26), 'fore_l': -52,
            'arm_r': (-10, 0, -12), 'fore_r': -24, 'foot_l': (0.12, 0.05, -10)}, 'ease'),
    # stamps and punches the floor
    (DIG_AT, {'hips': (0.06, -0.42, 0.2), 'torso': (42, -14, 0), 'head': (-34, 8, 0), 'jaw': 6, 'arm_l': (-60, 0, 2), 'fore_l': -4,
              'arm_r': (10, 0, -20), 'fore_r': -34, 'foot_l': (0, 0.32, 0)}, 'snap'),
    (DIG_AT + 0.067, {}, 'hold'),
    # comes up off it as the crystal does, turning his right side away: the fist goes all the way back
    (0.72, {'hips': (0.0, -0.22, 0.02), 'torso': (14, -24, -3), 'head': (-14, 20, 0), 'jaw': 16, 'arm_l': (-6, 0, 38), 'fore_l': -34,
            'arm_r': (22, 0, -46), 'fore_r': -52}, 'flow'),
    (0.95, {'hips': (-0.06, -0.2, -0.1), 'torso': (4, -36, -5), 'head': (-6, 32, 0), 'jaw': 26, 'arm_l': (8, 0, 50), 'fore_l': -40,
            'arm_r': (26, 0, -66), 'fore_r': -60, 'foot_r': (0, -0.14, 0)}, 'flow'),
    (1.06, {'torso': (2, -41, -6), 'head': (-4, 37, 0), 'jaw': 30, 'arm_r': (30, 0, -72), 'hips': (-0.08, -0.22, -0.13)}, 'ease'),
    # everything behind it
    (THROW_AT, {'hips': (0.05, -0.26, 0.3), 'torso': (20, 26, 4), 'head': (-18, -20, 0), 'jaw': 34, 'arm_l': (8, 0, 30), 'fore_l': -40,
                'arm_r': (-76, 0, 0), 'fore_r': -4, 'foot_l': (0, 0.5, 0), 'foot_r': (0.08, -0.16, -22)}, 'snap'),
    (1.42, {'hips': (0.06, -0.32, 0.32), 'torso': (30, 52, 6), 'head': (-24, -38, 0), 'jaw': 14, 'arm_l': (22, 0, 24), 'fore_l': -30,
            'arm_r': (-62, 0, 14), 'fore_r': -10}, 'out'),
    (THROW_LEN, {'hips': (0, -0.1, 0.05), 'torso': (13, 0, 0), 'head': (-11, 0, 0), 'jaw': 2, 'arm_r': (-12, 0, -4),
                 'arm_l': (-15, 0, 4), 'fore_r': -10, 'fore_l': -10, 'foot_l': (0, 0.2, 0), 'foot_r': (0, 0, 0)}, 'ease'),
], hits=(DIG_AT, DIG_AT + 0.067, THROW_AT), jolts=((DIG_AT + 0.067, 0.8),))

R_SLAM = 1.2                  # WIND_STD
R_GAP_LOW = 0.7               # the slam to the low sweep's start (AbRampage's)...
R_GAP_HIGH = 0.55             # ... and the low sweep's end to the haymaker's
R_SWEEP = 0.42
R_LOW = R_SLAM + R_GAP_LOW
R_HIGH = R_LOW + R_SWEEP + R_GAP_HIGH
R_END = R_HIGH + R_SWEEP
RAMPAGE_T = R_END + 0.7

_TIP = {}
CLUB_DOWN = 0.12              # a club's far end this high when it is driven into the floor (its crystals bite in)


def _club_tip(side):
    """The club's far end in its Fore node's own space (the mesh point furthest from the shoulder at rest)."""
    if side not in _TIP:
        W = fk(_root(), {})
        pts = _MESH_PTS['Fore' + side] @ W['Fore' + side].T
        sh = W['Shoulder' + side][:3, 3]
        far = pts[np.argmax(np.linalg.norm(pts[:, :3] - sh, axis=1))]
        _TIP[side] = np.linalg.inv(W['Fore' + side]) @ far
    return _TIP[side]


def aim_club(f, side, target, pull=0.002, method='Nelder-Mead'):
    """Turn the shoulder so the club's far end reaches `target` (model space, metres), staying near the keyed angles
    (`pull`) so the solution doesn't flip between frames."""
    from scipy.optimize import minimize
    key = 'Shoulder' + side
    r0 = np.asarray(f[key]['r'], float)
    tip = _club_tip(side)
    goal = np.asarray(target, float)

    def cost(r):
        g = {**f, key: {**f[key], 'r': tuple(r)}}
        p = (fk(_root(), g)['Fore' + side] @ tip)[:3]
        return float(np.sum((p - goal) ** 2)) + pull * float(np.sum(((r - r0) / 10.0) ** 2))
    best = minimize(cost, r0, method=method, options={'xatol': 0.2, 'fatol': 1e-6, 'maxiter': 600} if method == 'Nelder-Mead' else {})
    f[key] = {**f[key], 'r': tuple(best.x)}
    return f


def drive(f, side, t, start, hit, pose0, posed, target):
    """A club driven down into `target`: from its place at `start` (frame `pose0`) it speeds up all the way into the pose
    that reaches it at `hit` (`posed`: the frame there), then stays on it. Solving every frame on the way down instead
    bent the arm's path: the club wandered before it landed."""
    key = 'Shoulder' + side
    if (id(posed), side) not in _DRIVE:
        g = posed(hit)
        _DRIVE[(id(posed), side)] = aim_club(dict(g), side, target)[key]['r']
    end = _DRIVE[(id(posed), side)]
    if t < hit:
        x = clamp01((t - start) / (hit - start)) ** 2
        r = tuple(lerp(a, b, x) for a, b in zip(pose0[key]['r'], end))
    else:
        r = aim_club({**f, key: {**f[key], 'r': end}}, side, target)[key]['r']
    return {**f, key: {**f[key], 'r': r}}


_DRIVE = {}


def _on_ring(bearing, dist, y):
    b = math.radians(bearing)
    return (dist * math.sin(b), y, dist * math.cos(b))


def _blend_arm(f, side, solved, k):
    key = 'Shoulder' + side
    f[key] = {**f[key], 'r': tuple(lerp(a, b, k) for a, b in zip(f[key]['r'], solved[key]['r']))}
    return f


SWEEP_HALF = 80.0             # the clubs' sweeps, degrees either side (the game's W_HALF is 75; the club draws past it)
GAME_SCALE = 1.25             # the scene's model_scale (the threat pass made it bigger): the sweeps' heights are the game's
                              # (feet clear the low one at 0.4 m, the high one passes at 1.7 m), so they're divided by it


WRECK_AT = 2.0                # WIND_HEAVY: the Wrecker charge launches (strike_at)
DROP_AT = 1.13
_wreck_keys = keyed([
    (0.0, {}, 'ease'),
    # a breath in: it sinks and hunches, the clubs drawn in
    (0.22, {'hips': (0, -0.2, 0.0), 'torso': (24, 0, 0), 'head': (10, 0, 0), 'jaw': 0, 'arm_r': (-14, 0, 6),
            'arm_l': (-10, 0, -6), 'fore_r': -26, 'fore_l': -26}, 'ease'),
    # rears up and bellows, the clubs flung wide, chest out
    (0.5, {'hips': (0, -0.03, -0.1), 'torso': (-20, 0, 0), 'head': (-28, 0, 0), 'jaw': 36, 'arm_r': (-22, 0, -62),
           'arm_l': (-18, 0, 62), 'fore_r': -46, 'fore_l': -46}, 'out'),
    (0.9, {'hips': (0, -0.05, -0.13), 'torso': (-25, 0, 0), 'head': (-34, 0, 0), 'jaw': 38, 'arm_r': (-30, 0, -74),
           'arm_l': (-26, 0, 74), 'fore_r': -54, 'fore_l': -54}, 'ease'),
    # crashes down onto its clubs like a bull, head low
    (DROP_AT, {'hips': (0, -0.36, 0.1), 'torso': (38, -4, 0), 'head': (-30, 4, 0), 'jaw': 10, 'arm_r': (-44, 0, -8),
               'arm_l': (-44, 0, 8), 'fore_r': -16, 'fore_l': -16, 'foot_l': (0, 0.14, 0)}, 'snap'),
    (DROP_AT + 0.067, {}, 'hold'),
    (1.4, {'hips': (0, -0.3, 0.06), 'torso': (34, -7, 0), 'head': (-30, 6, 0), 'jaw': 14}, 'out'),
    (1.72, {'hips': (0, -0.33, 0.02), 'torso': (36, -8, 0), 'jaw': 12}, 'flow'),
    # rocks back on its haunches, then launches off them
    (1.88, {'hips': (0, -0.4, -0.12), 'torso': (40, -6, 0), 'head': (-36, 4, 0), 'jaw': 8, 'arm_r': (-52, 0, -8),
            'arm_l': (-52, 0, 8), 'fore_r': -8, 'fore_l': -8}, 'ease'),
    (WRECK_AT, {'hips': (0, -0.2, 0.26), 'torso': (34, 0, 0), 'head': (-28, 0, 0), 'jaw': 24, 'arm_r': (-76, 0, -10),
                'arm_l': (-66, 0, 10), 'foot_r': (0, 0, 0)}, 'snap'),
    (WRECK_AT + 0.1, {}, 'hold'),
], hits=(DROP_AT, DROP_AT + 0.067, WRECK_AT), jolts=((DROP_AT + 0.067, 0.9),))


def wreck_windup(t):
    """The Wrecker charge's wind-up (the breaker; strike_at WRECK_AT): a breath in, it rears up and bellows, shaking with
    it, crashes down onto its clubs, scrapes its right foot back twice, rocks back and launches."""
    f = _wreck_keys(t)
    scrape = bump(t, 1.24, 1.5) + bump(t, 1.52, 1.78)
    push = ramp(t, 1.9, WRECK_AT)
    legs(f, f['Hips']['t'], at('R', 0.06 * scrape + 0.04 * push, -0.34 * scrape - 0.1 * push), at('L', 0, 0.14 * ramp(t, 0.9, DROP_AT)),
         -16 * scrape - 20 * push, 0)
    roar = ramp(t, 0.4, 0.52) * (1 - ramp(t, 0.86, 0.96))        # the bellow shakes the head, the jaw and the clubs
    q1, q2 = math.sin(TAU * 9 * t), math.sin(TAU * 9 * t - 1.2)
    for n, d in (('Head', (1.6 * q1, 1.2 * q2, 2.2 * q1)), ('Jaw', (3.0 * q2, 0, 0)), ('Torso', (0.7 * q2, 0, 0)),
                 ('ForeR', (2.2 * q2, 0, 0)), ('ForeL', (2.2 * q1, 0, 0))):
        f[n] = {**f[n], 'r': tuple(a + roar * b for a, b in zip(f[n]['r'], d))}
    f['Jaw'] = {'r': (f['Jaw']['r'][0] + 6 * scrape, 0, 0)}
    return f


# ===================================================================== the boss's own (scripts/Enemies/opal_boss.gd)
QUAKE_AT = 1.1                # AbLiveFloor.SLAM: both fists go into the floor
QUAKE_FISTS = {'R': (-0.85, CLUB_DOWN - 0.14, 1.72), 'L': (0.95, CLUB_DOWN - 0.14, 1.8)}     # deeper than a blow: they stick
QUAKE_LEN = 1.8
STRAIN_T = 1.6

_quake_keys = keyed([
    (0.0, {}, 'ease'),
    # sinks and gathers, the fists dragged in low before it
    (0.3, {'hips': (0, -0.26, -0.04), 'torso': (32, 0, 0), 'head': (-20, 0, 0), 'jaw': 6, 'arm_r': (-20, 0, 14),
           'arm_l': (-14, 0, -14), 'fore_r': -26, 'fore_l': -26}, 'ease'),
    # hauls them straight up before it, together, and holds them over its head like a man with a sledgehammer: nothing else it
    # does has both fists up there
    (0.55, {'hips': (0, -0.1, -0.08), 'torso': (4, 0, 0), 'head': (-4, 0, 0), 'jaw': 18, 'arm_r': (-50, -4, -14),
            'arm_l': (-72, 2, 14), 'fore_r': -74, 'fore_l': -56, 'foot_l': (0.05, 0.1, -6)}, 'flow'),
    (0.8, {'hips': (0, -0.1, -0.16), 'torso': (-10, 0, 0), 'head': (8, 0, 0), 'jaw': 32, 'arm_r': (-80, -9, -30),
           'arm_l': (-120, 3, 28), 'fore_r': -88, 'fore_l': -60, 'foot_l': (0.03, 0.12, -6)}, 'flow'),
    (QUAKE_AT - 0.133, {'hips': (0, -0.08, -0.2), 'torso': (-15, 0, 0), 'head': (12, 0, 0), 'jaw': 38, 'arm_r': (-88, -9, -32),
                        'arm_l': (-130, 3, 29), 'fore_r': -88, 'fore_l': -62}, 'ease'),
    # drops its whole weight onto them
    (QUAKE_AT, {'hips': (0, -0.44, 0.16), 'torso': (52, 0, 0), 'head': (-44, 0, 0), 'jaw': 6, 'arm_r': (-58, 0, 6),
                'arm_l': (-58, 0, -6), 'fore_r': -4, 'fore_l': -4, 'foot_r': (0, -0.16, 0), 'foot_l': (0, 0.14, 0)}, 'snap'),
    (QUAKE_AT + 0.067, {}, 'hold'),
    (QUAKE_AT + 0.32, {'hips': (0, -0.38, 0.13), 'torso': (46, 0, 0), 'head': (-38, 0, 0), 'jaw': 18}, 'out'),
    (QUAKE_LEN, {'hips': (0, -0.34, 0.06), 'torso': (45, 0, 0), 'head': (-40, 0, 0), 'jaw': 22}, 'ease'),
], hits=(QUAKE_AT, QUAKE_AT + 0.067), jolts=((QUAKE_AT + 0.067, 1.3),))


def _stuck(f):
    """The fists held where they went into the floor, whatever the body does over them."""
    for side in 'RL':
        key = 'Shoulder' + side
        f[key] = {**f[key], 'r': _DRIVE[(id(_quake_keys), side)]}
        f = aim_club(f, side, QUAKE_FISTS[side], 0.0015, 'BFGS')          # smooth from frame to frame: it holds for seconds
    return f


def quake(t):
    """The live floor (ab_live_floor.gd): it gathers, hauls both fists up over its head together, and drives both fists into the floor
    with all its weight (QUAKE_AT). They stick."""
    f = _quake_keys(t)
    if t > QUAKE_AT - 0.133:
        for side in 'RL':
            f = drive(f, side, t, QUAKE_AT - 0.133, QUAKE_AT, _quake_keys(QUAKE_AT - 0.133), _quake_keys, QUAKE_FISTS[side])
    return f


def _strain_body(t):
    p = TAU * t / STRAIN_T
    s, s1, s2 = math.sin(p), math.sin(p - 0.6), math.sin(p - 1.2)
    heave = math.sin(2 * p - 0.4)
    hips_t = (0.07 * s, -0.34 + 0.05 * heave, 0.06 - 0.07 * abs(s1))
    f = base_pose(hips=hips_t, hips_r=(0, 5 * s, 0), torso=(45 - 5 * heave, 6 * s1, 5 * s), head=(-40 + 7 * s2, -8 * s1, 9 * s2),
                  jaw=22 + 9 * math.sin(2 * p - 1.4), arm_r=(-58, 0, 6), arm_l=(-58, 0, -6), fore_r=(-4 - 5 * s1, 0, 0),
                  fore_l=(-4 + 5 * s1, 0, 0))
    legs(f, hips_t, at('R', 0, -0.16), at('L', 0, 0.14))
    return f


def quake_hold(t):
    """While the floor is live (a loop): the fists are stuck fast and it hauls at them, one shoulder and then the other."""
    if (id(_quake_keys), 'R') not in _DRIVE:
        quake(QUAKE_AT)
    return _stuck(_strain_body(t))


_free_keys = keyed([
    (0.0, {'hips': (0, -0.34, 0.06), 'torso': (45, 0, 0), 'head': (-40, 0, 0), 'jaw': 22, 'arm_r': (-58, 0, 6), 'arm_l': (-58, 0, -6),
           'fore_r': -4, 'fore_l': -4, 'foot_r': (0, -0.16, 0), 'foot_l': (0, 0.14, 0)}, 'ease'),
    # one last heave, down onto its haunches
    (0.16, {'hips': (0, -0.54, -0.04), 'torso': (50, 0, 0), 'head': (-34, 0, 0), 'jaw': 6}, 'ease'),
    # the right fist tears out and throws it back and round
    (0.3, {'hips': (-0.05, -0.3, -0.16), 'hips_r': (0, -14, 0), 'torso': (24, -26, -6), 'head': (-10, 12, 0), 'jaw': 30,
           'arm_r': (-40, 0, -58), 'fore_r': -30}, 'flow'),
    # then the left, and it staggers back off them
    (0.46, {'hips': (0.04, -0.2, -0.26), 'hips_r': (0, 6, 0), 'torso': (-4, 14, 5), 'head': (6, -10, 6), 'jaw': 26,
            'arm_r': (-16, 0, -40), 'arm_l': (-50, 0, 62), 'fore_l': -34, 'foot_r': (0.06, -0.42, -10)}, 'flow'),
    (0.68, {'hips': (0.02, -0.26, -0.18), 'hips_r': (0, 2, 0), 'torso': (16, 4, 2), 'head': (6, -2, -3), 'jaw': 14,
            'arm_r': (6, 0, -12), 'arm_l': (4, 0, 18), 'fore_r': -8, 'fore_l': -8, 'foot_r': (0, -0.34, 0), 'foot_l': (0.05, 0.02, -6)}, 'flow'),
    (1.0, {'hips': (0, 0, 0), 'torso': (2, 0, 0), 'head': (0, 0, 0), 'jaw': 2, 'arm_r': (0, 0, 0), 'arm_l': (0, 0, 0),
           'fore_r': -3, 'fore_l': -3, 'foot_r': (0, 0, 0), 'foot_l': (0, 0, 0)}, 'ease'),
], hits=(0.0,))


def quake_free(t):
    """Tears its fists out, the right one first, and reels back off them: the opening after the live floor."""
    f = _free_keys(t)
    if (id(_quake_keys), 'R') not in _DRIVE:
        quake(QUAKE_AT)
    for side, until in (('R', 0.17), ('L', 0.3)):               # each stays where it is stuck until it comes out
        k = 1 - ramp(t, until, until + 0.1)
        if k > 0:
            f = _blend_arm(f, side, aim_club({**f, 'Shoulder' + side: {**f['Shoulder' + side], 'r': _DRIVE[(id(_quake_keys), side)]}},
                                             side, QUAKE_FISTS[side]), k)
    return f


CLASH_AT = 1.2                # WIND_STD, AbPillarRing's wind-up: the fists meet and every pillar answers
CLASH_LEN = 2.6
KNOCKS = (0.42, 0.76)         # AbPillarRing.KNOCKS: two short ones first


def _fists(open_, **more):
    """His fists before his chest, `open_` degrees apart from where they meet (solved so they meet out over its jaws)."""
    return {'arm_r': (-50, 13 - open_, -18 - 0.3 * open_), 'arm_l': (-96, -48 + open_, -14 + 0.3 * open_), 'fore_r': -86, 'fore_l': -15, **more}


_clash_keys = keyed([
    (0.0, {}, 'ease'),
    # knocks its fists together before its chest, twice, looking round at its pillars (his lunge has the arms thrown wide)
    (0.26, _fists(34, hips=(0, -0.2, 0.0), torso=(16, 0, 0), head=(-14, 16, 0), jaw=10), 'flow'),
    (KNOCKS[0], _fists(0, hips=(0, -0.24, 0.04), torso=(20, 0, 0), jaw=4), 'snap'),
    (KNOCKS[0] + 0.15, _fists(38, hips=(0, -0.18, -0.02), torso=(12, 0, 0), head=(-10, -16, 0), jaw=16), 'out'),
    (KNOCKS[1], _fists(0, hips=(0, -0.24, 0.05), torso=(20, 0, 0), jaw=6), 'snap'),
    (KNOCKS[1] + 0.26, _fists(64, hips=(0, -0.1, -0.13), torso=(-12, 0, 0), head=(8, 0, 0), jaw=32, foot_r=(0, -0.16, 0)), 'out'),
    (CLASH_AT - 0.1, _fists(72, hips=(0, -0.1, -0.15), torso=(-15, 0, 0)), 'ease'),
    (CLASH_AT, _fists(0, hips=(0, -0.24, 0.14), torso=(18, 0, 0), head=(-14, 0, 0), jaw=36, foot_l=(0, 0.2, 0)), 'snap'),
    (CLASH_AT + 0.067, {}, 'hold'),
    # thrown apart by it, it roars at them with its arms out and stays there while they answer
    (1.5, {'hips': (0, -0.16, 0.02), 'torso': (2, 0, 0), 'head': (-6, 0, 0), 'jaw': 34, 'arm_r': (-54, -36, -26), 'arm_l': (-50, 36, 26),
           'fore_r': -26, 'fore_l': -26}, 'out'),
    (1.9, {'hips': (0.04, -0.14, -0.02), 'torso': (-8, -12, 0), 'head': (4, -14, 0), 'jaw': 38, 'arm_r': (-48, -40, -30),
           'arm_l': (-42, 38, 30)}, 'flow'),
    (2.25, {'hips': (-0.03, -0.14, 0.0), 'torso': (-2, 12, 0), 'head': (0, 16, 0), 'jaw': 28, 'arm_r': (-36, -24, -22),
            'arm_l': (-34, 26, 22), 'fore_r': -18, 'fore_l': -18}, 'flow'),
    (CLASH_LEN, {'hips': (0, 0, 0), 'torso': (2, 0, 0), 'head': (0, 0, 0), 'jaw': 2, 'arm_r': (0, 0, 0), 'arm_l': (0, 0, 0),
                 'fore_r': -3, 'fore_l': -3, 'foot_r': (0, 0, 0), 'foot_l': (0, 0, 0)}, 'ease'),
], hits=KNOCKS + (CLASH_AT, CLASH_AT + 0.067), jolts=((KNOCKS[0], 0.35), (KNOCKS[1], 0.45), (CLASH_AT + 0.067, 1.2)))


def clash(t):
    """The clap (ab_pillar_ring.gd): knock, knock, then his two fists of crystal together with all he has (CLASH_AT), like a bell
    struck, and he roars round at the pillars while they answer."""
    return _clash_keys(t)


# The boss up close (AbDuel), one shape a blow. Drayton, Dec 23 2026: "how am i supposed to dodge his closeup attacks? it seems
# unclear and i just end up dashing away when he starts". So he stands off on all fours where you see all of him (`stance`), and
#   duel_slam    rears up to his full height, both fists straight over his head = step aside. They stick, and his head hangs in reach
#   duel_plough  crouched, one fist dragged back along the floor beside him, then ripped through it = jump
#   duel_lunge   arms flung wide, legs apart, a roar, then he throws himself at you to hug you = slide between his legs
# each striking at BLOW_AT. Before, all three were one fist held out to one side.
BLOW_AT = 1.2                 # AbDuel.CLIP_AT
BOSS_SCALE = 1.42             # opalbuster_boss.tscn's model_scale
STANCE_T = 3.0
STANCE_FIST = {'R': (-1.12, KNUCKLE_Y, 0.95), 'L': (1.2, KNUCKLE_Y, 1.05)}


def stance(t):
    """How he waits: hunched over his fists, skull low and thrust at you, breathing, the weight going from one fist to the other."""
    w = TAU * t / STANCE_T
    b, b1, s = math.sin(w), math.sin(w - 0.6), math.sin(w - 1.4)
    f = _knuckle_body(0.0, rest=True)
    f['Hips'] = {'t': (0.04 * s, -KNUCKLE_SINK - 0.05 + 0.015 * b, 0.02), 'r': (0, 3 * s, 0)}
    f['Torso'] = {'r': (KNUCKLE_LEAN + 4 + 2.4 * b, 3 * s, 3 * s)}
    f['Head'] = {'r': (-(KNUCKLE_LEAN + 4) * 0.85 - 2.0 * b1, -4 * s, -2 * s)}
    f['Jaw'] = {'r': (JAW_REST + 8 + 5 * max(0.0, b1), 0, 0)}
    legs(f, f['Hips']['t'], at('R', 0, -0.14), at('L', 0, 0.12))
    tab = _knuckle_table()['walk']
    for sd, u in (('R', KNUCKLE_LAG), ('L', KNUCKLE_LAG + 0.5)):
        sol = tab[sd][int((u + 0.25) * KNUCKLE_N) % KNUCKLE_N]                 # (as the walk holds it, half way through a step)
        f['Shoulder' + sd], f['Fore' + sd] = {'r': tuple(sol[:3])}, {'r': (float(sol[3]), 0, 0)}
        f = aim_club(f, sd, STANCE_FIST[sd], 0.0015, 'BFGS')
    return f


SLAM_STICK = 1.5              # AbDuel.STUCK
SLAM_END = 0.6                # and it takes this long to be up again
SLAM_FISTS = {'R': (-0.62, CLUB_DOWN - 0.14, 1.85), 'L': (0.72, CLUB_DOWN - 0.14, 1.9)}
SLAM_TOP2 = BLOW_AT - 0.12
_stuck_pose = {'hips': (0, -0.44, 0.1), 'torso': (54, 0, 0), 'head': (-34, 0, 0), 'jaw': 18}
_duel_slam = keyed([
    (0.0, {'hips': (0, -0.3, 0.02), 'torso': (32, 0, 0), 'head': (-28, 0, 0), 'jaw': 8, 'arm_r': (-28, 0, 4), 'arm_l': (-26, 0, -4),
           'fore_r': -26, 'fore_l': -26, 'foot_r': (0, -0.14, 0), 'foot_l': (0, 0.12, 0)}, 'ease'),
    (0.2, {'hips': (0, -0.42, 0.0), 'torso': (40, 0, 0), 'head': (-32, 0, 0), 'jaw': 4}, 'ease'),
    # up off the floor, both fists together, taller and taller
    (0.5, {'hips': (0, -0.04, -0.04), 'torso': (4, 0, 0), 'head': (-6, 0, 0), 'jaw': 22, 'arm_r': (-56, -4, -16), 'arm_l': (-78, 2, 16),
           'fore_r': -74, 'fore_l': -56, 'foot_l': (0.05, 0.08, -6)}, 'flow'),
    (0.82, {'hips': (0, 0.06, -0.1), 'torso': (-12, 0, 0), 'head': (4, 0, 0), 'jaw': 34, 'arm_r': (-96, -9, -34), 'arm_l': (-136, 3, 32),
            'fore_r': -80, 'fore_l': -52, 'foot_l': (0.08, 0.1, -14), 'foot_r': (0.03, -0.14, -10)}, 'flow'),
    (SLAM_TOP2, {'hips': (0, 0.08, -0.16), 'torso': (-18, 0, 0), 'head': (10, 0, 0), 'jaw': 40, 'arm_r': (-106, -9, -36),
                 'arm_l': (-148, 3, 33), 'fore_r': -78, 'fore_l': -52}, 'ease'),
    (BLOW_AT, {'hips': (0, -0.46, 0.24), 'torso': (56, 0, 0), 'head': (-46, 0, 0), 'jaw': 6, 'arm_r': (-56, 0, 10), 'arm_l': (-56, 0, -10),
               'fore_r': -4, 'fore_l': -4, 'foot_r': (0.04, -0.16, -18), 'foot_l': (0, 0.3, 0)}, 'snap'),
    (BLOW_AT + 0.067, {}, 'hold'),
    # stuck: he hauls at them, head hanging
    (BLOW_AT + 0.35, _stuck_pose, 'out'),
    (BLOW_AT + 0.7, {'hips': (0.06, -0.4, 0.0), 'hips_r': (0, 5, 0), 'torso': (48, 5, 5), 'head': (-24, -8, 8), 'jaw': 26}, 'flow'),
    (BLOW_AT + 1.1, {'hips': (-0.06, -0.44, -0.04), 'hips_r': (0, -5, 0), 'torso': (52, -5, -5), 'head': (-30, 8, -8), 'jaw': 16}, 'flow'),
    (BLOW_AT + SLAM_STICK - 0.12, {'hips': (0, -0.56, -0.1), 'hips_r': (0, 0, 0), 'torso': (56, 0, 0), 'head': (-34, 0, 0), 'jaw': 4}, 'ease'),
    # and tears them out: what was under them comes up with them
    (BLOW_AT + SLAM_STICK + 0.16, {'hips': (0, -0.12, -0.2), 'torso': (2, 0, 0), 'head': (2, 0, 0), 'jaw': 32, 'arm_r': (-74, 0, -34),
                                   'arm_l': (-74, 0, 34), 'fore_r': -36, 'fore_l': -36, 'foot_l': (0.08, 0.02, -8)}, 'out'),
    (BLOW_AT + SLAM_STICK + SLAM_END, {'hips': (0, -0.3, 0.02), 'torso': (32, 0, 0), 'head': (-28, 0, 0), 'jaw': 8, 'arm_r': (-28, 0, 4),
                                       'arm_l': (-26, 0, -4), 'fore_r': -26, 'fore_l': -26, 'foot_r': (0, -0.14, 0), 'foot_l': (0, 0.12, 0)}, 'ease'),
], hits=(BLOW_AT, BLOW_AT + 0.067), jolts=((BLOW_AT + 0.067, 1.3),))


def duel_slam(t):
    f = _duel_slam(t)
    out = BLOW_AT + SLAM_STICK - 0.06
    if t > SLAM_TOP2:
        k = 1 - ramp(t, out, out + 0.12)
        for side in 'RL':
            if k > 0:
                g = drive(f, side, min(t, BLOW_AT - 1e-6), SLAM_TOP2, BLOW_AT, _duel_slam(SLAM_TOP2), _duel_slam, SLAM_FISTS[side])
                if t >= BLOW_AT:                                              # held there, smooth from frame to frame
                    g = aim_club(g, side, SLAM_FISTS[side], 0.0015, 'BFGS')
                f = _blend_arm(f, side, g, k)
    return f


PLOUGH_SWEEP = 0.42           # AbDuel.PLOUGH: the fist's way through the floor before him
PLOUGH_END = BLOW_AT + 1.0
_duel_plough = keyed([
    (0.0, {'hips': (0, -0.3, 0.02), 'torso': (32, 0, 0), 'head': (-28, 0, 0), 'jaw': 8, 'arm_r': (-28, 0, 4), 'arm_l': (-26, 0, -4),
           'fore_r': -26, 'fore_l': -26, 'foot_r': (0, -0.14, 0), 'foot_l': (0, 0.12, 0)}, 'ease'),
    # down onto his left side, the fist laid out along the floor there...
    (0.4, {'hips': (0.2, -0.5, -0.1), 'hips_r': (0, 6, -5), 'torso': (14, 10, -16), 'head': (-12, -8, 12), 'jaw': 14,
           'arm_l': (-10, 12, 24), 'fore_l': -62, 'arm_r': (34, 0, 12), 'fore_r': -24, 'foot_l': (0, 0.02, 0), 'foot_r': (0.02, -0.12, -8)}, 'flow'),
    # ...and dragged back round behind him, the whole of him wound up after it
    (BLOW_AT - 0.06, {'hips': (0.34, -0.66, -0.24), 'hips_r': (0, 14, -6), 'torso': (16, 26, -22), 'head': (-14, -26, 17), 'jaw': 32,
                      'arm_l': (4, 30, 30), 'fore_l': -66, 'arm_r': (42, 0, 14), 'fore_r': -30, 'foot_r': (0, -0.18, 0)}, 'ease'),
    (BLOW_AT + 0.21, {'hips': (0.0, -0.46, 0.06), 'hips_r': (0, -8, 0), 'torso': (28, -4, 0), 'head': (-22, 2, 0), 'jaw': 22,
                      'arm_l': (-40, -24, -2), 'fore_l': -8, 'arm_r': (30, 0, -10), 'fore_r': -60}, 'flow'),
    (BLOW_AT + PLOUGH_SWEEP, {'hips': (-0.1, -0.32, 0.1), 'hips_r': (0, -24, 0), 'torso': (18, -38, 6), 'head': (-14, 28, 0), 'jaw': 12,
                              'arm_l': (-60, -84, -10), 'fore_l': -6, 'arm_r': (16, 0, -20), 'fore_r': -30, 'foot_l': (0.04, 0.16, -12)}, 'flow'),
    # it carries him round
    (BLOW_AT + 0.6, {'hips': (-0.13, -0.26, 0.08), 'hips_r': (0, -28, 0), 'torso': (12, -46, 8), 'head': (-8, 32, 0), 'arm_l': (-78, -88, -14)}, 'out'),
    (PLOUGH_END, {'hips': (0, -0.3, 0.02), 'hips_r': (0, 0, 0), 'torso': (32, 0, 0), 'head': (-28, 0, 0), 'jaw': 8, 'arm_r': (-28, 0, 4),
                  'arm_l': (-26, 0, -4), 'fore_r': -26, 'fore_l': -26, 'foot_r': (0, -0.14, 0), 'foot_l': (0, 0.12, 0)}, 'ease'),
])


def duel_plough(t):
    return _sweep_arm(_duel_plough(t), 'L', t, -1, 2.0, 0.16 / BOSS_SCALE)


def _sweep_arm(f, side, t, sign, dist, y):
    lead = 0.1
    if BLOW_AT - lead <= t <= BLOW_AT + R_SWEEP + 0.25:
        u = ease((t - BLOW_AT) / R_SWEEP)
        k = clamp01((t - (BLOW_AT - lead)) / lead) * (1 - ramp(t, BLOW_AT + R_SWEEP, BLOW_AT + R_SWEEP + 0.25))
        f = _blend_arm(f, side, aim_club(dict(f), side, _on_ring(sign * lerp(-SWEEP_HALF, SWEEP_HALF, u), dist, y)), k)
    return f


LUNGE_FLY = 0.5               # AbDuel.FLY: in the air
LUNGE_END = BLOW_AT + LUNGE_FLY + 0.9
_duel_lunge = keyed([
    (0.0, {'hips': (0, -0.3, 0.02), 'torso': (32, 0, 0), 'head': (-28, 0, 0), 'jaw': 8, 'arm_r': (-28, 0, 4), 'arm_l': (-26, 0, -4),
           'fore_r': -26, 'fore_l': -26, 'foot_r': (0, -0.14, 0), 'foot_l': (0, 0.12, 0)}, 'ease'),
    # a breath in, curled up small
    (0.24, {'hips': (0, -0.34, -0.04), 'torso': (36, 0, 0), 'head': (2, 0, 0), 'jaw': 0, 'arm_r': (-16, 0, 12), 'arm_l': (-12, 0, -12),
            'fore_r': -34, 'fore_l': -34}, 'ease'),
    # and out: arms flung as wide as they go, on spread legs, roaring
    (0.52, {'hips': (0, -0.05, -0.06), 'torso': (-10, 0, 0), 'head': (-14, 0, 0), 'jaw': 40, 'arm_r': (-36, -20, -66), 'arm_l': (-32, 20, 66),
            'fore_r': -30, 'fore_l': -30}, 'out'),
    (1.0, {'hips': (0, -0.2, -0.16), 'torso': (-14, 0, 0), 'head': (-16, 0, 0), 'jaw': 42, 'arm_r': (-40, -28, -78), 'arm_l': (-36, 28, 78),
           'fore_r': -26, 'fore_l': -26}, 'flow'),
    (BLOW_AT - 0.06, {'hips': (0, -0.34, -0.2), 'torso': (6, 0, 0), 'head': (-20, 0, 0), 'jaw': 34}, 'ease'),
    # throws himself, stretched out flat over the floor
    (BLOW_AT + 0.14, {'hips': (0, 0.3, 0.12), 'torso': (44, 0, 0), 'head': (-44, 0, 0), 'jaw': 38, 'arm_r': (-70, -30, -60), 'arm_l': (-66, 30, 60),
                      'fore_r': -14, 'fore_l': -14, 'foot_r': (0.62, -0.62, 40), 'foot_l': (0.56, -0.54, 36)}, 'out'),
    # his arms shut on nothing
    (BLOW_AT + LUNGE_FLY - 0.1, {'hips': (0, 0.16, 0.1), 'torso': (40, 0, 0), 'head': (-30, 0, 0), 'jaw': 16, 'arm_r': (-62, 34, 4),
                                 'arm_l': (-66, -34, -4), 'fore_r': -58, 'fore_l': -58, 'foot_r': (0.4, -0.3, 20), 'foot_l': (0.4, -0.14, 16)}, 'flow'),
    (BLOW_AT + LUNGE_FLY, {'hips': (0, -0.4, 0.1), 'torso': (46, 0, 0), 'head': (-24, 0, 0), 'jaw': 6, 'arm_r': (-52, 46, 12), 'arm_l': (-56, -46, -12),
                           'fore_r': -84, 'fore_l': -84, 'foot_r': (0, -0.2, 0), 'foot_l': (0, 0.26, 0)}, 'snap'),
    (BLOW_AT + LUNGE_FLY + 0.067, {}, 'hold'),
    # looks at what he caught
    (BLOW_AT + LUNGE_FLY + 0.36, {'hips': (0, -0.36, 0.04), 'torso': (40, 6, 0), 'head': (10, -8, 6), 'jaw': 14}, 'out'),
    (BLOW_AT + LUNGE_FLY + 0.6, {'hips': (0, -0.3, 0.0), 'torso': (28, 14, 0), 'head': (0, 24, -4), 'jaw': 22, 'arm_r': (-40, 6, -20),
                                 'arm_l': (-40, -6, 20), 'fore_r': -44, 'fore_l': -44}, 'flow'),
    (LUNGE_END, {'hips': (0, -0.3, 0.02), 'torso': (32, 0, 0), 'head': (-28, 0, 0), 'jaw': 8, 'arm_r': (-28, 0, 4), 'arm_l': (-26, 0, -4),
                 'fore_r': -26, 'fore_l': -26, 'foot_r': (0, -0.14, 0), 'foot_l': (0, 0.12, 0)}, 'ease'),
], hits=(BLOW_AT + LUNGE_FLY, BLOW_AT + LUNGE_FLY + 0.067), jolts=((BLOW_AT + LUNGE_FLY + 0.067, 0.9),))


def duel_lunge(t):
    f = _duel_lunge(t)
    wide = 17.0 * ramp(t, 0.24, 0.52) * (1 - ramp(t, BLOW_AT + LUNGE_FLY - 0.15, BLOW_AT + LUNGE_FLY))      # room between his legs
    for side, d in (('R', -1), ('L', 1)):
        for part, k in (('Leg', 1), ('Foot', -1)):
            r = f[part + side]['r']
            f[part + side] = {'r': (r[0], r[1], r[2] + k * d * wide)}
    roar = ramp(t, 0.42, 0.54) * (1 - ramp(t, 0.98, 1.08))
    q1, q2 = math.sin(TAU * 9 * t), math.sin(TAU * 9 * t - 1.2)
    for n, d in (('Head', (1.6 * q1, 1.2 * q2, 2.2 * q1)), ('Jaw', (3.0 * q2, 0, 0)), ('Torso', (0.7 * q2, 0, 0)),
                 ('ForeR', (2.2 * q2, 0, 0)), ('ForeL', (2.2 * q1, 0, 0))):
        f[n] = {**f[n], 'r': tuple(a + roar * b for a, b in zip(f[n]['r'], d))}
    return f


FLOORED = 3.0                 # AbLiveFloor.FLOORED: on his back
FLOORED_LEN = FLOORED + 0.8


def floored(t):
    """Struck on the back with his fists in the floor: he is torn off them, goes over onto his back, lies there pedalling, and rolls
    himself up again."""
    if t < 1.25:
        f = die_heavy(0.12 + t * 1.12)
        k = 1 - ramp(t, 0.0, 0.22)
        if k > 0:
            f = blend_frames(f, quake_hold(0.0), k)
        return f
    f = die_heavy(1.6)
    u = t - 1.25
    on = ramp(u, 0.1, 0.4) * (1 - ramp(t, FLOORED - 0.35, FLOORED))
    p = TAU * u / 0.85
    s, s1, s2 = math.sin(p), math.sin(p - 0.7), math.sin(p - 1.5)

    def add(n, d):
        f[n] = {**f[n], 'r': tuple(a + on * b for a, b in zip(f[n]['r'], d))}
    add('Hips', (0, 0, 5 * s)), add('Torso', (4 * s1, 6 * s, 0)), add('Head', (14 + 8 * s2, 12 * s1, 0)), add('Jaw', (10 + 8 * s1, 0, 0))
    add('ShoulderR', (26 * s, 0, 8 * s1)), add('ShoulderL', (-24 * s1, 0, 8 * s)), add('ForeR', (-20 - 14 * s1, 0, 0)), add('ForeL', (-20 + 14 * s2, 0, 0))
    add('LegR', (-14 - 16 * s1, 0, 0)), add('LegL', (-14 + 16 * s1, 0, 0)), add('ShinR', (22 + 16 * s2, 0, 0)), add('ShinL', (22 - 16 * s2, 0, 0))
    if t > FLOORED - 0.3:                                         # rocks back and throws himself up onto his fists
        up = {**_duel_slam(0.0)}
        crouch = land(LAND_AT + 0.2)
        a = ramp(t, FLOORED - 0.25, FLOORED + 0.3)
        f = blend_frames(f, crouch, a)
        f = blend_frames(f, up, ramp(t, FLOORED + 0.25, FLOORED_LEN))
    return f


# The Rampage (ab_rampage.gd) as one move (Drayton, Dec 24 2026: "the 3 move combo just feels wrong", then picked "One flowing 3-hit
# combo": before, he slid back, stood and glided in with his feet planted before every blow, each from scratch). He bounds in with
# the slam; his left fist never leaves the floor, it is dragged round from where it landed into the low sweep; that swing carries
# him round into the haymaker. He strides on one foot into each (the game moves him only while a foot is off the floor). The shapes
# still mean what the boss's do: both fists straight overhead = step aside, a fist dragged along the floor = jump, arms flung wide
# and a roar = slide.
HOP = (0.8, 1.16)              # off the floor, into the slam (AbRampage.BOUND)
_rampage_keys = keyed([
    (0.0, {'hips': (0, -0.3, 0.02), 'torso': (32, 0, 0), 'head': (-28, 0, 0), 'jaw': 8, 'arm_r': (-28, 0, 4), 'arm_l': (-26, 0, -4),
           'fore_r': -26, 'fore_l': -26, 'foot_r': (0, -0.14, 0), 'foot_l': (0, 0.12, 0)}, 'ease'),
    (0.16, {'hips': (0, -0.42, -0.03), 'torso': (40, 0, 0), 'head': (-32, 0, 0), 'jaw': 4}, 'ease'),
    # 1. up off the floor, one foot stamping forward under him
    (0.4, {'hips': (-0.07, -0.1, -0.02), 'torso': (10, 0, 4), 'head': (-12, 0, -3), 'jaw': 20, 'arm_r': (-50, -4, -16), 'arm_l': (-70, 2, 16),
           'fore_r': -74, 'fore_l': -56, 'foot_l': (0.24, 0.02, -14)}, 'flow'),
    (0.58, {'hips': (0.02, -0.16, 0.02), 'torso': (0, 0, -2), 'head': (-4, 0, 2), 'jaw': 28, 'arm_r': (-88, -8, -30), 'arm_l': (-118, 3, 28),
            'fore_r': -80, 'fore_l': -54, 'foot_l': (0, 0.16, 0)}, 'flow'),
    # sinks into his legs, both fists straight overhead...
    (HOP[0], {'hips': (0, -0.32, -0.08), 'torso': (-6, 0, 0), 'head': (0, 0, 0), 'jaw': 34, 'arm_r': (-102, -9, -35), 'arm_l': (-142, 3, 33),
              'fore_r': -78, 'fore_l': -52, 'foot_r': (0, -0.14, -4)}, 'ease'),
    # ...and springs, both feet off the floor, still stretching up
    (HOP[0] + 0.19, {'hips': (0, 0.34, 0.0), 'torso': (-20, 0, 0), 'head': (10, 0, 0), 'jaw': 42, 'arm_r': (-107, -9, -36), 'arm_l': (-149, 3, 33),
                     'fore_r': -78, 'fore_l': -52, 'foot_r': (0.34, -0.3, 34), 'foot_l': (0.4, 0.0, 14)}, 'flow'),
    (R_SLAM, {'hips': (0, -0.46, 0.24), 'torso': (56, 0, 0), 'head': (-46, 0, 0), 'jaw': 6, 'arm_r': (-56, 0, 10), 'arm_l': (-56, 0, -10),
              'fore_r': -4, 'fore_l': -4, 'foot_r': (0.04, -0.16, -18), 'foot_l': (0, 0.3, 0)}, 'snap'),
    (R_SLAM + 0.067, {}, 'hold'),
    # 2. the right fist comes free, the left stays down: his weight goes over onto it as he turns, the right foot swinging through
    (R_SLAM + 0.24, {'hips': (0.1, -0.44, 0.14), 'hips_r': (0, 5, -2), 'torso': (44, 8, -5), 'head': (-36, -6, 4), 'jaw': 14, 'arm_r': (-22, 0, 2),
                     'arm_l': (-44, 14, 0), 'fore_r': -30, 'fore_l': -28, 'foot_r': (0.12, -0.06, -14)}, 'flow'),
    (R_SLAM + 0.46, {'hips': (0.22, -0.5, 0.02), 'hips_r': (0, 12, -5), 'torso': (28, 22, -14), 'head': (-24, -20, 12), 'jaw': 24, 'arm_r': (22, 0, 10),
                     'arm_l': (-20, 34, 14), 'fore_l': -62, 'foot_r': (0.2, 0.16, -6)}, 'flow'),
    (R_LOW - 0.03, {'hips': (0.28, -0.5, -0.04), 'hips_r': (0, 16, -6), 'torso': (22, 32, -18), 'head': (-18, -30, 15), 'jaw': 32, 'arm_r': (38, 0, 14),
                    'arm_l': (-6, 40, 22), 'fore_r': -30, 'fore_l': -74, 'foot_r': (0, 0.3, 0), 'foot_l': (0, 0.06, 0)}, 'ease'),
    # ripped round through the floor, hips first
    (R_LOW + 0.5 * R_SWEEP, {'hips': (0.02, -0.46, 0.1), 'hips_r': (0, -8, 0), 'torso': (32, -4, 0), 'head': (-24, 2, 0), 'jaw': 22, 'arm_l': (-38, -24, -2),
                             'fore_l': -8, 'arm_r': (26, -10, -8), 'fore_r': -40}, 'flow'),
    (R_LOW + R_SWEEP, {'hips': (-0.08, -0.34, 0.12), 'hips_r': (0, -26, 0), 'torso': (24, -42, 4), 'head': (-16, 30, 0), 'jaw': 14, 'arm_l': (-46, -92, -6),
                       'fore_l': -6, 'arm_r': (0, -30, -14), 'fore_r': -28, 'foot_l': (0.08, -0.04, -16)}, 'flow'),
    # 3. it carries him on round and up: the right club cocked behind him, the left arm flung out, the left foot striding through, a roar
    (R_LOW + R_SWEEP + 0.2, {'hips': (-0.1, -0.2, 0.06), 'hips_r': (0, -26, 0), 'torso': (6, -46, -3), 'head': (-10, 44, 0), 'jaw': 32, 'arm_l': (-50, -40, 34),
                             'fore_l': -18, 'arm_r': (-30, -44, -34), 'fore_r': -26, 'foot_l': (0.22, 0.12, -10)}, 'flow'),
    (R_HIGH - 0.05, {'hips': (-0.08, -0.08, -0.06), 'hips_r': (0, -14, 0), 'torso': (-8, -28, -6), 'head': (-12, 34, 2), 'jaw': 42, 'arm_l': (-34, 14, 62),
                     'fore_l': -24, 'arm_r': (-50, -50, -50), 'fore_r': -26, 'foot_l': (0, 0.3, 0), 'foot_r': (0, -0.04, -6)}, 'ease'),
    (R_HIGH + R_SWEEP * 0.5, {'hips': (0.0, -0.22, 0.12), 'hips_r': (0, 0, 0), 'torso': (20, 0, 0), 'head': (-14, 0, 0), 'jaw': 24,
                              'arm_r': (-62, -8, -6), 'fore_r': -12, 'arm_l': (12, 0, 20), 'foot_r': (0.16, 0.1, -10)}, 'flow'),
    (R_END, {'hips': (0.08, -0.22, 0.2), 'hips_r': (0, 26, 0), 'torso': (24, 46, 6), 'head': (-12, -26, 0), 'jaw': 10,
             'arm_r': (-58, 85, 0), 'fore_r': -6, 'arm_l': (24, 0, 18), 'foot_r': (0, 0.34, 0), 'foot_l': (0, 0.1, 0)}, 'flow'),
    # ...and it overbalances: the swing carries it round, it staggers, catches itself and sags into its daze
    (R_END + 0.2, {'hips': (0.13, -0.2, 0.2), 'hips_r': (0, 32, -5), 'torso': (24, 60, 12), 'head': (8, -22, -12),
                   'arm_r': (-46, 78, 6), 'foot_l': (0.1, -0.08, -14)}, 'out'),
    (R_END + 0.42, {'hips': (0.03, -0.3, 0.08), 'hips_r': (0, 14, 0), 'torso': (28, 22, 4), 'head': (24, -4, -6), 'jaw': 22,
                    'arm_r': (-14, 20, 0), 'fore_r': 2, 'arm_l': (8, 0, 8), 'foot_l': (0, -0.08, 0), 'foot_r': (0, 0.2, 0)}, 'flow'),
    (RAMPAGE_T, {'hips': (0, -0.17, 0.05), 'hips_r': (0, 4, 0), 'torso': (22, 0, 0), 'head': (26, 0, 0), 'jaw': 18,
                 'arm_r': (0, 0, 0), 'fore_r': 0, 'arm_l': (0, 0, 0), 'fore_l': 0, 'foot_r': (0, 0.08, 0),
                 'foot_l': (0, -0.08, 0)}, 'ease'),
], hits=(R_SLAM, R_SLAM + 0.067), jolts=((R_SLAM + 0.067, 1.2),))


def _left_fist(t):
    """Where the left fist is from the slam on: down before him, dragged out round to his left, then ripped across."""
    a, d = math.degrees(math.atan2(SLAM_FISTS['L'][0], SLAM_FISTS['L'][2])), math.hypot(SLAM_FISTS['L'][0], SLAM_FISTS['L'][2])
    if t < R_LOW:
        k = ramp(t, R_SLAM + 0.1, R_LOW)
        return _on_ring(lerp(a, SWEEP_HALF, k), lerp(d, 1.95, k), lerp(SLAM_FISTS['L'][1], 0.4 / GAME_SCALE, k))
    return _on_ring(lerp(SWEEP_HALF, -SWEEP_HALF, ease((t - R_LOW) / R_SWEEP)), 1.95, 0.4 / GAME_SCALE)


_LEFT, _WIDE = [], {}


def _nudge(f, side, r, target, near, most=8.0):
    """The shoulder angles `r` turned (at most `most` degrees a joint) toward the ones that put the club's far end on `target`, leaning
    a little to the keyed ones, `near`."""
    key, tip = 'Shoulder' + side, _club_tip(side)

    def end(a):
        return (fk(_root(), {**f, key: {**f[key], 'r': tuple(a)}})['Fore' + side] @ tip)[:3]
    r = np.asarray(r, float)
    p = end(r)
    J = np.array([(end(r + d) - p) / 0.5 for d in 0.5 * np.eye(3)]).T
    lean = 0.0015
    A = J.T @ J + (lean ** 2 + 1e-6) * np.eye(3)
    d = np.linalg.solve(A, J.T @ (np.asarray(target, float) - p) + lean ** 2 * (np.asarray(near, float) - r))
    return r + d * min(1.0, most / max(np.abs(d).max(), 1e-9))


def _left_arm(t):
    """The left shoulder that keeps the fist there, solved a frame at a time from the slam on, each from the one before (solved from
    the keys instead, it jumped from one way of holding the arm to another)."""
    if not _LEFT:
        r = drive(_rampage_keys(R_SLAM), 'L', R_SLAM, 0, R_SLAM, _rampage_keys(R_SLAM), _rampage_keys, SLAM_FISTS['L'])['ShoulderL']['r']
        for i in range(int((R_LOW + R_SWEEP + 0.3 - R_SLAM) * 60) + 2):
            u = R_SLAM + i / 60
            f = {**_rampage_keys(u), 'ShoulderL': {'r': r}}
            for _ in range(8 if i == 0 else 2):                  # a few steps downhill, small enough not to leap to another way
                r = _nudge(f, 'L', r, _left_fist(min(u, R_LOW + R_SWEEP)), _rampage_keys(u)['ShoulderL']['r'])
            _LEFT.append(np.array(r))
    x = (t - R_SLAM) * 60
    i = min(int(x), len(_LEFT) - 2)
    return tuple(lerp(_LEFT[i], _LEFT[i + 1], x - i))


def rampage(t):
    f = _rampage_keys(t)
    top = HOP[0] + 0.19
    if t > RAMPAGE_T - 0.25:                                     # into `stunned`, which the game plays next
        f = blend_frames(f, stunned(0.0), ramp(t, RAMPAGE_T - 0.25, RAMPAGE_T))
    if top < t < R_SLAM + 0.4:                                   # both fists into the floor
        g = drive(f, 'R', t, top, R_SLAM, _rampage_keys(top), _rampage_keys, SLAM_FISTS['R'])
        f = _blend_arm(f, 'R', g, 1 - ramp(t, R_SLAM + 0.1, R_SLAM + 0.4))
    if top < t < R_SLAM:
        x = ((t - top) / (R_SLAM - top)) ** 2
        f['ShoulderL'] = {'r': tuple(lerp(np.array(_rampage_keys(top)['ShoulderL']['r']), np.array(_left_arm(R_SLAM)), x))}
    elif R_SLAM <= t <= R_LOW + R_SWEEP + 0.25:                  # the left stays in it, all the way round
        f = _blend_arm(f, 'L', {'ShoulderL': {'r': _left_arm(t)}}, 1 - ramp(t, R_LOW + R_SWEEP, R_LOW + R_SWEEP + 0.25))
    lead = 0.12
    if R_LOW + R_SWEEP + 0.1 < t < R_HIGH + 0.2:                 # arms flung wide, whichever way his body is turned
        k = ramp(t, R_LOW + R_SWEEP + 0.1, R_HIGH - 0.08) * (1 - ramp(t, R_HIGH, R_HIGH + 0.2))
        if not _WIDE:                                            # (solved once, there: a frame at a time an arm snapped over)
            g = _rampage_keys(R_HIGH - 0.08)
            _WIDE.update(aim_club(dict(g), 'L', _on_ring(78, 2.1, 1.9)))
            _WIDE['ShoulderR'] = aim_club(dict(g), 'R', _on_ring(-92, 2.1, 1.75))['ShoulderR']
        f = _blend_arm(f, 'L', _WIDE, k)
        f = _blend_arm(f, 'R', _WIDE, k * (1 - ramp(t, R_HIGH - lead, R_HIGH)))
    if R_HIGH - lead <= t <= R_END + 0.25:                       # high: from its right across to its left, head height
        k = clamp01((t - (R_HIGH - lead)) / lead) * (1 - ramp(t, R_END, R_END + 0.25))
        b = lerp(-SWEEP_HALF, SWEEP_HALF, ease((t - R_HIGH) / R_SWEEP))
        f = _blend_arm(f, 'R', aim_club(dict(f), 'R', _on_ring(b, 2.15, 1.7 / GAME_SCALE)), k)
    return f


PAW_AT = 2.0                  # WIND_HEAVY: his charge goes (AbPillarCharge)
_paw_keys = keyed([
    (0.0, {}, 'ease'),
    # straight down onto its fists like a bull: the only thing it does on all fours (the Wrecker's wind-up rears up and roars
    # first, which from the front was the same start as three other attacks)
    (0.36, {'hips': (0, -0.42, -0.14), 'torso': (32, 0, 0), 'head': (-34, 0, 0), 'jaw': 10, 'arm_r': (-17, 2, -6), 'arm_l': (-24, -2, 6),
            'fore_r': -44, 'fore_l': -50, 'foot_l': (0, 0.1, 0)}, 'snap'),
    (0.43, {}, 'hold'),
    (0.8, {'hips': (-0.05, -0.4, -0.2), 'torso': (33, -6, 2), 'head': (-34, 6, 3), 'jaw': 18}, 'flow'),
    (1.25, {'hips': (0.05, -0.42, -0.24), 'torso': (35, 6, -2), 'head': (-36, -6, -3), 'jaw': 12}, 'flow'),
    # rocks right back on its haunches, coiled
    (1.8, {'hips': (0, -0.48, -0.42), 'torso': (40, 0, 0), 'head': (-40, 0, 0), 'jaw': 6, 'arm_r': (-34, 2, -6), 'arm_l': (-40, -2, 6),
           'fore_r': -26, 'fore_l': -30}, 'ease'),
    (PAW_AT, {'hips': (0, -0.2, 0.26), 'torso': (34, 0, 0), 'head': (-28, 0, 0), 'jaw': 24, 'arm_r': (-76, 0, -10),
              'arm_l': (-66, 0, 10), 'fore_r': -8, 'fore_l': -8}, 'snap'),
    (PAW_AT + 0.1, {}, 'hold'),
], hits=(0.36, 0.43, PAW_AT), jolts=((0.43, 0.9),))


def paw(t):
    """His charge's wind-up: he drops onto all fours at once, rakes the floor with one foot three times, rocks back and goes."""
    f = _paw_keys(t)
    scrape = bump(t, 0.55, 0.85) + bump(t, 0.92, 1.22) + bump(t, 1.29, 1.59)
    push = ramp(t, 1.86, PAW_AT)
    legs(f, f['Hips']['t'], at('R', 0.08 * scrape + 0.04 * push, -0.36 * scrape - 0.1 * push), at('L', 0, 0.1 * ramp(t, 0.1, 0.36)),
         -18 * scrape - 20 * push, 0)
    return f


# ===================================================================== keeping it out of the floor
_ROOT = None
_MESH_PTS = {}


def _root():
    global _ROOT
    if _ROOT is None:
        _ROOT = build()
        for nd in walk_nodes(_ROOT):
            if getattr(nd, 'pts', None) is not None:
                _MESH_PTS[nd.name] = np.c_[nd.pts, np.ones(len(nd.pts))]
            elif nd.mesh is not None and nd.skin is None:
                pts = np.concatenate([np.asarray(g[0]) for g in nd.mesh.groups.values()])
                _MESH_PTS[nd.name] = np.c_[pts, np.ones(len(pts))]
    return _ROOT


def _low(frame, names=None):
    W = fk(_root(), frame)
    return min((_MESH_PTS[n] @ W[n].T)[:, 1].min() for n in _MESH_PTS
               if (names is None or n in names) and n != 'HeldShard')


def fists_clear(fn, floor=0.03):
    """No club through the floor: swing that arm further forward (out in front) until it just clears."""
    def g(t):
        f = fn(t)
        for s in 'RL':
            r = f['Shoulder' + s]['r']

            def turned(a):
                return {**f, 'Shoulder' + s: {**f['Shoulder' + s], 'r': (r[0] - a, r[1], r[2])}}
            if _low(f, {'Fore' + s}) >= floor:
                continue
            hi = next((a for a in range(3, 76, 3) if _low(turned(a), {'Fore' + s}) >= floor), 75)
            lo = hi - 3.0                              # just enough, exactly: whole steps made the clubs jitter
            for _ in range(6):
                mid = (lo + hi) / 2
                lo, hi = (lo, mid) if _low(turned(mid), {'Fore' + s}) >= floor else (mid, hi)
            f = turned(hi)
        return f
    return g


def grounded(fn, from_t):
    """A body on the floor: lifted so nothing goes through it, and from `from_t` on brought down onto it."""
    def g(t):
        f = fn(t)
        low = _low(f)
        lift = -low if (low < 0 or t >= from_t) else 0.0
        h = f['Hips']['t']
        f['Hips'] = {**f['Hips'], 't': (h[0], h[1] + lift, h[2])}
        return f
    return g


CLIPS = [('idle', IDLE_T, idle), ('walk', WALK_T, walk), ('charge', CHARGE_T, charge), ('charge_windup', 1.1, charge_windup),
         ('slam', 1.8, slam), ('throw', THROW_LEN, throw), ('stunned', 1.6, stunned), ('leap_windup', 0.8, leap_windup),
         ('leap_air', 0.6, leap_air), ('land', 0.7, land), ('die', DIE_BREAK + 0.1, die), ('die_heavy', 0.6, die_heavy),
         ('rampage', RAMPAGE_T, rampage), ('wreck_windup', WRECK_AT + 0.1, wreck_windup),
         ('quake', QUAKE_LEN, quake), ('quake_hold', STRAIN_T, quake_hold), ('quake_free', 1.0, quake_free), ('clash', CLASH_LEN, clash),
         ('stance', STANCE_T, stance), ('duel_slam', BLOW_AT + SLAM_STICK + SLAM_END, duel_slam), ('duel_plough', PLOUGH_END, duel_plough),
         ('duel_lunge', LUNGE_END, duel_lunge), ('floored', FLOORED_LEN, floored), ('paw', PAW_AT + 0.1, paw)]
def _rampage_clear(t):
    """The slam's fists are driven into the floor, like the boss's, and the left stays there; after that no club goes through it."""
    return rampage(t) if t < R_LOW + R_SWEEP else _rampage_over(t)


_rampage_over = fists_clear(rampage)
CLIPS = [(n, ln, _rampage_clear) if n == 'rampage' else (n, ln, grounded(fists_clear(fn), 1.0) if n == 'floored' else grounded(fists_clear(fn), DIE_DOWN) if n == 'die' else
          fn if n in ('walk', 'charge', 'stance', 'duel_slam', 'throw', 'die_heavy') or n.startswith('quake') else fists_clear(fn))      # (those are solved to the floor already, or driven into it)
         for n, ln, fn in CLIPS]


# ===================================================================== forward kinematics (for checks)
def fk(root, frame):
    out = {}

    def go(nd, parent):
        o = frame.get(nd.name, {})
        t = nd.t + np.asarray(o.get('t', (0, 0, 0)), float)
        q = quat_mul(nd.r, quat(*o.get('r', (0, 0, 0))))
        s = nd.s * np.asarray(o.get('s', (1, 1, 1)), float)
        w = parent @ trs_matrix(t, q, s)
        out[nd.name] = w
        for c in nd.children:
            go(c, w)
    go(root, np.eye(4))
    return out


def walk_nodes(nd):
    yield nd
    for c in nd.children:
        yield from walk_nodes(c)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 and not sys.argv[1].startswith('--') else \
        os.path.join(HERE, '..', '..', 'assets', 'models', 'enemies')
    os.makedirs(out, exist_ok=True)
    root = _root()
    only = next((a[7:].split(',') for a in sys.argv if a.startswith('--only=')), None)       # (a quick look at a clip or two: --only=slam,walk)
    anims = [Anim(n, ln, fn, FPS) for n, ln, fn in CLIPS if only is None or n in only]
    path = os.path.join(out, 'opalbuster.glb')
    J_ = write_glb(path, root, anims, indexed=True)
    tris = sum(len(g[0]) // 3 for nd in walk_nodes(root) if nd.mesh for g in nd.mesh.groups.values())
    print(f'opalbuster.glb  nodes={len(J_["nodes"])}  tris={tris}  {os.path.getsize(path) // 1024} KB  '
          f'anims={[a.name for a in anims]}')
    if '--check' in sys.argv:
        for n, ln, fn in CLIPS:
            lows = [(round(t, 2), round(_low(fn(t), {'FootR', 'FootL'}), 3), round(_low(fn(t), {'ForeR', 'ForeL'}), 3))
                    for t in np.linspace(0, ln, 7)]
            print(n, lows)


if __name__ == '__main__':
    main()
