"""Frame the raw --storeshots= captures into Play Store screenshots (1920x1080, caption on top).
Usage: python3 tools/frame_store_shots.py <raw_dir> <out_dir>"""
import sys, os
from PIL import Image, ImageDraw, ImageFont, ImageFilter
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
F = ImageFont.truetype(os.path.join(ROOT, 'assets/fonts/LilitaOne-Regular.ttf'), 88)
DARK = (28, 30, 43)
ORANGE = ((249, 174, 104), (240, 140, 75))
RED = ((232, 80, 110), (212, 60, 90))
SHOTS = [  # raw name, caption, output name, background
    ("s1_home", "EVERY DOOR LIES.", "play-screenshot-1", ORANGE),
    ("s2_floor_drop", "THE FLOOR FALLS. THE DOOR RUNS.", "play-screenshot-2", ORANGE),
    ("s3_stairs", "TRUST NOTHING. NOT EVEN STAIRS.", "play-screenshot-3", ORANGE),
    ("s4_shatter", "DIE. LAUGH. TRY AGAIN.", "play-screenshot-4", ORANGE),
    ("s5_tower", "3-FLOOR HARD ROOMS", "play-screenshot-5", ORANGE),
    ("s6_hint", "STUCK? REVEAL THE TRAPS", "play-screenshot-6", ORANGE),
    ("s9_hard_spring", "SURPRISE! A 3-FLOOR TOWER", "play-screenshot-7", RED),
    ("s10_hard_top", "MADE IT UP? NOW PICK THE RIGHT DOOR.", "play-screenshot-8", RED),
    ("s7_skins", "UNLOCK FUNNY SKINS", "extra-screenshot-skins", ORANGE),
    ("s8_rooms", "ENDLESS ROOMS + DAILY CHALLENGE", "extra-screenshot-rooms", ORANGE),
]
raw, out = sys.argv[1], sys.argv[2]
for n, cap, name, (top, bot) in SHOTS:
    c = Image.new('RGB', (1920, 1080)); d = ImageDraw.Draw(c)
    for y in range(1080):
        t = y / 1079
        d.line([(0, y), (1920, y)], fill=tuple(int(top[k] + (bot[k] - top[k]) * t) for k in range(3)))
    shot = Image.open(os.path.join(raw, n + '.png')).convert('RGB').resize((1520, 855), Image.LANCZOS)
    x0, y0 = 200, 190
    sh = Image.new('L', (1920, 1080), 0)
    ImageDraw.Draw(sh).rounded_rectangle([x0 + 10, y0 + 18, x0 + 1530, y0 + 873], 40, fill=120)
    c.paste(tuple(v // 4 for v in bot), (0, 0), sh.filter(ImageFilter.GaussianBlur(18)))
    ImageDraw.Draw(c).rounded_rectangle([x0 - 12, y0 - 12, x0 + 1532, y0 + 867], 46, fill=DARK)
    m = Image.new('L', shot.size, 0); ImageDraw.Draw(m).rounded_rectangle([0, 0, 1519, 854], 34, fill=255)
    c.paste(shot, (x0, y0), m)
    tw = d.textlength(cap, font=F)
    d.text(((1920 - tw) / 2, 44), cap, font=F, fill=(255, 255, 255), stroke_width=10, stroke_fill=DARK)
    c.save(os.path.join(out, name + '.png'))
print("framed", len(SHOTS))
