# Bones (prop modelling specs, batch 1): long bones in three lengths, ribs and scatter clumps
# of small bones. The largest (beast) bones only come broken: snapped in two or half gone.
# Every bone also has a worn version (_worn), aged with the stone wear tool's chips and
# spalls (kit_wear.py) scaled down to bone (vertebrae were dropped: they didn't read).
# Flat-shaded low poly; each bone is a tube of rings along a
# path, its ends flared into two lumps so they read as joints. They lie flat, origin at the
# floor contact under the middle, bone running along X. No collision.
# UVs run along each bone (u = metres along it, v = metres round it) so the bone texture's
# bands (assets/textures/props/bone.png, from ambientCG Travertine009) read as grain.
#   python3 bone_build.py -- <outdir> [<bone.png>]
import sys, os
argv = sys.argv[sys.argv.index('--') + 1:]
OUTDIR = argv[0]
TEX = argv[1] if len(argv) > 1 else None
os.environ['ONLY'] = '__none__'
sys.argv = ['kit_build.py', '--', OUTDIR]
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
exec(compile(open(os.path.join(here, 'kit_build.py')).read(), 'kit_build.py', 'exec'))
import bpy, bmesh, math, random
from kit_wear import chip, spall, cut_shell, shells
from mathutils import Vector, Matrix

TRI_CAP = 1000
# Bones are built at real-ish sizes below, then grown x BONE_SCALE on export (Noah, 2026-12-14:
# the originals were far too small, 2.5x made some distractingly large; now twice the
# originals): a forearm about 0.5 m, a thigh 0.9 m, a snapped beast bone about 2 m.
BONE_SCALE = 2.0


class Bone:
    """One prop: tubes merged into one mesh, with UVs along each tube."""
    def __init__(self):
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.verify()

    def tube(self, path, radii, sides=6, shape=None, twist=0.0, up=Vector((0, 0, 1)), caps=True):
        """path: points; radii: (rx, ry) per point (ry across, rz up); shape(i, a) -> extra
        radius factor at ring i, angle a (lumps at the joints)."""
        n = len(path)
        rings, dist = [], [0.0]
        for i in range(1, n):
            dist.append(dist[-1] + (path[i] - path[i - 1]).length)
        for i, p in enumerate(path):
            t = (path[min(i + 1, n - 1)] - path[max(i - 1, 0)]).normalized()
            side = t.cross(up)
            if side.length < 1e-4:
                side = t.cross(Vector((1, 0, 0)))
            side.normalize()
            nup = side.cross(t).normalized()
            rx, ry = radii[i]
            ring = []
            for k in range(sides):
                a = 2 * math.pi * k / sides + twist + math.pi / sides
                f = shape(i, a) if shape else 1.0
                ring.append(self.bm.verts.new(p + (side * math.cos(a) * rx + nup * math.sin(a) * ry) * f))
            rings.append(ring)
        circ = [2 * math.pi * max(r) for r in radii]
        for i in range(n - 1):
            for k in range(sides):
                j = (k + 1) % sides
                f = self._face((rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k]))
                if f:
                    vs = [(dist[i], circ[i] * k / sides), (dist[i], circ[i] * (k + 1) / sides),
                          (dist[i + 1], circ[i + 1] * (k + 1) / sides), (dist[i + 1], circ[i + 1] * k / sides)]
                    for l, (u, v) in zip(f.loops, vs):
                        l[self.uv].uv = (u, v)
        if caps:
            for ring, d, sgn in ((rings[0], dist[0], -1), (rings[-1], dist[-1], 1)):
                # a low cone, not a flat lid, so the end reads rounded
                c = sum((v.co for v in ring), Vector()) / len(ring)
                tdir = (path[-1] - path[-2] if sgn > 0 else path[0] - path[1]).normalized()
                tip = self.bm.verts.new(c + tdir * max(radii[-1 if sgn > 0 else 0]) * 0.35)
                for k in range(sides):
                    j = (k + 1) % sides
                    f = self._face((ring[k], ring[j], tip) if sgn > 0 else (ring[j], ring[k], tip))
                    if f:
                        for l in f.loops:
                            l[self.uv].uv = (d, (l.vert.co - c).length)
        return rings

    def _face(self, vs):
        try:
            return self.bm.faces.new(vs)
        except ValueError:
            return None

    def transform(self, m, since=None):
        for v in self.new_verts(since):
            v.co = m @ v.co

    def mark(self):
        """The vertices there now, so what is built after can be told apart. (A count is not
        enough: Blender reuses the slots of deleted vertices for new ones.)"""
        return set(self.bm.verts)

    def new_verts(self, since=None):
        return list(self.bm.verts) if since is None else [v for v in self.bm.verts if v not in since]

    def finish(self, name, scale=1.0, recalc=True):
        """The finished mesh as an object, resting on the floor; scale grows it (and its UVs,
        so the texture keeps its pixel size). recalc=False keeps the faces' winding as built
        (a pot's spun double wall confuses Blender's recalculation, which turned its outer
        faces inward)."""
        bm = self.bm
        if recalc:
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        lo = min(v.co.z for v in bm.verts)
        for v in bm.verts:                       # rest on the floor
            v.co.z -= lo
            v.co *= scale
        if scale != 1.0:
            for f in bm.faces:
                for l in f.loops:
                    l[self.uv].uv = l[self.uv].uv * scale
        me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
        for p in me.polygons:
            p.use_smooth = False                 # flat shaded, crisp facets
        o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
        return o, len(me.polygons)


def long_bone(b, length, r, bow, sides, rng, at=Matrix()):
    """A shaft with flared two-lump ends and a slight bow, along X, centred on the origin."""
    ts = [0.0, 0.05, 0.14, 0.32, 0.5, 0.68, 0.86, 0.95, 1.0]
    flare = [1.35, 1.8, 1.25, 1.0, 0.92, 1.0, 1.22, 1.75, 1.3]
    path, radii = [], []
    for t, fl in zip(ts, flare):
        x = (t - 0.5) * length
        y = bow * length * math.sin(math.pi * t)
        path.append(Vector((x, y, 0.0)))
        rr = r * fl * (1.0 + rng.uniform(-0.06, 0.06))
        radii.append((rr, rr * 0.92))
    m = b.mark()
    # the two ends' lumps turned a quarter apart, like a real long bone
    b.tube(path, radii, sides, shape=lambda i, a: (1.0 + {0: 0.5, 1: 0.6, 7: 0.6, 8: 0.5}.get(i, 0.0) * 0.4
                                                   * (0.5 + 0.5 * math.cos(2 * (a - (0.0 if i < 4 else math.pi / 2))))))
    b.transform(at, m)


def rib(b, length, rng, at=Matrix()):
    """A flattened strip bent in a gentle arc, thicker at the head end; it lies on its broad face."""
    n = 7
    path, radii = [], []
    bend = rng.uniform(0.9, 1.2)
    for i in range(n):
        t = i / (n - 1)
        a = (t - 0.5) * bend
        rad = length / bend
        path.append(Vector((math.sin(a) * rad, (math.cos(a) - math.cos(bend / 2)) * rad, 0.0)))
        w = 0.013 * (1.35 - 0.6 * t)                  # broad face, thicker at the head
        radii.append((w, w * 0.45))
    path[0] += Vector((0, 0.01, 0))                   # the head hooks a little
    m = b.mark()
    b.tube(path, radii, 6, up=Vector((0, 0, 1)))
    b.transform(at, m)


def finger(b, length, at=Matrix()):
    m = b.mark()
    r = length * 0.13
    b.tube([Vector((-length / 2, 0, 0)), Vector((-length * 0.38, 0, 0)), Vector((length * 0.38, 0, 0)), Vector((length / 2, 0, 0))],
           [(r * 1.5, r * 1.4), (r, r), (r * 0.95, r * 0.95), (r * 1.35, r * 1.3)], 5)
    b.transform(at, m)


def flat(x, y, yaw, z=0.0):
    return Matrix.Translation((x, y, z)) @ Matrix.Rotation(yaw, 4, 'Z')


def clump(b, rng, radius, n):
    """6-10 small bones lying flat in a loose patch, placed so they barely overlap."""
    placed = []
    kinds = ['finger', 'finger', 'short', 'rib_bit', 'finger', 'short', 'rib_bit', 'finger', 'rib_bit', 'finger']
    rng.shuffle(kinds)
    for kind in kinds[:n]:
        for _ in range(30):
            a = rng.uniform(0, 2 * math.pi)
            d = radius * math.sqrt(rng.random())
            p = Vector((math.cos(a) * d, math.sin(a) * d, 0))
            if all((p - q).length > 0.045 for q in placed):
                break
        placed.append(p)
        yaw = rng.uniform(0, 2 * math.pi)
        lift = 0.0
        if kind == 'finger':
            finger(b, rng.uniform(0.035, 0.05), flat(p.x, p.y, yaw))
        elif kind == 'rib_bit':
            rib(b, rng.uniform(0.12, 0.18), rng, flat(p.x, p.y, yaw))
        else:
            long_bone(b, rng.uniform(0.12, 0.16), 0.009, 0.02, 5, rng, flat(p.x, p.y, yaw))


def _rest(b, since, pivot_x):
    """Tip a broken piece about its whole end (at pivot_x) until its broken end touches the
    floor too, the way it would lie."""
    vs = b.new_verts(since)
    lo = min(v.co.z for v in vs)
    for v in vs:
        v.co.z -= lo
    sgn = 1.0 if sum(v.co.x for v in vs) / len(vs) > pivot_x else -1.0
    far = [v for v in vs if (v.co.x - pivot_x) * sgn > 0.5 * max((w.co.x - pivot_x) * sgn for w in vs)]
    piv = min(vs, key=lambda v: v.co.z + abs(v.co.x - pivot_x) * 0.01).co.copy()
    piv.z = 0.0
    best = 0.0
    for k in range(1, 40):                      # tip a degree at a time until the far end lands
        ang = math.radians(k) * sgn
        R = Matrix.Rotation(ang, 3, 'Y')
        if min((R @ (v.co - piv)).z for v in far) <= 0.0:
            break
        best = ang
    R = Matrix.Translation(piv) @ Matrix.Rotation(best, 4, 'Y') @ Matrix.Translation(-piv)
    for v in vs:
        v.co = R @ v.co
    lo = min(v.co.z for v in vs)
    for v in vs:
        v.co.z -= lo


def broken_bone(b, rng, length, r, bow, sides, mode):
    """A beast bone broken partway along at a slant, the break a little rough: 'snap' keeps
    both halves lying apart (a sliver lost between them), 'half' keeps one end only."""
    at = rng.uniform(-0.12, 0.12) * length            # where along it the break is
    slant = Vector((1.0, rng.uniform(-0.6, 0.6), rng.uniform(-0.5, 0.5))).normalized()
    gap = 0.03 * length
    halves = ['left', 'right'] if mode == 'snap' else [rng.choice(['left', 'right'])]
    for side in halves:
        m = b.mark()
        long_bone(b, length, r, bow, sides, random.Random(rng.random()))
        sh = shells(b.bm)[-1]
        if side == 'left':                            # keep the -x end: remove what's past the plane
            cut_shell(b.bm, sh, Vector((at - gap * 0.5, 0, 0)), slant, 0.0, rng)
        else:
            cut_shell(b.bm, shells(b.bm)[-1], Vector((at + gap * 0.5, 0, 0)), -slant, 0.0, rng)
        _rest(b, m, -length * 0.5 if side == 'left' else length * 0.5)
        if mode == 'snap':                            # the halves knocked apart, each turned about its own middle
            vs = b.new_verts(m)
            c = sum((v.co for v in vs), Vector()) / len(vs)
            c.z = 0.0
            push = (1.0 if side == 'right' else -1.0) * rng.uniform(0.03, 0.07)
            b.transform(Matrix.Translation(c + Vector((push, rng.uniform(-0.05, 0.05), 0)))
                        @ Matrix.Rotation(rng.uniform(-0.3, 0.3), 4, 'Z') @ Matrix.Translation(-c), m)
    for sh in shells(b.bm):                           # crumbs the cuts left behind
        vs = {v for f in sh for v in f.verts}
        lo = Vector((min(v.co.x for v in vs), min(v.co.y for v in vs), min(v.co.z for v in vs)))
        hi = Vector((max(v.co.x for v in vs), max(v.co.y for v in vs), max(v.co.z for v in vs)))
        if max(hi - lo) < 0.05:
            bmesh.ops.delete(b.bm, geom=list(vs), context='VERTS')
    b.bm.verts.ensure_lookup_table()
    cx = sum(v.co.x for v in b.bm.verts) / len(b.bm.verts)
    for v in b.bm.verts:                              # the origin back under the middle
        v.co.x -= cx


def age(b, seed, amount, scale):
    """Old bone: corners chipped and flakes split off its faces (kit_wear's chips and spalls,
    never anything added). No pruning: small bones are meant to be small."""
    rng = random.Random(seed)
    bm = b.bm
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.normal_update()
    n = {'chip': 0, 'spall': 0}
    for op in ['spall'] * (1 + int(amount * 4)) + ['chip'] * (3 + int(amount * 10)):
        n[op] += (spall if op == 'spall' else chip)(bm, rng, [], scale, 0.3)
    return n


PROPS = {
    # name: builder, seed
    'bone_long_s_a': (lambda b, r: long_bone(b, 0.25, 0.012, 0.02, 6, r), 1),
    'bone_long_s_b': (lambda b, r: long_bone(b, 0.27, 0.013, -0.03, 6, r), 2),
    'bone_long_m_a': (lambda b, r: long_bone(b, 0.45, 0.017, 0.025, 6, r), 3),
    'bone_long_m_b': (lambda b, r: long_bone(b, 0.42, 0.019, 0.035, 6, r), 4),
    # (the beast bones only come broken)
    'bone_long_l_snap_a': (lambda b, r: broken_bone(b, r, 0.9, 0.032, 0.03, 8, 'snap'), 5),
    'bone_long_l_snap_b': (lambda b, r: broken_bone(b, r, 0.86, 0.036, -0.04, 8, 'snap'), 6),
    'bone_long_l_half_a': (lambda b, r: broken_bone(b, r, 0.9, 0.032, 0.03, 8, 'half'), 15),
    'bone_long_l_half_b': (lambda b, r: broken_bone(b, r, 0.86, 0.036, -0.04, 8, 'half'), 16),
    'bone_rib_a': (lambda b, r: rib(b, 0.3, r), 7),
    'bone_rib_b': (lambda b, r: rib(b, 0.34, r), 8),
    'bone_rib_c': (lambda b, r: rib(b, 0.26, r), 9),
    'bone_clump_a': (lambda b, r: clump(b, r, 0.11, 7), 12),
    'bone_clump_b': (lambda b, r: clump(b, r, 0.13, 9), 13),
    'bone_clump_c': (lambda b, r: clump(b, r, 0.1, 6), 14),
}

bmat = bpy.data.materials.new('bone')
bmat.use_nodes = True
if TEX:
    nt = bmat.node_tree
    img = nt.nodes.new('ShaderNodeTexImage')
    img.image = bpy.data.images.load(TEX)
    img.interpolation = 'Closest'
    nt.links.new(img.outputs['Color'], nt.nodes['Principled BSDF'].inputs['Base Color'])
    nt.nodes['Principled BSDF'].inputs['Roughness'].default_value = 0.9

only = [n for n in os.environ.get('BONES', '').split(',') if n]
AGE_SCALE = {'bone_long_s': 0.1, 'bone_long_m': 0.14, 'bone_long_l': 0.22, 'bone_rib': 0.1, 'bone_clump': 0.06}
jobs = []
for name, (fn, seed) in PROPS.items():
    jobs.append((name, fn, seed, None))
    jobs.append((name + '_worn', fn, seed, next(v for k, v in AGE_SCALE.items() if name.startswith(k))))
for name, fn, seed, aged in jobs:
    if only and name not in only:
        continue
    rng = random.Random(seed)
    b = Bone()
    fn(b, rng)
    rep = age(b, seed * 31, 0.55, aged) if aged else ''
    o, tris = b.finish(name, BONE_SCALE)
    assert tris <= TRI_CAP, (name, tris)
    o.data.materials.append(bmat)
    bake_ao([o])
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=f'{OUTDIR}/{name}.glb', use_selection=True, export_format='GLB', export_vertex_color='ACTIVE')
    dims = o.dimensions
    print('BONE %-24s %4d tris  %.2f x %.2f x %.2f m  %s' % (name, tris, dims.x, dims.y, dims.z, rep))
    bpy.data.objects.remove(o)
