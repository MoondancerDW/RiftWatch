"""Build the tintable dwarven metalwork around the mission victory title."""
import argparse
from pathlib import Path

from PIL import Image, ImageDraw


def draw_frame():
    width, height = 512, 128
    image = Image.new("RGBA", (width, height))
    pen = ImageDraw.Draw(image)

    def plaque(x, y, bevel, color):
        right, bottom = width - 1 - x, height - 1 - y
        pen.polygon([(x + bevel, y), (right - bevel, y), (right, y + bevel),
                     (right, bottom - bevel), (right - bevel, bottom),
                     (x + bevel, bottom), (x, bottom - bevel), (x, y + bevel)], fill=color)

    plaque(28, 14, 18, (9, 14, 17, 240))
    plaque(30, 16, 17, "#665f58")
    plaque(32, 18, 16, "#ebe8dc")
    plaque(34, 20, 15, "#525153")
    plaque(37, 22, 15, "#928b80")
    plaque(39, 24, 14, "#21282c")
    plaque(44, 29, 11, "#5c625f")
    plaque(45, 30, 11, "#1d272c")
    for y in range(31, 96):
        shade = round(42 - 17 * (y - 31) / 65)
        pen.line((58, y, 453, y), fill=(shade - 5, shade, shade + 3))

    def rivet(cx, cy, size):
        pen.polygon([(cx, cy-size),(cx+size, cy),(cx,cy+size),(cx-size,cy)], fill="#141b20")
        pen.polygon([(cx,cy-size+2),(cx+size-2,cy),(cx,cy+size-2),(cx-size+2,cy)], fill="#898a89")
        pen.polygon([(cx,cy-size+2),(cx,cy),(cx-size+2,cy)], fill="#ece9dd")
        pen.polygon([(cx,cy),(cx+size-2,cy),(cx,cy+size-2)], fill="#55595e")

    for mirrored in (False, True):
        def line(points, color, stroke=1):
            pen.line([(width-1-x if mirrored else x,y) for x,y in points],fill=color,width=stroke)

        def polygon(points,color):
            pen.polygon([(width-1-x if mirrored else x,y) for x,y in points],fill=color)

        # Three layered iron feathers and the stone-set hinge secure each end.
        polygon([(8,46),(32,43),(49,62),(49,80),(30,71)], "#131a21")
        polygon([(9,45),(32,42),(46,58),(33,55)], "#c4c4c0")
        polygon([(10,47),(31,46),(42,58),(34,58)], "#686c70")
        polygon([(10,62),(32,60),(45,73),(31,70)], "#9b9d9b")
        polygon([(16,74),(32,73),(42,83),(32,81)], "#777c7d")
        line([(55,32),(98,32),(105,39),(124,39)],"#ccc9bd",2)
        line([(55,95),(98,95),(105,88),(124,88)],"#777977",2)
        line([(42,35),(54,23),(181,23)],"#f2eddb")
        line([(44,92),(54,103),(193,103)],"#484848")
        for x in (64, 71, 78):
            line([(x,35),(x+4,39)],"#737776",2)
        rivet(width-52 if mirrored else 51,64,12)
    for y in (18, 109):
        rivet(255,y,6)
    return image


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=Path("build"))
    output = parser.parse_args().output
    output.mkdir(parents=True, exist_ok=True)
    draw_frame().save(output / "VictoryFrame.tga")
