#!/usr/bin/env python3
"""Draws NeverQuest's window theme (1.31): the textures in Media/UI.

Most are white shapes whose alpha carries the shape, tinted in the game with SetVertexColor, so the
colours live in Theme.lua. A few (the check box) have their colours baked in. Run from the addon
folder: python3 tools/make_theme.py
"""
import math
import os
import struct

import cairocffi as cairo
from PIL import Image, ImageFilter

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Media", "UI")


def save_tga(img, name):
    """32-bit uncompressed TGA, origin bottom left, as the addon's other textures."""
    img = img.convert("RGBA")
    w, h = img.size
    assert w & (w - 1) == 0 and h & (h - 1) == 0, name + " must be a power of two"
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 8)
    px = img.load()
    rows = []
    for y in range(h - 1, -1, -1):
        row = bytearray()
        for x in range(w):
            r, g, b, a = px[x, y]
            row += bytes((b, g, r, a))
        rows.append(bytes(row))
    with open(os.path.join(OUT, name + ".tga"), "wb") as f:
        f.write(header + b"".join(rows))


def canvas(w, h):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, w, h)
    c = cairo.Context(s)
    c.set_antialias(cairo.ANTIALIAS_BEST)
    return s, c


def to_image(s):
    """cairo's premultiplied BGRA to a straight-alpha PIL image."""
    w, h = s.get_width(), s.get_height()
    data = bytes(s.get_data())
    img = Image.new("RGBA", (w, h))
    px = img.load()
    stride = s.get_stride()
    for y in range(h):
        for x in range(w):
            i = y * stride + x * 4
            b, g, r, a = data[i], data[i + 1], data[i + 2], data[i + 3]
            if a:
                r, g, b = min(255, r * 255 // a), min(255, g * 255 // a), min(255, b * 255 // a)
            px[x, y] = (r, g, b, a)
    return img


def rrect(c, x, y, w, h, r, top=True, bottom=True):
    c.new_sub_path()
    if top:
        c.arc(x + w - r, y + r, r, -math.pi / 2, 0)
    else:
        c.move_to(x + w, y)
    if bottom:
        c.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
        c.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
    else:
        c.line_to(x + w, y + h)
        c.line_to(x, y + h)
    if top:
        c.arc(x + r, y + r, r, math.pi, 3 * math.pi / 2)
    else:
        c.line_to(x, y)
    c.close_path()


def white(c, a=1.0):
    c.set_source_rgba(1, 1, 1, a)


# ------------------------------------------------------------------ panels (9-sliced, corner 16)
def panel_fill():
    s, c = canvas(64, 64)
    rrect(c, 0, 0, 64, 64, 12)
    white(c)
    c.fill()
    save_tga(to_image(s), "Fill")


def side_fill():
    """The settings window's sidebar: rounded on the left only."""
    s, c = canvas(64, 64)
    c.new_sub_path()
    c.move_to(64, 0)
    c.line_to(64, 64)
    c.arc(12, 52, 12, math.pi / 2, math.pi)
    c.arc(12, 12, 12, math.pi, 3 * math.pi / 2)
    c.close_path()
    white(c)
    c.fill()
    save_tga(to_image(s), "SideFill")


def head_fill():
    s, c = canvas(64, 64)
    rrect(c, 0, 0, 64, 64, 12, top=True, bottom=False)
    white(c)
    c.fill()
    save_tga(to_image(s), "HeadFill")


def panel_edge():
    s, c = canvas(64, 64)
    c.set_line_width(2)
    rrect(c, 1, 1, 62, 62, 11)
    white(c)
    c.stroke()
    # an inner hairline, a touch of trim
    c.set_line_width(1)
    rrect(c, 4.5, 4.5, 55, 55, 8)
    white(c, 0.28)
    c.stroke()
    save_tga(to_image(s), "Edge")


def shadow():
    img = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    s, c = canvas(64, 64)
    rrect(c, 18, 18, 28, 28, 8)
    c.set_source_rgba(0, 0, 0, 1)
    c.fill()
    img = to_image(s).filter(ImageFilter.GaussianBlur(6))
    # keep the middle fully dark so the stretched centre is even
    px = img.load()
    for y in range(64):
        for x in range(64):
            r, g, b, a = px[x, y]
            px[x, y] = (0, 0, 0, a)
    save_tga(img, "Shadow")


# ------------------------------------------------------------------ lines, ornaments, backgrounds
def lines():
    for name, profile in (("Line", lambda t: min(1, t / 0.25, (1 - t) / 0.25)),
                          ("LineRight", lambda t: max(0, 1 - t) ** 1.4)):
        img = Image.new("RGBA", (256, 8), (255, 255, 255, 0))
        px = img.load()
        for x in range(256):
            a = max(0.0, min(1.0, profile(x / 255)))
            for y, k in ((3, 1.0), (4, 1.0), (2, 0.25), (5, 0.25)):
                px[x, y] = (255, 255, 255, int(255 * a * k))
        save_tga(img, name)


def line_v():
    img = Image.new("RGBA", (8, 256), (255, 255, 255, 0))
    px = img.load()
    for y in range(256):
        t = y / 255
        a = max(0.0, min(1.0, t / 0.15, (1 - t) / 0.15))
        for x, k in ((3, 1.0), (4, 1.0), (2, 0.2), (5, 0.2)):
            px[x, y] = (255, 255, 255, int(255 * a * k))
    save_tga(img, "LineV")


def row_sel():
    """A row's selection or hover: a bar down the left edge and a wash that fades to the right."""
    img = Image.new("RGBA", (64, 32), (255, 255, 255, 0))
    px = img.load()
    for y in range(32):
        for x in range(64):
            if x < 2:
                a = 255
            else:
                a = int(70 * (1 - (x - 2) / 62) ** 0.7 + 18)
            px[x, y] = (255, 255, 255, a)
    save_tga(img, "RowSel")


def diamond():
    s, c = canvas(16, 16)
    c.move_to(8, 2)
    c.line_to(14, 8)
    c.line_to(8, 14)
    c.line_to(2, 8)
    c.close_path()
    white(c)
    c.fill()
    save_tga(to_image(s), "Diamond")


def grid():
    img = Image.new("RGBA", (128, 128), (255, 255, 255, 0))
    px = img.load()
    for i in range(128):
        for (x, y) in ((i, 0), (0, i)):
            px[x, y] = (255, 255, 255, 255)
        for (x, y) in ((i, 64), (64, i)):
            if px[x, y][3] == 0:
                px[x, y] = (255, 255, 255, 110)
    save_tga(img, "Grid")


def vignette():
    img = Image.new("RGBA", (128, 128))
    px = img.load()
    for y in range(128):
        for x in range(128):
            dx, dy = (x - 63.5) / 63.5, (y - 63.5) / 63.5
            d = min(1.0, math.sqrt(dx * dx * 0.9 + dy * dy * 1.1))
            a = max(0.0, (d - 0.45) / 0.55) ** 1.8
            px[x, y] = (0, 0, 0, int(255 * a))
    save_tga(img, "Vignette")


def glow():
    img = Image.new("RGBA", (64, 64))
    px = img.load()
    for y in range(64):
        for x in range(64):
            d = math.hypot(x - 31.5, y - 31.5) / 31.5
            a = max(0.0, 1 - d) ** 2
            px[x, y] = (255, 255, 255, int(255 * a))
    save_tga(img, "Glow")


def sheen():
    img = Image.new("RGBA", (16, 128))
    px = img.load()
    for y in range(128):
        a = (1 - y / 127) ** 1.6
        for x in range(16):
            px[x, y] = (255, 255, 255, int(255 * a))
    save_tga(img, "Sheen")


# ------------------------------------------------------------------ controls
def circle():
    s, c = canvas(32, 32)
    c.arc(16, 16, 13, 0, 2 * math.pi)
    white(c)
    c.fill()
    save_tga(to_image(s), "Circle")
    s, c = canvas(32, 32)
    c.set_line_width(2.2)
    c.arc(16, 16, 12, 0, 2 * math.pi)
    white(c)
    c.stroke()
    save_tga(to_image(s), "Ring")


def pill():
    s, c = canvas(64, 32)
    rrect(c, 1, 1, 62, 30, 15)
    white(c)
    c.fill()
    save_tga(to_image(s), "Pill")
    s, c = canvas(64, 32)
    c.set_line_width(1.6)
    rrect(c, 1.5, 1.5, 61, 29, 14.5)
    white(c)
    c.stroke()
    save_tga(to_image(s), "PillEdge")
    s, c = canvas(32, 64)
    rrect(c, 1, 1, 30, 62, 15)
    white(c)
    c.fill()
    save_tga(to_image(s), "PillV")


def button():
    # A 22-pixel-high shape in rows 5..27 of a 32-high texture, so a 22-pixel button shows it 1:1.
    # The fill is a little lighter at the top; it is tinted in the game.
    s, c = canvas(64, 32)
    rrect(c, 0.5, 5.5, 63, 21, 5)
    g = cairo.LinearGradient(0, 5, 0, 27)
    g.add_color_stop_rgba(0, 1, 1, 1, 1)
    g.add_color_stop_rgba(1, 0.74, 0.74, 0.74, 1)
    c.set_source(g)
    c.fill()
    save_tga(to_image(s), "Btn")
    s, c = canvas(64, 32)
    c.set_line_width(1.2)
    rrect(c, 1, 6, 62, 20, 4.5)
    white(c)
    c.stroke()
    save_tga(to_image(s), "BtnEdge")


def checkbox():
    # colours baked in: navy box, dim gold edge; a brighter edge for the hover; a teal tick
    s, c = canvas(32, 32)
    rrect(c, 6, 6, 20, 20, 4)
    c.set_source_rgba(0.035, 0.055, 0.105, 0.95)
    c.fill_preserve()
    c.set_line_width(1.4)
    c.set_source_rgba(0.62, 0.49, 0.24, 1)
    c.stroke()
    save_tga(to_image(s), "Box")
    s, c = canvas(32, 32)
    rrect(c, 6, 6, 20, 20, 4)
    c.set_source_rgba(1, 0.87, 0.55, 0.10)
    c.fill_preserve()
    c.set_line_width(1.4)
    c.set_source_rgba(1, 0.87, 0.55, 1)
    c.stroke()
    save_tga(to_image(s), "BoxHover")
    s, c = canvas(32, 32)
    c.set_line_width(3)
    c.set_line_cap(cairo.LINE_CAP_ROUND)
    c.set_line_join(cairo.LINE_JOIN_ROUND)
    c.move_to(10.5, 16.5)
    c.line_to(14.5, 20.5)
    c.line_to(22, 11.5)
    c.set_source_rgba(0.24, 0.88, 0.75, 1)
    c.stroke()
    save_tga(to_image(s), "BoxCheck")


# ------------------------------------------------------------------ glyphs (32x32, white strokes)
def glyph(name, draw, width=2.4):
    s, c = canvas(32, 32)
    c.set_line_width(width)
    c.set_line_cap(cairo.LINE_CAP_ROUND)
    c.set_line_join(cairo.LINE_JOIN_ROUND)
    white(c)
    draw(c)
    save_tga(to_image(s), name)


def glyphs():
    def close(c):
        c.move_to(10, 10); c.line_to(22, 22); c.move_to(22, 10); c.line_to(10, 22); c.stroke()

    def check(c):
        c.move_to(8, 16.5); c.line_to(13.5, 22); c.line_to(24, 10); c.stroke()

    def chev_down(c):
        c.move_to(10, 13); c.line_to(16, 19); c.line_to(22, 13); c.stroke()

    def chev_right(c):
        c.move_to(13, 10); c.line_to(19, 16); c.line_to(13, 22); c.stroke()

    def search(c):
        c.arc(14, 14, 7, 0, 2 * math.pi); c.stroke()
        c.move_to(19.5, 19.5); c.line_to(25, 25); c.stroke()

    def gear(c):
        teeth = 8
        c.save()
        c.translate(16, 16)
        for i in range(teeth):
            c.save()
            c.rotate(i * 2 * math.pi / teeth)
            c.rectangle(-2.4, -13, 4.8, 5)
            c.fill()
            c.restore()
        c.restore()
        c.set_line_width(3.2)
        c.arc(16, 16, 7.6, 0, 2 * math.pi); c.stroke()

    def compass(c):
        c.arc(16, 16, 11.5, 0, 2 * math.pi); c.stroke()
        c.move_to(16, 7); c.line_to(19.5, 16); c.line_to(16, 25); c.line_to(12.5, 16); c.close_path(); c.fill()

    def list_(c):
        for y in (10, 16, 22):
            c.arc(9, y, 1.6, 0, 2 * math.pi); c.fill()
            c.move_to(14, y); c.line_to(25, y); c.stroke()

    def map_(c):
        c.move_to(6, 9); c.line_to(12.5, 6.5); c.line_to(19.5, 9); c.line_to(26, 6.5)
        c.line_to(26, 23); c.line_to(19.5, 25.5); c.line_to(12.5, 23); c.line_to(6, 25.5); c.close_path(); c.stroke()
        c.move_to(12.5, 6.5); c.line_to(12.5, 23); c.move_to(19.5, 9); c.line_to(19.5, 25.5); c.stroke()

    def target(c):
        c.arc(16, 16, 10, 0, 2 * math.pi); c.stroke()
        c.arc(16, 16, 4, 0, 2 * math.pi); c.stroke()
        for (x1, y1, x2, y2) in ((16, 3, 16, 8), (16, 24, 16, 29), (3, 16, 8, 16), (24, 16, 29, 16)):
            c.move_to(x1, y1); c.line_to(x2, y2)
        c.stroke()

    def text(c):
        c.select_font_face("serif", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD)
        c.set_font_size(19)
        c.move_to(4, 23); c.show_text("A")
        c.set_font_size(14)
        c.move_to(17, 23); c.show_text("a")

    def help_(c):
        c.arc(16, 16, 11.5, 0, 2 * math.pi); c.stroke()
        c.arc(16, 13, 3.8, math.pi * 1.05, math.pi * 2.35); c.stroke()
        c.move_to(16, 17.2); c.line_to(16, 18.8); c.stroke()
        c.arc(16, 22.6, 1.5, 0, 2 * math.pi); c.fill()

    def chat(c):
        rrect(c, 5, 7, 22, 15, 4); c.stroke()
        c.move_to(11, 22); c.line_to(9, 27); c.line_to(16, 22); c.stroke()

    def star(c):
        pts = []
        for i in range(10):
            r = 11 if i % 2 == 0 else 4.6
            a = -math.pi / 2 + i * math.pi / 5
            pts.append((16 + r * math.cos(a), 16.5 + r * math.sin(a)))
        c.move_to(*pts[0])
        for p in pts[1:]:
            c.line_to(*p)
        c.close_path(); c.fill()

    glyph("Close", close, 2.6)
    glyph("Check", check, 3)
    glyph("ChevronDown", chev_down, 2.6)
    glyph("ChevronRight", chev_right, 2.6)
    glyph("Search", search, 2.4)
    glyph("IconGear", gear, 2.2)
    glyph("IconCompass", compass, 2.2)
    glyph("IconList", list_, 2.2)
    glyph("IconMap", map_, 2.0)
    glyph("IconTarget", target, 2.2)
    glyph("IconText", text)
    glyph("IconHelp", help_, 2.2)
    glyph("IconChat", chat, 2.2)
    glyph("IconStar", star)


def explore_icon():
    """(1.32) The exploration icon for guide rows and map pins: colours baked in, since guide row
    icons aren't tinted. A navy disc in a gold ring with a teal compass star."""
    s, c = canvas(64, 64)
    c.arc(32, 33.5, 27, 0, 2 * math.pi); c.set_source_rgba(0, 0, 0, 0.45); c.fill()      # shadow
    c.arc(32, 32, 27, 0, 2 * math.pi); c.set_source_rgba(0.06, 0.10, 0.19, 0.96); c.fill()
    c.arc(32, 32, 25.5, 0, 2 * math.pi); c.set_line_width(3.2); c.set_source_rgba(0.93, 0.76, 0.40, 1); c.stroke()
    for i in range(8):                                                                    # ticks
        a = i * math.pi / 4
        c.move_to(32 + 18.5 * math.cos(a), 32 + 18.5 * math.sin(a)); c.line_to(32 + 22 * math.cos(a), 32 + 22 * math.sin(a))
    c.set_line_width(1.6); c.set_source_rgba(0.93, 0.76, 0.40, 0.7); c.stroke()

    def star(r_long, r_short, rot, rgba):
        pts = []
        for i in range(8):
            r = r_long if i % 2 == 0 else r_short
            a = rot - math.pi / 2 + i * math.pi / 4
            pts.append((32 + r * math.cos(a), 32 + r * math.sin(a)))
        c.move_to(*pts[0])
        for p in pts[1:]: c.line_to(*p)
        c.close_path(); c.set_source_rgba(*rgba); c.fill()
    star(13, 4, math.pi / 4, (0.15, 0.56, 0.49, 1))          # the small diagonal star
    star(21, 5.2, 0, (0.22, 0.85, 0.72, 1))                  # the main one, north up
    c.move_to(32, 11); c.line_to(37.2, 32); c.line_to(32, 32); c.close_path()
    c.set_source_rgba(0.75, 1, 0.93, 1); c.fill()             # lit half of the north point
    c.arc(32, 32, 3.6, 0, 2 * math.pi); c.set_source_rgba(1.0, 0.87, 0.55, 1); c.fill()
    save_tga(to_image(s), "Explore")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    import sys
    if sys.argv[1:] == ["explore"]:     # just the 1.32 icon
        explore_icon(); sys.exit()
    panel_fill(); side_fill(); head_fill(); panel_edge(); shadow()
    lines(); line_v(); row_sel(); diamond(); grid(); vignette(); glow(); sheen()
    circle(); pill(); button(); checkbox(); glyphs(); explore_icon()
    print("textures in", os.path.normpath(OUT), sorted(os.listdir(OUT)))
