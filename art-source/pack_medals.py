"""Pack the selected seven insignia from the 3 by 3 transparent review sheet."""

from argparse import ArgumentParser
from pathlib import Path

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


def pack(sprites, destination):
    atlas = Image.new("RGBA", (4*CELL, 2*CELL))
    for index, source in enumerate(sprites[:7]):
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
