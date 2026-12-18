"""Design options for the Grappler's other hooks (Harpoon, Snare Hook, Grapnel), two each, built in the same hand
space and style as the Claw Hook in grappler_blend.py (eye, banded shaft, riveted hub, bright steel edges) so any of
them can replace the docked hook. Picked (Drayton, Dec 18 2026): harpoon_whaler, snare_fork and grapnel_anchor, built
into hand_grappler_l.glb by grappler_blend.py (HOOK_MODELS). Preview: writes one full left arm per option, the option
in the claw's place (node Hook_claw, the other hooks left out), so it previews exactly as in game:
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

IR, I2, BR, ST, RP, CB = 0, 1, 2, 3, 4, 5          # iron, heavy iron, brass, steel edge, rope, brass cable
MATS = ['iron', 'iron2', 'brass', 'steel', 'rope', 'cable']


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


def snare_noose(base, fwd, up):
    """A wire snare: a braided cable loop held open on two spring arms, drawn shut through a brass cinch block
    when it catches; small barbs on the loop's inside bite in."""
    fwd, up, side = axes(fwd, up)
    bm = bmesh.new()
    hub = stem(bm, base, fwd, up, side, length=0.046)
    tube(bm, [hub - fwd * 0.008, hub + fwd * 0.004], [0.0052, 0.0052], sides=8, mat=IR)        # neck
    cinch = hub + fwd * 0.008
    tube(bm, [cinch - fwd * 0.008, cinch + fwd * 0.008], [0.0078, 0.0068], sides=6, mat=BR)       # cinch block
    for sd in (-1, 1):
        sphere(bm, 0.0022, cinch + up * sd * 0.0062 - side * 0.002, mat=ST, seg=6, rings=4)
    R = 0.027
    c = cinch + fwd * (0.012 + R)
    loop = []
    for a in np.linspace(math.radians(-150), math.radians(150), 31):    # a teardrop drawn into the cinch
        p = c + R * (math.cos(a) * fwd + math.sin(a) * up * 1.08)
        loop.append(p)
    loop = [cinch + fwd * 0.008 - up * 0.002] + loop + [cinch + fwd * 0.008 + up * 0.002]
    n = len(loop)
    tube(bm, loop, [0.0026] * n, sides=7, mat=CB, caps=True)
    tube(bm, [p + side * 0.0012 for p in loop], [0.0012] * n, sides=5, mat=ST, caps=True, twist=0.6)  # braid strand
    for sd in (-1, 1):                                                     # spring arms holding the loop open
        a0 = cinch + up * sd * 0.007
        a1 = c + R * (math.cos(math.radians(-80 * sd)) * fwd + math.sin(math.radians(80 * sd)) * up * 1.08)
        arm = [a0 + (a1 - a0) * x + -side * 0.002 * math.sin(math.pi * x) for x in np.linspace(0, 1, 8)]
        tube(bm, arm, [0.0024, 0.0022, 0.002, 0.002, 0.002, 0.002, 0.0022, 0.0026], sides=6, mat=I2)
        sphere(bm, 0.0034, a1, mat=BR, seg=8, rings=5)
    for k in range(5, n - 4, 4):                                           # barbs pointing in
        p = loop[k]
        inward = c - p; inward /= np.linalg.norm(inward)
        tang = loop[k + 1] - loop[k - 1]; tang /= np.linalg.norm(tang)
        blade(bm, [p + inward * 0.001, p + inward * 0.008 - tang * 0.003], [0.0024, 0.0004], [0.0011, 0.0004], tang)
    return finish(bm, base)


def snare_manacle(base, fwd, up):
    """A shackle on a short chain: an open hinged cuff with ratchet teeth on its latch, swinging from two iron links,
    that snaps closed round a limb."""
    fwd, up, side = axes(fwd, up)
    bm = bmesh.new()
    hub = stem(bm, base, fwd, up, side, length=0.04)
    tube(bm, [hub - fwd * 0.008, hub + fwd * 0.004], [0.0052, 0.0052], sides=8, mat=IR)        # neck
    # two chain links, the first flat in the hook's plane, the second across it
    q = hub + fwd * 0.002
    for k, (u, v) in enumerate(((fwd, up), (fwd, -side))):
        c = q + fwd * (0.008 + 0.012 * k)
        ring = [c + 0.0085 * math.cos(a) * u + 0.0048 * math.sin(a) * v for a in np.linspace(0, 2 * math.pi, 17)]
        tube(bm, ring, [0.0019] * 17, sides=6, mat=I2, caps=False)
    R = 0.024
    hinge = q + fwd * 0.03
    c = hinge + fwd * R
    pin(bm, hinge, side, r=0.0052, w=0.0062)
    for sd in (-1, 1):                                                     # the two halves of the cuff, opened
        ang = math.radians(32) * sd
        pts = []
        for a in np.linspace(math.pi, math.pi - math.radians(170) * sd, 16):
            p = c + R * (math.cos(a) * fwd + math.sin(a) * up)
            r_ = p - hinge
            pts.append(hinge + (math.cos(ang) * np.dot(r_, fwd) - math.sin(ang) * np.dot(r_, up)) * fwd
                       + (math.sin(ang) * np.dot(r_, fwd) + math.cos(ang) * np.dot(r_, up)) * up)
        cc = hinge + (math.cos(ang) * R) * fwd + (math.sin(ang) * R) * up
        tube(bm, pts, [0.0068] * 16, sides=8, mat=I2, flat=0.36, up=side)                     # flat band
        for k in (3, 8, 13):                                               # rivets on the band
            sphere(bm, 0.0022, pts[k] - side * 0.003, mat=BR, seg=6, rings=4)
        if sd > 0:                                                          # latch end: ratchet teeth outside
            for k in range(11, 16):
                p = pts[k]
                out = p - cc; out /= np.linalg.norm(out)
                tang = pts[min(k + 1, 15)] - pts[k - 1]; tang /= np.linalg.norm(tang)
                blade(bm, [p + out * 0.002, p + out * 0.0068 + tang * 0.002], [0.0026, 0.0004], [0.0028, 0.002], tang)
        else:                                                               # catch end: a brass lock box
            e = pts[-1]
            d = pts[-1] - pts[-3]; d /= np.linalg.norm(d)
            tube(bm, [e - d * 0.002, e + d * 0.008], [0.0068, 0.0068], sides=4, mat=BR, flat=0.8)
            tube(bm, [e + d * 0.004 - side * 0.004, e + d * 0.004 - side * 0.0065], [0.0018, 0.0018], sides=6, mat=ST)
    return finish(bm, base)


def snare_fork(base, fwd, up):
    """A pinning fork: two long straight tines from a brass crotch, each tip barbed inward, to pin a body to the
    ground or a wall; a spring catch bar across the mouth snaps shut behind whatever it takes."""
    fwd, up, side = axes(fwd, up)
    bm = bmesh.new()
    hub = stem(bm, base, fwd, up, side, length=0.05)
    tube(bm, [hub - fwd * 0.008, hub + fwd * 0.004], [0.0052, 0.0052], sides=8, mat=IR)        # neck
    cr = hub + fwd * 0.006
    tube(bm, [cr - fwd * 0.004, cr + fwd * 0.008], [0.0065, 0.0072], sides=10, mat=BR)
    for sd in (-1, 1):
        root = cr + fwd * 0.006
        y = up * sd * 0.017
        path = [root + y * math.sin(min(1, x * 3) * math.pi / 2) + fwd * (0.072 * x) for x in np.linspace(0, 1, 14)]
        spike(bm, path, 0.0042, tip_frac=0.22, sides=6)
        tip = path[-3]
        bp = [tip, tip - up * sd * 0.008 - fwd * 0.008]                    # barb, pointing in and back
        blade(bm, bp, [0.0028, 0.0004], [0.0014, 0.0006], fwd)
        tube(bm, [path[5] - up * sd * 0.0005, path[5] + fwd * 0.004], [0.0052, 0.0052], sides=8, mat=BR)
    # the catch bar: hinged on one tine, angled in, its end resting on the other tine's inside
    a = cr + fwd * 0.034 + up * 0.017
    b = cr + fwd * 0.026 - up * 0.0145
    tube(bm, [a, b], [0.0022, 0.0022], sides=6, mat=ST)
    sphere(bm, 0.0036, a, mat=BR, seg=8, rings=5)
    coil = [a - side * (0.004 * x - 0.002) + 0.0042 * (math.cos(t) * fwd + math.sin(t) * up)
            for x, t in zip(np.linspace(0, 1, 30), np.linspace(0, 2 * math.pi * 3, 30))]
    tube(bm, coil, [0.0011] * 30, sides=5, mat=BR, caps=False)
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
    'snare_noose': snare_noose, 'snare_manacle': snare_manacle, 'snare_fork': snare_fork,
    'grapnel_anchor': grapnel_anchor, 'grapnel_hookspike': grapnel_hookspike,
}


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else '/tmp/hook_options'
    names = sys.argv[2:] or list(OPTIONS)
    gb.glb_kit.PX_PER_M = 120.0 * gb.hr.HI
    M = gb.materials()
    claw = gb.claw_hook
    to_mesh = gb.to_mesh
    picked = gb.HOOK_MODELS
    gb.HOOK_MODELS = {}
    for name in names:
        fn = OPTIONS[name]
        gb.claw_hook = fn or claw
        # the hook mesh gets the rope material too (the bolas cords, the pick's grip)
        gb.to_mesh = (lambda obs, nm, M_, mo, *a, **k: to_mesh(obs, nm, M_, MATS if nm.startswith('Hook') else mo, *a, **k))
        d = os.path.join(out, name)
        os.makedirs(d, exist_ok=True)
        gb.write_glb(os.path.join(d, 'hand_grappler_l.glb'), gb.build_left(M), [], smooth_tex=True, indexed=True)
        print('wrote', name)
    gb.claw_hook = claw
    gb.to_mesh = to_mesh
    gb.HOOK_MODELS = picked


if __name__ == '__main__':
    main()
