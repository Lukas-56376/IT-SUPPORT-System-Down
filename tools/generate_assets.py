#!/usr/bin/env python3
"""
Procedural asset generator for IT SUPPORT: SYSTEM DOWN.

Generates every sprite, tileset, icon and sound effect used by the game so the
project never references missing files. Re-run after changing art code:

    python3 tools/generate_assets.py

Requires Pillow and numpy (ffmpeg optional, used to encode the music as OGG).
"""
import json
import math
import os
import random
import shutil
import subprocess
import wave

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
random.seed(1337)
np.random.seed(1337)


def out(path):
    full = os.path.join(ROOT, path)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    return full


def hexc(h, a=255):
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


def shade(c, f):
    return tuple(max(0, min(255, int(v * f))) for v in c[:3]) + (c[3],)


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3)) + (255,)


OUTLINE = hexc("#1b1b24")
SHADOW = (10, 10, 20, 70)


class Canvas:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        self.px = self.img.load()

    def p(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.px[x, y] = c

    def get(self, x, y):
        if 0 <= x < self.w and 0 <= y < self.h:
            return self.px[x, y]
        return (0, 0, 0, 0)

    def rect(self, x, y, w, h, c):
        for yy in range(y, y + h):
            for xx in range(x, x + w):
                self.p(xx, yy, c)

    def frame(self, x, y, w, h, c):
        for xx in range(x, x + w):
            self.p(xx, y, c)
            self.p(xx, y + h - 1, c)
        for yy in range(y, y + h):
            self.p(x, yy, c)
            self.p(x + w - 1, yy, c)

    def hline(self, x, y, w, c):
        self.rect(x, y, w, 1, c)

    def vline(self, x, y, h, c):
        self.rect(x, y, 1, h, c)

    def noise(self, x, y, w, h, base, amount=0.06, seed=None):
        rnd = random.Random(seed)
        for yy in range(y, y + h):
            for xx in range(x, x + w):
                f = 1.0 + rnd.uniform(-amount, amount)
                self.p(xx, yy, shade(base, f))

    def ellipse(self, cx, cy, rx, ry, c, only_empty=False):
        for yy in range(int(cy - ry - 1), int(cy + ry + 2)):
            for xx in range(int(cx - rx - 1), int(cx + rx + 2)):
                if ((xx + 0.5 - cx) / rx) ** 2 + ((yy + 0.5 - cy) / ry) ** 2 <= 1.0:
                    if only_empty and self.get(xx, yy)[3] != 0:
                        continue
                    self.p(xx, yy, c)

    def outline(self, color=OUTLINE):
        pts = []
        for y in range(self.h):
            for x in range(self.w):
                if self.px[x, y][3] != 0:
                    continue
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    if self.get(x + dx, y + dy)[3] > 200:
                        pts.append((x, y))
                        break
        for x, y in pts:
            self.px[x, y] = color

    def shadow(self, cx, cy, rx, ry):
        self.ellipse(cx, cy, rx, ry, SHADOW, only_empty=True)

    def paste(self, other, ox, oy):
        for y in range(other.h):
            for x in range(other.w):
                c = other.px[x, y]
                if c[3] > 0:
                    self.p(ox + x, oy + y, c)

    def save(self, path):
        self.img.save(out(path))


def sheet(frames, cols):
    """Combine a list of equally sized canvases into one sheet."""
    fw, fh = frames[0].w, frames[0].h
    rows = (len(frames) + cols - 1) // cols
    s = Canvas(fw * cols, fh * rows)
    for i, f in enumerate(frames):
        s.paste(f, (i % cols) * fw, (i // cols) * fh)
    return s


# ---------------------------------------------------------------------------
# Palette
# ---------------------------------------------------------------------------
P = {
    "wood": hexc("#b98a5e"), "wood_dark": hexc("#8f6440"),
    "carpet_blue": hexc("#4f6b8f"), "carpet_beige": hexc("#c9b08f"),
    "carpet_green": hexc("#6f8f6a"), "carpet_red": hexc("#8a4f4b"),
    "carpet_gray": hexc("#6b6f7c"), "tile": hexc("#dcdcd4"),
    "stone": hexc("#cfc6b8"), "server": hexc("#2a3140"),
    "soc": hexc("#1f2433"), "concrete": hexc("#8d8d88"),
    "grass": hexc("#5d8a46"), "pavement": hexc("#9c9a94"),
    "wall_cap": hexc("#3b3a46"), "wall_office": hexc("#e6d8bf"),
    "wall_tech": hexc("#3e4659"), "wall_tile": hexc("#cfe0de"),
    "wall_brick": hexc("#9a5b48"),
    "desk_top": hexc("#b07c50"), "desk_front": hexc("#7a5232"),
    "metal": hexc("#6c707c"), "metal_dark": hexc("#454852"),
    "plastic": hexc("#d7d7d2"), "black": hexc("#24262e"),
    "screen_on": hexc("#3d7fc6"), "led_g": hexc("#4cff7a"),
    "led_y": hexc("#ffd84c"), "led_r": hexc("#ff4c4c"), "led_b": hexc("#4ca6ff"),
    "leaf": hexc("#4f9a4a"), "leaf_dark": hexc("#336b33"), "pot": hexc("#b8643f"),
    "fabric_blue": hexc("#3f5c8a"), "fabric_green": hexc("#4f7a5a"),
    "fabric_gray": hexc("#5c6070"), "paper": hexc("#f2efe6"),
    "glass": hexc("#8fc3e0"),
}

# ---------------------------------------------------------------------------
# Tileset
# ---------------------------------------------------------------------------
TILE = 16
tile_names = []
tile_images = []


def add_tile(name, canvas):
    tile_names.append(name)
    tile_images.append(canvas)


def floor_wood(var):
    c = Canvas(16, 16)
    rnd = random.Random(10 + var)
    for row in range(4):
        y = row * 4
        offset = (row * 7 + var * 3) % 16
        base = shade(P["wood"], rnd.uniform(0.92, 1.06))
        c.noise(0, y, 16, 4, base, 0.035, seed=rnd.random())
        c.hline(0, y + 3, 16, shade(P["wood_dark"], 1.0))
        c.p(offset, y, shade(P["wood_dark"], 1.05))
        c.p(offset, y + 1, shade(P["wood_dark"], 1.05))
        c.p(offset, y + 2, shade(P["wood_dark"], 1.05))
        c.p((offset + 3) % 16, y + 1, shade(base, 1.12))
    return c


def floor_carpet(color, var, pattern=True):
    c = Canvas(16, 16)
    c.noise(0, 0, 16, 16, color, 0.05, seed=hash((color, var)) & 0xFFFF)
    if pattern:
        for y in range(1, 16, 4):
            for x in range((y // 4 + var) % 2 * 2 + 1, 16, 4):
                c.p(x, y, shade(color, 0.86))
    return c


def floor_tiles(color, size, var):
    c = Canvas(16, 16)
    c.noise(0, 0, 16, 16, color, 0.025, seed=50 + var)
    grout = shade(color, 0.82)
    for i in range(0, 16, size):
        c.hline(0, i, 16, grout)
        c.vline(i, 0, 16, grout)
    if var:
        c.p(5, 5, shade(color, 1.06))
        c.p(12, 11, shade(color, 0.94))
    return c


def floor_server(var):
    c = Canvas(16, 16)
    c.rect(0, 0, 16, 16, P["server"])
    c.hline(0, 0, 16, shade(P["server"], 1.35))
    c.vline(0, 0, 16, shade(P["server"], 1.25))
    c.hline(0, 15, 16, shade(P["server"], 0.7))
    c.vline(15, 0, 16, shade(P["server"], 0.75))
    if var:
        for y in range(3, 14, 3):
            for x in range(3, 14, 3):
                c.p(x, y, shade(P["server"], 0.6))
    return c


def floor_concrete(var):
    c = Canvas(16, 16)
    c.noise(0, 0, 16, 16, P["concrete"], 0.07, seed=70 + var)
    rnd = random.Random(80 + var)
    for _ in range(4):
        c.p(rnd.randrange(16), rnd.randrange(16), shade(P["concrete"], 0.75))
    if var:
        c.hline(3, 9, 5, shade(P["concrete"], 0.82))
    return c


def floor_grass(var):
    c = Canvas(16, 16)
    c.noise(0, 0, 16, 16, P["grass"], 0.08, seed=90 + var)
    rnd = random.Random(91 + var)
    for _ in range(6):
        x, y = rnd.randrange(16), rnd.randrange(1, 16)
        c.p(x, y, shade(P["grass"], 1.25))
        c.p(x, y - 1, shade(P["grass"], 1.12))
    if var == 1:
        c.p(5, 6, hexc("#f2e35a"))
        c.p(11, 12, hexc("#f2f2f2"))
    return c


def floor_mat():
    c = Canvas(16, 16)
    c.rect(0, 0, 16, 16, hexc("#3a3a44"))
    for y in range(1, 16, 2):
        c.hline(1, y, 14, hexc("#46464f"))
    c.frame(0, 0, 16, 16, hexc("#2a2a32"))
    return c


def wall_cap():
    c = Canvas(16, 16)
    c.rect(0, 0, 16, 16, P["wall_cap"])
    c.noise(0, 0, 16, 16, P["wall_cap"], 0.03, seed=5)
    return c


def wall_face(face, kind="plain"):
    c = Canvas(16, 16)
    cap = P["wall_cap"]
    c.rect(0, 0, 16, 4, cap)
    c.hline(0, 3, 16, shade(cap, 1.3))
    c.noise(0, 4, 16, 10, face, 0.02, seed=7)
    c.hline(0, 4, 16, shade(face, 0.7))
    c.hline(0, 5, 16, shade(face, 0.86))
    c.rect(0, 14, 16, 2, shade(face, 0.6))
    c.hline(0, 14, 16, shade(face, 0.75))
    if kind == "window":
        c.rect(2, 6, 12, 7, shade(P["glass"], 0.95))
        c.frame(2, 6, 12, 7, hexc("#5a6070"))
        c.vline(8, 6, 7, hexc("#5a6070"))
        c.p(4, 8, hexc("#d9f0ff"))
        c.p(5, 7, hexc("#d9f0ff"))
        c.p(10, 8, hexc("#d9f0ff"))
        c.hline(3, 12, 10, hexc("#a9d4ec"))
    elif kind == "brick":
        for row in range(4, 14, 3):
            off = 0 if (row // 3) % 2 else 4
            c.hline(0, row, 16, shade(face, 0.75))
            for x in range(off, 16, 8):
                c.vline(x, row, 3, shade(face, 0.75))
    elif kind == "tiles":
        for y in range(6, 14, 4):
            c.hline(0, y, 16, shade(face, 0.85))
        for x in range(0, 16, 4):
            c.vline(x, 6, 8, shade(face, 0.85))
    return c


def build_tileset():
    for v in range(2):
        add_tile(f"wood_{v}", floor_wood(v))
    for name in ("carpet_blue", "carpet_beige", "carpet_green", "carpet_red", "carpet_gray"):
        for v in range(2):
            add_tile(f"{name}_{v}", floor_carpet(P[name], v))
    for v in range(2):
        add_tile(f"tile_{v}", floor_tiles(P["tile"], 8, v))
    for v in range(2):
        add_tile(f"stone_{v}", floor_tiles(P["stone"], 16, v))
    for v in range(2):
        add_tile(f"server_{v}", floor_server(v))
    for v in range(2):
        add_tile(f"soc_{v}", floor_carpet(P["soc"], v, pattern=True))
    for v in range(2):
        add_tile(f"concrete_{v}", floor_concrete(v))
    for v in range(2):
        add_tile(f"grass_{v}", floor_grass(v))
    for v in range(2):
        add_tile(f"pavement_{v}", floor_tiles(P["pavement"], 8, v))
    add_tile("mat_0", floor_mat())
    add_tile("wall_cap", wall_cap())
    add_tile("wall_office", wall_face(P["wall_office"]))
    add_tile("wall_office_window", wall_face(P["wall_office"], "window"))
    add_tile("wall_tech", wall_face(P["wall_tech"]))
    add_tile("wall_tech_window", wall_face(P["wall_tech"], "plain"))
    add_tile("wall_tile", wall_face(P["wall_tile"], "tiles"))
    add_tile("wall_tile_window", wall_face(P["wall_tile"], "window"))
    add_tile("wall_brick", wall_face(P["wall_brick"], "brick"))
    add_tile("wall_brick_window", wall_face(P["wall_brick"], "window"))

    cols = 8
    rows = (len(tile_images) + cols - 1) // cols
    atlas = Canvas(cols * TILE, rows * TILE)
    mapping = {}
    for i, (name, img) in enumerate(zip(tile_names, tile_images)):
        x, y = i % cols, i // cols
        atlas.paste(img, x * TILE, y * TILE)
        mapping[name] = [x, y]
    atlas.save("assets/sprites/tileset_office.png")
    with open(out("data/world/tileset_atlas.json"), "w") as f:
        json.dump({"tile_size": TILE, "tiles": mapping}, f, indent=1)


# ---------------------------------------------------------------------------
# Characters
# ---------------------------------------------------------------------------
SKINS = ["#f2c9a0", "#e0a87a", "#b9784e", "#8a5534", "#ffd9b8", "#c98e62"]
HAIRS = ["#2b1d14", "#5a3a22", "#c99a4f", "#1a1a1a", "#8f4a2a", "#b0b0b0", "#e3c77a", "#6b2f2f"]
SHIRTS = ["#3f6fb5", "#b54a4a", "#4a9a6a", "#d9d9d9", "#7a4ab5", "#d9a03f", "#3a3a48",
          "#e07a9a", "#4ab5b0", "#8a8f99", "#a35d2b", "#2f6f4f", "#f0f0e8", "#5b7fd9"]
PANTS = ["#2d3550", "#3a3a40", "#4a3a2a", "#20242e", "#5a5f6b", "#6b5a45"]


def draw_character(direction, frame, pal):
    """direction: 0 down, 1 up, 2 left, 3 right. frame: 0-1 idle, 2-5 walk."""
    c = Canvas(16, 24)
    skin, hair, shirt, pants = pal["skin"], pal["hair"], pal["shirt"], pal["pants"]
    shoes = hexc("#2a2224")
    style = pal["style"]
    walk = frame >= 2
    wf = frame - 2 if walk else 0
    bob = -1 if (walk and wf in (1, 3)) else 0
    breath = 1 if (not walk and frame == 1) else 0
    mirror = direction == 3
    d = 2 if direction == 3 else direction

    if d in (0, 1):
        # legs
        left_up = walk and wf == 1
        right_up = walk and wf == 3
        ll = 3 if left_up else 4
        rl = 3 if right_up else 4
        c.rect(5, 17 + bob, 3, ll, pants)
        c.rect(8, 17 + bob, 3, rl, pants)
        c.vline(7, 17 + bob, 3, shade(pants, 0.8))
        c.rect(5, 17 + bob + ll, 3, 2, shoes)
        c.rect(8, 17 + bob + rl, 3, 2, shoes)
        # torso
        ty = 11 + bob + breath
        c.rect(4, ty, 8, 7 - breath, shirt)
        c.vline(4, ty, 7 - breath, shade(shirt, 1.12))
        c.vline(11, ty, 7 - breath, shade(shirt, 0.82))
        if pal.get("tie") and d == 0:
            c.vline(8, ty + 1, 4, pal["tie"])
            c.vline(7, ty + 1, 3, pal["tie"])
        if pal.get("badge") and d == 0:
            c.p(10, ty + 3, hexc("#f2f2f2"))
            c.p(10, ty + 4, hexc("#4ca6ff"))
        if d == 0:
            c.p(7, ty, skin)
            c.p(8, ty, skin)
        # arms
        la = 1 if (walk and wf == 1) else (-1 if (walk and wf == 3) else 0)
        ra = -la
        c.rect(3, ty + 1 + max(0, la), 1, 4, shirt)
        c.rect(12, ty + 1 + max(0, ra), 1, 4, shirt)
        c.p(3, ty + 5 + max(0, la), skin)
        c.p(12, ty + 5 + max(0, ra), skin)
        # head
        hy = 3 + bob + breath
        c.rect(4, hy, 8, 8, skin)
        c.p(4, hy + 7, (0, 0, 0, 0))
        c.p(11, hy + 7, (0, 0, 0, 0))
        c.vline(11, hy + 1, 6, shade(skin, 0.9))
        if d == 0:
            c.p(6, hy + 4, OUTLINE)
            c.p(9, hy + 4, OUTLINE)
            c.p(7, hy + 6, shade(skin, 0.8))
            c.p(8, hy + 6, shade(skin, 0.8))
            if pal.get("glasses"):
                c.hline(5, hy + 4, 6, hexc("#2b2b33"))
                c.p(6, hy + 4, hexc("#a9d4ec"))
                c.p(9, hy + 4, hexc("#a9d4ec"))
            if pal.get("beard"):
                c.rect(5, hy + 6, 6, 2, hair)
                c.p(7, hy + 6, shade(skin, 0.8))
                c.p(8, hy + 6, shade(skin, 0.8))
        # hair
        if style != "bald":
            c.rect(4, hy - 1, 8, 2, hair)
            c.rect(5, hy - 2, 6, 1, hair)
            if d == 1:
                c.rect(4, hy, 8, 6, hair)
                c.rect(5, hy + 6, 6, 1, shade(hair, 0.85))
            else:
                c.rect(4, hy + 1, 1, 3, hair)
                c.rect(11, hy + 1, 1, 3, hair)
                c.rect(5, hy + 1, 3, 1, hair)
            if style in ("long", "ponytail"):
                if d == 1:
                    c.rect(4, hy + 6, 8, 3 if style == "long" else 1, hair)
                    if style == "ponytail":
                        c.rect(7, hy + 7, 2, 4, hair)
                else:
                    c.rect(3, hy + 1, 1, 8 if style == "long" else 4, hair)
                    c.rect(12, hy + 1, 1, 8 if style == "long" else 4, hair)
            if style == "bun":
                c.rect(6, hy - 4, 4, 2, hair)
            if style == "curly":
                for x in range(3, 13, 2):
                    c.p(x, hy - 1, hair)
                c.p(3, hy + 2, hair)
                c.p(12, hy + 2, hair)
            c.hline(5, hy - 2, 2, shade(hair, 1.25))
        else:
            c.rect(4, hy + 2, 1, 2, hair)
            c.rect(11, hy + 2, 1, 2, hair)
            if d == 1:
                c.rect(5, hy + 4, 6, 1, hair)
    else:
        # side view (facing left); mirrored later for right
        stride = 0
        if walk:
            stride = {0: 0, 1: 2, 2: 0, 3: -2}[wf]
        # back leg
        c.rect(7 - stride // 2 + (1 if stride else 0), 17 + bob, 3, 4, shade(pants, 0.8))
        c.rect(7 - stride // 2 + (1 if stride else 0), 21 + bob, 3, 2, shoes)
        # front leg
        c.rect(6 + stride // 2 - (1 if stride else 0), 17 + bob, 3, 4, pants)
        c.rect(5 + stride // 2 - (1 if stride else 0), 21 + bob, 4, 2, shoes)
        ty = 11 + bob + breath
        c.rect(5, ty, 6, 7 - breath, shirt)
        c.vline(10, ty, 7 - breath, shade(shirt, 0.82))
        if pal.get("badge"):
            c.p(5, ty + 3, hexc("#f2f2f2"))
        hy = 3 + bob + breath
        c.rect(4, hy, 7, 8, skin)
        c.p(4, hy + 7, (0, 0, 0, 0))
        c.p(3, hy + 4, skin)
        c.p(5, hy + 4, OUTLINE)
        if pal.get("glasses"):
            c.hline(4, hy + 4, 3, hexc("#2b2b33"))
            c.p(5, hy + 4, hexc("#a9d4ec"))
        if pal.get("beard"):
            c.rect(4, hy + 6, 4, 2, hair)
        if style != "bald":
            c.rect(4, hy - 1, 7, 2, hair)
            c.rect(5, hy - 2, 5, 1, hair)
            c.rect(8, hy, 3, 5, hair)
            c.p(4, hy + 1, hair)
            if style in ("long",):
                c.rect(8, hy + 5, 3, 4, hair)
            if style == "ponytail":
                c.rect(11, hy + 1, 2, 5, hair)
            if style == "bun":
                c.rect(9, hy - 3, 3, 3, hair)
            if style == "curly":
                c.p(11, hy, hair)
                c.p(11, hy + 2, hair)
        else:
            c.rect(9, hy + 2, 2, 3, hair)
        # arm (swinging)
        swing = 0
        if walk:
            swing = {0: 0, 1: -1, 2: 0, 3: 1}[wf]
        c.rect(7 + swing, ty + 1, 2, 4, shade(shirt, 0.9))
        c.rect(7 + swing, ty + 5, 2, 1, skin)
    c.outline()
    c.shadow(8, 22.5, 5, 1.6)
    if mirror:
        c.img = c.img.transpose(Image.FLIP_LEFT_RIGHT)
        c.px = c.img.load()
    return c


def build_characters():
    rnd = random.Random(42)
    styles = ["short", "long", "bun", "bald", "curly", "ponytail"]
    palettes = []
    # Player: IT polo with badge
    palettes.append({"skin": hexc(SKINS[0]), "hair": hexc(HAIRS[1]), "shirt": hexc("#2b4a7a"),
                     "pants": hexc("#2d3550"), "style": "short", "badge": True})
    presets = [
        # (skin, hair, shirt, pants, style, extras)
        (4, 5, "#3a3a48", 3, "bun", {"glasses": True}),          # 1 CEO
        (0, 0, "#f0f0e8", 1, "short", {"tie": hexc("#8a2b2b")}),  # 2 assistant
        (1, 2, "#7a4ab5", 0, "long", {}),                         # 3
        (0, 3, "#4a9a6a", 1, "short", {"glasses": True}),          # 4
        (2, 3, "#e07a9a", 3, "ponytail", {}),                     # 5
        (5, 1, "#d9a03f", 2, "long", {}),                         # 6
        (0, 4, "#4ab5b0", 0, "curly", {}),                        # 7
        (4, 6, "#b54a4a", 3, "ponytail", {}),                     # 8
        (1, 0, "#3a3a48", 4, "short", {"beard": True}),            # 9
        (0, 2, "#5b7fd9", 0, "bun", {}),                          # 10
        (3, 3, "#f0f0e8", 1, "bald", {"tie": hexc("#2b3a8a")}),   # 11
        (4, 7, "#a35d2b", 3, "long", {}),                         # 12
        (2, 0, "#8a8f99", 0, "short", {}),                        # 13
        (0, 6, "#3f6fb5", 1, "long", {"glasses": True}),           # 14
        (1, 1, "#2f6f4f", 3, "short", {"beard": True, "glasses": True}),  # 15
        (5, 3, "#d9d9d9", 0, "ponytail", {}),                      # 16
        (0, 4, "#4a9a6a", 4, "curly", {}),                        # 17
        (3, 0, "#7a4ab5", 3, "bun", {}),                          # 18
        (4, 2, "#e07a9a", 5, "long", {}),                          # 19
        (0, 5, "#3a3a48", 1, "bald", {"glasses": True, "badge": True}),  # 20 IT boss
        (1, 4, "#2b4a7a", 0, "ponytail", {"badge": True}),        # 21 IT colleague
    ]
    for sk, ha, sh, pa, st, ex in presets:
        pal = {"skin": hexc(SKINS[sk]), "hair": hexc(HAIRS[ha]), "shirt": hexc(sh),
               "pants": hexc(PANTS[pa]), "style": st}
        pal.update(ex)
        palettes.append(pal)
    # spare palettes for new hires
    for _ in range(6):
        palettes.append({"skin": hexc(rnd.choice(SKINS)), "hair": hexc(rnd.choice(HAIRS)),
                         "shirt": hexc(rnd.choice(SHIRTS)), "pants": hexc(rnd.choice(PANTS)),
                         "style": rnd.choice(styles), "glasses": rnd.random() < 0.3})
    for i, pal in enumerate(palettes):
        frames = []
        for direction in range(4):
            for frame in range(6):
                frames.append(draw_character(direction, frame, pal))
        sheet(frames, 6).save(f"assets/characters/char_{i:02d}.png")
    return len(palettes)


# ---------------------------------------------------------------------------
# Furniture & devices
# ---------------------------------------------------------------------------
def finish(c, shadow=None):
    c.outline()
    if shadow:
        c.shadow(*shadow)
    return c


def desk(top=None, front=None):
    top = top or P["desk_top"]
    front = front or P["desk_front"]
    c = Canvas(32, 24)
    c.rect(1, 3, 30, 11, top)
    c.hline(1, 3, 30, shade(top, 1.15))
    c.hline(1, 13, 30, shade(top, 0.85))
    c.rect(1, 14, 30, 7, front)
    c.rect(20, 15, 9, 5, shade(front, 1.12))
    c.hline(23, 17, 3, hexc("#d8c9a0"))
    c.rect(2, 21, 2, 2, P["metal_dark"])
    c.rect(28, 21, 2, 2, P["metal_dark"])
    return finish(c, (16, 22.5, 15, 1.5))


def chair():
    c = Canvas(16, 16)
    # seat seen from behind: backrest in front
    c.rect(4, 2, 8, 5, shade(P["fabric_gray"], 0.9))
    c.rect(3, 6, 10, 6, P["fabric_gray"])
    c.hline(3, 6, 10, shade(P["fabric_gray"], 1.2))
    c.rect(7, 12, 2, 2, P["metal_dark"])
    c.hline(4, 14, 8, P["metal_dark"])
    return finish(c, (8, 14.5, 6, 1.3))


def monitor_frames():
    frames = []
    states = ["off", "on", "error", "locked", "bsod", "isolated"]
    for st in states:
        c = Canvas(16, 14)
        c.rect(1, 0, 14, 10, P["black"])
        scr = {"off": hexc("#15171d"), "on": P["screen_on"], "error": hexc("#b23a3a"),
               "locked": hexc("#2b4a7a"), "bsod": hexc("#2a5bd7"), "isolated": hexc("#d98a2b")}[st]
        c.rect(2, 1, 12, 8, scr)
        if st == "on":
            c.rect(3, 2, 4, 3, hexc("#e9eef5"))
            c.rect(8, 2, 5, 5, hexc("#cfe3f7"))
            c.hline(2, 8, 12, hexc("#1d2433"))
        elif st == "error":
            c.rect(6, 3, 4, 4, hexc("#f2f2f2"))
            c.vline(8, 3, 3, hexc("#b23a3a"))
        elif st == "locked":
            c.rect(5, 4, 6, 2, hexc("#e9eef5"))
        elif st == "bsod":
            c.hline(4, 3, 7, hexc("#f2f2f2"))
            c.hline(4, 5, 5, hexc("#f2f2f2"))
        elif st == "isolated":
            c.rect(7, 2, 2, 4, hexc("#1b1b24"))
            c.p(7, 7, hexc("#1b1b24"))
            c.p(8, 7, hexc("#1b1b24"))
        else:
            c.p(12, 2, hexc("#2a2d38"))
        c.rect(7, 10, 2, 2, P["metal_dark"])
        c.rect(5, 12, 6, 1, P["metal_dark"])
        c.outline()
        frames.append(c)
    return sheet(frames, len(frames))


def laptop():
    c = Canvas(14, 10)
    c.rect(1, 0, 12, 6, P["metal"])
    c.rect(2, 1, 10, 4, P["screen_on"])
    c.rect(0, 6, 14, 3, shade(P["metal"], 1.15))
    c.hline(2, 7, 10, shade(P["metal"], 0.8))
    return finish(c)


def keyboard_on_desk():
    c = Canvas(12, 4)
    c.rect(0, 0, 12, 3, hexc("#e6e6e0"))
    for x in range(1, 11, 2):
        c.p(x, 1, hexc("#9a9a96"))
    return c


def printer_frames():
    frames = []
    for st in ("ok", "error_on", "error_off", "printing"):
        c = Canvas(20, 24)
        body = P["plastic"]
        c.rect(1, 6, 18, 15, body)
        c.hline(1, 6, 18, shade(body, 1.08))
        c.rect(1, 18, 18, 3, shade(body, 0.85))
        c.rect(3, 2, 14, 5, shade(body, 0.92))
        c.rect(4, 3, 12, 2, P["paper"])
        c.rect(3, 9, 9, 3, hexc("#2d3038"))
        c.rect(4, 10, 4, 1, hexc("#7fd0ff"))
        led = {"ok": P["led_g"], "error_on": P["led_r"], "error_off": hexc("#5a2020"),
               "printing": P["led_y"]}[st]
        c.p(15, 10, led)
        c.p(16, 10, led)
        c.rect(4, 14, 12, 2, hexc("#9a9a96"))
        if st == "printing":
            c.rect(5, 12, 10, 4, P["paper"])
            c.hline(6, 13, 7, hexc("#555555"))
        c.rect(2, 21, 2, 2, P["metal_dark"])
        c.rect(16, 21, 2, 2, P["metal_dark"])
        frames.append(finish(c, (10, 22.5, 9, 1.5)))
    return sheet(frames, 4)


def rack_frames(kind="server"):
    frames = []
    statuses = ["ok", "warn", "error", "off"]
    for si, st in enumerate(statuses):
        for blink in range(2):
            c = Canvas(16, 32)
            c.rect(1, 1, 14, 30, hexc("#1e2027"))
            c.rect(2, 2, 12, 27, hexc("#2b2e38"))
            c.hline(1, 1, 14, hexc("#3a3e4a"))
            rnd = random.Random(si * 10 + (0 if kind == "server" else 5))
            for u in range(4, 28, 4):
                c.rect(3, u, 10, 3, hexc("#383c48"))
                c.hline(3, u, 10, hexc("#464b58"))
                if kind == "server":
                    c.rect(4, u + 1, 4, 1, hexc("#22242c"))
                else:
                    for px in range(4, 12):
                        c.p(px, u + 1, hexc("#1a1c22") if px % 2 else hexc("#55607a"))
                if st == "off":
                    continue
                col = {"ok": P["led_g"], "warn": P["led_y"], "error": P["led_r"]}[st]
                on = (rnd.random() > 0.4) ^ (blink == 1)
                c.p(11, u + 1, col if on else shade(col, 0.4))
                c.p(9, u + 1, P["led_b"] if (u // 4 + blink) % 2 else shade(P["led_b"], 0.4))
                if kind == "network":
                    for px in range(4, 12, 2):
                        if rnd.random() > 0.3:
                            c.p(px, u + 2, P["led_g"] if (px + blink) % 4 else shade(P["led_g"], 0.4))
            if kind == "network":
                cols = [hexc("#e0c040"), hexc("#4ca6ff"), hexc("#ff7a4c"), hexc("#4cff7a")]
                for i in range(4):
                    c.vline(4 + i * 2, 29, 2, cols[i])
            c.rect(2, 30, 3, 1, hexc("#111111"))
            c.rect(11, 30, 3, 1, hexc("#111111"))
            frames.append(finish(c, (8, 30.5, 7, 1.5)))
    return sheet(frames, 2)


def ac_frames():
    frames = []
    for st in ("ok", "fail"):
        c = Canvas(16, 32)
        c.rect(1, 2, 14, 28, hexc("#e9e9e4"))
        c.hline(1, 2, 14, hexc("#ffffff"))
        for y in range(6, 22, 2):
            c.hline(3, y, 10, hexc("#b9b9b4"))
        c.rect(4, 23, 8, 4, hexc("#20242e"))
        c.rect(5, 24, 6, 2, hexc("#4ca6ff") if st == "ok" else hexc("#ff4c4c"))
        frames.append(finish(c, (8, 30.5, 7, 1.5)))
    return sheet(frames, 2)


def ups_frames():
    frames = []
    for st in ("ok", "battery"):
        c = Canvas(16, 20)
        c.rect(2, 2, 12, 16, hexc("#26282f"))
        c.hline(2, 2, 12, hexc("#3a3d47"))
        c.rect(4, 5, 8, 4, hexc("#121418"))
        c.rect(5, 6, 6, 2, P["led_g"] if st == "ok" else hexc("#ff9a3c"))
        for y in range(11, 17, 2):
            c.hline(4, y, 8, hexc("#3a3d47"))
        frames.append(finish(c, (8, 18.5, 6, 1.3)))
    return sheet(frames, 2)


def tape_library_frames():
    frames = []
    for st in ("ok", "error"):
        c = Canvas(32, 32)
        c.rect(1, 2, 30, 28, hexc("#2b2e38"))
        c.hline(1, 2, 30, hexc("#3e4250"))
        c.rect(3, 5, 18, 20, hexc("#1a1c22"))
        for y in range(6, 24, 3):
            for x in range(4, 20, 3):
                c.rect(x, y, 2, 2, hexc("#5a6070") if (x + y) % 2 else hexc("#4a7aa0"))
        c.rect(23, 6, 6, 4, hexc("#121418"))
        c.rect(24, 7, 4, 2, P["led_g"] if st == "ok" else P["led_r"])
        c.rect(23, 13, 6, 2, hexc("#444956"))
        frames.append(finish(c, (16, 30.5, 15, 1.5)))
    return sheet(frames, 2)


def soc_wall_frames():
    frames = []
    for st in range(3):
        c = Canvas(48, 24)
        c.rect(0, 2, 48, 18, hexc("#14161c"))
        for i in range(3):
            x = 1 + i * 16
            bg = hexc("#0e2233") if st < 2 else hexc("#3a0e12")
            c.rect(x, 3, 14, 16, bg)
            rnd = random.Random(i * 7 + st)
            if i == 0:
                pts = [rnd.randint(6, 16) for _ in range(12)]
                for k, v in enumerate(pts):
                    c.vline(x + 1 + k, v, 18 - v, hexc("#2fd18a") if st < 2 else hexc("#ff5a5a"))
            elif i == 1:
                c.rect(x + 2, 6, 10, 8, hexc("#1d4a6b"))
                for _ in range(5):
                    c.p(x + 2 + rnd.randrange(10), 6 + rnd.randrange(8),
                        hexc("#ffd84c") if st < 2 else hexc("#ff4c4c"))
            else:
                for row in range(5, 18, 2):
                    w = rnd.randint(4, 12)
                    c.hline(x + 1, row, w, hexc("#4ca6ff") if st < 2 else hexc("#ff9a9a"))
        c.rect(22, 20, 4, 3, hexc("#2b2e38"))
        frames.append(finish(c))
    return sheet(frames, 3)


def wall_board(kind):
    frames = []
    variants = ["normal", "alert"] if kind == "dashboard" else ["normal"]
    for v in variants:
        c = Canvas(32, 22)
        if kind == "whiteboard":
            c.rect(1, 2, 30, 17, hexc("#f4f4f0"))
            c.frame(1, 2, 30, 17, hexc("#a0a4ac"))
            c.hline(4, 6, 10, hexc("#3a5bd9"))
            c.hline(4, 9, 14, hexc("#d93a3a"))
            c.hline(4, 12, 8, hexc("#2f9a4a"))
            c.rect(20, 6, 7, 7, hexc("#ffe680"))
            c.rect(6, 19, 20, 1, hexc("#7a7e88"))
        elif kind == "corkboard":
            c.rect(1, 2, 30, 17, hexc("#b88a5a"))
            c.frame(1, 2, 30, 17, hexc("#6b4a2a"))
            for (x, y, col) in [(4, 4, "#fff3a0"), (12, 6, "#ffffff"), (21, 4, "#a0d8ff"), (8, 12, "#ffc0c0"), (20, 12, "#ffffff")]:
                c.rect(x, y, 7, 5, hexc(col))
                c.p(x + 3, y, hexc("#d93a3a"))
        else:  # dashboard screen
            c.rect(0, 2, 32, 18, hexc("#14161c"))
            bg = hexc("#10263a") if v == "normal" else hexc("#3a1010")
            c.rect(1, 3, 30, 16, bg)
            for i, w in enumerate([18, 12, 22, 9, 15]):
                col = hexc("#4ca6ff") if v == "normal" else hexc("#ff6a6a")
                c.hline(3, 5 + i * 3, w, col)
                c.p(3 + w + 2, 5 + i * 3, P["led_g"] if (i % 3) else P["led_r"])
        frames.append(finish(c))
    return sheet(frames, len(frames))


def plant(big=False):
    w, h = (16, 28) if big else (12, 18)
    c = Canvas(w, h)
    pot_h = 6 if big else 5
    c.rect(2, h - pot_h - 1, w - 4, pot_h, P["pot"])
    c.hline(2, h - pot_h - 1, w - 4, shade(P["pot"], 1.2))
    rnd = random.Random(w)
    cx = w // 2
    top = 1
    for _ in range(40 if big else 22):
        ang = rnd.uniform(-math.pi, 0)
        r = rnd.uniform(1, (w / 2) - 1)
        x = int(cx + math.cos(ang) * r)
        y = int((h - pot_h - 3) + math.sin(ang) * rnd.uniform(2, h - pot_h - 4))
        col = P["leaf"] if rnd.random() > 0.35 else P["leaf_dark"]
        c.rect(x - 1, max(top, y), 2, 2, col)
    c.vline(cx, h - pot_h - 5, 4, P["leaf_dark"])
    return finish(c, (w / 2, h - 1.5, w / 2 - 1, 1.3))


def couch(color):
    c = Canvas(32, 20)
    c.rect(1, 2, 30, 7, shade(color, 0.85))
    c.rect(1, 8, 30, 8, color)
    c.hline(2, 8, 28, shade(color, 1.18))
    c.vline(16, 9, 6, shade(color, 0.8))
    c.rect(0, 5, 3, 11, shade(color, 0.75))
    c.rect(29, 5, 3, 11, shade(color, 0.75))
    c.rect(2, 16, 2, 2, P["metal_dark"])
    c.rect(28, 16, 2, 2, P["metal_dark"])
    return finish(c, (16, 18.5, 15, 1.4))


def armchair(color):
    c = Canvas(16, 18)
    c.rect(2, 2, 12, 6, shade(color, 0.85))
    c.rect(2, 7, 12, 7, color)
    c.rect(1, 5, 2, 9, shade(color, 0.75))
    c.rect(13, 5, 2, 9, shade(color, 0.75))
    c.hline(3, 7, 10, shade(color, 1.18))
    return finish(c, (8, 16.5, 7, 1.3))


def table(w_tiles=2, h_px=20, top=None):
    top = top or hexc("#c9a27a")
    w = w_tiles * 16
    c = Canvas(w, h_px)
    c.rect(1, 2, w - 2, h_px - 8, top)
    c.hline(1, 2, w - 2, shade(top, 1.15))
    c.rect(1, h_px - 6, w - 2, 3, shade(top, 0.7))
    c.rect(2, h_px - 3, 2, 2, P["metal_dark"])
    c.rect(w - 4, h_px - 3, 2, 2, P["metal_dark"])
    return finish(c, (w / 2, h_px - 1.5, w / 2 - 1, 1.4))


def meeting_table():
    c = Canvas(64, 36)
    top = hexc("#5a3e2a")
    c.rect(2, 4, 60, 22, top)
    c.hline(2, 4, 60, shade(top, 1.25))
    c.rect(2, 26, 60, 5, shade(top, 0.7))
    for x in (8, 24, 40, 52):
        c.rect(x, 8, 6, 4, P["paper"])
    c.rect(28, 14, 8, 6, hexc("#2b2e38"))
    c.p(31, 16, P["led_g"])
    c.rect(4, 31, 2, 3, P["metal_dark"])
    c.rect(58, 31, 2, 3, P["metal_dark"])
    return finish(c, (32, 34, 31, 1.6))


def bookshelf():
    c = Canvas(32, 32)
    wood = hexc("#6b4a30")
    c.rect(1, 1, 30, 29, wood)
    rnd = random.Random(3)
    for shelf_y in (3, 11, 19):
        c.rect(3, shelf_y, 26, 7, shade(wood, 0.6))
        x = 3
        while x < 28:
            bw = rnd.randint(1, 3)
            col = hexc(rnd.choice(["#b54a4a", "#3f6fb5", "#4a9a6a", "#d9a03f", "#e6e6e0", "#7a4ab5"]))
            bh = rnd.randint(5, 7)
            c.rect(x, shelf_y + 7 - bh, bw, bh, col)
            x += bw + (1 if rnd.random() > 0.7 else 0)
        c.hline(2, shelf_y + 7, 28, shade(wood, 1.2))
    return finish(c, (16, 30.5, 15, 1.4))


def cabinet():
    c = Canvas(16, 24)
    col = hexc("#8a8f99")
    c.rect(2, 2, 12, 20, col)
    c.hline(2, 2, 12, shade(col, 1.2))
    for y in (4, 10, 16):
        c.rect(3, y, 10, 5, shade(col, 1.05))
        c.hline(6, y + 2, 4, hexc("#3a3d47"))
    return finish(c, (8, 22.5, 7, 1.3))


def storage_shelf():
    c = Canvas(32, 32)
    metal = hexc("#7a808c")
    c.vline(1, 1, 30, metal)
    c.vline(30, 1, 30, metal)
    rnd = random.Random(9)
    for y in (6, 15, 24):
        c.rect(1, y, 30, 2, shade(metal, 1.1))
        x = 3
        while x < 27:
            bw = rnd.randint(5, 8)
            bh = rnd.randint(3, 5)
            col = hexc(rnd.choice(["#c9a06a", "#b88a55", "#d8b888", "#4a6fa0", "#e6e6e0"]))
            c.rect(x, y - bh, min(bw, 29 - x), bh, col)
            c.hline(x, y - bh, min(bw, 29 - x), shade(col, 1.15))
            x += bw + 1
    return finish(c, (16, 30.5, 15, 1.4))


def crate():
    c = Canvas(16, 16)
    col = hexc("#c9a06a")
    c.rect(1, 3, 14, 11, col)
    c.rect(1, 3, 14, 3, shade(col, 1.15))
    c.hline(1, 8, 14, shade(col, 0.8))
    c.vline(8, 6, 8, shade(col, 0.85))
    return finish(c, (8, 14.5, 7, 1.2))


def coffee_machine():
    c = Canvas(14, 20)
    c.rect(1, 2, 12, 16, hexc("#2b2e38"))
    c.hline(1, 2, 12, hexc("#454956"))
    c.rect(3, 4, 8, 3, hexc("#121418"))
    c.p(4, 5, P["led_g"])
    c.rect(4, 10, 6, 5, hexc("#1a1c22"))
    c.rect(5, 12, 4, 3, hexc("#f2efe6"))
    c.p(6, 11, hexc("#6b4a30"))
    return finish(c, (7, 18.5, 6, 1.2))


def fridge():
    c = Canvas(16, 30)
    col = hexc("#e9e9e4")
    c.rect(1, 1, 14, 27, col)
    c.hline(1, 11, 14, shade(col, 0.8))
    c.vline(12, 4, 5, hexc("#9a9a96"))
    c.vline(12, 14, 8, hexc("#9a9a96"))
    c.p(4, 5, hexc("#e05a5a"))
    c.p(6, 6, hexc("#5ab0e0"))
    return finish(c, (8, 28.5, 7, 1.3))


def vending():
    c = Canvas(16, 30)
    c.rect(1, 1, 14, 27, hexc("#b54a4a"))
    c.rect(2, 3, 9, 20, hexc("#20242e"))
    rnd = random.Random(4)
    for y in range(4, 22, 4):
        for x in range(3, 10, 2):
            c.rect(x, y, 1, 3, hexc(rnd.choice(["#ffd84c", "#4cff7a", "#4ca6ff", "#ff7a4c", "#f2f2f2"])))
    c.rect(12, 6, 2, 6, hexc("#2b2e38"))
    c.rect(3, 24, 8, 2, hexc("#121418"))
    return finish(c, (8, 28.5, 7, 1.3))


def water_cooler():
    c = Canvas(12, 24)
    c.rect(3, 1, 6, 7, hexc("#8fc3e0"))
    c.hline(4, 2, 2, hexc("#d9f0ff"))
    c.rect(2, 8, 8, 13, hexc("#e9e9e4"))
    c.p(4, 11, hexc("#4ca6ff"))
    c.p(7, 11, hexc("#ff4c4c"))
    return finish(c, (6, 22.5, 5, 1.2))


def kitchen_counter():
    c = Canvas(48, 22)
    top = hexc("#d8d4cc")
    c.rect(0, 2, 48, 6, top)
    c.hline(0, 2, 48, shade(top, 1.08))
    c.rect(0, 8, 48, 12, hexc("#6b8aa0"))
    for x in (1, 17, 33):
        c.rect(x, 9, 14, 10, hexc("#7a9ab0"))
        c.hline(x + 5, 11, 4, hexc("#3a3d47"))
    c.rect(8, 3, 10, 4, hexc("#9aa4ae"))
    c.rect(9, 4, 8, 2, hexc("#7a848e"))
    c.rect(30, 0, 10, 6, hexc("#2b2e38"))
    c.rect(31, 1, 6, 4, hexc("#121418"))
    return finish(c, (24, 20.5, 23, 1.4))


def toilet():
    c = Canvas(14, 18)
    c.rect(3, 1, 8, 6, hexc("#f2f2ee"))
    c.ellipse(7, 11, 5, 4.5, hexc("#f2f2ee"))
    c.ellipse(7, 11, 3, 2.5, hexc("#bcd4da"))
    return finish(c, (7, 16.5, 5, 1.2))


def sink():
    c = Canvas(16, 22)
    c.rect(3, 1, 10, 8, hexc("#bfe0ee"))
    c.frame(3, 1, 10, 8, hexc("#8a9aa4"))
    c.p(5, 3, hexc("#ffffff"))
    c.rect(1, 11, 14, 6, hexc("#f2f2ee"))
    c.ellipse(8, 13.5, 5, 2, hexc("#bcd4da"))
    c.rect(7, 10, 2, 2, hexc("#9aa4ae"))
    c.rect(6, 17, 4, 3, hexc("#d8d8d2"))
    return finish(c, (8, 20.5, 6, 1.2))


def reception_desk():
    c = Canvas(48, 26)
    top = hexc("#e9e2d6")
    c.rect(1, 3, 46, 9, top)
    c.hline(1, 3, 46, shade(top, 1.05))
    c.rect(1, 12, 46, 10, hexc("#2b4a7a"))
    c.hline(1, 12, 46, hexc("#3e6aa8"))
    c.rect(18, 15, 12, 4, hexc("#e9e2d6"))
    c.hline(20, 16, 8, hexc("#2b4a7a"))
    c.hline(20, 17, 5, hexc("#2b4a7a"))
    return finish(c, (24, 23.5, 23, 1.5))


def door_frames():
    frames = []
    for st in ("closed", "open", "locked"):
        c = Canvas(32, 16)
        frame_col = hexc("#5a6070")
        c.rect(0, 0, 32, 16, frame_col)
        if st == "open":
            c.rect(2, 2, 3, 12, hexc("#9fd0ea"))
            c.rect(27, 2, 3, 12, hexc("#9fd0ea"))
            c.rect(5, 2, 22, 14, (0, 0, 0, 0))
        else:
            c.rect(2, 2, 13, 12, hexc("#9fd0ea"))
            c.rect(17, 2, 13, 12, hexc("#9fd0ea"))
            c.vline(4, 3, 4, hexc("#dff3ff"))
            c.vline(19, 3, 4, hexc("#dff3ff"))
            c.vline(15, 2, 12, frame_col)
            c.vline(16, 2, 12, frame_col)
            c.rect(13, 7, 1, 3, hexc("#d0d0d0"))
            c.rect(18, 7, 1, 3, hexc("#d0d0d0"))
        led = {"closed": P["led_g"], "open": P["led_g"], "locked": P["led_r"]}[st]
        c.rect(28, 0, 3, 2, hexc("#20242e"))
        c.p(29, 0, led)
        frames.append(c)
    return sheet(frames, 3)


def exit_door():
    c = Canvas(32, 16)
    c.rect(0, 0, 32, 16, hexc("#5a6070"))
    c.rect(2, 3, 13, 13, hexc("#9fd0ea"))
    c.rect(17, 3, 13, 13, hexc("#9fd0ea"))
    c.rect(10, 0, 12, 3, hexc("#1f7a3a"))
    c.hline(12, 1, 8, hexc("#c8ffd8"))
    return c


def small_items():
    items = {}
    c = Canvas(8, 24)
    c.rect(3, 6, 2, 16, P["metal_dark"])
    c.rect(1, 1, 6, 5, hexc("#f2e6c0"))
    c.rect(2, 22, 4, 1, P["metal_dark"])
    items["floor_lamp"] = finish(c, (4, 22.5, 3, 1))
    c = Canvas(10, 12)
    c.rect(1, 2, 8, 9, hexc("#5c6070"))
    c.hline(1, 2, 8, hexc("#7a808c"))
    c.p(4, 3, hexc("#f2efe6"))
    items["trash_bin"] = finish(c, (5, 11, 4, 1))
    c = Canvas(12, 8)
    c.rect(1, 2, 10, 5, hexc("#2b2e38"))
    c.rect(2, 1, 4, 2, hexc("#2b2e38"))
    c.rect(7, 3, 3, 3, hexc("#5a6070"))
    items["phone"] = finish(c)
    c = Canvas(12, 8)
    c.rect(1, 2, 10, 5, hexc("#2b2e38"))
    c.rect(2, 0, 4, 2, hexc("#2b2e38"))
    c.rect(7, 3, 3, 3, P["led_r"])
    items["phone_ring"] = finish(c)
    c = Canvas(12, 10)
    for i in range(4):
        c.rect(1 + i % 2, 6 - i * 2, 9, 2, P["paper"] if i % 2 else hexc("#f6f0d8"))
    c.hline(2, 2, 6, hexc("#7a7e88"))
    items["documents"] = finish(c)
    c = Canvas(8, 14)
    c.rect(2, 3, 4, 10, hexc("#d93a3a"))
    c.rect(3, 1, 2, 2, hexc("#2b2e38"))
    items["extinguisher"] = finish(c)
    c = Canvas(10, 6)
    c.rect(0, 1, 10, 4, hexc("#e9e9e4"))
    c.p(5, 2, P["led_g"])
    items["access_point"] = finish(c)
    c = Canvas(10, 6)
    c.rect(0, 1, 10, 4, hexc("#e9e9e4"))
    c.p(5, 2, P["led_r"])
    items["access_point_down"] = finish(c)
    c = Canvas(16, 20)
    c.rect(1, 4, 14, 14, hexc("#2f8a4a"))
    c.hline(1, 4, 14, hexc("#3fa85c"))
    c.rect(4, 1, 8, 3, hexc("#1f5a32"))
    c.rect(5, 8, 6, 6, hexc("#e9f5ea"))
    c.p(7, 10, hexc("#2f8a4a"))
    c.p(8, 11, hexc("#2f8a4a"))
    items["ewaste_bin"] = finish(c, (8, 18.5, 7, 1.2))
    c = Canvas(12, 16)
    c.rect(1, 5, 10, 10, hexc("#3a3d47"))
    c.rect(1, 3, 10, 3, hexc("#5a5f6b"))
    c.hline(3, 4, 6, hexc("#121418"))
    c.p(9, 7, P["led_g"])
    items["shredder"] = finish(c, (6, 15, 5, 1))
    c = Canvas(10, 10)
    c.ellipse(5, 5, 4.5, 4.5, hexc("#f2f2ee"))
    c.vline(5, 2, 3, OUTLINE)
    c.hline(5, 5, 2, OUTLINE)
    items["wall_clock"] = finish(c)
    c = Canvas(14, 12)
    c.rect(1, 1, 12, 10, hexc("#6b4a30"))
    c.rect(2, 2, 10, 8, hexc("#8fc3e0"))
    c.rect(2, 6, 10, 4, hexc("#4f9a4a"))
    c.ellipse(9, 4, 1.5, 1.5, hexc("#ffe680"))
    items["picture"] = finish(c)
    c = Canvas(16, 14)
    c.ellipse(8, 8, 7, 5, hexc("#d9a03f"))
    c.ellipse(8, 7, 5, 3, shade(hexc("#d9a03f"), 1.15))
    items["beanbag"] = finish(c, (8, 12.5, 7, 1.2))
    c = Canvas(32, 20)
    c.rect(0, 2, 32, 16, hexc("#14161c"))
    c.rect(1, 3, 30, 14, hexc("#1d4a6b"))
    c.rect(3, 5, 12, 8, hexc("#e9eef5"))
    c.rect(17, 5, 12, 3, hexc("#cfe3f7"))
    items["tv_on"] = finish(c)
    c = Canvas(32, 20)
    c.rect(0, 2, 32, 16, hexc("#14161c"))
    c.rect(1, 3, 30, 14, hexc("#20242e"))
    c.rect(10, 8, 12, 3, hexc("#5a6070"))
    items["tv_off"] = finish(c)
    c = Canvas(32, 20)
    c.rect(0, 2, 32, 16, hexc("#14161c"))
    c.rect(1, 3, 30, 14, hexc("#2a5bd7"))
    c.hline(5, 7, 20, hexc("#f2f2f2"))
    c.hline(5, 10, 14, hexc("#f2f2f2"))
    items["tv_error"] = finish(c)
    c = Canvas(12, 10)
    c.rect(1, 2, 10, 7, hexc("#d9a03f"))
    c.rect(1, 2, 10, 2, hexc("#e8b85a"))
    items["box_small"] = finish(c)
    c = Canvas(10, 6)
    c.rect(1, 1, 8, 4, hexc("#2b2e38"))
    c.rect(2, 2, 2, 1, hexc("#4ca6ff"))
    items["usb_stick_floor"] = finish(c)
    return items


def build_furniture():
    desk().save("assets/furniture/desk.png")
    desk(hexc("#e2ddd2"), hexc("#9aa0a8")).save("assets/furniture/desk_white.png")
    desk(hexc("#5a3e2a"), hexc("#3e2a1c")).save("assets/furniture/desk_exec.png")
    chair().save("assets/furniture/chair.png")
    monitor_frames().save("assets/computers/monitor.png")
    laptop().save("assets/computers/laptop.png")
    keyboard_on_desk().save("assets/computers/keyboard.png")
    printer_frames().save("assets/computers/printer.png")
    rack_frames("server").save("assets/servers/server_rack.png")
    rack_frames("network").save("assets/network/network_rack.png")
    ac_frames().save("assets/servers/ac_unit.png")
    ups_frames().save("assets/servers/ups.png")
    tape_library_frames().save("assets/servers/tape_library.png")
    soc_wall_frames().save("assets/computers/soc_wall.png")
    wall_board("whiteboard").save("assets/furniture/whiteboard.png")
    wall_board("corkboard").save("assets/furniture/corkboard.png")
    wall_board("dashboard").save("assets/computers/ticket_dashboard.png")
    plant(False).save("assets/furniture/plant_small.png")
    plant(True).save("assets/furniture/plant_big.png")
    couch(P["fabric_blue"]).save("assets/furniture/couch_blue.png")
    couch(P["fabric_green"]).save("assets/furniture/couch_green.png")
    armchair(hexc("#8a4f4b")).save("assets/furniture/armchair.png")
    table(2, 20).save("assets/furniture/table.png")
    table(1, 18).save("assets/furniture/table_small.png")
    meeting_table().save("assets/furniture/meeting_table.png")
    bookshelf().save("assets/furniture/bookshelf.png")
    cabinet().save("assets/furniture/cabinet.png")
    storage_shelf().save("assets/furniture/storage_shelf.png")
    crate().save("assets/furniture/crate.png")
    coffee_machine().save("assets/furniture/coffee_machine.png")
    fridge().save("assets/furniture/fridge.png")
    vending().save("assets/furniture/vending.png")
    water_cooler().save("assets/furniture/water_cooler.png")
    kitchen_counter().save("assets/furniture/kitchen_counter.png")
    toilet().save("assets/furniture/toilet.png")
    sink().save("assets/furniture/sink.png")
    reception_desk().save("assets/furniture/reception_desk.png")
    door_frames().save("assets/furniture/door.png")
    exit_door().save("assets/furniture/exit_door.png")
    for name, c in small_items().items():
        folder = "network" if name.startswith("access_point") else "furniture"
        if name.startswith("tv_"):
            folder = "computers"
        if name.startswith("phone"):
            folder = "computers"
        c.save(f"assets/{folder}/{name}.png")


# ---------------------------------------------------------------------------
# Icons (apps 32x32, items 16x16, ui)
# ---------------------------------------------------------------------------
def app_icon(bg, draw_fn):
    c = Canvas(32, 32)
    c.rect(2, 2, 28, 28, bg)
    c.rect(2, 2, 28, 3, shade(bg, 1.2))
    c.rect(2, 27, 28, 3, shade(bg, 0.8))
    for (x, y) in [(2, 2), (29, 2), (2, 29), (29, 29)]:
        c.p(x, y, (0, 0, 0, 0))
    draw_fn(c)
    c.outline()
    return c


def build_icons():
    W = hexc("#f2f4f8")
    D = hexc("#1b1b24")

    def ticket(c):
        c.rect(9, 7, 14, 18, W)
        c.rect(12, 5, 8, 4, hexc("#9aa4ae"))
        for y in (12, 16, 20):
            c.hline(12, y, 8, hexc("#5a6070"))
        c.p(20, 20, hexc("#2fbf5a"))
        c.p(21, 19, hexc("#2fbf5a"))

    def ad(c):
        c.ellipse(12, 12, 3.5, 3.5, W)
        c.rect(7, 17, 10, 7, W)
        c.ellipse(21, 13, 3, 3, hexc("#cfe3f7"))
        c.rect(17, 18, 9, 6, hexc("#cfe3f7"))

    def server(c):
        for i, y in enumerate((7, 14, 21)):
            c.rect(8, y, 16, 5, hexc("#2b2e38"))
            c.p(20, y + 2, hexc("#4cff7a") if i < 2 else hexc("#ffd84c"))
            c.hline(10, y + 2, 6, hexc("#5a6070"))

    def network(c):
        pts = [(16, 8), (9, 22), (23, 22)]
        for a in pts:
            for b in pts:
                x0, y0 = a
                x1, y1 = b
                for t in np.linspace(0, 1, 20):
                    c.p(int(x0 + (x1 - x0) * t), int(y0 + (y1 - y0) * t), W)
        for (x, y) in pts:
            c.rect(x - 3, y - 3, 6, 6, hexc("#ffd84c"))

    def security(c):
        for y in range(7, 26):
            w = 14 if y < 17 else max(2, 14 - (y - 17) * 2)
            c.hline(16 - w // 2, y, w, W)
        c.rect(14, 12, 4, 7, hexc("#2fbf5a"))
        c.rect(12, 14, 8, 3, hexc("#2fbf5a"))

    def mail(c):
        c.rect(7, 10, 18, 13, W)
        for i in range(9):
            c.p(7 + i, 10 + i // 1 // 1 if i < 7 else 16, hexc("#9aa4ae"))
            c.p(24 - i, 10 + i if i < 7 else 16, hexc("#9aa4ae"))

    def asset(c):
        c.rect(8, 9, 16, 10, hexc("#2b2e38"))
        c.rect(9, 10, 14, 8, hexc("#7fd0ff"))
        c.rect(6, 19, 20, 3, W)

    def kb(c):
        c.rect(8, 7, 16, 19, W)
        c.vline(11, 7, 19, hexc("#9aa4ae"))
        for y in (11, 14, 17):
            c.hline(13, y, 8, hexc("#5a6070"))

    def terminal(c):
        c.rect(6, 8, 20, 16, hexc("#121418"))
        c.p(9, 12, hexc("#4cff7a"))
        c.p(10, 13, hexc("#4cff7a"))
        c.p(9, 14, hexc("#4cff7a"))
        c.hline(12, 16, 5, hexc("#4cff7a"))

    def backup(c):
        c.ellipse(16, 10, 8, 3, W)
        c.rect(8, 10, 16, 12, W)
        c.ellipse(16, 22, 8, 3, W)
        c.hline(8, 14, 16, hexc("#9aa4ae"))
        c.hline(8, 18, 16, hexc("#9aa4ae"))

    def shop(c):
        c.rect(8, 11, 16, 9, W)
        c.hline(6, 9, 4, W)
        c.rect(10, 22, 3, 3, W)
        c.rect(19, 22, 3, 3, W)

    def settings(c):
        c.ellipse(16, 16, 8, 8, W)
        c.ellipse(16, 16, 3, 3, hexc("#5a6070"))

    def power(c):
        c.ellipse(16, 17, 8, 8, W)
        c.ellipse(16, 17, 5.5, 5.5, hexc("#b54a4a"))
        c.rect(15, 6, 3, 10, W)

    def files(c):
        c.rect(7, 10, 18, 14, hexc("#ffd84c"))
        c.rect(7, 8, 8, 3, hexc("#ffd84c"))

    icons = {
        "ticketdesk": (hexc("#2f6fd0"), ticket), "active_directory": (hexc("#6a4ab5"), ad),
        "server_manager": (hexc("#3a4a5e"), server), "network_monitor": (hexc("#1f8a8a"), network),
        "security_center": (hexc("#b53a3a"), security), "mail": (hexc("#3a8ad0"), mail),
        "asset_manager": (hexc("#d07a2f"), asset), "knowledge_base": (hexc("#4a8a3a"), kb),
        "terminal": (hexc("#2b2e38"), terminal), "backup_manager": (hexc("#5a6a8a"), backup),
        "shop": (hexc("#2f9a6a"), shop), "settings": (hexc("#6a6f7a"), settings),
        "power": (hexc("#3a3d47"), power), "files": (hexc("#8a6a2f"), files),
    }
    for name, (bg, fn) in icons.items():
        app_icon(bg, fn).save(f"assets/icons/app_{name}.png")

    # item icons 16x16
    def item(draw):
        c = Canvas(16, 16)
        draw(c)
        c.outline()
        return c

    G = hexc("#3a8a3a")
    item_defs = {
        "cable": lambda c: (c.rect(3, 3, 3, 3, hexc("#4ca6ff")), c.rect(10, 10, 3, 3, hexc("#4ca6ff")),
                            [c.p(5 + i, 5 + i, hexc("#4a7ab0")) for i in range(6)]),
        "usb_stick": lambda c: (c.rect(4, 6, 8, 5, hexc("#2b2e38")), c.rect(12, 7, 2, 3, hexc("#c0c4cc"))),
        "keyboard": lambda c: (c.rect(1, 5, 14, 7, hexc("#e6e6e0")),
                               [c.p(x, y, hexc("#7a7e88")) for x in range(2, 14, 2) for y in (7, 9)]),
        "mouse": lambda c: (c.ellipse(8, 9, 4, 5, hexc("#e6e6e0")), c.vline(8, 4, 4, hexc("#7a7e88"))),
        "monitor": lambda c: (c.rect(1, 2, 14, 9, hexc("#2b2e38")), c.rect(2, 3, 12, 7, hexc("#3d7fc6")),
                              c.rect(6, 11, 4, 3, hexc("#5a5f6b"))),
        "nic": lambda c: (c.rect(1, 4, 14, 7, G), c.rect(10, 5, 4, 4, hexc("#c0c4cc")),
                          c.hline(2, 11, 8, hexc("#ffd84c"))),
        "hdd": lambda c: (c.rect(2, 2, 12, 12, hexc("#9aa0a8")), c.ellipse(8, 7, 4, 4, hexc("#c8ccd4")),
                          c.p(8, 7, hexc("#3a3d47"))),
        "ssd": lambda c: (c.rect(2, 4, 12, 8, hexc("#2b2e38")), c.rect(4, 6, 6, 2, hexc("#4ca6ff"))),
        "ram": lambda c: (c.rect(1, 5, 14, 6, G), [c.rect(x, 6, 2, 3, hexc("#2b2e38")) for x in (2, 5, 8, 11)],
                          c.hline(1, 11, 14, hexc("#ffd84c"))),
        "laptop": lambda c: (c.rect(2, 3, 12, 7, hexc("#6c707c")), c.rect(3, 4, 10, 5, hexc("#3d7fc6")),
                             c.rect(1, 10, 14, 3, hexc("#9aa0a8"))),
        "printer": lambda c: (c.rect(2, 5, 12, 8, hexc("#d7d7d2")), c.rect(4, 2, 8, 4, hexc("#f2efe6")),
                              c.p(11, 8, hexc("#4cff7a"))),
        "net_adapter": lambda c: (c.rect(3, 5, 8, 6, hexc("#2b2e38")), c.rect(11, 6, 3, 4, hexc("#c0c4cc")),
                                  c.p(5, 7, hexc("#4cff7a"))),
        "toner": lambda c: (c.rect(1, 6, 14, 5, hexc("#2b2e38")), c.rect(2, 7, 4, 3, hexc("#ff7ab0"))),
        "psu": lambda c: (c.rect(2, 3, 12, 10, hexc("#5a5f6b")), c.ellipse(8, 8, 3.5, 3.5, hexc("#2b2e38")),
                          c.p(12, 4, hexc("#ffd84c"))),
        "fan": lambda c: (c.rect(2, 2, 12, 12, hexc("#3a3d47")), c.ellipse(8, 8, 5, 5, hexc("#9aa0a8")),
                          c.ellipse(8, 8, 1.5, 1.5, hexc("#2b2e38"))),
        "defect_hdd": lambda c: (c.rect(2, 2, 12, 12, hexc("#7a6a6a")), c.ellipse(8, 7, 4, 4, hexc("#a08888")),
                                 [c.p(4 + i, 4 + i, hexc("#d93a3a")) for i in range(8)]),
        "defect_parts": lambda c: (c.rect(2, 5, 12, 8, hexc("#6a5a4a")),
                                   [c.p(4 + i, 12 - i, hexc("#d93a3a")) for i in range(8)]),
        "unknown_usb": lambda c: (c.rect(4, 6, 8, 5, hexc("#b54a4a")), c.rect(12, 7, 2, 3, hexc("#c0c4cc")),
                                  c.p(7, 8, hexc("#ffd84c"))),
        "coffee": lambda c: (c.rect(4, 5, 7, 8, hexc("#f2efe6")), c.rect(5, 6, 5, 2, hexc("#6b4a30")),
                             c.rect(11, 7, 2, 3, hexc("#f2efe6"))),
        "sfp_module": lambda c: (c.rect(2, 6, 12, 4, hexc("#c0c4cc")), c.rect(2, 6, 3, 4, hexc("#4ca6ff"))),
    }
    for name, fn in item_defs.items():
        item(fn).save(f"assets/icons/item_{name}.png")

    # small UI glyphs 16x16
    ui = {
        "interact": lambda c: (c.rect(2, 2, 12, 12, hexc("#f2f4f8")), c.rect(3, 3, 10, 10, hexc("#2b2e38")),
                               c.rect(6, 5, 4, 1, W), c.rect(6, 5, 1, 6, W), c.rect(6, 7, 3, 1, W),
                               c.rect(6, 10, 4, 1, W)),
        "alert": lambda c: (c.rect(6, 1, 4, 9, hexc("#ffd84c")), c.rect(6, 12, 4, 3, hexc("#ffd84c"))),
        "speech": lambda c: (c.rect(1, 2, 14, 9, W), c.rect(4, 11, 3, 2, W),
                             [c.p(x, 6, hexc("#2b2e38")) for x in (4, 8, 12)]),
        "question": lambda c: (c.rect(4, 1, 8, 3, hexc("#4ca6ff")), c.rect(10, 3, 3, 4, hexc("#4ca6ff")),
                               c.rect(7, 7, 4, 3, hexc("#4ca6ff")), c.rect(7, 12, 3, 3, hexc("#4ca6ff"))),
        "zzz": lambda c: (c.hline(3, 3, 6, W), c.p(7, 4, W), c.p(6, 5, W), c.p(5, 6, W), c.hline(3, 7, 6, W),
                          c.hline(9, 9, 4, W), c.p(11, 10, W), c.hline(9, 11, 4, W)),
        "light": lambda c: c.ellipse(8, 8, 7, 7, (255, 255, 255, 255)),
    }
    for name, fn in ui.items():
        c = Canvas(16, 16)
        fn(c)
        if name != "light":
            c.outline()
        c.save(f"assets/ui/ui_{name}.png")

    # radial light texture for PointLight2D
    size = 128
    c = Canvas(size, size)
    for y in range(size):
        for x in range(size):
            d = math.hypot(x - size / 2 + 0.5, y - size / 2 + 0.5) / (size / 2)
            a = max(0.0, 1.0 - d) ** 1.6
            c.px[x, y] = (255, 255, 255, int(255 * a))
    c.save("assets/sprites/light_radial.png")

    # desktop wallpaper (pixel art skyline) 480x270, scaled in-game
    wp = Canvas(480, 270)
    for y in range(270):
        t = y / 269
        col = mix(hexc("#1a2a4a"), hexc("#4a6a9a"), t)
        wp.hline(0, y, 480, col)
    rnd = random.Random(77)
    for _ in range(90):
        wp.p(rnd.randrange(480), rnd.randrange(150), hexc("#cfe3ff"))
    x = 0
    while x < 480:
        bw = rnd.randint(18, 46)
        bh = rnd.randint(40, 150)
        col = mix(hexc("#121a2c"), hexc("#22304a"), rnd.random())
        wp.rect(x, 270 - bh, bw, bh, col)
        for wy in range(270 - bh + 6, 266, 6):
            for wx in range(x + 3, x + bw - 3, 5):
                if rnd.random() > 0.55:
                    wp.rect(wx, wy, 2, 3, hexc("#ffd88a") if rnd.random() > 0.3 else hexc("#8ac4ff"))
        x += bw + rnd.randint(0, 4)
    wp.save("assets/ui/wallpaper.png")


# ---------------------------------------------------------------------------
# Audio
# ---------------------------------------------------------------------------
SR = 22050


def write_wav(path, data):
    data = np.clip(data, -1, 1)
    pcm = (data * 32000).astype(np.int16)
    with wave.open(out(path), "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def env(n, attack=0.005, decay=0.2):
    t = np.arange(n) / SR
    a = np.clip(t / max(attack, 1e-4), 0, 1)
    return a * np.exp(-t / max(decay, 1e-4))


def tone(freq, dur, kind="sine", decay=0.3, attack=0.005, vol=0.5):
    n = int(SR * dur)
    t = np.arange(n) / SR
    if kind == "sine":
        w = np.sin(2 * np.pi * freq * t)
    elif kind == "square":
        w = np.sign(np.sin(2 * np.pi * freq * t)) * 0.5
    elif kind == "tri":
        w = 2 * np.abs(2 * ((t * freq) % 1) - 1) - 1
    else:
        w = np.sin(2 * np.pi * freq * t) + 0.3 * np.sin(4 * np.pi * freq * t) + 0.12 * np.sin(6 * np.pi * freq * t)
    return w * env(n, attack, decay) * vol


def noise(dur, vol=0.5, decay=0.05, lp=0.0):
    n = int(SR * dur)
    x = np.random.uniform(-1, 1, n)
    if lp > 0:
        y = np.zeros(n)
        acc = 0.0
        for i in range(n):
            acc += lp * (x[i] - acc)
            y[i] = acc
        x = y / (np.max(np.abs(y)) + 1e-6)
    return x * env(n, 0.001, decay) * vol


def mixs(*arrs):
    n = max(len(a) for a in arrs)
    res = np.zeros(n)
    for a in arrs:
        res[: len(a)] += a
    return res


def place(buf, snd, at):
    i = int(at * SR)
    end = min(len(buf), i + len(snd))
    buf[i:end] += snd[: end - i]
    return buf


def build_audio():
    # keyboard typing burst
    buf = np.zeros(int(SR * 0.6))
    rnd = random.Random(5)
    t = 0.0
    while t < 0.5:
        place(buf, mixs(noise(0.03, 0.5, 0.008), tone(rnd.uniform(1800, 2600), 0.02, decay=0.005, vol=0.2)), t)
        t += rnd.uniform(0.06, 0.11)
    write_wav("assets/audio/sfx_keyboard.wav", buf)
    write_wav("assets/audio/sfx_click.wav", mixs(noise(0.03, 0.6, 0.004), tone(3000, 0.02, decay=0.004, vol=0.25)))
    # boot chime
    buf = np.zeros(int(SR * 1.4))
    for i, f in enumerate([392, 523.25, 659.25, 783.99]):
        place(buf, tone(f, 1.2, "epiano", decay=0.6, vol=0.25), i * 0.12)
    write_wav("assets/audio/sfx_boot.wav", buf)
    buf = np.zeros(int(SR * 0.5))
    place(buf, tone(880, 0.4, "epiano", decay=0.15, vol=0.4), 0)
    place(buf, tone(1318.5, 0.4, "epiano", decay=0.18, vol=0.35), 0.09)
    write_wav("assets/audio/sfx_notify.wav", buf)
    buf = np.zeros(int(SR * 0.8))
    for i, f in enumerate([659.25, 783.99, 1046.5]):
        place(buf, tone(f, 0.5, "epiano", decay=0.2, vol=0.35), i * 0.11)
    write_wav("assets/audio/sfx_ticket.wav", buf)
    buf = np.zeros(int(SR * 1.2))
    for i in range(4):
        place(buf, tone(980 if i % 2 == 0 else 740, 0.22, "square", decay=1.0, attack=0.01, vol=0.25), i * 0.28)
    write_wav("assets/audio/sfx_alarm.wav", buf)
    # door whoosh
    n = int(SR * 0.45)
    x = np.random.uniform(-1, 1, n)
    y = np.zeros(n)
    acc = 0.0
    for i in range(n):
        k = 0.02 + 0.25 * math.sin(math.pi * i / n)
        acc += k * (x[i] - acc)
        y[i] = acc
    y *= np.sin(np.linspace(0, math.pi, n)) * 1.4
    write_wav("assets/audio/sfx_door.wav", y)
    write_wav("assets/audio/sfx_step.wav", noise(0.07, 0.35, 0.02, lp=0.08))
    write_wav("assets/audio/sfx_step2.wav", noise(0.07, 0.3, 0.018, lp=0.11))
    # printer
    buf = np.zeros(int(SR * 1.6))
    for i in range(12):
        place(buf, mixs(noise(0.1, 0.35, 0.05, lp=0.3), tone(120, 0.1, "square", decay=0.05, vol=0.1)), i * 0.12)
    write_wav("assets/audio/sfx_printer.wav", buf)
    buf = np.zeros(int(SR * 0.6))
    place(buf, tone(160, 0.22, "square", decay=1.0, vol=0.3), 0)
    place(buf, tone(120, 0.25, "square", decay=1.0, vol=0.3), 0.25)
    write_wav("assets/audio/sfx_error.wav", buf)
    # phone ring
    buf = np.zeros(int(SR * 1.6))
    for rep in range(2):
        seg = mixs(tone(440, 0.6, "sine", decay=5, vol=0.25), tone(480, 0.6, "sine", decay=5, vol=0.25))
        mod = (np.sign(np.sin(2 * np.pi * 20 * np.arange(len(seg)) / SR)) + 1) / 2
        place(buf, seg * (0.4 + 0.6 * mod), rep * 0.8)
    write_wav("assets/audio/sfx_phone.wav", buf)
    buf = np.zeros(int(SR * 1.0))
    for i, f in enumerate([523.25, 659.25, 783.99, 1046.5, 1318.5]):
        place(buf, tone(f, 0.4, "epiano", decay=0.25, vol=0.3), i * 0.08)
    write_wav("assets/audio/sfx_levelup.wav", buf)
    buf = np.zeros(int(SR * 0.4))
    place(buf, tone(1046.5, 0.15, "square", decay=0.08, vol=0.18), 0)
    place(buf, tone(1568, 0.25, "square", decay=0.12, vol=0.18), 0.07)
    write_wav("assets/audio/sfx_coin.wav", buf)
    write_wav("assets/audio/sfx_pickup.wav", mixs(tone(660, 0.12, "tri", decay=0.05, vol=0.3),
              np.pad(tone(990, 0.08, "tri", decay=0.04, vol=0.3), (int(SR * 0.04), 0))))
    write_wav("assets/audio/sfx_success.wav", place(place(np.zeros(int(SR * 0.6)),
              tone(784, 0.3, "epiano", decay=0.15, vol=0.35), 0), tone(1175, 0.4, "epiano", decay=0.2, vol=0.35), 0.1))

    # server room hum (loopable)
    dur = 4.0
    n = int(SR * dur)
    t = np.arange(n) / SR
    hum = 0.12 * np.sin(2 * np.pi * 60 * t) + 0.05 * np.sin(2 * np.pi * 120 * t)
    x = np.random.uniform(-1, 1, n)
    y = np.zeros(n)
    acc = 0.0
    for i in range(n):
        acc += 0.05 * (x[i] - acc)
        y[i] = acc
    fan = y / np.max(np.abs(y)) * 0.25
    write_wav("assets/audio/amb_server_hum.wav", mixs(hum, fan))

    # background music: mellow lo-fi office loop (80 bpm, 8 bars)
    bpm = 80
    beat = 60 / bpm
    bars = 8
    total = beat * 4 * bars
    buf = np.zeros(int(SR * total) + SR)
    prog = [[261.63, 329.63, 392.0, 493.88], [220.0, 261.63, 329.63, 392.0],
            [174.61, 220.0, 261.63, 329.63], [196.0, 246.94, 293.66, 349.23]]
    bass = [65.41, 55.0, 87.31, 98.0]
    melody = [659.25, 587.33, 523.25, 493.88, 523.25, 587.33, 659.25, 783.99,
              659.25, 523.25, 440.0, 523.25, 587.33, 493.88, 392.0, 440.0]
    for bar in range(bars):
        chord = prog[bar % 4]
        t0 = bar * 4 * beat
        for k, f in enumerate(chord):
            place(buf, tone(f, beat * 4, "epiano", decay=1.6, attack=0.02, vol=0.06), t0 + k * 0.015)
            place(buf, tone(f, beat * 2, "epiano", decay=0.8, attack=0.02, vol=0.04), t0 + beat * 2.5)
        place(buf, tone(bass[bar % 4], beat * 1.8, "sine", decay=0.9, vol=0.22), t0)
        place(buf, tone(bass[bar % 4], beat * 1.5, "sine", decay=0.7, vol=0.18), t0 + beat * 2)
        for b in range(8):
            place(buf, noise(0.05, 0.035 if b % 2 else 0.02, 0.015), t0 + b * beat / 2)
        place(buf, noise(0.12, 0.08, 0.05, lp=0.05), t0)
        place(buf, noise(0.12, 0.06, 0.05, lp=0.2), t0 + beat * 2)
        if bar >= 2:
            for k in range(2):
                f = melody[((bar - 2) * 2 + k) % len(melody)]
                place(buf, tone(f, beat * 1.5, "tri", decay=0.5, attack=0.01, vol=0.05), t0 + k * beat * 2 + beat * 0.5)
    buf = buf[: int(SR * total)]
    # soft fade at loop edge to avoid clicks
    fade = int(SR * 0.02)
    buf[:fade] *= np.linspace(0, 1, fade)
    buf[-fade:] *= np.linspace(1, 0, fade)
    buf = buf / (np.max(np.abs(buf)) + 1e-6) * 0.7
    tmp = out("assets/audio/_music_tmp.wav")
    write_wav("assets/audio/_music_tmp.wav", buf)
    ogg = out("assets/audio/music_office.ogg")
    if shutil.which("ffmpeg"):
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", "3", ogg], check=True)
        os.remove(tmp)
    else:
        os.replace(tmp, out("assets/audio/music_office.wav"))


if __name__ == "__main__":
    build_tileset()
    n = build_characters()
    build_furniture()
    build_icons()
    build_audio()
    print(f"Assets generated ({len(tile_names)} tiles, {n} character sheets).")
