"""Simple shapes for skinned models built from parts (vine_rig.py, vine_concepts.py): a Builder that collects triangles
with their joint weights, spheres, cones and rings, and small flat-colour textures. They came from the first Spore Puffer."""
import math

import numpy as np
from PIL import Image
from scipy.spatial import cKDTree


def hexc(h):
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], float)


def solid_texture(hexes):
    """A tiny strip of flat colours, one per texel column (u = (i + 0.5) / n)."""
    cols = [hexc(h) for h in hexes]
    t = np.array([cols], float)
    return Image.fromarray(np.dstack([t, np.full((1, len(cols)), 255.0)]).astype(np.uint8), 'RGBA')


class Builder:
    """Triangles into one Mesh, with each vertex's joints and weights remembered for the binder."""

    def __init__(self, mesh):
        self.mesh = mesh
        self.tag_p, self.tag_j, self.tag_w = [], [], []

    def tri(self, mat, a, b, c, ua, ub, uc, ja, jb, jc, outward_from=None):
        a, b, c = (np.asarray(p, float) for p in (a, b, c))
        if outward_from is not None:
            n = np.cross(b - a, c - a)
            if np.dot(n, (a + b + c) / 3 - np.asarray(outward_from, float)) < 0:
                b, c, ub, uc, jb, jc = c, b, uc, ub, jc, jb
        self.mesh.tri(mat, a, b, c, ua, ub, uc)
        for p, jw in ((a, ja), (b, jb), (c, jc)):
            self.tag_p.append(p)
            js = list(jw.keys())[:4]
            ws = [jw[k] for k in js]
            self.tag_j.append(js + [0] * (4 - len(js)))
            self.tag_w.append(ws + [0.0] * (4 - len(ws)))

    def binder(self):
        P = np.array(self.tag_p)
        J = np.array(self.tag_j, int)
        W = np.array(self.tag_w, float)
        tree = cKDTree(P)

        def bind(pos):
            _, i = tree.query(pos)
            return J[i], W[i]
        return bind


def cone(B, mat, base, axis, r, length, jw, sides=5, twist=0.0, u_side=0.25, u_tip=0.75):
    """A spike: a pointed cone from base along axis (its foot sunk a little into whatever it stands on)."""
    axis = np.asarray(axis, float) / np.linalg.norm(axis)
    side = np.cross(axis, [0.3, 1.0, 0.2]); side /= np.linalg.norm(side)
    up = np.cross(axis, side)
    base = np.asarray(base, float) - axis * r * 0.6
    tip = base + axis * (length + r * 0.6)
    ring = [base + r * (math.cos(twist + k * math.tau / sides) * side + math.sin(twist + k * math.tau / sides) * up)
            for k in range(sides)]
    for k in range(sides):
        a, b = ring[k], ring[(k + 1) % sides]
        lit = k % 2 == 0
        u = (u_tip if lit else u_side, 0.5)
        B.tri(mat, a, b, tip, u, u, u, jw, jw, jw, outward_from=base)


def sphere(B, mat, c, r, jw, uv_fn, segs=10, rings=6, squash=(1.0, 1.0, 1.0)):
    c = np.asarray(c, float)
    sq = np.asarray(squash, float)

    def pt(phi, az):
        return c + r * sq * np.array([math.sin(phi) * math.sin(az), math.cos(phi), math.sin(phi) * math.cos(az)])
    for i in range(rings):
        p0, p1 = i / rings * math.pi, (i + 1) / rings * math.pi
        for k in range(segs):
            a0, a1 = k / segs * math.tau, (k + 1) / segs * math.tau
            A, Bp, C, D = pt(p0, a0), pt(p0, a1), pt(p1, a1), pt(p1, a0)
            if i > 0:
                B.tri(mat, A, Bp, C, uv_fn(A), uv_fn(Bp), uv_fn(C), jw, jw, jw, outward_from=c)
            if i < rings - 1:
                B.tri(mat, A, C, D, uv_fn(A), uv_fn(C), uv_fn(D), jw, jw, jw, outward_from=c)


def torus(B, mat, c, R, r, jw, uv, segs=14, sides=6):
    c = np.asarray(c, float)
    for k in range(segs):
        for s in range(sides):
            pts = []
            for kk, ss in ((k, s), (k + 1, s), (k + 1, s + 1), (k, s + 1)):
                a, b = kk / segs * math.tau, ss / sides * math.tau
                rr = R + r * math.cos(b)
                pts.append(c + np.array([rr * math.cos(a), r * math.sin(b), rr * math.sin(a)]))
            ctr = c + np.array([R * math.cos((k + 0.5) / segs * math.tau), 0, R * math.sin((k + 0.5) / segs * math.tau)])
            u = uv(s / sides)
            B.tri(mat, pts[0], pts[1], pts[2], u, u, u, jw, jw, jw, outward_from=ctr)
            B.tri(mat, pts[0], pts[2], pts[3], u, u, u, jw, jw, jw, outward_from=ctr)
