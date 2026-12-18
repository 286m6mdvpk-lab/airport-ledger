"""Generate a simple original pixel-style iOS icon and launch image."""

from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw


ROOT = Path(__file__).resolve().parents[1]
ICON_DIR = ROOT / "ios" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset"
LAUNCH_DIR = ROOT / "ios" / "Runner" / "Assets.xcassets" / "LaunchImage.imageset"

SKY = (114, 196, 246)
SKY_LIGHT = (216, 243, 255)
GRASS = (93, 174, 67)
GRASS_LIGHT = (134, 212, 93)
DIRT = (138, 90, 43)
PAPER = (255, 244, 215)
BORDER = (47, 42, 36)
CYAN = (22, 169, 223)
GOLD = (224, 167, 45)


def draw_ledger(draw: ImageDraw.ImageDraw, left: int, top: int, scale: int) -> None:
    def rect(x: int, y: int, width: int, height: int, fill: tuple[int, int, int]) -> None:
        draw.rectangle(
            (
                left + x * scale,
                top + y * scale,
                left + (x + width) * scale - 1,
                top + (y + height) * scale - 1,
            ),
            fill=fill,
        )

    rect(0, 0, 40, 48, BORDER)
    rect(2, 2, 36, 44, PAPER)
    rect(5, 5, 30, 6, CYAN)
    rect(6, 15, 28, 2, BORDER)
    rect(6, 21, 24, 2, BORDER)
    rect(6, 27, 20, 2, BORDER)
    rect(24, 34, 4, 4, GRASS)
    rect(28, 38, 4, 4, GRASS)
    rect(32, 34, 4, 4, GRASS)
    rect(10, 36, 12, 3, GOLD)


def make_icon(size: int) -> Image.Image:
    canvas = Image.new("RGB", (128, 128), SKY)
    draw = ImageDraw.Draw(canvas)
    for y in range(0, 72, 12):
        draw.rectangle((0, y, 127, y + 11), fill=SKY if y % 24 == 0 else SKY_LIGHT)
    draw.rectangle((0, 70, 127, 86), fill=GRASS)
    for x in range(0, 128, 16):
        draw.rectangle((x, 70, x + 8, 76), fill=GRASS_LIGHT)
    draw.rectangle((0, 86, 127, 127), fill=DIRT)
    for x, y in ((6, 96), (27, 110), (48, 92), (73, 114), (95, 98), (112, 116)):
        draw.rectangle((x, y, x + 9, y + 7), fill=(99, 61, 29))
        draw.rectangle((x + 5, y + 1, x + 8, y + 3), fill=(168, 113, 60))
    draw_ledger(draw, 43, 28, 2)
    return canvas.resize((size, size), Image.Resampling.NEAREST)


def make_launch(width: int, height: int) -> Image.Image:
    canvas = Image.new("RGB", (width, height), SKY)
    draw = ImageDraw.Draw(canvas)
    band = max(16, height // 7)
    for index, y in enumerate(range(0, int(height * 0.78), band)):
        draw.rectangle(
            (0, y, width, y + band - 1),
            fill=SKY if index % 2 == 0 else SKY_LIGHT,
        )
    grass_top = int(height * 0.78)
    draw.rectangle((0, grass_top, width, grass_top + 9), fill=GRASS)
    draw.rectangle((0, grass_top + 9, width, height), fill=DIRT)
    icon_size = min(width, height) // 2
    icon = make_icon(icon_size)
    canvas.paste(icon, ((width - icon_size) // 2, (height - icon_size) // 2))
    return canvas


def main() -> None:
    icon_sizes = {
        "Icon-App-20x20@2x.png": 40,
        "Icon-App-20x20@3x.png": 60,
        "Icon-App-29x29@1x.png": 29,
        "Icon-App-29x29@2x.png": 58,
        "Icon-App-29x29@3x.png": 87,
        "Icon-App-40x40@2x.png": 80,
        "Icon-App-40x40@3x.png": 120,
        "Icon-App-60x60@2x.png": 120,
        "Icon-App-60x60@3x.png": 180,
        "Icon-App-20x20@1x.png": 20,
        "Icon-App-40x40@1x.png": 40,
        "Icon-App-76x76@1x.png": 76,
        "Icon-App-76x76@2x.png": 152,
        "Icon-App-83.5x83.5@2x.png": 167,
        "Icon-App-1024x1024@1x.png": 1024,
    }
    for name, size in icon_sizes.items():
        make_icon(size).save(ICON_DIR / name, optimize=True)
    for scale, name in (
        (1, "LaunchImage.png"),
        (2, "LaunchImage@2x.png"),
        (3, "LaunchImage@3x.png"),
    ):
        make_launch(168 * scale, 185 * scale).save(
            LAUNCH_DIR / name,
            optimize=True,
        )
    print(f"generated {len(icon_sizes)} icons and 3 launch images")


if __name__ == "__main__":
    main()
