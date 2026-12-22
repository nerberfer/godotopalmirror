"""What the merchant is made of (Dec 22 2026): cloth sculpted with sculpt_kit (robe, hood, sleeves, sheets of cloth), long
hands, and the goods on show, which include the game's own weapon heads and pots read back from their .glb files.

Metres, x to the model's left, y up, faces +Z, origin on the floor."""
import io
import json
import math
import os
import struct

import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.spatial import cKDTree

import sculpt_kit
from chest_rig import BLACK_IRON, BRASS, GOLD, Tone, block, disc, face, flat, lacquer, metal, stud, torus, wood
from glb_kit import M, Material, Mesh, Rx, Ry, Rz, S, T, to_img, xf
from opalbuster_head import rotx, roty, rotz, tile
from sculpt_kit import Sculpt, finish

ASSETS = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'assets', 'models')
OUTLINE = 0.012


def ramp(*hexes):
    return [tuple(int(h.lstrip('#')[i:i + 2], 16) for i in (0, 2, 4)) for h in hexes]


PURPLE = ramp('#0d0918', '#160f28', '#21173a', '#2e2150', '#3d2e68', '#4f3e80', '#655399', '#816fb2', '#a392cc')     # the sprite's robe
PLUM = ramp('#140a18', '#201026', '#2f1838', '#40224a', '#52305c', '#684070', '#805686', '#9c70a0', '#ba90bc')
RED = ramp('#160809', '#260d0e', '#3a1314', '#521b1b', '#6b2523', '#84332c', '#9c4838', '#b3664c', '#c88a69')
MUD = ramp('#0b0909', '#13100f', '#1d1815', '#28221d', '#352d25', '#433a2f', '#53493b', '#665b4b', '#7d725f')
CLAY = [(92, 54, 36), (116, 70, 46), (138, 86, 58), (158, 106, 74)]
TAN = ramp('#1a120a', '#2b1e10', '#412e18', '#594022', '#73552e', '#8d6c3d', '#a68550', '#bf9f68', '#d6ba86')
GOLDC = ramp('#2c1a08', '#4a2f0e', '#6e4915', '#94671e', '#b8862b', '#d6a63e', '#ecc65c', '#f8de88', '#fff0b8')
BLACK = ramp('#020204', '#040308', '#07050d', '#0a0712', '#0e0a18', '#120d1e', '#161024', '#1a132a', '#1e1630')
SKIN = ramp('#15161c', '#22242c', '#33363f', '#474b54', '#5d6269', '#767b7f', '#909596', '#acaFac', '#c8c8c0')
BONE = ramp('#2a2118', '#43372a', '#5f5040', '#7d6b57', '#998670', '#b4a28a', '#ccbca4', '#e0d3bc', '#f0e7d4')


def cloth_relief(p, stone, fine=True, folds=(), scale=1.0):
    """Woven cloth in place of the enemies' hide: a coarse weave, small wrinkles running down, a few worn patches."""
    p = np.asarray(p, float)
    n = sculpt_kit._smooth_noise(p * (1, 0.3, 1), 0.07, 5) * 0.0034 + sculpt_kit._smooth_noise(p * (1, 0.45, 1), 0.16, 6) * 0.007
    worn = np.clip(sculpt_kit._smooth_noise(p, 0.35, 8) - 1.0, 0, 1)
    crack = 0.35 * worn
    if fine:
        n = n + 0.0010 * np.sign(np.sin(p[:, 1] * 260) * np.sin((p[:, 0] + p[:, 2]) * 260))
    return n, crack


sculpt_kit.relief = cloth_relief


def muddy(p, y=0.3):
    """Where the road has stained the cloth: solid at the hem, in blotches up to `y`."""
    return p[:, 1] < y * (0.42 + 0.3 * sculpt_kit._smooth_noise(p, 0.14, 12) + 0.12 * sculpt_kit._smooth_noise(p, 0.04, 13))


def blobcut(s, c, r, rot=np.eye(3), k=0.02):
    """Scoops an egg-shaped hollow."""
    c, r = np.asarray(c, float), np.asarray(r, float)
    m = r.max() + 2 * k
    sl, P = s.box(c - m, c + m)
    q = (P - c) @ rot
    a, b = np.linalg.norm(q / r, axis=-1), np.linalg.norm(q / (r * r), axis=-1)
    s.acc[sl] = -s._smax(-s.acc[sl], np.where(b > 1e-6, a * (1 - a) / np.maximum(b, 1e-6), r.min()).astype(np.float32), k)


def sheet(s, bone, fn, thick, nu=160, nv=160, k=0.01):
    """A sheet of cloth: fn(u, v) -> points (u, v arrays in 0..1), `thick` metres to each side of it."""
    u, v = np.meshgrid(np.linspace(0, 1, nu), np.linspace(0, 1, nv), indexing='ij')
    g = np.stack(fn(u, v), -1).reshape(-1, 3)
    g = g[~np.isnan(g[:, 0])]
    sl, P = s.box(g.min(0) - 0.06, g.max(0) + 0.06)
    d, _ = cKDTree(g).query(P.reshape(-1, 3), workers=-1, distance_upper_bound=0.2)
    d = np.where(np.isfinite(d), d, 0.2).reshape(P.shape[:3])
    s._put(bone, sl, (thick - d).astype(np.float32), k)


def cut_floor(s):
    y = s.lo[1] + s.vox * np.arange(s.n[1])
    s.acc = np.minimum(s.acc, (y - 0.004)[None, :, None].astype(np.float32))


def pleat(s, c, y0, y1, n, amp, seed, zc=0.0, x_lim=9.0):
    """Hanging folds round a robe: rounded rolls with tight valleys, none evenly spaced, deepest at the hem."""
    y = s.lo[1] + s.vox * np.arange(s.n[1])
    j = np.nonzero((y > y0) & (y < y1))[0]
    sl = (slice(None), slice(j[0], j[-1] + 1), slice(None))
    P = np.stack(np.meshgrid(*[s.lo[i] + s.vox * np.arange(s.n[i]) for i in (0, 2)], indexing='ij'), -1)
    rng = np.random.default_rng(seed)
    a, b, e = rng.uniform(0, 6, 3)
    for jj in j:
        yy = y[jj]
        t = np.clip((y1 - yy) / (y1 - y0), 0, 1)
        cx, cz = c[0], c[1] + zc * (1 - t)
        th = np.arctan2(P[..., 0] - cx, P[..., 1] - cz)
        ph = n / 2 * th + 0.8 * np.sin(2 * th + a) + 0.5 * np.sin(3 * th + b) + 0.35 * np.sin(5 * yy + e)
        f = np.abs(np.sin(ph)) ** 0.65 - 0.6
        deep = 0.7 + 0.3 * np.sin(th * 3 + e)
        w = np.abs(P[..., 0] - cx) < x_lim
        s.acc[:, jj, :] += (amp * t ** 0.7 * f * deep * w * (s.acc[:, jj, :] > -0.25)).astype(np.float32)


def hood(s, c, pitch=0.0, yaw=0.0, k=1.0, peak=0.24, drop=0.05):
    """A deep cowl round a hollow: c the middle of the opening's cave, pitch down in degrees."""
    c = np.asarray(c, float)
    R = roty(yaw) @ rotx(pitch)
    at = lambda x, y, z: tuple(c + R @ (np.array((x, y, z)) * k))
    s.blob('Hood', at(0, 0.03, -0.05), np.array((0.215, 0.27, 0.235)) * k, R, 0.05)
    s.limb('Hood', [(*at(0, 0.17, -0.08), 0.15 * k), (*at(0, 0.2, -0.2), 0.1 * k), (*at(0.02, 0.2 - drop, -0.2 - peak), 0.035 * k)], 0.06)
    rim = []
    for i in range(19):
        a = math.tau * i / 18
        x, y = 0.165 * math.sin(a), 0.225 * math.cos(a)
        z = 0.15 + 0.05 * math.cos(a) - 0.06 * abs(math.sin(a))                      # the brow juts, the cheeks fall back
        rim.append((*at(x * (1.0 if y > 0 else 0.86), y - 0.01, z), (0.036 if y > -0.1 else 0.03) * k))
    s.limb('Hood', rim, 0.03)
    cave = (at(0, -0.015, 0.1), np.array((0.138, 0.195, 0.24)) * k, R)
    return cave, R, at


def in_cave(cave, grow=1.12):
    c, r, R = cave
    def f(p):
        q = np.linalg.norm(((p - np.asarray(c)) @ R) / (np.asarray(r) * grow), axis=1)
        return q < 1
    return f


def sleeve(s, bone, a, b, c, r0, r1, hang, seed):
    """An arm from the shoulder a over the elbow b to the wrist c, its cuff wide and hanging `hang` below the wrist."""
    a, b, c = (np.asarray(p, float) for p in (a, b, c))
    s.limb(bone, [(*a, r0), (*b, r0 * 0.92), (*c, r1)], 0.05)
    d = (c - b) / np.linalg.norm(c - b)
    low = c + (0, -hang, 0) - d * 0.05
    s.limb(bone, [(*(b + (0, -0.03, 0)), r0 * 0.8), (*(low + (0, 0.02, 0)), r1 * 0.75)], 0.05)
    s.limb(bone, [(*c, r1), (*low, r1 * 0.7)], 0.04)
    rng = np.random.default_rng(seed)
    side = np.cross(d, (0, 1, 0)); side /= np.linalg.norm(side)
    up = np.cross(side, d)
    for i in range(7):                                                              # creases bunched at the elbow
        t = rng.uniform(-0.4, 0.8)
        p = b + (c - b) * t if t > 0 else b + (a - b) * -t
        off = rng.uniform(-0.6, 0.6)
        pts = [p + side * math.sin(q) * r0 * 1.02 + up * math.cos(q) * r0 * 1.02 + d * 0.05 * math.sin(2 * q + off) for q in np.linspace(-2.3, 2.3, 9) + off]
        s.carve(pts, 0.010, 0.014)
    end = (c + low) / 2 + d * r1 * 0.75
    L = np.linalg.norm(low - c) / 2 + r1 * 0.62
    ax = (c - low) / np.linalg.norm(c - low)
    zz = d - ax * (d @ ax); zz /= np.linalg.norm(zz)
    R = np.stack([np.cross(ax, zz), ax, zz], 1)
    cave = (end, np.array((r1 * 0.72, L, 0.14)), R)
    return cave


# ===================================================================== hands
def hand(name, wrist, d, up, side, curl, scale=1.0, spread=1.0, thumb=0.0, wrap=True, tris=2600):
    """A long bony hand from `wrist` pointing along d, the back of it facing `up`. side: +1 the model's left hand.
    curl: degrees each finger's joints bend toward the palm (4 values)."""
    d = np.asarray(d, float) / np.linalg.norm(d)
    up = np.asarray(up, float); up = up - d * (up @ d); up /= np.linalg.norm(up)
    x = np.cross(up, d)                                     # to the model's left when it points forward, back up
    W = np.asarray(wrist, float)
    at = lambda a, b, c: W + scale * (x * a * side + up * b + d * c)
    s = Sculpt(0.0052 * scale ** 0.5, W - 0.33 * scale, W + 0.33 * scale, ('Hand',))
    k = 0.012 * scale
    s.limb('Hand', [(*at(0, 0, -0.16), 0.03 * scale), (*at(0, 0, 0), 0.025 * scale)], k)
    s.blob('Hand', at(0, 0, 0.055), np.array((0.043, 0.02, 0.055)) * scale, np.stack([x * side, up, d], 1), k)
    for i in range(4):
        a = (i - 1.5) * 0.0235
        f = d * 1.0 + x * side * (i - 1.5) * 0.1 * spread
        f /= np.linalg.norm(f)
        p = at(-a, 0.004 - 0.004 * abs(i - 1.5), 0.092 - 0.006 * abs(i - 1.2))
        s.limb('Hand', [(*at(-a * 0.6, 0.004, 0.02), 0.011 * scale), (*p, 0.0135 * scale)], 0.008 * scale)          # tendon, knuckle
        ang = 0.0
        f = d * 1.0 - x * side * (i - 1.5) * 0.12 * spread
        f /= np.linalg.norm(f)
        for j, L in enumerate((0.052, 0.04, 0.034)):
            ang += math.radians(curl[i]) * (0.7, 1.0, 0.8)[j]
            g = f * math.cos(ang) - up * math.sin(ang)
            q = p + g * L * scale * (0.92, 1.05, 1.08, 0.85)[i]
            r = (0.0118, 0.0102, 0.0088)[j] * scale
            s.limb('Hand', [(*p, r * 1.12), (*((p + q) / 2), r * 0.85), (*q, r)], 0.005 * scale)
            p = q
        s.claw('Hand', [(*p, 0.0075 * scale), (*(p + g * 0.024 * scale), 0.002 * scale)])
    t0, t1 = at(0.03, -0.006, 0.02), at(0.066, -0.016 - 0.02 * thumb, 0.056)
    t2 = at(0.066 - 0.034 * thumb, -0.024 - 0.045 * thumb, 0.1)
    s.limb('Hand', [(*t0, 0.017 * scale), (*t1, 0.0125 * scale), (*t2, 0.0095 * scale)], 0.008 * scale)
    s.claw('Hand', [(*t2, 0.008 * scale), (*(t2 + (t2 - t1) * 0.4), 0.002 * scale)])
    def zones(p, n):
        z = (p - W) @ d / scale
        band = np.sin(z * 210 + 1.3 * np.sin((p - W) @ x * 60 / scale)) > -0.75
        return [('wrap', (z < 0.05) & band), ('gum', (z < 0.05) & ~band)] if wrap else []
    return finish(s, name, tris, 150, OUTLINE, ramps=dict(skin=SKIN, wrap=TAN, horn=ramp('#0c0b0e', '#1a171a', '#2c272a', '#453d3e', '#625654'), gum=BLACK),
                  low=False, lift=1.0, zones=zones)[0]


# ===================================================================== the game's own models as goods
_STOCK = {}                     # one copy of each material, however many goods use it


def stock(path, m=np.eye(4), into=None, name='Ware', skip=('outline',), paint=None):
    """A .glb of the game's (path under assets/models, no extension) as part of a Mesh, placed by m."""
    raw = open(os.path.join(ASSETS, path + '.glb'), 'rb').read()
    n = struct.unpack('<I', raw[12:16])[0]
    j, bin_ = json.loads(raw[20:20 + n]), raw[20 + n + 8:]
    into = into or Mesh(name, OUTLINE)

    def acc(i):
        a = j['accessors'][i]; v = j['bufferViews'][a['bufferView']]
        dt = {5126: np.float32, 5125: np.uint32, 5123: np.uint16}[a['componentType']]
        w = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3}[a['type']]
        return np.frombuffer(bin_, dt, a['count'] * w, v.get('byteOffset', 0) + a.get('byteOffset', 0)).reshape(-1, w)

    def mat(i):
        q = j['materials'][i]; pb = q.get('pbrMetallicRoughness', {})
        tex = None
        if 'baseColorTexture' in pb:
            v = j['bufferViews'][j['images'][j['textures'][pb['baseColorTexture']['index']]['source']]['bufferView']]
            tex = Image.open(io.BytesIO(bin_[v.get('byteOffset', 0):v.get('byteOffset', 0) + v['byteLength']])).convert('RGBA')
        return Material(q['name'], tex, tuple(pb.get('baseColorFactor', (1, 1, 1, 1))), tuple(q['emissiveFactor']) if 'emissiveFactor' in q else None,
                        rough=pb.get('roughnessFactor', 0.9))

    def go(i, P):
        nd = j['nodes'][i]
        x, y, z, w = nd.get('rotation', (0, 0, 0, 1))
        R = np.eye(4)
        R[:3, :3] = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                              [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]) * np.array(nd.get('scale', (1, 1, 1)))
        R[:3, 3] = nd.get('translation', (0, 0, 0))
        P = P @ R
        if 'mesh' in nd:
            for pr in j['meshes'][nd['mesh']]['primitives']:
                nm = j['materials'][pr['material']]['name']
                if any(t in nm for t in skip):
                    continue
                pos = xf(P, acc(pr['attributes']['POSITION']))
                uv = acc(pr['attributes']['TEXCOORD_0']) if 'TEXCOORD_0' in pr['attributes'] else np.zeros((len(pos), 2))
                ix = acc(pr['indices'])[:, 0] if 'indices' in pr else np.arange(len(pos))
                mm = _STOCK.get((path, pr['material'])) or _STOCK.setdefault((path, pr['material']), mat(pr['material']))
                if paint is not None:                                                  # the pots get their colours in the game
                    for k in range(0, len(ix), 3):
                        into.ptri(paint, *pos[ix[k:k + 3]])
                    continue
                g = into._g(mm)
                g[0].extend(pos[ix]); g[1].extend(uv[ix])
        for c in nd.get('children', []):
            go(c, P)
    for r in j['scenes'][0]['nodes']:
        go(r, m)
    return into


def weapon(into, head, m, haft='haft_wood'):
    """A whole weapon: a head on its haft, m placing the joint between them."""
    stock('weapons/head_' + head, m, into); stock('weapons/' + haft, m, into)


# ===================================================================== goods built here
class Goods:
    def __init__(g):
        g.wood = Tone('m_wood', wood(('#2e1c10', '#553620', '#6d4729', '#8a6038'), 3))
        g.pale = Tone('m_pale', wood(('#4e341c', '#86602f', '#a57a40', '#c49a58'), 4))
        g.iron = Tone('m_iron', metal(BLACK_IRON, 5))
        g.brass = Tone('m_brass', metal(BRASS, 6))
        g.gold = Tone('m_gold', metal(GOLD, 7), glow=0.12)
        g.rope = Material('m_rope', tile([(74, 52, 28), (104, 76, 42), (136, 104, 60), (166, 132, 82)], 2, 32, spread=3.0))
        g.leather = Material('m_leather', tile([(44, 26, 16), (62, 38, 22), (82, 52, 30), (104, 68, 40)], 5, 32, spread=3.0))
        g.pouch = Material('m_pouch', tile([(110, 78, 40), (140, 102, 54), (168, 128, 70), (194, 156, 92)], 6, 32, spread=3.0))
        g.paper = Material('m_paper', tile([(150, 128, 92), (178, 156, 116), (202, 184, 142)], 7, 32, spread=3.0))
        g.red = Tone('m_red', np.asarray(tile([(92, 28, 30), (124, 38, 36), (150, 52, 44), (172, 72, 56)], 8, 32, spread=3.0))[..., :3].astype(float))
        g.lamp = flat('m_lamp', '#ffc25e', 1.0)
        g.clay = Material('m_clay', tile(CLAY, 9, 32, spread=3.0))
        g.cork = flat('m_cork', '#8a6440')
        g.glass = {c: Tone('m_glass_' + c, metal(cols, 9, wear=0.2), glow=0.3) for c, cols in dict(
            red=('#6a1018', '#b02430', '#e0505a', '#ffc0b8'), blue=('#123a6a', '#2470b0', '#58b0e0', '#d0f4ff'),
            green=('#14502a', '#2c8a48', '#68c878', '#dcffd8'), violet=('#3c1a6a', '#6a34b0', '#a070e0', '#f0d8ff')).items()}

    def potion(g, m, at, col, k=1.0, tilt=np.eye(4)):
        X = T(*at) @ tilt @ S(k)
        t = g.glass[col]
        m.lathe(t.lo, [(0.001, 0), (0.045, 0.004), (0.06, 0.03)], 10, X)
        m.lathe(t.mid, [(0.06, 0.03), (0.06, 0.06), (0.045, 0.088), (0.02, 0.105)], 10, X, cap_bottom=False)
        m.lathe(t.hi, [(0.02, 0.105), (0.018, 0.14), (0.027, 0.145), (0.027, 0.152)], 8, X)
        m.lathe(g.cork, [(0.016, 0.15), (0.018, 0.175)], 6, X)

    def gem(g, m, at, col, r=0.05, spin=0.3):
        t = g.glass[col]; at = np.asarray(at, float); n = 7
        P = lambda rr, y: [at + (rr * math.cos(spin + math.tau * i / n), y, rr * math.sin(spin + math.tau * i / n)) for i in range(n)]
        a, b, c = P(r, 0), P(r * 0.9, r * 0.25), P(r * 0.5, r * 0.55)
        mid = at + (0, 0, 0)
        for i in range(n):
            j = (i + 1) % n
            q = (t.hi, t.mid, t.lo)[i % 3]
            face(m, t.lo if i % 2 else t.mid, [a[i], a[j], at - (0, r * 0.95, 0)], mid)
            face(m, q, [a[i], a[j], b[j], b[i]], mid)
            face(m, (t.mid, t.hi)[i % 2], [b[i], b[j], c[j], c[i]], mid)
        face(m, t.hi, c, mid)

    def pouch_(g, m, at, r, mat=None, seed=0):
        X = T(*at) @ Ry(seed * 40)
        m.lathe(mat or g.pouch, [(0.001, -r), (r * 0.65, -r * 0.93), (r, -r * 0.35), (r * 0.92, r * 0.2), (r * 0.45, r * 0.72), (r * 0.26, r * 0.85), (r * 0.5, r * 1.15)], 9, X)
        m.lathe(g.rope, [(r * 0.33, r * 0.74), (r * 0.36, r * 0.82), (r * 0.33, r * 0.9)], 9, X)

    def scroll(g, m, a, b, r=0.022):
        a, b = np.asarray(a, float), np.asarray(b, float)
        m.tube(g.paper, [a, (a + b) / 2, b], [r] * 3, 8)
        c = (a + b) / 2; d = (b - a) / np.linalg.norm(b - a)
        m.tube(g.red.mid, [c - d * 0.012, c + d * 0.012], [r * 1.18] * 2, 8)

    def lantern(g, m, at, k=1.0):
        """Hung by its ring at `at`: an iron cage round a bright pane."""
        at = np.asarray(at, float); y = lambda v: at + (0, -v * k, 0)
        torus(m, g.iron, y(0.03), (0, 0, 1), 0.03 * k, 0.007 * k, 10, 5)
        m.lathe(g.iron.hi, [(0.075, 0), (0.05, 0.03), (0.015, 0.045), (0.012, 0.06)], 6, T(*y(0.12)) @ S(k))
        m.lathe(g.iron.mid, [(0.082, 0), (0.082, 0.014)], 6, T(*y(0.13)) @ S(k))
        m.lathe(g.lamp, [(0.05, 0), (0.056, 0.07), (0.05, 0.14)], 6, T(*y(0.27)) @ S(k))
        m.lathe(g.iron.mid, [(0.05, -0.03), (0.08, -0.012), (0.082, 0.004)], 6, T(*y(0.275)) @ S(k))
        for i in range(6):
            a = math.tau * i / 6
            c = np.array((math.cos(a), 0, -math.sin(a))) * 0.066 * k
            m.tube(g.iron.lo, [y(0.275) + c, y(0.12) + c], [0.007 * k] * 2, 4)

    def coins(g, m, at, n, r, seed):
        rng = np.random.default_rng(seed)
        for i in range(n):
            q = r * math.sqrt(rng.random()); a = rng.uniform(0, math.tau)
            h = 0.012 + 0.05 * max(0, 1 - q / r) * rng.uniform(0.6, 1)
            X = T(at[0] + q * math.cos(a), at[1] + h, at[2] + q * math.sin(a)) @ Rx(rng.uniform(-35, 35)) @ Rz(rng.uniform(-35, 35))
            m.lathe(g.gold.hi if i % 3 else g.gold.mid, [(0.019, -0.003), (0.019, 0.003)], 8, X)

    def rope_(g, m, pts, r=0.009):
        m.tube(g.rope, pts, [r] * len(pts), 5)

    def bedroll(g, m, c, L, r, tone=None):
        tone = tone or g.red
        X = T(*c) @ Rz(90)
        m.lathe(tone.mid, [(r * 0.96, -L / 2), (r * 1.02, -L / 4), (r * 0.98, 0), (r * 1.03, L / 4), (r * 0.96, L / 2)], 14, X, cap_top=True)
        for e in (-1, 1):                                                         # the rolled end
            for q in (0.75, 0.45, 0.18):
                torus(m, tone if q != 0.45 else Tone('m_red2', np.full((8, 8, 3), 58.0) * (1.3, 0.4, 0.42)), (c[0] + e * L / 2, c[1], c[2]), (e, 0, 0), r * q, r * 0.13, 12, 5)
        for x in (-0.28, 0.28):
            m.lathe(g.leather, [(r * 1.05, -0.022), (r * 1.09, 0), (r * 1.05, 0.022)], 14, T(c[0] + x * L, c[1], c[2]) @ Rz(90))
            disc(m, g.brass, (c[0] + x * L, c[1] + r * 0.35, c[2] + r * 1.03), (0, 0.3, 1), 0.012, 0.026, 0.01, 8)


def eyes(name, at, dx, r, col='#ffb840', slant=0.0, glow=1.1):
    m = Mesh(name, 0)
    mat = flat('m_eye', col, glow)
    for sd in (-1, 1):
        c = at(sd * dx, 0, 0)
        m.ellipsoid(mat, r, r * 0.72, r * 0.6, 8, 6, T(*c) @ Rz(sd * slant))
    return m
