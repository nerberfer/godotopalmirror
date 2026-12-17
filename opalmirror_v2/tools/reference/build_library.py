# Rebuilds the architecture reference library from Project Gutenberg (public domain).
# Not kept in the repo (about 220 MB); run this whenever you want it:
#   python3 build_library.py [outdir]        (needs: pip install pillow)
# Output: viollet-le-duc/{kit,spaces}/<entry>/NNN.png, books/<book>/NNN.*, sheets/*.png
import sys, os, re, io, glob, zipfile, urllib.request
from PIL import Image, ImageDraw

OUT = sys.argv[1] if len(sys.argv) > 1 else 'library'
VLD = range(30781, 30790)            # Dictionnaire raisonné, tomes 1-9
BOOKS = {54701: 'corroyer_gothic_architecture', 58907: 'parker_abc_of_gothic', 41426: 'vld_annals_of_a_fortress',
         18940: 'vld_carcassonne', 60518: 'thompson_military_architecture', 53373: 'glazier_historic_ornament',
         25097: 'vld_ruines_americaines'}
KIT = set("ARC ARCATURE BALUSTRADE BASE CHAPITEAU CONTRE-FORT CORBEAU CORNICHE CRÉNEAU CUL-DE-LAMPE ESCALIER FENÊTRE GALERIE "
          "MÂCHICOULIS MENEAU NICHE OGIVE PILIER PINACLE PROFIL ROSE SOMMIER TRIFORIUM TRAVÉE VOÛTE CLEF ÉCHAUGUETTE PONT PORTE "
          "GARGOUILLE GRILLE DALLAGE CARREAU APPAREIL CROCHET FLEURON TRUMEAU TYMPAN LARMIER BANDEAU HOURD MEURTRIÈRE EMBRASURE "
          "COLONNETTE CONSOLE".split())
SPACE = set("CATHÉDRALE CHAPELLE CLOÎTRE CRYPTE DONJON ABSIDE TRANSSEPT SALLE PALAIS ARCHITECTURE BASTION BOULEVARD CONSTRUCTION "
            "OUBLIETTES OSSUAIRE TOMBEAU CITERNE PUITS PORCHE TOUR CLOCHER CHOEUR CUISINE RÉFECTOIRE PERRON".split())

def epub(book_id):
    os.makedirs(f'{OUT}/_epub', exist_ok=True)
    p = f'{OUT}/_epub/{book_id}.epub'
    if not os.path.exists(p):
        urllib.request.urlretrieve(f'https://www.gutenberg.org/ebooks/{book_id}.epub3.images', p)
    return zipfile.ZipFile(p)

for bid in VLD:                       # dictionary: file each drawing under the entry it illustrates
    z = epub(bid); names = {os.path.basename(n): n for n in z.namelist()}
    html = ''.join(z.read(n).decode('utf8', 'ignore') for n in sorted(z.namelist()) if n.endswith('xhtml'))
    cur, count = None, {}
    for t in re.finditer(r'<p><b>([^<]{2,40})</b>,\s*s\.|<img[^>]+src="([^"]+)"', html):
        if t.group(1): cur = t.group(1).strip(); continue
        grp = 'kit' if cur in KIT else 'spaces' if cur in SPACE else None
        n = names.get(os.path.basename(t.group(2)))
        if not (grp and n): continue
        d = f'{OUT}/viollet-le-duc/{grp}/{cur.lower().replace(" ", "_")}'; os.makedirs(d, exist_ok=True)
        count[cur] = count.get(cur, 0) + 1
        Image.open(io.BytesIO(z.read(n))).convert('L').quantize(8, dither=Image.Dither.NONE).save(f'{d}/{count[cur]:03d}.png', optimize=True)
for bid, nm in BOOKS.items():
    z = epub(bid); d = f'{OUT}/books/{nm}'; os.makedirs(d, exist_ok=True); k = 0
    for n in sorted(z.namelist()):
        if re.search(r'\.(png|jpe?g|gif)$', n, re.I) and z.getinfo(n).file_size > 6000:
            k += 1; open(f'{d}/{k:03d}{os.path.splitext(n)[1].lower()}', 'wb').write(z.read(n))

def sheet(folder, out, T=180, cols=8):
    fs = sorted(f for f in glob.glob(folder + '/*') if f.lower().endswith(('.png', '.jpg', '.jpeg', '.gif')))
    if not fs: return
    s = Image.new('RGB', (cols * T, ((len(fs) + cols - 1) // cols) * (T + 14)), 'white'); d = ImageDraw.Draw(s)
    for i, f in enumerate(fs):
        im = Image.open(f).convert('RGB'); im.thumbnail((T - 6, T - 6)); x, y = (i % cols) * T, (i // cols) * (T + 14)
        s.paste(im, (x + 3, y + 3)); d.text((x + 3, y + T), os.path.basename(f), fill=(200, 0, 0))
    s.save(out, optimize=True)
os.makedirs(f'{OUT}/sheets', exist_ok=True)
for folder in sorted(glob.glob(f'{OUT}/viollet-le-duc/*/*')) + sorted(glob.glob(f'{OUT}/books/*')):
    sheet(folder, f'{OUT}/sheets/' + os.path.relpath(folder, OUT).replace(os.sep, '__') + '.png')
print('done:', OUT)
