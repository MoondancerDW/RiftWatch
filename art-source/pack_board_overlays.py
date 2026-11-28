"""Generate the flood warning and selection silhouettes used by the tactical board."""

from argparse import ArgumentParser
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter


ART = Path(__file__).resolve().parents[1] / "RiftWatch" / "Art"
CELL = 128
# The board projects a unit cell as 80 by 40 UI pixels, at a scale of 80 / 96.
FLOOR_CORNERS = ((64, 66), (112, 90), (64, 114), (16, 90))


def crop_slot(asset, index):
    x, y = (index % 4) * CELL, (index // 4) * CELL
    with Image.open(asset) as atlas:
        return atlas.crop((x, y, x + CELL, y + CELL)).convert("RGBA")


def put(atlas, index, art):
    x, y = (index % 4) * CELL, (index // 4) * CELL
    atlas.alpha_composite(art, (x, y))


def flood_hatch():
    alpha = Image.new("L", (CELL, CELL))
    ImageDraw.Draw(alpha).polygon(FLOOR_CORNERS, fill=255)
    tile = Image.new("RGBA", (CELL, CELL), (255, 255, 255, 38))
    pen = ImageDraw.Draw(tile)
    for x in range(3, 111, 12):
        pen.line((x, 116, x + 27, 65), fill=(255, 255, 255, 83), width=1)
    tile.putalpha(ImageChops.multiply(tile.getchannel("A"), alpha))
    return tile


def flood_edge(index):
    # Inset one source pixel so the next tile's floor cannot cover the warning.
    corners = ((64, 68), (108, 90), (64, 112), (20, 90))
    tile = Image.new("RGBA", (CELL, CELL))
    pair = (corners[index], corners[(index + 1) % 4])
    pen = ImageDraw.Draw(tile)
    pen.line(pair, fill=(46, 67, 70, 234), width=5)
    pen.line(pair, fill=(255, 255, 255, 241), width=2)
    return tile


def unit_outline(sprite):
    # Dilation follows the actual full-size sprite alpha, including pipes and
    # gun barrels. The dark outer stroke keeps the pale inner edge legible.
    alpha = sprite.getchannel("A").point(lambda a: 255 if a >= 144 else 0)
    outer = Image.new("RGBA", sprite.size, (19, 31, 29, 255))
    outer.putalpha(alpha.filter(ImageFilter.MaxFilter(9)))
    light = Image.new("RGBA", sprite.size, (251, 240, 202, 255))
    light.putalpha(alpha.filter(ImageFilter.MaxFilter(5)))
    outer.alpha_composite(light)
    outer.putalpha(ImageChops.subtract(outer.getchannel("A"), alpha))
    return outer


def transition_sweep():
    tile = Image.new("RGBA", (CELL, CELL))
    pen = ImageDraw.Draw(tile)
    for y in range(CELL):
        distance = abs(y - CELL // 2) / (CELL // 2)
        opacity = round(236 * (1 - distance) ** 2)
        pen.line((0, y, CELL - 1, y), fill=(137, 225, 251, opacity))
    return tile


def build(source, output):
    atlas = Image.new("RGBA", (4 * CELL, 4 * CELL))
    put(atlas, 0, flood_hatch())
    for index in range(4):
        put(atlas, index + 1, flood_edge(index))
    sprites = [("Units.tga", index) for index in range(3)]
    sprites.extend((("Fieldwork.tga", 2), ("Fieldwork.tga", 3)))
    for index, (asset, slot) in enumerate(sprites, 5):
        put(atlas, index, unit_outline(crop_slot(source / asset, slot)))
    put(atlas, 10, transition_sweep())
    output.mkdir(parents=True, exist_ok=True)
    atlas.save(output / "BoardOverlays.tga")


if __name__ == "__main__":
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=ART)
    parser.add_argument("--output", type=Path, default=ART)
    args = parser.parse_args()
    build(args.source, args.output)
