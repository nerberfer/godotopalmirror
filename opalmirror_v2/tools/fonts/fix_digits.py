## Opal edit of Enchanted Land's digits: the font's own digits, a flag on the 1 (read as l),
## and bolder top bars on the 3 and 5 (they read as 8 and S at small sizes).
from fontTools.ttLib import TTFont
from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.pens.transformPen import TransformPen
import sys
src, out = sys.argv[1], sys.argv[2]
orig = TTFont("/tmp/font_in/Enchanted Land.otf")
f = TTFont(src)
cm = f.getBestCmap()
track = int(f['head'].unitsPerEm * 0.04)
for c in "0246789":
    n = cm[ord(c)]
    f['glyf'][n] = orig['glyf'][n]
    a, l = orig['hmtx'][n]
    f['hmtx'][n] = (a + track, l)
# 1 with a flag
gs = orig.getGlyphSet(); n = 'one'
bp = BoundsPen(gs); gs[n].draw(bp); x0, y0, x1, y1 = bp.bounds; w = x1 - x0; h = y1 - y0
adv, _ = orig['hmtx'][n]; dx = int(w * 0.28)
pen = TTGlyphPen(gs); gs[n].draw(TransformPen(pen, (1, 0, 0, 1, dx, 0)))
sx = x0 + dx + w * 0.30; ty = y1
pts = [(sx, ty), (sx, ty - h * 0.17), (sx - w * 0.45, ty - h * 0.30), (sx - w * 0.45, ty - h * 0.19)]
pen.moveTo(pts[0]); [pen.lineTo(p) for p in pts[1:]]; pen.closePath()
g = pen.glyph(); f['glyf'][n] = g; g.recalcBounds(f['glyf']); f['hmtx'][n] = (adv + dx + track, g.xMin)
def rect(L, B, R, T):
    return [(L, B), (L, T), (R, T), (R, B)]       # clockwise (TrueType outer contour)
## 3 and 5: the font's own glyphs, with their flat top bar made bolder and full width (and
## the 5's upper-left stem) so they don't close up into an 8 and an S at small sizes.
extra = {"three": [rect(40, 1085, 540, 1227)],
         "five": [rect(60, 1080, 580, 1220), rect(60, 640, 230, 1220)]}
from fontTools.pens.areaPen import AreaPen
for name, rects in extra.items():
    pen = TTGlyphPen(gs)
    gs[name].draw(pen)
    ap = AreaPen(gs); gs[name].draw(ap)
    ccw = ap.value > 0          # draw the bars the same way round as the glyph, or overlaps cancel out
    for r in rects:
        if ccw:
            r = list(reversed(r))
        pen.moveTo(r[0])
        for q in r[1:]:
            pen.lineTo(q)
        pen.closePath()
    g = pen.glyph(); f['glyf'][name] = g; g.recalcBounds(f['glyf'])
    a, l = orig['hmtx'][name]
    f['hmtx'][name] = (a + track, g.xMin)
for alt, s in (("alt_zero", "0"), ("alt_one", "1"), ("alt_two", "2")):
    f['glyf'][alt] = f['glyf'][cm[ord(s)]]; f['hmtx'][alt] = f['hmtx'][cm[ord(s)]]
f.save(out)
