from PIL import Image, ImageDraw, ImageFilter
import math, sys
N = 1600  # draw big, shrink for smooth edges
img = Image.new('RGBA', (N, N))
# Night-purple background, lighter at the top.
top, bot = (58, 36, 92), (20, 14, 38)
bg = Image.new('RGBA', (N, N))
d = ImageDraw.Draw(bg)
for y in range(N):
    t = y / N
    d.line([(0, y), (N, y)], fill=tuple(int(top[i] * (1 - t) + bot[i] * t) for i in range(3)) + (255,))
# A soft glow behind the bag.
glow = Image.new('RGBA', (N, N), (0, 0, 0, 0))
ImageDraw.Draw(glow).ellipse((300, 380, 1300, 1380), fill=(240, 193, 75, 70))
glow = glow.filter(ImageFilter.GaussianBlur(160))
img = Image.alpha_composite(bg, glow)
d = ImageDraw.Draw(img)

GOLD, GOLD_D = (240, 193, 75), (176, 128, 40)
BLACK, INK = (22, 18, 28), (10, 8, 14)

# Cat: head and ears rising out of the bag.
cx, cy = 800, 640
d.polygon([(560, 520), (590, 250), (735, 430)], fill=BLACK)          # left ear
d.polygon([(1040, 520), (1010, 250), (865, 430)], fill=BLACK)        # right ear
d.polygon([(600, 480), (612, 330), (700, 440)], fill=(92, 52, 96))   # inner ears
d.polygon([(1000, 480), (988, 330), (900, 440)], fill=(92, 52, 96))
d.ellipse((500, 380, 1100, 900), fill=BLACK)                          # head
# Eyes: gold with slit pupils and a glint.
for ex in (680, 920):
    d.ellipse((ex - 70, 560, ex + 70, 680), fill=GOLD)
    d.ellipse((ex - 18, 565, ex + 18, 675), fill=INK)
    d.ellipse((ex + 18, 585, ex + 40, 607), fill=(255, 248, 220))
# Nose.
d.polygon([(775, 705), (825, 705), (800, 735)], fill=(232, 140, 160))

# Satchel: body, flap opened back, gold trim and buckle.
body = (300, 900, 1300, 1420)
d.rounded_rectangle(body, radius=90, fill=(122, 74, 42))
d.rounded_rectangle((300, 900, 1300, 1000), radius=40, fill=(146, 92, 52))       # rim
d.rounded_rectangle((320, 1060, 1280, 1400), radius=70, outline=GOLD_D, width=10)  # stitching line
# Strap ends.
d.rounded_rectangle((330, 960, 420, 1180), radius=30, fill=(98, 58, 32))
d.rounded_rectangle((1180, 960, 1270, 1180), radius=30, fill=(98, 58, 32))
# Buckle with a gold "!" plate.
d.rounded_rectangle((680, 1120, 920, 1330), radius=34, fill=GOLD)
d.rounded_rectangle((700, 1140, 900, 1310), radius=24, fill=(122, 74, 42))
d.rounded_rectangle((778, 1160, 822, 1255), radius=18, fill=GOLD)
d.ellipse((776, 1265, 824, 1300), fill=GOLD)

# Paws resting over the bag's rim.
for px in (630, 970):
    d.ellipse((px - 95, 880, px + 95, 1010), fill=BLACK)
    for tx in (-42, 0, 42):
        d.line([(px + tx, 960), (px + tx, 1002)], fill=(60, 50, 72), width=9)

# A few sparkles: things being cleaned out.
def sparkle(x, y, r, a=255):
    pts = []
    for i in range(8):
        ang = math.pi / 4 * i
        rr = r if i % 2 == 0 else r * 0.28
        pts.append((x + rr * math.cos(ang - math.pi / 2), y + rr * math.sin(ang - math.pi / 2)))
    d.polygon(pts, fill=(255, 236, 170, a))
sparkle(300, 360, 70); sparkle(1300, 300, 54); sparkle(1360, 760, 40); sparkle(230, 760, 34)

out = img.convert('RGB')
out.resize((400, 400), Image.LANCZOS).save('Purrge-logo-400.png')
out.resize((1024, 1024), Image.LANCZOS).save('Purrge-logo-1024.png')
# Preview: full size next to how it reads small.
prev = Image.new('RGB', (400 + 20 + 64 + 20 + 32, 400), (40, 40, 40))
prev.paste(out.resize((400, 400), Image.LANCZOS), (0, 0))
prev.paste(out.resize((64, 64), Image.LANCZOS), (420, 0))
prev.paste(out.resize((32, 32), Image.LANCZOS), (504, 0))
prev.save(sys.argv[1])
