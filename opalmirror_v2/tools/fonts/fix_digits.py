## Opal edit of Enchanted Land's digits: the font's own digits, a flag on the 1 (read as l),
## and the font's alternate 3 and 5 (the defaults read as 8 and S at small sizes).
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
## 3 and 5: the font's alternate glyphs (alt_three / alt_five); the defaults read as 8 and S.
## The alternates are drawn ~10% taller than the other digits (they rise above the capitals
## and dip under the baseline): scale them to the 0's height and baseline.
ogs = orig.getGlyphSet()
zb = BoundsPen(ogs); ogs["zero"].draw(zb); z0, z1 = zb.bounds[1], zb.bounds[3]
for name in ("three", "five"):
    src = "alt_" + name
    ab = BoundsPen(ogs); ogs[src].draw(ab); a0, a1 = ab.bounds[1], ab.bounds[3]
    k = (z1 - z0) / (a1 - a0)
    pen = TTGlyphPen(ogs)
    ogs[src].draw(TransformPen(pen, (k, 0, 0, k, 0, z0 - a0 * k)))
    g = pen.glyph(); f['glyf'][name] = g; g.recalcBounds(f['glyf'])
    a, l = orig['hmtx'][src]
    f['hmtx'][name] = (int(a * k) + track, g.xMin)
## Vertical metrics: the font reserves 1759 units above the baseline and 625 below, far more
## than its letters use (capitals 1229, x-height 865, descenders ~380), so text sat low and
## lines were widely spaced. Tighter box, centred on the lowercase letters.
for t, asc, desc in ((f['hhea'], 1400, -500),):
    t.ascent, t.descent, t.lineGap = asc, desc, 0
os2 = f['OS/2']
os2.sTypoAscender, os2.sTypoDescender, os2.sTypoLineGap = 1400, -500, 0
os2.usWinAscent, os2.usWinDescent = 1400, 500
for alt, s in (("alt_zero", "0"), ("alt_one", "1"), ("alt_two", "2")):
    f['glyf'][alt] = f['glyf'][cm[ord(s)]]; f['hmtx'][alt] = f['hmtx'][cm[ord(s)]]
f.save(out)
