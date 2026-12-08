#!/usr/bin/env python3
"""125 procedural 20x20 pixel-art stand-ins for the campaign paintings (50 MVP + 75 for levels 201-500), plus 4 procedural 30x30
"Masterpiece of the week" paintings (hall "masterpieces", appended after the 50) -> Resources/paintings.json.

Used because the build machine cannot reach upload.wikimedia.org. Each entry is marked
"placeholder": true; replace it with a real pixelization via
    python3 tools/pixelize.py --image path/to/file.jpg --id starry_night
which keeps the metadata and clears the flag.

Usage:
    python3 tools/placeholder_paintings.py            # write paintings.json (keeps non-placeholder entries)
    python3 tools/placeholder_paintings.py --force    # overwrite every entry
    python3 tools/placeholder_paintings.py --preview  # also render reports/paintings_preview_500.png (Pillow)
Python standard library only (Pillow only for --preview).
"""
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # works with python3 -I too
from painting_meta import PAINTINGS, MASTERPIECES, MASTERPIECE_SIZE, meta_dict

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
OUT = os.path.join(ROOT, 'BugRestorers', 'Resources', 'paintings.json')
PREVIEW = os.path.join(ROOT, 'reports', 'paintings_preview_500.png')   # all 125 + 4 (paintings_preview.png: the first 50)
N = 20


def hx(c):
    c = c.lstrip('#')
    return (int(c[0:2], 16), int(c[2:4], 16), int(c[4:6], 16))


def to_hex(t):
    return '#%02X%02X%02X' % t


class Rnd:
    """Tiny LCG so the drawings are reproducible without importing random's global state."""

    def __init__(self, s):
        self.s = s & 0xFFFFFFFF

    def f(self):
        self.s = (1103515245 * self.s + 12345) & 0x7FFFFFFF
        return self.s / 0x7FFFFFFF

    def i(self, n):
        return int(self.f() * n) % n


class Canvas:
    def __init__(self, bg='#000000', n=N):
        self.n = n
        self.g = [[hx(bg)] * n for _ in range(n)]

    def px(self, x, y, c):
        if 0 <= x < self.n and 0 <= y < self.n:
            self.g[y][x] = hx(c) if isinstance(c, str) else c

    def get(self, x, y):
        return self.g[y][x]

    def rect(self, x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.px(x, y, c)

    def vgrad(self, colors, y0=0, y1=None, x0=0, x1=None):
        """Banded vertical gradient through a list of colours."""
        y1 = self.n - 1 if y1 is None else y1
        x1 = self.n - 1 if x1 is None else x1
        k = len(colors)
        for y in range(y0, y1 + 1):
            t = (y - y0) / max(1, (y1 - y0 + 1))
            self.rect(x0, y, x1, y, colors[min(k - 1, int(t * k))])

    def ellipse(self, cx, cy, rx, ry, c):
        for y in range(self.n):
            for x in range(self.n):
                if ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1.0:
                    self.px(x, y, c)

    def disc(self, cx, cy, r, c):
        self.ellipse(cx, cy, r, r, c)

    def line(self, x0, y0, x1, y1, c):
        n = int(max(abs(x1 - x0), abs(y1 - y0))) + 1
        for k in range(n + 1):
            t = k / max(1, n)
            self.px(int(round(x0 + (x1 - x0) * t)), int(round(y0 + (y1 - y0) * t)), c)

    def poly(self, pts, c):
        for y in range(self.n):
            for x in range(self.n):
                px_, py_ = x + 0.5, y + 0.5
                inside = False
                j = len(pts) - 1
                for i in range(len(pts)):
                    xi, yi = pts[i]
                    xj, yj = pts[j]
                    if (yi > py_) != (yj > py_) and px_ < (xj - xi) * (py_ - yi) / (yj - yi) + xi:
                        inside = not inside
                    j = i
                if inside:
                    self.px(x, y, c)

    def stamp(self, x0, y0, rows, legend):
        for dy, row in enumerate(rows):
            for dx, ch in enumerate(row):
                if ch in legend:
                    self.px(x0 + dx, y0 + dy, legend[ch])

    def speckle(self, x0, y0, x1, y1, colors, density, seed, only=None):
        r = Rnd(seed)
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                if r.f() < density and (only is None or self.g[y][x] == hx(only)):
                    self.px(x, y, colors[r.i(len(colors))])


# ---------------------------------------------------------------------------
# the 50 drawings
# ---------------------------------------------------------------------------
def mona_lisa(c):
    c.vgrad(['#7E8C6A', '#8A8B5E', '#8F7F4E', '#6E6038', '#4E4428'])
    c.rect(0, 9, 4, 11, '#6F8A88'); c.rect(15, 7, 19, 9, '#6F8A88')
    c.ellipse(9.5, 9, 5, 7.5, '#2B2116')          # hair / veil
    c.poly([(2, 20), (4, 14), (7, 12.5), (12, 12.5), (15, 14), (17, 20)], '#2E2618')  # dress
    c.poly([(7, 13), (12, 13), (11, 15), (8, 15)], '#C9A06C')  # neckline
    c.ellipse(9.5, 7.5, 3, 4, '#D9B07A')           # face
    c.px(8, 7, '#3B2A1A'); c.px(11, 7, '#3B2A1A')
    c.px(9, 10, '#A8704A'); c.px(10, 10, '#A8704A')
    c.rect(7, 17, 12, 18, '#D9B07A'); c.rect(8, 17, 11, 17, '#C9A06C')


def starry_night(c):
    c.vgrad(['#1B3570', '#22427F', '#2A4E8C'], 0, 13)
    for k, (cx, cy) in enumerate([(5, 3), (10, 5), (14, 3), (8, 9), (16, 8)]):
        c.disc(cx, cy, 1.4, '#E9E19A'); c.px(cx, cy, '#F7E35A')
    # swirl
    for t in range(0, 60):
        a = t / 60 * 2 * math.pi
        x = 11 + 5 * math.cos(a); y = 7 + 2 * math.sin(a)
        if a < 5.2:
            c.px(int(x), int(y), '#7CA6D8')
    c.disc(17.5, 2.5, 2, '#F2C53D'); c.px(18, 2, '#1B3570'); c.px(18, 3, '#E9E19A')
    c.poly([(0, 14), (6, 12), (12, 13), (20, 11), (20, 20), (0, 20)], '#2B4A7A')
    c.rect(4, 15, 15, 19, '#1E2E4E')
    for x, y in [(5, 16), (7, 17), (9, 16), (11, 17), (13, 16), (6, 18), (12, 18)]:
        c.px(x, y, '#F2C53D')
    c.poly([(9, 15), (10, 11), (11, 15)], '#1E2E4E')
    c.poly([(1.5, 20), (2.5, 8), (3.5, 2), (4.5, 7), (6, 20)], '#1A2614')
    c.line(3, 6, 3, 19, '#2C4422')


def sunflowers(c):
    c.rect(0, 0, 19, 13, '#E5C55A')
    c.rect(0, 14, 19, 19, '#D29A32')
    c.rect(0, 14, 19, 14, '#B87A26')
    c.poly([(6, 19), (6.5, 13), (8, 11), (12, 11), (13.5, 13), (14, 19)], '#E0B24A')
    c.rect(6, 15, 13, 15, '#3E64A8')
    for cx, cy, r in [(5, 4, 2.2), (10, 3, 2.3), (15, 5, 2.2), (7, 8, 2.0), (13, 9, 2.0), (3, 9, 1.8), (17, 10, 1.6)]:
        c.disc(cx, cy, r, '#F0A020')
        c.disc(cx, cy, r * 0.45, '#6E3E16')
    for x0, y0 in [(10, 6), (8, 10), (12, 10)]:
        c.line(x0, y0, 10, 11, '#5C7A2A')


def girl_pearl_earring(c):
    c.rect(0, 0, 19, 19, '#17150F')
    c.poly([(5, 19), (7, 14), (13, 13), (16, 16), (17, 19)], '#A8823E')   # jacket
    c.poly([(8, 14), (11, 13.5), (12, 15), (9, 15.5)], '#E8E2D2')          # collar
    c.ellipse(10.5, 9, 3.3, 4.2, '#E6C39C')                                # face
    c.ellipse(9.5, 4.5, 4, 2.6, '#2F5FAE')                                 # turban
    c.rect(7, 5, 12, 5, '#2A4F92')
    c.poly([(12, 3.5), (14.5, 4), (15, 11), (13, 11)], '#E2C25E')          # yellow cloth
    c.px(9, 8, '#2A1E14'); c.px(12, 8, '#2A1E14')
    c.px(10, 11, '#C2503C'); c.px(11, 11, '#C2503C')
    c.px(8, 9, '#C8A07C'); c.px(8, 10, '#C8A07C')
    c.px(8, 12, '#F4F4F0'); c.px(8, 13, '#B8B8B0')                         # pearl


def great_wave(c):
    c.rect(0, 0, 19, 19, '#E8DCBE')
    c.poly([(0, 20), (0, 9), (3, 5), (7, 3), (11, 3), (13, 5), (11, 6), (9, 6), (8, 8), (9, 11), (13, 14), (20, 15), (20, 20)], '#1F3E6E')
    c.poly([(3, 8), (6, 5), (9, 5), (7, 7), (6, 10), (8, 14), (4, 16)], '#4E77A6')
    for x, y in [(7, 3), (9, 3), (11, 3), (12, 4), (13, 5), (11, 5), (10, 6), (8, 2), (10, 2), (12, 3), (13, 6)]:
        c.px(x, y, '#F6F2E6')
    c.poly([(12, 16), (15.5, 12.5), (19, 16)], '#5E7396')
    c.poly([(14.5, 13.5), (15.5, 12.5), (16.5, 13.5)], '#F6F2E6')
    c.poly([(12, 20), (16, 17), (20, 17), (20, 20)], '#2F558A')
    for x, y in [(13, 17), (15, 17), (17, 18), (19, 17)]:
        c.px(x, y, '#F6F2E6')
    c.line(2, 15, 8, 13, '#D8C9A0')
    c.disc(17, 2, 1, '#B0A28A')


def the_scream(c):
    bands = ['#E58A2E', '#D0502A', '#E8A64A', '#C9402A', '#E07A30']
    for y in range(0, 9):
        for x in range(N):
            k = int((y + 1.5 * math.sin(x / 3.0)) / 2) % len(bands)
            c.px(x, y, bands[k])
    for y in range(8, 14):
        for x in range(N):
            c.px(x, y, '#2E4478' if (x + y) % 5 else '#4A6A9A')
    c.poly([(0, 20), (0, 13), (20, 9), (20, 20)], '#9A6A3E')
    c.line(0, 14, 20, 10, '#6E4626'); c.line(0, 16, 20, 12, '#6E4626')
    c.poly([(7, 20), (8, 15), (12, 15), (13, 20)], '#2A2834')
    c.ellipse(10, 12, 2.2, 3, '#DCCDA0')
    c.px(9, 11, '#2A2834'); c.px(11, 11, '#2A2834'); c.px(10, 13, '#2A2834'); c.px(10, 14, '#2A2834')
    c.line(7, 11, 7, 15, '#DCCDA0'); c.line(13, 11, 13, 15, '#DCCDA0')
    c.px(3, 12, '#2A2834'); c.px(3, 13, '#2A2834'); c.px(5, 12, '#2A2834'); c.px(5, 13, '#2A2834')


def water_lilies(c):
    c.rect(0, 0, 19, 19, '#3F7090')
    c.speckle(0, 0, 19, 19, ['#5E8EB0', '#8DB4CE', '#2E5A78'], 0.35, 7)
    c.rect(0, 0, 19, 1, '#4E7A5A'); c.speckle(0, 0, 19, 2, ['#6A9A60', '#3E6A44'], 0.5, 9)
    for cx, cy, rx in [(4, 6, 2.6), (12, 5, 3.0), (17, 9, 2.4), (7, 12, 3.2), (14, 15, 2.8), (3, 17, 2.4), (10, 18, 2.0)]:
        c.ellipse(cx, cy, rx, rx * 0.55, '#5C8C46')
        c.px(int(cx), int(cy), '#E79CB2'); c.px(int(cx) + 1, int(cy), '#F4D0DA')


def ninth_wave(c):
    for y in range(12):
        for x in range(N):
            d = math.hypot(x - 10, (y - 6) * 1.4)
            c.px(x, y, '#F2D27A' if d < 3 else '#E8A85A' if d < 6 else '#C9774A' if d < 9 else '#8E5A4A')
    c.disc(10, 6, 1.5, '#FBEFC0')
    c.rect(0, 11, 19, 19, '#1F5A50')
    c.poly([(0, 12), (5, 7), (9, 9), (12, 13), (6, 14), (0, 16)], '#2E7A6A')
    c.poly([(3, 9), (5, 7), (8, 8), (5, 10)], '#9CCAB8')
    c.poly([(11, 20), (16, 12), (20, 11), (20, 20)], '#2A6E60')
    c.line(14, 14, 18, 12, '#9CCAB8')
    c.speckle(0, 14, 19, 19, ['#3A8A78', '#9CCAB8', '#173E38'], 0.3, 3)
    c.line(8, 16, 11, 10, '#3A2A22'); c.rect(7, 16, 11, 17, '#3A2A22')
    for x in (8, 9, 10):
        c.px(x, 15, '#D8A070')


def morning_pine_forest(c):
    c.vgrad(['#B8C4A0', '#A8B892', '#94A884', '#7E9670'], 0, 12)
    for x, w, col in [(1, 2, '#3A4A2E'), (5, 1, '#4E5E3A'), (13, 2, '#3A4A2E'), (17, 2, '#2E3E24')]:
        c.rect(x, 0, x + w - 1, 19, col)
    c.speckle(0, 0, 19, 6, ['#4E6A3A', '#5E7A46'], 0.35, 4)
    c.rect(0, 13, 19, 19, '#4E5E36'); c.speckle(0, 13, 19, 19, ['#6E7A44', '#3A4A2A'], 0.3, 5)
    c.poly([(3, 15), (16, 9), (17, 10.5), (4, 16.5)], '#6E5034')
    c.poly([(15, 9.5), (17, 6), (18, 6.5), (16.5, 10)], '#8A6A44')
    for cx, cy in [(7, 13.5), (11, 12), (14, 15.5)]:
        c.ellipse(cx, cy, 1.5, 1.1, '#4A3020'); c.px(int(cx) + 1, int(cy) - 1, '#4A3020')
    c.ellipse(4, 17, 1.6, 1.2, '#5A3A24')


def night_watch(c):
    c.rect(0, 0, 19, 19, '#2A1E12')
    c.speckle(0, 0, 19, 10, ['#3E2C18', '#4A3820'], 0.3, 11)
    c.line(14, 0, 8, 10, '#5A4A30'); c.line(17, 1, 13, 9, '#5A4A30'); c.line(3, 0, 5, 9, '#5A4A30')
    for x, y in [(2, 7), (4, 6), (15, 6), (17, 7), (6, 6)]:
        c.disc(x, y, 0.8, '#C8A070')
    c.poly([(7, 20), (7.5, 11), (10.5, 11), (11, 20)], '#141210')       # captain
    c.line(8, 12, 10, 16, '#B03020'); c.line(8, 13, 10, 17, '#B03020')
    c.disc(9, 9.5, 1.2, '#D8B080'); c.rect(8, 8, 10, 8, '#141210')
    c.poly([(12, 20), (12.5, 11.5), (15, 11.5), (15.5, 20)], '#D8B04A')  # lieutenant
    c.disc(13.8, 10, 1.1, '#E0BA88'); c.rect(12, 8, 15, 8, '#E8D8A8')
    c.poly([(3, 20), (3.5, 13), (5.5, 13), (6, 20)], '#E0C060')          # girl
    c.disc(4.5, 12, 1, '#F0D0A0')


def hunters_in_snow(c):
    c.vgrad(['#9EAE9E', '#AAB8A8', '#B8C4B4'], 0, 7)
    c.poly([(9, 8), (12, 4), (14, 6), (16, 3), (19, 7), (20, 8)], '#E8EEEA')
    c.rect(0, 8, 19, 19, '#8EA8A0')
    c.rect(6, 10, 19, 11, '#9CB8B4'); c.rect(9, 13, 19, 14, '#9CB8B4')
    c.poly([(0, 20), (0, 8), (4, 9), (9, 13), (12, 20)], '#ECEEEA')
    for x, y in [(12, 11), (15, 10), (17, 13), (14, 14), (11, 14)]:
        c.px(x, y, '#2A2A2A')
    for x0 in (2, 6):
        c.line(x0, 2, x0 + 1, 12, '#2E2620')
        c.line(x0, 5, x0 - 2, 2, '#2E2620'); c.line(x0, 6, x0 + 2, 3, '#2E2620')
    for x, y in [(1, 13), (3, 14), (5, 15)]:
        c.rect(x, y, x, y + 2, '#2A221C'); c.px(x, y - 1, '#5A4030')
    for x, y in [(2, 17), (4, 18), (6, 17)]:
        c.px(x, y, '#5A4030')
    c.rect(16, 15, 19, 17, '#6A3A2A'); c.px(17, 15, '#ECEEEA')


def wanderer_fog(c):
    c.vgrad(['#C0C8D0', '#D2D8DC', '#C4CAD0', '#B0B8C0'])
    c.poly([(0, 9), (4, 6), (7, 8), (11, 5), (14, 7), (20, 5), (20, 10), (0, 11)], '#9AA4B0')
    c.speckle(0, 10, 19, 16, ['#E4E8EA', '#A8B0B8'], 0.25, 23)
    c.poly([(4, 20), (7, 15), (10, 14), (14, 16), (17, 20)], '#2C2824')
    c.poly([(8.5, 15), (9, 8), (11, 8), (11.5, 15)], '#1E2620')
    c.disc(10, 6.8, 1.2, '#8A5A3A')
    c.line(8, 10, 7, 14, '#1E2620'); c.line(12, 10, 13, 13, '#5A4A3A')


def luncheon_boating_party(c):
    c.rect(0, 0, 19, 19, '#5E8A4E')
    for x in range(0, 20, 2):
        c.rect(x, 0, x, 2, '#E8862E'); c.rect(x + 1, 0, x + 1, 2, '#F2EAD8')
    c.speckle(0, 3, 19, 9, ['#7EA65E', '#E8E0C8', '#4A6E3A'], 0.4, 27)
    c.rect(4, 12, 15, 15, '#F2F0E8'); c.speckle(5, 12, 14, 13, ['#B03A3A', '#3A5A9A', '#E8C060'], 0.4, 29)
    for cx, hat, body in [(3, '#E8D070', '#F2F0E8'), (8, '#2A2A2A', '#2A2A3A'), (12, '#E8D070', '#3A4A7A'), (17, '#E8D070', '#F2F0E8')]:
        c.disc(cx, 8, 1.2, '#E8BC98')
        c.rect(cx - 1, 7, cx + 1, 7, hat)
        c.poly([(cx - 2, 13), (cx - 1.5, 9.5), (cx + 1.5, 9.5), (cx + 2, 13)], body)
    c.rect(0, 16, 19, 19, '#4A3A2E'); c.disc(3, 16, 1, '#2A2A2A')


def grande_jatte(c):
    c.rect(0, 0, 19, 5, '#B8D4C8'); c.rect(0, 0, 4, 19, '#6E9EC4')
    c.rect(5, 6, 19, 19, '#6E9A3A'); c.rect(5, 6, 19, 9, '#4E7A2E')
    c.speckle(0, 0, 19, 19, ['#E8D870', '#9AC060', '#3E6A2A', '#88B8D8'], 0.25, 31)
    c.rect(6, 0, 6, 12, '#3E3A2A'); c.speckle(5, 0, 19, 4, ['#3E6A2A', '#5A8A3A'], 0.6, 33)
    c.poly([(13, 20), (14, 10), (16, 10), (19, 14), (19, 20)], '#1E1C1E')
    c.disc(15, 8.5, 1.1, '#2A2620'); c.poly([(12, 7), (15, 4.5), (18, 7)], '#3A2A3A')
    c.line(15, 5, 15, 8, '#3A2A3A')
    c.poly([(8, 20), (8.5, 13), (10.5, 13), (11, 20)], '#2A2A30'); c.disc(9.5, 12, 0.9, '#2A2620')
    c.px(4, 17, '#F2F0E8'); c.px(3, 15, '#E8862E')


def the_kiss(c):
    c.rect(0, 0, 19, 19, '#B8943A')
    c.speckle(0, 0, 19, 19, ['#D8B04A', '#8E7030', '#E8C860'], 0.4, 37)
    c.rect(0, 16, 19, 19, '#3E6A3A'); c.speckle(0, 16, 19, 19, ['#E8D040', '#D84A6A', '#F2F0E8'], 0.35, 39)
    c.ellipse(10, 9, 5.5, 8, '#E2BC3A')
    c.poly([(5, 15), (6, 6), (9, 3), (10, 9), (9, 17)], '#D8AE30')
    for x, y in [(6, 7), (7, 10), (6, 13), (8, 5), (8, 12)]:
        c.rect(x, y, x, y + 1, '#1E1E1E'); c.px(x + 1, y, '#F2F0E8')
    for x, y in [(11, 11), (13, 13), (12, 15), (14, 10)]:
        c.px(x, y, '#D84A6A'); c.px(x + 1, y, '#5A7AC0')
    c.ellipse(11.5, 5.5, 1.5, 1.8, '#F0D4B8')
    c.ellipse(9.5, 3.5, 1.5, 1.4, '#2A2018')
    c.poly([(12.5, 6), (13, 9), (15, 12), (14, 9)], '#C8783A')


def sistine_madonna(c):
    c.rect(0, 0, 19, 19, '#D8D0B0')
    c.speckle(0, 0, 19, 16, ['#E8E0C8', '#C8C0A0'], 0.3, 47)
    c.poly([(0, 0), (6, 0), (3, 10), (0, 12)], '#4E6E3A'); c.poly([(14, 0), (20, 0), (20, 12), (17, 10)], '#4E6E3A')
    c.line(0, 0, 19, 0, '#3A2E20')
    c.poly([(5, 19), (7, 7), (10, 4), (13, 7), (15, 19)], '#2A4A8E')
    c.poly([(8, 19), (8.5, 9), (11.5, 9), (12, 19)], '#A83A2A')
    c.ellipse(10, 4.5, 1.4, 1.8, '#E8C8A8'); c.ellipse(10, 3.6, 1.6, 1.2, '#6A4A2A'); c.ellipse(10, 4.8, 1.1, 1.3, '#E8C8A8')
    c.ellipse(11, 9, 2.2, 1.6, '#F0D4B4')
    c.rect(0, 17, 19, 19, '#5A4A3A')
    c.disc(6, 16, 1.2, '#F0D0B0'); c.disc(13.5, 16, 1.2, '#F0D0B0'); c.px(5, 15, '#C8A060'); c.px(14, 15, '#C8A060')


def last_supper(c):
    c.rect(0, 0, 19, 19, '#5A4632')
    c.poly([(0, 0), (20, 0), (14, 6), (6, 6)], '#6E5A40')
    c.poly([(0, 0), (6, 6), (6, 11), (0, 14)], '#4A3A28'); c.poly([(20, 0), (14, 6), (14, 11), (20, 14)], '#4A3A28')
    c.rect(6, 6, 14, 11, '#7E6A4A')
    c.rect(9, 6, 11, 9, '#B8D0D8'); c.rect(7, 7, 7, 9, '#A8C0C8'); c.rect(13, 7, 13, 9, '#A8C0C8')
    for k, col in enumerate(['#8A3A2A', '#3A5A8A', '#C8A04A', '#4A7A4A', '#8A3A2A', '#3A5A8A', '#A83A2A',
                             '#3A5A8A', '#C8A04A', '#4A7A4A', '#8A5A3A', '#3A5A8A', '#8A3A2A']):
        x = 1 + k * 1.4 + (0.6 if k >= 7 else 0)
        c.rect(int(x), 11, int(x), 12, col)
        c.px(int(x), 10, '#E0B890')
    c.rect(9, 10, 10, 12, '#C82E2E'); c.px(10, 11, '#2A4A9A')
    c.rect(0, 13, 19, 14, '#F0ECE0'); c.rect(1, 15, 18, 19, '#3E3226')


def arnolfini_portrait(c):
    c.rect(0, 0, 19, 19, '#5A4632')
    c.rect(0, 0, 3, 12, '#C8B07A'); c.rect(0, 13, 19, 19, '#8A6A44')
    c.rect(14, 4, 19, 16, '#9A2420')
    c.disc(10, 6, 1.6, '#8A8A7A'); c.disc(10, 6, 1, '#C8C8B8')
    c.line(8, 0, 12, 0, '#D8B04A'); c.px(10, 1, '#D8B04A')
    c.poly([(4, 18), (5, 9), (8.5, 9), (9, 18)], '#2A1A16'); c.ellipse(6.8, 7.5, 1.1, 1.4, '#E0C8A8')
    c.ellipse(6.8, 5.6, 2.3, 1.2, '#141010'); c.rect(6, 4, 7, 5, '#141010')
    c.poly([(10, 18), (11, 10), (14, 10), (16, 18)], '#2E6E3A'); c.ellipse(12.5, 8.4, 1.1, 1.3, '#E8D0B4')
    c.rect(11, 7, 14, 7, '#F2F0E8')
    c.px(9, 11, '#E0C8A8'); c.px(10, 11, '#E8D0B4')
    c.rect(8, 18, 9, 18, '#7A5A3A')


def milkmaid(c):
    c.rect(0, 0, 19, 19, '#C8C0A4')
    c.rect(1, 1, 5, 7, '#E8E8D8'); c.rect(3, 1, 3, 7, '#8A8A7A'); c.rect(1, 4, 5, 4, '#8A8A7A')
    c.speckle(0, 0, 19, 12, ['#B8B094', '#D8D0B4'], 0.2, 59, only='#C8C0A4')
    c.poly([(8, 19), (9, 8), (14, 8), (15, 19)], '#2E4E8E')
    c.poly([(8.5, 13), (9, 6), (14, 6), (14.5, 13)], '#D8B03A')
    c.disc(11.5, 4, 1.4, '#E8C8A0'); c.rect(10, 2, 13, 2, '#F2F0E8'); c.px(10, 3, '#F2F0E8')
    c.rect(7, 9, 9, 9, '#D8B03A'); c.rect(8, 10, 9, 11, '#7A4A2A')
    c.px(8, 12, '#F2F0E8'); c.px(8, 13, '#F2F0E8')
    c.poly([(0, 19), (0, 13), (8, 12), (9, 19)], '#3A5A8A')
    c.rect(1, 11, 4, 12, '#B8823A'); c.px(2, 11, '#E8D8A0'); c.rect(5, 12, 7, 13, '#7A4A2A')


def view_of_delft(c):
    c.vgrad(['#8AA8C8', '#A8C0D8', '#C8D8E4'], 0, 9)
    c.ellipse(5, 3, 4, 1.6, '#E8ECF0'); c.ellipse(14, 5, 5, 1.6, '#D8E0E8'); c.ellipse(11, 2, 3, 1, '#6A7A8E')
    c.rect(0, 9, 19, 11, '#8A5A3A')
    for x, h, col in [(1, 7, '#A8482E'), (4, 6, '#3A4A6A'), (7, 8, '#9A5A3A'), (10, 5, '#5A6A8A'), (13, 7, '#A8482E'), (16, 6, '#7A4A2E')]:
        c.rect(x, h, x + 2, 9, col)
    c.rect(11, 3, 11, 5, '#5A6A8A'); c.rect(17, 7, 17, 11, '#F0D890')
    c.rect(0, 12, 19, 16, '#5A7480'); c.speckle(0, 12, 19, 16, ['#7A929A', '#3E5660'], 0.2, 61)
    c.rect(0, 17, 19, 19, '#C8A870'); c.px(4, 17, '#2A2A3A'); c.px(5, 17, '#2A4A8A')


def goldfinch(c):
    c.rect(0, 0, 19, 19, '#D8CCA6')
    c.speckle(0, 0, 19, 19, ['#CCC098', '#E0D6B4'], 0.25, 67)
    c.rect(4, 2, 15, 3, '#7A5A34'); c.rect(14, 3, 15, 18, '#6E5030'); c.rect(4, 3, 4, 5, '#7A5A34')
    c.rect(11, 9, 15, 10, '#7A5A34')
    c.ellipse(10, 7, 2.4, 1.8, '#9A8A6A'); c.ellipse(9.5, 7.5, 1.6, 1.4, '#D8C8A0')
    c.disc(11.5, 5.5, 1.2, '#2A2620'); c.px(12, 6, '#C8302A'); c.px(12, 5, '#F2F0E8')
    c.rect(7, 7, 9, 7, '#F2D030'); c.px(8, 8, '#2A2620'); c.px(7, 8, '#F2F0E8')
    c.line(9, 9, 11, 9, '#6A5030')
    for y in range(10, 18, 2):
        c.px(10, y, '#8A8A84')


def las_meninas(c):
    c.rect(0, 0, 19, 19, '#3A3026')
    c.rect(0, 0, 4, 19, '#5A4632')
    c.rect(12, 4, 13, 7, '#E8D8A0'); c.rect(9, 3, 10, 4, '#6A5A4A')
    c.poly([(7, 19), (8, 11), (12, 11), (13, 19)], '#E4DCC8'); c.disc(10, 9.5, 1.1, '#F0D8C0'); c.rect(9, 8, 11, 8, '#E8D090')
    c.poly([(3, 19), (4, 13), (6.5, 13), (7, 19)], '#6A4E4A'); c.disc(5, 12, 1, '#E8C8B0')
    c.poly([(13, 19), (14, 13), (16, 13), (17, 19)], '#4A4A5A'); c.disc(15, 12, 1, '#E8C8B0')
    c.poly([(4, 13), (5, 7), (7, 7), (7, 13)], '#141210'); c.disc(6, 6, 1, '#D8B898')
    c.rect(16, 17, 19, 18, '#7A5A3A'); c.px(16, 16, '#7A5A3A')


def basket_of_fruit(c):
    c.rect(0, 0, 19, 19, '#D8C88E')
    c.rect(0, 16, 19, 19, '#B09A64')
    c.poly([(4, 16), (3, 12), (16, 12), (15, 16)], '#9A6E30')
    for x in range(4, 16, 2):
        c.line(x, 12, x, 16, '#7A5020')
    c.disc(6, 10, 2, '#C83A24'); c.disc(9, 9, 1.8, '#E0C04A'); c.disc(13, 10, 2, '#8AA83A')
    c.disc(11, 11, 1.4, '#6A2A5A'); c.disc(10, 12, 1, '#6A2A5A'); c.disc(4, 11, 1.2, '#E8A040')
    c.poly([(5, 7), (8, 4), (9, 6)], '#5A7A30'); c.poly([(12, 7), (16, 3), (15, 7)], '#4A6A2A'); c.poly([(15, 9), (19, 7), (17, 11)], '#6A7A3A')
    c.px(10, 7, '#3A3020'); c.px(16, 4, '#8A6A3A')


def the_swing(c):
    c.rect(0, 0, 19, 19, '#3E5A2E')
    c.speckle(0, 0, 19, 19, ['#5A7A3A', '#2A3E20', '#7A9A4A'], 0.45, 71)
    c.ellipse(11, 7, 5, 4, '#D8D8B0'); c.speckle(7, 4, 15, 10, ['#E8E8C8', '#B8C8A0'], 0.4, 73)
    c.line(9, 0, 10, 9, '#4A3A2A'); c.line(15, 0, 12, 9, '#4A3A2A')
    c.poly([(8, 11), (10, 8), (13, 9), (14, 12), (11, 13)], '#EAA2A6')
    c.disc(11.5, 7, 1, '#F2D8C0'); c.px(11, 6, '#E8D090')
    c.px(15, 11, '#EAA2A6'); c.px(16, 5, '#EAA2A6')
    c.poly([(0, 20), (3, 15), (7, 17), (5, 20)], '#5A6A3A'); c.px(3, 16, '#E8C8A8')


def magdalene_flame(c):
    c.rect(0, 0, 19, 19, '#120E0A')
    c.disc(5, 8, 3.2, '#2A1E12')
    c.rect(5, 9, 5, 12, '#E8E0C8'); c.px(5, 7, '#F8E070'); c.px(5, 8, '#F2A030'); c.px(5, 6, '#E8C060')
    c.rect(4, 13, 6, 13, '#6A4A2A')
    c.poly([(9, 19), (10, 10), (14, 8), (17, 11), (18, 19)], '#B8382A')
    c.poly([(10, 12), (11, 7), (14, 7), (15, 11)], '#E8D0B0')
    c.ellipse(13, 4.5, 1.6, 2, '#E0A878'); c.ellipse(14, 4, 1.4, 2.4, '#2A1A10')
    c.ellipse(9.5, 13.5, 1.6, 1.4, '#E8D8B8'); c.px(9, 13, '#3A2A1A'); c.px(10, 13, '#3A2A1A')
    c.line(10, 11, 11, 13, '#E0A878')


def red_fuji(c):
    c.vgrad(['#2E5E9A', '#3E72AA', '#5A8EBE', '#88B0D0'], 0, 19)
    for y, x0, x1 in [(2, 2, 8), (3, 13, 18), (5, 0, 5), (6, 14, 19), (4, 7, 11)]:
        c.rect(x0, y, x1, y, '#F2F0E8')
    c.poly([(0, 20), (8.5, 5), (11.5, 5), (20, 20)], '#A83A22')
    c.poly([(8.5, 5), (11.5, 5), (13, 8), (12, 7), (10.5, 9), (9, 7), (7.5, 8)], '#3A2A24')
    c.line(9, 8, 9, 10, '#3A2A24'); c.line(11, 8, 12, 11, '#3A2A24')
    c.poly([(0, 20), (0, 16), (8, 17), (16, 15), (20, 16), (20, 20)], '#3E6E3A')
    c.speckle(0, 16, 19, 19, ['#2A4E2A', '#5A8A4A'], 0.4, 79)


def sudden_shower(c):
    c.vgrad(['#3A3E44', '#5A5E64', '#8A8E90', '#C8C8C0'], 0, 9)
    c.rect(0, 10, 19, 19, '#5A8A86')
    c.rect(0, 9, 19, 9, '#3E5A50')
    c.poly([(0, 12), (20, 7), (20, 9), (0, 14)], '#8A6A44')
    for x in range(1, 20, 3):
        c.line(x, 12 - x * 0.25, x, 14 - x * 0.25 + 1, '#5A4630')
    for x, y, col in [(5, 10, '#2A2A2A'), (8, 9, '#3A3A4A'), (14, 8, '#2A2A2A')]:
        c.rect(x - 1, y - 1, x + 1, y - 1, '#2E3A2E'); c.px(x, y, col)
    for k in range(0, 40, 3):
        c.line(k % 20, 0, (k % 20) - 3, 19, '#2E3238') if k % 2 else None


def plum_park(c):
    c.vgrad(['#C2382A', '#D85A3A', '#E8A070', '#F2E0C0'], 0, 12)
    c.rect(0, 13, 19, 19, '#7EA85A')
    c.poly([(0, 20), (0, 16), (6, 11), (10, 9), (14, 6), (19, 3), (19, 5), (14, 9), (8, 13), (3, 20)], '#2E2420')
    c.line(10, 9, 9, 3, '#2E2420'); c.line(14, 6, 16, 10, '#2E2420'); c.line(6, 11, 4, 7, '#2E2420')
    for x, y in [(9, 3), (8, 5), (10, 6), (16, 10), (15, 8), (4, 7), (5, 9), (12, 7), (17, 4), (18, 6), (7, 10), (11, 4)]:
        c.px(x, y, '#F8F4F0'); c.px(x + 1, y, '#F0C8D0')
    for x in (5, 9, 13, 17):
        c.rect(x, 14, x, 16, '#3E3A2E'); c.px(x, 13, '#F0C8D0')


def kirifuri_waterfall(c):
    c.rect(0, 0, 19, 19, '#3E6A6E')
    c.poly([(0, 0), (7, 0), (8, 20), (0, 20)], '#2E5458'); c.poly([(13, 0), (20, 0), (20, 20), (12, 20)], '#4E7E6E')
    c.speckle(0, 0, 19, 19, ['#5E8E7E', '#1E3E44', '#7EA88E'], 0.25, 83)
    c.rect(8, 0, 11, 17, '#E8EEF0')
    for x in (8, 10):
        for y in range(0, 17, 2):
            c.px(x, y, '#9EC0D0')
    c.rect(6, 17, 14, 19, '#C8DCE0')
    for x in (3, 15, 17):
        c.px(x, 18, '#2A2A2A'); c.px(x, 17, '#E8C8A0')


def fighting_temeraire(c):
    c.vgrad(['#7A8EA8', '#B8B4A8', '#E8C88A', '#F0A050', '#C86A3A'], 0, 11)
    c.disc(16, 9, 1.6, '#E8502A')
    c.rect(0, 12, 19, 19, '#8A8070'); c.speckle(0, 12, 19, 19, ['#E8B060', '#5A5A60', '#C8A070'], 0.3, 89)
    c.rect(2, 10, 9, 12, '#E2DCC8'); c.rect(3, 3, 3, 10, '#E2DCC8'); c.rect(6, 2, 6, 10, '#E2DCC8'); c.rect(8, 5, 8, 10, '#E2DCC8')
    c.line(1, 5, 9, 4, '#C8C2B0')
    c.rect(9, 11, 13, 12, '#2A2220'); c.rect(11, 8, 11, 10, '#2A2220'); c.disc(11, 6, 1.4, '#4A3A34')


def hay_wain(c):
    c.vgrad(['#7EA0C8', '#A8C0D8', '#D8DCDA'], 0, 11)
    c.ellipse(10, 3, 5, 1.8, '#F2F2EE'); c.ellipse(4, 6, 3, 1.2, '#B8B8B8')
    c.rect(0, 0, 3, 13, '#3E5A2E'); c.speckle(0, 0, 4, 13, ['#2E4A22', '#5A7A3A'], 0.4, 97)
    c.rect(1, 8, 4, 12, '#C8B49A'); c.poly([(0.5, 8), (2.5, 6), (4.5, 8)], '#8A4A2E')
    c.ellipse(16, 5, 5, 5.5, '#3E5A2E'); c.speckle(11, 0, 19, 11, ['#2E4A22', '#5A7A3A'], 0.4, 101, only='#3E5A2E')
    c.rect(0, 12, 19, 13, '#6E8A4A'); c.rect(0, 14, 19, 19, '#5A6E60')
    c.speckle(0, 14, 19, 19, ['#8AA0A0', '#3E4E44'], 0.25, 103)
    c.rect(7, 12, 11, 14, '#5A3A22'); c.disc(8, 15, 1, '#3A2A1A'); c.disc(11, 15, 1, '#3A2A1A')
    c.rect(12, 13, 14, 14, '#6A4A30'); c.px(14, 12, '#6A4A30')


def third_of_may(c):
    c.rect(0, 0, 19, 19, '#1C1A1E')
    c.poly([(0, 10), (6, 5), (12, 8), (12, 20), (0, 20)], '#3A3426')
    c.rect(7, 14, 10, 16, '#E8D890'); c.disc(8.5, 14, 2.5, '#6A5A34'); c.rect(7, 14, 10, 16, '#F2E8A0')
    c.poly([(4, 20), (4.5, 10), (7.5, 10), (8, 20)], '#F2EEE0')
    c.rect(4, 15, 8, 19, '#D8B040')
    c.line(4, 10, 2, 6, '#F2EEE0'); c.line(7, 10, 9, 6, '#F2EEE0')
    c.disc(6, 8.8, 1, '#A87A5A'); c.px(6, 8, '#1C1A1E')
    for x in (12, 14, 16, 18):
        c.poly([(x - 1, 20), (x - 0.5, 10), (x + 1.2, 10), (x + 1.5, 20)], '#3A3A2E')
        c.px(x, 9, '#2A2A2A'); c.line(x - 1, 11, x - 4, 12, '#8A8A80')
    c.poly([(0, 20), (1, 15), (4, 17), (3, 20)], '#7A2A20')


def moonlit_dnieper(c):
    c.vgrad(['#0E1A1E', '#16282C', '#1E3A3A', '#2A4E46'], 0, 11)
    c.ellipse(9, 4, 4, 2.2, '#2E5A4E'); c.disc(9, 4, 1.3, '#E8F4C8'); c.px(9, 4, '#FFFFF0')
    c.ellipse(4, 2, 3, 1, '#1A3030'); c.ellipse(15, 6, 4, 1, '#1A3030')
    c.rect(0, 11, 19, 15, '#2A4A44')
    c.rect(8, 11, 10, 15, '#C8E0A8'); c.px(9, 12, '#F0FAD8'); c.px(9, 14, '#F0FAD8')
    c.speckle(0, 11, 19, 15, ['#7EA88A'], 0.12, 107)
    c.poly([(0, 20), (0, 13), (5, 14), (12, 17), (20, 15), (20, 20)], '#141A12')
    c.poly([(14, 11), (20, 10), (20, 12)], '#141A12')


def impression_sunrise(c):
    c.vgrad(['#8A9CAC', '#7E92A4', '#76889A', '#6A8090'])
    c.speckle(0, 0, 19, 19, ['#9AAAB8', '#5E7488', '#A89A98'], 0.3, 109)
    c.disc(12, 6, 1.3, '#F06A2A')
    c.ellipse(12, 6, 3, 1.4, '#C88A7A'); c.disc(12, 6, 1.1, '#F06A2A')
    for y in (10, 12, 14, 16):
        c.rect(11, y, 13, y, '#E8742E'); c.px(12 + (y % 3) - 1, y + 1, '#F08A3A')
    c.rect(5, 13, 7, 13, '#2E3A48'); c.px(6, 12, '#2E3A48')
    c.rect(1, 16, 3, 16, '#2A3440'); c.rect(15, 11, 16, 11, '#4E5E70')
    c.line(2, 3, 2, 9, '#5E6E80'); c.line(17, 2, 17, 8, '#5E6E80'); c.line(4, 5, 4, 9, '#5E6E80')


def woman_parasol(c):
    c.vgrad(['#6E9ACA', '#8EB2D8', '#B8D0E6', '#D8E4EE'], 0, 13)
    c.ellipse(14, 4, 4, 2, '#F2F2EE'); c.ellipse(5, 9, 5, 1.6, '#E8ECEE')
    c.poly([(0, 20), (0, 15), (8, 13), (14, 15), (20, 14), (20, 20)], '#8AA84E')
    c.speckle(0, 14, 19, 19, ['#C8C860', '#5A7A3A', '#E8E0A0'], 0.35, 113)
    c.poly([(6, 5), (10, 2), (14, 4), (12, 6), (8, 6)], '#4E7A4A'); c.line(10, 5, 10, 10, '#3A3A2A')
    c.poly([(8, 17), (9, 8), (12, 8), (13, 17)], '#F2F0EA'); c.speckle(8, 9, 12, 16, ['#C8D0D8'], 0.3, 117)
    c.disc(10.5, 7, 1, '#D8B8A0'); c.px(11, 8, '#C8A860')
    c.poly([(15, 17), (15.5, 13), (17, 13), (17.5, 17)], '#E8E0D0'); c.disc(16.2, 12.3, 0.7, '#E8C098')


def paris_rainy_day(c):
    c.vgrad(['#B8BCC0', '#C8CACA'], 0, 8)
    c.rect(0, 2, 8, 10, '#D8C8A8'); c.rect(12, 0, 19, 9, '#C8B898')
    for x in (1, 3, 5, 7, 13, 15, 17):
        for y in (3, 6):
            c.px(x, y, '#6A6A6E')
    c.rect(0, 10, 19, 19, '#8A8A86'); c.speckle(0, 10, 19, 19, ['#9E9E98', '#727270'], 0.3, 127)
    c.rect(9, 3, 9, 15, '#2A2E30'); c.rect(8, 3, 10, 3, '#2A2E30')
    c.ellipse(15, 8, 3.5, 1.5, '#2A2A2E'); c.rect(15, 9, 15, 10, '#2A2A2E')
    c.poly([(13, 19), (13.5, 11), (15, 11), (15, 19)], '#1E1E22'); c.poly([(15, 19), (15, 11), (17, 11), (17.5, 19)], '#3A3436')
    c.disc(14.2, 10.5, 0.7, '#E8C8A8'); c.disc(16, 10.5, 0.7, '#E8C8A8')
    c.ellipse(4, 11, 2, 0.8, '#2A2A2E'); c.rect(4, 12, 4, 14, '#2A2A2E')


def cafe_terrace(c):
    c.vgrad(['#1E2E6A', '#24387A'], 0, 19)
    for x, y in [(12, 1), (15, 3), (17, 1), (13, 5), (18, 6), (16, 8)]:
        c.px(x, y, '#F2E8A0')
    c.rect(14, 0, 19, 0, '#2A3A7A')
    c.rect(0, 0, 3, 19, '#5A4A3A'); c.rect(15, 9, 19, 19, '#3A3A4E')
    c.poly([(3, 4), (12, 2), (11, 6), (3, 8)], '#E8B830')
    c.rect(3, 8, 11, 15, '#E8C850'); c.speckle(3, 8, 11, 15, ['#F2D870', '#D8A830'], 0.3, 131)
    c.poly([(0, 20), (3, 15), (14, 15), (20, 20)], '#D8903A'); c.speckle(0, 15, 19, 19, ['#E8A850', '#B87030', '#5A6A9A'], 0.3, 133)
    for x in (5, 7, 9):
        c.rect(x, 12, x + 1, 12, '#F2F0E8'); c.px(x, 13, '#3A3A3A')
    c.px(13, 16, '#2A2A2A'); c.px(13, 15, '#2A2A2A')


def bedroom_arles(c):
    c.rect(0, 0, 19, 12, '#6A8AC2')
    c.poly([(0, 20), (0, 12), (20, 12), (20, 20)], '#B8955E')
    c.poly([(0, 13), (8, 12), (6, 20), (0, 20)], '#A07E48')
    c.rect(8, 2, 11, 6, '#7EAA62'); c.line(9, 2, 9, 6, '#3E5A2E'); c.line(10, 2, 10, 6, '#3E5A2E')
    c.rect(2, 3, 4, 5, '#D8B060'); c.rect(15, 3, 17, 5, '#C88A3A'); c.rect(13, 1, 14, 3, '#E8D8A8')
    c.poly([(12, 20), (13, 9), (19, 9), (19, 20)], '#E0A83A')
    c.poly([(13, 20), (14, 12), (19, 12), (19, 20)], '#C83A2A')
    c.rect(14, 10, 18, 11, '#F2F0E8')
    c.rect(2, 12, 4, 12, '#E8B83A'); c.rect(2, 13, 2, 16, '#C8982A'); c.rect(4, 13, 4, 16, '#C8982A'); c.rect(2, 13, 4, 13, '#E8B83A')
    c.rect(6, 9, 8, 9, '#D8A040'); c.rect(6, 10, 6, 12, '#B88030'); c.rect(8, 10, 8, 12, '#B88030')


def sainte_victoire(c):
    c.vgrad(['#8AB0D0', '#A8C4D8', '#C0D4DE'], 0, 8)
    c.poly([(0, 11), (5, 8), (10, 3), (12, 4), (14, 6), (20, 9), (20, 12), (0, 12)], '#8A9AB8')
    c.poly([(10, 3), (12, 4), (13, 7), (11, 6)], '#D8DCE8')
    c.rect(0, 12, 19, 19, '#8AA05A')
    for x0, y0, x1, y1, col in [(0, 12, 5, 14, '#C8A860'), (8, 13, 12, 15, '#D8C080'), (14, 12, 19, 13, '#5E8A4A'),
                                 (2, 16, 7, 18, '#5E8A4A'), (11, 16, 16, 19, '#C8A860'), (16, 15, 19, 16, '#E8C8A0')]:
        c.rect(x0, y0, x1, y1, col)
    c.speckle(0, 11, 19, 19, ['#4E7A3E', '#E8D8A8', '#A87A4A'], 0.2, 137)
    c.rect(2, 2, 2, 12, '#4A3A2A'); c.ellipse(2, 2, 2, 1.5, '#3E6A3A')


def tahitian_women(c):
    c.rect(0, 0, 19, 5, '#3E7A6A'); c.rect(0, 5, 19, 19, '#E0A878')
    c.speckle(0, 5, 19, 19, ['#D89060', '#E8B888'], 0.3, 139)
    c.rect(0, 4, 19, 5, '#F2E8D8')
    c.poly([(1, 19), (2, 11), (5, 9), (8, 11), (9, 19)], '#E890A6')
    c.disc(5, 7, 1.8, '#B8783E'); c.ellipse(5, 5.8, 2, 1.2, '#1E1610'); c.rect(3, 6, 3, 11, '#1E1610')
    c.poly([(10, 19), (11, 13), (14, 12), (17, 13), (18, 19)], '#C83A2A'); c.speckle(10, 13, 18, 19, ['#F2F0E8'], 0.25, 141, only='#C83A2A')
    c.poly([(11.5, 13), (12, 9), (16, 9), (16.5, 13)], '#B8783E')
    c.disc(14, 7, 1.7, '#B8783E'); c.ellipse(14, 5.8, 2, 1.2, '#1E1610'); c.px(15, 6, '#F2F0E8')


def tree_of_life(c):
    c.rect(0, 0, 19, 19, '#E8DCB8')
    c.rect(9, 8, 10, 19, '#C8962A')
    for cx, cy, r, d in [(5, 6, 3, 1), (14, 6, 3, -1), (3, 12, 2, 1), (16, 12, 2, -1), (9.5, 3, 2, 1)]:
        for t in range(0, 80):
            a = t / 80 * 4 * math.pi
            rr = r * t / 80
            c.px(int(round(cx + d * rr * math.cos(a))), int(round(cy + rr * math.sin(a))), '#C8962A')
    c.line(10, 9, 6, 6, '#C8962A'); c.line(9, 9, 13, 6, '#C8962A')
    c.disc(15, 4, 1, '#1E1A1A'); c.px(16, 4, '#1E1A1A'); c.px(15, 5, '#1E1A1A')
    c.speckle(0, 0, 19, 19, ['#5E8A6A', '#C83A3A', '#3E5A9A'], 0.06, 149, only='#E8DCB8')
    c.rect(0, 18, 19, 19, '#8AA06A')


def sleeping_gypsy(c):
    c.vgrad(['#1E2E3A', '#2E4450', '#4A6A6A', '#6E8A80'], 0, 12)
    c.disc(15, 3, 1.3, '#F2ECC8')
    c.poly([(0, 13), (4, 11), (8, 12), (14, 11), (20, 12), (20, 13)], '#3A5A6A')
    c.rect(0, 13, 19, 19, '#D8C49A'); c.speckle(0, 13, 19, 19, ['#C8B48A', '#E8D8B0'], 0.25, 151)
    c.poly([(9, 12), (11, 8), (15, 7), (17, 9), (17, 12)], '#C8A060')
    c.disc(10, 8, 1.8, '#A8783A'); c.disc(10, 8, 1, '#C8A060'); c.px(9, 8, '#2A2A2A')
    c.line(17, 9, 18, 6, '#C8A060')
    c.rect(2, 15, 13, 16, '#E8E0D0')
    for x in range(3, 13, 2):
        c.px(x, 15, '#C84A6A'); c.px(x, 16, '#5A6AB0')
    c.disc(1.5, 15.5, 1, '#3A2A2A'); c.ellipse(15, 16.5, 1.6, 1, '#A8783A'); c.px(12, 18, '#4A6AA8')


def tiger_storm(c):
    c.rect(0, 0, 19, 19, '#2E5A2E')
    c.speckle(0, 0, 19, 19, ['#4E8A3A', '#1E3E20', '#7AA84E', '#9AC060'], 0.5, 157)
    c.rect(0, 0, 19, 2, '#7A8A7A')
    for k in range(0, 20, 3):
        c.line(k, 0, k - 5, 19, '#9AA89A')
    c.poly([(4, 16), (6, 10), (11, 9), (15, 11), (16, 16)], '#E0822A')
    c.disc(5.5, 10, 2.2, '#E0822A')
    for x in (8, 10, 12, 14):
        c.line(x, 10, x - 1, 15, '#1E1A14')
    c.px(4, 9, '#F2F0C0'); c.px(6, 9, '#F2F0C0'); c.px(5, 11, '#F2F0E8'); c.px(4, 12, '#F2F0E8')
    c.line(15, 12, 18, 9, '#E0822A')


def blue_horses(c):
    c.rect(0, 0, 19, 19, '#C83A2A')
    c.poly([(0, 6), (6, 2), (12, 4), (20, 1), (20, 7), (0, 9)], '#E8B83A')
    c.rect(0, 15, 19, 19, '#3E8A4A'); c.speckle(0, 14, 19, 19, ['#E8D04A', '#2E6A3A'], 0.25, 163)
    for cx, cy in [(6, 9), (12, 10), (16, 8)]:
        c.ellipse(cx, cy + 1, 3.2, 2.6, '#2A4AB0')
        c.ellipse(cx - 2.5, cy - 1.5, 1.3, 1.8, '#3A5ACA')
        c.line(cx - 2, cy + 3, cx - 2, cy + 6, '#1E3A90'); c.line(cx + 2, cy + 3, cx + 2, cy + 6, '#1E3A90')
    c.ellipse(12, 10.5, 1.5, 1, '#5A7AE0')


def queen_of_sheba(c):
    for y in range(12):
        for x in range(N):
            d = math.hypot(x - 10, (y - 8) * 1.3)
            c.px(x, y, '#FBEFC0' if d < 1.5 else '#F2D898' if d < 4 else '#E0C08A' if d < 7 else '#B8B49A' if d < 10 else '#8EA0B0')
    c.rect(0, 11, 19, 19, '#7A8A84')
    c.rect(9, 11, 11, 19, '#E8D498'); c.speckle(0, 11, 19, 19, ['#C8B880', '#5A6A70'], 0.2, 167)
    c.poly([(0, 19), (0, 2), (5, 2), (6, 16), (6, 19)], '#9A8A70'); c.rect(1, 4, 4, 4, '#6A5E4E'); c.rect(1, 8, 4, 8, '#6A5E4E')
    c.rect(2, 1, 3, 2, '#9A8A70')
    c.poly([(15, 19), (15, 6), (20, 5), (20, 19)], '#7A6E5A'); c.rect(16, 9, 19, 9, '#5A4E40')
    c.rect(12, 3, 12, 11, '#3A3026'); c.line(12, 5, 14, 6, '#3A3026'); c.rect(11, 11, 14, 12, '#4A3A2E')
    c.rect(6, 16, 9, 19, '#8A7A60'); c.px(7, 15, '#C83A2A'); c.px(8, 15, '#2A4A9A')



# ---- replacements (content rating: no nudity), review 2026-12-07 ----
def tower_of_babel(c):
    c.vgrad(['#A8C0D0', '#B8CCD6', '#C8D4D8'], 0, 12)
    c.rect(0, 13, 19, 19, '#6E8A5A')
    c.rect(0, 16, 6, 19, '#4E7090')                                   # harbour
    for k, (x0, x1, y0, col) in enumerate([(3, 16, 15, '#A88E6A'), (4, 15, 12, '#B89C76'), (5, 14, 9, '#C4A882'),
                                           (6, 13, 6, '#CCB28C'), (7, 12, 4, '#D2BA96'), (8, 11, 2, '#D8C2A0')]):
        c.rect(x0, y0, x1, y0 + 2, col)
        for x in range(x0 + 1, x1, 2):
            c.px(x, y0 + 1, '#6A5640')                                  # arches
    c.poly([(8, 2), (9.5, 0.5), (11, 2)], '#B8A080')
    c.rect(13, 13, 19, 14, '#8A6E50')
    c.px(1, 17, '#F2EEE6'); c.px(3, 18, '#F2EEE6')


def vertumnus(c):
    c.rect(0, 0, 19, 19, '#1E2A1A')
    c.ellipse(10, 10, 6, 8, '#C8A040')                                # face of fruit
    c.disc(7.5, 8, 1.6, '#C8402A'); c.disc(12.5, 8, 1.6, '#C8402A')    # apple cheeks
    c.px(7, 7, '#2A1E14'); c.px(12, 7, '#2A1E14')                      # eyes (cherries)
    c.poly([(9, 8), (10, 7), (11, 8), (10.5, 12), (9.5, 12)], '#E8C060')  # pear nose
    c.rect(8, 13, 12, 13, '#B82A2A')                                   # mouth
    c.poly([(4, 4), (8, 1), (12, 1), (16, 4), (14, 5), (6, 5)], '#5E8A2E')  # leaves / grapes crown
    c.speckle(4, 1, 16, 5, ['#6A2A6A', '#8A3A8A', '#A8C050'], 0.35, 61)
    c.poly([(4, 19), (6, 16), (14, 16), (16, 19)], '#3E6A2A')          # cabbage collar
    c.speckle(4, 16, 16, 19, ['#F0E8D0', '#D8A040'], 0.25, 67)


def rooks_returned(c):
    c.vgrad(['#B8C4C8', '#C8D0D0', '#D6DAD4'], 0, 11)
    c.rect(0, 12, 19, 19, '#E8E6E0')                                   # melting snow
    c.speckle(0, 13, 19, 19, ['#8A7A5A', '#A89870'], 0.2, 71, only='#E8E6E0')
    c.rect(0, 15, 6, 17, '#7A8E9A')                                    # meltwater pond
    for x0 in (4, 7, 9):
        c.line(x0, 15, x0 + 1, 2, '#DCD8CC'); c.line(x0 + 1, 15, x0 + 2, 2, '#4A4036')  # birches
    for x, y in [(6, 4), (9, 3), (10, 6), (5, 7)]:
        c.rect(x, y, x + 1, y, '#2A2420')                               # nests
    for x, y in [(13, 3), (15, 5), (12, 7), (16, 2), (14, 9)]:
        c.px(x, y, '#1A1614'); c.px(x - 1, y - 1, '#1A1614'); c.px(x + 1, y - 1, '#1A1614')  # rooks
    c.rect(14, 10, 17, 14, '#8A6A4A'); c.poly([(13.5, 10), (15.5, 7.5), (17.5, 10)], '#5A4A3A')  # church
    c.rect(15, 6, 15, 7, '#E8C860')


def lady_green_jacket(c):
    c.rect(0, 0, 19, 19, '#6EA060')
    c.speckle(0, 0, 19, 19, ['#4E8048', '#8EB870', '#C8D890'], 0.35, 73)
    c.poly([(0, 0), (4, 0), (6, 12), (0, 14)], '#2E6A4A')              # trees
    c.poly([(15, 0), (20, 0), (20, 13), (14, 11)], '#2E6A4A')
    c.rect(0, 15, 19, 19, '#C8B888')                                   # path
    c.poly([(8, 19), (8.5, 10), (11.5, 10), (12, 19)], '#2E8A5A')      # green jacket
    c.rect(8, 15, 12, 19, '#E8E0D0')                                   # skirt
    c.ellipse(10, 8.5, 1.3, 1.5, '#E8C8A8')                            # face
    c.ellipse(10, 6.6, 2.4, 0.9, '#D8C070')                            # hat
    c.poly([(3, 19), (3.5, 12), (5.5, 12), (6, 19)], '#3A5AA0')        # passers-by
    c.disc(4.5, 11, 0.9, '#E8C8A8')
    c.poly([(14, 19), (14.5, 12), (16.5, 12), (17, 19)], '#C86A3A')
    c.disc(15.5, 11, 0.9, '#E8C8A8')


def young_hare(c):
    c.rect(0, 0, 19, 19, '#EEE6D2')
    c.ellipse(10, 13, 6.5, 4.5, '#9A7A52')                             # body
    c.ellipse(5.5, 9, 3, 3, '#A88A60')                                 # head
    c.poly([(5, 7), (6, 0.5), (7.5, 1), (7, 7)], '#8E6E48')            # ears
    c.poly([(3, 7), (2.5, 1), (4, 1), (4.8, 7)], '#8E6E48')
    c.px(4, 9, '#1A1410'); c.px(4, 8, '#F4F0E8')                       # eye + window reflection
    c.speckle(4, 9, 16, 17, ['#6E5232', '#C8B088', '#5A4228'], 0.35, 79, only='#9A7A52')
    c.rect(3, 17, 8, 17, '#7A5A38'); c.rect(12, 17, 15, 17, '#7A5A38')  # paws
    c.line(2, 11, 0, 10, '#4A3A28'); c.line(2, 12, 0, 12, '#4A3A28')   # whiskers
    c.speckle(0, 18, 19, 19, ['#D8CCB0'], 0.4, 83)


# ---- "Masterpiece of the week" (30x30) ----
def masterpiece_1(c):          # The Harvesters
    c.vgrad(['#C8D8D8', '#D8DCC8', '#C8C8A0'], 0, 9)
    c.poly([(0, 10), (8, 8), (18, 9), (30, 7), (30, 14), (0, 14)], '#8AA070')   # far valley
    c.rect(18, 10, 29, 11, '#7A9AB0')                                          # sea
    c.rect(0, 14, 29, 29, '#D8B040')                                           # wheat
    c.speckle(0, 14, 29, 29, ['#E8C860', '#B89030', '#C8A040'], 0.35, 101)
    c.poly([(9, 29), (10, 16), (12, 14), (14, 16), (15, 29)], '#3E5A2A')       # pear tree
    c.disc(12, 12, 5, '#4E6E30'); c.speckle(7, 7, 17, 17, ['#6A8A3A', '#2E4A22'], 0.3, 103, only='#4E6E30')
    for x, y, col in [(4, 20, '#F0E8D8'), (6, 22, '#C84A3A'), (18, 21, '#F0E8D8'), (21, 23, '#3A5A8A'), (24, 19, '#F0E8D8')]:
        c.rect(x, y, x + 1, y + 3, col); c.disc(x + 0.5, y - 0.8, 0.8, '#D8A878')   # harvesters
    c.rect(2, 26, 9, 27, '#F0E8D8')                                            # lunch cloth
    c.px(4, 25, '#C84A3A'); c.px(7, 25, '#6A4A2A')


def masterpiece_2(c):          # Almond Blossoms
    c.rect(0, 0, 29, 29, '#6AA8C8')
    c.speckle(0, 0, 29, 29, ['#7AB8D4', '#5A98BA'], 0.3, 111)
    for pts in [[(0, 22), (8, 18), (14, 12), (22, 6), (29, 3)], [(8, 18), (10, 26), (12, 29)],
                [(14, 12), (12, 4), (10, 0)], [(22, 6), (26, 14), (29, 16)], [(4, 20), (2, 12)]]:
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            c.line(x0, y0, x1, y1, '#3A3A2E'); c.line(x0, y0 + 1, x1, y1 + 1, '#5A4A3A')   # branches
    for k, (x, y) in enumerate([(6, 17), (11, 15), (15, 10), (19, 7), (24, 5), (12, 5), (10, 1), (25, 12), (28, 15),
                                (3, 13), (9, 24), (12, 28), (17, 13), (21, 3), (27, 2), (2, 19)]):
        c.disc(x, y, 1.3, '#F4F2EA'); c.px(x, y, '#E8C8C8' if k % 3 else '#C86A6A')   # blossoms


def masterpiece_3(c):          # Bridge over a Pond of Water Lilies
    c.rect(0, 0, 29, 29, '#4E7A3A')
    c.speckle(0, 0, 29, 29, ['#6E9A4A', '#3A5E2A', '#8AB060', '#2E4A22'], 0.45, 121)
    c.rect(0, 17, 29, 29, '#3E6A6A')                                           # pond
    c.speckle(0, 17, 29, 29, ['#5A8A7A', '#2E5A5A'], 0.3, 123, only='#3E6A6A')
    for x, y in [(3, 20), (8, 23), (14, 21), (20, 25), (25, 20), (5, 27), (17, 28), (26, 26)]:
        c.ellipse(x, y, 2, 0.8, '#7AA84A'); c.px(x, y, '#F0C8D0')              # lilies
    for x in range(0, 30):
        y = int(round(9 + 0.022 * (x - 14.5) ** 2))
        c.px(x, y, '#C8D8A0'); c.px(x, y + 1, '#8AA870')                       # arched bridge
        c.px(x, y + 4, '#A8C080')
    for x in range(2, 29, 4):
        y = int(round(9 + 0.022 * (x - 14.5) ** 2))
        c.line(x, y, x, y + 4, '#A8C080')


def masterpiece_4(c):          # The Little Street
    c.vgrad(['#C8D4D8', '#D8DCD8'], 0, 13)
    c.poly([(0, 8), (6, 2), (12, 8)], '#8A3A2A'); c.rect(1, 8, 11, 29, '#A8483A')   # left house
    c.speckle(1, 8, 11, 29, ['#984030', '#B85848'], 0.3, 131, only='#A8483A')
    for x0, y0 in [(3, 10), (7, 10), (3, 16), (7, 16)]:
        c.rect(x0, y0, x0 + 2, y0 + 3, '#3A3A3A'); c.rect(x0, y0, x0 + 2, y0, '#F0E8D8')   # windows
    c.rect(4, 23, 7, 29, '#2A2A2A'); c.rect(3, 26, 3, 29, '#6A5A4A')                       # door
    c.rect(12, 14, 29, 29, '#C8B898')                                          # wall + courtyard
    c.rect(18, 20, 21, 27, '#3A2E26'); c.rect(18, 26, 21, 27, '#A8A090')       # passage
    c.rect(23, 10, 29, 29, '#9A4434'); c.poly([(22, 10), (26, 5), (30, 10)], '#7A3428')
    c.px(13, 27, '#3A5A8A'); c.px(13, 26, '#F0E8D8'); c.px(19, 25, '#C84A3A')      # figures
    c.speckle(12, 14, 17, 19, ['#5E7A3A', '#7A9A4A'], 0.4, 133)               # vine


# ---------------------------------------------------------------------------
# paintings 51-125 (levels 201-500)
# ---------------------------------------------------------------------------
def _trees_row(c, xs, top, bottom, trunk, crown, r=2.0):
    for x in xs:
        c.line(x, top + r, x, bottom, trunk)
        c.ellipse(x, top + r * 0.6, r, r * 1.2, crown)


def _face(c, cx, cy, rx, ry, skin, eye='#2A1E14', mouth='#B0503C'):
    c.ellipse(cx, cy, rx, ry, skin)
    c.px(int(cx - rx * 0.45), int(cy - ry * 0.15), eye)
    c.px(int(cx + rx * 0.45), int(cy - ry * 0.15), eye)
    c.px(int(cx), int(cy + ry * 0.5), mouth)


def golden_autumn(c):
    c.vgrad(['#8FB3D9', '#A9C6E2', '#C8D9E8'], 0, 7)
    c.rect(0, 8, 19, 19, '#C9A03A')
    c.speckle(0, 8, 19, 12, ['#7A8A3A', '#B78A2A'], 0.35, 51)
    c.poly([(0, 14), (8, 12), (14, 13), (20, 15), (20, 17), (0, 18)], '#3E6A9A')     # river
    c.line(2, 15, 12, 14, '#6E9AC6')
    for x, h_ in [(4, 3), (6, 2), (9, 4), (12, 3), (15, 2), (17, 4)]:
        c.line(x, h_ + 3, x, 12, '#F2EEE6')
        c.ellipse(x, h_ + 2, 1.6, 2.6, '#E8B530' if x % 2 else '#D98A1E')
    c.speckle(0, 17, 19, 19, ['#6E7A2E', '#A67A26'], 0.5, 52)


def ardabil_carpet(c):
    c.rect(0, 0, 19, 19, '#1E2A5A')
    c.rect(0, 0, 19, 1, '#6E1E22'); c.rect(0, 18, 19, 19, '#6E1E22')
    c.rect(0, 0, 1, 19, '#6E1E22'); c.rect(18, 0, 19, 19, '#6E1E22')
    for x in range(0, 20, 3):
        c.px(x, 0, '#D9B44A'); c.px(x, 19, '#D9B44A'); c.px(0, x, '#D9B44A'); c.px(19, x, '#D9B44A')
    c.disc(9.5, 9.5, 4.2, '#E2C25A')
    c.disc(9.5, 9.5, 2.6, '#2E5A3A')
    c.disc(9.5, 9.5, 1.2, '#C23A2A')
    for dx, dy in [(-5, -5), (5, -5), (-5, 5), (5, 5)]:
        c.disc(9.5 + dx * 1.1, 9.5 + dy * 1.1, 1.5, '#D9B44A')
    for k in range(8):
        a = k * math.pi / 4
        c.px(int(9.5 + 6 * math.cos(a)), int(9.5 + 6 * math.sin(a)), '#E8DCB0')
    c.speckle(2, 2, 17, 17, ['#2A3A72', '#3A2A5A'], 0.25, 53, only='#1E2A5A')


def poppies(c):
    c.vgrad(['#A9C2DE', '#C6D6E6', '#E2E6E0'], 0, 8)
    c.ellipse(5, 3, 4, 1.5, '#F2F2EE'); c.ellipse(14, 5, 3, 1.2, '#F2F2EE')
    c.rect(0, 9, 19, 19, '#7FA04E')
    c.poly([(0, 9), (6, 7), (12, 9), (20, 8), (20, 10), (0, 10)], '#4E7040')
    c.speckle(0, 11, 19, 19, ['#D8402A', '#E8562E', '#C02E22'], 0.28, 54)
    c.rect(13, 12, 14, 16, '#2E3E5A'); c.disc(13.5, 11, 1, '#E6CFA8'); c.px(13, 10, '#2E2E2E')
    c.rect(15, 15, 15, 17, '#E6E0D0'); c.px(15, 14, '#E6CFA8')
    c.rect(4, 11, 5, 14, '#3A3A4A'); c.px(4, 10, '#E6CFA8')


def travelers_mountains(c):
    c.rect(0, 0, 19, 19, '#C9B98E')
    c.poly([(4, 13), (6, 4), (9, 1), (12, 2), (15, 5), (16, 13)], '#5E5440')
    c.speckle(5, 2, 15, 12, ['#3E3828', '#7A6E52'], 0.35, 55)
    c.line(13, 4, 13, 12, '#E8E0C8')                       # waterfall
    c.rect(0, 13, 19, 14, '#D8CCA8')                       # mist
    c.poly([(0, 20), (0, 15), (6, 14), (12, 16), (20, 15), (20, 20)], '#4E4632')
    c.speckle(0, 15, 19, 19, ['#2E2A1E', '#6A6046'], 0.4, 56)
    c.px(12, 17, '#8A3A2A'); c.px(13, 17, '#6E5E3E'); c.px(14, 17, '#6E5E3E')   # travellers + mules


def strawberry_thief(c):
    c.rect(0, 0, 19, 19, '#1E2E52')
    for y in range(0, 20, 5):
        for x in range(0, 20, 5):
            c.line(x, y + 4, x + 4, y, '#4E7A5E')
            c.px(x + 2, y + 2, '#E8E2CE')
            c.px(x + 3, y + 3, '#C8382E')
    for bx, by in [(3, 6), (13, 3), (9, 13), (16, 15)]:
        c.ellipse(bx, by, 2.2, 1.3, '#D8C8A0')               # thrush body
        c.px(bx - 2, by - 1, '#6E5A3E'); c.px(bx + 2, by, '#8A6E46')
        c.px(bx - 1, by - 1, '#1E1E1E')
    c.speckle(0, 0, 19, 19, ['#E2B84A'], 0.06, 57, only='#1E2E52')


def laughing_cavalier(c):
    c.rect(0, 0, 19, 19, '#6E6A56')
    c.poly([(2, 20), (4, 12), (9, 10), (15, 12), (18, 20)], '#2A2620')
    c.speckle(4, 13, 16, 19, ['#C88A3A', '#B0402E', '#E2C46A'], 0.3, 58)   # embroidery
    c.poly([(6, 11), (13, 11), (14, 13), (5, 13)], '#EEE8DA')            # lace collar
    _face(c, 9.5, 8, 2.6, 3, '#E2B48E')
    c.line(8, 10, 11, 10, '#6E4A2A')                                   # moustache
    c.ellipse(9.5, 4, 5, 1.4, '#1E1A16'); c.rect(7, 2, 12, 4, '#1E1A16')  # hat


def evening_snow_kanbara(c):
    c.vgrad(['#2A2A3E', '#3E3E56', '#5A5A6E'], 0, 9)
    c.poly([(0, 20), (0, 9), (5, 5), (9, 8), (14, 4), (20, 8), (20, 20)], '#E8E8EE')
    c.poly([(0, 13), (4, 10), (8, 12), (12, 11), (20, 13), (20, 14), (0, 15)], '#C8C8D2')
    for x, y in [(3, 12), (7, 13), (11, 12), (15, 13)]:
        c.rect(x, y, x + 2, y + 2, '#4E4A46'); c.poly([(x - 1, y), (x + 1.5, y - 2), (x + 4, y)], '#F2F2F4')
    c.px(6, 17, '#2E3E5A'); c.px(9, 17, '#2E3E5A'); c.px(12, 17, '#3E2E2E')
    c.speckle(0, 0, 19, 19, ['#F4F4F6'], 0.08, 59)


def lady_ermine(c):
    c.rect(0, 0, 19, 19, '#1A1714')
    c.poly([(3, 20), (5, 13), (9, 11), (14, 12), (17, 20)], '#5A3A2E')
    c.poly([(5, 14), (8, 12), (8, 20), (5, 20)], '#2E4A78')
    c.ellipse(10, 6.5, 2.8, 3.6, '#E8CDB0')
    c.ellipse(10, 3.6, 3, 1.6, '#3A2A1E'); c.line(7, 5, 7, 9, '#3A2A1E'); c.line(13, 5, 13, 9, '#3A2A1E')
    c.px(9, 6, '#3A2A1E'); c.px(11, 6, '#3A2A1E'); c.px(10, 8, '#B0705A')
    c.ellipse(13, 13, 2, 3, '#F2EEE6'); c.px(13, 11, '#2A1E14'); c.px(14, 10, '#F2EEE6')   # ermine
    c.rect(10, 14, 12, 15, '#E8CDB0')                                                    # hand
    c.line(7, 10, 13, 10, '#1E1A16')


def swan_princess(c):
    c.vgrad(['#2E3A5E', '#5E4A6E', '#9A6A7A', '#C89A7A'], 0, 11)
    c.rect(0, 12, 19, 19, '#2A3A52')
    c.speckle(0, 12, 19, 19, ['#4E6A8A', '#1E2A3E'], 0.3, 60)
    c.poly([(5, 20), (6, 12), (10, 9), (14, 12), (16, 20)], '#E8E8F0')   # wings
    c.poly([(7, 14), (10, 11), (13, 14), (12, 20), (8, 20)], '#F6F6FA')
    _face(c, 10, 7, 1.8, 2.3, '#E6D2C2', mouth='#C07A7A')
    c.poly([(7.5, 5), (10, 2), (12.5, 5)], '#D8B85A')                    # kokoshnik
    c.px(10, 3, '#C84A6A')


def irises(c):
    c.rect(0, 0, 19, 19, '#8AA24E')
    c.rect(0, 0, 19, 4, '#C88A3A'); c.speckle(0, 0, 19, 4, ['#E2A84A', '#A86A2E'], 0.4, 61)
    for x in range(0, 20, 2):
        c.line(x, 19, x + 1, 8 + (x * 7) % 5, '#3E7A4A')
    for x, y in [(2, 7), (5, 9), (8, 6), (11, 8), (14, 7), (17, 10), (4, 12), (12, 12), (16, 5)]:
        c.disc(x, y, 1.4, '#3E4AA8'); c.px(x, y, '#7A8AE2')
    c.disc(18, 13, 1.4, '#F2F0E8')                                    # the white iris


def siberian_crane(c):
    c.rect(0, 0, 19, 19, '#E8DCC0')
    c.speckle(0, 0, 19, 19, ['#DCCCA8'], 0.2, 62)
    c.ellipse(10, 9, 4.5, 3, '#F2F0EA')
    c.poly([(13, 8), (16, 10), (14, 12)], '#3A3A3A')                     # tail feathers
    c.line(7, 7, 6, 3, '#F2F0EA'); c.line(6, 3, 5, 2, '#F2F0EA')
    c.px(5, 2, '#C83A2A'); c.px(4, 2, '#C83A2A'); c.line(3, 3, 1, 4, '#B8904A')   # red face, beak
    c.line(9, 12, 9, 17, '#C84A3A'); c.line(11, 12, 11, 17, '#C84A3A')
    c.rect(0, 17, 19, 19, '#A8B87A')
    c.rect(0, 0, 19, 0, '#6E2E2A'); c.rect(0, 19, 19, 19, '#6E2E2A')


def calling_matthew(c):
    c.rect(0, 0, 19, 19, '#1E1A14')
    c.poly([(9, 0), (20, 0), (20, 6), (4, 12)], '#5A4E38')               # light beam
    c.rect(8, 2, 12, 6, '#2E2A22')                                     # window
    c.rect(8, 13, 19, 15, '#6E4A2E')                                   # table
    for x, col in [(10, '#C8A050'), (13, '#7A2E22'), (16, '#3A4A6E')]:
        c.rect(x, 9, x + 2, 13, col); c.disc(x + 1, 8, 1.1, '#D8AA7A')
    c.poly([(1, 20), (2, 9), (5, 8), (6, 20)], '#6E2A22')               # Christ, cloak
    c.disc(3.5, 7, 1.2, '#C89A6A')
    c.line(4, 9, 8, 8, '#C89A6A')                                      # pointing hand


def auspicious_cranes(c):
    c.vgrad(['#7FA8C8', '#9AB8D2', '#B8CCDA'], 0, 13)
    c.rect(0, 14, 19, 19, '#D8C8A8')
    c.poly([(0, 14), (3, 11), (17, 11), (20, 14)], '#3E5A6E')           # roof
    c.rect(4, 12, 15, 13, '#6E4A3A')
    for x, y in [(3, 3), (8, 2), (13, 4), (6, 7), (16, 7), (11, 8), (2, 9)]:
        c.line(x - 1, y, x + 1, y, '#F6F6F2'); c.px(x, y - 1, '#1E1E1E'); c.px(x + 2, y + 1, '#1E1E1E')
    c.px(3, 10, '#C8382E')


def chalk_cliffs(c):
    c.rect(0, 0, 19, 19, '#8EB8C8')
    c.vgrad(['#A8C8D8', '#7AA8C0', '#5E90AE'], 2, 14, 4, 15)
    c.poly([(0, 20), (0, 0), (5, 0), (4, 8), (3, 14), (6, 20)], '#E8E4D8')
    c.poly([(20, 20), (20, 0), (14, 0), (16, 7), (17, 14), (14, 20)], '#EEEAE0')
    c.poly([(0, 0), (20, 0), (20, 3), (13, 2), (7, 3), (0, 4)], '#3E6A3A')  # tree crowns
    c.poly([(5, 20), (8, 15), (12, 15), (14, 20)], '#4E7A3A')
    c.px(8, 14, '#C83A2A'); c.px(10, 13, '#2E3E5A'); c.px(12, 14, '#3E3A2E')
    c.px(9, 8, '#F2F2EE'); c.px(12, 10, '#F2F2EE')


def chat_noir(c):
    c.rect(0, 0, 19, 19, '#E8B83A')
    c.rect(0, 15, 19, 19, '#C8382E')
    c.ellipse(9, 10, 5, 4, '#141414')                                  # cat body
    c.disc(13, 6, 2.6, '#141414')
    c.poly([(11, 5), (11.5, 2), (13, 4)], '#141414'); c.poly([(13.5, 4), (15, 2), (15.5, 5)], '#141414')
    c.px(12, 6, '#E8D23A'); c.px(14, 6, '#E8D23A')
    c.line(4, 10, 1, 4, '#141414'); c.px(1, 3, '#141414')              # tail
    c.disc(17, 2, 1.5, '#F2E8C8')
    for x in range(1, 19, 3):
        c.px(x, 17, '#F2E8C8')


def yellow_cow(c):
    c.rect(0, 0, 19, 19, '#2E6AB0')
    c.poly([(0, 20), (0, 13), (8, 11), (20, 14), (20, 20)], '#2E8A4A')
    c.poly([(12, 0), (20, 0), (20, 9), (15, 6)], '#C83A6A')
    c.poly([(0, 0), (6, 0), (3, 6)], '#E8D23A')
    c.ellipse(10, 10, 5.5, 3, '#F2CE2A')                                # cow
    c.ellipse(15.5, 7, 2.2, 1.8, '#F2CE2A')
    c.line(6, 12, 4, 17, '#F2CE2A'); c.line(13, 12, 15, 17, '#F2CE2A'); c.line(5, 10, 2, 7, '#F2CE2A')
    c.disc(9, 10, 1, '#2E6AB0'); c.disc(12, 9, 0.8, '#2E6AB0')
    c.px(16, 6, '#141414')


def girl_peaches(c):
    c.rect(0, 0, 19, 19, '#D8D2C4')
    c.rect(0, 0, 6, 10, '#8AA86A'); c.speckle(0, 0, 6, 10, ['#B8C88A', '#6E8A4E'], 0.4, 63)   # window
    c.rect(0, 14, 19, 19, '#F2EEE6')                                    # tablecloth
    c.poly([(5, 15), (7, 10), (11, 9), (15, 10), (17, 15)], '#E8A0A8')   # pink blouse
    c.rect(10, 9, 12, 14, '#2E2A3A')                                    # bow
    _face(c, 11, 6, 2.6, 3, '#EAC2A0', eye='#3A2A1E', mouth='#C0605A')
    c.ellipse(11, 3.5, 3, 1.8, '#3A2A1E')
    for x in (6, 8, 12, 14):
        c.disc(x, 16, 0.9, '#E8904A')
    c.px(17, 16, '#B8382E')


def ice_skaters(c):
    c.vgrad(['#D8C8A8', '#E2D6BC', '#E8E2D2'], 0, 8)
    c.rect(0, 9, 19, 19, '#C8C8BC')
    c.poly([(0, 9), (5, 6), (5, 9)], '#6E5A46'); c.rect(1, 5, 3, 9, '#5E4A3A')   # house
    c.line(17, 3, 17, 10, '#4E3E2E'); c.line(15, 5, 19, 3, '#4E3E2E')            # bare tree
    for x, y, col in [(4, 12, '#2E2A2A'), (7, 14, '#C8382E'), (10, 11, '#2E3E5A'), (12, 15, '#2E2A2A'),
                      (15, 13, '#6E5A2E'), (3, 16, '#2E2A2A'), (17, 16, '#3E4A2E'), (9, 17, '#2E2A2A')]:
        c.px(x, y, col); c.px(x, y - 1, col); c.px(x, y - 2, '#E2C4A0')
    c.speckle(0, 9, 19, 19, ['#B8B8AE', '#DADAD2'], 0.15, 64)


def squirrels_plane_tree(c):
    c.rect(0, 0, 19, 19, '#C8C0A0')
    c.speckle(0, 0, 19, 19, ['#B8B08A'], 0.2, 65)
    c.line(9, 19, 9, 4, '#6E5A3E'); c.line(10, 19, 10, 6, '#6E5A3E')
    c.line(9, 9, 3, 4, '#6E5A3E'); c.line(10, 8, 16, 3, '#6E5A3E')
    c.speckle(0, 0, 19, 12, ['#4E7A3A', '#6E9A4A', '#C88A3A'], 0.35, 66)
    for x, y in [(4, 5), (14, 4), (12, 9), (6, 10), (9, 13)]:
        c.px(x, y, '#8A6A4A'); c.px(x + 1, y, '#8A6A4A'); c.px(x + 1, y - 1, '#A8886A')
    c.rect(0, 17, 19, 19, '#7A8A4A')
    c.px(10, 15, '#C8382E'); c.px(10, 16, '#E2B48E')                    # hunter


def moulin_galette(c):
    c.rect(0, 0, 19, 19, '#4E6A5A')
    c.speckle(0, 0, 19, 8, ['#7A9A6A', '#2E4A3A', '#C8D2B0'], 0.45, 67)  # trees, light
    for x, y in [(4, 2), (10, 1), (16, 3)]:
        c.disc(x, y, 0.8, '#F2E8B8')                                    # lamps
    for x, y, col in [(2, 11, '#2E3E6A'), (5, 10, '#E8A0A8'), (8, 12, '#2E2A2A'), (11, 10, '#5E7AB0'),
                      (14, 11, '#2E2A2A'), (17, 10, '#E8C8D0'), (6, 15, '#3E5A8A'), (12, 15, '#E8B8C0'),
                      (16, 16, '#2E2A2A')]:
        c.rect(x - 1, y, x + 1, y + 3, col); c.disc(x, y - 1, 0.9, '#E8C0A0')
    c.speckle(0, 9, 19, 19, ['#C8D8E0', '#F2E8D8'], 0.15, 68)


def qingming_river(c):
    c.rect(0, 0, 19, 19, '#D8C8A0')
    c.poly([(0, 6), (20, 2), (20, 10), (0, 14)], '#B8A880')                 # river
    c.speckle(0, 2, 19, 14, ['#C8B890'], 0.2, 69, only='#B8A880')
    c.poly([(6, 9), (10, 4), (14, 7), (14, 8), (10, 6), (6, 10)], '#7A5A3E')  # arched bridge
    c.rect(2, 9, 6, 10, '#6E5A46'); c.poly([(1, 9), (4, 7), (7, 9)], '#5E4A3A')  # boat
    for x, y in [(8, 6), (9, 5), (11, 5), (12, 6), (3, 15), (6, 16), (10, 17), (14, 15), (17, 16)]:
        c.px(x, y, '#3E3A36')
    c.rect(15, 13, 19, 16, '#8A6E4E'); c.poly([(14, 13), (17, 11), (20, 13)], '#5E4E3E')  # house
    _trees_row(c, [2, 18], 0, 4, '#5E4A3A', '#7A8A5A', 1.6)


def fireworks_ryogoku(c):
    c.vgrad(['#0E1430', '#1A2448', '#22305A'], 0, 14)
    c.rect(0, 15, 19, 19, '#1A2A3A')
    c.poly([(0, 15), (8, 13), (20, 15), (20, 16), (0, 16)], '#2E3A2E')     # bridge line
    for k in range(5):
        c.line(2 + k * 4, 14, 2 + k * 4, 16, '#2E2A22')
    cx, cy = 11, 5
    for k in range(12):
        a = k * math.pi / 6
        c.px(int(cx + 3.5 * math.cos(a)), int(cy + 3.5 * math.sin(a)), '#F2C84A')
        c.px(int(cx + 2 * math.cos(a)), int(cy + 2 * math.sin(a)), '#F2E8B8')
    c.px(cx, cy, '#FFFFFF')
    c.line(cx, cy + 4, cx, 12, '#6E5A3A')
    for x in (3, 7, 15, 17):
        c.px(x, 17, '#F2C84A')                                         # boat lanterns


def adele_bloch_bauer(c):
    c.rect(0, 0, 19, 19, '#B8902E')
    c.speckle(0, 0, 19, 19, ['#D8B84A', '#8A6A1E', '#E8D28A'], 0.35, 70)
    c.poly([(4, 20), (6, 9), (14, 9), (16, 20)], '#D8B03A')              # gold dress
    for x, y in [(7, 12), (10, 14), (13, 12), (8, 17), (12, 17)]:
        c.disc(x, y, 0.9, '#3A2A1E'); c.px(x, y, '#E8E2CE')               # eye motifs
    _face(c, 10, 5.5, 2.2, 2.8, '#EAD2C0', mouth='#B04A4A')
    c.ellipse(10, 3, 2.8, 1.6, '#1E1A16')
    c.rect(9, 8, 11, 9, '#EAD2C0')
    c.rect(8, 9, 12, 9, '#C8A040')


def durer_self_portrait(c):
    c.rect(0, 0, 19, 19, '#1A1410')
    c.poly([(2, 20), (4, 13), (10, 11), (16, 13), (18, 20)], '#5A3A26')    # fur coat
    c.speckle(3, 13, 17, 19, ['#7A5A3A', '#3A2618'], 0.4, 71)
    c.ellipse(10, 4, 5.5, 5, '#7A5226')                                  # hair
    c.speckle(4, 1, 16, 12, ['#9A6A36'], 0.25, 72, only='#7A5226')
    c.ellipse(10, 6.5, 2.6, 3.4, '#D8B08A')
    c.px(9, 6, '#2A1E14'); c.px(11, 6, '#2A1E14'); c.line(9, 9, 11, 9, '#6E4A2A')
    c.rect(10, 15, 11, 16, '#D8B08A')                                    # hand
    c.px(17, 3, '#C8A04A'); c.px(18, 3, '#C8A04A')                      # monogram


def trinity_rublev(c):
    c.rect(0, 0, 19, 19, '#D8B86A')
    c.speckle(0, 0, 19, 19, ['#C8A458', '#E2C88A'], 0.25, 73)
    c.rect(0, 16, 19, 19, '#7A6A3E')
    c.rect(6, 13, 13, 14, '#E8DCC0')                                    # table
    for x, robe in [(4, '#8A3A2E'), (10, '#2E4A8A'), (16, '#4E7A5A')]:
        c.disc(x, 4, 2.2, '#E8C84A')                                   # halo
        c.disc(x, 4, 1.1, '#C89A6A')
        c.poly([(x - 2, 15), (x - 1, 6), (x + 1, 6), (x + 2, 15)], robe)
    c.poly([(5, 8), (2, 6), (3, 12)], '#C8A04A'); c.poly([(15, 8), (18, 6), (17, 12)], '#C8A04A')   # wings
    c.disc(10, 12, 0.8, '#8A3A2E')                                      # cup


def wheatfield_crows(c):
    for y in range(9):
        for x in range(N):
            c.px(x, y, '#1E2E6A' if (x + y * 2) % 7 else '#3A5AA8')
    c.rect(0, 9, 19, 19, '#E2B42E')
    c.speckle(0, 9, 19, 19, ['#C8902A', '#F2CE4A'], 0.35, 74)
    c.poly([(8, 20), (10, 11), (12, 20)], '#B8582E')                    # red path
    c.line(0, 18, 6, 12, '#3E7A3A'); c.line(19, 18, 14, 12, '#3E7A3A')
    for x, y in [(3, 5), (6, 3), (9, 6), (12, 4), (15, 7), (17, 3), (5, 8), (13, 9)]:
        c.px(x, y, '#0E0E0E'); c.px(x + 1, y - 1, '#0E0E0E'); c.px(x - 1, y - 1, '#0E0E0E')


def iznik_tiles(c):
    c.rect(0, 0, 19, 19, '#F2F0E8')
    for y0 in (0, 10):
        for x0 in (0, 10):
            c.disc(x0 + 4.5, y0 + 4.5, 3, '#2E4A9A')
            c.disc(x0 + 4.5, y0 + 4.5, 1.4, '#C8382E')
            for dx, dy in [(-4, 0), (4, 0), (0, -4), (0, 4)]:
                c.px(x0 + 4 + dx, y0 + 4 + dy, '#3A8A7A'); c.px(x0 + 5 + dx, y0 + 5 + dy, '#3A8A7A')
    for k in range(20):
        c.px(k, 9, '#2E4A9A'); c.px(9, k, '#2E4A9A')
    c.speckle(0, 0, 19, 19, ['#5A9AD8'], 0.06, 75, only='#F2F0E8')


def waterseller_seville(c):
    c.rect(0, 0, 19, 19, '#2A221A')
    c.poly([(1, 20), (2, 8), (6, 6), (9, 9), (9, 20)], '#5A4A36')        # old man
    c.disc(5, 4.5, 2.2, '#B88A62'); c.ellipse(5, 6, 1.6, 1, '#D8D2C8')     # beard
    c.poly([(11, 20), (12, 10), (15, 9), (17, 12), (16, 20)], '#3A3A42')  # boy
    c.disc(14.5, 7.5, 1.7, '#C89A72')
    c.disc(5, 16, 3, '#8A5A36'); c.disc(5, 15, 2, '#A0703E')             # big jug
    c.rect(9, 11, 11, 13, '#C8D8E0')                                    # glass
    c.px(10, 12, '#E8E8D8')


def early_spring(c):
    c.rect(0, 0, 19, 19, '#D2C6A2')
    c.poly([(3, 14), (5, 8), (8, 3), (11, 1), (14, 4), (16, 9), (17, 14)], '#6E6648')
    c.poly([(6, 12), (8, 7), (10, 9), (9, 12)], '#9A9070')
    c.poly([(11, 12), (13, 6), (15, 10)], '#9A9070')
    c.speckle(3, 1, 17, 14, ['#3E3A2A', '#8A8060'], 0.3, 76)
    c.rect(0, 15, 19, 19, '#C8BC98')
    c.poly([(0, 20), (3, 15), (7, 17), (7, 20)], '#5A5238')
    for x in (2, 5, 15, 17):
        c.line(x, 18, x + 1, 13, '#3A3226')
    c.px(10, 17, '#4E4632')


def rain_steam_speed(c):
    for y in range(N):
        for x in range(N):
            d = math.hypot(x - 7, y - 6)
            c.px(x, y, '#F2E2B0' if d < 3 else '#D8B880' if d < 7 else '#A89070' if d < 11 else '#7A7A72')
    c.poly([(0, 14), (20, 7), (20, 10), (0, 18)], '#6E5A42')            # viaduct
    for x in range(1, 20, 4):
        c.line(x, 18 - x * 0.4, x, 20, '#5A4A36')
    c.rect(15, 7, 18, 9, '#1E1A16'); c.px(16, 6, '#1E1A16')              # locomotive
    c.px(14, 9, '#E8902E')
    c.px(11, 11, '#8A6A4A')                                            # the hare
    c.speckle(0, 0, 19, 19, ['#B8B0A0'], 0.08, 77)


def unknown_woman(c):
    c.vgrad(['#B8C0C8', '#A8B0B8', '#D2D2CE'], 0, 19)
    c.rect(0, 15, 19, 19, '#E8E8E8')
    c.poly([(3, 20), (5, 12), (10, 10), (15, 12), (17, 20)], '#2A2228')  # velvet coat
    c.speckle(4, 13, 16, 19, ['#4E3E4A'], 0.2, 78, only='#2A2228')
    c.ellipse(10, 7, 2.4, 3, '#E8C8B0')
    c.px(9, 6, '#2A1E1A'); c.px(11, 6, '#2A1E1A'); c.px(10, 9, '#B0505A')
    c.ellipse(10, 3.3, 4, 1.6, '#1E1A1E'); c.px(13, 2, '#F2F2F2'); c.px(14, 1, '#F2F2F2')   # hat, feather
    c.rect(6, 12, 8, 13, '#C8A050')


def football_players(c):
    c.rect(0, 0, 19, 19, '#7AA0C8')
    c.ellipse(5, 3, 3, 1.2, '#F2F2F2'); c.ellipse(15, 4, 3.5, 1.2, '#F2F2F2')
    c.rect(0, 11, 19, 19, '#5A8A3A')
    for x in (1, 18):
        c.line(x, 11, x, 5, '#5E4A2E'); c.ellipse(x, 4, 1.8, 2.5, '#C8762E')   # autumn trees
    for x, y, col in [(4, 8, '#C83A3A'), (8, 7, '#3A4AA8'), (12, 8, '#C83A3A'), (15, 7, '#3A4AA8')]:
        for yy in range(y, y + 5):
            c.px(x, yy, col if yy % 2 else '#F2E8D8')
        c.px(x, y - 1, '#E2B48E')
    c.ellipse(10, 4, 1.2, 0.8, '#6E4A2E')                              # ball


def divan_japonais(c):
    c.rect(0, 0, 19, 19, '#E8DCA8')
    c.poly([(0, 0), (5, 0), (5, 12), (0, 12)], '#E8B83A')               # stage
    c.rect(1, 1, 3, 6, '#141414'); c.line(1, 7, 1, 10, '#141414'); c.line(3, 7, 3, 10, '#141414')   # black gloves
    c.poly([(7, 20), (9, 7), (14, 6), (17, 20)], '#141414')            # Jane Avril's dress
    c.ellipse(12, 5, 3.5, 1.4, '#141414')                              # hat
    c.disc(12, 7, 1.2, '#E8C8A0'); c.px(13, 6, '#C8382E')
    c.line(5, 13, 19, 13, '#8A6A3A')                                  # orchestra rail
    c.rect(15, 8, 17, 12, '#3A2E26'); c.disc(16, 7, 1, '#D8B08A')     # critic
    c.speckle(0, 14, 19, 19, ['#C8A050'], 0.15, 79)


def windmill_wijk(c):
    c.vgrad(['#5E6E8A', '#8A9AAE', '#C8CCD0', '#E8E2D2'], 0, 13)
    c.ellipse(5, 4, 4, 2, '#E8E2D8'); c.ellipse(15, 7, 4, 1.6, '#A8A8AE')
    c.rect(0, 14, 19, 19, '#4E5A5E')
    c.speckle(0, 14, 19, 19, ['#6E7A7E', '#3A4248'], 0.3, 80)
    c.poly([(9, 14), (10, 6), (13, 6), (14, 14)], '#3A2E26')             # mill
    c.disc(11.5, 6, 1.3, '#2E241E')
    c.line(11, 6, 8, 1, '#2E241E'); c.line(12, 6, 16, 2, '#2E241E')
    c.line(11, 6, 8, 10, '#2E241E'); c.line(12, 6, 15, 10, '#2E241E')
    c.rect(2, 12, 4, 14, '#5A4636'); c.px(17, 13, '#F2F2EE')            # house, sail


def fort_khawarnaq(c):
    c.rect(0, 0, 19, 19, '#3E6AA8')
    c.rect(0, 15, 19, 19, '#C8A86A')
    c.rect(4, 4, 15, 15, '#D8B888')                                    # fort wall
    for x in range(4, 16, 2):
        c.px(x, 3, '#D8B888')                                          # crenellations
    c.rect(8, 10, 11, 15, '#6E4A2E')                                   # gate
    c.line(15, 15, 18, 5, '#8A5A2E'); c.line(16, 15, 19, 5, '#8A5A2E')   # ladder
    for x, y, col in [(2, 13, '#C8382E'), (6, 2, '#2E8A5A'), (13, 2, '#E8B83A'), (17, 9, '#C8382E'),
                      (3, 17, '#2E4A9A'), (12, 17, '#E8E2CE'), (17, 17, '#8A3A6A')]:
        c.px(x, y, col); c.px(x, y - 1, '#E2B48E')
    c.speckle(4, 4, 15, 9, ['#C8A070'], 0.3, 81, only='#D8B888')


def dance_class(c):
    c.rect(0, 0, 19, 19, '#C8B898')
    c.rect(0, 13, 19, 19, '#B8946A')
    c.line(0, 13, 19, 13, '#8A6A4A')
    c.rect(16, 2, 18, 8, '#7A8A7A')                                    # door / mirror
    for x, y in [(2, 9), (5, 10), (8, 9), (14, 10), (17, 11)]:
        c.ellipse(x, y + 1, 1.6, 1, '#F2F0EA'); c.px(x, y, '#F2F0EA'); c.px(x, y - 1, '#E2C4A6')
        c.px(x, y - 1 + 3, '#E2C4A6')
    c.px(4, 9, '#5A9AD8'); c.px(8, 8, '#E89AA8')                       # sashes
    c.line(11, 7, 11, 15, '#3A3236'); c.disc(11, 6, 1, '#D8B08A')        # the ballet master
    c.line(12, 9, 13, 14, '#6E4A2E')                                   # cane


def thousand_li(c):
    c.rect(0, 0, 19, 19, '#D8CCA4')
    c.rect(0, 12, 19, 19, '#8AA8A0')
    for x0, h_, col in [(0, 4, '#2E6A6E'), (5, 2, '#3A8A7A'), (10, 5, '#2E6A6E'), (14, 1, '#3E7A9A'), (17, 6, '#3A8A7A')]:
        c.poly([(x0 - 2, 13), (x0 + 1, h_), (x0 + 3, h_ + 1), (x0 + 6, 13)], col)
        c.poly([(x0 - 1, 13), (x0 + 1, h_ + 3), (x0 + 3, 13)], '#C8A85A')   # warm feet
    c.speckle(0, 12, 19, 19, ['#A8C2B8', '#6E8E88'], 0.25, 82)
    c.line(6, 15, 9, 14, '#6E4A2E'); c.px(13, 16, '#6E4A2E')            # bridge, boat


def ejiri_suruga(c):
    c.rect(0, 0, 19, 19, '#DCE6E8')
    c.poly([(10, 9), (13, 5), (16, 9)], '#F2F2F2'); c.line(10, 9, 16, 9, '#7A8AA0')   # Fuji outline
    c.rect(0, 13, 19, 19, '#C8B878')
    c.line(4, 13, 6, 4, '#5E4A3A'); c.line(6, 4, 8, 2, '#5E4A3A')        # bent tree
    c.speckle(3, 0, 10, 5, ['#4E6A3A'], 0.4, 83)
    for x, y in [(9, 3), (11, 2), (13, 4), (15, 2), (17, 3), (12, 6), (16, 6)]:
        c.px(x, y, '#F6F2E8')                                          # flying papers
    c.px(18, 5, '#3A3A3A')                                             # flying hat
    for x in (5, 9, 13, 16):
        c.px(x, 14, '#3A3A4A'); c.px(x, 13, '#C8A47A'); c.line(x - 1, 12, x + 1, 12, '#C8A060')


def boyarynya_morozova(c):
    c.rect(0, 0, 19, 19, '#C8C8C0')
    c.rect(0, 0, 19, 3, '#A8A898')
    c.rect(0, 14, 19, 19, '#E8E8E2')                                   # snow
    c.poly([(5, 16), (7, 11), (13, 11), (15, 16)], '#6E4A2E')           # sledge
    c.poly([(8, 12), (9, 5), (11, 5), (12, 12)], '#1E1A2E')             # boyarynya
    c.disc(10, 4, 1.1, '#E2C4B0'); c.line(10, 3, 10, 0, '#1E1A2E'); c.px(10, 0, '#E2C4B0')   # raised hand
    for x in list(range(0, 5)) + list(range(15, 20)):
        y = 7 + (x * 3) % 4
        c.rect(x, y, x, y + 4, ['#8A2E2E', '#2E3A6A', '#C8A04A', '#3A3A3A'][x % 4])
        c.px(x, y - 1, '#E2C4A0')
    c.speckle(0, 14, 19, 19, ['#C8C8CE'], 0.2, 84)


def annunciation_angelico(c):
    c.rect(0, 0, 19, 19, '#E2D8C4')
    c.rect(0, 15, 19, 19, '#C8B898')
    c.rect(0, 0, 19, 1, '#B8A88A')
    for x in (0, 6, 12, 18):
        c.rect(x, 2, x + 1, 15, '#C8BCA6')                             # columns
    c.poly([(2, 15), (3, 7), (6, 6), (7, 15)], '#E8A0A0')               # angel
    c.poly([(1, 8), (4, 5), (5, 10)], '#D8A84A'); c.poly([(1, 10), (3, 6), (2, 13)], '#8AA0C8')   # wings
    c.disc(5, 5, 1.2, '#E8D0B8'); c.disc(5, 5, 2, '#E8C84A'); c.disc(5, 5, 1.2, '#E8D0B8')
    c.poly([(13, 15), (14, 7), (17, 7), (18, 15)], '#3A5A9A')           # Mary, blue cloak
    c.disc(15.5, 6, 2, '#E8C84A'); c.disc(15.5, 6, 1.2, '#E8D0B8')
    c.speckle(0, 15, 19, 19, ['#7A9A5A'], 0.2, 85)


def youth_reading(c):
    c.rect(0, 0, 19, 19, '#E8DCB8')
    c.speckle(0, 0, 19, 19, ['#C8B88A'], 0.15, 86)
    c.poly([(5, 19), (6, 9), (10, 7), (14, 9), (15, 19)], '#3A6A9A')     # blue robe
    c.poly([(6, 19), (8, 12), (12, 12), (14, 19)], '#C8902E')
    c.disc(10, 5, 2, '#E8C8A0')
    c.ellipse(10, 3, 2.6, 1.4, '#E8E2D2'); c.px(12, 2, '#C8382E')          # turban
    c.rect(11, 9, 14, 11, '#F2EEE2'); c.line(11, 10, 14, 10, '#3A2A1E')   # book
    c.line(2, 19, 3, 10, '#6E8A4A'); c.px(3, 9, '#C8382E')                # flower stem


def card_players(c):
    c.rect(0, 0, 19, 19, '#8A7A5A')
    c.rect(0, 0, 19, 7, '#6E6A5A')
    c.rect(3, 12, 16, 14, '#B86A3A')                                   # table
    c.rect(4, 15, 15, 19, '#7A4A2E')
    c.poly([(0, 20), (1, 8), (5, 7), (7, 12), (6, 20)], '#5E6E8A')       # left player
    c.disc(4, 5.5, 1.8, '#C8906A'); c.rect(2, 3, 6, 4, '#3A3A3A')
    c.poly([(13, 12), (14, 7), (18, 8), (20, 20), (14, 20)], '#C8B88A')  # right player
    c.disc(16, 5.5, 1.8, '#C8906A'); c.rect(14, 3, 18, 4, '#5A4A3A')
    c.px(7, 11, '#F2F2EE'); c.px(12, 11, '#F2F2EE')                    # cards
    c.px(10, 5, '#C8C8C0'); c.px(10, 6, '#C8C8C0')                    # bottle


def horses_neptune(c):
    c.vgrad(['#4E7AA8', '#6E9AC0', '#A8C2D2'], 0, 6)
    c.rect(0, 7, 19, 19, '#2E5A7A')
    for k, x0 in enumerate((1, 7, 13)):
        y0 = 8 + k % 2
        c.poly([(x0, y0 + 4), (x0 + 2, y0), (x0 + 4, y0 - 1), (x0 + 5, y0 + 1), (x0 + 3, y0 + 3), (x0 + 4, y0 + 6), (x0, y0 + 6)], '#F2F2F2')
        c.px(x0 + 4, y0, '#2E3A4A')
        c.line(x0 + 1, y0 + 1, x0 - 1, y0 + 3, '#E2EEF2')              # foam mane
    c.speckle(0, 14, 19, 19, ['#4E8AB0', '#E2EEF2'], 0.3, 87)
    c.disc(17, 3, 1.5, '#E8E2C8')                                      # Neptune's crown far away


def lemons_oranges_rose(c):
    c.rect(0, 0, 19, 19, '#0E0C0A')
    c.rect(0, 12, 19, 19, '#5A3E26'); c.line(0, 12, 19, 12, '#7A5A3A')
    c.ellipse(3.5, 11, 3, 1, '#C8C8C0')                                # plate
    for x in (2, 4):
        c.ellipse(x + 0.5, 9.5, 1.2, 1, '#E8D23A')                     # lemons
    c.ellipse(10, 11, 3, 1, '#C8A86A')                                 # basket
    for x, y in [(8, 9), (10, 8), (12, 9), (9, 7)]:
        c.disc(x, y, 1.2, '#E8862E')
    c.px(10, 5, '#3E6A2E'); c.px(11, 5, '#F2F2E8')                    # blossom
    c.ellipse(16.5, 11, 2.5, 1, '#C8C8C0')
    c.disc(16, 9.5, 1, '#C83A4A'); c.px(18, 9, '#C8C8C8')             # rose, cup


def night_shining_white(c):
    c.rect(0, 0, 19, 19, '#C8B48A')
    c.speckle(0, 0, 19, 19, ['#B8A47A', '#D8C49A'], 0.25, 88)
    c.line(14, 3, 14, 18, '#3A2E22')                                   # tethering post
    c.ellipse(8, 10, 5, 3, '#F0EAD8')                                  # horse
    c.ellipse(3.5, 6.5, 1.6, 2.4, '#F0EAD8'); c.px(3, 5, '#1E1A16')
    for x in (5, 7, 10, 12):
        c.line(x, 12, x, 16, '#2E2620')
    c.line(5, 6, 3, 3, '#2E2620'); c.line(4, 5, 2, 4, '#2E2620')         # mane
    c.line(13, 9, 16, 13, '#2E2620')                                   # tail
    for x, y in [(1, 1), (17, 2), (2, 17), (17, 17), (16, 8)]:
        c.rect(x, y, x + 1, y + 1, '#B8382E')                          # seals


def the_oxbow(c):
    c.vgrad(['#4E5A6E', '#8A9AAE', '#D8D8D2'], 0, 6)
    c.poly([(0, 0), (8, 0), (0, 8)], '#3A3E46')                        # storm
    c.rect(0, 7, 19, 19, '#8AA060')
    c.poly([(4, 12), (8, 9), (14, 9), (18, 12), (14, 15), (8, 15)], '#C8C2A8')   # the oxbow loop
    c.poly([(7, 12), (10, 10.5), (14, 11), (12, 13), (9, 13.5)], '#7A9A52')
    c.poly([(0, 20), (0, 9), (5, 13), (6, 20)], '#3E4A2E')              # wild hill
    c.line(2, 18, 4, 11, '#5E4A3A')
    c.px(5, 17, '#E8E2D2')                                             # the painter
    c.speckle(8, 7, 19, 9, ['#6E8A9A'], 0.4, 89)


def the_thaw(c):
    c.vgrad(['#8A8A86', '#A8A8A0', '#C2C0B6'], 0, 8)
    c.rect(0, 9, 19, 19, '#C8C4B6')
    c.poly([(0, 14), (20, 12), (20, 15), (0, 17)], '#7A6E5A')            # muddy road
    c.speckle(0, 12, 19, 17, ['#9A8E78', '#5E5446'], 0.3, 90)
    c.rect(14, 6, 18, 10, '#6E5A46'); c.poly([(13, 6), (16, 4), (19, 6)], '#4E4038')   # hut
    c.line(5, 10, 5, 3, '#3A3228'); c.line(5, 5, 3, 2, '#3A3228'); c.line(5, 4, 7, 2, '#3A3228')
    c.px(9, 13, '#3A3238'); c.px(10, 13, '#5A4A3A'); c.px(9, 12, '#D8B898')   # wanderers
    c.speckle(0, 15, 19, 19, ['#8A9AA0'], 0.12, 91)                      # puddles


def city_rises(c):
    c.rect(0, 0, 19, 19, '#C8823A')
    c.rect(0, 0, 19, 4, '#6E7A9A')
    c.rect(14, 0, 17, 4, '#3A3A4A'); c.rect(2, 0, 4, 3, '#4E4A5A')       # chimneys / scaffolds
    c.poly([(3, 16), (7, 6), (12, 5), (16, 9), (13, 16)], '#C8302A')      # red horse
    c.poly([(7, 7), (4, 3), (6, 7)], '#E2E2D8')                         # mane streak
    c.speckle(3, 5, 16, 16, ['#E8582E', '#8A1E1E'], 0.3, 92, only='#C8302A')
    for x in (1, 17, 18):
        c.line(x, 19, x + 2, 9, '#2E3E6A')                              # workers pulling
    c.speckle(0, 12, 19, 19, ['#E8B84A', '#3A5A9A'], 0.2, 93)


def avenue_middelharnis(c):
    c.vgrad(['#6E86A8', '#9AAEC6', '#D2D6D2'], 0, 12)
    c.ellipse(5, 4, 4, 1.8, '#E8E8E2'); c.ellipse(15, 3, 4, 1.4, '#E8E8E2')
    c.rect(0, 13, 19, 19, '#6E7A4A')
    c.poly([(8, 20), (9.5, 13), (10.5, 13), (12, 20)], '#C8B48A')         # the road
    for x in (8, 12):
        c.line(x - (1 if x < 10 else -1), 14, x, 3, '#3E3226')
    for y in range(2, 8):
        c.px(8 - (y % 2), y, '#4E5A3A'); c.px(12 + (y % 2), y, '#4E5A3A')   # tufts
    c.rect(1, 12, 3, 13, '#7A3A2E'); c.rect(16, 11, 18, 13, '#6E5A4A')
    c.px(10, 14, '#2E2A2A')                                            # hunter with dog


def babur_garden(c):
    c.rect(0, 0, 19, 19, '#5E8A4A')
    c.rect(0, 0, 19, 2, '#D8C89A')
    c.rect(9, 3, 10, 19, '#4E8AC8'); c.rect(2, 10, 17, 11, '#4E8AC8')     # chahar bagh channels
    for x, y in [(4, 6), (14, 6), (4, 15), (14, 15)]:
        c.disc(x, y, 2, '#3E6A3A'); c.px(x, y, '#E8902E')                  # orange trees
    c.rect(8, 9, 11, 12, '#E8E2D2')
    c.px(16, 3, '#E8E2D2'); c.px(16, 2, '#E2B48E'); c.px(16, 4, '#C8382E')  # Babur in white
    for x, y in [(2, 17), (6, 13), (12, 17), (17, 13)]:
        c.px(x, y, '#C8A04A'); c.px(x, y - 1, '#C89A6A')                # gardeners


def boulevard_montmartre_night(c):
    c.vgrad(['#1A2238', '#26304A', '#36405A'], 0, 7)
    c.poly([(0, 7), (6, 9), (6, 20), (0, 20)], '#3A3E4E')                # buildings left
    c.poly([(20, 6), (13, 9), (13, 20), (20, 20)], '#3E4252')
    c.poly([(6, 20), (8, 9), (12, 9), (13, 20)], '#5A5A62')               # boulevard
    c.speckle(6, 10, 13, 19, ['#C8A86A', '#8A8A8E'], 0.3, 94, only='#5A5A62')
    for k in range(6):
        y = 9 + k * 2
        c.px(7 - k // 2, y, '#F2D88A'); c.px(12 + k // 2, y, '#F2D88A')     # street lamps
    c.speckle(0, 8, 5, 19, ['#E8C878'], 0.15, 95)
    c.speckle(14, 8, 19, 19, ['#E8C878'], 0.15, 96)


def hundred_horses(c):
    c.rect(0, 0, 19, 19, '#B8C49A')
    c.rect(0, 0, 19, 4, '#D8D8C0')
    c.speckle(0, 4, 19, 19, ['#9AAA7A', '#C8CCA0'], 0.3, 97)
    _trees_row(c, [2, 17], 1, 9, '#5A4A3A', '#6E8A5A', 2.0)
    for x, y, col in [(4, 10, '#6E4A2E'), (9, 8, '#F2EEE2'), (13, 11, '#2E2A26'), (7, 14, '#C8A06A'),
                      (14, 15, '#8A5A3A'), (3, 16, '#F2EEE2'), (17, 12, '#6E4A2E')]:
        c.rect(x, y, x + 2, y + 1, col); c.px(x - 1, y - 1, col)
        c.px(x, y + 2, '#2E2620'); c.px(x + 2, y + 2, '#2E2620')
    c.line(5, 18, 14, 18, '#8AA0B8')                                    # stream


def beech_grove(c):
    c.rect(0, 0, 19, 19, '#C88A3A')
    c.speckle(0, 0, 19, 19, ['#E2A84A', '#A8622A', '#D89A3E'], 0.6, 98)
    c.rect(0, 0, 19, 2, '#E8CE7A')
    for x in (2, 5, 9, 12, 16, 18):
        c.line(x, 0, x, 19, '#D8D2C0')
        c.px(x, 6 + x % 5, '#5A5248')
    c.speckle(0, 14, 19, 19, ['#B8501E', '#E8902E'], 0.5, 99)


def kajikazawa(c):
    c.rect(0, 0, 19, 19, '#E8E2D0')
    c.poly([(8, 8), (12, 2), (16, 8)], '#C8CCD8'); c.poly([(11, 3), (12, 2), (13, 3)], '#F2F2F2')
    c.rect(0, 9, 19, 19, '#3A5A8A')
    c.speckle(0, 9, 19, 19, ['#2A4A7A', '#E8EEF2'], 0.3, 100)
    c.poly([(2, 20), (4, 13), (8, 11), (10, 14), (9, 20)], '#5A6A4A')       # rock
    c.px(6, 10, '#2E2A2E'); c.px(6, 9, '#C8A47A'); c.px(7, 11, '#2E3A5A')  # fisherman
    for k in range(5):
        c.line(6, 10, 1 + k * 3, 3 + k, '#4E4A46')                     # fishing lines


def hunters_rest(c):
    c.vgrad(['#8A9AA8', '#B8BCB0', '#D2C8A8'], 0, 7)
    c.rect(0, 8, 19, 19, '#8A7A4A')
    c.speckle(0, 8, 19, 19, ['#6E6038', '#A89A6A'], 0.3, 101)
    for x, col, face in [(3, '#5A4A3A', '#C89A72'), (9, '#3A3A2E', '#D8A882'), (15, '#7A6A4A', '#D0A07A')]:
        c.poly([(x - 2, 17), (x - 1, 10), (x + 1, 10), (x + 2, 17)], col)
        c.disc(x, 8.5, 1.4, face)
    c.rect(1, 6, 5, 7, '#5A4A3A')                                      # old man's cap
    c.line(16, 9, 19, 5, '#2E2620')                                    # rifle
    c.px(6, 18, '#C8A06A'); c.px(12, 18, '#4E6A3A'); c.px(13, 18, '#8A5A3A')   # game bag


def duke_urbino(c):
    c.vgrad(['#9AB8D2', '#B8CCD8', '#D8DACE'], 0, 11)
    c.rect(0, 12, 19, 19, '#8A9A7A')
    c.poly([(0, 14), (6, 11), (12, 13), (20, 11), (20, 16), (0, 16)], '#6E8AA0')   # distant lake
    c.poly([(5, 20), (6, 13), (12, 12), (15, 15), (16, 20)], '#C02E26')   # red robe
    c.poly([(7, 13), (6, 9), (7, 6), (9, 5), (11, 6), (11, 9), (12, 11), (10, 13)], '#C89A78')   # profile
    c.px(6, 7, '#C89A78'); c.px(5, 8, '#C89A78')                       # famous nose
    c.rect(7, 3, 12, 5, '#C02E26')                                     # red cap
    c.px(9, 7, '#2A1E14')


def mansur_zebra(c):
    c.rect(0, 0, 19, 19, '#E2D8B8')
    c.speckle(0, 0, 19, 19, ['#D2C8A8'], 0.2, 102)
    c.ellipse(9, 9, 5.5, 3, '#F2F0EA')
    c.ellipse(15, 6, 2, 1.6, '#F2F0EA'); c.line(14, 7, 13, 9, '#F2F0EA')
    for x in range(4, 16, 2):
        c.line(x, 6, x + 1, 12, '#1E1A16')                              # stripes
    for x in (5, 7, 11, 13):
        c.line(x, 11, x, 16, '#F2F0EA'); c.px(x, 16, '#1E1A16')
    c.px(16, 6, '#1E1A16'); c.px(17, 4, '#1E1A16')
    c.rect(0, 17, 19, 19, '#9AA86A')
    c.rect(0, 0, 19, 0, '#3A5A8A'); c.rect(0, 19, 19, 19, '#3A5A8A')


def vision_sermon(c):
    c.rect(0, 0, 19, 19, '#D8402E')
    c.line(2, 0, 12, 9, '#5A3A2E')                                     # tree trunk diagonal
    c.speckle(1, 0, 8, 3, ['#4E6A3A'], 0.5, 103)
    c.poly([(11, 3), (13, 2), (15, 5), (13, 8)], '#3A6A9A'); c.poly([(13, 3), (16, 2), (17, 6), (15, 8)], '#E2C84A')   # Jacob & angel
    for x in range(0, 20, 3):
        c.ellipse(x + 1, 16, 1.6, 2.2, '#1E1E2E')
        c.ellipse(x + 1, 13.5, 1.6, 1, '#F2F2F2')                      # Breton coifs
    c.px(18, 11, '#2E2E2E'); c.px(19, 11, '#2E2E2E')                  # cow


def straw_hat(c):
    c.vgrad(['#6E8AB0', '#9AB0C8', '#C8D2DA'], 0, 19)
    c.speckle(0, 0, 19, 19, ['#E8E8EC'], 0.1, 104)
    c.poly([(3, 20), (5, 13), (10, 11), (15, 13), (17, 20)], '#2E2A2A')   # black dress
    c.poly([(7, 20), (7, 14), (13, 14), (13, 20)], '#C02E26')              # red sleeves
    c.rect(8, 11, 12, 13, '#EAC8AE')
    _face(c, 10, 8, 2.6, 3, '#EAC8AE', eye='#3A2A1E', mouth='#C05A5A')
    c.ellipse(10, 4, 6, 1.8, '#3A3028'); c.rect(7, 2, 13, 4, '#3A3028')    # felt hat
    c.px(15, 3, '#F2F2F2'); c.px(16, 2, '#F2F2F2')                       # feather


def fish_rocks(c):
    c.rect(0, 0, 19, 19, '#EEE8D8')
    c.poly([(0, 0), (8, 0), (9, 4), (6, 9), (0, 10)], '#2E2A26')          # overhanging rock
    c.poly([(1, 3), (5, 2), (6, 5), (2, 7)], '#6E6A60')
    c.ellipse(13, 12, 3.5, 1.5, '#3A3632'); c.poly([(16, 12), (19, 10), (19, 14)], '#3A3632')   # fish
    c.disc(11, 11.5, 0.8, '#F2F2F2'); c.px(11, 11, '#141414')            # the odd eye
    c.ellipse(6, 16, 2.5, 1, '#3A3632'); c.px(5, 16, '#F2F2F2')
    c.rect(17, 17, 18, 18, '#B8382E')                                   # seal


def farm_garden_sunflowers(c):
    c.rect(0, 0, 19, 19, '#3E6A3A')
    c.speckle(0, 0, 19, 19, ['#5A8A4A', '#2E4E2E', '#7AA85A'], 0.6, 105)
    for x, y in [(4, 3), (9, 2), (14, 4), (6, 8), (12, 9), (17, 8)]:
        c.disc(x, y, 1.7, '#E8C02E'); c.disc(x, y, 0.8, '#5A3A1E')
    c.speckle(0, 12, 19, 19, ['#D84A6A', '#E8E2D2', '#8A6AC8', '#E8902E'], 0.35, 106)   # flower bed


def march_levitan(c):
    c.vgrad(['#7AA8D8', '#9AC0E2', '#C8DCEE'], 0, 8)
    c.rect(0, 9, 19, 19, '#F2EEE4')
    c.speckle(0, 11, 19, 19, ['#B8C8E0', '#E8E2CC'], 0.25, 107)          # blue shadows
    c.rect(12, 4, 19, 11, '#E8B84A'); c.rect(12, 4, 19, 4, '#A8784A')     # sunny house wall
    c.rect(14, 7, 15, 8, '#5A6A8A')
    c.ellipse(7, 12, 2.5, 1.4, '#B88A5A'); c.px(5, 11, '#B88A5A'); c.line(9, 12, 11, 11, '#4E3A2E')   # horse & sledge
    for x in (2, 4, 9):
        c.line(x, 11, x, 1, '#E8E2D2'); c.px(x, 2, '#6E7A4A')            # birches
    c.speckle(0, 0, 10, 6, ['#4E6A3A'], 0.15, 108)


def turkish_cafe(c):
    c.rect(0, 0, 19, 19, '#E8B84A')
    c.rect(0, 0, 6, 19, '#3E8AC8'); c.rect(13, 0, 19, 10, '#C83A4A')       # colour planes
    c.poly([(6, 0), (12, 0), (9, 6)], '#2E8A5A')                          # awning
    c.rect(7, 13, 12, 14, '#8A4A2E'); c.line(9, 14, 9, 18, '#8A4A2E')     # table
    c.rect(2, 10, 4, 17, '#E8E2D2'); c.rect(2, 8, 4, 9, '#C83A2A')        # man in fez
    c.rect(15, 11, 17, 18, '#3A3A6A'); c.disc(16, 10, 1, '#B88A62')
    c.px(10, 12, '#F2F2F2')
    c.speckle(0, 15, 19, 19, ['#C8902E'], 0.2, 109)


def ruysch_flowers(c):
    c.rect(0, 0, 19, 19, '#141210')
    c.rect(0, 17, 19, 19, '#3A2E22')
    c.poly([(7, 17), (8, 12), (12, 12), (13, 17)], '#6E7A6E')              # vase
    for x, y, col in [(10, 3, '#F2F0E8'), (7, 5, '#E89AA8'), (13, 5, '#E8B83A'), (5, 8, '#C8382E'),
                      (15, 8, '#F2F0E8'), (9, 7, '#D86A3A'), (11, 9, '#8A6AC8'), (6, 11, '#E8C8D0'),
                      (14, 11, '#C8382E'), (12, 2, '#E8902E')]:
        c.disc(x, y, 1.3, col); c.px(x, y, '#3A2A1E')
    c.speckle(3, 2, 17, 12, ['#3E5A2E', '#5A7A3A'], 0.25, 110, only='#141210')
    c.px(4, 16, '#E8E2D2')                                             # snail / insect


def court_gayumars(c):
    c.rect(0, 0, 19, 19, '#3E8AC8')
    c.poly([(0, 20), (0, 8), (4, 4), (8, 6), (12, 3), (16, 6), (20, 4), (20, 20)], '#8A6AA8')
    c.speckle(0, 4, 19, 19, ['#C88AC8', '#5AA8A0', '#E8B84A', '#4E7A5A'], 0.35, 111)
    c.disc(10, 4, 1.4, '#E8D2A8'); c.rect(9, 5, 11, 8, '#2E6A9A')          # the king on his throne
    c.ellipse(10, 9, 3, 1, '#E8C84A')
    for x, y in [(3, 11), (6, 14), (14, 14), (17, 11), (10, 17), (4, 17), (16, 17)]:
        c.px(x, y, '#E8D2A8'); c.px(x, y + 1, '#8A5A3A')                  # courtiers in skins
    c.rect(0, 0, 19, 0, '#E8C84A')


def the_cradle(c):
    c.rect(0, 0, 19, 19, '#C8CCD2')
    c.rect(0, 0, 4, 19, '#8A8E9A')
    c.poly([(9, 0), (20, 0), (20, 16), (15, 12)], '#E8ECF2')             # veil
    c.speckle(9, 0, 19, 15, ['#D8E0EA'], 0.3, 112, only='#E8ECF2')
    c.ellipse(13, 15, 5, 2.4, '#F2F2F6')                                # cradle
    c.disc(13, 14, 1.2, '#F0D2C2')                                      # baby
    c.poly([(2, 20), (3, 9), (7, 8), (9, 12), (8, 20)], '#2E2A34')        # mother in dark dress
    c.disc(6, 6, 1.6, '#E8CCB8'); c.ellipse(6, 4.5, 2, 1, '#4A3A2E')
    c.rect(7, 12, 10, 13, '#E8CCB8')                                    # hand on veil


def fuchun_mountains(c):
    c.rect(0, 0, 19, 19, '#E2D8BC')
    c.rect(0, 11, 19, 15, '#E8E0C8')
    for x0, top, w_ in [(0, 5, 6), (5, 3, 7), (12, 6, 5), (16, 4, 4)]:
        c.poly([(x0, 12), (x0 + w_ / 2, top), (x0 + w_, 12)], '#7A7A5E')
    c.speckle(0, 3, 19, 12, ['#4E4E3A', '#A8A488'], 0.3, 113)
    c.poly([(0, 20), (4, 15), (10, 16), (14, 15), (20, 17), (20, 20)], '#8A8A6A')
    c.speckle(0, 15, 19, 19, ['#5A5A44'], 0.3, 114)
    c.line(5, 13, 9, 13, '#6E6A56'); c.px(13, 13, '#3E3A2E')              # boat
    c.rect(17, 1, 18, 2, '#B8382E')


def three_beauties(c):
    c.rect(0, 0, 19, 19, '#D8C2A0')
    c.speckle(0, 0, 19, 19, ['#E2CCAA', '#C8B08A'], 0.3, 115)
    for x, y, robe in [(4, 7, '#2E4A6E'), (10, 4, '#8A3A4A'), (15, 8, '#3A6A5A')]:
        c.poly([(x - 3, 20), (x - 2, y + 4), (x + 2, y + 4), (x + 3, 20)], robe)
        c.ellipse(x, y + 1.5, 1.6, 2, '#F2E8E0')
        c.ellipse(x, y - 1, 2.2, 1.4, '#141414')                         # black hair
        c.px(x, y + 2, '#C8382E')
    c.px(10, 0, '#C8A04A')


def birch_grove(c):
    c.rect(0, 0, 19, 19, '#5A8A3A')
    c.speckle(0, 0, 19, 8, ['#3E6A2E', '#7AAA4A', '#2E4E22'], 0.6, 116)
    c.rect(0, 12, 19, 19, '#8ACB4A')                                    # sunlit grass
    c.speckle(0, 12, 19, 19, ['#B8E26A', '#6EA83A'], 0.3, 117)
    for x in (2, 6, 11, 15, 18):
        c.line(x, 0, x, 14, '#F4F2EA')
        c.px(x, 4 + x % 4, '#2E2E2A'); c.px(x, 9 - x % 3, '#2E2E2A')
    c.speckle(0, 9, 19, 12, ['#3E6A2E'], 0.4, 118)                        # shadow band
    c.rect(0, 0, 19, 0, '#9AC0D8')


def sea_of_ice(c):
    c.vgrad(['#9AAEC2', '#B8C6D2', '#D8DEE2'], 0, 19)
    c.poly([(2, 18), (6, 8), (9, 2), (11, 6), (13, 4), (16, 12), (19, 18)], '#C8D2D8')   # ice spike
    c.poly([(6, 18), (9, 6), (10, 18)], '#8E9EAA')
    c.poly([(11, 18), (13, 8), (15, 18)], '#E8EEF2')
    c.poly([(0, 20), (0, 16), (8, 15), (14, 17), (20, 15), (20, 20)], '#B0BCC6')
    c.line(15, 14, 17, 11, '#5A4A3A'); c.px(16, 13, '#3A3A3A')            # wreck
    c.speckle(0, 15, 19, 19, ['#E8EEF2', '#8E9EAA'], 0.25, 119)


def peasant_wedding(c):
    c.rect(0, 0, 19, 19, '#C8A87A')
    c.rect(0, 0, 19, 3, '#E2C890')                                      # straw wall
    c.rect(9, 4, 13, 9, '#3E6A3A')                                      # green cloth
    c.px(11, 3, '#2E2E2E'); c.disc(11, 7, 1, '#E8C8A0'); c.px(11, 8, '#2E2E2E')   # bride
    c.rect(3, 9, 19, 11, '#B88A5A')                                     # long table
    for x, col in [(4, '#C8382E'), (7, '#2E3A6A'), (15, '#8A6A3A'), (17, '#C8382E')]:
        c.rect(x, 6, x + 1, 8, col); c.px(x, 5, '#D8A882')
    c.rect(1, 14, 7, 15, '#8A6A4A')                                     # door plank with pies
    for x in (2, 4, 6):
        c.px(x, 13, '#F2E8C8')
    c.rect(9, 13, 10, 18, '#C8382E'); c.rect(13, 13, 14, 18, '#3A4A6E')     # carriers
    c.px(1, 18, '#C8382E'); c.px(2, 18, '#C8382E')                       # child with red cap


def four_trees(c):
    for y in range(12):
        for x in range(N):
            c.px(x, y, '#E89A4A' if y > 7 else '#C8784A' if y > 4 else '#8A7A8A')
    c.disc(9.5, 9, 2.4, '#C8402A')                                       # setting sun
    c.rect(0, 12, 19, 19, '#3E3A2E')
    for k, x in enumerate((3, 8, 12, 16)):
        c.line(x, 15, x, 5, '#2E241E')
        c.ellipse(x, 6, 1.6, 2.4, ['#C8822E', '#2E4A2E', '#B85A2A', '#4E6A2E'][k])
    c.speckle(0, 12, 19, 19, ['#5A5A3E'], 0.3, 120)


def apples_oranges(c):
    c.rect(0, 0, 19, 19, '#4E4A5A')
    c.poly([(0, 0), (8, 0), (5, 12), (0, 14)], '#7A4A3A')                 # curtain
    c.poly([(0, 14), (6, 9), (20, 10), (20, 20), (0, 20)], '#F2F0EA')       # white cloth
    c.speckle(0, 10, 19, 19, ['#D8DCE6'], 0.25, 121, only='#F2F0EA')
    c.ellipse(12, 12, 4, 1.4, '#F2F2EE')                                  # dish
    for x, y, col in [(10, 11, '#E8862E'), (12, 10, '#C83A2A'), (14, 11, '#E8B83A'), (6, 15, '#C83A2A'),
                      (9, 16, '#E8862E'), (15, 16, '#8AA03A')]:
        c.disc(x, y, 1.2, col)
    c.rect(16, 4, 17, 9, '#D8C8A8'); c.disc(16.5, 9, 1.3, '#D8C8A8')        # jug


def boys_grapes_melon(c):
    c.rect(0, 0, 19, 19, '#2E261C')
    c.rect(0, 0, 6, 8, '#8A8A7A')                                         # sky glimpse
    c.poly([(1, 20), (2, 10), (6, 8), (9, 12), (9, 20)], '#6E5A3E')        # boy 1
    c.disc(5, 6, 1.8, '#C8946A'); c.ellipse(5, 4.5, 2, 1, '#3A2A1E')
    c.line(5, 4, 6, 1, '#6E3A6A'); c.disc(6, 1, 1, '#6E3A6A')               # grapes held high
    c.poly([(11, 20), (11, 11), (15, 9), (18, 12), (18, 20)], '#5A4A3A')    # boy 2
    c.disc(15, 7, 1.8, '#C8946A'); c.ellipse(15, 5.5, 2, 1, '#2E241A')
    c.ellipse(10, 17, 2.5, 1.5, '#C8D26A'); c.ellipse(10, 17, 1.6, 0.8, '#E8902E')   # melon
    c.rect(6, 14, 9, 15, '#8A6A3A')                                       # basket


def jeanne_hebuterne(c):
    c.rect(0, 0, 19, 19, '#B87A4A')
    c.rect(0, 0, 4, 19, '#8A5A3A')
    c.poly([(4, 20), (6, 13), (10, 12), (14, 13), (16, 20)], '#2E3A5A')     # dark blue dress
    c.rect(9, 7, 11, 12, '#E8C8A8')                                       # long neck
    c.ellipse(10, 5, 2, 2.8, '#E8C8A8')
    c.line(9, 5, 9, 5, '#4E7A9A'); c.px(11, 5, '#4E7A9A')                  # almond blue eyes
    c.px(10, 7, '#C05A4A')
    c.ellipse(10, 2.5, 3.2, 2, '#8A3A1E')                                 # auburn hair
    c.line(7, 3, 6, 10, '#8A3A1E'); c.line(13, 3, 14, 10, '#8A3A1E')


DRAW = {name: fn for name, fn in globals().items() if callable(fn) and name in {p[0] for p in PAINTINGS + MASTERPIECES}}


# ---------------------------------------------------------------------------
def quantize(grid, max_colors=16):
    """Exact palette from the drawing; if it has more than max_colors colours, merge the closest
    pair (weighted by pixel counts) until it fits."""
    counts = {}
    for row in grid:
        for c in row:
            counts[c] = counts.get(c, 0) + 1
    pal = dict(counts)
    remap = {c: c for c in counts}
    while len(pal) > max_colors:
        keys = list(pal)
        best = None
        for i in range(len(keys)):
            for j in range(i + 1, len(keys)):
                a, b = keys[i], keys[j]
                d = sum((a[k] - b[k]) ** 2 for k in range(3)) * min(pal[a], pal[b])
                if best is None or d < best[0]:
                    best = (d, a, b)
        _, a, b = best
        keep, drop = (a, b) if pal[a] >= pal[b] else (b, a)
        pal[keep] += pal.pop(drop)
        for k, v in remap.items():
            if v == drop:
                remap[k] = keep
    order = sorted(pal, key=lambda c: -pal[c])
    index = {c: i for i, c in enumerate(order)}
    pixels = [index[remap[c]] for row in grid for c in row]
    return [to_hex(c) for c in order], pixels


def build_entry(row, n=N):
    meta = meta_dict(row)
    c = Canvas('#000000', n)
    DRAW[meta['id']](c)
    palette, pixels = quantize(c.g)
    meta.update({'width': n, 'height': n, 'palette': palette, 'pixels': pixels, 'placeholder': True})
    return meta


def write_json(entries, path=OUT):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    rows = ['  ' + json.dumps(e, ensure_ascii=False, separators=(',', ':')) for e in entries]
    with open(path, 'w', encoding='utf-8') as f:
        f.write('[\n' + ',\n'.join(rows) + '\n]\n')


def render_preview(entries, path=PREVIEW, scale=12):
    from PIL import Image, ImageDraw
    cols = 10
    big = max(e['width'] for e in entries)
    cell = big * scale + 8
    rows = (len(entries) + cols - 1) // cols
    img = Image.new('RGB', (cols * cell, rows * (cell + 12)), (43, 29, 26))
    d = ImageDraw.Draw(img)
    for k, e in enumerate(entries):
        ox, oy = (k % cols) * cell + 4, (k // cols) * (cell + 12) + 4
        pal = [hx(p) for p in e['palette']]
        for i, v in enumerate(e['pixels']):
            y, x = divmod(i, e['width'])
            d.rectangle([ox + x * scale, oy + y * scale, ox + (x + 1) * scale - 1, oy + (y + 1) * scale - 1], fill=pal[v])
        d.text((ox, oy + big * scale + 1), '%d %s' % (k + 1, e['id'][:18]), fill=(245, 234, 216))
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path)


def main(argv):
    existing = {}
    if os.path.exists(OUT) and '--force' not in argv:
        with open(OUT, encoding='utf-8') as f:
            for e in json.load(f):
                existing[e['id']] = e
    entries = []
    for row, n in [(r, N) for r in PAINTINGS] + [(r, MASTERPIECE_SIZE) for r in MASTERPIECES]:
        pid = row[0]
        old = existing.get(pid)
        if old is not None and not old.get('placeholder', False):
            entries.append(old)  # keep real pixelizations
        else:
            entries.append(build_entry(row, n))
    assert len(DRAW) == len(PAINTINGS) + len(MASTERPIECES), 'missing drawing'
    for e in entries:
        assert len(e['pixels']) == e['width'] * e['height'] and len(e['palette']) <= 16
        assert max(e['pixels']) < len(e['palette'])
    write_json(entries)
    print('wrote %d paintings to %s' % (len(entries), OUT))
    if '--preview' in argv:
        render_preview(entries)
        print('preview ->', PREVIEW)


if __name__ == '__main__':
    main(sys.argv[1:])
