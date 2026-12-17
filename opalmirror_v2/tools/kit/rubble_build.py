# Fallen stones for rubble piles: rough blocks worn at their edges and corners (the middle
# kept whole, so tops stay flat enough to stand on), each with one collision box.
#   python3 rubble_build.py -- <outdir>
import sys, os
argv = sys.argv[sys.argv.index('--') + 1:]
OUTDIR = argv[0]
os.environ['ONLY'] = '__none__'
sys.argv = ['kit_build.py', '--', OUTDIR]
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
exec(compile(open(os.path.join(here, 'kit_build.py')).read(), 'kit_build.py', 'exec'))
from kit_wear import wear
import bpy

STONES = {   # name: (half extents x, y, z), seed
    'rubble_block_a': ((0.45, 0.3, 0.225), 7),
    'rubble_block_b': ((0.35, 0.28, 0.25), 8),
    'rubble_block_c': ((0.65, 0.25, 0.2), 9),
    'rubble_slab':    ((0.7, 0.5, 0.15), 10),
}
for name, (h, seed) in STONES.items():
    R.seed(seed)
    m = M()
    m.box((0, 0, h[2]), h)
    core = ((-h[0] * 0.6, -h[1] * 0.6, h[2] * 0.25), (h[0] * 0.6, h[1] * 0.6, h[2] * 1.6))
    rep = wear(m, seed, 0.45, protect=[core], scale=0.6)
    o, tris = m.finish(name, 70)
    o.data.materials.append(mat)
    bake_ao([o])
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=f'{OUTDIR}/{name}.glb', use_selection=True, export_format='GLB', export_vertex_color='ACTIVE')
    bpy.data.objects.remove(o)
    print('STONE', name, tris, rep)
