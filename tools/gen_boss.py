#!/usr/bin/env python3
"""Boss sprites (assets/boss.png + boss.json): the Dune Devourer sandworm.

Drawn after the reference art: a brown, ring-plated worm with dorsal spikes, a gaping
maw lined with bone teeth and a glowing orange throat. The head faces right; the game
flips and rolls it along the worm's path. Segments are round so they read from any
camera angle. Replace boss.png with hand-made art of the same layout at any time.
Run:  python3 tools/gen_boss.py
"""
import json
import math
import os
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets')


def C(h, a=255):
    h = h.lstrip('#')
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


OUT = C('#1a0f08')
BROWN = [C('#4a2a12'), C('#643a18'), C('#7e4c20'), C('#9a6228'), C('#b67a34'), C('#d09548'), C('#e6b062')]
MAW = [C('#2a0808'), C('#4a1010'), C('#6e1a16'), C('#922a22')]
TOOTH = [C('#b89e78'), C('#dccbaa'), C('#f4ecd6')]
GLOW = [C('#e04a00'), C('#ff7a00'), C('#ffb000'), C('#ffe070')]
SPIKE = [C('#8a5a28'), C('#b07c3c'), C('#d6a862')]


def hsh(x, y, s=0):
    h = (x * 374761393 + y * 668265263 + s * 1442695041) & 0xffffffff
    h = ((h ^ (h >> 13)) * 1274126177) & 0xffffffff
    return ((h ^ (h >> 16)) & 0xffff) / 65536.0


class Cv:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.im = Image.new('RGBA', (w, h), (0, 0, 0, 0))
        self.p = self.im.load()

    def px(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.p[x, y] = c

    def get(self, x, y):
        if 0 <= x < self.w and 0 <= y < self.h:
            return self.p[x, y]
        return (0, 0, 0, 0)

    def outline(self):
        src = self.im.copy().load()
        for y in range(self.h):
            for x in range(self.w):
                if src[x, y][3] == 0:
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        xx, yy = x + dx, y + dy
                        if 0 <= xx < self.w and 0 <= yy < self.h and src[xx, yy][3] > 0 and src[xx, yy] != OUT:
                            self.p[x, y] = OUT
                            break


def shade(ramp, v, x, y):
    v = max(0.0, min(0.999, v + (0.06 if (x + y) % 2 else -0.06) * 0.5))
    return ramp[int(v * len(ramp))]


def spike(cv, bx, by, h, lean, w=3):
    """A curved dorsal spike rising from (bx, by)."""
    for t in range(h):
        k = t / max(1, h - 1)
        cx = bx + lean * k * k * h * 0.6
        half = max(0.5, w * (1 - k))
        for x in range(int(cx - half), int(cx + half) + 1):
            cv.px(x, by - t, SPIKE[min(2, int((x - cx + half) / (2 * half + 0.01) * 3))])


def plate_ring(cv, cx, cy, r, s, spikes=2, band=True):
    """A round body plate: shaded ball, a darker groove and plate cracks, spikes on top."""
    for n in range(spikes):
        sx = cx - r * 0.45 + n * (r * 0.9 / max(1, spikes - 1)) if spikes > 1 else cx
        spike(cv, int(sx), int(cy - r * 0.8), int(r * 0.55), 0.7, w=max(2, int(r * 0.16)))
    for y in range(int(cy - r) - 1, int(cy + r) + 2):
        for x in range(int(cx - r) - 1, int(cx + r) + 2):
            dx, dy = (x + 0.5 - cx) / r, (y + 0.5 - cy) / r
            d = dx * dx + dy * dy
            if d > 1.0:
                continue
            # light from the upper left, a rim of shadow, scaly noise
            v = 0.62 - dx * 0.22 - dy * 0.3 - d * 0.25 + (hsh(x // 2, y // 2, s) - 0.5) * 0.14
            c = shade(BROWN, v, x, y)
            if band and abs(dx * 0.35 + dy * 0.0 - 0.0) < 0.06 and d < 0.92:
                c = BROWN[1]
            # plate seams
            if abs(dy + dx * 0.3 - 0.35) < 0.07 and d < 0.8:
                c = BROWN[1]
            cv.px(x, y, c)


def head(open_amt):
    """Worm head facing right with the maw open (open_amt 0..1)."""
    W, H = 60, 56
    cv = Cv(W, H)
    cx, cy = 26, 30
    # back spikes along the crown
    for i, (bx, by, hh) in enumerate(((12, 14, 9), (19, 9, 11), (27, 7, 10), (35, 8, 8))):
        spike(cv, bx, by, hh, 0.9, w=3)
    # skull: a large shaded blob, longer towards the jaw
    for y in range(H):
        for x in range(W):
            dx = (x + 0.5 - cx) / 24.0
            dy = (y + 0.5 - cy) / 21.0
            d = dx * dx + dy * dy
            if d > 1.0:
                continue
            v = 0.66 - dx * 0.15 - dy * 0.34 - d * 0.3 + (hsh(x // 2, y // 2, 7) - 0.5) * 0.16
            c = shade(BROWN, v, x, y)
            # brow ridge and cheek plates
            if abs(dy + 0.42 - dx * 0.25) < 0.06 and dx > -0.6:
                c = BROWN[1]
            if abs(dx - 0.05 + dy * 0.2) < 0.05 and dy > 0.1:
                c = BROWN[2]
            cv.px(x, y, c)
    # the maw: an ellipse cut into the right side, deep red with a burning throat
    mx, my = 40, 30
    rx, ry = 15, 9 + 9 * open_amt
    for y in range(H):
        for x in range(W):
            ex = (x + 0.5 - mx) / rx
            ey = (y + 0.5 - my) / ry
            e = ex * ex + ey * ey
            if e > 1.0:
                continue
            c = MAW[min(3, int((1 - e) * 2.2 + (0.6 if ex > 0 else 0)))]
            # throat glow
            gx, gy = (x + 0.5 - (mx - 3)) / (6 + 3 * open_amt), (y + 0.5 - my) / (6 + 3 * open_amt)
            g = gx * gx + gy * gy
            if g < 1.0:
                c = GLOW[min(3, int((1 - g) * 4.2))]
            cv.px(x, y, c)
    # teeth around the rim, pointing inward
    n = 13
    for k in range(n):
        a = -math.pi * 0.95 + k * (1.9 * math.pi) / (n - 1)
        if -0.5 < math.cos(a) < -0.2 and abs(math.sin(a)) < 0.5:
            continue
        ox, oy = mx + math.cos(a) * rx, my + math.sin(a) * ry
        ix, iy = -math.cos(a), -math.sin(a)
        L = 4 + (k % 3)
        for t in range(L):
            w = max(0, int(1.6 * (1 - t / L)))
            for q in range(-w, w + 1):
                px_ = int(ox + ix * t - iy * q)
                py_ = int(oy + iy * t + ix * q)
                cv.px(px_, py_, TOOTH[2 if q < 0 else (1 if q == 0 else 0)])
    # big tusks at the jaw corners
    for (tx, ty, dirx, diry) in ((54, 20, 0.6, -1.0), (54, 41, 0.6, 1.0)):
        for t in range(7):
            for q in range(-1, 2 - t // 4):
                cv.px(int(tx + dirx * t) + q, int(ty + diry * t), TOOTH[1 if q < 1 else 2])
    # small burning eye
    cv.px(22, 22, GLOW[3]); cv.px(23, 22, GLOW[2]); cv.px(22, 23, GLOW[1]); cv.px(23, 23, GLOW[1])
    cv.outline()
    return cv.im


def segment(r, s, spikes=2):
    size = int(r * 2 + 4 + r * 0.6)
    cv = Cv(size, size)
    plate_ring(cv, size / 2, size / 2 + r * 0.25, r, s, spikes)
    cv.outline()
    return cv.im


def tail():
    W, H = 36, 30
    cv = Cv(W, H)
    # tapering, curled tip pointing left
    for y in range(H):
        for x in range(W):
            t = x / W
            cy = 17 - math.sin(t * math.pi * 0.9) * 2
            half = 2 + t * 9
            if abs(y + 0.5 - cy) > half:
                continue
            v = 0.62 - (y - cy) / (half + 0.01) * 0.3 + (hsh(x // 2, y // 2, 3) - 0.5) * 0.15
            c = shade(BROWN, v, x, y)
            if (x % 7) == 0:
                c = BROWN[1]
            cv.px(x, y, c)
    spike(cv, 20, 9, 6, 0.7, w=2)
    spike(cv, 29, 7, 6, 0.7, w=2)
    cv.outline()
    return cv.im


def mound():
    """Sand mound pushed up over the burrowing worm."""
    W, H = 48, 20
    cv = Cv(W, H)
    sand = [C('#b98d5a'), C('#cfa66c'), C('#e0bd82'), C('#ecd29a'), C('#f5e2b3')]
    for y in range(H):
        for x in range(W):
            dx = (x + 0.5 - W / 2) / (W / 2)
            top = H - (1 - dx * dx) * (H - 2)
            if y < top or dx * dx > 1:
                continue
            v = 0.7 - dx * 0.25 - (y - top) / H * 0.5 + (hsh(x, y, 5) - 0.5) * 0.2
            cv.px(x, y, sand[max(0, min(4, int(v * 5)))])
    cv.outline()
    return cv.im


def main():
    sprites = {
        'sandworm_head_open': head(1.0),
        'sandworm_head_closed': head(0.45),
        'sandworm_segment': segment(15, 1, 2),
        'sandworm_segment_b': segment(15, 2, 3),
        'sandworm_tail': tail(),
        'sand_mound': mound(),
    }
    # Your own art wins: drop sandworm_head_open.png, sandworm_segment.png, sandworm_tail.png
    # or sand_mound.png (transparent PNGs, head facing right) into assets/sandworm/ and rerun.
    own = os.path.join(ROOT, 'sandworm')
    for k in list(sprites):
        f = os.path.join(own, k + '.png')
        if os.path.exists(f):
            sprites[k] = Image.open(f).convert('RGBA')
            print('using your', k + '.png')
    if os.path.exists(os.path.join(own, 'sandworm_segment.png')) and not os.path.exists(os.path.join(own, 'sandworm_segment_b.png')):
        sprites['sandworm_segment_b'] = sprites['sandworm_segment']
    if os.path.exists(os.path.join(own, 'sandworm_head_open.png')) and not os.path.exists(os.path.join(own, 'sandworm_head_closed.png')):
        sprites['sandworm_head_closed'] = sprites['sandworm_head_open']
    W = 256
    while True:
        x, y, row_h = 2, 2, 0
        for im in sprites.values():
            if x + im.width + 2 > W:
                x, y, row_h = 2, y + row_h + 2, 0
            x += im.width + 2
            row_h = max(row_h, im.height)
        if y + row_h + 2 <= W:
            break
        W *= 2
    H = 1
    while H < y + row_h + 2:
        H *= 2
    atlas = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    rects = {}
    x, y, row_h = 2, 2, 0
    for k, im in sprites.items():
        if x + im.width + 2 > W:
            x, y, row_h = 2, y + row_h + 2, 0
        atlas.paste(im, (x, y))
        rects[k] = [x, y, im.width, im.height]
        x += im.width + 2
        row_h = max(row_h, im.height)
    atlas.save(os.path.join(ROOT, 'boss.png'))
    with open(os.path.join(ROOT, 'boss.json'), 'w') as f:
        json.dump({'size': [W, H], 'rects': rects}, f, indent=0)
    print('boss atlas', rects)


if __name__ == '__main__':
    main()
