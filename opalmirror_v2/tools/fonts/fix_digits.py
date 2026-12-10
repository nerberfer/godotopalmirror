## Opal edit of Enchanted Land's digits: the font's own digits, a flag on the 1 (read as l),
## and angular blackletter 3 and 5 (they read as 8 and S at small sizes).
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
adv, _ = orig['hmtx'][n]; dx = int(w * 0.55)
pen = TTGlyphPen(gs); gs[n].draw(TransformPen(pen, (1, 0, 0, 1, dx, 0)))
sx = x0 + dx + w * 0.30; ty = y1
pts = [(sx, ty), (sx, ty - h * 0.22), (sx - w * 0.85, ty - h * 0.44), (sx - w * 0.85, ty - h * 0.30)]
pen.moveTo(pts[0]); [pen.lineTo(p) for p in pts[1:]]; pen.closePath()
g = pen.glyph(); f['glyf'][n] = g; g.recalcBounds(f['glyf']); f['hmtx'][n] = (adv + dx + track, g.xMin)
def shape(polys):
    pen = TTGlyphPen(None)
    for p in polys:
        pen.moveTo(p[0])
        for q in p[1:]:
            pen.lineTo(q)
        pen.closePath()
    return pen.glyph()
def rect(L, B, R, T):
    return [(L, B), (L, T), (R, T), (R, B)]       # clockwise (TrueType outer contour)
five = [rect(40, 1110, 560, 1225), rect(40, 640, 210, 1225), rect(40, 640, 420, 760),
        [(400, 620), (400, 760), (560, 620)], rect(390, 140, 560, 640),
        [(390, 0), (390, 140), (560, 140), (470, 0)], rect(110, 0, 470, 110), rect(20, 60, 140, 280)]
three = [rect(110, 1110, 470, 1225), [(30, 1060), (110, 1225), (110, 1110)], [(390, 1110), (470, 1225), (560, 1110)],
         rect(390, 800, 560, 1110), [(330, 740), (390, 800), (560, 800), (440, 740)],
         rect(120, 590, 440, 740), [(390, 540), (330, 590), (440, 590), (560, 540)],
         rect(390, 140, 560, 540),
         [(390, 0), (390, 140), (560, 140), (470, 0)], rect(110, 0, 470, 110), [(30, 170), (110, 110), (110, 0)]]
for name, polys in (("five", five), ("three", three)):
    g = shape(polys); f['glyf'][cm[ord("5" if name == "five" else "3")]] = g; g.recalcBounds(f['glyf'])
    f['hmtx'][cm[ord("5" if name == "five" else "3")]] = (639 + track, g.xMin)
for alt, s in (("alt_zero", "0"), ("alt_one", "1"), ("alt_two", "2")):
    f['glyf'][alt] = f['glyf'][cm[ord(s)]]; f['hmtx'][alt] = f['hmtx'][cm[ord(s)]]
f.save(out)
