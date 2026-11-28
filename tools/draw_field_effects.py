"""Paint the small, transparent textures used only by the field animations."""
from math import cos, sin, pi
from pathlib import Path
from random import Random
from PIL import Image, ImageDraw

SIDE = 64
SHEET = Image.new("RGBA", (4*SIDE, 8*SIDE))


def cell(slot):
    tile = Image.new("RGBA", (SIDE, SIDE))
    return tile, ImageDraw.Draw(tile)


def pack(slot, tile):
    SHEET.paste(tile, (slot % 4 * SIDE, slot // 4 * SIDE))


def exhaust(step, direction):
    tile, d = cell(0)
    dx, dy = ((1,-.50),(1,.50),(-1,.50),(-1,-.50))[direction]
    rng = Random(81+step)
    def point(longitudinal, lateral, height):
        return (round(32+dx*longitudinal-dy*lateral),round(38+dy*longitudinal+dx*lateral*.50-height))
    # Separate tongues give a fan-shaped jet which reads in all four projections.
    for i in (0,4,1,3,2):
        side = (i-2)*4
        advance = (-6, 1, 7, 12, 17)[step]
        width = (4, 8, 10, 7, 4)[step]
        tail = advance-15+abs(side)
        peak = 10-abs(i-2)*2+step
        for w, h, lead, tone in (
            (width+1,peak+2,9,"#733b42"),(width,peak,8,"#b95436"),
            (width*.76,peak*.75,6,"#f88335"),(width*.48,peak*.53,4,"#ffc658"),
            (width*.25,peak*.29,1,"#fff1aa")):
            points = [(tail,-w,0),(advance-5,-w-1,h*.35),(advance-2,-w,h*.65),
                      (advance+1,-w*.45,h*.65),(advance+lead,0,h),
                      (advance+3,w*.65,h*.38),(advance+1,w,h*.2),(tail+2,w,0)]
            d.polygon([point(a,side+b,c) for a,b,c in points],fill=tone)
    for i in range(4+step):
        a=6+step*2+rng.uniform(-5,8)
        x,y=point(a,rng.uniform(-16,16),rng.uniform(8,18)+step)
        d.rectangle((x,y,x+1,y+1),fill=("#ffe7a0" if i%2 else "#ff994f"))
    return tile


def cocoon(house):
    tile,d=cell(0)
    top=19 if house else 24
    # The band cups the base in perspective and leaves the upper silhouette exposed.
    edge=[(4,44),(8,34),(13,30),(15,top),(23,top+5),(36,top+9),(49,top+2),
          (55,31),(60,42),(55,51),(46,57),(34,60),(18,55),(10,50)]
    d.polygon(edge,fill=(193,229,226,140),outline=(31,66,69,217),width=2)
    d.polygon([(8,43),(19,47),(34,50),(48,47),(56,40),(54,50),(44,56),(33,58),(17,54)],
              fill=(219,242,231,198))
    for i,points in enumerate((
        [(8,39),(19,34),(32,41),(49,39),(58,43)],
        [(9,45),(23,41),(36,45),(51,43),(59,45)],
        [(12,50),(24,48),(32,52),(46,50),(55,49)],
        [(20,54),(33,56),(45,54),(51,51)],
        [(13,31),(19,36),(23,45),(20,54)],
        [(15,top+3),(28,top+11),(36,45),(33,57)],
        [(49,top+4),(47,34),(48,43),(45,54)],
        [(55,34),(52,41),(51,50)],
    )):
        d.line([(x,y+1) for x,y in points],fill=(71,110,107,200),width=2)
        d.line(points,fill=(249,250,221,240 if i<4 else 213),width=2 if i<4 else 1)
    d.line([(7,43),(2,48),(1,51)],fill=(220,243,224,183),width=1)
    d.line([(55,47),(61,51),(63,48)],fill=(220,243,224,183),width=1)
    return tile


for step in range(5):
    for direction in range(4):
        pack(step*4+direction,exhaust(step,direction))
pack(20,cocoon(False))
pack(21,cocoon(True))
path = Path(__file__).resolve().parents[1]/"RiftWatch"/"Art"/"CombatFX.tga"
SHEET.save(path,compression=None)
