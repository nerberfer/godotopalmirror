#!/usr/bin/env python3
"""Stacks swing_onion.gd output into one onion-skin image per move: the background frame,
then every sampled pose of the weapon on top, faint early in the move and solid at the end.
Wind-up poses are tinted blue, the strike white, the follow-through orange, so the path and
its speed (gaps between poses) read at a glance. Usage: onion_sheet.py [dir] [width]"""
import glob
import os
import sys

from PIL import Image, ImageDraw

d = sys.argv[1] if len(sys.argv) > 1 else "/tmp/onion"
w = int(sys.argv[2]) if len(sys.argv) > 2 else 640
ids = open(os.path.join(d, "list.txt")).read().strip().split(",")
bg = Image.open(os.path.join(d, "bg.png")).convert("RGBA")
tints = {"wind": (120, 170, 255), "strike": (255, 255, 255), "follow": (255, 170, 90)}
for sid in ids:
    frames = []
    for ph in ("wind", "strike", "follow"):
        frames += [(ph, f) for f in sorted(glob.glob(os.path.join(d, f"{sid}_{ph}_*.png")))]
    out = bg.copy()
    for n, (ph, f) in enumerate(frames):
        layer = Image.open(f).convert("RGBA").resize(out.size)
        r, g, b, a = layer.split()
        t = tints[ph]
        tint = Image.new("RGBA", out.size, t + (0,))
        tinted = Image.blend(layer, tint, 0.35)
        alpha = 0.35 + 0.65 * (n + 1) / len(frames)
        tinted.putalpha(a.point(lambda v: int(v * alpha)))
        out = Image.alpha_composite(out, tinted)
    dr = ImageDraw.Draw(out)
    cx, cy = out.size[0] // 2, out.size[1] // 2
    dr.line((cx - 8, cy, cx + 8, cy), fill=(255, 60, 60, 255))
    dr.line((cx, cy - 8, cx, cy + 8), fill=(255, 60, 60, 255))
    out = out.resize((w, int(w * out.size[1] / out.size[0])))
    out.convert("RGB").save(os.path.join(d, f"onion_{sid}.png"))
print("wrote", len(ids))

# a time-ordered grid as well: each pose alone on the background (wind, strike, follow rows)
for sid in ids:
    flat = []
    for ph in ("wind", "strike", "follow"):
        flat += sorted(glob.glob(os.path.join(d, f"{sid}_{ph}_*.png")))
    cols = 5
    rows = [flat[i:i + cols] for i in range(0, len(flat), cols)]
    tw = 300
    th = int(tw * bg.size[1] / bg.size[0])
    sheet = Image.new("RGB", (tw * cols, th * len(rows)), (20, 20, 20))
    small_bg = bg.resize((tw, th))
    for ri, r in enumerate(rows):
        for ci, f in enumerate(r):
            layer = Image.open(f).convert("RGBA").resize((tw, th))
            cell = Image.alpha_composite(small_bg, layer)
            dr = ImageDraw.Draw(cell)
            dr.line((tw // 2 - 4, th // 2, tw // 2 + 4, th // 2), fill=(255, 60, 60, 255))
            dr.line((tw // 2, th // 2 - 4, tw // 2, th // 2 + 4), fill=(255, 60, 60, 255))
            dr.text((3, 3), os.path.basename(f)[len(sid) + 1:-4], fill=(255, 255, 0, 255))
            sheet.paste(cell.convert("RGB"), (ci * tw, ri * th))
    sheet.save(os.path.join(d, f"grid_{sid}.png"))
