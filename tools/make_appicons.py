from PIL import Image
import os

SRC_BG = r"D:\dshworkspace\moba\dsh-android-browser\tools\icon\icon_background.png"
SRC_FG = r"D:\dshworkspace\moba\dsh-android-browser\tools\icon\whale2_fg.png"
OUT = r"D:\dshworkspace\moba\dsh-ios-browser\DSHLanBrowser\Assets.xcassets\AppIcon.appiconset"

S = 1024
# iOS 图标：不透明、无圆角（系统自己裁圆角）
bg = Image.open(SRC_BG).convert("RGBA").resize((S, S), Image.LANCZOS)
fg = Image.open(SRC_FG).convert("RGBA")

target = int(S * 0.62)
whale = fg.resize((target, target), Image.LANCZOS)
base = bg.copy()
base.alpha_composite(whale, ((S - target) // 2, (S - target) // 2))
# 去掉 alpha，iOS 图标不允许透明
base = base.convert("RGB")

sizes = {
    "Icon-ipad-20.png": 20,
    "Icon-ipad-20@2x.png": 40,
    "Icon-iphone-20@2x.png": 40,
    "Icon-iphone-20@3x.png": 60,
    "Icon-ipad-29.png": 29,
    "Icon-ipad-29@2x.png": 58,
    "Icon-iphone-29@2x.png": 58,
    "Icon-iphone-29@3x.png": 87,
    "Icon-ipad-40.png": 40,
    "Icon-ipad-40@2x.png": 80,
    "Icon-iphone-40@2x.png": 80,
    "Icon-iphone-40@3x.png": 120,
    "Icon-iphone-60@2x.png": 120,
    "Icon-iphone-60@3x.png": 180,
    "Icon-ipad-76.png": 76,
    "Icon-ipad-76@2x.png": 152,
    "Icon-ipad-83.5@2x.png": 167,
    "Icon-1024.png": 1024,
}

os.makedirs(OUT, exist_ok=True)
for name, size in sizes.items():
    img = base.resize((size, size), Image.LANCZOS)
    img.save(os.path.join(OUT, name), "PNG", optimize=True)
    print("wrote", name, size)

# 预览（带圆角，仅用于展示）
preview = base.copy().convert("RGBA")
mask = Image.new("L", (S, S), 0)
from PIL import ImageDraw
ImageDraw.Draw(mask).rounded_rectangle([0, 0, S - 1, S - 1], radius=int(S * 0.225), fill=255)
preview.putalpha(mask)
preview.save(r"D:\dshworkspace\moba\dsh-ios-browser\tools\icon_preview_ios.png", "PNG")
print("preview written")
