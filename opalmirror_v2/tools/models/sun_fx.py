"""The Scarab Queen's attack indicators in her own materials: writes assets/models/fx/sun_ring.glb, the pieces SunTell and
GeodeRing (skin SUN) lay along the ram's lane, the high pass's line and round the slam's ring. The same piece names as
geodeback_fx.py, so either set fits a GeodeRing. Every piece stands on the origin, about 1 m tall, its broad face toward +Z.

    SlabA, SlabB           broken sandstone flags, molten sand on the side that lay underneath
    SlabC                  one of the lapis tiles, gold along its chipped edge
    PointA, PointB         gold rays like those of her crown, one great and two small, glowing where they leave the floor
    Shard                  a lapis and gold ray pointed at both ends, lying along X (the high pass's line)

    python3 tools/models/sun_fx.py [out_dir]"""
import math
import os
import sys

import numpy as np
from PIL import Image

import geodeback_fx as F
import geodeback_rig as G
import scarab_body as sb
import scarab_boss_rig as Q
from glb_kit import Material, Mesh, Node, write_glb

SANDSTONE = sb.hx('2a170c 4a2c17 6d4524 916236 b5834c d1a368 e6c48c')
MOLTEN = sb.hx('7a2606 c4500c f08a1c ffc04a ffe89a')


def materials():
    rock = [Material('sun_rock%d' % i, G.img(G.pix_stone(SANDSTONE, 64, 40 + i, i)), rough=0.95) for i in range(3)]
    lapis = [Material('sun_lapis%d' % i, G.img(G.pix_stone(Q.LAPIS[2:9], 64, 50 + i, i)), rough=0.5) for i in range(2)]
    core = Material('sun_core', G.img(G.pix_glow(MOLTEN, 32, 6)), rough=0.6, emissive=(1.0, 0.8, 0.5), emissive_tex=True)
    return rock, lapis + [lit(Q.GOLD[2:9], 'sun_edge', 0.25)], core, lit(Q.GOLD[1:9], 'sun_ray', 1.0), lit(Q.GOLD[2:9], 'sun_blade', 1.0, 0.62)


def lit(ramp, name, glow, all_over=0.16):
    """Gold in pixels, molten at the root (v 0) and cooling up the ray; `all_over`: how much the rest of it shines."""
    m = Material(name, sb.spine_skin(ramp[:7]), rough=0.4, emissive=(1.0, 1.0, 1.0))
    col = np.asarray(m.tex.convert('RGB')).astype(float)
    h = len(col)
    heat = np.clip(1.0 - np.arange(h) / (h * 0.6), 0, 1)[:, None, None]
    heat = np.floor(heat * 5 + 0.5) / 5
    col = col + (np.array((255, 176, 60.0)) - col) * heat * 0.85 * glow
    m.tex = Image.fromarray(np.clip(col, 0, 255).astype(np.uint8))
    m.emissive_img = Image.fromarray(np.clip(col * np.clip(all_over + 0.8 * heat, 0, 1) * glow, 0, 255).astype(np.uint8))
    return m


def ray(m, mat, base, d, face, length, half, curl=0.0):
    """One flat ray of her crown: a faceted blade along `d`, broad side toward `face`, its tip curling that way."""
    d, base = G.norm(np.asarray(d, float)), np.asarray(base, float)
    s = G.norm(np.cross(d, np.asarray(face, float)))
    n = np.cross(s, d)
    rings = []
    rows = ((0.0, 0.8, 1.3), (0.3, 1.0, 1.1), (0.6, 0.82, 0.9), (0.85, 0.45, 0.65), (1.0, 0.03, 0.12))
    for u, w, t in rows:
        c, w, t = base + d * length * u + n * curl * length * u * u, half * w, half * 0.42 * t
        rings.append([c + s * w, c + s * w * 0.3 + n * t, c - s * w * 0.3 + n * t, c - s * w, c - s * w * 0.3 - n * t, c + s * w * 0.3 - n * t])
    for i in range(len(rows) - 1):
        mid = sum(rings[i] + rings[i + 1]) / 12
        for k in range(6):
            j = (k + 1) % 6
            v0, v1 = rows[i][0] * 0.96 + 0.02, rows[i + 1][0] * 0.96 + 0.02
            for q, uv in (((rings[i][k], rings[i][j], rings[i + 1][j]), ((k / 6, v0), (j / 6 if j else 1, v0), (j / 6 if j else 1, v1))),
                          ((rings[i][k], rings[i + 1][j], rings[i + 1][k]), ((k / 6, v0), (j / 6 if j else 1, v1), (k / 6, v1)))):
                if np.cross(q[1] - q[0], q[2] - q[0]) @ (sum(q) / 3 - mid) < 0:
                    q, uv = (q[0], q[2], q[1]), (uv[0], uv[2], uv[1])
                m.tri(mat, *q, *uv)


def clump(name, seed, gold):
    r = np.random.default_rng(seed)
    m = Mesh(name, F.OUTLINE)
    ray(m, gold, (0, 0, 0), (r.uniform(-0.08, 0.08), 1, 0.05), (0, 0, 1), 1.0, 0.15, 0.2)
    for sg in (-1, 1):
        ray(m, gold, (sg * 0.12, 0, 0.03), (sg * r.uniform(0.4, 0.6), 1, 0.1), (0, 0, 1), r.uniform(0.5, 0.68), 0.1, 0.2)
    return m


def shard(gold, lapis):
    m = Mesh('Shard', F.OUTLINE)
    ray(m, gold, (-0.1, 0, 0), (1, 0, 0), (0, 0, 1), 0.68, 0.11, 0.08)
    ray(m, gold, (0.1, 0, 0), (-1, 0, 0), (0, 0, 1), 0.46, 0.095, 0.08)
    ray(m, lapis, (-0.16, 0, 0), (1, 0, 0), (0, 0, 1), 0.36, 0.125)
    return m


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(G.HERE, '..', '..', 'assets', 'models', 'fx')
    rock, lapis, core, gold, blade = materials()
    root = Node('SunRing')
    for i, (nm, stone) in enumerate((('SlabA', rock), ('SlabB', rock), ('SlabC', [lapis[0], lapis[1], lapis[2]]))):
        m = F.slab(nm, 5 + i, stone, None, core)
        x = (-0.25, 0.2, 0.0)[i]
        ray(m, gold, (x, 0.0, 0.1), (x * 0.6, 1, 0.45), (0, 0, 1), 0.5, 0.075, 0.2)      # and one of her rays come through at its foot
        root.add(Node(nm, m, t=(1.4 * i, 0, 0)))
    for i, nm in enumerate(('PointA', 'PointB')):
        root.add(Node(nm, clump(nm, 21 + i, gold), t=(4.4 + 1.2 * i, 0, 0)))
    root.add(Node('Shard', shard(blade, lapis[1]), t=(7.0, 0.3, 0)))
    write_glb(os.path.join(out, 'sun_ring.glb'), root, [], indexed=True)
    print('sun_ring.glb')


if __name__ == '__main__':
    main()
