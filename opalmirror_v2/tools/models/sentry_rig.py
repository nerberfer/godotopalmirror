"""The Sand Sentry's skeleton, parts and clips. Run: python3 sentry_rig.py [out.glb]   (the shapes are sentry_body.py)"""
import math
import os
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np

import sentry_body as sb
from glb_kit import Anim, Material, Mesh, Node, paint_noise, to_img, write_glb

# Each joint carries one storey of the tower: the flesh between storeys is what bends.
JOINTS = {'J1': 0.25, 'J2': 0.93, 'J3': 1.35, 'J4': 1.8}                       # name -> the height it turns at
CARRY = {'J1': ('Eye3', 'BlockLow', 'BlockHeel'), 'J2': ('Eye2', 'Eye4', 'BlockLeft', 'BlockRight'),
         'J3': ('Eye1', 'BlockBack'), 'J4': ('BlockTop', 'Eye0')}
TRIS = dict(Core=13000, Rubble=6000, BlockTop=4500)


def _part(nm):
    s = sb.core() if nm == 'Core' else sb.rubble() if nm == 'Rubble' else sb.block(nm)
    m, v, f = sb.painted(s, nm, TRIS.get(nm, 1800), 0.0, nm == 'Core')
    return nm, m, s


def shift(m, by):
    for g in m.groups.values():
        g[0] = [np.asarray(p) - by for p in g[0]]
    return m


def bind(pos):
    """The storeys a point of the flesh follows, by its height."""
    y = np.asarray(pos)[:, 1]
    hs = list(JOINTS.values())
    k = np.stack([np.clip((y - h) / 0.16 + 0.5, 0, 1) for h in hs], 1)
    k = k * k * (3 - 2 * k)
    w = np.stack([1 - k[:, 0], k[:, 0] - k[:, 1], k[:, 1] - k[:, 2], k[:, 2] - k[:, 3], k[:, 3]], 1).clip(0)
    top = np.argsort(-w, 1)[:, :4]
    ww = np.take_along_axis(w, top, 1)
    return top, ww / ww.sum(1, keepdims=True)


def build():
    with ProcessPoolExecutor(4) as ex:
        parts = {n: (m, s) for n, m, s in ex.map(_part, ['Core', 'Rubble', *sb.BLOCKS])}
    eye = Material('sentry_eye', sb.eye_tex(), rough=0.7, emissive=(1.0, 0.38, 0.26), emissive_tex=True)
    lidm = Material('sentry_lid', sb.lid_tex(), rough=0.6, double=True)
    blood = Material('sentry_blood', to_img(paint_noise(8, 8, ['#c4221c', '#b01a1a', '#d8301f'], [60, 25, 15], 5, cluster=2)),
                     rough=0.15, emissive=(0.16, 0.16, 0.16), emissive_tex=True)
    poolm = Material('sentry_pool', to_img(paint_noise(32, 32, ['#5a1218', '#7a1a1c', '#3a0c14', '#9a2622'], [42, 28, 20, 10], 52, cluster=2)), rough=0.25)
    root = Node('SandSentry')
    root.add(Node('Rubble', parts['Rubble'][0]), Node('Pool', sb.pool(poolm)))
    core = root.add(Node('Core'))
    at, node = np.zeros(3), core
    joints, where = {}, {}
    for j, h in JOINTS.items():
        p = np.array((0, h, 0.0))
        node = node.add(Node(j, t=tuple(p - at)))
        at, joints[j], where[j] = p, node, p
    cm, cs = parts['Core']
    rng = np.random.default_rng(6)
    for nm, down in (('Eye1', 0.5), ('Eye2', 0.42), ('Eye3', 0.62), ('Eye4', 0.4)):
        sb.tears(cm, blood, cs, nm, rng, down)
    cm.binder = bind
    root.add(Node('CoreMesh', cm, skin=[core, *joints.values()]))
    for j, names in CARRY.items():
        for nm in names:
            if nm.startswith('Block'):
                c = np.array(sb.BLOCKS[nm][0])
                m, s = parts[nm]
                if nm == 'BlockTop':
                    sb.tears(m, blood, s, 'Eye0', rng, 0.62, 5)
                joints[j].add(Node(nm, shift(m, c), t=tuple(c - where[j])))
                continue
            c, r, (yaw, up), _, (a, b) = sb.EYES[nm]
            i = nm[-1]
            sock = joints[j].add(Node('Socket' + i, t=tuple(np.array(c) - where[j]), r=(-up, yaw, 0)))
            sock.add(Node(nm, sb.eyeball(nm, r, eye)), Node('LidU' + i, sb.lid('LidU' + i, r, a, True, lidm)),
                     Node('LidL' + i, sb.lid('LidL' + i, r, b, False, lidm)))
    return root


def bump(t, at, half):
    """0 to 1 and back round `at`."""
    x = abs(t - at) / half
    return 0.0 if x >= 1 else (1 - x * x) ** 2


def idle(t):                       # 6 s: it breathes, turns its storeys against each other, blinks one eye at a time, looks about
    w = lambda per, ph=0.0: math.sin(math.tau * t / per + ph)
    out = {'J1': {'r': (0.6 * w(3), 1.6 * w(6), 0.8 * w(6, 1.0))}, 'J2': {'r': (0.8 * w(3, -0.5), -2.2 * w(6, -0.4), 1.0 * w(6, 2.2))},
           'J3': {'r': (-0.7 * w(3, -0.9), 2.4 * w(6, -0.8), -1.0 * w(6, 0.3))}, 'J4': {'r': (0.8 * w(3, -1.3), -2.0 * w(6, -1.2), 0.9 * w(6, 1.8))}}
    looks = ((0.3, 0, 0), (1.3, 11, -3), (2.5, -8, 5), (3.4, 4, 2), (4.6, -12, -2), (5.5, 0, 0))
    blinks = {'0': (3.35,), '1': (1.2, 4.9), '2': (2.3,), '3': (0.8, 4.2), '4': (2.0, 5.2)}
    for i, bs in blinks.items():
        u = (t + 0.37 * int(i)) % 6.0
        yaw = pitch = 0.0
        for (a, y0, p0), (b, y1, p1) in zip(looks, looks[1:]):      # eyes jump, then hold
            if a <= u < b:
                k = min(max((u - b + 0.12) / 0.12, 0), 1)
                k = k * k * (3 - 2 * k)
                yaw, pitch = y0 + (y1 - y0) * k, p0 + (p1 - p0) * k
        shut = max(bump(t, b, 0.14) for b in bs)
        out['Eye' + i] = {'r': (pitch, yaw, 0)}
        out['LidU' + i] = {'r': (34 * shut, 0, 0)}
        out['LidL' + i] = {'r': (-14 * shut, 0, 0)}
    return out


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, '..', '..', 'assets', 'models', 'enemies', 'sand_sentry.glb')
    write_glb(out, build(), [Anim('idle', 6.0, idle, fps=30)], indexed=True)
    print('wrote', out)


if __name__ == '__main__':
    main()
