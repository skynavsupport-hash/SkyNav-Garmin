# Makes SkyNav's Garmin fonts (BMFont: a .fnt and its .png) from Rubik (SIL Open Font License, FONT-LICENSE-Rubik.txt)
# for each round screen size: resources/fonts (416 px, the Forerunner 265) and resources-round-NxN/fonts for the
# others, sized in proportion to the screen. Run: python3 tools/make_fonts.py (needs Pillow).
import os
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
BOLD = os.path.join(HERE, 'rubik_bold.ttf')
MEDIUM = os.path.join(HERE, 'rubik_medium.ttf')
DIGITS = '0123456789.:-'
LABELS = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789/ .:-°()'
# id, file, font, size on a 416 px screen, characters, smallest size
FONTS = [('Big', 'rubik_big', BOLD, 150, DIGITS, 0), ('Mid', 'rubik_mid', BOLD, 76, DIGITS, 0),
         ('Small', 'rubik_small', BOLD, 50, DIGITS, 0), ('Ring', 'rubik_ring', BOLD, 40, DIGITS, 0),
         ('Label', 'rubik_label', MEDIUM, 17, LABELS, 12)]
SCREENS = [416, 218, 240, 260, 280, 390, 454]


def make(folder, name, ttf, size, chars, maxw=512):
    f = ImageFont.truetype(ttf, size)
    boxes = {c: f.getbbox(c, anchor='ls') for c in chars}
    top = min(b[1] for b in boxes.values()); bot = max(b[3] for b in boxes.values())
    rowh = bot - top + 4
    x = 1; y = 1; place = []
    for c in chars:
        b = boxes[c]; w = max(b[2] - b[0], 1) + 2; h = max(b[3] - b[1], 1) + 2
        if x + w + 1 > maxw: x = 1; y += rowh
        place.append((c, x, y, w, h, b)); x += w + 2
    sh = 1
    while sh < y + rowh: sh *= 2
    im = Image.new('RGBA', (maxw, sh), (255, 255, 255, 0)); d = ImageDraw.Draw(im)
    lines = []
    for c, gx, gy, w, h, b in place:
        if c != ' ': d.text((gx + 1 - b[0], gy + 1 - b[1]), c, font=f, fill=(255, 255, 255, 255), anchor='ls')
        lines.append(f'char id={ord(c)} x={gx} y={gy} width={w} height={h} xoffset={b[0]-1} yoffset={b[1]-top-1} '
                     f'xadvance={round(f.getlength(c))} page=0 chnl=15')
    im.save(os.path.join(folder, name + '.png'))
    with open(os.path.join(folder, name + '.fnt'), 'w') as o:
        o.write(f'info face="Rubik" size={size} bold=0 italic=0 charset="" unicode=1 stretchH=100 smooth=1 aa=1 '
                f'padding=0,0,0,0 spacing=1,1 outline=0\n')
        o.write(f'common lineHeight={bot-top+2} base={-top} scaleW={maxw} scaleH={sh} pages=1 packed=0 alphaChnl=0 '
                f'redChnl=4 greenChnl=4 blueChnl=4\n')
        o.write(f'page id=0 file="{name}.png"\nchars count={len(chars)}\n' + '\n'.join(lines) + '\n')


for px in SCREENS:
    folder = os.path.join(ROOT, 'resources' if px == 416 else f'resources-round-{px}x{px}', 'fonts')
    os.makedirs(folder, exist_ok=True)
    xml = ['<!-- Rubik (SIL Open Font License, see FONT-LICENSE-Rubik.txt), made by tools/make_fonts.py for a '
           f'{px} px round screen -->', '<fonts>']
    for fid, name, ttf, size, chars, least in FONTS:
        make(folder, name, ttf, max(least, round(size * px / 416)), chars)
        xml.append(f'    <font id="{fid}" filename="{name}.fnt" antialias="true"/>')
    xml.append('</fonts>')
    open(os.path.join(folder, 'fonts.xml'), 'w').write('\n'.join(xml) + '\n')
    print(px, 'done')
