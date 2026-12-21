#!/usr/bin/env python3
"""Reviews an enemy model's animation clips frame by frame, from the .glb the game loads (any rig: rigid parts or a skin).

  python3 tools/models/clip_review.py opalbuster                              the numbers, every clip
  python3 tools/models/clip_review.py opalbuster --clips slam rampage:0:1.5   only these (clip or clip:from:to, seconds)
  ... --sheet out.png [--step 0.1] [--black] [--ortho 4.4]                    film strips: from the front and from the side
  ... --turn out.png [--ortho 4.4]                                            the model from eight sides, with its silhouettes
  ... --glb other.glb                                                         another file (an older version, to compare)

The numbers (what to look for is in the enemy animation skill):
  dead     longest stretch in which nothing moves (every node under DEAD_DEG a second): a wind-up that freezes
  together share of the moving nodes that come to a stop on the same frame, at the worst frame: a robotic stop
  pop      the biggest jump in a node's turning speed between two frames (deg/frame), and where: a snap or a flipped solve.
           A blow landing is one too; anywhere else it is a fault
  seam     loops only: how far the last frame is from the first, in degrees, and the jump in speed across the seam
  low      the lowest foot over the clip (nodes named Foot*), metres: under 0 is through the floor
--sheet and --turn need godot on the PATH and a display (xvfb-run is used when there is none)."""
import argparse
import json
import os
import shutil
import struct
import subprocess
import tempfile

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
MODELS = os.path.join(HERE, '..', '..', 'assets', 'models', 'enemies')
DEAD_DEG = 4.0
LOOPS = {'idle', 'walk', 'float', 'fly', 'charge', 'stunned', 'slither', 'leap_air'}


class Glb:
    def __init__(self, path):
        raw = open(path, 'rb').read()
        n = struct.unpack('<I', raw[12:16])[0]
        self.j = json.loads(raw[20:20 + n])
        self.bin = raw[20 + n + 8:]
        self.nodes = self.j['nodes']
        self.names = [nd.get('name', str(i)) for i, nd in enumerate(self.nodes)]
        self.clips = {a['name']: a for a in self.j.get('animations', [])}

    def acc(self, i):
        a = self.j['accessors'][i]
        v = self.j['bufferViews'][a['bufferView']]
        w = {'SCALAR': 1, 'VEC3': 3, 'VEC4': 4}[a['type']]
        off = v.get('byteOffset', 0) + a.get('byteOffset', 0)
        return np.frombuffer(self.bin, np.float32, a['count'] * w, off).reshape(-1, w)

    def tracks(self, clip):
        """times, {node: {path: values at those times}} (the kit bakes every channel at the same times)."""
        times, out = None, {}
        for c in self.clips[clip]['channels']:
            s = self.clips[clip]['samplers'][c['sampler']]
            t = self.acc(s['input'])[:, 0]
            times = t if times is None or len(t) > len(times) else times
            out.setdefault(c['target']['node'], {})[c['target']['path']] = (t, self.acc(s['output']))
        return times, out

    def world(self, tr, k_t):
        W = {}

        def trs(i):
            nd = self.nodes[i]
            v = {'translation': np.array(nd.get('translation', (0, 0, 0)), float),
                 'rotation': np.array(nd.get('rotation', (0, 0, 0, 1)), float), 'scale': np.array(nd.get('scale', (1, 1, 1)), float)}
            for p, (t, val) in tr.get(i, {}).items():
                if p in v:
                    v[p] = val[min(np.searchsorted(t, k_t - 1e-5), len(t) - 1)]
            x, y, z, w = v['rotation']
            R = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                          [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                          [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
            M = np.eye(4)
            M[:3, :3] = R * v['scale']
            M[:3, 3] = v['translation']
            return M

        def go(i, P):
            W[i] = P @ trs(i)
            for c in self.nodes[i].get('children', []):
                go(c, W[i])
        for r in self.j['scenes'][self.j.get('scene', 0)]['nodes']:
            go(r, np.eye(4))
        return W

    def points(self, i):
        m = self.nodes[i].get('mesh')
        if m is None or 'skin' in self.nodes[i]:
            return None
        return np.concatenate([self.acc(p['attributes']['POSITION']) for p in self.j['meshes'][m]['primitives'][:3]])


def turn(q0, q1):
    return np.degrees(2 * np.arccos(np.clip(np.abs(np.sum(q0 * q1, axis=-1)), 0, 1)))


def numbers(g, clip, a=0.0, b=1e9):
    times, tr = g.tracks(clip)
    keep = (times >= a - 1e-5) & (times <= b + 1e-5)
    rot = {n: v['rotation'][1][keep] for n, v in tr.items() if 'rotation' in v and len(v['rotation'][1]) == len(times)}
    ts = times[keep]
    if len(ts) < 4 or not rot:
        return f'{clip}: too short'
    dt = float(np.median(np.diff(ts)))
    ids = list(rot)
    w = np.stack([turn(rot[i][:-1], rot[i][1:]) for i in ids])            # deg per frame, node x frame
    still = (w / dt < DEAD_DEG).all(0)
    best = run = 0
    at = 0.0
    for k, s in enumerate(still):
        run = run + 1 if s else 0
        if run > best:
            best, at = run, ts[k + 1] - run * dt
    slow = w / dt < 12.0
    moved = (w / dt).max(1) > 40.0
    stops = slow[moved][:, 1:] & ~slow[moved][:, :-1]
    share = stops.sum(0) / max(moved.sum(), 1) if moved.any() else np.zeros(1)
    acc_ = np.abs(np.diff(w, axis=1))
    n, k = np.unravel_index(np.argmax(acc_), acc_.shape)
    out = (f'{clip:14s} {ts[-1] - ts[0]:.2f}s @{1 / dt:.0f}fps  dead {best * dt:.2f}s at {at:.2f}  together {share.max():.0%} at '
           f'{ts[int(np.argmax(share)) + 1]:.2f}  pop {acc_[n, k]:.0f} {g.names[ids[n]]} at {ts[k + 1]:.2f}')
    if clip in LOOPS and a <= 0 and b > times[-1]:
        seam = max(float(turn(rot[i][0], rot[i][-1])) for i in ids)
        out += f'  seam {seam:.1f} deg, speed jump {np.abs(w[:, 0] - w[:, -1]).max():.1f} deg/frame'
    feet = [i for i, nm in enumerate(g.names) if nm.startswith('Foot') and g.points(i) is not None]
    if feet:
        pts = {i: np.c_[g.points(i), np.ones(len(g.points(i)))] for i in feet}
        low = min(((pts[i] @ W[i].T)[:, 1].min(), t) for t in ts for W in [g.world(tr, t)] for i in feet)
        out += f'  low {low[0]:.2f} at {low[1]:.2f}'
    return out


def render(path, jobs, size):
    """Draws the preview project's jobs of a model: fn(shot name) -> its picture."""
    from PIL import Image
    tmp = tempfile.mkdtemp(prefix='clip_review_')
    shots = os.path.join(tmp, 'shots')
    prev = os.path.join(HERE, 'preview')
    for f in ('main.tscn', 'project.godot'):
        shutil.copy(os.path.join(prev, f), tmp)
    src = open(os.path.join(prev, 'main.gd')).read().replace('"/tmp/opal_shots/"', json.dumps(shots + '/'))
    open(os.path.join(tmp, 'main.gd'), 'w').write(src)
    shutil.copy(os.path.join(HERE, '..', '..', 'assets', 'tileset_atlas.png'), tmp)
    os.makedirs(os.path.join(tmp, 'models'))
    shutil.copy(path, os.path.join(tmp, 'models', 'm.glb'))
    json.dump(jobs, open(os.path.join(tmp, 'jobs.json'), 'w'))
    x = [] if os.environ.get('DISPLAY') else ['xvfb-run', '-a']
    subprocess.run(['godot', '--headless', '--path', tmp, '--import'], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    subprocess.run(x + ['godot', '--path', tmp, '--rendering-driver', 'opengl3', '--resolution', size],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    got = {f[2]: Image.open(os.path.join(shots, f[2] + '.png')).convert('RGB') for j in jobs for f in j['frames']}
    shutil.rmtree(tmp, ignore_errors=True)
    return got


def middle(im, W, H):
    cw = int(im.height * W / H)
    return im.crop(((im.width - cw) // 2, 0, (im.width + cw) // 2, im.height)).resize((W, H), 0)


def silhouette(im):
    from PIL import Image
    p = np.asarray(im).astype(int)
    on = np.abs(p - p[2, 2]).sum(-1) > 24
    return Image.fromarray(np.repeat(np.where(on, 0, 185).astype(np.uint8)[..., None], 3, -1))


def sheet(path, picks, out, step, black, ortho):
    from PIL import Image, ImageDraw
    mid = ortho * 0.33
    views = {'front': ([0.5, mid + 0.1, 6], [0, mid, 0]), 'side': ([6, mid + 0.1, 0.5], [0, mid, 0.5])}
    jobs, rows = [], []
    for r, (clip, a, b) in enumerate(picks):
        ts = [round(float(t), 3) for t in np.arange(a, b + 1e-6, step)]
        for v, (cam, look) in views.items():
            fr = [[clip, t, f'{r}_{v}_{i:03d}'] for i, t in enumerate(ts)]
            jobs.append(dict(model='m', name='m', cam=cam, look=look, studio=True, ortho=ortho, frames=fr))
            rows.append((clip, v, ts, [f[2] for f in fr]))
    got = render(path, jobs, '480x270')
    W, H = 250, 240
    S = Image.new('RGB', (W * max(len(r[2]) for r in rows), (H + 14) * len(rows)), (30, 28, 32))
    d = ImageDraw.Draw(S)
    for j, (clip, v, ts, fs) in enumerate(rows):
        for i, (t, f) in enumerate(zip(ts, fs)):
            im = middle(got[f], W, H)
            S.paste(silhouette(im) if black else im, (i * W, j * (H + 14) + 14))      # the outline alone: does the pose read?
            d.text((i * W + 3, j * (H + 14) + 1), f'{clip} {v} {t:.2f}', fill=(255, 255, 255))
    S.save(out)
    print('wrote', out, S.size)


def turnaround(path, clip, t, out, ortho):
    """The model from eight sides (the first is the player's view), and small silhouettes of each under them."""
    from PIL import Image, ImageDraw
    mid = ortho * 0.36
    jobs = []
    for i in range(8):
        a = 2 * np.pi * i / 8
        jobs.append(dict(model='m', name='m', cam=[6 * float(np.sin(a)), mid + 0.4, 6 * float(np.cos(a))], look=[0, mid, 0],
                         studio=True, ortho=ortho, frames=[[clip, t, f't{i}']]))
    got = render(path, jobs, '854x480')
    W, H = 440, 480
    S = Image.new('RGB', (W * 4, (H + 110) * 2), (185, 174, 154))
    d = ImageDraw.Draw(S)
    for i in range(8):
        x, y = i % 4 * W, i // 4 * (H + 110)
        im = middle(got[f't{i}'], W, H)
        S.paste(im, (x, y))
        S.paste(silhouette(im).resize((W * 100 // H, 100)), (x + 10, y + H + 5))      # as small as across a room
        d.text((x + 8, y + 6), f'{45 * i} deg', fill=(0, 0, 0))
    S.save(out)
    print('wrote', out, S.size)


def main():
    p = argparse.ArgumentParser()
    p.add_argument('model')
    p.add_argument('--glb')
    p.add_argument('--clips', nargs='*')
    p.add_argument('--sheet')
    p.add_argument('--turn')
    p.add_argument('--step', type=float, default=0.1)
    p.add_argument('--black', action='store_true')
    p.add_argument('--ortho', type=float, default=4.4)
    o = p.parse_args()
    path = o.glb or os.path.join(MODELS, o.model + '.glb')
    g = Glb(path)
    picks = []
    for c in o.clips or list(g.clips):
        n, *r = c.split(':')
        end = float(g.tracks(n)[0][-1])
        picks.append((n, float(r[0]) if r else 0.0, min(float(r[1]), end) if len(r) > 1 else end, bool(r)))
    for n, a, b, cut in picks:
        print(numbers(g, n, a, b if cut else 1e9))
    if o.turn:
        turnaround(path, picks[0][0] if picks else '', picks[0][1] if picks else 0.0, o.turn, o.ortho)
    if o.sheet:
        sheet(path, [q[:3] for q in picks], o.sheet, o.step, o.black, o.ortho)


if __name__ == '__main__':
    main()
