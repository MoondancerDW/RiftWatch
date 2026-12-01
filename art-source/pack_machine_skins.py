"""Build the two cosmetic machine atlases from the shipped character artwork.

Cells 0–23 preserve the four animation poses for each machine, 24–26 are the
stock machines' board idle sprites, and 27–29 are their close-up portraits.
Cells 30–31 contain six 64-pixel quadrant icons for the square board.
Sprite opacity is copied exactly, including pixels on the edge of the models.
"""
import argparse
from colorsys import rgb_to_hsv
from functools import lru_cache
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont, ImageOps

from pack_machines import CELL, COLUMNS, ROOT, cell, icon, position


ART = ROOT / "RiftWatch" / "Art"
NAMES = ("Осадный голем", "Паровой танк", "Мортирный расчёт",
         "Камнемёт", "Гарпунный танк", "Голем-борец")
ATLAS = {"winter": "MachineWinter.tga", "obsidian": "MachineOnyx.tga"}

# Luminance anchors identify the painted plates, fittings, lenses and exposed
# metal separately, keeping cast shadows, chips and reflections in their shape.
WINTER = {
    "plate": ((0, (3, 5, 9)), (26, (24, 39, 61)), (42, (54, 80, 107)),
              (68, (140, 173, 194)), (94, (222, 234, 237)), (164, (251, 252, 240)),
              (255, (255, 255, 250))),
    "trim": ((0, (4, 7, 11)), (42, (32, 57, 78)), (100, (68, 109, 133)),
             (155, (108, 158, 177)), (210, (174, 215, 224)), (255, (245, 249, 246))),
    "lamp": ((0, (3, 11, 23)), (67, (10, 64, 106)), (126, (22, 161, 197)),
             (200, (120, 236, 250)), (255, (246, 255, 255))),
    "metal": ((0, (3, 5, 7)), (90, (77, 89, 99)), (178, (168, 183, 189)),
              (255, (247, 252, 250))),
}
OBSIDIAN = {
    "plate": ((0, (4, 4, 7)), (27, (14, 14, 21)), (48, (25, 30, 39)),
              (88, (61, 64, 66)), (146, (124, 121, 106)), (255, (241, 225, 178))),
    "trim": ((0, (6, 4, 4)), (43, (57, 32, 16)), (91, (130, 77, 23)),
             (148, (217, 153, 45)), (206, (255, 220, 111)), (255, (255, 246, 186))),
    "lamp": ((0, (14, 5, 3)), (65, (100, 26, 6)), (126, (227, 109, 18)),
             (200, (255, 216, 92)), (255, (255, 251, 220))),
    "metal": ((0, (5, 5, 8)), (81, (56, 55, 62)), (157, (109, 103, 99)),
              (222, (165, 156, 142)), (255, (228, 213, 178))),
}
PALETTES = {"winter": WINTER, "obsidian": OBSIDIAN}


def blend(start, end, amount):
    return tuple(round(a + (b - a) * amount) for a, b in zip(start, end))


def smooth(low, high, value):
    fraction = max(0, min(1, (value - low) / (high - low)))
    return fraction * fraction * (3 - 2 * fraction)


def ramp(anchors, value):
    for (low, start), (high, end) in zip(anchors, anchors[1:]):
        if value <= high:
            return blend(start, end, (value - low) / (high - low))
    return anchors[-1][1]


@lru_cache(maxsize=131072)
def paint(rgb, theme):
    red, green, blue = rgb
    hue, saturation, _ = rgb_to_hsv(red, green, blue)
    light = 0.21 * red + 0.72 * green + 0.07 * blue
    palette = PALETTES[theme]
    result = ramp(palette["metal"], light)
    warm = smooth(0.17, 0.48, saturation) * smooth(0.008, 0.058, hue)
    warm *= 1 - smooth(0.16, 0.22, hue)

    enamel = smooth(0.15, 0.38, saturation) * smooth(0.43, 0.54, hue)
    enamel *= 1 - smooth(0.69, 0.77, hue)

    # Cyan-white lamp highlights differ from the teal hull of the hook tank
    # in both brightness and hue. Keep this transition soft on their rims.
    lamp = smooth(0.42, 0.48, hue) * (1 - smooth(0.51, 0.60, hue))
    lamp *= smooth(0.20, 0.48, saturation) * smooth(75, 171, light)

    if theme == "winter":
        enamel_light = light + max(0, blue - green) * 0.17
        result = blend(result, ramp(palette["plate"], enamel_light), enamel)
    else:
        result = blend(result, ramp(palette["plate"], light), enamel)
    result = blend(result, ramp(palette["trim"], light), warm)
    result = blend(result, ramp(palette["lamp"], light), lamp)
    return blend(rgb, result, smooth(8, 39, light)), enamel


def recolor(source, theme):
    width, height = source.size
    samples = list(source.getdata())
    pixels = []
    plates = []
    for *rgb, alpha in samples:
        color, plate = paint(tuple(rgb), theme) if alpha else ((0, 0, 0), 0)
        pixels.append((*color, alpha))
        plates.append(plate if alpha >= 204 else 0)

    if theme == "winter":
        # Rime traces the exposed upper edges of sufficiently wide enamel
        # panels. Preserve outlines and avoid stray sparkles on small parts.
        for y in range(2, height - 1):
            for x in range(2, width - 2):
                index = y * width + x
                if plates[index] < 0.76 or min(pixels[index][:3]) < 88:
                    continue
                if min(plates[index + offset] for offset in (-2, -1, 1, 2, width)) < 0.64:
                    continue
                if plates[index - width] > 0.50 or plates[index - 2 * width] > 0.50:
                    continue
                color = blend(pixels[index][:3], (240, 250, 253), 0.54)
                pixels[index] = (*color, samples[index][3])

    variant = Image.new("RGBA", source.size)
    variant.putdata(pixels)
    if ImageChops.difference(source.getchannel("A"), variant.getchannel("A")).getbbox():
        raise ValueError(f"{theme} changed the opacity of a source sprite")
    return variant


# Position the forged armour on each original pose, including crouches and
# the throwing golem's raised arms. Portraits use the same local geometry.
FORGED = (
    ((20, 66),), ((24, 55),), ((20, 90),), ((20, 70),),
    ((55, 81),), ((55, 81),), ((57, 81),), ((56, 81),),
    ((53, 71),), ((53, 67),), ((53, 71),), ((53, 70),),
    ((49, 79), (65, 50)), ((49, 79), (65, 47)),
    ((49, 79), (57, 64)), ((49, 79), (66, 45)),
    ((81, 69), (49, 67)), ((81, 67), (49, 65)),
    ((81, 70), (49, 69)), ((81, 70), (49, 68)),
    ((27, 73), (56, 79)), ((27, 75), (59, 81)),
    ((46, 22), (75, 24)), ((77, 12), (94, 15)),
    ((27, 70),), ((52, 81),), ((55, 74),),
    ((-3, 83),), ((32, 90),), ((34, 52),),
)

COAL = "#181922"
STEEL = "#3e3a35"
SHADOW_GOLD = "#765020"
GOLD = "#c59948"
EDGE_GOLD = "#f4ce79"


def forge(source, index):
    overlay = Image.new("RGBA", source.size)
    draw = ImageDraw.Draw(overlay)
    group = index // 4 if index < 24 else (index - 24) % 3
    scale = ((2.5, 2.4, 3.1)[group] if index >= 27 else 1)

    def form(anchor, points, fill, *, line=False, width=1):
        x, y = anchor
        translated = [(x + round(px * scale), y + round(py * scale)) for px, py in points]
        if line:
            draw.line(translated, fill, width=round(width * scale))
        else:
            draw.polygon(translated, fill=fill)

    anchors = FORGED[index]
    primary = anchors[0]
    if group == 0:
        # Thick knuckle guard, with three blunt tapered teeth.
        form(primary, [(-11, -3), (-5, -9), (4, -10), (13, -5), (11, 5),
                       (3, 11), (-5, 9), (-11, 4)], COAL)
        form(primary, [(-11, -3), (-5, -9), (4, -10), (11, -6),
                       (4, -2), (-4, -1), (-9, 3)], STEEL)
        form(primary, [(-9, -3), (-5, -7), (4, -8), (9, -6)], GOLD, line=True)
        for dx, dy in ((-6, 2), (0, 3), (6, 2)):
            form(primary, [(dx, dy), (dx + 3, dy - 1), (dx + 2, dy + 4), (dx, dy + 5)], GOLD)
            form(primary, [(dx, dy), (dx + 1, dy - 1)], EDGE_GOLD, line=True)
    elif group == 1:
        # Angular ram built into the cabin's downward, front-facing slope.
        form(primary, [(-10, 4), (-6, -7), (0, -8), (7, -5),
                       (4, 4), (0, 8), (-7, 7)], COAL)
        form(primary, [(-10, 4), (-6, -7), (0, -8), (7, -5),
                       (2, -3), (-4, -3), (-6, 6)], SHADOW_GOLD)
        form(primary, [(-6, -7), (0, -8), (7, -5), (2, -3)], GOLD, line=True)
        form(primary, [(-5, 2), (-1, 0), (3, -2)], EDGE_GOLD, line=True)
        form(primary, [(-7, 7), (0, 8), (4, 4)], GOLD, line=True)
    elif group == 2:
        # A stepped reinforcing collar follows the barrel through recoil.
        form(primary, [(-7, 3), (-4, 1), (4, 0), (8, -5), (11, -5),
                       (10, -1), (5, 6), (-3, 9), (-7, 8)], COAL)
        form(primary, [(-7, 3), (-4, 1), (4, 0), (8, -5), (11, -5),
                       (8, 0), (3, 4), (-4, 5)], GOLD)
        form(primary, [(-6, 3), (-3, 2), (4, 1), (10, -5)], EDGE_GOLD, line=True)
        for dx, dy in ((-4, 3), (1, 2), (6, -1)):
            form(primary, [(dx, dy), (dx, dy + 3)], SHADOW_GOLD, line=True)
    elif group == 3:
        # Heavy angular clamp braces and a three-tooth protective grille.
        last = anchors[1]
        form(last, [(-11, 3), (-8, -4), (-1, -8), (3, -7), (4, -5),
                    (-2, -2), (-5, 4), (-8, 10), (-11, 8)], SHADOW_GOLD)
        form(last, [(-11, 3), (-8, -4), (-1, -8), (3, -7), (-2, -4),
                    (-6, 3), (-8, 7), (-10, 7)], GOLD)
        form(last, [(-8, -4), (-1, -8), (3, -7)], EDGE_GOLD, line=True)
        form(primary, [(-10, 8), (-8, -1), (0, -3), (6, -1),
                       (3, 7), (-1, 11)], COAL)
        for dx in (-6, -2, 2):
            form(primary, [(dx, 1), (dx + 1, 6), (dx - 1, 7)], GOLD)
    elif group == 4:
        # Twin stamped saw teeth point rearwards; the winch gets an apron.
        form(primary, [(-7, 5), (-6, -4), (1, -8), (10, -6), (10, 1),
                       (3, 7)], COAL)
        form(primary, [(-7, 5), (3, 7), (10, 1), (10, -2),
                       (4, 2), (-5, 3)], SHADOW_GOLD)
        for dx in (-4, 2):
            form(primary, [(dx, 2), (dx + 1, -3), (dx + 4, -5), (dx + 3, 1)], SHADOW_GOLD)
            form(primary, [(dx + 1, -2), (dx + 4, -5)], EDGE_GOLD, line=True)
            form(primary, [(dx, 2), (dx + 3, 0)], GOLD, line=True)
        form(anchors[1], [(-5, 5), (-3, 1), (1, -1), (5, 0), (3, 3), (-3, 6)], STEEL)
        form(anchors[1], [(-5, 5), (-3, 1), (1, -1), (5, 0)], SHADOW_GOLD, line=True)
    else:
        # Black claw oversleeves with hammered brass along the raised edge.
        lifted = index >= 22
        for anchor in anchors:
            if lifted:
                border = [(-8, 2), (-5, -3), (-1, -5), (5, -5), (7, -2), (3, 1), (-3, 3)]
                ridge = [(-7, 2), (-4, -2), (-1, -4), (5, -4)]
            else:
                border = [(-8, 8), (-4, 1), (1, -4), (8, -7), (9, -3), (2, 2), (-4, 8)]
                ridge = [(-8, 8), (-4, 2), (1, -3), (8, -6)]
            form(anchor, border, COAL)
            form(anchor, ridge, GOLD, line=True, width=2)
            form(anchor, ridge[:3], EDGE_GOLD, line=True)

    alpha = source.getchannel("A")
    solid = alpha.point(lambda value: 255 if value >= 206 else 0)
    overlay.putalpha(ImageChops.multiply(overlay.getchannel("A"), solid))
    result = Image.alpha_composite(source, overlay)
    result.putalpha(alpha)
    return result


def styled_top_icons(source_icons, idle, theme):
    size = CELL // 2
    if theme == "winter":
        return [recolor(source, theme).resize((size, size), Image.Resampling.NEAREST)
                if source.width > size else recolor(source, theme) for source in source_icons]
    result = []
    for index, (source, model) in enumerate(zip(source_icons, idle)):
        if index < 3:
            bounds = model.getchannel("A").point(lambda value: 255 if value >= 32 else 0).getbbox()
            subject = ImageOps.contain(model.crop(bounds), (56, 54), Image.Resampling.LANCZOS)
            square = Image.new("RGBA", (size, size))
            square.alpha_composite(subject, ((size - subject.width)//2, (size - subject.height)//2))
        else:
            square = icon(model).resize((size, size), Image.Resampling.NEAREST)
        square.putalpha(source.getchannel("A").resize((size, size), Image.Resampling.NEAREST))
        result.append(square)
    return result


def build():
    with Image.open(ART / "Units.tga") as source:
        stock = source.convert("RGBA")
    with Image.open(ART / "MachineMotion.tga") as source:
        motion = source.convert("RGBA")
    icon_size = CELL // 2
    with Image.open(ART / "Focus.tga") as source:
        focus = source.convert("RGBA")
        top_icons = [focus.crop((x * icon_size, 512, (x + 1) * icon_size, 512 + icon_size))
                     for x in (3, 4, 5)]
    top_icons += [cell(motion, index, COLUMNS) for index in (28, 29, 30)]
    sources = [cell(motion, index, COLUMNS) for index in range(24)]
    sources += [cell(stock, index, 4) for index in (0, 1, 2, 8, 9, 10)]

    sheets = {}
    for theme, filename in ATLAS.items():
        sheet = Image.new("RGBA", (CELL * COLUMNS, CELL * 4))
        for index, source in enumerate(sources):
            sprite = recolor(source, theme)
            if theme == "obsidian":
                sprite = forge(sprite, index)
            sheet.paste(sprite, position(index, COLUMNS))
        idle = [cell(sheet, slot, COLUMNS) for slot in (24, 25, 26, 12, 16, 20)]
        icons = styled_top_icons(top_icons, idle, theme)
        for index, sprite in enumerate(icons):
            x, y = position(30 + index // 4, COLUMNS)
            sheet.paste(sprite, (x + index % 2 * icon_size, y + index % 4 // 2 * icon_size))
        sheet.save(ART / filename)
        sheets[theme] = sheet
    return sheets


def comparison(sheets, output):
    # Preview the actual idle sprites, with identical card positions for each
    # machine in both rows and nearest-neighbour scaling for easy comparison.
    width, height = 1536, 568
    preview = Image.new("RGBA", (width, height), "#1b232b")
    draw = ImageDraw.Draw(preview)
    title = ImageFont.truetype("arial.ttf", 33)
    label = ImageFont.truetype("arial.ttf", 21)
    caption = ImageFont.truetype("arial.ttf", 17)
    draw.text((34, 24), "Облики боевых машин", fill="#edf1f3", font=title)

    slots = (24, 25, 26, 12, 16, 20)
    card_width, card_height, gap = 230, 182, 17
    for theme, row_name, top, background, border, ink in (
        ("winter", "Зимний", 103, "#344756", "#536e80", "#c5eafb"),
        ("obsidian", "Чёрно-золотой", 341, "#4a403a", "#7d6346", "#f5d992"),
    ):
        draw.text((34, top - 31), row_name, fill=ink, font=label)
        for column, slot in enumerate(slots):
            left = 34 + column * (card_width + gap)
            right, bottom = left + card_width, top + card_height
            draw.rounded_rectangle((left, top, right, bottom), 8, fill=background, outline=border)
            draw.line((left + 14, bottom - 30, right - 14, bottom - 30), fill=border)
            draw.text((left + card_width / 2, bottom - 15), NAMES[column],
                      fill=ink, font=caption, anchor="mm")
            sprite = cell(sheets[theme], slot, COLUMNS)
            visible = sprite.crop(sprite.getchannel("A").getbbox())
            scale = min(191 / visible.width, 138 / visible.height)
            size = round(scale * visible.width), round(scale * visible.height)
            shown = visible.resize(size, Image.Resampling.NEAREST)
            preview.alpha_composite(shown, (left + (card_width - shown.width) // 2, top + 147 - shown.height))
    preview.convert("RGB").save(output, optimize=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--preview", type=Path)
    options = parser.parse_args()
    atlases = build()
    if options.preview:
        comparison(atlases, options.preview)
