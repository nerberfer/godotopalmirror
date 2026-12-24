"""The merchant's Reforge: an anvil with a hot piece on it (Drayton, Dec 23 2026), in the item icons' steel and black
outline: python3 tools/textures/make_reforge_icon.py   -> assets/ui/reforge_icon.png (needs Pillow)
"""
import os

from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'assets', 'ui', 'reforge_icon.png')
INKS = {'K': (8, 7, 10), 'H': (214, 216, 228), 'L': (160, 162, 178), 'M': (112, 113, 130), 'D': (72, 72, 90),
        'Y': (255, 232, 150), 'O': (255, 158, 60), 'R': (206, 72, 32)}
ICON = '''
....................
.....O......Y.......
.........Y.....O....
.......KKKKKKKK.....
.......KYYYOORK.....
KKKKKKKKKKKKKKKKKKK.
KHHHHHHHHHHHHHHHHHHK
.KLLLLLLLLLLLLLLLMMK
..KKMMMMMMMMMMMMMDK.
....KKMMMMMMMMMDKK..
......KKLMMMMDKK....
.......KLMMMDK......
.......KLMMMDK......
.......KLMMDDK......
......KLLMMMDDK.....
....KKLLMMMMMDDKK...
...KHHHLLLLLLLLMMK..
...KMMMMMMDDDDDDDK..
...KKKKKKKKKKKKKKK..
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
