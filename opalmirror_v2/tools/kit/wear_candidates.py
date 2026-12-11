# Wear candidates for review: build a piece, ruin it with several seeds, export each.
#   python3 wear_candidates.py -- <outdir> <piece> <amount> <seed,seed,...>
import sys, os
argv = sys.argv[sys.argv.index('--') + 1:]
OUTDIR, PIECE, AMOUNT, SEEDS = argv[0], argv[1], float(argv[2]), [int(x) for x in argv[3].split(',')]
os.environ['ONLY'] = '__none__'                     # load kit_build's definitions, build nothing
sys.argv = ['kit_build.py', '--', OUTDIR]
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
exec(compile(open(os.path.join(here, 'kit_build.py')).read(), 'kit_build.py', 'exec'))
from kit_wear import wear
import bpy

# where each piece meets its neighbours (kept whole) and what holds it up besides the ground
WEAR_RULES = {
    'balustrade': dict(protect=[((-1.0, -0.2, 0.0), (-0.84, 0.2, 0.5)), ((0.84, -0.2, 0.0), (1.0, 0.2, 0.5))]),
    'pier_capital': dict(protect=[((-0.56, -0.56, -0.01), (0.56, 0.56, 0.12))]),        # where it sits on the shaft
    'drum_fallen': dict(protect=[((-0.18, -0.52, 0.18), (0.18, -0.2, 0.54))]),          # the core of one end: some of it is always left
    'great_drum_fallen': dict(protect=[((-1.3, -0.62, -0.01), (1.3, 0.62, 0.95))]),     # its lower part: it wears from the top down
    'arch_arcade': dict(protect=[((-2.15, -0.45, -0.01), (-1.5, 0.45, 0.6)), ((1.5, -0.45, -0.01), (2.15, 0.45, 0.6))]),
}
# pieces built differently for wear (an arch of separate voussoirs)
def _drum():
    m = drum_fallen(1.0); m.members = []          # (laid down after turning: its turned-upright member no longer applies)
    return m
def _great_drum():
    m = great_drum_fallen(1.2); m.members = []
    return m
WEAR_BUILD = {'arch_arcade': lambda: arch_arcade(4.2, stones=2), 'drum_fallen': _drum, 'great_drum_fallen': _great_drum}
# extra shaping after the wear, by name (POST=octagon,no_abacus)
import bmesh as _bm
from kit_wear import shells as _shells, cut_shell as _cut
def _octagon(m):
    """Shear the four corners off a capital's square abacus (a regular octagon), so no
    corner seems to hold the arch up on its own."""
    import math as _m
    for s in _shells(m.bm):
        zs = [v.co.z for f in s for v in f.verts]
        if min(zs) < 0.35:
            continue                                  # (the bell, not the abacus)
        a = max(abs(v.co.x) for f in s for v in f.verts)
        for sx in (-1, 1):
            for sy in (-1, 1):
                n = Vector((sx, sy, 0)).normalized()
                ss = [x for x in _shells(m.bm) if min(v.co.z for f in x for v in f.verts) >= 0.35]
                _cut(m.bm, ss[0], n * a, n, 0.0, random.Random(1))
def _no_abacus(m):
    """The abacus has fallen: only the bell is left on the shaft."""
    for s in _shells(m.bm):
        if min(v.co.z for f in s for v in f.verts) >= 0.35:
            _bm.ops.delete(m.bm, geom=list(s), context='FACES')
POST_OPS = {'octagon': _octagon, 'no_abacus': _no_abacus}
POST = [p for p in os.environ.get('POST', '').split(',') if p]
TAG = os.environ.get('TAG', '')
for seed in SEEDS:
    R.seed(seed)
    m = WEAR_BUILD.get(PIECE, PIECES[PIECE])()
    rep = wear(m, seed, AMOUNT, **WEAR_RULES.get(PIECE, {}))
    for op in POST:
        POST_OPS[op](m)
    name = f'{PIECE}_w{int(AMOUNT * 100):02d}_s{seed}{TAG}'
    chosen = None
    bm0 = m.bm.copy()
    for ang in (70, None):
        m.bm = bm0.copy()
        o, tris = m.finish(name, ang)
        if tris <= CAP_COMPLEX or ang is None:
            chosen = (o, tris, ang); break
        bpy.data.objects.remove(o)
    o, tris, ang = chosen
    o.data.materials.append(mat)
    bake_ao([o])
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=f'{OUTDIR}/{name}.glb', use_selection=True, export_format='GLB', export_vertex_color='ACTIVE')
    bpy.data.objects.remove(o)
    print('CAND', name, tris, 'bevel>' + str(ang), rep)
