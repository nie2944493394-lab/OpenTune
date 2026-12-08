import math, os
from PIL import Image, ImageDraw, ImageFilter

S = 1024
img = Image.new("RGB", (S, S), (12, 10, 18))
d = ImageDraw.Draw(img)

# 径向渐变底
for i in range(S, 0, -2):
    t = i / S
    r = int(28 + 210 * (1 - t) ** 2)
    g = int(10 + 60 * (1 - t) ** 3)
    b = int(46 + 120 * (1 - t) ** 2)
    d.ellipse([S/2 - i/1.6, S/2 - i/1.6, S/2 + i/1.6, S/2 + i/1.6], fill=(r, g, b))

# 柔和光斑
glow = Image.new("RGB", (S, S), (0, 0, 0))
gd = ImageDraw.Draw(glow)
gd.ellipse([120, 80, 620, 580], fill=(255, 60, 140))
gd.ellipse([480, 420, 980, 920], fill=(120, 60, 255))
glow = glow.filter(ImageFilter.GaussianBlur(180))
img = Image.blend(img, glow, 0.42)
d = ImageDraw.Draw(img)

# 八分音符（两个）
def note(draw, cx, cy, scale, color):
    hw, hh = 78 * scale, 58 * scale
    # 符头
    draw.ellipse([cx - hw, cy - hh * 0.72, cx + hw * 0.72, cy + hh * 0.72], fill=color)
    # 符干
    stem_w = 17 * scale
    draw.rounded_rectangle([cx + hw * 0.55, cy - 300 * scale, cx + hw * 0.55 + stem_w, cy],
                           radius=stem_w / 2, fill=color)
    # 符尾
    draw.polygon([(cx + hw * 0.55 + stem_w, cy - 300 * scale),
                  (cx + hw * 0.55 + stem_w + 96 * scale, cy - 210 * scale),
                  (cx + hw * 0.55 + stem_w + 60 * scale, cy - 120 * scale),
                  (cx + hw * 0.55 + stem_w, cy - 175 * scale)], fill=color)

# 阴影层
sh = Image.new("RGBA", (S, S), (0, 0, 0, 0))
sd = ImageDraw.Draw(sh)
note(sd, 430, 660, 1.0, (0, 0, 0, 150))
note(sd, 700, 560, 0.78, (0, 0, 0, 120))
sh = sh.filter(ImageFilter.GaussianBlur(26))
img = Image.alpha_composite(img.convert("RGBA"), sh).convert("RGB")
d = ImageDraw.Draw(img)

note(d, 430, 640, 1.0, (255, 255, 255))
note(d, 700, 540, 0.78, (255, 210, 230))

# 顶部高光
hl = Image.new("RGBA", (S, S), (0, 0, 0, 0))
hd = ImageDraw.Draw(hl)
hd.ellipse([90, 40, 940, 420], fill=(255, 255, 255, 26))
hl = hl.filter(ImageFilter.GaussianBlur(90))
img = Image.alpha_composite(img.convert("RGBA"), hl).convert("RGB")

os.makedirs("OpenTune/Sources/Assets.xcassets/AppIcon.appiconset", exist_ok=True)
img.save("OpenTune/Sources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png")
img.resize((180, 180), Image.LANCZOS).save("OpenTune/icon-preview.png")
print("ok", img.size)
