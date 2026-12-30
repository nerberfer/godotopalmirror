"""Exports the weapon parts to assets/models/weapons/:
  head_<type>_<look>.glb  the head (origin where it meets the shaft), blade_a / blade_b at the ends of its edge, and a
                          node per gem socket, gem_<look>_<n>, scaled to the gem's radius, its +Y pointing out
  hafts_<pool>.glb        every shaft of a pool, a node each, <type>_<look> (origin at the head, down -Y)
  materials.glb           the painted metals, woods and leathers the others name, a square each (Weapon3D puts them on)
  ../hands/hand_<class>_<r|l>.glb    the hands (hands.py)
  ../shield/shield_<part>_<type>_<look>.glb    the shield's parts (shields.py)
  ../staff/staff_<type>_<look>.glb    the staffs (staffs.py)
  ../hook/hook_<type>_<look>.glb and ../hands/hand_grappler_l.glb    the hooks and their launcher (launcher.py)
  gems.glb                every gem in every setting, a node each, <look>_<gem> (radius 1), <look>_empty and loose_<gem>
  python3 tools/weapon_models/gear/build.py [name ...]     (names: part of a file's name; none = all)"""
import sys
from concurrent.futures import ProcessPoolExecutor
from kit import *
from glb_kit import mat_to_quat
import kit, heads, hafts, hands, shields, staffs, launcher
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..', 'assets', 'models', 'weapons') + os.sep
LOOKS = {'steel': 'A', 'relic': 'B', 'rough': 'C'}
SHAPE = {v: k for k, v in LOOKS.items()}
HEADS = {'hatchet': heads.hatchet, 'pick': heads.pick, 'maul': heads.mace, 'spear': heads.spear, 'sickle': heads.sickle}
# The ends of the edge (Weapon3D: trail, status looks, where a swing strikes). The pick's: its back point, its beak.
EDGE = {'hatchet': {'A': ((.172, -.070), (.188, .132)), 'B': ((.166, -.048), (.180, .146)), 'C': ((.162, -.034), (.166, .126))},
        'pick': {'A': ((-.086, .062), (.234, .068)), 'B': ((-.090, .062), (.234, .066)), 'C': ((-.084, .060), (.232, .067))},
        'maul': dict.fromkeys('ABC', ((0, .288), (0, .387))), 'spear': dict.fromkeys('ABC', ((0, .330), (0, .303))),
        'sickle': dict.fromkeys('ABC', ((.098, .189), (.001, .052)))}
# length, hand (Weapon3D.GRIP), half the grip, radius of each pool's shaft
POOLS = {'short': (.50, .36, .075, .0165), 'spear': (.70, .36, .080, .0160), 'maul': (.44, .225, .075, .0180), 'sickle': (.17, .062, .042, .0125)}
KINDS = {'wood': 'ash', 'bone': 'bone', 'iron': 'iron', 'crystal': 'crystal', 'long': 'long'}
LONG = 1.25                 # Weapon3D.LONG

def write(name, root, anims=()):
    if not os.path.exists(OUT + name + '.glb.import'):       # new: its pictures stay inside the file (the editor fills in the rest)
        open(OUT + name + '.glb.import', 'w').write('[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n[params]\n\n' + 'gltf/embedded_image_handling=3\ngltf/texture_map_mode=1\n')
    write_glb(OUT + name + '.glb', root, list(anims), smooth_tex=True, indexed=True); print(name, os.path.getsize(OUT + name + '.glb') // 1024, 'KB', [sum(len(p) // 3 for p, _ in n.mesh.groups.values()) for n in root.children if n.mesh], flush=True)
def sockets(r, S_):
    for i, (shape, rad, m) in enumerate(S_): m = np.asarray(m, float); n = r.add(Node(f'gem_{SHAPE[shape]}_{i}', t=tuple(m[:3, 3]), s=(rad,) * 3)); n.r = mat_to_quat(m[:3, :3])
def job(name):
    anims = ()
    if name.startswith('head_'):
        _, t, look = name.split('_'); s = LOOKS[look]; me = HEADS[t](s); r = Node(name); me.name = 'Head'; r.add(Node('Head', me)); sockets(r, me.sockets)
        for n, (x, y) in zip(('blade_a', 'blade_b'), EDGE[t][s]): r.add(Node(n, t=(x, y, 0)))
    elif name.startswith('shield_'):
        _, part, t, look = name.split('_'); r = getattr(shields, part)(t, LOOKS[look]); sockets(getattr(r, 'at', r), getattr(r, 'sockets', [])); name = '../shield/' + name
    elif name.startswith('staff_'): _, t, look = name.split('_'); r = staffs.staff(t, LOOKS[look]); sockets(r, r.sockets); name = '../staff/' + name
    elif name.startswith('hafts_'):
        r = Node(name); L, grip, gl, rad = POOLS[name[6:]]
        for k, kind in KINDS.items():
            q = LONG if k == 'long' else 1.0
            for look, s in LOOKS.items(): me = new(); me.name = f'{k}_{look}'; hafts.haft(me, s, kind, L * q, grip * q, gl, rad, name[6:] == 'short'); r.add(Node(me.name, me))
    elif name == 'hand_grappler_l': r, anims = launcher.arm(); sockets(next(n for n in r.children if n.name == 'Fist'), r.sockets); name = '../hands/' + name
    elif name.startswith('hook_'): _, t, look = name.split('_'); r = launcher.hook(t, LOOKS[look]); name = '../hook/' + name
    elif name.startswith('hand_'): r = hands.hand(name.split('_')[1], name[-1] == 'r', 'climb' in name); name = '../hands/' + name
    elif name == 'materials':
        r = Node(name)
        for i, k in enumerate(SHARED): mt = getattr(kit, k, None) or getattr(hands, k, None) or getattr(shields, k, None) or getattr(staffs, k); mt = mt(); mt.shared = False; me = new(); me.name = k.lower(); me.quad(mt, (i, 0, 0), (i + 1, 0, 0), (i + 1, 1, 0), (i, 1, 0), (0, 1), (1, 1), (1, 0), (0, 0)); r.add(Node(me.name, me))
    else:
        r = Node('gems')
        for g in GEM:
            for look, s in LOOKS.items(): me = new(); me.name = f'{look}_{g}'; heads.draw_setting(me, s, g, 1., np.eye(4)); r.add(Node(me.name, me))
            me = new(); me.name = f'loose_{g}'; gem(me, g, 1.); gem(me, g, 1., Rz(180)); r.add(Node(me.name, me))
        for look, mt in (('steel', STEEL), ('relic', BRASS)): me = new(); me.name = look + '_empty'; rim_of(me, mt(), 'ruby', 1., np.eye(4), 1.24, .20); lathe(me, BLACK(), [(1.0, .02), (.7, -.10), (0, -.14)][::-1], 14); r.add(Node(me.name, me))
    write(name, r, anims)
ALL = [f'head_{t}_{k}' for t in HEADS for k in LOOKS] + ['hafts_' + p for p in POOLS] + ['gems', 'materials'] + ['hand_guardian_r', 'hand_guardian_l', 'hand_arcanist_r', 'hand_arcanist_l', 'hand_grappler_r', 'hand_grappler_l', 'hand_guardian_climb', 'hand_arcanist_climb'] + [f'shield_{p}_{t}_{k}' for p, d in (('face', shields.FACE), ('rim', ('bronze', 'iron', 'spiked', 'wide')), ('emblem', shields.EMBLEM)) for t in d for k in LOOKS] + [f'staff_{t}_{k}' for t in staffs.STAFF for k in LOOKS] + [f'hook_{t}_{k}' for t in launcher.HOOKS for k in LOOKS]
if __name__ == '__main__':
    with ProcessPoolExecutor(4) as p: list(p.map(job, [n for n in ALL if not sys.argv[1:] or any(a in n for a in sys.argv[1:])]))
