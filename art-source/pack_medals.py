"""Pack the selected seven insignia from the 3 by 3 transparent review sheet."""

from argparse import ArgumentParser
from pathlib import Path
from random import Random

from PIL import Image, ImageDraw, ImageFont


SOURCE = Path(__file__).resolve().parent
ART = SOURCE.parent / "RiftWatch" / "Art"
DESIGNS = ("Сияние горна", "Звёздная сфера", "Драконье стекло")
CELL = 128


def cut_sheet(source):
    alpha = source.getchannel("A")
    if alpha.getextrema() != (0, 255):
        raise ValueError("Expected opaque metal and a transparent background")
    w, h = source.size
    opaque = alpha.point(lambda a: 255 if a > 80 else 0)
    sprites = []
    for index in range(9):
        center = (round((index%3+0.5)*w/3), round((index//3+0.45)*h/3))
        if not opaque.getpixel(center):
            raise ValueError(f"No insignia in slot {index}")
        # The large prismatic medal extends across a nominal column boundary.
        # Locate the connected metal body, then keep its translucent fringe.
        component = opaque.copy()
        ImageDraw.floodfill(component, center, 128)
        left, top, right, bottom = component.point(lambda a: 255 if a == 128 else 0).getbbox()
        box = (max(0,left-3), max(0,top-3), min(w,right+3), min(h,bottom+3))
        sprites.append(source.crop(box))
    return sprites


def fit(image, width, height):
    image = image.copy()
    image.thumbnail((width, height), Image.Resampling.LANCZOS)
    return image


def stone_plate():
    art = Image.new("RGBA", (64, 64))
    pen = ImageDraw.Draw(art)
    pen.polygon(((10, 8), (53, 6), (60, 14), (61, 48), (52, 58), (13, 60), (4, 51), (3, 19)),
                fill="#142128")
    pen.polygon(((12, 8), (53, 7), (58, 15), (59, 46), (51, 55), (14, 57), (6, 49), (5, 20)),
                fill="#788383")
    pen.polygon(((6, 49), (14, 53), (53, 50), (59, 45), (51, 55), (14, 57)),
                fill="#3b4b50")
    pen.polygon(((12, 8), (54, 7), (57, 12), (15, 14), (7, 23), (5, 20)),
                fill="#c5c7b9")
    pen.line(((6, 47), (6, 22), (15, 12), (51, 10)), fill="#a6b1a9", width=1)
    pen.polygon(((15, 17), (48, 14), (54, 20), (54, 43), (48, 49), (16, 51), (10, 44), (10, 24)),
                fill="#39484c")
    pen.polygon(((16, 19), (48, 16), (52, 21), (52, 42), (47, 47), (17, 49), (12, 43), (12, 25)),
                fill="#56676c")
    pen.line(((11, 43), (17, 49), (46, 47), (52, 42)), fill="#808c87", width=1)
    pen.line(((12, 25), (12, 22), (16, 19), (48, 16)), fill="#283b40", width=1)
    # A few edge chips and hairline cracks leave a clean recess for the rank.
    pen.line(((16, 10), (19, 13), (18, 17), (24, 20)), fill="#435456", width=1)
    pen.line(((47, 53), (44, 49), (44, 45), (39, 42)), fill="#33474d", width=1)
    pen.line(((57, 31), (53, 33), (53, 38)), fill="#465b62", width=1)
    pen.line(((8, 31), (10, 32), (10, 35)), fill="#b6b6a4", width=1)
    pen.line(((6, 38), (9, 39), (12, 38)), fill="#33464e", width=1)
    rng = Random(2037)
    for _ in range(260):
        x, y = rng.randrange(64), rng.randrange(64)
        r, g, b, a = art.getpixel((x, y))
        if a and 3<x<61 and 6<y<57:
            d = rng.choice((-22, -15, -8, 9, 17))
            pen.point((x, y), fill=(max(0,r+d), max(0,g+d), max(0,b+d), a))
    # Copper pins are hammered flush with the slab, with no jewellery framing.
    for x,y in ((13, 16), (51, 13), (14, 48), (51, 46)):
        pen.rectangle((x-1,y-1,x+1,y+1), fill="#28363a")
        pen.point((x,y), fill="#ba9762")
        pen.point((x-1,y-1), fill="#e0bd82")
    return art.resize((CELL, CELL), Image.Resampling.NEAREST)


def pack(sprites, destination):
    atlas = Image.new("RGBA", (4*CELL, 2*CELL))
    for index, source in enumerate(sprites[:7]):
        if index == 6:
            source = stone_plate()
        medal = fit(source, CELL-10, CELL-10)
        x = (index%4)*CELL + (CELL-medal.width)//2
        y = (index//4)*CELL + (CELL-medal.height)//2
        atlas.alpha_composite(medal, (x, y))
    destination.mkdir(parents=True, exist_ok=True)
    atlas.save(destination/"Medals.tga")


def preview_designs(sprites, path):
    preview = Image.new("RGBA", (1050, 420), "#0f1a1d")
    draw = ImageDraw.Draw(preview)
    try:
        title = ImageFont.truetype("segoeuib.ttf", 27)
        caption = ImageFont.truetype("segoeui.ttf", 21)
    except OSError:
        title = ImageFont.truetype("DejaVuSans-Bold.ttf", 27)
        caption = ImageFont.truetype("DejaVuSans.ttf", 21)
    draw.text((30,20), "Три варианта медали A", font=title, fill="#f1e6c6")
    for column, (index, name) in enumerate(zip((3,7,8), DESIGNS)):
        x = 25+338*column
        draw.rounded_rectangle((x,72,x+325,399), 8, "#18282c", outline="#455458")
        medal = fit(sprites[index], 262, 246)
        preview.alpha_composite(medal,(x+(325-medal.width)//2,90+(246-medal.height)//2))
        draw.text((x+162,360), name, font=caption, anchor="mm", fill="#eee7d3")
    path.parent.mkdir(parents=True,exist_ok=True)
    preview.convert("RGB").save(path)


if __name__ == "__main__":
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=ART if ART.is_dir() else SOURCE/"build")
    parser.add_argument("--preview", type=Path)
    args = parser.parse_args()
    with Image.open(SOURCE/"medal-orders.png") as image:
        sprites = cut_sheet(image.convert("RGBA"))
    pack(sprites, args.output)
    if args.preview:
        preview_designs(sprites, args.preview)
