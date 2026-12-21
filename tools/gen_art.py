#!/usr/bin/env python3
"""Generates the game's placeholder pixel art into ../assets.

Every PNG here can be replaced by hand-made or generated art of the same size.
Sprite rectangles are written to <atlas>.json so the game finds frames by name.
Run:  python3 tools/gen_art.py
"""
import json
import math
import os
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets')
CLEAR = (0, 0, 0, 0)


def C(h, a=255):
    h = h.lstrip('#')
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


def ramp(*hs):
    return [C(h) for h in hs]


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(4))


def mul(c, f):
    return (max(0, min(255, int(c[0] * f))), max(0, min(255, int(c[1] * f))), max(0, min(255, int(c[2] * f))), c[3])


BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]


def dith(x, y):
    return (BAYER[y & 3][x & 3] + 0.5) / 16.0


def hsh(i, j, s=0):
    v = (i * 374761393 + j * 668265263 + s * 1442695041) & 0xffffffff
    v = ((v ^ (v >> 13)) * 1274126177) & 0xffffffff
    return ((v ^ (v >> 16)) & 0xffff) / 65535.0


def vnoise(x, y, cell, period, s):
    n = max(1, period // cell)
    gx, gy = x / cell, y / cell
    x0, y0 = math.floor(gx), math.floor(gy)
    fx, fy = gx - x0, gy - y0
    sx, sy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)

    def h(i, j):
        return hsh(i % n, j % n, s)
    a = h(x0, y0) + (h(x0 + 1, y0) - h(x0, y0)) * sx
    b = h(x0, y0 + 1) + (h(x0 + 1, y0 + 1) - h(x0, y0 + 1)) * sx
    return a + (b - a) * sy


def fbm(x, y, period, s, cells=(16, 8, 4), weights=(0.55, 0.3, 0.15)):
    return sum(vnoise(x, y, c, period, s + k * 7) * w for k, (c, w) in enumerate(zip(cells, weights)))


def pick(rmp, v, x, y, spread=1.0):
    k = v * len(rmp) + (dith(x, y) - 0.5) * spread
    return rmp[max(0, min(len(rmp) - 1, int(k)))]


class Cv:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.im = Image.new('RGBA', (w, h), CLEAR)
        self.p = self.im.load()

    def px(self, x, y, c):
        x, y = int(x), int(y)
        if c and 0 <= x < self.w and 0 <= y < self.h:
            if c[3] == 255 or self.p[x, y][3] == 0:
                self.p[x, y] = c
            else:
                a = c[3] / 255
                o = self.p[x, y]
                self.p[x, y] = (int(o[0] + (c[0] - o[0]) * a), int(o[1] + (c[1] - o[1]) * a), int(o[2] + (c[2] - o[2]) * a), max(o[3], c[3]))

    def get(self, x, y):
        if 0 <= x < self.w and 0 <= y < self.h:
            return self.p[x, y]
        return CLEAR

    def rect(self, x, y, w, h, c):
        for yy in range(int(y), int(y + h)):
            for xx in range(int(x), int(x + w)):
                self.px(xx, yy, c)

    def line(self, x0, y0, x1, y1, c):
        n = int(max(abs(x1 - x0), abs(y1 - y0))) + 1
        for i in range(n + 1):
            t = i / max(1, n)
            self.px(round(x0 + (x1 - x0) * t), round(y0 + (y1 - y0) * t), c)

    def ellipse(self, cx, cy, rx, ry, c):
        for y in range(int(cy - ry - 1), int(cy + ry + 2)):
            for x in range(int(cx - rx - 1), int(cx + rx + 2)):
                if ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1:
                    self.px(x, y, c)

    def blob(self, cx, cy, rx, ry, rmp, s=0, tex=0.35, light=(-0.55, -0.75, 0.6)):
        """Sphere-lit dithered blob."""
        lx, ly, lz = light
        ln = math.sqrt(lx * lx + ly * ly + lz * lz)
        lx, ly, lz = lx / ln, ly / ln, lz / ln
        for y in range(int(cy - ry - 1), int(cy + ry + 2)):
            for x in range(int(cx - rx - 1), int(cx + rx + 2)):
                nx = (x + 0.5 - cx) / rx
                ny = (y + 0.5 - cy) / ry
                d = nx * nx + ny * ny
                if d > 1:
                    continue
                nz = math.sqrt(1 - d)
                l = max(0, nx * lx + ny * ly + nz * lz)
                v = 0.15 + 0.85 * l + (vnoise(x, y, 3, 1 << 20, s) - 0.5) * tex
                self.px(x, y, pick(rmp, max(0, min(0.999, v)), x, y))

    def outline(self, col=None, factor=0.35):
        src = [[self.p[x, y] for x in range(self.w)] for y in range(self.h)]
        for y in range(self.h):
            for x in range(self.w):
                if src[y][x][3] > 0:
                    continue
                best = None
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    xx, yy = x + dx, y + dy
                    if 0 <= xx < self.w and 0 <= yy < self.h and src[yy][xx][3] > 0:
                        best = src[yy][xx]
                        break
                if best:
                    self.p[x, y] = col if col else mul(best, factor)[:3] + (255,)

    def flip(self):
        self.im = self.im.transpose(Image.FLIP_LEFT_RIGHT)
        self.p = self.im.load()
        return self


class Atlas:
    """Shelf packer: add named canvases, save PNG + JSON rects."""

    def __init__(self, w, h, pad=2):
        self.W, self.H, self.pad = w, h, pad
        self.im = Image.new('RGBA', (w, h), CLEAR)
        self.x = self.y = self.row = pad
        self.row = 0
        self.rects = {}

    def add(self, name, cv):
        w, h = cv.w, cv.h
        if self.x + w + self.pad > self.W:
            self.x = self.pad
            self.y += self.row + self.pad
            self.row = 0
        if self.y + h + self.pad > self.H:
            raise RuntimeError('atlas full at ' + name)
        self.im.paste(cv.im, (self.x, self.y))
        self.rects[name] = [self.x, self.y, w, h]
        self.x += w + self.pad
        self.row = max(self.row, h)

    def save(self, name):
        self.im.save(os.path.join(ROOT, name + '.png'))
        with open(os.path.join(ROOT, name + '.json'), 'w') as f:
            json.dump({'size': [self.W, self.H], 'rects': self.rects}, f, indent=0)


# ---------------------------------------------------------------- palettes
GRASS = ramp('#1f5131', '#2d6b36', '#3f8a3c', '#59a646', '#7cc257')
FOREST = ramp('#173d2a', '#22512f', '#2f6835', '#3f7f3b', '#5a9844')
SAND = ramp('#b98d5a', '#cfa66c', '#e0bd82', '#ecd29a', '#f5e2b3')
DESERT = ramp('#b36d3c', '#c98446', '#db9c58', '#e8b56e', '#f2cb8a')
DIRT = ramp('#4e3424', '#654330', '#7c553b', '#946a48', '#ab8158')
SNOW = ramp('#9fb3cf', '#bccbe0', '#d7e2ef', '#ebf1f8', '#ffffff')
STONE = ramp('#3d3f4c', '#525564', '#6a6e7d', '#858a98', '#a3a8b4')
ASH = ramp('#272326', '#353034', '#433c40', '#544b4e', '#685d5d')
SWAMP = ramp('#25331f', '#33452a', '#435733', '#566b3d', '#6c7f47')
ICE = ramp('#5f93bf', '#77aed6', '#93c6e6', '#b3dcf2', '#dbf1fb')
WOOD = ramp('#3e2716', '#573722', '#71492c', '#8c5d38', '#a87448')
LEAF = ramp('#163f26', '#22592f', '#2f7536', '#45923d', '#68ae4b', '#93cb63')
LEAF_DARK = ramp('#0f2f22', '#17442b', '#205a31', '#2f7238', '#468c41', '#62a64e')
BIRCH = ramp('#3a5d22', '#4f7c2a', '#679a34', '#86b742', '#a8cf5c', '#c8e27a')
AUTUMN = ramp('#5a1f14', '#80301a', '#a8461f', '#cc6626', '#e48a35', '#f4b452')
PINE = ramp('#0d2a24', '#143a2f', '#1d4d39', '#2a6343', '#3b7a4c')
STEEL = ramp('#15161d', '#22242f', '#333744', '#4b5163', '#6b7387', '#98a1b5')
CRIMSON = ramp('#3a0a10', '#5e1018', '#861a22', '#b0262c', '#d83c3a', '#f06a5a')
GOLD = ramp('#5e3c12', '#8a5a18', '#b8801f', '#dca832', '#f4d25a', '#fff0a0')
BONE = ramp('#6d6553', '#968c74', '#bdb398', '#ddd4b8', '#f4eedb')

os.makedirs(os.path.join(ROOT, 'build'), exist_ok=True)


# ---------------------------------------------------------------- terrain (64x64 seamless cells, 8 per row)
def terrain_cell(kind):
    P = 64
    cv = Cv(P, P)
    s = sum(ord(ch) * (i + 1) for i, ch in enumerate(kind))

    def base(rmp, cells=(16, 8, 4), spread=1.0, bias=0.0):
        for y in range(P):
            for x in range(P):
                v = fbm(x, y, P, s, cells) + bias
                cv.p[x, y] = pick(rmp, max(0, min(0.999, v)), x, y, spread)

    if kind in ('grass', 'forest', 'swamp'):
        rmp = {'grass': GRASS, 'forest': FOREST, 'swamp': SWAMP}[kind]
        base(rmp, bias=-0.05)
        for k in range(140 if kind != 'swamp' else 90):  # blades
            x, y = int(hsh(k, 1, s) * P), int(hsh(k, 2, s) * P)
            hgt = 2 + int(hsh(k, 3, s) * 2)
            col = rmp[4] if hsh(k, 4, s) > 0.4 else rmp[3]
            for t in range(hgt):
                cv.p[x % P, (y - t) % P] = col
            cv.p[x % P, (y + 1) % P] = rmp[0]
        if kind == 'grass':
            for k in range(7):
                x, y = int(hsh(k, 9, s) * P), int(hsh(k, 10, s) * P)
                c = [C('#f4f1e6'), C('#f2d24b'), C('#e8708a'), C('#9cc4ff')][k % 4]
                for dx, dy in ((0, 0), (1, 0), (0, 1), (-1, 0), (0, -1)):
                    cv.p[(x + dx) % P, (y + dy) % P] = c if (dx or dy) else C('#f6c64a')
        if kind == 'swamp':
            for y in range(P):
                for x in range(P):
                    if fbm(x, y, P, s + 99, (16, 8)) > 0.62:
                        cv.p[x, y] = pick(ramp('#1d2a22', '#24362c', '#2d4436', '#3d5a47'), fbm(x, y, P, s + 3, (8, 4)), x, y)
    elif kind in ('sand', 'desert', 'wetsand'):
        rmp = SAND if kind != 'desert' else DESERT
        if kind == 'wetsand':
            rmp = [mul(c, 0.78) for c in SAND]
        for y in range(P):
            for x in range(P):
                v = fbm(x, y, P, s, (16, 8)) * 0.6 + 0.4 * (0.5 + 0.5 * math.sin((y + vnoise(x, y, 16, P, s) * 10) * (2 * math.pi / 8)))
                cv.p[x, y] = pick(rmp, min(0.999, v * 0.9 + 0.05), x, y)
        for k in range(30):
            x, y = int(hsh(k, 5, s) * P), int(hsh(k, 6, s) * P)
            cv.p[x, y] = rmp[0] if k % 2 else rmp[4]
    elif kind == 'dirt' or kind == 'path':
        base(DIRT if kind == 'dirt' else ramp('#6b4a32', '#85603f', '#9c754e', '#b38a5d', '#c7a070'), (16, 8, 4))
        for k in range(26):
            x, y = int(hsh(k, 5, s) * P), int(hsh(k, 6, s) * P)
            r = STONE
            cv.p[x, y] = r[3]
            cv.p[(x + 1) % P, y] = r[2]
            cv.p[x, (y + 1) % P] = r[1]
    elif kind == 'snow':
        base(SNOW, (32, 16, 8), 0.8, 0.1)
        for k in range(20):
            x, y = int(hsh(k, 5, s) * P), int(hsh(k, 6, s) * P)
            cv.p[x, y] = C('#ffffff')
    elif kind == 'ice':
        base(ICE, (32, 16, 8), 0.6)
        for k in range(6):
            x, y = hsh(k, 1, s) * P, hsh(k, 2, s) * P
            a = hsh(k, 3, s) * 6.28
            for t in range(14):
                x += math.cos(a)
                y += math.sin(a)
                a += (hsh(k, t, s) - 0.5) * 1.2
                cv.p[int(x) % P, int(y) % P] = C('#eaf8ff')
    elif kind == 'stone' or kind == 'rocktop':
        base(STONE if kind == 'stone' else ramp('#3c3b44', '#4f4d57', '#64616b', '#7a7680', '#94909a', '#b2aeb6'), (32, 8, 4), 1.4)
        if kind == 'rocktop':
            for y in range(P):
                for x in range(P):
                    if fbm(x, y, P, s + 40, (16, 8)) > 0.6:
                        cv.p[x, y] = pick(ramp('#3d5a34', '#4f6e3c', '#628346'), fbm(x, y, P, s + 41, (8, 4)), x, y)
        for k in range(8):
            x, y = hsh(k, 1, s) * P, hsh(k, 2, s) * P
            a = hsh(k, 3, s) * 6.28
            for t in range(9):
                x += math.cos(a)
                y += math.sin(a)
                cv.p[int(x) % P, int(y) % P] = STONE[0]
    elif kind == 'ash':
        base(ASH, (16, 8, 4))
        for k in range(18):
            x, y = int(hsh(k, 5, s) * P), int(hsh(k, 6, s) * P)
            cv.p[x, y] = C('#e0582a') if k % 3 == 0 else C('#7a6a62')
    elif kind == 'cobble':
        pts = [(hsh(k, 1, s) * P, hsh(k, 2, s) * P) for k in range(24)]
        for y in range(P):
            for x in range(P):
                d1 = d2 = 1e9
                best = 0
                for k, (px, py) in enumerate(pts):
                    dx = min(abs(x - px), P - abs(x - px))
                    dy = min(abs(y - py), P - abs(y - py))
                    d = dx * dx + dy * dy
                    if d < d1:
                        d2, d1, best = d1, d, k
                    elif d < d2:
                        d2 = d
                edge = math.sqrt(d2) - math.sqrt(d1)
                if edge < 1.3:
                    cv.p[x, y] = C('#4a4a52')
                else:
                    v = 0.35 + hsh(best, 7, s) * 0.4 + (1 if y < pts[best][1] else -1) * 0.08
                    cv.p[x, y] = pick(ramp('#6e6c72', '#86848a', '#9d9ba0', '#b4b1b3', '#c9c6c4'), min(0.99, v), x, y)
    elif kind == 'planks':
        for y in range(P):
            board = y // 8
            off = int(hsh(board, 1, s) * 40)
            for x in range(P):
                v = 0.45 + hsh(board, 2, s) * 0.25 + (vnoise(x * 0.25, y * 2, 4, P, s) - 0.5) * 0.3
                if y % 8 == 7:
                    c = WOOD[0]
                elif (x + off) % 32 == 0:
                    c = WOOD[1]
                else:
                    c = pick(WOOD, min(0.99, v), x, y)
                cv.p[x, y] = c
            if y % 8 == 3:
                for x in range(P):
                    if (x + off) % 32 in (3, 28):
                        cv.p[x, y] = C('#2a1d14')
    elif kind == 'farmland':
        for y in range(P):
            for x in range(P):
                ridge = 0.5 + 0.5 * math.cos(y * 2 * math.pi / 8)
                v = ridge * 0.6 + fbm(x, y, P, s) * 0.4
                cv.p[x, y] = pick(ramp('#3d2618', '#52331f', '#6b4429', '#845634'), min(0.99, v), x, y)
    elif kind == 'lavabed':
        base(ramp('#1a0f0d', '#2a1612', '#3b1d15'), (16, 8))
    elif kind == 'deepbed':
        base(ramp('#1d3a45', '#24485a', '#2c566a'), (16, 8))
    elif kind == 'shallowbed':
        base([mul(c, 0.8) for c in SAND], (16, 8))
    elif kind in ('cliff', 'dirtside', 'snowside', 'sandside'):
        for y in range(P):
            for x in range(P):
                if kind == 'cliff':
                    v = fbm(x, y * 0.5, P, s, (16, 8, 4)) * 0.7 + (0.3 if (y // 6 + int(hsh(x // 8, y // 6, s) * 2)) % 2 else 0.1)
                    c = pick(ramp('#2e2d34', '#3f3e46', '#55545c', '#6d6c73', '#86858b'), min(0.99, v), x, y)
                elif kind == 'dirtside':
                    v = fbm(x, y, P, s, (16, 8, 4)) - y / P * 0.3
                    c = pick(DIRT, max(0, min(0.99, v + 0.15)), x, y)
                elif kind == 'sandside':
                    v = fbm(x, y, P, s, (16, 8, 4)) - y / P * 0.3
                    c = pick([mul(cc, 0.85) for cc in SAND], max(0, min(0.99, v + 0.2)), x, y)
                else:
                    v = fbm(x, y, P, s, (16, 8, 4)) - y / P * 0.25
                    c = pick(ramp('#6f7f98', '#8a9ab3', '#a7b7cc', '#c4d1e1'), max(0, min(0.99, v + 0.2)), x, y)
                cv.p[x, y] = c
    return cv


TERRAINS = ['deepbed', 'shallowbed', 'sand', 'grass', 'forest', 'path', 'snow', 'desert',
            'swamp', 'ash', 'rocktop', 'ice', 'cobble', 'planks', 'lavabed', 'farmland',
            'cliff', 'dirtside', 'snowside', 'sandside', 'wetsand', 'dirt', 'stone']


def gen_tiles():
    im = Image.new('RGBA', (512, 256), CLEAR)
    for i, k in enumerate(TERRAINS):
        cv = terrain_cell(k)
        im.paste(cv.im, ((i % 8) * 64, (i // 8) * 64))
    im.save(os.path.join(ROOT, 'tiles.png'))
    with open(os.path.join(ROOT, 'tiles.json'), 'w') as f:
        json.dump({'cell': 64, 'cols': 8, 'names': TERRAINS}, f)


# ---------------------------------------------------------------- world objects
def tree_round(leaf, s, w=44, h=60, apples=False):
    cv = Cv(w, h)
    tx = w // 2
    # trunk + roots
    for y in range(h - 22, h):
        half = 3 if y < h - 4 else 4 + (y - (h - 4))
        for x in range(tx - half, tx + half):
            v = 0.3 + (x - tx + half) / (2 * half) * 0.5 + (vnoise(x, y * 0.3, 2, 1 << 16, s) - 0.5) * 0.3
            cv.px(x, y, pick(WOOD, min(0.99, max(0, 1 - v)), x, y))
    cy = h - 34
    clumps = [(0, -4, 17, 15), (-10, 2, 11, 10), (10, 2, 11, 10), (-5, -14, 10, 9), (7, -12, 10, 9), (0, 8, 13, 8)]
    for k, (dx, dy, rx, ry) in enumerate(clumps):
        cv.blob(tx + dx + (hsh(k, 1, s) - 0.5) * 3, cy + dy + (hsh(k, 2, s) - 0.5) * 3, rx, ry, leaf, s + k)
    # leaf texture flecks
    for k in range(60):
        x, y = int(hsh(k, 3, s) * w), int(hsh(k, 4, s) * (h - 20))
        if cv.get(x, y)[3] and cv.get(x, y - 2)[3]:
            cv.px(x, y, leaf[-1] if y < cy else leaf[1])
    if apples:
        for k in range(9):
            x, y = int(tx - 14 + hsh(k, 5, s) * 28), int(cy - 12 + hsh(k, 6, s) * 22)
            if cv.get(x, y)[3]:
                cv.rect(x, y, 2, 2, C('#d8262c'))
                cv.px(x, y, C('#ff7a6a'))
    cv.outline()
    return cv


def tree_pine(s, snow=False, w=34, h=66):
    cv = Cv(w, h)
    tx = w // 2
    cv.rect(tx - 2, h - 10, 4, 10, WOOD[1])
    cv.rect(tx - 2, h - 10, 1, 10, WOOD[3])
    tiers = 5
    for t in range(tiers):
        top = 4 + t * 10
        bot = top + 16
        for y in range(top, bot):
            f = (y - top) / 16
            half = int(2 + f * (5 + t * 2.6))
            for x in range(tx - half, tx + half + 1):
                side = (x - tx) / max(1, half)
                v = 0.55 - side * 0.35 - f * 0.25 + (vnoise(x, y, 3, 1 << 16, s + t) - 0.5) * 0.3
                c = pick(PINE, max(0, min(0.99, v)), x, y)
                if snow and (y - top) < 3 + (x * 7 + t) % 3 and f < 0.6:
                    c = pick(SNOW, 0.6 + 0.3 * (side < 0), x, y)
                cv.px(x, y, c)
            if snow and y == bot - 1:
                for x in range(tx - half, tx + half + 1):
                    if (x + t) % 3:
                        cv.px(x, y, SNOW[2])
    cv.outline()
    return cv


def palm(s):
    cv = Cv(48, 62)
    x, y = 26.0, 61.0
    for t in range(40):
        x += math.sin(t * 0.07) * 0.35 - 0.18
        y -= 1
        for dx in range(-2, 3):
            c = WOOD[3] if dx < 0 else WOOD[2]
            if (t % 4) == 0:
                c = WOOD[1]
            cv.px(x + dx, y, c)
    top = (int(x), int(y))
    for k, a in enumerate([-2.6, -2.0, -1.3, -0.6, 0.0, 0.4, -3.1]):
        for t in range(22):
            fx = top[0] + math.cos(a) * t
            fy = top[1] + math.sin(a) * t * 0.55 + (t * t) * 0.025
            for w in range(-1, 2):
                cv.px(fx, fy + w, LEAF[3 + (w < 0)] if t % 3 else LEAF[2])
            if t % 2 and t > 3:
                cv.px(fx, fy + 2, LEAF[1])
    cv.ellipse(top[0] - 1, top[1] + 3, 2, 2, C('#6b4a24'))
    cv.ellipse(top[0] + 3, top[1] + 3, 2, 2, C('#7d5a2c'))
    cv.outline()
    return cv


def dead_tree(s):
    cv = Cv(40, 54)

    def branch(x, y, a, ln, w):
        for t in range(int(ln)):
            x += math.cos(a)
            y += math.sin(a)
            a += (hsh(int(x), int(y), s) - 0.5) * 0.25
            for k in range(int(w)):
                cv.px(x + k - w // 2, y, ramp('#3e342e', '#564840', '#6e5d52')[min(2, k)])
        if w > 1.2:
            branch(x, y, a - 0.55, ln * 0.65, w - 1)
            branch(x, y, a + 0.5, ln * 0.6, w - 1)
    branch(20, 53, -math.pi / 2, 22, 4)
    cv.outline()
    return cv


def swamp_tree(s):
    cv = tree_round(ramp('#1c2e1c', '#28402a', '#345234', '#46663e', '#5c7c4c', '#77945c'), s, 48, 58)
    for k in range(10):  # hanging moss
        x = 6 + int(hsh(k, 1, s) * 36)
        y0 = 24
        while y0 < 50 and not cv.get(x, y0)[3]:
            y0 += 1
        for t in range(4 + int(hsh(k, 2, s) * 10)):
            if cv.get(x, y0 + t)[3] or y0 + t < 54:
                cv.px(x, y0 + t, C('#7f9a5a') if t % 2 else C('#5e7a44'))
    return cv


def cactus(s):
    cv = Cv(22, 34)
    G = ramp('#1f4a2a', '#2c6534', '#3d813e', '#57a049', '#7ebd5e')

    def col(x0, y0, w, h):
        for y in range(y0, y0 + h):
            for x in range(x0, x0 + w):
                v = 0.2 + (x - x0) / w * 0.0 + (0.6 if (x - x0) in (1, 2) else 0.25)
                if (x - x0) == w - 1:
                    v = 0.05
                cv.px(x, y, pick(G, v, x, y))
        cv.ellipse(x0 + w / 2, y0, w / 2, 2, G[3])
    col(8, 4, 6, 30)
    col(2, 12, 4, 10)
    cv.rect(4, 20, 5, 3, G[2])
    col(16, 9, 4, 9)
    cv.rect(13, 16, 4, 3, G[2])
    cv.rect(10, 2, 2, 2, C('#f07ab0'))
    for k in range(14):
        x, y = int(2 + hsh(k, 1, s) * 18), int(4 + hsh(k, 2, s) * 28)
        if cv.get(x, y)[3]:
            cv.px(x, y, C('#e8e2b8'))
    cv.outline()
    return cv


def rock(rmp, s, w=26, h=20, ore=None):
    cv = Cv(w, h)
    cv.blob(w * 0.42, h * 0.58, w * 0.34, h * 0.36, rmp, s, 0.5)
    cv.blob(w * 0.68, h * 0.68, w * 0.24, h * 0.26, rmp, s + 1, 0.5)
    cv.blob(w * 0.3, h * 0.72, w * 0.2, h * 0.2, rmp, s + 2, 0.5)
    if ore:
        for k in range(9):
            x, y = int(3 + hsh(k, 1, s) * (w - 6)), int(4 + hsh(k, 2, s) * (h - 7))
            if cv.get(x, y)[3] and cv.get(x + 1, y + 1)[3]:
                cv.px(x, y, ore[1])
                cv.px(x + 1, y, ore[0])
                cv.px(x, y + 1, ore[0])
                cv.px(x + 1, y + 1, ore[2])
    cv.outline()
    return cv


def bush(leaf, s, berries=None):
    cv = Cv(26, 20)
    cv.blob(9, 12, 8, 7, leaf, s)
    cv.blob(17, 12, 8, 7, leaf, s + 1)
    cv.blob(13, 8, 8, 6, leaf, s + 2)
    if berries:
        for k in range(10):
            x, y = int(4 + hsh(k, 1, s) * 18), int(4 + hsh(k, 2, s) * 13)
            if cv.get(x, y)[3] and cv.get(x + 1, y + 1)[3]:
                cv.rect(x, y, 2, 2, berries)
                cv.px(x, y, mul(berries, 1.6))
    cv.outline()
    return cv


def tuft(rmp, s, flowers=None):
    cv = Cv(14, 10)
    for k in range(7):
        x = 2 + k * 1.6 + hsh(k, 1, s)
        h = 4 + int(hsh(k, 2, s) * 5)
        lean = (hsh(k, 3, s) - 0.5) * 3
        for t in range(h):
            cv.px(x + lean * t / h, 9 - t, rmp[2 + (t > h // 2)] if t else rmp[1])
    if flowers:
        for k in range(3):
            x, y = 3 + k * 4, 2 + int(hsh(k, 4, s) * 3)
            cv.px(x, y, flowers)
            cv.px(x + 1, y, flowers)
            cv.px(x, y - 1, mul(flowers, 1.2))
    return cv


def reeds(s):
    cv = Cv(14, 20)
    for k in range(5):
        x = 2 + k * 2.4
        h = 12 + int(hsh(k, 1, s) * 7)
        for t in range(h):
            cv.px(x + (t / h) * (k - 2) * 0.6, 19 - t, ramp('#3c5a2c', '#58783a', '#7a9a4c')[1 + (t % 5 == 0)])
        if k % 2 == 0:
            cv.rect(x + (k - 2) * 0.6 - 1, 19 - h, 2, 4, C('#6b4024'))
    cv.outline()
    return cv


def mushroom(s):
    cv = Cv(14, 12)
    for k, (x, y, r) in enumerate([(4, 7, 3), (9, 5, 4)]):
        cv.rect(x - 1, y, 2, 12 - y, C('#efe6d2'))
        cv.blob(x, y, r, r * 0.7, ramp('#6e1414', '#9e1f1f', '#cc3030', '#e85050'), s + k)
        cv.px(x - 1, y - 1, C('#ffffff'))
        cv.px(x + 1, y, C('#ffffff'))
    cv.outline()
    return cv


def wheat():
    cv = Cv(16, 18)
    for k in range(6):
        x = 1 + k * 2.6
        for t in range(14):
            cv.px(x + (k - 3) * t * 0.04, 17 - t, C('#9a8a3a') if t < 9 else C('#e3c25a'))
        cv.rect(x + (k - 3) * 0.5 - 1, 2, 2, 5, C('#f0d070'))
    return cv


def station(kind):
    if kind == 'workbench':
        cv = Cv(26, 20)
        cv.rect(1, 6, 24, 5, WOOD[3])
        cv.rect(1, 6, 24, 1, WOOD[4])
        cv.rect(1, 10, 24, 1, WOOD[1])
        cv.rect(3, 11, 3, 9, WOOD[1])
        cv.rect(20, 11, 3, 9, WOOD[1])
        cv.rect(6, 15, 14, 2, WOOD[2])
        cv.rect(15, 2, 7, 4, STONE[3])  # vice
        cv.rect(4, 4, 8, 2, C('#a0a6b0'))  # saw
        cv.rect(4, 3, 3, 1, WOOD[2])
    elif kind == 'anvil':
        cv = Cv(24, 16)
        cv.rect(2, 3, 20, 5, STEEL[3])
        cv.rect(2, 3, 20, 1, STEEL[5])
        cv.rect(0, 4, 3, 3, STEEL[3])
        cv.rect(8, 8, 8, 4, STEEL[2])
        cv.rect(5, 12, 14, 4, STEEL[1])
    elif kind == 'furnace':
        cv = Cv(24, 26)
        for y in range(2, 26):
            for x in range(1, 23):
                b = ((x + (4 if (y // 4) % 2 else 0)) // 8 + y // 4)
                c = STONE[1 + int(hsh(b, 1) * 3)]
                if y % 4 == 0 or (x + (4 if (y // 4) % 2 else 0)) % 8 == 0:
                    c = STONE[0]
                cv.px(x, y, c)
        cv.ellipse(12, 17, 6, 5, C('#2a1410'))
        cv.ellipse(12, 19, 4, 3, C('#ff8a2a'))
        cv.ellipse(12, 20, 2, 2, C('#ffe27a'))
        cv.rect(9, 0, 6, 3, STONE[2])
    elif kind in ('chest', 'chest_open'):
        cv = Cv(20, 16)
        cv.rect(1, 6, 18, 10, WOOD[2])
        cv.rect(1, 6, 18, 2, WOOD[3])
        cv.rect(1, 2 if kind == 'chest' else 0, 18, 5 if kind == 'chest' else 3, WOOD[3])
        cv.rect(1, 6, 18, 1, C('#5a5c66'))
        cv.rect(4, 2, 2, 14, C('#5a5c66'))
        cv.rect(14, 2, 2, 14, C('#5a5c66'))
        cv.rect(9, 7, 2, 3, GOLD[3])
        if kind == 'chest_open':
            cv.rect(3, 4, 14, 2, GOLD[4])
    elif kind == 'campfire':
        cv = Cv(22, 16)
        for k in range(7):
            a = k / 7 * 6.28
            cv.blob(11 + math.cos(a) * 8, 12 + math.sin(a) * 3, 2.4, 2, STONE, k)
        cv.line(4, 13, 17, 9, WOOD[1])
        cv.line(4, 9, 17, 13, WOOD[2])
    elif kind == 'torch':
        cv = Cv(8, 22)
        cv.rect(3, 8, 2, 14, WOOD[2])
        cv.rect(2, 6, 4, 3, C('#4a3a2a'))
    elif kind == 'flame':
        cv = Cv(10, 14)
        for y in range(14):
            for x in range(10):
                d = ((x - 5) / (4 - y * 0.22 + 0.5)) ** 2 + ((y - 9) / 6) ** 2
                if d < 1:
                    cv.px(x, y, lerp(C('#fff2a0'), C('#ff4a14'), min(1, d * 1.4)))
    cv.outline()
    return cv


def gen_objects():
    at = Atlas(512, 512)
    for v in range(3):
        at.add('oak_%d' % v, tree_round(LEAF, 10 + v))
        at.add('forestoak_%d' % v, tree_round(LEAF_DARK, 20 + v, 48, 64))
        at.add('pine_%d' % v, tree_pine(30 + v))
        at.add('snowpine_%d' % v, tree_pine(40 + v, True))
    for v in range(2):
        at.add('birch_%d' % v, tree_round(BIRCH, 50 + v, 40, 58))
        at.add('autumn_%d' % v, tree_round(AUTUMN, 60 + v, 44, 60))
        at.add('apple_%d' % v, tree_round(LEAF, 70 + v, 44, 58, True))
        at.add('palm_%d' % v, palm(80 + v))
        at.add('dead_%d' % v, dead_tree(90 + v))
        at.add('swamptree_%d' % v, swamp_tree(100 + v))
        at.add('cactus_%d' % v, cactus(110 + v))
        at.add('rock_%d' % v, rock(STONE, 120 + v))
        at.add('sandrock_%d' % v, rock(ramp('#7a4a2a', '#9c6236', '#bb7c44', '#d69a5a', '#e8b878'), 130 + v))
        at.add('snowrock_%d' % v, rock(ramp('#5c6a80', '#7a889e', '#a2b2c6', '#d0dcea', '#f4f8ff'), 140 + v))
        at.add('obsidian_%d' % v, rock(ramp('#120c18', '#22162e', '#3a2650', '#5a3c78', '#8a64b0'), 150 + v))
    at.add('copperrock', rock(STONE, 160, ore=[C('#a8532a'), C('#e0884a'), C('#7a3818')]))
    at.add('ironrock', rock(STONE, 161, ore=[C('#8c7a6e'), C('#d8c8bc'), C('#5c4c44')]))
    at.add('goldrock', rock(STONE, 162, ore=[C('#c8961e'), C('#ffe066'), C('#8a6010')]))
    at.add('bush', bush(LEAF, 170))
    at.add('berrybush', bush(LEAF, 171, C('#4a5ad0')))
    at.add('berrybush_empty', bush(LEAF, 171))
    at.add('tuft', tuft(GRASS, 180))
    at.add('flowers', tuft(GRASS, 181, C('#f3d24a')))
    at.add('flowers2', tuft(GRASS, 182, C('#e8708a')))
    at.add('snowtuft', tuft(ramp('#5a6a5a', '#7a8a7a', '#a8b8b0', '#c8d8d0'), 183))
    at.add('drybush', tuft(ramp('#5a3a1a', '#7a5226', '#9a6c34', '#b88a48'), 184))
    at.add('reeds', reeds(185))
    at.add('mushroom', mushroom(186))
    at.add('wheat', wheat())
    for k in ('workbench', 'anvil', 'furnace', 'chest', 'chest_open', 'campfire', 'torch', 'flame'):
        at.add(k, station(k))
    at.save('objects')


# ---------------------------------------------------------------- characters
def knight_frame(view, frame, mounted=False):
    """24x32 chibi Blood Knight: oversized horned helm, small armoured body, stubby legs.
    view: down | up | side (faces right)."""
    cv = Cv(24, 32)
    walk = frame > 0
    oy = 1 if frame in (2, 4) else 0
    lg = {0: [0, 0], 1: [-2, 1], 2: [0, 0], 3: [1, -2], 4: [0, 0]}[frame if walk else 0]
    S, R = STEEL, CRIMSON
    # cape behind the body
    if view == 'down':
        for y in range(18, 29):
            w = 5 + (y - 18) // 3
            for x in range(12 - w, 12 + w):
                cv.px(x, y + oy, R[1] if abs(x - 12) > w - 2 else R[0])
    elif view == 'side':
        sway = [0, 1, 2, 1, 2][frame]
        for y in range(18, 29):
            f = (y - 18) / 11
            for x in range(int(6 - f * (2 + sway)), 11):
                cv.px(x, y + oy, R[2] if x < 8 else R[1])
    # stubby legs
    if not mounted:
        if view == 'side':
            for k, (lx, d) in enumerate(((10, lg[0]), (13, lg[1]))):
                cv.rect(lx + d, 27, 3, 3, S[2 if k else 1])
                cv.rect(lx + d, 30, 4, 2, S[0])
        else:
            for k, x in enumerate((8, 13)):
                l = lg[k]
                cv.rect(x, 27 + oy, 3, 3 + min(0, l), S[2 if k == 0 else 3])
                cv.rect(x - (k == 0), 30 + min(0, l), 4, 2, S[0])
    # small round body
    for y in range(18, 28):
        for x in range(7, 17):
            nx = (x + 0.5 - 12) / 5.2
            if abs(nx) > 1 - (0.25 if y > 25 else 0):
                continue
            v = 0.6 - nx * 0.3 + (0.12 if y < 21 else 0)
            cv.px(x, y + oy, pick(S, max(0, min(0.99, v)), x, y))
    if view == 'down':
        cv.rect(10, 20 + oy, 4, 6, R[3])
        cv.rect(11, 21 + oy, 2, 3, C('#120e10'))
        cv.rect(7, 25 + oy, 10, 1, GOLD[3])
        arm = [0, 1, 0, -1, 0][frame]
        cv.rect(5, 20 + oy + arm, 3, 5, S[2])
        cv.rect(16, 20 + oy - arm, 3, 5, S[3])
        cv.rect(5, 24 + oy + arm, 3, 2, C('#2a2026'))
        cv.rect(16, 24 + oy - arm, 3, 2, C('#2a2026'))
    elif view == 'side':
        cv.rect(14, 20 + oy, 3, 6, R[3])
        cv.rect(8, 25 + oy, 9, 1, GOLD[3])
        arm = [0, 1, 0, -1, 0][frame]
        cv.rect(11 + arm, 20 + oy, 3, 5, S[3])
        cv.rect(11 + arm, 24 + oy, 3, 2, C('#2a2026'))
    else:
        for y in range(18, 29):
            w = 6 + (y - 18) // 4
            for x in range(12 - w, 12 + w):
                v = 0.5 + 0.25 * math.sin((x - 12) * 0.9) - (y - 18) / 26
                cv.px(x, y + oy, pick(R, max(0, min(0.99, v)), x, y))
    # big helm (the chibi head): ~16px wide, 15px tall
    hx, hy = 4, 4 + oy
    for y in range(hy, hy + 15):
        for x in range(hx, hx + 16):
            nx = (x + 0.5 - (hx + 8)) / 8.2
            ny = (y + 0.5 - (hy + 7.5)) / 7.8
            if nx * nx + ny * ny > 1.0:
                continue
            v = 0.72 - nx * 0.32 - ny * 0.3
            cv.px(x, y, pick(S, max(0, min(0.99, v)), x, y))
    # pauldrons peeking out under the helm
    if view != 'side':
        cv.blob(5, 19 + oy, 2.6, 2.0, S, 5)
        cv.blob(19, 19 + oy, 2.6, 2.0, S, 6)
    # horns
    for k, (bx, dirx) in enumerate(((6, -1), (17, 1))):
        if view == 'side' and k == 0:
            continue
        for t in range(6):
            cv.px(bx + dirx * (t // 2) - (2 if view == 'side' else 0), hy + 2 - t, BONE[max(0, 3 - t // 2)])
            cv.px(bx + 1 + dirx * (t // 2) - (2 if view == 'side' else 0), hy + 2 - t, BONE[max(0, 3 - t // 2)] if t < 3 else None)
    if view == 'down':
        cv.rect(6, hy + 7, 12, 3, C('#141018'))            # visor band
        cv.rect(7, hy + 8, 3, 1, C('#ff3a3a'))             # glowing eyes
        cv.rect(14, hy + 8, 3, 1, C('#ff3a3a'))
        cv.px(8, hy + 8, C('#ffd0b0'))
        cv.px(15, hy + 8, C('#ffd0b0'))
        cv.rect(11, hy + 2, 2, 5, S[4])
        cv.rect(5, hy + 12, 14, 1, GOLD[2])
    elif view == 'side':
        cv.rect(13, hy + 7, 7, 3, C('#141018'))
        cv.rect(16, hy + 8, 3, 1, C('#ff3a3a'))
        cv.px(17, hy + 8, C('#ffd0b0'))
        cv.rect(5, hy + 12, 14, 1, GOLD[2])
    else:
        cv.rect(11, hy + 1, 2, 12, S[4])
        cv.rect(5, hy + 12, 14, 1, GOLD[2])
    # plume
    for t in range(7):
        cv.px(12 - (t if view == 'side' else 0) // 2, hy - 1 - t // 2, R[max(0, 4 - t // 2)])
        cv.px(11 - (t if view == 'side' else 0) // 2, hy - t // 2, R[max(0, 3 - t // 2)])
    cv.outline(C('#0c0a10'))
    return cv


def slime(col, frame):
    rmp = [mul(col, f) for f in (0.35, 0.55, 0.75, 0.95, 1.15)]
    rmp = [(min(255, c[0]), min(255, c[1]), min(255, c[2]), 235) for c in rmp]
    cv = Cv(20, 16)
    if frame == 0:
        cv.blob(10, 10, 8.5, 6, rmp, 1, 0.1)
    else:
        cv.blob(10, 12, 9.5, 4, rmp, 1, 0.1)
    ey = 9 if frame == 0 else 11
    cv.rect(6, ey, 2, 2, C('#101018'))
    cv.rect(12, ey, 2, 2, C('#101018'))
    cv.px(6, ey, C('#ffffff'))
    cv.px(12, ey, C('#ffffff'))
    cv.rect(5, ey - 4, 3, 2, C('#ffffff', 200))
    cv.outline(mul(col, 0.25)[:3] + (255,))
    return cv


def humanoid(kind, frame):
    cv = Cv(20, 30)
    if kind == 'zombie':
        skin, shirt, pants = ramp('#3f5e2c', '#5a8040', '#79a352'), ramp('#24365e', '#33497a', '#435c94'), ramp('#3b2c22', '#4e3a2c')
    else:
        skin, shirt, pants = ramp('#8f8670', '#c4bb9e', '#ebe4cb'), None, None
    l = 1 if frame else -1
    if kind == 'zombie':
        cv.rect(7 + l, 22, 3, 7, pants[0])
        cv.rect(10 - l, 22, 3, 7, pants[1])
        cv.rect(6 + l, 28, 4, 2, C('#22180f'))
        cv.rect(10 - l, 28, 4, 2, C('#22180f'))
        cv.rect(6, 12, 9, 11, shirt[1])
        cv.rect(6, 12, 2, 11, shirt[0])
        cv.rect(9, 20, 3, 2, skin[1])  # tear
        cv.rect(10, 13, 9, 3, shirt[2])  # arms out
        cv.rect(17, 13, 2, 3, skin[2])
        cv.rect(6, 2, 9, 10, skin[1])
        cv.rect(6, 2, 9, 2, C('#2a2a1e'))
        cv.rect(13, 5, 2, 2, C('#ff4a3a'))
        cv.rect(10, 5, 2, 2, C('#ff4a3a'))
        cv.rect(10, 9, 4, 1, skin[0])
    else:
        B = skin
        cv.rect(8 + l, 22, 2, 7, B[1])
        cv.rect(11 - l, 22, 2, 7, B[2])
        cv.rect(7 + l, 28, 3, 2, B[1])
        cv.rect(11 - l, 28, 3, 2, B[1])
        cv.rect(8, 20, 5, 2, B[1])
        for y in range(12, 20, 2):
            cv.rect(7, y, 7, 1, B[2])
        cv.rect(10, 12, 1, 8, B[1])
        cv.rect(11, 13, 7, 2, B[2])
        cv.rect(6, 2, 9, 9, B[2])
        cv.rect(6, 2, 9, 2, B[2])
        cv.rect(9, 5, 2, 2, C('#1a1414'))
        cv.rect(12, 5, 2, 2, C('#1a1414'))
        cv.rect(9, 9, 5, 1, B[0])
        cv.rect(10, 9, 1, 2, B[0])
        cv.rect(12, 9, 1, 2, B[0])
    cv.outline(C('#0c0a10'))
    return cv


def bat(frame):
    cv = Cv(22, 14)
    B = ramp('#1e1428', '#33224a', '#4a3468', '#6a4c8c')
    cv.blob(11, 7, 4, 4, B, 3, 0.1)
    for side in (-1, 1):
        for t in range(9):
            y = 6 + (-(t * 0.5) if frame == 0 else t * 0.4) + (t % 3 == 2)
            for k in range(3 - t // 4):
                cv.px(11 + side * (3 + t), y + k, B[1 + (k == 0)])
    cv.px(9, 6, C('#ff4a4a'))
    cv.px(13, 6, C('#ff4a4a'))
    cv.px(9, 3, B[2])
    cv.px(13, 3, B[2])
    cv.outline(C('#0a0810'))
    return cv


def quad(kind, frame, sheared=False, saddle=False):
    specs = {
        'wolf': (30, 20, ramp('#3c3e46', '#585b66', '#777b88', '#9a9eaa', '#c4c7cf'), None),
        'cow': (30, 22, ramp('#5a3a24', '#7a5236', '#f0ebe0', '#ffffff', '#ffffff'), 'spots'),
        'pig': (24, 18, ramp('#a85a64', '#cc7884', '#e898a2', '#f6b8be', '#ffd6d8'), None),
        'sheep': (26, 20, ramp('#bdb5a6', '#d8d0c0', '#ece6d8', '#fbf8ef', '#ffffff'), 'wool'),
        'horse': (34, 28, ramp('#3e2414', '#5c3620', '#7a4a2c', '#96603a', '#b07a4c'), None),
    }
    w, h, P, pat = specs[kind]
    cv = Cv(w, h)
    bodyy = h - 11 if kind != 'horse' else h - 15
    legh = 7 if kind != 'horse' else 11
    bx0, bx1 = 3, w - 9
    swing = [2, -2][frame]
    legc = P[1] if kind not in ('sheep',) else C('#4a3e34')
    if kind == 'cow':
        legc = C('#f0ebe0')
    for k, lx in enumerate((bx0 + 2, bx0 + 5, bx1 - 5, bx1 - 2)):
        d = swing if k in (0, 3) else -swing
        for y in range(legh):
            cv.px(lx + d * y // legh, bodyy + 4 + y, mul(legc, 0.8 if k % 2 else 1.0))
            cv.px(lx + 1 + d * y // legh, bodyy + 4 + y, legc)
        cv.rect(lx + d, bodyy + 3 + legh, 2, 1, C('#1e1612'))
    body = P if not (kind == 'sheep' and sheared) else ramp('#b3a69a', '#cbbfb2', '#ddd3c7', '#ece4da', '#f4eee6')
    cv.blob((bx0 + bx1) / 2 + 1, bodyy + 1, (bx1 - bx0) / 2 + 2, 6 if kind != 'horse' else 7, body, 7, 0.15)
    if pat == 'spots':
        for k in range(4):
            cv.ellipse(bx0 + 4 + k * 5, bodyy - 1 + (k % 2) * 3, 2.5, 2, C('#2a2220'))
    if pat == 'wool' and not sheared:
        for k in range(10):
            cv.blob(bx0 + 2 + (k % 5) * 3.6, bodyy - 3 + (k // 5) * 5, 3, 3, body, 20 + k, 0.1)
    # head
    hx = bx1 + 2
    if kind == 'horse':
        # neck rising forward, head angled down, mane along the neck
        for t in range(10):
            cv.rect(bx1 - 2 + t * 0.55, bodyy - 2 - t, 5, 3, P[2] if t < 8 else P[3])
        cv.rect(bx1 + 3, bodyy - 13, 5, 4, P[3])
        for t in range(5):
            cv.rect(bx1 + 6 + t * 0.4, bodyy - 12 + t, 3, 2, P[2])
        cv.rect(bx1 + 7, bodyy - 8, 3, 2, P[1])
        cv.px(bx1 + 6, bodyy - 11, C('#0a0606'))
        cv.rect(bx1 + 3, bodyy - 15, 1, 2, P[1])
        for t in range(10):
            cv.rect(bx1 - 3 + t * 0.55, bodyy - 3 - t, 2, 2, C('#1e120a'))
        for t in range(8):  # tail
            cv.rect(bx0 - 2 - t * 0.2, bodyy - 2 + t, 2, 1, C('#1e120a'))
        if saddle:
            cv.rect(bx0 + 7, bodyy - 6, 10, 3, CRIMSON[2])
            cv.rect(bx0 + 7, bodyy - 6, 10, 1, CRIMSON[4])
            cv.rect(bx0 + 11, bodyy - 3, 2, 7, C('#2a1a12'))
            cv.rect(bx1 + 4, bodyy - 11, 1, 6, C('#2a1a12'))
    elif kind == 'wolf':
        cv.blob(hx + 1, bodyy - 3, 5, 4, P, 8)
        cv.rect(hx + 3, bodyy - 3, 5, 3, P[2])
        cv.px(hx + 7, bodyy - 3, C('#101010'))
        cv.px(hx - 1, bodyy - 8, P[1])
        cv.px(hx + 1, bodyy - 8, P[1])
        cv.px(hx + 2, bodyy - 4, C('#ffd23a'))
        cv.line(bx0 - 3, bodyy - 4, bx0 + 1, bodyy, P[2])
    elif kind == 'cow':
        cv.blob(hx + 1, bodyy - 2, 4.5, 4, ramp('#e8e0d0', '#f4eee4', '#ffffff'), 9)
        cv.rect(hx + 2, bodyy, 4, 3, C('#e8a0a0'))
        cv.px(hx, bodyy - 4, C('#101010'))
        cv.px(hx - 3, bodyy - 7, BONE[2])
        cv.px(hx + 3, bodyy - 7, BONE[2])
    elif kind == 'pig':
        cv.blob(hx, bodyy - 1, 4.5, 4, P, 9)
        cv.rect(hx + 3, bodyy - 1, 3, 3, P[1])
        cv.px(hx + 4, bodyy, C('#6a2a32'))
        cv.px(hx, bodyy - 3, C('#101010'))
        cv.px(hx - 2, bodyy - 5, P[1])
    elif kind == 'sheep':
        cv.blob(hx, bodyy - 2, 3.5, 4, ramp('#2a2420', '#3e3630', '#544a42'), 9)
        cv.px(hx + 1, bodyy - 3, C('#f0f0f0'))
    cv.outline(C('#0c0a10'))
    return cv


def chicken(frame):
    cv = Cv(14, 14)
    W = ramp('#b8b0a0', '#d6d0c4', '#efebe2', '#ffffff')
    cv.blob(6, 8, 5, 4, W, 3, 0.1)
    cv.blob(10, 4, 2.5, 3, W, 4, 0.1)
    cv.rect(12, 4, 2, 1, C('#f0a020'))
    cv.rect(9, 1, 3, 1, C('#e0282a'))
    cv.px(10, 3, C('#101010'))
    l = 1 if frame else 0
    cv.rect(5 + l, 11, 1, 3, C('#f0a020'))
    cv.rect(8 - l, 11, 1, 3, C('#f0a020'))
    cv.rect(1, 5, 2, 3, W[1])
    cv.outline(C('#0c0a10'))
    return cv


def gen_chars():
    at = Atlas(512, 256)
    for view in ('down', 'up', 'side'):
        for f in range(5):
            at.add('knight_%s_%d' % (view, f), knight_frame(view, f))
    at.add('knight_ride', knight_frame('side', 0, True))
    slimes = {'slime_green': C('#58c44a'), 'slime_blue': C('#4a8ae0'), 'slime_sand': C('#d6b052'),
              'slime_ice': C('#9ad8f0'), 'slime_lava': C('#f0601e'), 'slime_purple': C('#9a4ad0')}
    for k, col in slimes.items():
        for f in range(2):
            at.add('%s_%d' % (k, f), slime(col, f))
    for f in range(2):
        at.add('zombie_%d' % f, humanoid('zombie', f))
        at.add('skeleton_%d' % f, humanoid('skeleton', f))
        at.add('bat_%d' % f, bat(f))
        at.add('wolf_%d' % f, quad('wolf', f))
        at.add('cow_%d' % f, quad('cow', f))
        at.add('pig_%d' % f, quad('pig', f))
        at.add('sheep_%d' % f, quad('sheep', f))
        at.add('sheepsheared_%d' % f, quad('sheep', f, sheared=True))
        at.add('horse_%d' % f, quad('horse', f))
        at.add('horsesaddle_%d' % f, quad('horse', f, saddle=True))
        at.add('chicken_%d' % f, chicken(f))
    at.save('chars')


# ---------------------------------------------------------------- items (24x24)
def sword(blade, guard, hilt=WOOD, length=18, width=2, gem=None):
    cv = Cv(24, 24)
    for t in range(length):
        x, y = 5 + t, 18 - t
        for w in range(-width + 1, width):
            c = blade[3] if w <= 0 else blade[1]
            if w == -width + 1:
                c = blade[4]
            cv.px(x + w, y + w, c) if False else cv.px(x, y + w, c)
    cv.px(5 + length, 18 - length, blade[4])
    for t in range(-3, 4):  # guard
        cv.px(6 + t, 17 + t, guard[3])
        cv.px(7 + t, 17 + t, guard[2])
    cv.line(2, 21, 5, 18, hilt[2])
    cv.line(2, 22, 5, 19, hilt[1])
    cv.px(1, 22, guard[3])
    if gem:
        cv.px(6, 17, gem)
    cv.outline(C('#0c0a10'))
    return cv


def tool(head, kind):
    cv = Cv(24, 24)
    cv.line(3, 21, 16, 8, WOOD[3])
    cv.line(4, 21, 17, 8, WOOD[1])
    if kind == 'axe':
        cv.blob(17, 6, 5, 5, head, 3, 0.1)
        cv.rect(13, 3, 4, 7, (0, 0, 0, 0))
        for y in range(1, 12):
            for x in range(15, 23):
                if ((x - 15) / 8) ** 2 + ((y - 6) / 5.5) ** 2 < 1 and x > 16:
                    cv.px(x, y, head[3] if x > 19 else head[2])
    else:
        for t in range(-8, 9):
            a = t / 8
            x = 17 + t * 0.7
            y = 7 - (1 - a * a) * 4 + abs(t) * 0.55
            cv.rect(x, y, 2, 2, head[3] if t < 0 else head[2])
    cv.outline(C('#0c0a10'))
    return cv


def bow(wood, string=C('#e8e0d0')):
    cv = Cv(24, 24)
    for t in range(-10, 11):
        a = t / 10
        x = 12 - (1 - a * a) * 6 + 4
        y = 12 + t
        cv.rect(x, y, 2, 1, wood[3] if t < 0 else wood[2])
    cv.line(16, 2, 16, 22, string)
    cv.outline(C('#0c0a10'))
    return cv


def staff(gem):
    cv = Cv(24, 24)
    cv.line(3, 22, 17, 8, WOOD[2])
    cv.line(4, 22, 18, 8, WOOD[1])
    cv.blob(18.5, 5.5, 3.5, 3.5, [mul(gem, f) for f in (0.4, 0.7, 1.0, 1.3)], 4, 0.05)
    cv.px(17, 4, C('#ffffff'))
    cv.line(15, 10, 20, 8, GOLD[3])
    cv.outline(C('#0c0a10'))
    return cv


def yoyo(col):
    cv = Cv(24, 24)
    cv.blob(12, 12, 7, 7, [mul(col, f) for f in (0.4, 0.65, 0.9, 1.2)], 1, 0.05)
    cv.ellipse(12, 12, 2.5, 2.5, mul(col, 0.4))
    cv.px(10, 9, C('#ffffff'))
    cv.line(12, 12, 21, 2, C('#e8e0d0'))
    cv.outline(C('#0c0a10'))
    return cv


def boomerang(col):
    cv = Cv(24, 24)
    for t in range(12):
        cv.rect(4 + t, 6 + t * 0.2, 3, 3, col[2])
        cv.rect(4 + t * 0.2, 6 + t, 3, 3, col[3])
    cv.outline(C('#0c0a10'))
    return cv


def spear(head):
    cv = Cv(24, 24)
    cv.line(2, 22, 17, 7, WOOD[2])
    cv.line(3, 22, 18, 7, WOOD[1])
    for t in range(6):
        w = 2 - t // 3
        cv.rect(17 + t - w // 2, 7 - t - w // 2, w + 1, w + 1, head[3] if t < 3 else head[4])
    cv.line(14, 8, 18, 12, head[2])
    cv.outline(C('#0c0a10'))
    return cv


def chunk(rmp, s, spots=None):
    cv = Cv(24, 24)
    cv.blob(11, 13, 8, 7, rmp, s, 0.4)
    cv.blob(15, 15, 5, 5, rmp, s + 1, 0.4)
    if spots:
        for k in range(6):
            x, y = int(6 + hsh(k, 1, s) * 12), int(8 + hsh(k, 2, s) * 10)
            if cv.get(x, y)[3]:
                cv.rect(x, y, 2, 2, spots)
    cv.outline(C('#0c0a10'))
    return cv


def bar(rmp):
    cv = Cv(24, 24)
    for y in range(9, 17):
        for x in range(4 + (16 - y) // 2, 20 - (16 - y) // 2 + 1):
            cv.px(x, y, rmp[3] if y < 11 else rmp[2])
    cv.rect(6, 17, 13, 2, rmp[1])
    cv.rect(8, 10, 6, 1, rmp[4])
    cv.outline(C('#0c0a10'))
    return cv


def potion(col):
    cv = Cv(24, 24)
    cv.ellipse(12, 15, 6.5, 6.5, C('#d8e8f0', 140))
    cv.ellipse(12, 16, 5.5, 5, col)
    cv.rect(10, 4, 4, 6, C('#c8dde8', 160))
    cv.rect(9, 3, 6, 2, WOOD[3])
    cv.px(9, 13, C('#ffffff'))
    cv.px(10, 12, C('#ffffff'))
    cv.outline(C('#0c0a10'))
    return cv


def simple_icon(kind):
    cv = Cv(24, 24)
    if kind == 'wood':
        for k, (x, y) in enumerate(((3, 12), (7, 6))):
            cv.rect(x, y, 14, 6, WOOD[2 + k % 2])
            cv.rect(x, y, 14, 1, WOOD[4])
            cv.ellipse(x + 14, y + 3, 2, 3, ramp('#c89a64')[0])
            cv.px(x + 14, y + 3, WOOD[1])
    elif kind == 'gel':
        cv.blob(12, 14, 7, 6, ramp('#2a6aa0', '#3a8ad0', '#5aaaf0', '#9ad0ff'), 2, 0.1)
        cv.px(9, 11, C('#ffffff'))
    elif kind == 'leather':
        cv.ellipse(12, 12, 8, 6, C('#8a5a34'))
        cv.ellipse(12, 12, 6, 4, C('#a8703f'))
    elif kind == 'wool':
        for k in range(5):
            cv.blob(7 + k * 2.6, 12 + (k % 2) * 2, 4, 4, ramp('#c8c0b0', '#e6e0d4', '#ffffff'), k)
    elif kind == 'feather':
        cv.line(5, 20, 18, 4, C('#c8c0b0'))
        for t in range(12):
            cv.line(6 + t, 19 - t * 1.2, 4 + t, 15 - t * 1.2, C('#f4f0e8') if t % 3 else C('#d8d0c4'))
    elif kind == 'bone':
        cv.line(5, 18, 18, 6, BONE[3])
        cv.line(6, 18, 19, 6, BONE[2])
        for x, y in ((4, 17), (5, 19), (18, 5), (20, 6)):
            cv.ellipse(x, y, 2, 2, BONE[3])
    elif kind == 'raw_meat':
        cv.blob(12, 12, 8, 6, ramp('#7a1a20', '#a82a30', '#d04848', '#e87a7a'), 3)
        cv.ellipse(9, 11, 2, 1.5, C('#f4e4e0'))
    elif kind == 'cooked_meat':
        cv.blob(12, 12, 8, 6, ramp('#3a1e10', '#5a3018', '#7e4624', '#a46234'), 3)
        cv.line(6, 10, 16, 14, C('#2a160a'))
    elif kind == 'egg':
        cv.blob(12, 13, 5, 6.5, ramp('#c8b8a0', '#e8dcc8', '#f8f2e6', '#ffffff'), 2, 0.05)
    elif kind == 'milk':
        cv.rect(7, 7, 10, 13, C('#9aa0a8'))
        cv.rect(8, 8, 8, 3, C('#ffffff'))
        cv.rect(7, 7, 10, 1, C('#c8ccd4'))
        cv.rect(5, 9, 2, 6, C('#7a8088'))
    elif kind == 'berries':
        for k, (x, y) in enumerate(((9, 13), (14, 12), (11, 9), (13, 16), (8, 17))):
            cv.blob(x, y, 3, 3, ramp('#1e2a7a', '#2e40b0', '#4a5ad0', '#8a9af0'), k, 0.05)
        cv.line(12, 4, 11, 9, LEAF[3])
    elif kind == 'apple':
        cv.blob(12, 14, 7, 6.5, ramp('#6e0e12', '#a8181e', '#d8262c', '#ff6a5a'), 1, 0.05)
        cv.line(12, 5, 13, 9, WOOD[1])
        cv.ellipse(15, 6, 2.5, 1.5, LEAF[3])
    elif kind == 'mushroom':
        cv.im.paste(mushroom(5).im.resize((24, 20), Image.NEAREST), (0, 2))
        cv.p = cv.im.load()
        return cv
    elif kind == 'arrow':
        cv.line(4, 20, 19, 5, WOOD[3])
        cv.rect(18, 3, 3, 3, STONE[3])
        cv.line(3, 18, 6, 21, C('#f0f0f0'))
        cv.line(2, 20, 4, 22, C('#e83a3a'))
    elif kind == 'torch':
        cv.rect(11, 9, 3, 13, WOOD[2])
        cv.ellipse(12, 7, 3, 4, C('#ff8a2a'))
        cv.ellipse(12, 8, 1.5, 2, C('#ffe27a'))
    elif kind in ('wood_wall', 'fence'):
        if kind == 'wood_wall':
            for k in range(3):
                cv.rect(4, 6 + k * 5, 16, 4, WOOD[2 + k % 2])
                cv.rect(4, 6 + k * 5, 16, 1, WOOD[4])
        else:
            for x in (5, 17):
                cv.rect(x, 6, 3, 14, WOOD[2])
            cv.rect(4, 9, 17, 2, WOOD[3])
            cv.rect(4, 15, 17, 2, WOOD[3])
    elif kind.endswith('_kit'):
        roof = {'hut_kit': C('#b8964a'), 'cottage_kit': C('#b83a2a'), 'tower_kit': C('#5a5e6a'), 'waystone_kit': C('#4a9ae0')}[kind]
        if kind == 'waystone_kit':
            cv.rect(9, 10, 6, 11, STONE[2])
            cv.rect(9, 10, 2, 11, STONE[3])
            cv.blob(12, 6, 3, 4, ramp('#2a5aa0', '#4a9ae0', '#9ad8ff'), 1, 0.05)
        else:
            cv.rect(5, 12, 14, 9, C('#d8c8a8') if kind != 'tower_kit' else STONE[2])
            for y in range(4, 13):
                w = (y - 4) + 2
                cv.rect(12 - w, y, 2 * w, 1, roof)
            cv.rect(10, 15, 4, 6, WOOD[1])
        cv.rect(15, 16, 8, 7, C('#e8dcb8'))
        cv.rect(16, 18, 6, 1, C('#8a7a5a'))
        cv.rect(16, 20, 4, 1, C('#8a7a5a'))
    elif kind == 'weapon_gem':
        cv.blob(12, 12, 6, 7, CRIMSON, 3, 0.05)
    cv.outline(C('#0c0a10'))
    return cv


def armor(rmp, piece):
    cv = Cv(24, 24)
    if piece == 'helmet':
        cv.blob(12, 12, 7, 7, rmp, 1, 0.1)
        cv.rect(5, 13, 14, 7, (0, 0, 0, 0))
        cv.rect(5, 12, 14, 3, rmp[2])
        cv.rect(7, 15, 10, 4, rmp[3])
        cv.rect(8, 15, 8, 1, C('#101010'))
    elif piece == 'chest':
        cv.rect(6, 6, 12, 14, rmp[2])
        cv.rect(6, 6, 12, 2, rmp[3])
        cv.rect(3, 6, 4, 6, rmp[3])
        cv.rect(17, 6, 4, 6, rmp[3])
        cv.rect(11, 8, 2, 11, rmp[1])
    elif piece == 'legs':
        cv.rect(6, 5, 12, 4, rmp[3])
        cv.rect(6, 9, 5, 12, rmp[2])
        cv.rect(13, 9, 5, 12, rmp[2])
        cv.rect(5, 19, 6, 2, rmp[1])
        cv.rect(13, 19, 6, 2, rmp[1])
    elif piece == 'boots':
        for x in (4, 13):
            cv.rect(x, 7, 5, 11, rmp[2])
            cv.rect(x, 16, 8, 4, rmp[3])
        cv.line(2, 9, 6, 13, C('#9ad8ff'))
        cv.line(11, 9, 15, 13, C('#9ad8ff'))
    elif piece == 'band':
        cv.ellipse(12, 12, 8, 8, rmp[3])
        cv.ellipse(12, 12, 5.5, 5.5, (0, 0, 0, 0))
        cv.p = cv.im.load()
        for y in range(24):
            for x in range(24):
                if ((x - 12) ** 2 + (y - 12) ** 2) < 30:
                    cv.p[x, y] = (0, 0, 0, 0)
        cv.blob(12, 5, 2.5, 2.5, CRIMSON, 2, 0.05)
    cv.outline(C('#0c0a10'))
    return cv


COPPER = ramp('#4a2412', '#7a3c1c', '#b0602e', '#d88850', '#f4b47c')
IRON = ramp('#2e2e34', '#4e5058', '#7a7e88', '#a8acb6', '#d4d8e0')


def gen_items():
    at = Atlas(512, 512)
    I = {
        'wood_sword': sword(ramp('#4a2e1a', '#6a4426', '#8c5e34', '#b07c48', '#d0a06a'), WOOD, length=14),
        'copper_sword': sword(COPPER, COPPER, length=15),
        'iron_broadsword': sword(IRON, GOLD, length=17, width=3),
        'blood_blade': sword(CRIMSON, GOLD, length=18, width=3, gem=C('#ffe27a')),
        'iron_spear': spear(IRON),
        'wood_yoyo': yoyo(C('#a87448')),
        'gold_yoyo': yoyo(C('#e8b830')),
        'wood_bow': bow(WOOD),
        'iron_bow': bow(IRON),
        'boomerang': boomerang(WOOD),
        'ember_staff': staff(C('#ff6a2a')),
        'frost_staff': staff(C('#7ad0ff')),
        'arcane_staff': staff(C('#b06aff')),
        'copper_axe': tool(COPPER, 'axe'),
        'copper_pick': tool(COPPER, 'pick'),
        'iron_pick': tool(IRON, 'pick'),
        'gold_pick': tool(GOLD, 'pick'),
        'stone': chunk(STONE, 1),
        'copper_ore': chunk(STONE, 2, C('#d07840')),
        'iron_ore': chunk(STONE, 3, C('#d8c8bc')),
        'gold_ore': chunk(STONE, 4, C('#ffd84a')),
        'copper_bar': bar(COPPER),
        'iron_bar': bar(IRON),
        'gold_bar': bar(GOLD),
        'health_potion': potion(C('#e8283a')),
        'mana_potion': potion(C('#3a6af0')),
        'copper_helmet': armor(COPPER, 'helmet'),
        'copper_chest': armor(COPPER, 'chest'),
        'copper_legs': armor(COPPER, 'legs'),
        'iron_helmet': armor(IRON, 'helmet'),
        'iron_chest': armor(IRON, 'chest'),
        'iron_legs': armor(IRON, 'legs'),
        'swift_boots': armor(ramp('#3a2414', '#5a3820', '#7a4e2c', '#9a6a3e'), 'boots'),
        'vigor_band': armor(GOLD, 'band'),
    }
    for k in ('wood', 'gel', 'leather', 'wool', 'feather', 'bone', 'raw_meat', 'cooked_meat', 'egg', 'milk',
              'berries', 'apple', 'mushroom', 'arrow', 'torch', 'wood_wall', 'fence', 'hut_kit', 'cottage_kit',
              'tower_kit', 'waystone_kit', 'weapon_gem'):
        I[k] = simple_icon(k)
    for k in ('workbench', 'furnace', 'anvil', 'chest', 'campfire'):
        src = station(k)
        cv = Cv(24, 24)
        s = min(22 / src.w, 22 / src.h)
        im = src.im.resize((max(1, int(src.w * s)), max(1, int(src.h * s))), Image.NEAREST)
        cv.im.paste(im, ((24 - im.width) // 2, (24 - im.height) // 2), im)
        cv.p = cv.im.load()
        I[k] = cv
    for k, cv in I.items():
        at.add(k, cv)
    at.save('items')


# ---------------------------------------------------------------- fx
def gen_fx():
    at = Atlas(256, 256)
    cv = Cv(48, 48)  # slash crescent (white, tinted in game)
    for y in range(48):
        for x in range(48):
            dx, dy = x - 24, y - 24
            r = math.sqrt(dx * dx + dy * dy)
            a = math.atan2(dy, dx)
            if 14 < r < 23 and -2.3 < a < 0.9:
                t = (a + 2.3) / 3.2
                thick = 23 - (5 + 5 * math.sin(t * math.pi))
                if r > thick:
                    cv.px(x, y, (255, 255, 255, int(120 + 135 * t)))
    at.add('slash', cv)
    for name, col in (('bolt_fire', C('#ff7a2a')), ('bolt_ice', C('#8ad8ff')), ('bolt_arcane', C('#c07aff')), ('bolt_blood', C('#ff3a3a'))):
        cv = Cv(12, 12)
        cv.ellipse(6, 6, 5, 5, mul(col, 0.7))
        cv.ellipse(6, 6, 3.5, 3.5, col)
        cv.ellipse(6, 6, 2, 2, C('#ffffff'))
        at.add(name, cv)
    cv = Cv(16, 5)
    cv.line(0, 2, 13, 2, WOOD[3])
    cv.rect(13, 1, 3, 3, STONE[4])
    cv.rect(0, 0, 3, 1, C('#ffffff'))
    cv.rect(0, 4, 3, 1, C('#ffffff'))
    at.add('arrow', cv)
    cv = Cv(10, 10)
    cv.line(1, 8, 8, 1, BONE[3])
    cv.ellipse(1.5, 8.5, 1.5, 1.5, BONE[4])
    cv.ellipse(8.5, 1.5, 1.5, 1.5, BONE[4])
    at.add('bone', cv)
    cv = Cv(8, 8)
    cv.rect(3, 0, 2, 8, C('#ffffff'))
    cv.rect(0, 3, 8, 2, C('#ffffff'))
    at.add('spark', cv)
    cv = Cv(4, 4)
    cv.rect(0, 0, 4, 4, C('#ffffff'))
    at.add('pixel', cv)
    cv = Cv(10, 9)
    for y in range(9):
        for x in range(10):
            dx = (x - 4.5) / 5
            if (y < 4 and ((x - 2.5) ** 2 + (y - 2.5) ** 2 < 6.5 or (x - 6.5) ** 2 + (y - 2.5) ** 2 < 6.5)) or (y >= 3 and abs(dx) < 1 - (y - 3) / 6):
                cv.px(x, y, C('#e8283a'))
    cv.px(2, 2, C('#ff9a9a'))
    at.add('heart', cv)
    # birds: wings up / wings down, seen from above-ish (dark gull silhouette with a pale belly)
    for f in range(2):
        cv = Cv(12, 8)
        body = C('#2a2630')
        belly = C('#d8d2c8')
        cv.rect(5, 3, 2, 2, body)
        cv.px(6, 4, belly)
        if f == 0:
            for t in range(5):
                cv.px(4 - t, 3 - t // 2, body)
                cv.px(7 + t, 3 - t // 2, body)
        else:
            for t in range(5):
                cv.px(4 - t, 4 + t // 3, body)
                cv.px(7 + t, 4 + t // 3, body)
        at.add('bird_%d' % f, cv)
    at.save('fx')


# ---------------------------------------------------------------- building textures (32x32 = 2 m, tileable)
def gen_build():
    def save(name, cv):
        cv.im.save(os.path.join(ROOT, 'build', name + '.png'))
    P = 32
    cv = Cv(P, P)
    for y in range(P):
        for x in range(P):
            cv.p[x, y] = pick(ramp('#c9b796', '#d8c8a8', '#e4d6b8', '#eee2c8'), fbm(x, y, P, 3, (16, 8, 4)), x, y)
    for x in range(P):
        for y in (0, 1, 15, 16):
            cv.p[x, y] = WOOD[1 if y in (1, 16) else 2]
    for y in range(P):
        for x in (0, 1, 16, 17):
            cv.p[x, y] = WOOD[1 if x in (1, 17) else 2]
    for t in range(14):
        cv.p[2 + t, 2 + t] = WOOD[2]
        cv.p[3 + t, 2 + t] = WOOD[1]
    save('timber', cv)
    cv = Cv(P, P)
    for y in range(P):
        for x in range(P):
            row = y // 4
            off = 4 if row % 2 else 0
            if y % 4 == 3 or (x + off) % 8 == 7:
                c = C('#8a7e74')
            else:
                c = pick(ramp('#7a2e22', '#94392a', '#ac4632', '#c4583e'), 0.3 + hsh((x + off) // 8, row, 5) * 0.6, x, y)
            cv.p[x, y] = c
    save('brick', cv)
    cv = Cv(P, P)
    for y in range(P):
        for x in range(P):
            row = y // 8
            off = 6 if row % 2 else 0
            if y % 8 == 7 or (x + off) % 12 == 11:
                c = STONE[0]
            else:
                v = 0.25 + hsh((x + off) // 12, row, 8) * 0.5 + (0.15 if y % 8 < 2 else 0)
                c = pick(STONE, min(0.99, v), x, y)
            cv.p[x, y] = c
    save('stonewall', cv)
    cv = Cv(P, P)
    for y in range(P):
        for x in range(P):
            ly = y % 8
            v = 0.8 - abs(ly - 3.5) / 4 * 0.6 + (vnoise(x, y, 4, P, 9) - 0.5) * 0.2
            cv.p[x, y] = WOOD[0] if ly == 7 else pick(WOOD, max(0, min(0.99, v)), x, y)
    save('logs', cv)
    for name, rmp in (('roof_red', ramp('#5a1812', '#7a2418', '#9c3220', '#bc4a2c', '#d8684a')),
                      ('roof_blue', ramp('#18223a', '#22325a', '#30467a', '#46609a', '#6a86ba')),
                      ('roof_green', ramp('#1a3020', '#25442c', '#335c3a', '#46784a', '#62965e')),
                      ('thatch', ramp('#5e4420', '#7e5e2c', '#9e7a3a', '#bc964c', '#d6b464'))):
        cv = Cv(P, P)
        for y in range(P):
            for x in range(P):
                row = y // 6
                off = 4 if row % 2 else 0
                ly = y % 6
                if name == 'thatch':
                    v = 0.3 + hsh(x, row, 2) * 0.5 - ly * 0.04
                    c = pick(rmp, max(0, min(0.99, v)), x, y)
                else:
                    v = 0.85 - ly / 6 * 0.6 + (0.1 if (x + off) % 8 < 2 else 0)
                    c = rmp[0] if (x + off) % 8 == 7 else pick(rmp, max(0, min(0.99, v)), x, y)
                cv.p[x, y] = c
        save(name, cv)
    cv = Cv(P, P)
    for y in range(P):
        for x in range(P):
            v = 0.4 + hsh(x // 32, y // 8, 4) * 0.3 + (vnoise(x * 0.3, y * 2, 4, P, 4) - 0.5) * 0.3
            cv.p[x, y] = WOOD[0] if y % 8 == 7 else pick(WOOD, max(0, min(0.99, v)), x, y)
    save('planks', cv)
    cv = Cv(P, P)  # striped market cloth
    for y in range(P):
        for x in range(P):
            red = (x // 4) % 2 == 0
            base = C('#b83a34') if red else C('#efe6d2')
            if y % 16 == 15:
                base = C('#6a2420') if red else C('#b8ae98')
            cv.p[x, y] = base
    save('cloth', cv)
    cv = Cv(16, 28)  # door
    cv.rect(0, 0, 16, 28, WOOD[0])
    cv.rect(1, 1, 14, 27, WOOD[2])
    for x in (4, 8, 12):
        cv.rect(x, 1, 1, 27, WOOD[1])
    cv.rect(1, 6, 14, 2, C('#3a3a42'))
    cv.rect(1, 20, 14, 2, C('#3a3a42'))
    cv.rect(12, 14, 2, 2, GOLD[3])
    save('door', cv)
    cv = Cv(16, 16)  # window (lit version made in shader via emission)
    cv.rect(0, 0, 16, 16, WOOD[1])
    cv.rect(2, 2, 12, 12, C('#3a5a7a'))
    cv.rect(2, 2, 12, 4, C('#5a82a6'))
    cv.rect(7, 2, 2, 12, WOOD[1])
    cv.rect(2, 7, 12, 2, WOOD[1])
    cv.rect(0, 14, 16, 2, C('#c84a4a'))
    save('window', cv)


if __name__ == '__main__':
    gen_tiles()
    gen_objects()
    gen_chars()
    gen_items()
    gen_fx()
    gen_build()
    print('art written to', os.path.normpath(ROOT))
