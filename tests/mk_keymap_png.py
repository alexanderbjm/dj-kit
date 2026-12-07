# Key badges drawn on app screenshots -> app\keymap.png + keymap_keys.txt (VirtualDJ)
#                                       app\keymap_rb.png + keymap_rb_keys.txt (rekordbox)
# Run in a folder with vdj_crop.png (PC screenshot, deck area) and rb_win.png
# (rekordbox 6.8 window, Performance, 2Deck Horizontal, no track loaded).
from PIL import Image, ImageDraw, ImageFont

W, H = 1920, 710   # both pictures the same size: the Key map window swaps them in place
f = ImageFont.truetype('C:/Windows/Fonts/tahomabd.ttf', 14)
fs = ImageFont.truetype('C:/Windows/Fonts/tahoma.ttf', 15)
fb = ImageFont.truetype('C:/Windows/Fonts/tahomabd.ttf', 15)
Y, C, BG = (255, 212, 0), (64, 200, 255), (21, 23, 27)
CLICK = set('12345QWERTYASDFGHLZBN.-=') | {'F5', 'F6', 'F7', 'F8'}


class Pic:
    def __init__(self, im, sx=1.0, oy=0):
        self.out = Image.new('RGB', (W, H), BG)
        self.out.paste(im, (0, 0))
        self.d = ImageDraw.Draw(self.out)
        self.sx, self.oy, self.hits = sx, oy, []

    def tag(self, x, y, t, col=Y):   # x, y in the source screenshot's pixels
        d = self.d
        x, y = x * self.sx, (y - self.oy) * self.sx
        w = d.textlength(t, font=f)
        box = (x - w / 2 - 5, y - 10, x + w / 2 + 5, y + 10)
        d.rectangle(box, fill=col, outline=(0, 0, 0))
        d.text((x, y), t, font=f, fill=(0, 0, 0), anchor='mm')
        if t in CLICK:   # one plain key: the Key map window lets you click it to change it
            self.hits.append('%s %d %d %d %d' % (t.lower(), *box))

    def save(self, top, lines, png, keys):
        y = top + 14
        for a, b in lines:
            self.d.text((20, y), a, font=fb, fill=Y)
            self.d.text((170, y), b, font=fs, fill=(230, 230, 230))
            y += 26
        self.out.save(png)
        open(keys, 'w').write('\n'.join(['size %d %d' % self.out.size] + self.hits) + '\n')   # key x1 y1 x2 y2


# ---------------- VirtualDJ ----------------
im = Image.open('vdj_crop.png').convert('RGB')
p = Pic(im)
d = p.d
d.rectangle((196, 4, 330, 30), fill=BG)   # account name: private
bg = (11, 12, 14)   # no playing waveforms: main waveform, its playhead, deck A's track overview
d.rectangle((0, 38, im.width, 176), fill=bg)
d.rectangle((0, 176, 40, 182), fill=bg)
d.rectangle((955, 176, 965, 210), fill=bg)
d.rectangle((36, 279, 620, 311), fill=bg)
tag = p.tag
for dx, side in ((0, 'A'), (960, 'B')):   # pads (selected deck)
    for x, y, k in [(76, 489, '1'), (145, 489, '2'), (214, 489, '3'), (283, 489, '4'), (283, 524, '5')]:
        tag(x + (602 if side == 'B' else 0) + dx + 30, y - 12, k)
for x0 in (432, 1555):                      # hot cue rows
    for i in range(4):
        tag(x0, 333 + 25 * i, 'F%d' % (5 + i))
for x0, x1 in ((95, 235), (1680, 1835)):    # FX slots 1-3 left column, 4-6 right
    for i, k in enumerate('QWE'):
        tag(x0, 335 + 37 * i - 12, k)
    for i, k in enumerate('RTY'):
        tag(x1, 335 + 37 * i - 12, k)
tag(385, 512, 'A'); tag(446, 512, 'S')
tag(370, 470, 'G'); tag(460, 470, 'H')
tag(551, 510, 'L'); tag(619, 510, 'Z'); tag(689, 510, 'O  `')
tag(1475, 512, 'D'); tag(1535, 512, 'F')
tag(1231, 510, 'L'); tag(1300, 510, '.'); tag(1370, 510, 'O  `')
tag(1460, 470, 'G'); tag(1550, 470, 'H')
tag(617, 410, 'KNOB', C); tag(1302, 410, 'KNOB', C)
tag(765, 300, 'Up/Down'); tag(765, 452, 'F1 = 0%')
tag(1158, 300, 'Up/Down'); tag(1158, 452, 'F1 = 0%')
tag(700, 248, 'F2 / F3')
for x in (839, 1080):                       # mixer EQ (1 2 3 in EQ mode) + filter
    tag(x - 28, 262, '1'); tag(x - 28, 322, '2'); tag(x - 28, 382, '3')
    tag(x, 488, "; '")
tag(905, 450, 'B'); tag(1010, 450, 'N')
tag(960, 540, 'Space = cut   Alt+Left/Right', C)
tag(22, 270, '-'); tag(1898, 270, '=')
tag(480, 150, 'F11 / F12 zoom    [ ] beatjump 8    Alt+[ ] beatjump 1', C)
p.save(im.height, [
    ('ON THE BUTTONS', 'yellow = key for the button (pads, FX, cues, EQ: the selected deck).  blue = knob / script.'),
    ('1 2 3', 'Backspace switches stems (Vocal/Instru/Bass, vinyl brake) <-> EQ kills (HIHAT/MELVOX/KICK).  Shift+key: Hold <-> Toggle.  4 / 5: Acapella / Instrumental.'),
    ('Q-Y', 'FX 1-6 of the selected deck, Hold or Toggle (Shift+key flips).  Hold the key + turn the knob = amount.'),
    ('KNOB', 'turn = scratch,  press = scratch mode,  Ctrl+turn = browse,  Delete/End = disc speed,  PgUp/PgDn = volume,  Ctrl+Alt+S settings,  Ctrl+Alt+K keys off'),
    ('MORE', 'hot cues 5-10: F9 F10 7 8 9 0 (Ctrl = delete),  U / I = beat grid scratches,  P = reverse,  Ctrl+Left/Right = load,  Alt layer: see the list'),
], 'keymap.png', 'keymap_keys.txt')

# ---------------- rekordbox ----------------
OY = 52   # cut the title bar and menu
src = Image.open('rb_win.png').convert('RGB').crop((0, OY, 1936, 560))
s = W / src.width
p = Pic(src.resize((W, round(src.height * s))), s, OY)
tag = p.tag
# FX units: FX1 follows deck 1, FX2 deck 2 (- / = pick); R Y also play FX2 effect 1 / 3
for x, k in ((304, 'Q'), (447, 'W'), (587, 'E'), (740, 'T')):
    tag(x, 116, k)
for x, k in ((1252, 'Q'), (1395, 'W'), (1535, 'E'), (1708, 'T')):
    tag(x, 116, k)
tag(1284, 116, 'R'); tag(1567, 116, 'Y')
tag(535, 166, "; '  filter")
tag(16, 304, '-'); tag(1030, 304, '=')
for x0 in (330, 1573):                      # hot cues A-D = 1-4
    for i in range(4):
        tag(x0, 395 + 19 * i, 'F%d' % (5 + i))
for x0 in (627, 1868):                      # pads 5 / 6 (E F)
    tag(x0, 395, '4'); tag(x0, 414, '5')
tag(676, 390, 'A'); tag(712, 390, 'S')      # deck 1 loop in / out
tag(1225, 390, 'D'); tag(1261, 390, 'F')    # deck 2
tag(728, 447, 'L'); tag(728, 478, 'Z')
tag(1072, 447, 'L'); tag(1072, 478, '.')
tag(826, 423, 'KNOB', C); tag(1116, 423, 'KNOB', C)
tag(820, 338, 'F2 / F3'); tag(872, 338, 'O  `')
tag(1835, 338, 'F2 / F3'); tag(1885, 338, 'O  `')
for x in (922, 1012):                       # EQ kills
    tag(x, 345, '1'); tag(x, 377, '2'); tag(x, 411, '3')
tag(941, 492, 'B'); tag(993, 492, 'N')
tag(967, 538, 'Space = cut   Alt+Left/Right', C)
tag(968, 225, 'F11 / F12 zoom    [ ] beatjump 8    Alt+[ ] beatjump 1    F1 tempo 0%', C)
p.save(round(src.height * s), [
    ('ON THE BUTTONS', 'yellow = key for the button (pads, FX, cues, EQ: the selected deck).  blue = knob / script.'),
    ('1 2 3', 'EQ HIGH / MID / LOW kill, Hold or Toggle (Shift+key flips).  Hold the key + turn the knob = that EQ.  4 / 5 = pads E / F.'),
    ('Q W E T', 'effects 1-3 + Release FX of the selected deck\'s FX unit (- / = pick the deck).  R / Y = FX2 effect 1 / 3.  Shift+key: Hold <-> Toggle.'),
    ('KNOB', 'turn = jog (Vinyl ON),  Ctrl+turn = browse,  Ctrl+Alt+Up/Down = scratch speed,  PgUp/PgDn = volume,  L (paused, hold) = play from the cue'),
    ('MORE', 'Ctrl+F5-F8 = delete hot cue,  O / ` = sync once,  Alt+Q / Alt+U = sync deck 1 / 2,  Ctrl+Left/Right = load,  Alt layer: see the list'),
], 'keymap_rb.png', 'keymap_rb_keys.txt')
print('ok')
