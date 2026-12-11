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
    'arch_arcade': dict(protect=[((-2.15, -0.45, -0.01), (-1.5, 0.45, 0.6)), ((1.5, -0.45, -0.01), (2.15, 0.45, 0.6))]),
}
# pieces built differently for wear (an arch of separate voussoirs)
WEAR_BUILD = {'arch_arcade': lambda: arch_arcade(4.2, stones=2)}
for seed in SEEDS:
    R.seed(seed)
    m = WEAR_BUILD.get(PIECE, PIECES[PIECE])()
    rep = wear(m, seed, AMOUNT, **WEAR_RULES.get(PIECE, {}))
    name = f'{PIECE}_w{int(AMOUNT * 100):02d}_s{seed}'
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
