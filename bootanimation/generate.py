#!/usr/bin/env python3
import os, math
from PIL import Image, ImageDraw, ImageFont, ImageFilter

W, H = 160, 128
FONT = "/usr/share/fonts/TTF/DejaVuSans-Bold.ttf"
OUT = "frames"
os.makedirs(OUT + "/part0", exist_ok=True)
os.makedirs(OUT + "/part1", exist_ok=True)

def font(sz): return ImageFont.truetype(FONT, sz)

def lerp(a, b, t): return a + (b - a) * t
def ease(t): return t * t * (3 - 2 * t)  # smoothstep

def bg():
    im = Image.new("RGB", (W, H))
    top = (8, 16, 30); bot = (14, 30, 54)
    px = im.load()
    for y in range(H):
        t = y / (H - 1)
        c = tuple(int(lerp(top[i], bot[i], t)) for i in range(3))
        for x in range(W):
            px[x, y] = c
    return im

def badge(size, alpha=255):
    """Rounded 'N8' badge, blue gradient, returns RGBA image of given size."""
    S = size
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    r = int(S * 0.26)
    # gradient fill via vertical bands
    grad = Image.new("RGB", (S, S))
    gp = grad.load()
    c1 = (58, 140, 246); c2 = (24, 86, 180)
    for y in range(S):
        t = y / (S - 1)
        c = tuple(int(lerp(c1[i], c2[i], t)) for i in range(3))
        for x in range(S):
            gp[x, y] = c
    mask = Image.new("L", (S, S), 0)
    md = ImageDraw.Draw(mask)
    md.rounded_rectangle([0, 0, S - 1, S - 1], radius=r, fill=alpha)
    im.paste(grad, (0, 0), mask)
    # subtle inner highlight
    hd = ImageDraw.Draw(im)
    hd.rounded_rectangle([2, 2, S - 3, S - 3], radius=r - 2, outline=(120, 180, 255, min(alpha, 150)), width=1)
    # N8 text
    f = font(int(S * 0.5))
    txt = "N8"
    bb = hd.textbbox((0, 0), txt, font=f)
    tw, th = bb[2] - bb[0], bb[3] - bb[1]
    hd.text(((S - tw) / 2 - bb[0], (S - th) / 2 - bb[1]), txt, font=f, fill=(255, 255, 255, alpha))
    return im

def draw_waves(im, cx, cy, progress, maxr, intensity=1.0):
    """Concentric transmit arcs emanating upward-ish (full rings), pulsing."""
    d = ImageDraw.Draw(im, "RGBA")
    n = 3
    for k in range(n):
        phase = (progress - k * 0.22) % 1.0
        rr = int(lerp(6, maxr, phase))
        a = int(max(0, (1 - phase)) * 170 * intensity)
        if a <= 0: continue
        col = (46, 196, 182, a)  # teal
        bbox = [cx - rr, cy - rr, cx + rr, cy + rr]
        d.arc(bbox, start=210, end=330, fill=col, width=2)

def compose(badge_scale, badge_alpha, wave_prog, wave_int, text_alpha, poc_alpha):
    im = bg().convert("RGBA")
    cx, cy = W // 2, 54
    # waves behind badge
    if wave_int > 0:
        draw_waves(im, cx, 40, wave_prog, 60, wave_int)
    # badge
    S = int(46 * badge_scale)
    if S >= 6 and badge_alpha > 0:
        b = badge(S, 255)
        if badge_alpha < 255:
            a = b.split()[3].point(lambda v: int(v * badge_alpha / 255))
            b.putalpha(a)
        im.alpha_composite(b, (cx - S // 2, cy - S // 2))
    d = ImageDraw.Draw(im, "RGBA")
    # Title "N8-PoC"
    if text_alpha > 0:
        f = font(22)
        txt = "N8-PoC"
        bb = d.textbbox((0, 0), txt, font=f)
        tw = bb[2] - bb[0]
        d.text(((W - tw) / 2 - bb[0], 86), txt, font=f, fill=(255, 255, 255, text_alpha))
    # subtitle
    if poc_alpha > 0:
        f2 = font(11)
        sub = "Die N8schicht"
        bb = d.textbbox((0, 0), sub, font=f2)
        tw = bb[2] - bb[0]
        d.text(((W - tw) / 2 - bb[0], 110), sub, font=f2, fill=(150, 200, 235, poc_alpha))
    return im.convert("RGB")

# ---- part0: intro (play once) ----
# Ends exactly where part1 begins (wp=0, bs=1, full alphas) for a seamless hand-off.
N0 = 24
for i in range(N0):
    t = i / (N0 - 1)
    bs = lerp(0.2, 1.0, ease(min(1, t * 1.6)))
    ba = int(lerp(0, 255, ease(min(1, t * 1.6))))
    ta = int(lerp(0, 255, ease(max(0, (t - 0.35) / 0.5))))
    pa = int(lerp(0, 255, ease(max(0, (t - 0.55) / 0.45))))
    wp = t % 1.0                 # one wave cycle, ends at 0.0 == part1 start
    wi = ease(min(1, t * 2))
    compose(bs, ba, wp, wi, ta, pa).save(f"{OUT}/part0/{i:05d}.png")

# ---- part1: seamless loop ----
# All driving functions are periodic over t in [0,1): frame[N1-1] -> frame[0]
# continues with no jump, so the bootloader loops it with no visible "restart".
N1 = 36
for i in range(N1):
    t = i / N1                   # 0 .. (N1-1)/N1  (never reaches 1.0 -> no dup frame)
    wp = t                       # radio waves flow continuously, wraps cleanly
    bs = 1.0 + 0.03 * math.sin(t * 2 * math.pi)   # breathing, periodic
    compose(bs, 255, wp, 1.0, 255, 255).save(f"{OUT}/part1/{i:05d}.png")

print("frames:", len(os.listdir(OUT + '/part0')), "+", len(os.listdir(OUT + '/part1')))
