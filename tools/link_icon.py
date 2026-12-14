"""Draws Media/Link.tga: a white "open link" glyph (a box with an arrow leaving
its top-right corner), tinted in game. Drawn at 4x and scaled down for smooth edges."""
from PIL import Image, ImageDraw

S = 128
img = Image.new("RGBA", (S, S), (255, 255, 255, 0))
d = ImageDraw.Draw(img)
w = 11
white = (255, 255, 255, 255)
# The box, open at the top right where the arrow leaves.
d.line([(64, 26), (26, 26), (26, 102), (102, 102), (102, 64)], fill=white, width=w, joint="curve")
# The arrow: a shaft from the middle to the corner, and its head.
d.line([(58, 70), (104, 24)], fill=white, width=w)
d.line([(72, 22), (106, 22), (106, 56)], fill=white, width=w, joint="curve")
img.resize((32, 32), Image.LANCZOS).save("Media/Link.tga")
