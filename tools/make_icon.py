#!/usr/bin/env python3
"""
Render the Dictation app icon at 1024x1024, then export all macOS AppIcon sizes.

Design — "Pulse":
  - Squircle background (G2 continuous corners, the macOS standard) with a
    diagonal gradient from indigo → vivid purple → coral pink.
  - A white microphone capsule centered slightly to the lower-left, with a
    subtle drop shadow.
  - Two concentric arcs to the upper-right of the capsule, suggesting sound
    radiating outward.
"""

from __future__ import annotations
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

ASSET_DIR = Path(__file__).resolve().parent.parent / "Dictation/Assets.xcassets/AppIcon.appiconset"
SIZE = 1024  # master render size; everything is computed from here.

# Palette
GRAD_TOP_LEFT     = (45, 90, 255)    # electric blue
GRAD_MID          = (140, 75, 235)   # vivid violet
GRAD_BOTTOM_RIGHT = (255, 90, 130)   # coral pink
WHITE             = (255, 255, 255)

# Squircle: r = 22.37% of side is Apple's macOS app icon "continuous corners".
SQUIRCLE_RADIUS_PCT = 0.2237


def squircle_mask(size: int, n: float = 5.0) -> Image.Image:
    """G2-continuous superellipse (squircle) mask. n=5 ≈ Apple icon shape."""
    mask = Image.new("L", (size, size), 0)
    px = mask.load()
    half = size / 2
    for y in range(size):
        ny = (y - half) / half
        for x in range(size):
            nx = (x - half) / half
            if abs(nx) ** n + abs(ny) ** n <= 1.0:
                px[x, y] = 255
    return mask.filter(ImageFilter.GaussianBlur(radius=0.6))  # soften aliasing


def diagonal_gradient(size: int) -> Image.Image:
    """3-stop diagonal gradient (top-left → middle → bottom-right)."""
    img = Image.new("RGB", (size, size), GRAD_TOP_LEFT)
    px = img.load()
    for y in range(size):
        for x in range(size):
            t = (x + y) / (2 * (size - 1))  # 0 at top-left, 1 at bottom-right
            if t <= 0.5:
                k = t * 2
                r = int(GRAD_TOP_LEFT[0] + (GRAD_MID[0] - GRAD_TOP_LEFT[0]) * k)
                g = int(GRAD_TOP_LEFT[1] + (GRAD_MID[1] - GRAD_TOP_LEFT[1]) * k)
                b = int(GRAD_TOP_LEFT[2] + (GRAD_MID[2] - GRAD_TOP_LEFT[2]) * k)
            else:
                k = (t - 0.5) * 2
                r = int(GRAD_MID[0] + (GRAD_BOTTOM_RIGHT[0] - GRAD_MID[0]) * k)
                g = int(GRAD_MID[1] + (GRAD_BOTTOM_RIGHT[1] - GRAD_MID[1]) * k)
                b = int(GRAD_MID[2] + (GRAD_BOTTOM_RIGHT[2] - GRAD_MID[2]) * k)
            px[x, y] = (r, g, b)
    return img


def add_specular_highlight(img: Image.Image) -> Image.Image:
    """Soft top-left specular highlight to give the squircle physical depth."""
    size = img.width
    overlay = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    # Big soft white ellipse at the top, very low alpha.
    draw.ellipse(
        [(-size * 0.1, -size * 0.55), (size * 1.1, size * 0.45)],
        fill=(255, 255, 255, 36),
    )
    overlay = overlay.filter(ImageFilter.GaussianBlur(radius=size * 0.05))
    return Image.alpha_composite(img.convert("RGBA"), overlay)


def draw_microphone(canvas: Image.Image) -> Image.Image:
    """Render the white mic capsule + symmetrical sound halo as one overlay."""
    size = canvas.width
    overlay = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)

    # Centered, slightly tall capsule. No stand/base — those smear at 16x16.
    cap_w = int(size * 0.30)
    cap_h = int(size * 0.50)
    cap_cx = size * 0.50
    cap_cy = size * 0.50
    cap_x0 = cap_cx - cap_w / 2
    cap_y0 = cap_cy - cap_h / 2
    cap_x1 = cap_cx + cap_w / 2
    cap_y1 = cap_cy + cap_h / 2

    # Drop shadow first (so the capsule sits above it)
    shadow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    sdraw = ImageDraw.Draw(shadow)
    sdraw.rounded_rectangle(
        [(cap_x0, cap_y0 + size * 0.012), (cap_x1, cap_y1 + size * 0.025)],
        radius=cap_w / 2,
        fill=(0, 0, 0, 110),
    )
    shadow = shadow.filter(ImageFilter.GaussianBlur(radius=size * 0.022))
    overlay = Image.alpha_composite(overlay, shadow)
    draw = ImageDraw.Draw(overlay)

    # Sound halo — 2 symmetric ring pairs (left + right). Behind the capsule.
    line_w = int(size * 0.028)
    for radius_pct, alpha in [(0.34, 230), (0.42, 160)]:
        r = size * radius_pct
        bbox = [(cap_cx - r, cap_cy - r), (cap_cx + r, cap_cy + r)]
        # Right arc
        draw.arc(bbox, start=-40, end=40, fill=(255, 255, 255, alpha), width=line_w)
        # Left arc (mirrored)
        draw.arc(bbox, start=140, end=220, fill=(255, 255, 255, alpha), width=line_w)

    # White capsule on top of halo
    draw.rounded_rectangle(
        [(cap_x0, cap_y0), (cap_x1, cap_y1)],
        radius=cap_w / 2,
        fill=WHITE,
    )

    return Image.alpha_composite(canvas.convert("RGBA"), overlay)


def render_master(size: int = SIZE) -> Image.Image:
    grad = diagonal_gradient(size)
    grad = add_specular_highlight(grad)
    icon = draw_microphone(grad)

    # Apply squircle mask so the corners are the macOS shape.
    mask = squircle_mask(size)
    final = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    final.paste(icon, (0, 0), mask)
    return final


# AppIcon set entries: (filename, pixel_size)
ICON_SIZES = [
    ("icon_16x16.png",       16),
    ("icon_16x16@2x.png",    32),
    ("icon_32x32.png",       32),
    ("icon_32x32@2x.png",    64),
    ("icon_128x128.png",    128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png",    256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png",    512),
    ("icon_512x512@2x.png", 1024),
]


def main() -> None:
    ASSET_DIR.mkdir(parents=True, exist_ok=True)
    print(f"Rendering master ({SIZE}x{SIZE})…")
    master = render_master(SIZE)

    for filename, px_size in ICON_SIZES:
        out = master.resize((px_size, px_size), Image.LANCZOS)
        path = ASSET_DIR / filename
        out.save(path, "PNG")
        print(f"  wrote {path.name}  ({px_size}x{px_size})")

    # Contents.json so Xcode/xcodegen recognize the asset catalog entry.
    contents = """{
  "images" : [
    { "size" : "16x16",   "idiom" : "mac", "filename" : "icon_16x16.png",       "scale" : "1x" },
    { "size" : "16x16",   "idiom" : "mac", "filename" : "icon_16x16@2x.png",    "scale" : "2x" },
    { "size" : "32x32",   "idiom" : "mac", "filename" : "icon_32x32.png",       "scale" : "1x" },
    { "size" : "32x32",   "idiom" : "mac", "filename" : "icon_32x32@2x.png",    "scale" : "2x" },
    { "size" : "128x128", "idiom" : "mac", "filename" : "icon_128x128.png",     "scale" : "1x" },
    { "size" : "128x128", "idiom" : "mac", "filename" : "icon_128x128@2x.png",  "scale" : "2x" },
    { "size" : "256x256", "idiom" : "mac", "filename" : "icon_256x256.png",     "scale" : "1x" },
    { "size" : "256x256", "idiom" : "mac", "filename" : "icon_256x256@2x.png",  "scale" : "2x" },
    { "size" : "512x512", "idiom" : "mac", "filename" : "icon_512x512.png",     "scale" : "1x" },
    { "size" : "512x512", "idiom" : "mac", "filename" : "icon_512x512@2x.png",  "scale" : "2x" }
  ],
  "info" : { "version" : 1, "author" : "xcode" }
}
"""
    (ASSET_DIR / "Contents.json").write_text(contents)
    print(f"  wrote {ASSET_DIR / 'Contents.json'}")
    print("Done.")


if __name__ == "__main__":
    main()
