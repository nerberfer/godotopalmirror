"""The merchant's Order: his package (tools/models/package_rig.py), with the black outline of the item icons:
python3 tools/textures/make_order_icon.py   -> assets/ui/order_icon.png (needs Pillow)
"""
import os

from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'assets', 'ui', 'order_icon.png')
INKS = {'K': (8, 7, 10), 'H': (164, 130, 194), 'L': (122, 88, 152), 'M': (90, 62, 118), 'D': (62, 41, 84),
        'Y': (216, 189, 134), 'O': (160, 128, 78), 'C': (82, 196, 208), 'c': (28, 108, 148), 'W': (220, 248, 248)}
ICON = '''
....................
.....KKK....KKK.....
....KYYYK..KYYYK....
....KYKKYKKYKKYK....
.....KYYYKKYYYK.....
......KKKYYKKK......
..KKKKKKKYYKKKKKKK..
.KHHLLLLLYYLLLLLLMK.
.KHLLLLLLYYLLLLLMMK.
.KLLMLLLLOOLLLMLLMK.
.KYYYYYYKKKKYYYYYYK.
.KOOOOOKCCCCKOOOOOK.
.KLLLLLKCWCcKLLLLMK.
.KLLLMLKCCccKLMLLMK.
.KLLLLLLKKKKLLLLMMK.
.KMLLLLLLYYLLLLLMMK.
.KMMLLLLLOOLLLLMMDK.
.KDMMMMMMOOMMMMMDDK.
..KKKKKKKKKKKKKKKK..
....................
'''

if __name__ == '__main__':
    rows = ICON.strip('\n').split('\n')
    im = Image.new('RGBA', (20, 20))
    for y, row in enumerate(rows):
        for x, c in enumerate(row):
            if c in INKS:
                im.putpixel((x, y), INKS[c] + (255,))
    im.save(OUT)
