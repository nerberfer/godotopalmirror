# The gothic kit, batch 1: modular architecture pieces for the new level generator.
# Every piece is under 1,000 triangles. Blender Z-up (glTF export makes it Godot Y-up);
# origin at the floor centre of each piece unless noted; sizes in metres.
# Forms follow the Viollet-le-Duc references (clustered piers, pointed arches, chamfered
# ribs, moulded door frames, turned balusters).
#   python3 kit_build.py -- <outdir>
import bpy, bmesh, math, sys, os, random
from mathutils import Vector, Matrix

OUT = sys.argv[sys.argv.index('--') + 1] if '--' in sys.argv else 'out'
os.makedirs(OUT, exist_ok=True)
R = random.Random(11)


class M:
    """Geometry for one piece."""
    def __init__(self):
        self.bm = bmesh.new()

    def v(self, p):
        return self.bm.verts.new(p)

    def f(self, vs):
        try:
            return self.bm.faces.new(vs)
        except ValueError:
            return None

    def lathe(self, prof, sides=8, rot=math.pi / 8, at=Vector(), caps=True):
        """prof: [(z, r), ...] bottom to top."""
        rings = []
        for z, r in prof:
            rings.append([self.v(at + Vector((math.cos(rot + 2 * math.pi * i / sides) * r, math.sin(rot + 2 * math.pi * i / sides) * r, z))) for i in range(sides)])
        for a, b in zip(rings, rings[1:]):
            for i in range(sides):
                j = (i + 1) % sides
                self.f((a[i], a[j], b[j], b[i]))
        if caps:
            self.f(rings[0][::-1]); self.f(rings[-1])
        return rings

    def box(self, c, h, rot=0.0, tilt=Vector()):
        m = Matrix.Rotation(rot, 4, 'Z') @ Matrix.Rotation(tilt.x, 4, 'X') @ Matrix.Rotation(tilt.y, 4, 'Y')
        p = [self.v(Vector(c) + (m @ Vector((h[0] * sx, h[1] * sy, h[2] * sz)).to_4d()).to_3d())
             for sz in (-1, 1) for sy in (-1, 1) for sx in (-1, 1)]
        for q in ((0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)):
            self.f([p[k] for k in q])

    def sweep(self, path, normals, profile, closed=True):
        """Sweep a 2D profile [(u, v)] along a path; u runs along the given normal, v across (Y)."""
        rings = []
        for k, p in enumerate(path):
            t = (path[min(k + 1, len(path) - 1)] - path[max(k - 1, 0)]).normalized()
            n = normals[k]
            b = t.cross(n).normalized()
            rings.append([self.v(p + n * u + b * w) for u, w in profile])
        m = len(profile)
        for a, c in zip(rings, rings[1:]):
            for i in range(m if closed else m - 1):
                j = (i + 1) % m
                self.f((a[i], a[j], c[j], c[i]))
        self.f(rings[0][::-1]); self.f(rings[-1])
        return rings

    def finish(self, name):
        bm = self.bm
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        uv = bm.loops.layers.uv.verify()
        for face in bm.faces:                       # box projection, 1 texture repeat per 1.5 m
            n = face.normal
            ax = max(range(3), key=lambda i: abs(n[i]))
            for l in face.loops:
                co = l.vert.co
                a, b = [(co.y, co.z), (co.x, co.z), (co.x, co.y)][ax]
                l[uv].uv = (a / 1.5, b / 1.5)
        me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
        o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
        return o, len(me.polygons)


def arch_curve(w, k=0.62, n=12, rise_scale=1.0):
    """Points of a pointed arch of span w along X (z up), and inward normals."""
    Rr = w * k; xc = -w / 2 + Rr; ta = math.acos(max(-1, min(1, -xc / Rr)))
    pts, nrm = [], []
    for i in range(n + 1):
        u = i / n; left = u <= 0.5
        t = (math.pi + (ta - math.pi) * (u * 2 if left else (1 - u) * 2))
        x = xc + Rr * math.cos(t); z = Rr * math.sin(t) * rise_scale
        cx = xc
        if not left: x = -x; cx = -xc
        p = Vector((x, 0, z)); c = Vector((cx, 0, 0))
        nn = (c - p); nn.y = 0
        nrm.append(nn.normalized() if nn.length > 1e-6 else Vector((0, 0, -1)))
        pts.append(p)
    return pts, nrm


# ---------------- pieces ----------------

def capital(m, z, r):
    m.lathe([(z, r * 0.95), (z + 0.22, r * 1.25), (z + 0.42, r * 1.55)], sides=8)
    m.box((0, 0, z + 0.5), (r * 1.65, r * 1.65, 0.08), rot=math.pi / 4 * 0)        # abacus

def base(m, r):
    m.box((0, 0, 0.15), (r * 1.55, r * 1.55, 0.15))                                  # square plinth
    m.lathe([(0.3, r * 1.4), (0.38, r * 1.45), (0.48, r * 1.2), (0.56, r * 1.05)], sides=8)   # torus moulding

def pier_clustered(h=6.0, broken=False):
    m = M(); r = 0.45
    base(m, r)
    top = h - 0.6 if not broken else h * R.uniform(0.3, 0.55)
    m.lathe([(0.56, r), (top, r)], sides=8)
    for i in range(8):                                                               # engaged shafts
        a = 2 * math.pi * i / 8 + math.pi / 8
        sr = 0.14 if i % 2 == 0 else 0.1
        at = Vector((math.cos(a), math.sin(a), 0)) * (r + sr * 0.2)
        t = top if not broken else top - R.uniform(0.0, 0.6)
        m.lathe([(0.56, sr), (t, sr)], sides=6, at=at)
    if not broken:
        capital(m, h - 0.6, r + 0.12)
    else:                                                                            # jagged break
        ring = []
        for i in range(8):
            a = 2 * math.pi * i / 8 + math.pi / 8
            ring.append(m.v(Vector((math.cos(a) * r * 1.05, math.sin(a) * r * 1.05, top + R.uniform(-0.15, 0.25)))))
        for i in range(8):
            m.f((ring[i], ring[(i + 1) % 8], m.v(Vector((0, 0, top + R.uniform(0.0, 0.3))))))
    return m

def column(h=4.0, broken=False):
    m = M(); r = 0.36
    base(m, r)
    top = h - 0.6 if not broken else h * R.uniform(0.25, 0.5)
    n = 4
    for k in range(n):                                                               # drums, slightly offset
        z0 = 0.56 + (top - 0.56) * k / n; z1 = 0.56 + (top - 0.56) * (k + 1) / n
        m.lathe([(z0, r), (z1 - 0.02, r)], sides=10, rot=k * 0.1)
    if not broken:
        capital(m, h - 0.6, r + 0.06)
    return m

def drum_fallen(length=1.0):
    m = M(); r = 0.36
    m.lathe([(-length / 2, r), (length / 2, r)], sides=10)
    o = m
    for v in o.bm.verts:                                                             # lie it down on Y
        v.co = Vector((v.co.x, v.co.z, v.co.y + r))
    return m

def arch_arcade(span=4.2):
    m = M()
    pts, nrm = arch_curve(span, 0.62, 14)
    # moulded arch: a stepped soffit (two orders) seen from both faces
    prof = [(0.0, -0.22), (0.0, 0.22), (-0.18, 0.22), (-0.18, 0.4), (-0.55, 0.4), (-0.55, -0.4), (-0.18, -0.4), (-0.18, -0.22)]
    m.sweep(pts, nrm, prof)
    return m

def rib(span=1.0):
    """A chamfered vault rib, made for a 1 m span; the generator scales it across the vault."""
    m = M()
    pts, nrm = arch_curve(span, 0.62, 12)
    prof = [(0.0, -0.06), (0.0, 0.06), (-0.08, 0.12), (-0.3, 0.12), (-0.3, -0.12), (-0.08, -0.12)]
    m.sweep(pts, nrm, prof)
    return m

def doorway(w=3.2, h=4.0, depth=0.9):
    m = M(); jamb = 0.5
    spring = h - w * 0.62 * math.sin(math.acos(max(-1, min(1, (w / 2 - w * 0.62) / (w * 0.62))))) * 0.0
    spring = h - 1.6
    for s in (-1, 1):                                                                # jambs with a nook shaft
        m.box((s * (w / 2 + jamb / 2), 0, spring / 2), (jamb / 2, depth / 2, spring / 2))
        m.lathe([(0.0, 0.12), (spring, 0.12)], sides=6, at=Vector((s * (w / 2 + 0.05), -depth / 2 - 0.05, 0)))
        m.box((s * (w / 2 + jamb / 2), 0, spring + 0.08), (jamb / 2 + 0.06, depth / 2 + 0.06, 0.08))   # impost
    pts, nrm = arch_curve(w + 0.1, 0.62, 12, rise_scale=1.6 / ((w + 0.1) * 0.62 * 0.98))
    pts = [p + Vector((0, 0, spring + 0.16)) for p in pts]
    prof = [(0.0, -depth / 2), (0.0, depth / 2), (-0.2, depth / 2), (-0.2, depth / 2 + 0.1), (-0.5, depth / 2 + 0.1),
            (-0.5, -depth / 2 - 0.1), (-0.2, -depth / 2 - 0.1), (-0.2, -depth / 2)]
    m.sweep(pts, nrm, prof)
    return m

def wall_bay(w=4.2, h=6.0, t=0.6):
    """A wall section: plain face, a pilaster up one edge, a string course, and a blind lancet."""
    m = M()
    m.box((0, 0, h / 2), (w / 2, t / 2, h / 2))
    m.box((-w / 2 + 0.25, -t / 2 - 0.15, h / 2), (0.25, 0.15, h / 2))                          # pilaster
    m.box((0, -t / 2 - 0.08, 0.2), (w / 2, 0.08, 0.2))                                       # plinth course
    m.box((0, -t / 2 - 0.1, h * 0.55), (w / 2, 0.1, 0.07))                                    # string course
    pts, nrm = arch_curve(1.2, 0.7, 8)                                                     # blind lancet frame
    pts = [p + Vector((0.3, -t / 2, h * 0.55 + 0.9)) for p in pts]
    nrm = [Vector((n.x, 0, n.z)) for n in nrm]
    m.sweep(pts, nrm, [(0.0, -0.12), (0.0, 0.0), (-0.15, 0.0), (-0.15, -0.12)])
    for s in (-1, 1):
        m.box((0.3 + s * 0.6, -t / 2 - 0.06, h * 0.55 + 0.45), (0.075, 0.06, 0.45))
    return m

def extrude_side(m, prof, half_w):
    """A side profile [(y, z), ...] (counter-clockwise) extruded across X by +-half_w."""
    a = [m.v((-half_w, y, z)) for y, z in prof]
    b = [m.v((half_w, y, z)) for y, z in prof]
    n = len(prof)
    for i in range(n):
        j = (i + 1) % n
        m.f((a[i], a[j], b[j], b[i]))
    m.f(a[::-1]); m.f(b)

def buttress(h=6.0):
    """A stepped buttress to stand against a wall (good for wall-running between them).
    Origin at its foot against the wall; it juts out along -Y."""
    m = M()
    extrude_side(m, [(0, 0), (-1.1, 0), (-1.1, h * 0.45), (-0.75, h * 0.53), (-0.75, h * 0.78),
                     (-0.4, h * 0.86), (-0.4, h * 0.95), (0, h)], 0.42)
    m.box((0, -1.1 - 0.06, 0.2), (0.48, 0.08, 0.2))                                        # plinth lip
    return m

def balustrade(length=2.0, h=1.0):
    m = M()
    m.box((0, 0, 0.08), (length / 2 - 0.16, 0.16, 0.08))                                     # base rail (between the posts)
    m.box((0, 0, h - 0.06), (length / 2 - 0.16, 0.14, 0.06))                                 # hand rail
    n = 6
    for k in range(n):
        x = -length / 2 + length * (k + 0.5) / n
        m.lathe([(0.16, 0.05), (0.3, 0.09), (0.45, 0.11), (0.62, 0.06), (0.75, 0.05), (h - 0.12, 0.07)], sides=6, at=Vector((x, 0, 0)))
    for s in (-1, 1):
        m.box((s * (length / 2 - 0.08), 0, h / 2 + 0.03), (0.08, 0.18, h / 2 + 0.03))           # end posts
    return m

def stair_flight(width=3.6, steps=8, rise=0.2, run=0.35):
    """Origin at the bottom front edge; climbs along +Y. Stringer walls both sides."""
    m = M()
    for k in range(steps):
        m.box((0, run * (k + 0.5), rise * (k + 0.5)), (width / 2, run / 2, rise * (k + 0.5)))
    for s in (-1, 1):                                                                     # stringers
        a = m.v((s * (width / 2 + 0.2), 0, 0)); b = m.v((s * (width / 2 + 0.2), run * steps, 0))
        c = m.v((s * (width / 2 + 0.2), run * steps, rise * steps + 0.35)); d = m.v((s * (width / 2 + 0.2), 0, 0.35))
        m.f((a, b, c, d))
    return m

def rubble(n=9, spread=1.4):
    m = M()
    for k in range(n):
        a = R.uniform(0, math.tau); d = R.uniform(0, spread)
        h = (R.uniform(0.2, 0.55), R.uniform(0.15, 0.4), R.uniform(0.12, 0.35))
        m.box((math.cos(a) * d, math.sin(a) * d, h[2] * 0.7), h, rot=R.uniform(0, math.tau),
              tilt=Vector((R.uniform(-0.4, 0.4), R.uniform(-0.4, 0.4), 0)))
    return m

def dais(w=4.0, d=2.4, h=0.8):
    m = M()
    m.box((0, 0, h / 2), (w / 2, d / 2, h / 2))
    m.box((0, -d / 2 - 0.35, h / 4), (w / 2 - 0.3, 0.35, h / 4))                             # front step
    return m

def corbel():
    """A carved bracket jutting from a wall: a ledge to mantle or stand on."""
    m = M()
    m.box((0, -0.35, 0.0), (0.4, 0.35, 0.1))
    for k in range(3):
        m.box((0, -0.12 * (3 - k), -0.15 - k * 0.15), (0.32 - k * 0.04, 0.12 * (3 - k), 0.075))
    return m

def merlon_section(length=2.0, h=2.2):
    """Rampart parapet: a wall with a merlon and a crenel (gap) per 2 m."""
    m = M()
    m.box((0, 0, 0.5), (length / 2, 0.3, 0.5))
    m.box((-length / 4, 0, 1.0 + (h - 1.0) / 2), (length / 4, 0.3, (h - 1.0) / 2))
    m.box((-length / 4, -0.31, 1.0 + (h - 1.0) * 0.55), (0.06, 0.01, 0.35))                   # arrow slit hint
    return m


PIECES = {
    'pier_clustered': lambda: pier_clustered(6.0),
    'pier_clustered_broken': lambda: pier_clustered(6.0, broken=True),
    'column': lambda: column(4.0),
    'column_broken': lambda: column(4.0, broken=True),
    'drum_fallen': lambda: drum_fallen(1.0),
    'arch_arcade': lambda: arch_arcade(4.2),
    'rib': lambda: rib(1.0),
    'doorway': lambda: doorway(),
    'wall_bay': lambda: wall_bay(),
    'buttress': lambda: buttress(),
    'balustrade': lambda: balustrade(),
    'stair_flight': lambda: stair_flight(),
    'rubble_a': lambda: rubble(9, 1.4),
    'rubble_b': lambda: rubble(14, 2.0),
    'dais': lambda: dais(),
    'corbel': lambda: corbel(),
    'merlon': lambda: merlon_section(),
}

bpy.ops.wm.read_factory_settings(use_empty=True)
mat = bpy.data.materials.new('kit_stone')
report = {}
for name, fn in PIECES.items():
    o, tris = fn().finish(name)
    o.data.materials.append(mat)
    report[name] = tris
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=f'{OUT}/{name}.glb', use_selection=True, export_format='GLB')
bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(f'{OUT}/gothic_kit.blend'))
for k, v in report.items():
    print(f'TRIS {k:24s} {v:5d}' + ('   OVER BUDGET' if v > 1000 else ''))
