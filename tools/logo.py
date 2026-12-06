#!/usr/bin/env python3
"""Draws the pixel-art logo of Pad Dojo into docs/images/logo.png.

    python3 tools/logo.py [output.png]
    python3 tools/logo.py --mark [output.png]

With --mark, only the gate and the ship are written, as a square picture for
small places: site/public/favicon.png, the icon of the website.

The logo is described here, pixel by pixel, on a small grid (WIDTH x HEIGHT
logical pixels) and written SCALE times larger, so every logical pixel is a
sharp square. Only the standard library is used. The colours are those of the
game (src/gfx.lua).
"""

import os
import struct
import sys
import zlib

WIDTH, HEIGHT = 100, 44     # logical pixels
SCALE = 8                   # screen pixels per logical pixel


def rgb(r, g, b):
    return (round(r * 255), round(g * 255), round(b * 255), 255)


CLEAR = (0, 0, 0, 0)
FIELD = rgb(0.02, 0.03, 0.07)       # playfield background
GRID = rgb(0.05, 0.09, 0.14)        # faint grid of the playfield
FRAME = rgb(0.24, 0.28, 0.42)       # "line"
CORE = rgb(1.00, 1.00, 1.00)
PLAYER = rgb(0.45, 0.95, 1.00)
PLAYER_DIM = rgb(0.16, 0.45, 0.58)
GATE = rgb(1.00, 0.35, 0.40)        # "bad" red, the gate of the dojo
GATE_LIGHT = rgb(1.00, 0.70, 0.72)
GATE_DARK = rgb(0.62, 0.17, 0.27)
AIMED = rgb(1.00, 0.20, 0.65)
AIMED_DIM = rgb(0.50, 0.08, 0.36)
RING = rgb(1.00, 0.82, 0.10)
FAN = rgb(0.30, 1.00, 0.35)

# 5 x 7 letters, drawn twice as large.
GLYPHS = {
    "P": ("####.", "#...#", "#...#", "####.", "#....", "#....", "#...."),
    "A": (".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"),
    "D": ("####.", "#...#", "#...#", "#...#", "#...#", "#...#", "####."),
    "O": (".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."),
    "J": ("..###", "....#", "....#", "....#", "#...#", "#...#", ".###."),
}

canvas = [[CLEAR] * WIDTH for _ in range(HEIGHT)]


def put(x, y, colour):
    if 0 <= x < WIDTH and 0 <= y < HEIGHT:
        canvas[y][x] = colour


def rect(x, y, w, h, colour):
    for yy in range(y, y + h):
        for xx in range(x, x + w):
            put(xx, yy, colour)


def background():
    rect(0, 0, WIDTH, HEIGHT, FIELD)
    for x in range(9, WIDTH, 10):
        rect(x, 0, 1, HEIGHT, GRID)
    for y in range(11, HEIGHT, 10):
        rect(0, y, WIDTH, 1, GRID)
    rect(0, 0, WIDTH, 1, FRAME)
    rect(0, HEIGHT - 1, WIDTH, 1, FRAME)
    rect(0, 0, 1, HEIGHT, FRAME)
    rect(WIDTH - 1, 0, 1, HEIGHT, FRAME)
    # Cut corners: two transparent steps, the frame follows them.
    for cx, cy, dx, dy in ((0, 0, 1, 1), (WIDTH - 1, 0, -1, 1),
                           (0, HEIGHT - 1, 1, -1), (WIDTH - 1, HEIGHT - 1, -1, -1)):
        put(cx, cy, CLEAR)
        put(cx + dx, cy, CLEAR)
        put(cx, cy + dy, CLEAR)
        put(cx + dx, cy + dy, FRAME)


def bullet(x, y, colour):
    """A 2 x 2 bullet with a white corner, like the bright core in the game."""
    rect(x, y, 2, 2, colour)
    put(x, y, CORE)


def gate(ox, oy):
    """A torii, the gate of a dojo: 34 wide, 34 tall."""
    # Top beam, its tips turned up.
    rect(ox, oy, 3, 1, GATE)
    rect(ox + 31, oy, 3, 1, GATE)
    rect(ox, oy + 1, 34, 1, GATE_LIGHT)
    rect(ox + 1, oy + 2, 32, 1, GATE)
    rect(ox + 2, oy + 3, 30, 1, GATE_DARK)
    # Second beam, under it.
    rect(ox + 4, oy + 4, 26, 1, GATE)
    rect(ox + 4, oy + 5, 26, 1, GATE_DARK)
    # Pillars, lit from the left.
    for px in (ox + 7, ox + 24):
        rect(px, oy + 6, 3, 27, GATE)
        rect(px, oy + 6, 1, 27, GATE_LIGHT)
        rect(px + 2, oy + 6, 1, 27, GATE_DARK)
        rect(px - 1, oy + 32, 5, 2, GATE_DARK)
    # Tie beam through the pillars, and the strut above it.
    rect(ox + 5, oy + 11, 24, 1, GATE)
    rect(ox + 5, oy + 12, 24, 1, GATE_DARK)
    rect(ox + 16, oy + 6, 2, 5, GATE)


def ship(cx, top):
    """The player's ship: a hollow triangle, 12 wide and 10 tall."""
    for i in range(10):
        half = (i + 1) // 2
        left, right = cx - half, cx + 1 + half
        if i == 9:
            rect(left, top + i, right - left + 1, 1, PLAYER)
        else:
            put(left, top + i, PLAYER)
            put(right, top + i, PLAYER)
            if i >= 4:      # a dim inner line: the glow of the neon shape
                put(left + 1, top + i, PLAYER_DIM)
                put(right - 1, top + i, PLAYER_DIM)
    put(cx, top, CORE)
    put(cx + 1, top, CORE)


def word(text, x, y, colour, shadow):
    for letter in text:
        rows = GLYPHS[letter]
        for pass_colour, off in ((shadow, 1), (colour, 0)):
            for gy, row in enumerate(rows):
                for gx, cell in enumerate(row):
                    if cell == "#":
                        rect(x + gx * 2 + off, y + gy * 2 + off, 2, 2, pass_colour)
        x += 12


def button(x, y, colour):
    """A button of the controller: a 4 x 4 disc."""
    rect(x + 1, y, 2, 4, colour)
    rect(x, y + 1, 4, 2, colour)
    put(x + 1, y + 1, CORE)


def draw():
    background()
    gate(5, 5)
    # Bullets coming down through the gate and around it.
    bullet(18, 19, AIMED)
    bullet(25, 21, FAN)
    bullet(15, 23, RING)
    bullet(7, 22, FAN)
    bullet(35, 20, RING)
    bullet(8, 32, AIMED)
    bullet(36, 30, FAN)
    ship(21, 26)
    word("PAD", 47, 6, PLAYER, PLAYER_DIM)
    word("DOJO", 47, 24, AIMED, AIMED_DIM)
    # Four buttons, the hand's arc on a leverless controller.
    button(86, 11, RING)
    button(91, 8, FAN)
    button(86, 16, AIMED)
    button(91, 13, PLAYER)


MARK = (4, 4, 36, 36)        # x, y, width, height of the mark: the gate and the ship


def png(path, box=None):
    """Writes the canvas, or its part `box` (x, y, width, height), to `path`."""
    x0, y0, width, height = box or (0, 0, WIDTH, HEIGHT)
    rows = []
    for line in canvas[y0:y0 + height]:
        wide = b"".join(bytes(pixel) * SCALE for pixel in line[x0:x0 + width])
        rows.append((b"\x00" + wide) * SCALE)

    def chunk(kind, data):
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    header = struct.pack(">IIBBBBB", width * SCALE, height * SCALE, 8, 6, 0, 0, 0)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", header))
        f.write(chunk(b"IDAT", zlib.compress(b"".join(rows), 9)))
        f.write(chunk(b"IEND", b""))
    return width * SCALE, height * SCALE


if __name__ == "__main__":
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    args = sys.argv[1:]
    mark = "--mark" in args
    args = [a for a in args if a != "--mark"]
    default = ("site", "public", "favicon.png") if mark else ("docs", "images", "logo.png")
    out = args[0] if args else os.path.join(root, *default)
    draw()
    size = png(out, MARK if mark else None)
    print("logo: wrote %s (%d x %d)" % (out, size[0], size[1]))
