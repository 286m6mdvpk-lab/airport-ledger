"""Generate fixed second-phase cyber-noir app icon and launch artwork.

The icon is an original geometric composition: fragmented boarding-gate arrows,
offset construction planes, scan lines, and restrained rose/silver neon. It does
not reproduce any film, airport, or product logo.
"""

from __future__ import annotations

import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter


ROOT = Path(__file__).resolve().parents[1]
IOS_ICON = ROOT / "ios" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset"
IOS_LAUNCH = ROOT / "ios" / "Runner" / "Assets.xcassets" / "LaunchImage.imageset"
ANDROID_RES = ROOT / "android" / "app" / "src" / "main" / "res"

SILVER = (191, 198, 207)
COOL_WHITE = (237, 241, 244)
ROSE = (255, 35, 94)
ROSE_DARK = (134, 12, 51)
AMBER = (255, 176, 54)
INK = (11, 14, 19)


def polygon_layer(
    size: int,
    points: list[tuple[float, float]],
    fill: tuple[int, int, int, int],
    blur: float = 0,
) -> Image.Image:
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    draw.polygon(points, fill=fill)
    if blur:
        layer = layer.filter(ImageFilter.GaussianBlur(blur))
    return layer


def make_brand_icon(size: int, with_background: bool = True) -> Image.Image:
    scale = 4
    canvas_size = size * scale
    if with_background:
        canvas = Image.new("RGB", (canvas_size, canvas_size), INK)
        draw = ImageDraw.Draw(canvas)
        for y in range(canvas_size):
            ratio = y / max(1, canvas_size - 1)
            base = int(22 + 28 * (1 - abs(ratio - 0.48) * 1.3))
            draw.line(
                (0, y, canvas_size, y),
                fill=(base, base + 4, base + 9),
            )
    else:
        canvas = Image.new("RGBA", (canvas_size, canvas_size), (0, 0, 0, 0))

    def p(x: float, y: float) -> tuple[float, float]:
        return (x * canvas_size, y * canvas_size)

    # Brutalist offset frame.
    frame = Image.new("RGBA", (canvas_size, canvas_size), (0, 0, 0, 0))
    fd = ImageDraw.Draw(frame)
    fd.polygon(
        [p(0.10, 0.12), p(0.86, 0.08), p(0.91, 0.83), p(0.15, 0.90)],
        outline=(184, 190, 198, 190),
        width=max(2, canvas_size // 150),
    )
    fd.line(
        [p(0.08, 0.78), p(0.78, 0.05)],
        fill=(235, 238, 242, 150),
        width=max(2, canvas_size // 180),
    )
    canvas = Image.alpha_composite(canvas.convert("RGBA"), frame)

    # Layered runway / boarding-gate arrow planes.
    layers = [
        polygon_layer(
            canvas_size,
            [p(0.19, 0.59), p(0.64, 0.18), p(0.73, 0.28), p(0.34, 0.63)],
            (171, 178, 190, 215),
        ),
        polygon_layer(
            canvas_size,
            [p(0.29, 0.71), p(0.76, 0.31), p(0.84, 0.40), p(0.46, 0.77)],
            (ROSE[0], ROSE[1], ROSE[2], 220),
        ),
        polygon_layer(
            canvas_size,
            [p(0.40, 0.82), p(0.86, 0.47), p(0.91, 0.58), p(0.54, 0.87)],
            (56, 66, 81, 225),
        ),
        polygon_layer(
            canvas_size,
            [p(0.68, 0.18), p(0.81, 0.26), p(0.57, 0.43)],
            (255, 208, 222, 205),
        ),
    ]
    for layer in layers:
        canvas = Image.alpha_composite(canvas, layer)

    draw = ImageDraw.Draw(canvas)
    # Neon double edge and a small amber registration tick.
    draw.line(
        [p(0.27, 0.68), p(0.75, 0.27), p(0.90, 0.41)],
        fill=ROSE,
        width=max(3, canvas_size // 75),
    )
    draw.line(
        [p(0.35, 0.87), p(0.87, 0.51)],
        fill=COOL_WHITE,
        width=max(2, canvas_size // 140),
    )
    draw.line(
        [p(0.15, 0.24), p(0.43, 0.19)],
        fill=AMBER,
        width=max(3, canvas_size // 95),
    )
    draw.rectangle(
        [p(0.18, 0.88), p(0.42, 0.905)],
        fill=COOL_WHITE,
    )

    # Fine scan grid and horizontal scan sweep.
    grid = Image.new("RGBA", (canvas_size, canvas_size), (0, 0, 0, 0))
    gd = ImageDraw.Draw(grid)
    step = canvas_size // 20
    for x in range(0, canvas_size, step):
        gd.line((x, 0, x, canvas_size), fill=(215, 224, 236, 22), width=1)
    for y in range(0, canvas_size, step):
        gd.line((0, y, canvas_size, y), fill=(215, 224, 236, 22), width=1)
    gd.rectangle(
        (0, int(canvas_size * 0.67), canvas_size, int(canvas_size * 0.675)),
        fill=(255, 72, 111, 58),
    )
    canvas = Image.alpha_composite(canvas, grid)

    # Subtle rose bloom behind the arrow.
    glow = Image.new("RGBA", (canvas_size, canvas_size), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse(
        [
            canvas_size * 0.42,
            canvas_size * 0.25,
            canvas_size * 0.89,
            canvas_size * 0.72,
        ],
        fill=(255, 28, 88, 72),
    )
    glow = glow.filter(ImageFilter.GaussianBlur(canvas_size * 0.075))
    canvas = Image.alpha_composite(glow, canvas)

    result = canvas.resize((size, size), Image.Resampling.LANCZOS)
    return result if not with_background else result.convert("RGB")


def make_launch(scale: int) -> Image.Image:
    width, height = 168 * scale, 185 * scale
    canvas = Image.new("RGB", (width, height), (13, 17, 23))
    draw = ImageDraw.Draw(canvas)
    for y in range(height):
        ratio = y / max(1, height - 1)
        value = int(18 + 14 * (1 - abs(ratio - 0.45) * 1.6))
        draw.line((0, y, width, y), fill=(value, value + 3, value + 8))
    icon_size = 108 * scale
    icon = make_brand_icon(icon_size)
    canvas.paste(icon, ((width - icon_size) // 2, (height - icon_size) // 2 - 5 * scale))
    draw.rectangle(
        (
            (width - 46 * scale) // 2,
            150 * scale,
            (width + 46 * scale) // 2,
            151 * scale,
        ),
        fill=ROSE,
    )
    return canvas


def main() -> None:
    ios_sizes = {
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
    for name, size in ios_sizes.items():
        make_brand_icon(size).convert("RGB").save(IOS_ICON / name, optimize=True)
    for scale, name in (
        (1, "LaunchImage.png"),
        (2, "LaunchImage@2x.png"),
        (3, "LaunchImage@3x.png"),
    ):
        make_launch(scale).save(IOS_LAUNCH / name, optimize=True)

    android_sizes = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    for folder, size in android_sizes.items():
        target = ANDROID_RES / folder / "ic_launcher.png"
        make_brand_icon(size).convert("RGB").save(target, optimize=True)
    foreground_sizes = {
        "mipmap-mdpi": 108,
        "mipmap-hdpi": 162,
        "mipmap-xhdpi": 216,
        "mipmap-xxhdpi": 324,
        "mipmap-xxxhdpi": 432,
    }
    for folder, size in foreground_sizes.items():
        target = ANDROID_RES / folder / "ic_launcher_foreground.png"
        make_brand_icon(size, with_background=False).save(target, optimize=True)
    launch_target = ANDROID_RES / "drawable" / "launch_brand.png"
    make_brand_icon(256).convert("RGB").save(launch_target, optimize=True)
    print(
        f"generated {len(ios_sizes)} iOS icons, 3 iOS launch images, "
        f"{len(android_sizes)} Android icons and Android launch artwork"
    )


if __name__ == "__main__":
    main()
