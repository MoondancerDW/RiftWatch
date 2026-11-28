"""Draw RiftWatch's small combat effects in a 4-by-2 grid of 64px sprites."""

from pathlib import Path
from PIL import Image, ImageDraw


def shell(d):
    d.ellipse((17,19,47,48),fill="#633d2e",outline="#402f31",width=2)
    d.ellipse((19,20,44,44),fill="#be9353")
    d.polygon([(20,33),(21,25),(26,21),(34,21),(38,24),(28,27)],fill="#ffe6a4")
    d.polygon([(23,42),(32,38),(40,30),(44,29),(45,36),(38,42),(31,45)],fill="#84744e")
    d.line([(26,43),(33,40),(42,34)],fill="#dabb72",width=2)


def spit(d):
    d.polygon([(15,32),(20,26),(21,21),(27,19),(32,15),(38,18),
               (44,20),(46,27),(50,34),(43,40),(39,47),(30,45),
               (25,47),(21,40),(16,38)],fill="#aaca68",outline="#404f43",width=2)
    d.polygon([(20,31),(25,22),(32,18),(38,21),(34,25),(27,25),(23,32)],fill="#e8f594")
    d.polygon([(25,39),(33,37),(39,29),(45,27),(46,34),(38,43),(30,43)],fill="#739747")
    d.ellipse((24,25,28,29),fill="#ffffc6")


def flash(d):
    d.polygon([(32,3),(36,22),(48,14),(43,26),(61,30),(44,35),(53,49),
               (38,42),(32,60),(27,42),(13,50),(21,36),(3,32),(21,27),
               (13,14),(27,22)],fill=(246,148,59,220))
    d.polygon([(33,13),(36,27),(47,23),(40,32),(50,36),(36,37),
               (31,49),(27,38),(16,40),(24,31),(17,25),(28,27)],fill="#ffce75")
    d.ellipse((25,25,39,38),fill="#fff2ad")


def hit(d):
    for x,y,dx,dy in [(14,14,7,8),(49,11,-6,10),(57,34,-11,-2),
                       (47,51,-7,-9),(16,52,7,-10),(6,34,12,-2)]:
        d.line([(x,y),(x+dx,y+dy)],fill="#ad4f35",width=4)
        d.line([(x,y),(x+dx,y+dy)],fill="#ffd173",width=2)
    d.polygon([(35,16),(36,26),(45,25),(39,32),(46,37),(36,37),(30,47),
               (27,38),(19,38),(25,31),(20,24),(29,26)],fill="#fff4b2",outline="#e8984f")


def chip(d):
    d.polygon([(19,29),(26,21),(38,23),(45,31),(41,41),(27,43),(20,37)],
              fill="#94876b",outline="#484d46",width=2)
    d.polygon([(21,30),(28,23),(37,24),(33,30),(24,33)],fill="#cfb98e")
    d.polygon([(27,39),(36,35),(42,30),(41,38),(36,40)],fill="#655e52")


def dust(d):
    for x,y,r,col in [(22,36,11,(105,96,79,139)),(34,35,14,(134,119,92,168)),
                      (44,37,8,(163,143,105,142)),(30,30,10,(167,150,115,143)),
                      (34,25,7,(199,184,147,121))]:
        d.ellipse((x-r,y-r*.7,x+r,y+r*.7),fill=col)


def arc(d):
    d.polygon([(7,45),(15,28),(25,21),(42,18),(56,20),(40,22),(28,27),
               (22,32),(34,27),(45,27),(30,32),(17,39)],fill="#fce4a1")
    d.line([(10,41),(17,29),(27,23),(39,20)],fill="#fffde5",width=2)


def spark(d):
    d.polygon([(32,14),(36,28),(47,32),(36,36),(32,49),(28,36),(16,32),
               (28,28)],fill="#ffe9b7")
    d.polygon([(32,24),(34,30),(40,32),(34,34),(32,41),(30,34),(24,32),(30,30)],fill="#fffbea")


if __name__=="__main__":
    atlas=Image.new("RGBA",(256,128))
    for i,paint in enumerate((shell,spit,flash,hit,chip,dust,arc,spark)):
        tile=Image.new("RGBA",(64,64))
        paint(ImageDraw.Draw(tile))
        atlas.paste(tile,((i%4)*64,(i//4)*64))
    path=Path(__file__).resolve().parents[1]/"RiftWatch"/"Art"/"ArenaFX.tga"
    atlas.save(path,compression=None)
