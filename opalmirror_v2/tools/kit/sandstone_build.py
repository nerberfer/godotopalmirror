# Set pieces for Sandstone's own rooms (scripts/World/Ruin/ruin_sandstone.gd): the obelisk, broken off, with the
# lengths and the tip that fell from it, and the bones of a colossal burrower for the dune bowl.
# Blender Z-up, sizes in metres. Stone is mapped by world position in game; crevice shading is in the vertex colours.
#   ONLY=obelisk_stump,... python3 sandstone_build.py -- <outdir>
import sys, os
argv = sys.argv[sys.argv.index('--') + 1:]
OUTDIR = argv[0]
WANT = [n for n in os.environ.get('ONLY', '').split(',') if n]
os.environ['ONLY'] = '__none__'
sys.argv = ['kit_build.py', '--', OUTDIR]
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
exec(compile(open(os.path.join(here, 'kit_build.py')).read(), 'kit_build.py', 'exec'))
import bpy, math, random
from mathutils import Vector, Matrix, noise

RELIEF = 0.12                       # how far the carving stands out


# ---------------- the obelisk ----------------

def shaft(m, half, z0, z1, taper, cham, tip=0.0):
    """A square shaft with cut corners, `half` wide at z=0, narrowing by `taper` a metre; tip: a point this tall on top."""
    rings = []
    for z in (z0, z1):
        h = half - taper * z
        c = cham
        pts = [(h, -h + c), (h, h - c), (h - c, h), (-h + c, h), (-h, h - c), (-h, -h + c), (-h + c, -h), (h - c, -h)]
        rings.append([m.v(Vector((x, y, z))) for x, y in pts])
    for i in range(8):
        j = (i + 1) % 8
        m.f((rings[0][i], rings[0][j], rings[1][j], rings[1][i]))
    m.f(rings[0][::-1])
    if tip:
        # the pointed cap stands out a little over the shaft, as a course of its own
        h = half - taper * z1 + 0.14
        c = cham
        lo = [m.v(Vector((x, y, z1))) for x, y in [(h, -h + c), (h, h - c), (h - c, h), (-h + c, h), (-h, h - c), (-h, -h + c), (-h + c, -h), (h - c, -h)]]
        mid = [m.v(Vector((v.co.x, v.co.y, z1 + 0.3))) for v in lo]
        top = m.v(Vector((0, 0, z1 + tip)))
        m.f(lo[::-1])
        for i in range(8):
            j = (i + 1) % 8
            m.f((lo[i], lo[j], mid[j], mid[i]))
            m.f((mid[i], mid[j], top))
    m.f(rings[1])


def on_face(side, half, taper, u, z, out=0.0):
    """A point on one of the four faces: u across it, z up it, out of it."""
    p = Vector((half - taper * z + out, u, z))
    p.rotate(Matrix.Rotation(side * math.pi / 2, 3, 'Z'))
    return p


def plate(m, side, half, taper, pts):
    """A flat raised shape on a face: pts [(u, z)] counter-clockwise seen from outside."""
    lo = [m.v(on_face(side, half, taper, u, z, -0.1)) for u, z in pts]
    hi = [m.v(on_face(side, half, taper, u, z, RELIEF)) for u, z in pts]
    n = len(pts)
    for i in range(n):
        j = (i + 1) % n
        m.f((lo[i], lo[j], hi[j], hi[i]))
    m.f(hi)
    m.f(lo[::-1])


def disc(cu, cz, r, n=10, a0=0.0):
    return [(cu + math.cos(a0 + math.tau * i / n) * r, cz + math.sin(a0 + math.tau * i / n) * r) for i in range(n)]


def bar(u0, z0, u1, z1, w):
    d = Vector((u1 - u0, z1 - z0)); d.normalize()
    q = Vector((-d.y, d.x)) * w * 0.5
    return [(u0 - q.x, z0 - q.y), (u1 - q.x, z1 - q.y), (u1 + q.x, z1 + q.y), (u0 + q.x, z0 + q.y)]


def glyph(kind, c, s):
    """The signs cut into the stone, each about 2 s across and 2 s tall round (0, c): the sun, the eye, sand waves,
    the scarab, the opal."""
    if kind == 'sun':
        out = [disc(0, c, s * 0.42)]
        for i in range(8):
            a = math.tau * i / 8 + math.pi / 8
            out.append(bar(math.cos(a) * s * 0.6, c + math.sin(a) * s * 0.6, math.cos(a) * s * 0.98, c + math.sin(a) * s * 0.98, s * 0.17))
        return out
    if kind == 'eye':
        up = [(-s + 2 * s * i / 6, c + math.sin(math.pi * i / 6) * s * 0.55) for i in range(7)]
        lids = [bar(*up[i], *up[i + 1], s * 0.17) for i in range(6)]
        lids += [bar(up[i][0], 2 * c - up[i][1], up[i + 1][0], 2 * c - up[i + 1][1], s * 0.17) for i in range(6)]
        return lids + [disc(0, c, s * 0.28, 8)]
    if kind == 'wave':
        out = []
        for k in (-0.6, 0.0, 0.6):
            pts = [(-s + 2 * s * i / 6, c + k * s + (0.16 if i % 2 else -0.16) * s) for i in range(7)]
            out += [bar(*pts[i], *pts[i + 1], s * 0.17) for i in range(6)]
        return out
    if kind == 'scarab':
        out = [disc(0, c - s * 0.12, s * 0.46, 8), disc(0, c + s * 0.55, s * 0.24, 6)]
        for sd in (-1, 1):
            for z0, z1 in ((0.2, 0.75), (-0.1, -0.05), (-0.4, -0.85)):
                out.append(bar(sd * s * 0.44, c + z0 * s, sd * s * 0.95, c + z1 * s, s * 0.15))
        return out
    return [[(0, c - s), (s * 0.62, c), (0, c + s), (-s * 0.62, c)], bar(-s, c - s * 0.5, -s * 0.55, c - s, s * 0.15), bar(s * 0.55, c - s, s, c - s * 0.5, s * 0.15)]   # the opal


GLYPHS = ['sun', 'wave', 'eye', 'scarab', 'opal']


def carve_shaft(m, half, taper, z0, z1, seed, s, base=True):
    """Raised borders up both sides of every face, a sign in each panel between, and a band under it."""
    rr = random.Random(seed)
    for side in range(4):
        e = half - taper * z1 - 0.62 * half / 3.0 - 0.1
        for sd in (-1, 1):
            plate(m, side, half, taper, bar(sd * e, z0, sd * e, z1, 0.2 * half / 3.0 + 0.04))
        kinds = GLYPHS[:]
        rr.shuffle(kinds)
        z = z0 + s * 1.35
        k = 0
        while z + s * 1.2 < z1:
            for pts in glyph(kinds[k % 5], z, s):
                plate(m, side, half, taper, pts)
            plate(m, side, half, taper, bar(-e, z + s * 1.38, e, z + s * 1.38, 0.12))
            z += s * 2.76
            k += 1


def obelisk_stump():
    """What still stands: 6 m wide at the foot, about 9 m tall, broken off at a slant."""
    m = M()
    shaft(m, 3.0, -0.3, 10.5, 0.03, 0.34)
    carve_shaft(m, 3.0, 0.03, 0.5, 10.3, 4, 0.98)
    fracture(m, [(Vector((0, 0, 8.3)), Vector((0.42, 0.18, 0.89)).normalized()),
                 (Vector((-1.5, -1.2, 8.3)), Vector((-0.75, -0.35, 0.56)).normalized()),
                 (Vector((1.0, 2.35, 7.2)), Vector((0.25, 0.86, 0.45)).normalized())], 0.0)
    return m


def lie(m, sink):
    """Lay an upright piece down along X, its upper side at 0 (the origin is the middle of its top)."""
    for v in m.bm.verts:
        v.co = Vector((v.co.z, v.co.y, -v.co.x))
    top = max(v.co.z for v in m.bm.verts)
    for v in m.bm.verts:
        v.co.z -= top - RELIEF
    return m


def obelisk_length(seed):
    """A length of the shaft, 6 m long and 3 m thick, snapped at both ends and lying down."""
    rr = random.Random(seed)
    m = M()
    shaft(m, 1.55, -3.6, 3.6, 0.012, 0.24)
    carve_shaft(m, 1.55, 0.012, -3.5, 3.5, seed, 0.72)
    planes = []
    for e in (-1, 1):
        a = rr.uniform(0, math.tau)
        planes.append((Vector((0, 0, e * rr.uniform(2.75, 3.0))), Vector((math.cos(a) * 0.32, math.sin(a) * 0.32, e)).normalized()))
        b = a + rr.uniform(2.2, 4.0)
        planes.append((Vector((math.cos(b) * 0.9, math.sin(b) * 0.9, e * 2.7)), Vector((math.cos(b) * 0.8, math.sin(b) * 0.8, e * 0.7)).normalized()))
    fracture(m, planes, 0.0)
    return lie(m, 0)


def obelisk_tip():
    """The top of it: a snapped length and the pointed cap."""
    m = M()
    shaft(m, 1.55, -3.4, 1.0, 0.012, 0.24, tip=3.4)
    carve_shaft(m, 1.55, 0.012, -3.3, 0.85, 9, 0.72)
    fracture(m, [(Vector((0, 0, -2.7)), Vector((0.3, 0.2, -1)).normalized()),
                 (Vector((-0.9, 0.5, -2.5)), Vector((-0.75, 0.3, -0.7)).normalized())], 0.0)
    return lie(m, 0)


# ---------------- the colossal burrower ----------------

def tube(m, path, radii, sides=9, seed=1, rough=0.06, ridges=0.0, flat=1.0, cap=True):
    """A bone along `path`: radii per point; flat: its thickness across, as a share; ridges: growth rings."""
    rings = []
    up = Vector((0, 1, 0))
    for i, p in enumerate(path):
        t = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        sd = t.cross(up)
        if sd.length < 0.05:
            sd = t.cross(Vector((0, 0, 1)))
        sd.normalize()
        up = sd.cross(t).normalized()
        r = radii[i] * (1.0 + (ridges if i % 2 else 0.0))
        ring = []
        for k in range(sides):
            a = math.tau * k / sides
            q = sd * math.cos(a) * r + up * math.sin(a) * r * flat
            f = 1.0 + rough * noise.noise((p + q) * 1.1 + Vector((seed * 7.1, 0, 0))) * 2.0
            ring.append(m.v(p + q * f))
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for k in range(sides):
            j = (k + 1) % sides
            m.f((a[k], a[j], b[j], b[k]))
    m.f(rings[0][::-1])
    m.f(rings[-1])


def spline(pts, n):
    """n points along a smooth curve through pts."""
    out = []
    for i in range(n):
        t = i / (n - 1) * (len(pts) - 1)
        k = min(int(t), len(pts) - 2)
        f = t - k
        p0, p1, p2, p3 = pts[max(k - 1, 0)], pts[k], pts[k + 1], pts[min(k + 2, len(pts) - 1)]
        out.append(0.5 * ((2 * p1) + (p2 - p0) * f + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f * f + (3 * p1 - p0 - 3 * p2 + p3) * f ** 3))
    return out


RIB = [Vector(p) for p in ((0.5, 0, -1.6), (-0.35, 0, 0.2), (-0.55, 0.05, 2.4), (0.25, 0.1, 4.8), (2.1, 0.05, 6.6), (4.3, -0.1, 7.2), (5.7, -0.2, 6.7))]


def rib_big(seed, cut=None):
    """One side of a ring of its body: out of the sand at the origin, up and over along +X. cut: snapped off here
    (0 to 1 along it)."""
    m = M()
    n = 22
    path = spline(RIB, n)
    rad = [0.5 + 0.12 * math.sin(math.pi * i / (n - 1)) - 0.42 * (i / (n - 1)) ** 2.2 for i in range(n)]
    tube(m, path, rad, 9, seed, 0.09, 0.0, 0.62)
    # a crest of plates' roots down its outer side
    for i in range(3, 17, 3):
        t = (path[i + 1] - path[i - 1]).normalized()
        out = Vector((-t.z, 0, t.x))
        p = path[i] + out * rad[i] * 0.7
        tube(m, [p, p + out * 0.35 - t * 0.12, p + out * 0.62 - t * 0.4], [0.24, 0.16, 0.03], 6, seed + i, 0.05)
    if cut is not None:
        k = int(cut * (n - 1))
        t = (path[k + 1] - path[k - 1]).normalized()
        rr = random.Random(seed)
        lean = Vector((rr.uniform(-0.5, 0.5), rr.uniform(-0.5, 0.5), rr.uniform(-0.3, 0.3)))
        fracture(m, [(path[k], (t + lean).normalized())], 0.0)
    return m


def maw_big():
    """Its mouth, out of the sand and open along +X: a ring of jaw, hooked teeth inside it and the crown of horns
    round it. The origin is on the sand under the ring's middle."""
    m = M()
    c = Vector((0, 0, 1.15))
    tilt = Matrix.Rotation(math.radians(-24), 3, 'Y')      # the mouth looks up a little
    def at(a, r, x):
        p = Vector((x, math.cos(a) * r, math.sin(a) * r)); p.rotate(tilt); return c + p
    n = 26
    for x, r, th in ((0.0, 2.3, 0.5), (-0.95, 2.55, 0.42), (-1.85, 2.4, 0.36)):
        ring = []
        sides = 8
        for i in range(n):
            a = math.tau * i / n
            rr = []
            for k in range(sides):
                b = math.tau * k / sides
                f = 1.0 + 0.16 * noise.noise(Vector((math.cos(a) * 2, math.sin(a) * 2, x + k)))  + (0.1 if i % 2 else 0.0)
                rr.append(m.v(at(a, r + math.cos(b) * th * f, x + math.sin(b) * th * 0.8 * f)))
            ring.append(rr)
        for i in range(n):
            q = ring[(i + 1) % n]
            for k in range(sides):
                j = (k + 1) % sides
                m.f((ring[i][k], ring[i][j], q[j], q[k]))
    for i in range(13):                                       # teeth
        a = math.tau * i / 13 + 0.1
        L = 0.95 if i % 2 else 0.7
        tube(m, [at(a, 2.05, 0.1), at(a, 2.0 - L * 0.55, 0.38), at(a, 2.0 - L, 0.2)], [0.24, 0.16, 0.02], 6, i, 0.03)
    for i in range(6):                                        # horns
        a = math.radians(-6 + i * 38.4)
        L = (2.6, 3.3, 3.9, 3.7, 3.2, 2.5)[i]
        pts = spline([at(a, 2.4, -0.3), at(a, 2.4 + L * 0.42, 0.1), at(a, 2.4 + L * 0.62, 1.2), at(a, 2.4 + L * 0.5, 1.2 + L * 0.42)], 11)
        tube(m, pts, [0.46 * (1 - (k / 10) ** 1.5) + 0.03 for k in range(11)], 8, 20 + i, 0.04, 0.1)
    return m


PIECES2 = {   # name: (build, chamfer edges sharper than this, or None)
    'obelisk_stump': (obelisk_stump, 40), 'obelisk_length_a': (lambda: obelisk_length(3), 40), 'obelisk_length_b': (lambda: obelisk_length(8), 40),
    'obelisk_tip': (obelisk_tip, 40),
    'colossus_rib_a': (lambda: rib_big(1), None), 'colossus_rib_b': (lambda: rib_big(2, 0.66), None), 'colossus_rib_c': (lambda: rib_big(3, 0.4), None),
    'colossus_maw': (maw_big, None),
}
BEVEL = 0.03
for name, (fn, ang) in PIECES2.items():
    if WANT and name not in WANT:
        continue
    R.seed(5)
    o, tris = fn().finish(name, ang)
    o.data.materials.append(mat)
    bake_ao([o])
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=f'{OUTDIR}/{name}.glb', use_selection=True, export_format='GLB', export_vertex_color='ACTIVE')
    print('PIECE', name, tris)
    if os.environ.get('SHOT'):
        cam = bpy.data.cameras.new('c'); co = bpy.data.objects.new('c', cam); bpy.context.collection.objects.link(co)
        lt = bpy.data.lights.new('l', 'SUN'); lt.energy = 3.5; lo = bpy.data.objects.new('l', lt); bpy.context.collection.objects.link(lo)
        lo.rotation_euler = (0.9, 0.2, 0.9)
        sc.world.color = (0.25, 0.25, 0.3)
        box = [o.matrix_world @ Vector(b) for b in o.bound_box]
        mid = sum(box, Vector()) / 8; size = max((b - mid).length for b in box)
        co.location = mid + Vector((0.9, -1.0, 0.45)).normalized() * size * 2.6
        co.rotation_euler = (mid - co.location).to_track_quat('-Z', 'Y').to_euler()
        cam.lens = 45; sc.camera = co
        sc.render.resolution_x = 640; sc.render.resolution_y = 480; sc.cycles.samples = 12
        sc.render.filepath = f'{OUTDIR}/{name}.png'
        bpy.ops.render.render(write_still=True)
        bpy.data.objects.remove(co); bpy.data.objects.remove(lo)
    bpy.data.objects.remove(o)
