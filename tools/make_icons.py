"""Draws the Journal tab icon: a vase on a museum plinth.

Writes the three states a menu bar button uses to AntiquityCurator/Textures/,
as 64x64 DXT5 files like the game's own:
    tab_up.dds     beige, with a dark edge
    tab_down.dds   white with a cyan glow, while the tab is selected
    tab_over.dds   a soft light, which the game adds on top while hovering

Usage:  py -3 tools/make_icons.py [--preview preview.png]
Needs:  py -3 -m pip install "pillow>=11.2"
"""

import argparse
import os

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "AntiquityCurator", "Textures")

SIZE = 64
SCALE = 16  # drawn this much larger, then shrunk, for smooth edges

BEIGE = (197, 194, 158)
WHITE = (240, 252, 255)
CYAN = (70, 190, 225)


def curve(p0, p1, p2, p3, steps=40):
    """Points along a cubic Bezier curve."""
    points = []
    for i in range(steps + 1):
        t = i / steps
        u = 1 - t
        points.append(tuple(
            u ** 3 * a + 3 * u * u * t * b + 3 * u * t * t * c + t ** 3 * d
            for a, b, c, d in zip(p0, p1, p2, p3)))
    return points


def glyph():
    """The shape as a mask, in 64x64 coordinates scaled up by SCALE."""
    mask = Image.new("L", (SIZE * SCALE, SIZE * SCALE), 0)
    draw = ImageDraw.Draw(mask)

    def box(x0, y0, x1, y1, fill=255):
        draw.rectangle([v * SCALE for v in (x0, y0, x1, y1)], fill=fill)

    def shape(points, fill=255):
        draw.polygon([(x * SCALE, y * SCALE) for x, y in points], fill=fill)

    # Handles first, so the body covers their inner ends.
    right = curve((35.8, 18), (47.5, 15.5), (49, 22.5), (43, 27.5))
    for points in (right, [(SIZE - x, y) for x, y in right]):
        for x, y in points:
            r = 1.5
            draw.ellipse([(x - r) * SCALE, (y - r) * SCALE, (x + r) * SCALE, (y + r) * SCALE], fill=255)

    # Lip, then neck, shoulder and belly down to the foot.
    box(25.5, 13, 38.5, 16)
    side = [(35.8, 16), (35.8, 20)]
    side += curve((35.8, 20), (37, 23), (45, 23), (45, 29))
    side += curve((45, 29), (45, 35.5), (37, 37), (35.6, 40.5))
    side += [(38.5, 42), (38.5, 43)]
    shape(side + [(SIZE - x, y) for x, y in reversed(side)])

    # A painted band around the belly.
    box(16, 28.2, 48, 30.6, fill=0)

    # Plinth: a top slab and a wider base.
    box(19.5, 45, 44.5, 47.8)
    box(15.5, 49.6, 48.5, 53)
    return mask


def shrink(mask):
    return mask.resize((SIZE, SIZE), Image.LANCZOS)


def spread(mask, radius, strength):
    """The mask blurred outwards, for edges and glows."""
    blurred = shrink(mask.filter(ImageFilter.GaussianBlur(radius * SCALE)))
    return blurred.point(lambda v: min(255, int(v * strength)))


def layer(colour, alpha):
    image = Image.new("RGBA", alpha.size, colour + (0,))
    image.putalpha(alpha)
    return image


def icons():
    big = glyph()
    shape = shrink(big)
    edge = spread(big, 1.5, 2.2)

    up = Image.alpha_composite(layer((0, 0, 0), edge), layer(BEIGE, shape))
    glow = Image.alpha_composite(layer(CYAN, spread(big, 3.0, 1.5)), layer((10, 40, 50), edge))
    down = Image.alpha_composite(glow, layer(WHITE, shape))
    over = layer(BEIGE, ImageChops.lighter(shape.point(lambda v: v * 2 // 5), spread(big, 2.5, 0.4)))
    return {"tab_up": up, "tab_down": down, "tab_over": over}


def main():
    parser = argparse.ArgumentParser(description="Draw the Journal tab icon.")
    parser.add_argument("--preview", help="also write a PNG of the three states here")
    args = parser.parse_args()

    os.makedirs(OUT, exist_ok=True)
    for name, image in icons().items():
        image.save(os.path.join(OUT, name + ".dds"), pixel_format="DXT5")
        print("wrote", name + ".dds")

    if args.preview:
        # Read back from disk, so the preview shows what compression did too.
        states = {n: Image.open(os.path.join(OUT, n + ".dds")).convert("RGBA") for n in ("tab_up", "tab_down", "tab_over")}
        hover = Image.new("RGB", (SIZE, SIZE), (38, 33, 28))
        hover.paste(states["tab_up"], (0, 0), states["tab_up"])
        light = Image.new("RGB", (SIZE, SIZE))
        light.paste(states["tab_over"], (0, 0), states["tab_over"])
        cells = [states["tab_up"], states["tab_down"], ImageChops.add(hover, light).convert("RGBA")]
        sheet = Image.new("RGB", (3 * 260, 340), (38, 33, 28))
        for i, cell in enumerate(cells):
            large = cell.resize((256, 256), Image.LANCZOS)
            sheet.paste(large, (i * 260, 0), large)
            # The size it is drawn at in the tab bar: 51, or 64 when selected.
            px = 64 if i == 1 else 51
            small = cell.resize((px, px), Image.LANCZOS)
            sheet.paste(small, (i * 260 + 100, 266), small)
        sheet.save(args.preview)


if __name__ == "__main__":
    main()
