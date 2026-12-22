"""Draws the flat white glyphs in Media/, tinted in game: the bag marks and the window's
small icons. Drawn on a 14-unit grid at 16x and scaled down for smooth edges.
Run from the repo root."""
import math
from PIL import Image, ImageDraw

U = 32  # pixels per unit while drawing
N = 14 * U


class Glyph:
    def __init__(self):
        self.a = Image.new("L", (N, N), 0)
        self.d = ImageDraw.Draw(self.a)

    def line(self, pts, w, ink=255, round_ends=False):
        p = [(x * U, y * U) for x, y in pts]
        self.d.line(p, fill=ink, width=round(w * U), joint="curve")
        if round_ends:
            for x, y in (p[0], p[-1]):
                r = w * U / 2
                self.d.ellipse((x - r, y - r, x + r, y + r), fill=ink)
        return self

    def disc(self, x, y, r, ink=255):
        self.d.ellipse([v * U for v in (x - r, y - r, x + r, y + r)], fill=ink)
        return self

    def poly(self, pts, ink=255):
        self.d.polygon([(x * U, y * U) for x, y in pts], fill=ink)
        return self

    def save(self, name, size=32):
        a = self.a.resize((size, size), Image.LANCZOS)
        img = Image.new("RGBA", (size, size), (255, 255, 255, 0))
        img.putalpha(a)
        img.save(f"Media/{name}.tga")


# Vendor: a filled coin with a slot.
Glyph().disc(7, 7, 5.8).line([(7, 4), (7, 10)], 2, 0).save("Mark-vendor")
# Auction house: a price tag with its hole.
Glyph().poly([(1.3, 1.8), (7.2, 1.8), (13, 7.6), (7.9, 12.7), (1.3, 6.1)]).disc(4.4, 4.9, 1.3, 0).save("Mark-tag")
# Quest in progress: a ring, half filled.
g = Glyph().disc(7, 7, 5.8).disc(7, 7, 4.0, 0)
g.d.pieslice([v * U for v in (1.2, 1.2, 12.8, 12.8)], 90, 270, fill=255)
g.save("Mark-half")
# Starts a quest: the same ! as Quest not started, drawn to fill a big mark.
Glyph().poly([(5.2, 0.8), (8.8, 0.8), (8.2, 8.8), (5.8, 8.8)]).disc(7, 11.6, 1.75).save("Mark-accept", 64)

Glyph().line([(3.2, 5.2), (7, 9), (10.8, 5.2)], 1.6, round_ends=True).save("Chevron")
Glyph().line([(2.4, 7.4), (5.6, 10.6), (11.6, 3.6)], 2.0, round_ends=True).save("Check")
Glyph().line([(3.2, 3.2), (10.8, 10.8)], 1.7, round_ends=True).line([(10.8, 3.2), (3.2, 10.8)], 1.7, round_ends=True).save("Close")

# The cat in the title bar.
c = Glyph()
c.poly([(1.3, 1.2), (4.6, 3.8), (9.4, 3.8), (12.7, 1.2), (12.7, 8.4), (1.3, 8.4)])
c.d.ellipse([v * U for v in (1.3, 3.8, 12.7, 13.2)], fill=255)
c.line([(4, 7.6), (6, 7.6)], 1.4, 0).line([(8, 7.6), (10, 7.6)], 1.4, 0)
c.save("Cat", 64)
