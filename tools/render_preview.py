"""Render the addon's first turn on map 30 offline. Requires lupa and Pillow."""

from argparse import ArgumentParser
from functools import lru_cache
from pathlib import Path
from math import ceil, floor
import os

from lupa.lua51 import LuaRuntime
from PIL import Image, ImageDraw, ImageFont


PROJECT = Path(__file__).resolve().parents[1]
LAYERS = {"BACKGROUND": 0, "BORDER": 1, "ARTWORK": 2, "OVERLAY": 3, "HIGHLIGHT": 4}


def capture():
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute((PROJECT / "tests/frame_mock.lua").read_text(encoding="utf-8-sig"))
    addon = PROJECT / "RiftWatch"
    for line in (addon / "RiftWatch.toc").read_text(encoding="utf-8-sig").splitlines():
        if line.strip().endswith(".lua"):
            lua.execute((addon / line.strip()).read_text(encoding="utf-8-sig"))
    lua.execute("""
        AddonLoaded()
        local R = RiftWatch
        local s = R.New(30)
        local placed=0
        for p=41,64 do
            if s.deploy[p] and not R.UnitAt(s,p) then
                placed=placed+1; assert(R.Deploy(s,placed,p))
                if placed==3 then break end
            end
        end
        assert(R.ConfirmDeployment(s))
        SlashCmdList.RIFTWATCH("")
    """)
    return lua.globals().Frames


@lru_cache(maxsize=16)
def atlas(path):
    name = path.replace(chr(92), "/").split("/")[-1]
    return Image.open(PROJECT / "RiftWatch" / "Art" / Path(name).with_suffix(".tga")).convert("RGBA")


@lru_cache(maxsize=128)
def font(path, pixels):
    return ImageFont.truetype(path, pixels)


@lru_cache(maxsize=128)
def solid_region(w, h, color):
    return Image.new("RGBA", (w, h), color)


@lru_cache(maxsize=512)
def sprite_region(path, uv, w, h, channels):
    sheet = atlas(path)
    a, b, c, d = uv
    image = sheet.crop((floor(min(a, b) * sheet.width), floor(min(c, d) * sheet.height),
                        ceil(max(a, b) * sheet.width), ceil(max(c, d) * sheet.height)))
    if a > b:
        image = image.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    if c > d:
        image = image.transpose(Image.Transpose.FLIP_TOP_BOTTOM)
    image = image.resize((w, h), Image.Resampling.NEAREST)
    if any(v != 1 for v in channels):
        image = Image.merge("RGBA", tuple(band.point(lambda x, v=v: round(x * v))
                                           for band, v in zip(image.split(), channels)))
    return image


@lru_cache(maxsize=320)
def text_region(text, w, h, font_path, pixels, wrap, valign, align, color):
    face = font(font_path, pixels)
    lines = []
    for para in text.splitlines():
        current = ""
        for word in para.split(" "):
            candidate = (current + " " + word).lstrip()
            if wrap is not False and current and face.getlength(candidate) > w:
                lines.append(current)
                current = word
            else:
                current = candidate
        lines.append(current)
    height = round(face.size * 1.12)
    y = 0 if valign == "TOP" else (h - height * len(lines)) / 2
    image = Image.new("RGBA", (w, h))
    pen = ImageDraw.Draw(image)
    for line in lines:
        space = w - face.getlength(line)
        x = space / 2 if align == "CENTER" else space if align == "RIGHT" else 0
        pen.text((x, y + height / 2), line, font=face, fill=color, anchor="lm")
        y += height
    return image


def draw_frames(frames, font_path, scale=2, bounds=None, preview=True):
    root = next(f for _, f in frames.items() if f.name == "RiftWatchWindow")
    scene = Image.new("RGBA", (int(root.w * scale), int(root.h * scale)))

    def pivot(anchor, w, h):
        x = 0 if "LEFT" in anchor else w if "RIGHT" in anchor else w / 2
        y = 0 if "TOP" in anchor else h if "BOTTOM" in anchor else h / 2
        return x, y

    @lru_cache(None)
    def box(index):
        f = frames[index]
        if bounds:
            return bounds(f, root)
        if index == root.index or not f.parent:
            return 0, 0, f.w, f.h
        if f.fillTarget:
            return box(f.fillTarget.index)
        anchor = f.anchor
        name = anchor[1] if anchor else "TOPLEFT"
        relative = (anchor[2] if anchor else None) or f.parent
        left, top, width, height = box(relative.index)
        rx, ry = pivot((anchor[3] if anchor else None) or name, width, height)
        dx, dy = pivot(name, f.w, f.h)
        x = left + rx - dx + ((anchor[4] if anchor else None) or 0)
        y = top + ry - dy - ((anchor[5] if anchor else None) or 0)
        return x, y, f.w, f.h

    @lru_cache(None)
    def visible(index):
        f = frames[index]
        return f.shown and (not f.parent or visible(f.parent.index))

    @lru_cache(None)
    def opacity(index):
        f = frames[index]
        own = 1 if f.alpha is None else f.alpha
        return own * (opacity(f.parent.index) if f.parent and index != root.index else 1)

    @lru_cache(None)
    def attached(index):
        return index == root.index or (frames[index].parent and attached(frames[index].parent.index))

    @lru_cache(None)
    def clip(index):
        f = frames[index]
        left, top, right, bottom = clip(f.parent.index) if f.parent and index != root.index else (0, 0, scene.width, scene.height)
        if f.clipsChildren or f.clips:
            x,y,w,h = box(index)
            left, top = max(left, round(x*scale)), max(top, round(y*scale))
            right, bottom = min(right, round((x+w)*scale)), min(bottom, round((y+h)*scale))
        return left,top,right,bottom

    def components(t, default):
        return [t[i] for i in range(1, len(t) + 1)] if t else default

    def rgba(t):
        values = components(t, [1, 1, 1])
        return tuple(round(255 * v) for v in values + [1] * (4 - len(values)))

    def texture(f, w, h):
        if f.rgba:
            r, g, b, a = rgba(f.rgba)
            alpha = f.alpha if f.alpha is not None else 1
            return solid_region(w, h, (r, g, b, round(a * alpha)))
        if not f.texture:
            return None
        uv = tuple(components(f.uv, [0, 1, 0, 1]))
        channels = components(f.vertex, [1, 1, 1])
        if len(channels) == 3:
            channels.append(1)
        channels[3] *= f.alpha if f.alpha is not None else 1
        return sprite_region(f.texture, uv, w, h, tuple(channels))

    def lettering(f, w, h):
        zoom = (f.GetEffectiveScale(f) / root.GetEffectiveScale(root)) if bounds else 1
        pixels = max(7, round((f.font or 12) * scale * zoom))
        return text_region(str(f.text), w, h, font_path, pixels, f.wrap, f.valign, f.align, rgba(f.color))

    regions = [f for _, f in frames.items() if f.kind in ("Text", "Texture", "EditBox")
               and f.layer != "HIGHLIGHT" and visible(f.index) and attached(f.index)]
    regions.sort(key=lambda f: (f.parent.GetFrameLevel(f.parent), LAYERS.get(f.layer,3), f.sub, f.index))
    for f in regions:
        left, top, width, height = box(f.index)
        x, y = round(left * scale), round(top * scale)
        w, h = round((left + width) * scale) - x, round((top + height) * scale) - y
        l,t,r,b = clip(f.index)
        l, t, r, b = max(x,l), max(y,t), min(x+w,r), min(y+h,b)
        if w <= 0 or h <= 0 or r<=l or b<=t:
            continue
        if f.kind == "Texture":
            image = texture(f, w, h)
        elif f.text:
            image = lettering(f, w, h)
        else:
            continue
        if image is not None:
            # WoW multiplies a region's opacity by its parents' opacity as
            # the board floats out and drops back on a temporal reset.
            inherited = opacity(f.parent.index) if f.parent else 1
            if f.kind != "Texture" and f.alpha is not None:
                inherited *= f.alpha
            if inherited < 1:
                image = image.copy()
                image.putalpha(image.getchannel("A").point(lambda a: round(a * inherited)))
            scene.alpha_composite(image, (l, t), (l-x, t-y, r-x, b-y))
    image = scene.convert("RGB")
    if preview:
        image = image.resize((round(root.w * 1.5),round(root.h * 1.5)),Image.Resampling.LANCZOS)
    return image, len(regions)


def render(output, font_path):
    image, count = draw_frames(capture(), font_path)
    image.save(output)
    print(f"Rendered {count} visible regions at {image.width} x {image.height}")


if __name__ == "__main__":
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=PROJECT / "preview-iso.png")
    default_font = str(Path(os.environ["WINDIR"]) / "Fonts" / "segoeui.ttf") if "WINDIR" in os.environ else "DejaVuSans.ttf"
    parser.add_argument("--font", default=default_font)
    args = parser.parse_args()
    render(args.output, args.font)
