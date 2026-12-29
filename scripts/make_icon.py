"""Generate Awe-inspired frosted glass AppIcon for 云笺 / GlassMemo."""
from PIL import Image, ImageDraw, ImageFilter

S = 1024
img = Image.new("RGB", (S, S))
px = img.load()
for y in range(S):
    for x in range(S):
        t = (x * 0.45 + y * 0.55) / S
        c = 1 - min(1.0, ((x - S / 2) ** 2 + (y - S / 2) ** 2) ** 0.5 / (S * 0.72))
        r = int(28 + 36 * t + 30 * c)
        g = int(92 + 58 * (1 - t) + 32 * c)
        b = int(196 + 42 * (1 - t) + 24 * c)
        px[x, y] = (min(255, r), min(255, g), min(255, b))

# Soft ambient orbs
glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
gd = ImageDraw.Draw(glow)
gd.ellipse((-120, -160, 520, 480), fill=(120, 210, 255, 110))
gd.ellipse((520, 540, 1180, 1200), fill=(176, 128, 255, 120))
glow = glow.filter(ImageFilter.GaussianBlur(110))
img = Image.alpha_composite(img.convert("RGBA"), glow)

# Frosted glass rounded panel
panel = Image.new("RGBA", (S, S), (0, 0, 0, 0))
pd = ImageDraw.Draw(panel)
pd.rounded_rectangle((176, 176, 848, 848), radius=196, fill=(255, 255, 255, 58), outline=(255, 255, 255, 175), width=6)
img = Image.alpha_composite(img, panel)

# Note glyph: rounded sheet with three lines and a folded corner
d = ImageDraw.Draw(img)
d.rounded_rectangle((332, 296, 692, 728), radius=56, fill=(255, 255, 255, 238), outline=(255, 255, 255, 255), width=4)
d.rounded_rectangle((366, 356, 540, 392), radius=18, fill=(42, 118, 232, 255))
for i, w in enumerate((282, 246, 206)):
    y = 446 + i * 68
    d.rounded_rectangle((366, y, 366 + w, y + 28), radius=14, fill=(128, 158, 206, 190))
# small glass sparkle
d.ellipse((650, 262, 726, 338), fill=(255, 255, 255, 210))
d.ellipse((672, 284, 704, 316), fill=(78, 164, 255, 255))

out = r"D:\WorkBuddy\GlassMemo\GlassMemo\Assets.xcassets\AppIcon.appiconset\AppIcon.png"
img.convert("RGB").save(out, optimize=True)
print("icon saved:", out)
