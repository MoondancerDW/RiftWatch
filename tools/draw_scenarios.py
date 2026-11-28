"""Rebuild the original 2:1 mission markers for RiftWatch.

Run `python tools/draw_scenarios.py` with Pillow installed. The cell beneath
each subject is centred at (32, 45) in its 64-by-64 slot. Slots are ordered
left-to-right, top-to-bottom and correspond to IDs 32–47 in IsoBoard.lua.
"""

from pathlib import Path

from PIL import Image, ImageDraw


OUTPUT = Path(__file__).resolve().parents[1] / "RiftWatch" / "Art" / "Scenarios.tga"

ink="#272b33"; iron="#475867"; steel="#8eaaa7"; light="#d5dfc2"; oak="#795337"; oak2="#b38049"; gold="#efb968"; mint="#72e4c3"; red="#f28767"
def poly(ps,c,edge=ink): d.polygon(ps,fill=c,outline=edge)
def line(ps,c,w=1): d.line(ps,fill=c,width=w)
def box(a,b,c): d.rectangle([a,b],fill=c)
def oval(b,c,edge=None): d.ellipse(b,fill=c,outline=edge)
def stone(x,y,rx,ry,h,top,west,east):
    left=(x-rx,y); up=(x,y-ry); right=(x+rx,y); front=(x,y+ry)
    poly([left,up,right,front],top)
    poly([left,front,(x,y+ry+h),(x-rx,y+h)],west)
    poly([front,right,(x+rx,y+h),(x,y+ry+h)],east)
def base(x=32,y=43): oval((x-19,y-3,x+19,y+9),(11,19,24,114))
def rail():
    for x,y in [(16,40),(23,44),(30,48),(37,51)]:
        line([(x,y+1),(x+11,y-5)],ink,3); line([(x,y),(x+11,y-6)],oak2,2)
    for x,y in [(16,37),(27,32)]:
        line([(x,y+1),(x+23,y+14)],ink,3); line([(x,y),(x+23,y+13)],steel,2)
def convoy():
    rail();base()
    for x,y in [(17,41),(26,46),(41,42)]:oval((x-3,y-2,x+3,y+4),iron,ink)
    stone(32,37,16,7,5,steel,iron,"#344653")
    stone(31,28,14,6,9,oak2,oak,"#5a4234")
    for a,b in [((21,31),(21,37)),((34,32),(34,39)),((42,29),(42,35))]:line([a,b],gold,2)
def beacon():
    base();stone(32,43,16,6,4,steel,iron,oak)
    line([(19,44),(28,17),(39,20),(46,39)],iron,3)
    line([(20,42),(29,18)],steel,2)
    poly([(26,15),(32,5),(38,16),(36,37),(31,42),(25,36)],oak2)
    poly([(26,15),(32,5),(38,16),(34,20),(28,19)],red)
    poly([(32,20),(37,18),(36,36),(31,42),(31,28)],oak)
    line([(27,26),(31,28),(37,25)],gold,2)
    poly([(25,31),(25,37),(20,42),(21,34)],iron)
    poly([(35,32),(43,33),(44,41),(35,38)],steel)
    oval((28,22,32,26),mint,ink)
    box((29,23),(30,23),light)
def turret():
    base();stone(32,40,13,6,4,iron,ink,oak)
    stone(33,31,11,6,7,oak2,oak,iron)
    poly([(28,30),(40,17),(47,15),(43,23),(33,35)],steel)
    line([(37,20),(44,24)],iron,4);line([(39,18),(45,21)],gold,3)
    for x,y in [(22,34),(41,33)]:oval((x-2,y-2,x+2,y+2),gold,ink)
def mine():
    base(); poly([(17,45),(20,38),(32,32),(44,37),(48,44),(32,51)],iron)
    for x,y in [(18,42),(27,35),(38,35),(45,41),(35,48)]:poly([(x-2,y),(x,y-7),(x+2,y)],gold)
    oval((27,36,35,42),red,ink);box((29,36),(30,37),light)
def dam():
    base(); poly([(13,36),(36,22),(51,29),(53,45),(30,54),(13,45)],steel)
    poly([(13,36),(30,42),(30,53),(13,45)],iron);poly([(30,42),(51,29),(53,45),(30,54)],oak)
    for x,y in [(30,42),(37,38),(45,34)]:line([(x,y),(x+1,y+9)],gold,2)
    line([(13,34),(35,21),(50,27)],light,2)
def water():
    for x,y in [(12,43),(21,48),(30,53)]:
        line([(x,y),(x+6,y),(x+10,y-5),(x+11,y-2),(x+18,y-4),(x+22,y-9)],"#295b73",4)
        line([(x,y-1),(x+6,y-1),(x+10,y-6),(x+11,y-3),(x+18,y-5),(x+22,y-10)],"#87dcda",2)
def strike():
    d.ellipse((12,34,52,55),fill=(94,11,20,102),outline="#681523",width=3)
    d.ellipse((13,35,51,54),outline="#ff344b",width=2)
    for x,y,dx,dy in ((13,45,4,0),(51,45,-4,0),(32,35,0,3),(32,54,0,-3)):
        line([(x,y),(x+dx,y+dy)],"#ff5366",2)
    d.polygon([(25,42),(27,38),(37,38),(40,42),(40,47),(37,49),(37,52),
               (27,52),(27,49),(24,47),(24,43)],fill="#ffe5dc",outline="#501825")
    box((27,43),(29,45),"#651925")
    box((35,43),(37,45),"#651925")
    box((31,46),(32,47),"#651925")
    for x in (29,32,35): line([(x,50),(x,51)],"#651925")
def specimen():
    for x,y in [(17,44),(33,35),(46,43),(32,51)]:
        poly([(x-3,y),(x,y-5),(x+3,y),(x,y+2)],gold)
    d.ellipse((19,38,44,50),outline="#efcc72",width=2)

if __name__ == "__main__":
    subjects = (
        convoy, rail, beacon, turret,
        mine, dam, water, strike,
        None, None, None, specimen,
    )
    atlas = Image.new("RGBA", (256, 256))
    for index, paint in enumerate(subjects):
        if paint is None:
            continue
        tile = Image.new("RGBA", (64, 64))
        d = ImageDraw.Draw(tile)
        paint()
        atlas.paste(tile, ((index % 4) * 64, (index // 4) * 64))
    atlas.save(OUTPUT, compression=None)
