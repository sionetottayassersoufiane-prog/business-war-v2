from pathlib import Path

from PIL import Image, ImageDraw
import json

ROOT = Path(__file__).resolve().parents[1]


def icon(size, maskable=False):
    im = Image.new("RGB", (512, 512), "#102b36")
    draw = ImageDraw.Draw(im)
    draw.rounded_rectangle((78, 78, 434, 434), radius=89, fill="#a5f0cf")
    for left, top in ((152, 263), (229, 213), (306, 157)):
        draw.rounded_rectangle((left, top, left + 51, 350), radius=11, fill="#102b36")
    return im.resize((size, size), Image.Resampling.LANCZOS)


for size in (192, 512):
    icon(size).save(ROOT / f"web/icons/Icon-{size}.png")
    icon(size, True).save(ROOT / f"web/icons/Icon-maskable-{size}.png")
icon(64).save(ROOT / "web/favicon.png")
for density, size in (("mdpi", 48), ("hdpi", 72), ("xhdpi", 96), ("xxhdpi", 144), ("xxxhdpi", 192)):
    icon(size).save(ROOT / f"android/app/src/main/res/mipmap-{density}/ic_launcher.png")
icon(256).save(ROOT / "windows/runner/resources/app_icon.ico")
for path in ("ios/Runner/Assets.xcassets/AppIcon.appiconset", "macos/Runner/Assets.xcassets/AppIcon.appiconset"):
    directory = ROOT / path
    for row in json.loads((directory / "Contents.json").read_text())["images"]:
        if "filename" in row:
            size = round(float(row["size"].split("x")[0]) * float(row["scale"].strip("x")))
            icon(size).save(directory / row["filename"])
