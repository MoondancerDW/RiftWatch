"""Pack the four authored finale sprites and render the art review sheet."""

from argparse import ArgumentParser
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


SOURCE = Path(__file__).resolve().parent
ART = SOURCE.parent / "RiftWatch" / "Art"
KEEP = "breach"
SPRITES = {
    "jaw": "Камнечелюсть",
    "crown": "Янтарная праматерь",
    "breach": "Прядильщица разлома",
    "hall": "Ратуша",
}


def sprite(key):
    with Image.open(SOURCE / f"finale-{key}.png") as image:
        sprite = image.convert("RGBA")
    mask = sprite.getchannel("A").point(lambda alpha: 255 if alpha > 32 else 0)
    bounds = mask.getbbox()
    if bounds is None:
        raise ValueError(f"Empty sprite {key}")
    return sprite.crop(bounds)


def fit(source, limits):
    source = source.copy()
    source.thumbnail(limits, Image.Resampling.LANCZOS)
    return source


def tile(source, limits, baseline):
    source = fit(source, limits)
    image = Image.new("RGBA", (128, 128))
    xy = ((128 - source.width) // 2, baseline - source.height)
    image.alpha_composite(source, xy)
    return image


def rubble():
    image = Image.new("RGBA", (128, 128))
    draw = ImageDraw.Draw(image)
    for x, y, w, h in [(37, 82, 18, 12), (61, 75, 20, 15), (79, 86, 19, 9),
                        (50, 93, 21, 12), (72, 92, 12, 9), (29, 92, 17, 8)]:
        draw.polygon(((x,y),(x+w*2//3,y-3),(x+w,y+2),(x+w//2,y+h),(x,y+h//2)),
                     fill="#615956ff", outline="#3b3131ff")
        draw.line((x+1,y,x+w*2//3,y-3,x+w,y+2), fill="#9e8470ff", width=2)
    return image


def build(images, output):
    atlas = Image.new("RGBA", (512, 512))
    atlas.alpha_composite(tile(images[KEEP], (109, 104), 101), (0, 0))
    atlas.alpha_composite(tile(images["hall"], (90, 91), 103), (128, 0))
    atlas.alpha_composite(rubble(), (256, 0))
    atlas.alpha_composite(tile(images[KEEP], (118, 118), 121), (384, 0))
    output.mkdir(parents=True, exist_ok=True)
    atlas.save(output / "Finale.tga")


def gallery(images, output):
    width, height = 1440, 500
    preview = Image.new("RGBA", (width, height), "#0f191c")
    draw = ImageDraw.Draw(preview)
    try:
        bold = ImageFont.truetype("segoeuib.ttf", 30)
        heading = ImageFont.truetype("segoeuib.ttf", 21)
        body = ImageFont.truetype("segoeui.ttf", 17)
    except OSError:
        bold = ImageFont.truetype("DejaVuSans-Bold.ttf", 30)
        heading = ImageFont.truetype("DejaVuSans-Bold.ttf", 21)
        body = ImageFont.truetype("DejaVuSans.ttf", 17)
    draw.text((30, 22), "Последний рубеж", font=bold, fill="#f3e5bb")
    for index, (key, name) in enumerate(SPRITES.items()):
        x = 30 + index * 350
        draw.rounded_rectangle((x, 83, x + 330, 467), 8, "#1b2a2d", outline="#576257")
        draw.text((x + 15, 98), name, font=heading, fill="#f5eac5")
        art = fit(images[key], (290, 275))
        preview.alpha_composite(art, (x + (330-art.width)//2, 143 + (275-art.height)//2))
        if key == KEEP:
            draw.text((x + 15, 430), "В аддоне", font=body, fill="#91e2cb")
        if key == "hall":
            draw.text((x + 15, 430), "Защищаемое здание", font=body, fill="#d2bc89")
    output.parent.mkdir(parents=True, exist_ok=True)
    preview.convert("RGB").save(output)


if __name__ == "__main__":
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=ART if ART.is_dir() else SOURCE / "build")
    parser.add_argument("--preview", type=Path)
    args = parser.parse_args()
    sprites = {key: sprite(key) for key in SPRITES}
    build(sprites, args.output)
    if args.preview:
        gallery(sprites, args.preview)
