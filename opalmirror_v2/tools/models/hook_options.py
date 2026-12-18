"""Design options for the Grappler's other hooks (Harpoon, Snare Hook, Grapnel), two each, built in the same hand
space and style as the Claw Hook in grappler_blend.py (eye, banded shaft, riveted hub, bright steel edges) so any of
them can replace the docked `Hook` node. Writes one full left arm per option, so it previews exactly as in game:
  OUT_DIR/<option>/hand_grappler_l.glb

The hook lies along +Z (fwd) from its eye, flat in the (fwd, up) plane over the back of the hand; `side` points into
the hand, so anything sticking out sideways goes to -side.

Run: python3.11 hook_options.py [OUT_DIR] [option ...]   (needs: pip install bpy; numpy and Pillow)"""
import math
import os
import sys

import numpy as np
import bpy  # noqa: F401  (loads bmesh)
import bmesh
from mathutils import Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import grappler_blend as gb                        # noqa: E402
from grappler_blend import tube, sphere, new_obj, smooth_shade, V, mtx_axes   # noqa: E402

IR, I2, BR, ST, RP = 0, 1, 2, 3, 4                 # iron, heavy iron, brass, steel edge, rope
MATS = ['iron', 'iron2', 'brass', 'steel', 'rope']


def axes(fwd, up):
    fwd = np.asarray(fwd, float); up = np.asarray(up, float)
    fwd /= np.linalg.norm(fwd); up /= np.linalg.norm(up)
    return fwd, up, np.cross(fwd, up)


def stem(bm, base, fwd, up, side, length=0.052, bands=3):
    """The claw hook's back half: cable eye, socket, dark shaft with brass bands and a collar. Returns the hub."""
    hub = base + fwd * length
    pts = [base - fwd * 0.012 + 0.0075 * (math.cos(a) * fwd + math.sin(a) * up) for a in np.linspace(0, 2 * math.pi, 13)]
    tube(bm, pts, [0.0022] * 13, sides=6, mat=I2, caps=False)
    tube(bm, [base - fwd * 0.004, base + fwd * 0.012], [0.0065, 0.0072], sides=10, mat=I2)
    tube(bm, [base + fwd * 0.012, hub - fwd * 0.008], [0.0045, 0.0045], sides=8, mat=IR)
    gap = (length - 0.034) / max(bands, 1)
    for k in range(bands):
        q = base + fwd * (0.018 + gap * k)
        tube(bm, [q, q + fwd * 0.0042], [0.0063, 0.0063], sides=10, mat=BR)
    tube(bm, [hub - fwd * 0.014, hub - fwd * 0.006], [0.0062, 0.009], sides=10, mat=IR)
    return hub


def blade(bm, pts, widths, thick, ups, edge=ST, flat=IR):
    """A flat blade along pts: a hexagonal section, `widths` to each edge along the local up, `thick` across.
    The four bevels are bright steel, the two flats dark iron (like the claw's sharpened inner edge)."""
    pts = [np.asarray(p, float) for p in pts]
    rings = []
    n = len(pts)
    for i, p in enumerate(pts):
        d = pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]
        d /= np.linalg.norm(d)
        u = np.asarray(ups[i] if isinstance(ups, list) else ups, float)
        u = u - d * np.dot(u, d); u /= np.linalg.norm(u)
        s = np.cross(d, u)
        w = max(widths[i], 0.0005); t = max(thick[i], 0.0004)
        sec = [u * w, u * 0.35 * w + s * t, -u * 0.35 * w + s * t, -u * w, -u * 0.35 * w - s * t, u * 0.35 * w - s * t]
        rings.append([bm.verts.new(V(p + q)) for q in sec])
    for i in range(n - 1):
        for j in range(6):
            j2 = (j + 1) % 6
            f = bm.faces.new((rings[i][j], rings[i][j2], rings[i + 1][j2], rings[i + 1][j]))
            f.material_index = flat if j in (1, 4) else edge
    for ring, rev in ((rings[0], True), (rings[-1], False)):
        f = bm.faces.new(list(reversed(ring)) if rev else ring)
        f.material_index = flat


def spike(bm, path, r0, tip_frac=0.35, sides=7):
    """A tapering rod ending in a point: dark iron, the last tip_frac bright steel."""
    path = [np.asarray(p, float) for p in path]
    n = len(path)
    k = max(1, int(round((n - 1) * (1 - tip_frac))))
    rr = [r0 * (1 - 0.55 * i / (n - 1)) for i in range(n)]
    tube(bm, path[:k + 1], rr[:k + 1], sides=sides, mat=IR)
    tip = [rr[k] * (1 - (i - k) / (n - 1 - k)) ** 0.8 + 0.0003 for i in range(k, n)]
    tube(bm, path[k:], tip, sides=sides, mat=ST)


def arc(c, a_axis, b_axis, r, a0, a1, n=12):
    return [c + r * (math.cos(a) * a_axis + math.sin(a) * b_axis) for a in np.linspace(a0, a1, n)]


def pin(bm, c, side, r=0.0075, w=0.009):
    """A hinge pin across the hook: an iron drum with brass caps and steel pins on both faces (the claw's hub)."""
    tube(bm, [c - side * w, c + side * w], [r, r], sides=14, mat=IR)
    for s in (-1, 1):
        c0 = c + side * s * w
        tube(bm, [c0, c0 + side * s * 0.003], [r * 0.78, r * 0.6], sides=14, mat=BR)
        tube(bm, [c0 + side * s * 0.003, c0 + side * s * 0.0052], [r * 0.32, r * 0.22], sides=8, mat=ST)


# ------------------------------------------------------------------ Harpoon: zips you in and strikes on arrival
def harpoon_whaler(base, fwd, up):
    """A whaler's toggle harpoon: a broad leaf blade on a long shaft, two barbs folded back along it on brass pivots."""
    fwd, up, side = axes(fwd, up)
    bm = bmesh.new()
    hub = stem(bm, base, fwd, up, side, length=0.05)
    tube(bm, [hub - fwd * 0.006, hub + fwd * 0.016], [0.0052, 0.0045], sides=8, mat=IR)        # neck
    tube(bm, [hub + fwd * 0.004, hub + fwd * 0.009], [0.0062, 0.0062], sides=10, mat=BR)
    n = 16
    t = np.linspace(0, 1, n)
    b0 = hub + fwd * 0.014
    pts = [b0 + fwd * 0.082 * x for x in t]
    w = [0.003 + 0.019 * math.sin(math.pi * x) ** 0.8 * (1 - x) ** 0.7 for x in t]
    w[-1] = 0.0004
    blade(bm, pts, w, [0.0034 * (1 - 0.7 * x) for x in t], up)
    tube(bm, [b0 + fwd * 0.004, b0 + fwd * 0.05], [0.0012, 0.0008], sides=5, mat=BR)             # brass fuller line
    for s in (-1, 1):                                                                          # toggle barbs
        p0 = b0 + fwd * 0.012 + up * s * 0.010
        tube(bm, [p0 - side * 0.0045, p0 + side * 0.0045], [0.0034, 0.0034], sides=10, mat=BR)
        bp = [p0 + (-fwd * 0.03 * x + up * s * (0.006 * x + 0.009 * x * x)) for x in np.linspace(0, 1, 8)]
        blade(bm, bp, [0.0045 * (1 - x) ** 0.7 + 0.0004 for x in np.linspace(0, 1, 8)],
              [0.0022] * 8, up)
    return finish(bm, base)


def harpoon_lance(base, fwd, up):
    """A long, narrow lance bolt: a fluted spike on a ferrule, a ring of three back-swept barbs and fletch fins at
    the back (reads as a thrown bolt in flight)."""
    fwd, up, side = axes(fwd, up)
    bm = bmesh.new()
    hub = stem(bm, base, fwd, up, side, length=0.056, bands=2)
    for k in range(2):                                                                         # fletch fins
        for s in (-1, 1):
            d = up * s if k == 0 else -side * s
            if k == 1 and s == -1:
                continue                                                                       # not into the hand
            fp = [base + fwd * (0.014 + 0.022 * x) + d * (0.006 + 0.008 * math.sin(math.pi * x) * (1.2 - x)) for x in np.linspace(0, 1, 7)]
            blade(bm, fp, [0.0016] * 7, [0.0007] * 7, fwd, edge=BR, flat=BR)
    tube(bm, [hub - fwd * 0.004, hub + fwd * 0.02], [0.0075, 0.005], sides=8, mat=BR)          # ferrule
    n = 18
    t = np.linspace(0, 1, n)
    b0 = hub + fwd * 0.018
    pts = [b0 + fwd * 0.085 * x for x in t]
    w = [0.0075 * (1 - x) ** 0.9 + 0.0004 for x in t]
    blade(bm, pts, w, [0.0045 * (1 - x) + 0.0004 for x in t], up)
    blade(bm, pts, w, [0.0045 * (1 - x) + 0.0004 for x in t], side)                            # cross: four flutes
    for ang in (90, -90, 0):                                                                   # barbs (none into the hand)
        a = math.radians(ang)
        d = math.sin(a) * up + math.cos(a) * -side
        p0 = b0 + fwd * 0.026
        bp = [p0 + (-fwd * 0.024 * x + d * (0.004 + 0.012 * x)) for x in np.linspace(0, 1, 7)]
        blade(bm, bp, [0.0028 * (1 - x) + 0.0004 for x in np.linspace(0, 1, 7)], [0.0014] * 7, fwd)
    return finish(bm, base)


# ------------------------------------------------------------------ Snare: pins the enemy in place
def snare_jaws(base, fwd, up):
    """A sprung trap: two toothed jaws open on a hinge drum with a coiled brass spring, snapping shut on a hit."""
    fwd, up, side = axes(fwd, up)
    bm = bmesh.new()
    hub = stem(bm, base, fwd, up, side, length=0.046)
    pin(bm, hub + fwd * 0.004, side, r=0.0085, w=0.0075)
    coil = [hub + fwd * 0.004 + side * (-0.007 + 0.014 * x) + 0.0115 * (math.cos(a) * fwd + math.sin(a) * up)
            for x, a in zip(np.linspace(0, 1, 60), np.linspace(0, 2 * math.pi * 4, 60))]
    tube(bm, coil, [0.0014] * 60, sides=5, mat=BR, caps=False)
    R = 0.03
    for s in (-1, 1):
        # each jaw is a half hoop from the hinge forward to the mouth, swung open 28 degrees about the hinge
        open_a = math.radians(28) * s
        c = hub + fwd * (0.004 + R)
        pts = arc(c, -fwd, up * s, R, 0.0, math.pi, 16)
        rot = lambda p: hub + fwd * 0.004 + (math.cos(open_a) * np.dot(p - hub - fwd * 0.004, fwd) - math.sin(open_a) * np.dot(p - hub - fwd * 0.004, up)) * fwd \
            + (math.sin(open_a) * np.dot(p - hub - fwd * 0.004, fwd) + math.cos(open_a) * np.dot(p - hub - fwd * 0.004, up)) * up \
            + np.dot(p - hub, side) * side
        pts = [rot(p) for p in pts]
        tube(bm, pts, [0.0042] * len(pts), sides=8, mat=I2, flat=0.55, up=side)
        cc = rot(c)
        for k in range(2, 15, 2):                                           # teeth, pointing in toward the mouth
            p = pts[k]
            inward = cc - p; inward /= np.linalg.norm(inward)
            tang = pts[k + 1] - pts[k - 1]; tang /= np.linalg.norm(tang)
            q0, q1 = p + inward * 0.002, p + inward * 0.014
            blade(bm, [q0 - tang * 0.0001, (q0 + q1) / 2, q1], [0.0034, 0.0022, 0.0004], [0.0013, 0.001, 0.0004], tang)
        sphere(bm, 0.0026, pts[8] - side * 0.0035, mat=BR, seg=8, rings=4)
    return finish(bm, base)


def snare_bolas(base, fwd, up):
    """A bolas head: three short corded weights spread from a brass-capped hub, wrapping round whatever it hits."""
    fwd, up, side = axes(fwd, up)
    bm = bmesh.new()
    hub = stem(bm, base, fwd, up, side, length=0.044)
    pin(bm, hub, side, r=0.0095, w=0.0065)
    for ang in (-62, 0, 62):
        a = math.radians(ang)
        d = math.cos(a) * fwd + math.sin(a) * up
        n = np.cross(side, d)
        L = 0.05 if ang == 0 else 0.046
        cord = [hub + d * L * x + n * 0.006 * math.sin(math.pi * x) * (1 if ang >= 0 else -1) for x in np.linspace(0, 1, 9)]
        tube(bm, cord, [0.0021] * 9, sides=6, mat=RP)
        for x in (0.25, 0.5, 0.75):                                          # cord lashings
            q = hub + d * L * x + n * 0.006 * math.sin(math.pi * x) * (1 if ang >= 0 else -1)
            tube(bm, [q - d * 0.0015, q + d * 0.0015], [0.003, 0.003], sides=6, mat=RP)
        w = hub + d * (L + 0.011)
        sphere(bm, 0.0115, w, mat=I2, seg=12, rings=8)
        tube(bm, [w - d * 0.0125, w - d * 0.0085], [0.004, 0.0062], sides=10, mat=BR)       # brass cap on the cord
        tube(bm, [w - side * 0.0122, w + side * 0.0122], [0.0028, 0.0028], sides=8, mat=BR)  # band round the ball
        for sd in (side, -side, n, -n):                                      # studs
            sd = sd / np.linalg.norm(sd)
            if np.dot(sd, side) > 0.5:
                continue
            sphere(bm, 0.0028, w + sd * 0.011 + d * 0.002, mat=ST, seg=6, rings=4)
        sphere(bm, 0.003, w + d * 0.0115, mat=ST, seg=6, rings=4)
    return finish(bm, base)


# ------------------------------------------------------------------ Grapnel: built for climbing
def grapnel_anchor(base, fwd, up):
    """A classic grappling iron: a long shank, a ring crown and four curved tines with steel points (the two on the
    hand side folded flat so it docks)."""
    fwd, up, side = axes(fwd, up)
    bm = bmesh.new()
    hub = stem(bm, base, fwd, up, side, length=0.06, bands=2)
    crown = hub + fwd * 0.03
    tube(bm, [hub - fwd * 0.004, crown], [0.0055, 0.0062], sides=8, mat=IR)                     # shank
    sphere(bm, 0.009, crown, mat=I2, seg=12, rings=8, squash=(1, 1, 1))
    tube(bm, [crown + fwd * 0.006, crown + fwd * 0.012], [0.0055, 0.0018], sides=10, mat=IR)   # nose
    for ang in (45, 135, -45, -135):
        a = math.radians(ang)
        d = math.sin(a) * up + math.cos(a) * -side
        if np.dot(d, side) > 0:                                              # hand side: fold toward the shank
            d = math.sin(a) * up * 1.0 + math.cos(a) * -side * -0.25
            d /= np.linalg.norm(d)
        path = [crown + d * (0.042 * math.sin(x * 2.0)) + fwd * (0.008 - 0.05 * (x ** 1.4) + 0.018 * math.sin(x * 2.6))
                for x in np.linspace(0, 1, 12)]
        spike(bm, path, 0.0048, tip_frac=0.3)
        tube(bm, [path[2] - d * 0.002, path[2] + d * 0.002], [0.0062, 0.0062], sides=8, mat=BR)
    return finish(bm, base)


def grapnel_hookspike(base, fwd, up):
    """A pike hook for climbing: a long square piton spike to drive into stone and one big J hook curling back off
    its side to catch ledges and rings; the shaft wrapped in a cord grip."""
    fwd, up, side = axes(fwd, up)
    bm = bmesh.new()
    hub = stem(bm, base, fwd, up, side, length=0.058, bands=0)
    for k in range(9):                                                       # cord grip over the shaft
        q = base + fwd * (0.014 + 0.0032 * k)
        tube(bm, [q, q + fwd * 0.0028], [0.0058, 0.0058], sides=8, mat=RP)
    p0 = hub + fwd * 0.002
    tube(bm, [p0 - fwd * 0.006, p0 + fwd * 0.03], [0.0058, 0.0058], sides=4, mat=I2)         # square socket
    spike(bm, [p0 + fwd * (0.03 + 0.05 * x) for x in np.linspace(0, 1, 10)], 0.0056, tip_frac=0.5, sides=4)
    for k in (0.008, 0.022):
        tube(bm, [p0 + fwd * k, p0 + fwd * (k + 0.004)], [0.0068, 0.0068], sides=10, mat=BR)
    # the J hook: out of the socket's side, up and round, its point curling back toward the eye
    c = p0 + fwd * 0.03 + up * 0.026
    pts = [c + 0.022 * (math.cos(a) * -up + math.sin(a) * fwd) for a in np.linspace(0, math.radians(215), 16)]
    pts = [p0 + fwd * 0.02 + up * 0.002] + pts
    n = len(pts)
    w = [0.0058 if i < 3 else 0.0058 * (1 - (i - 3) / (n - 3)) ** 0.7 + 0.0004 for i in range(n)]
    ups = [np.cross(side, pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]) for i in range(n)]
    blade(bm, pts, w, [0.003] * n, ups)
    tube(bm, [p0 + fwd * 0.02 - side * 0.007, p0 + fwd * 0.02 + side * 0.007], [0.0034, 0.0034], sides=8, mat=BR)
    return finish(bm, base)


def finish(bm, base):
    for vv in bm.verts:                                                      # docked size, as the claw
        vv.co = V(base) + (vv.co - V(base)) * gb.HOOK_SCALE
    ob = new_obj('hook', bm, MATS)
    gb.bpy.context.view_layer.objects.active = ob
    smooth_shade(ob, 40)
    return ob


OPTIONS = {
    'claw': None,
    'harpoon_whaler': harpoon_whaler, 'harpoon_lance': harpoon_lance,
    'snare_jaws': snare_jaws, 'snare_bolas': snare_bolas,
    'grapnel_anchor': grapnel_anchor, 'grapnel_hookspike': grapnel_hookspike,
}


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else '/tmp/hook_options'
    names = sys.argv[2:] or list(OPTIONS)
    gb.glb_kit.PX_PER_M = 120.0 * gb.hr.HI
    M = gb.materials()
    claw = gb.claw_hook
    to_mesh = gb.to_mesh
    for name in names:
        fn = OPTIONS[name]
        gb.claw_hook = fn or claw
        # the hook mesh gets the rope material too (the bolas cords, the pick's grip)
        gb.to_mesh = (lambda obs, nm, M_, mo, *a, **k: to_mesh(obs, nm, M_, MATS if nm == 'Hook' else mo, *a, **k))
        d = os.path.join(out, name)
        os.makedirs(d, exist_ok=True)
        gb.write_glb(os.path.join(d, 'hand_grappler_l.glb'), gb.build_left(M), [], smooth_tex=True, indexed=True)
        print('wrote', name)
    gb.claw_hook = claw
    gb.to_mesh = to_mesh


if __name__ == '__main__':
    main()
