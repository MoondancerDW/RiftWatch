"""Paint RiftWatch's isometric TGA atlas. Optional --preview writes QA images."""

import argparse
import math
import random
from pathlib import Path
from PIL import Image, ImageDraw


ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "RiftWatch" / "Art" / "Iso.tga"
INK = "#14292a"
IRON = "#35494a"


def pt(a, b, z=0):
    return (round(64 + a - b), round(90 + (a + b) / 2 - z))


def polygon(d, coords, fill, outline=None):
    d.polygon(coords, fill=fill, outline=outline)


def stroke(d, coords, color, width=1):
    d.line(coords, fill=color, width=width)


def ellipse(d, x, y, rx, ry, color, border=None):
    d.ellipse((x-rx, y-ry, x+rx, y+ry), fill=color, outline=border)


def top(d, corners, color, outline=None):
    polygon(d, [pt(*p) for p in corners], color, outline)


def box(d, a, b, w, h, z, depth, colors, outline=INK):
    c = [(a,b), (a+w,b), (a+w,b+h), (a,b+h)]
    def side(i, j):
        return [pt(*c[i],z+depth),pt(*c[j],z+depth),pt(*c[j],z),pt(*c[i],z)]
    polygon(d, side(3,2), colors[1], outline)
    polygon(d, side(1,2), colors[2], outline)
    polygon(d, [pt(*v,z+depth) for v in c], colors[0], outline)


def shadow(d, x=64, y=91, rx=26, ry=9):
    ellipse(d,x+2,y+1,rx+2,ry+1,(14,27,30,45))
    ellipse(d,x,y,rx,ry,(18,34,34,80))
    ellipse(d,x,y,rx-5,max(2,ry-2),(23,34,29,100))


WATERLINE = 8


def water(d):
    # Lower the entire diamond. Neighbouring water tiles share this height;
    # adjacent land exposes its own rock section above the liquid.
    upper = [pt(-24,-24,-WATERLINE),pt(24,-24,-WATERLINE),
             pt(24,24,-WATERLINE),pt(-24,24,-WATERLINE)]
    north,east,south,west = upper
    for end,body in [(west,"#2d505b"),(east,"#183b4a")]:
        polygon(d,[end,south,(south[0],126),(end[0],102)],body)
    polygon(d,upper,"#31596c")
    # Paint submerged currents in tile coordinates with period 48 on BOTH
    # axes. There is no grid-coloured seam through a lake or a straight river.
    for y in range(north[1],south[1]+1):
        half = 48-2*abs(y-98)
        for x in range(64-half,65+half):
            a,b = (y-98)+(x-64)/2,(y-98)-(x-64)/2
            u,v = a*math.tau/48,b*math.tau/48
            depth = math.sin(u+v+.55*math.sin(v))+0.60*math.cos(2*u-v)+.35*math.cos(v-u)
            if depth < -0.8: tint="#2b5266"
            elif depth < 0.3: tint="#305a6d"
            elif depth < 1.35: tint="#356174"
            else: tint="#396779"
            d.point((x,y),fill=tint)
    for x,y,size in [(51,83,4),(71,90,8),(83,95,4),(40,99,5),(58,104,7),
                     (78,108,5),(62,115,4)]:
        stroke(d,[(x-size,y+1),(x-2,y+1),(x,y),(x+size,y)],"#497582")
    stroke(d,[(55,104),(59,103),(64,103)],"#698a90")
    stroke(d,[(72,91),(77,90),(82,90)],"#587f88")


def shore(d, direction):
    # N / E / S / W from a WATER tile towards its land neighbour. These
    # compact edge overlays are absent on shared water edges and open sea.
    top,right,bottom,left = (64,66),(112,90),(64,114),(16,90)
    a,b = [(top,right),(right,bottom),(left,bottom),(top,left)][direction]
    bank_behind = direction in (0,3)
    def point(t, inset):
        return (round(a[0]+(b[0]-a[0])*t/48),round(a[1]+(b[1]-a[1])*t/48+inset))
    def strip(outer,inner,color):
        polygon(d,[point(t,v) for t,v in outer]+[point(t,v) for t,v in reversed(inner)],color)
    def line(knots,color,width=1):
        stroke(d,[point(t,v) for t,v in knots],color,width)
    if bank_behind:
        # Below the bank's turf overhang: exposed dry rock, its dark wet foot,
        # then a narrow shallow shelf a few pixels beyond the waterline.
        strip([(0,1),(48,1)],[(0,8),(9,8),(15,6),(21,7),(29,7),(36,9),(48,8)],
              "#736f59" if direction==3 else "#595f53")
        strip([(0,8),(9,8),(15,6),(22,7),(30,7),(36,9),(48,8)],
              [(0,9),(8,10),(14,10),(21,9),(31,10),(39,11),(48,9)],"#485c57")
        strip([(1,9),(9,9),(20,8),(29,9),(38,10),(47,8)],
              [(1,10),(9,11),(18,12),(27,11),(35,12),(42,11),(47,9)],"#457274")
        for t,wide in [(5,5),(16,6),(30,4),(39,5)]:
            strip([(t,3),(t+wide,2)],[(t,5),(t+wide-1,5)],"#8c8970")
            line([(t+wide,3),(t+wide-1,5),(t+wide,6)],"#49564e")
        for t,width in [(6,6),(19,4),(33,5)]:
            line([(t,10),(t+2,10),(t+width,9)],"#89aaa0")
        # Isolated shelves and split stones break up the long straight banks.
        for t,width in ([(12,7),(33,4)] if direction==3 else [(17,5),(37,6)]):
            polygon(d,[point(t,7),point(t+2,5),point(t+width,5),
                       point(t+width+2,8),point(t+width,10),point(t+1,10)],
                    "#6d766b","#4e615c")
            line([(t+1,7),(t+3,6),(t+width-1,6)],"#a1a18a")
            line([(t+1,11),(t+width-2,11)],"#82a49c")
    else:
        # The raised near land will paint over its vertical face. Put a wet
        # shoal just inside the exposed portion of water instead.
        strip([(1,0),(47,0)],[(1,-1),(10,-2),(18,-4),(26,-3),(35,-4),(42,-2),(47,-1)],"#4c7370")
        line([(4,-1),(11,-2),(16,-3)],"#81a49a")
        line([(23,-2),(29,-3),(33,-3)],"#809f91")
        for t,wide in [(12,4),(33,5)]:
            polygon(d,[point(t,-1),point(t+1,-4),point(t+wide,-4),point(t+wide+1,-2)],
                    "#71796b","#596b60")
            line([(t+1,-4),(t+wide-1,-4)],"#a2a088")


def shore_tiles():
    overlays = []
    for direction in range(4):
        tile = Image.new("RGBA",(128,128))
        shore(ImageDraw.Draw(tile),direction)
        overlays.append(tile)
    return overlays


def surface(d, kind, variant=0):
    colors = {
        "turf": ("#778750","#596944","#48583f","#2d443e","#a0aa67"),
        "ice": ("#9bc7bf","#80a9a7","#648b96","#426d7a","#d1e3ce"),
        "chasm": ("#151f2b","#313d3b","#242e33","#1d282c","#716f54"),
        "sand": ("#bca06a","#8e794e","#73674d","#544f40","#e0c68d"),
    }
    cap, rim, flank, deep, light = colors[kind]
    if kind == "turf":
        cap = ["#788951", "#7e8c55", "#74834d"][variant]
    rng = random.Random(485+variant)
    vertices = [pt(-24,-24), pt(24,-24), pt(24,24), pt(-24,24)]
    a,b,c,e = vertices
    section = {
        "turf": ("#786e55","#47534a","#988769","#4b5144"),
        "sand": ("#9c8869","#666858","#b5a181","#585746"),
        "ice": ("#76a1a1","#456b78","#a5c2b7","#52737a"),
        "chasm": ("#625f50","#363f40","#807c65","#474d48"),
    }[kind]
    for near,base,vein in [(e,section[0],section[2]),(b,section[1],section[3])]:
        sign=1 if near==b else -1
        polygon(d,[near,c,(c[0],126),(near[0],near[1]+12)],base,deep)
        polygon(d,[near,c,(c[0],118),(near[0],near[1]+3)],flank if sign<0 else rim)
        faults=[]
        for half in range(0,25,3):
            faults.append((64+sign*2*half,114-half+7+rng.randint(-1,1)))
        stroke(d,faults,vein)
        for off in (4,13,21):
            ax,ay=64+sign*2*off,114-off
            stroke(d,[(ax,ay+5),(ax+sign*2,ay+7),(ax+sign,ay+9)],deep)
        stroke(d,[(64,125),(near[0],near[1]+11)],deep)
    polygon(d,vertices,cap,rim)
    for s in (-1,1):
        for i in range(5,44,5):
            x,y=64+s*i,114-i//2
            dx=rng.randrange(3,7)
            stroke(d,[(x,y+5),(x+s*dx,y+5-dx//2)],flank if s==1 else rim)
            if rng.randrange(2): stroke(d,[(x,y+2),(x+s*2,y+3)],deep)
    if kind=="chasm":
        polygon(d,vertices,"#6c7255",INK)
        outer=[(19,90),(27,87),(28,85),(43,77),(49,77),(63,68),(77,75),(80,75),(92,82),(96,82),(109,90),(95,97),(94,99),(77,106),(71,106),(64,112),(52,105),(49,105),(37,99),(34,99)]
        polygon(d,outer,"#4c5047")
        inset=[(25+(x-25)*.94,91+(y-91)*.72+1) for x,y in outer]
        polygon(d,inset,"#18222c","#313947")
        for x,y,w in [(42,80,5),(52,77,6),(64,72,3),(70,76,6),(80,80,4),(90,84,5),(96,87,3)]:
            polygon(d,[(x,y),(x+w,y+1),(x+w-1,y+6),(x+2,y+9)],"#41474a")
            stroke(d,[(x+1,y+1),(x+2,y+5)],"#687065")
        stroke(d,[(41,94),(47,92),(54,92)],"#263244")
        stroke(d,[(75,97),(80,95),(87,94)],"#263244")
        return
    if kind=="ice":
        top(d,[(-16,-12),(-1,-23),(20,-8),(3,8)],"#a8cec5")
        for i in range(15):
            x,y=pt(rng.randrange(-18,15),rng.randrange(-18,18))
            stroke(d,[(x,y),(x+7,y-3)],rng.choice(["#badbd0","#88b4b4","#c6e1d2"]))
        stroke(d,[e,(40,101),(47,104)],light)
        return
    if kind=="turf":
        for unused in range(9):
            ax,bx=rng.randint(-17,15),rng.randint(-17,15)
            width,height=rng.randint(2,6),rng.randint(2,5)
            top(d,[(ax-width,bx),(ax-1,bx-height),(ax+width,bx-height+1),
                   (ax+width,bx+2),(ax+1,bx+height),(ax-3,bx+height-1)],
                rng.choice(["#7b8c53","#72834d","#84945b"]))
    for unused in range(63 if kind=="turf" else 70):
        x,y=pt(rng.randrange(-22,23),rng.randrange(-22,23))
        size=rng.choices([1,2,3,4],[6,6,3,1])[0]
        tone = rng.choice([rim,light,"#91a064","#67784a",cap]) if kind=="turf" else rng.choice([rim,light,cap])
        d.line([(x,y),(x+size,y)],fill=tone)
    for ax,bx in [(-12,8),(13,-8),(16,9),(-19,-11)]:
        x,y=pt(ax+variant,bx)
        if kind=="turf":
            stroke(d,[(x-2,y),(x-3,y-2),(x,y),(x+1,y-3)],"#536a42")
            d.point((x+1,y-3),fill="#b2b975")
        else:
            stroke(d,[(x-5,y+1),(x,y),(x+4,y)],"#ceae75")
    stroke(d,[e,(e[0]+14,e[1]+7)],light)


def pine(d, x,y,h, seed):
    rng=random.Random(seed)
    w=int(h*.35)
    polygon(d,[(x-3,y),(x+2,y+1),(x+2,y-h//3),(x-1,y-h//3)],"#564232",INK)
    stroke(d,[(x-1,y-1),(x-1,y-h//4)],"#a07d4d",2)
    for k,(base,apex,spread) in enumerate([(.22,.75,1),(.40,.89,.83),(.57,1,.62)]):
        end=y-round(h*apex)
        by=y-round(h*base)
        r=round(w*spread)
        points=[(x,end),(x+r//2,by-8),(x+r-2,by-2),(x+r,by),(x+r//2+1,by+1),
                (x+r//2-1,by+4),(x+1,by+2),(x-4,by+4),(x-r//2,by+2),(x-r,by+1)]
        polygon(d,points,["#2c5643","#336348","#427553"][k],"#254936")
        polygon(d,[(x,end+1),(x-3,by-6),(x-1,by-3),(x-6,by-1),(x-r+2,by)],["#508358","#60935e","#79a86b"][k])
        polygon(d,[(x+2,end+7),(x+r-2,by),(x+r//2,by),(x+r//2-2,by+2),(x+2,by)],"#31583e")
        for _ in range(3):
            xx=x+rng.randint(-r//2,r//2); yy=rng.randint(by-3,by)
            stroke(d,[(xx,yy),(xx+2,yy-1)],"#749562")


def forest(d):
    shadow(d,63,92,32,11)
    pine(d,59,85,43,3)
    pine(d,84,88,39,7)
    # A broadleaf tree interrupts the conifers' repeating triangular silhouette.
    x,y=43,88
    stroke(d,[(x,y+5),(x,y-7),(x-4,y-17)],"#3b4634",4)
    stroke(d,[(x-1,y+4),(x-1,y-7),(x+4,y-12)],"#847852",2)
    for dx,dy,r,base,col in [(-4,-13,8,"#375640","#50734b"),(5,-16,7,"#3d6144","#6d8451"),
                               (1,-24,7,"#4f6746","#8ba063"),(-6,-21,7,"#4b704a","#7d995c")]:
        xx,yy=x+dx,y+dy
        polygon(d,[(xx-r,yy),(xx-r+1,yy-4),(xx-2,yy-r),(xx+3,yy-r+1),
                   (xx+r,yy-3),(xx+r,yy+2),(xx+2,yy+r),(xx-4,yy+r-2)],base,"#36563c")
        polygon(d,[(xx-r+1,yy-1),(xx-r+2,yy-4),(xx-1,yy-r+1),
                   (xx+3,yy-r+1),(xx+1,yy-2),(xx-4,yy)],col)
    pine(d,67,98,46,5)
    stroke(d,[(40,94),(43,95),(47,94)],"#99aa70")


def peak(d,x,y,w,h,broken=False):
    summit=(x-w//7, y-h)
    ridge=(x+w//6,y-h//2)
    left=(x-w,y-2); right=(x+w,y-3); bottom=(x+2,y+5)
    polygon(d,[left,(x-w//2,y-h//2),summit,(x+w//2,y-h//2-3),right,bottom],"#777b70",INK)
    polygon(d,[left,(x-w//2,y-h//2),summit,(x-4,y-h//3),(x-8,y-2)],"#a3a08a")
    polygon(d,[summit,(x+w//2,y-h//2-3),right,(x+w//3,y+1),ridge],"#526165")
    polygon(d,[(x-4,y-h//3),summit,ridge,(x+w//4,y+2),bottom],"#78827a")
    polygon(d,[left,(x-w//3,y-h//4),(x-8,y-2),bottom,(x-w//2,y+1)],"#858977")
    stroke(d,[left,(x-w//2+2,y-h//2),summit],"#c5b89a",2)
    stroke(d,[(x+w//2,y-h//2+1),(x+w//2+2,y-h//4),(x+w-2,y-3)],"#647171")
    if w>=15:
        polygon(d,[(x-2,y-h+8),(x-6,y-h+18),(x-9,y-h//2-1),
                   (x-8,y-h//2+3),(x-3,y-h//2-5)],"#b6b29a")
        stroke(d,[(x-w+3,y-3),(x-w//2,y-h//4),(x-9,y-h//4-1)],"#717b69")
        polygon(d,[(x+w//3,y-1),(x+w//2,y-h//4),(x+w//2+3,y-h//4-1),
                   (x+w-2,y-3)],"#64706b")
    if broken:
        stroke(d,[summit,(x-3,y-h+10),(x+2,y-h//2-3),(x-5,y-h//3),(x-3,y-3)],"#39464b",3)
        stroke(d,[(x-2,y-h//2),(x-8,y-h//2-2),(x-12,y-h//3)],"#434e4d",2)


def mountain(d, damaged=False):
    shadow(d,63,93,37,12)
    peak(d,46,85,17,26)
    peak(d,79,91,20,33,damaged)
    peak(d,61,96,24,41 if damaged else 51,damaged)
    peak(d,37,93,10,12)
    for x,y,w in [(44,99,5),(51,101,4),(82,97,6),(87,95,4)]:
        polygon(d,[(x-w,y),(x-2,y-3),(x+2,y-2),(x+w,y),(x+2,y+2)],"#8a8b74","#575f55")
    if damaged: peak(d,69,98,10,10,True)


def house(d,a,b,w,h,wall,ridge):
    stone=("#b1a37f","#a08e6b","#726b59")
    plaster=("#ddbe88","#c8a36d","#9e7b53")
    box(d,a-1,b-1,w+2,h+2,0,4,stone)
    box(d,a,b,w,h,4,wall,plaster)
    eave=4+wall
    for z in (5, eave-1):
        stroke(d,[pt(a,b+h,z),pt(a+w,b+h,z),pt(a+w,b,z)],"#554b3d",2)
    if wall>15:
        z=eave-7
        stroke(d,[pt(a,b+h,z),pt(a+w,b+h,z),pt(a+w,b,z)],"#70654e")
    for off in [1, w//2, w-1]:
        stroke(d,[pt(a+off,b+h,5),pt(a+off,b+h,eave)],"#725a40",2)
    for off in [2,h-2]:
        stroke(d,[pt(a+w,b+off,5),pt(a+w,b+off,eave)],"#5a4e3f",2)
    for v in [w*.24,w*.75]:
        top(d,[(a+v-2,b+h,8),(a+v+2,b+h,8),(a+v+2,b+h,13),(a+v-2,b+h,13)],"#ffd789","#554837")
    top(d,[(a+w,b+h//2-2,5),(a+w,b+h//2+2,5),(a+w,b+h//2+2,12),(a+w,b+h//2-2,12)],"#453f37")
    if wall>16:
        top(d,[(a+w-4,b+h,eave-5),(a+w-1,b+h,eave-5),(a+w-1,b+h,eave-2),
               (a+w-4,b+h,eave-2)],"#f7d99d","#645440")
        for off in [2,w//2+1]:
            stroke(d,[pt(a+off,b+h,eave-2),pt(a+off+3,b+h,eave-6)],"#817158")
    rb=b+h/2
    near=pt(a+w+2,rb,eave+ridge)
    far=pt(a-2,rb,eave+ridge)
    e1=pt(a-2,b+h+2,eave); e2=pt(a+w+2,b+h+2,eave)
    e3=pt(a+w+2,b-2,eave)
    polygon(d,[e2,near,e3],"#d1a66b",INK)
    stroke(d,[e2,near,e3],"#745c40",2)
    polygon(d,[far,near,e2,e1],"#4b7686","#253f4a")
    for v in [.28,.58,.84]:
        col=rb+(b+h+2-rb)*v
        z=eave+ridge*(1-v)
        stroke(d,[pt(a-2,col,z),pt(a+w+2,col,z)],"#6a92a0")
        for u in range(2,w,6):
            stroke(d,[pt(a+u,col,z),pt(a+u-1,col+1,z-2)],"#365e70")
    stroke(d,[far,near],"#a4bec0",2)
    stroke(d,[e1,e2],"#344f59",2)
    box(d,a+w*.22,b+h*.27,3,3,eave+ridge*.59,7,("#a49a7d","#a38b6a","#766d61"))


def village(d, double):
    shadow(d,64,94,33,11)
    if double:
        house(d,-9,-17,20,16,23,12)
        house(d,-13,4,19,15,14,9)
        stroke(d,[pt(9,2,0),pt(9,2,16)],"#655e49",2)
        pennant=pt(9,2,16)
        px,py=pennant
        polygon(d,[(px,py),(px+7,py+2),(px+5,py+5),(px+1,py+3)],"#cfaa5b")
    else:
        house(d,-12,-11,19,18,18,11)
        for a,b in [(7,9),(15,9),(15,2)]:
            box(d,a,b,2,2,0,5,("#b6a378","#92815b","#6c654e"))
        stroke(d,[pt(8,10,3),pt(16,10,3),pt(16,3,3)],"#897957",2)


def plate(d, pts, main, glint, dark=INK):
    polygon(d,pts,main,dark)
    stroke(d,pts[:3],glint)


def rivet(d,x,y):
    ellipse(d,x,y,1,1,"#e0c17f","#6d664d")


def piston(d, p, q, width=6):
    stroke(d,[p,q],INK,width+2)
    stroke(d,[p,q],"#5c6e6b",width)
    stroke(d,[(p[0]-1,p[1]),(q[0]-1,q[1])],"#a8b8a9",2)
    for x,y in [p,q]:
        ellipse(d,x,y,width//2,width//2,IRON,INK)


GOLD = "#e5a84c"
BLUE = "#335e76"
METAL_SHADE = "#513d34"


def gear(d,x,y,r):
    points=[]
    for i in range(32):
        angle=i*math.pi/16
        radius=r if i%4 in (0,1) else r-2
        points.append((round(x+math.cos(angle)*radius),round(y+math.sin(angle)*radius)))
    polygon(d,points,GOLD,METAL_SHADE)
    ellipse(d,x,y,r-3,r-3,"#96704e")
    ellipse(d,x,y,r-5,r-5,BLUE,METAL_SHADE)
    if r>=8: ellipse(d,x,y,2,2,"#e3bc68")


def conduit(d,points):
    stroke(d,points,METAL_SHADE,5)
    stroke(d,points,"#bb7848",3)
    stroke(d,[(x-1,y-1) for x,y in points],"#e8b479")


# The foundry's three machines share blued iron, rough stone and brass pins.
# Large light/dark faces reveal the form when an atlas cell is drawn at 80 px.
SLATE = "#384650"
STEEL = "#697c80"
EDGE = "#a5b4ac"
BRASS = "#b18445"
GILT = "#f1c478"
COAL = "#262b30"
RUST = "#774f38"


def casting(d, outline, body, bevel, rim=INK):
    polygon(d, outline, body, rim)
    stroke(d, outline[:3], bevel, 2)


def wheel(d, x, y, radius, wooden=False):
    ellipse(d,x,y,radius,radius-1,COAL,INK)
    ellipse(d,x,y,radius-2,radius-3,"#886447" if wooden else "#5a665f","#ae956d")
    for dx,dy in [(1,-1),(1,1),(0,1)]:
        a=(x+dx*(radius-3),y+dy*(radius-4))
        b=(x-dx*(radius-3),y-dy*(radius-4))
        stroke(d,[a,b],"#422f27" if wooden else SLATE,2)
    ellipse(d,x,y,3,3,BRASS,COAL)
    d.point((x-1,y-1),fill=GILT)


def ingot(d, x, y):
    casting(d,[(x-8,y-6),(x-1,y-10),(x+8,y-8),(x+10,y-1),
               (x+6,y+3),(x-4,y+4),(x-9,y+1)],SLATE,EDGE)
    polygon(d,[(x-7,y-5),(x-1,y-8),(x+6,y-7),(x+3,y-4),(x-4,y-3)],"#83918d")
    stroke(d,[(x-5,y+1),(x+2,y+2),(x+7,y)],"#202e36",2)


def golem(d):
    shadow(d,63,93,31,10)
    # Suspended stone thighs and iron-bound feet instead of a suit of armour.
    for x,y in [(68,79),(51,86)]:
        piston(d,(x+2,y-10),(x,y+1),7)
        ingot(d,x,y)
        casting(d,[(x-5,y+4),(x+2,y+1),(x+8,y+3),(x+7,y+9),
                   (x-2,y+12),(x-13,y+10),(x-13,y+7)],"#495b61","#849b9b")
        stroke(d,[(x-11,y+9),(x-2,y+10),(x+4,y+7)],"#c29a60",2)
    casting(d,[(46,65),(56,59),(71,60),(75,66),(70,77),(57,80),(47,74)],
            "#45535b","#9ba39a")
    stroke(d,[(48,70),(57,74),(70,69)],"#342c29",5)
    stroke(d,[(48,69),(57,73),(70,68)],BRASS,2)
    ellipse(d,58,72,3,3,"#d7ad60",COAL)
    # Broad bevelled breaststone and a furnace behind horizontal grate bars.
    casting(d,[(40,49),(50,40),(66,38),(77,44),(77,56),(67,67),(56,71),
               (44,65)],"#4f6065","#a2aca0")
    polygon(d,[(41,50),(51,42),(64,41),(58,48),(49,52),(45,60)],"#84928f")
    polygon(d,[(63,48),(73,44),(76,47),(74,56),(67,64),(62,64)],"#35454c")
    casting(d,[(47,55),(59,49),(68,51),(69,56),(62,66),(54,68),(47,63)],
            "#4e3b30","#bd9b65")
    polygon(d,[(50,57),(57,53),(63,53),(66,55),(61,63),(55,65),(51,62)],
            "#ef9b45")
    for x,y in [(53,57),(57,55),(61,54)]: stroke(d,[(x,y),(x+1,y+6)],"#493a33",2)
    # Left shoulder has a chipped basalt cap and a chained forearm.
    piston(d,(43,51),(35,68),8)
    casting(d,[(27,50),(31,43),(42,39),(49,42),(51,48),(46,54),
               (37,57),(28,55)],"#57666a","#aab5a6")
    polygon(d,[(29,49),(33,45),(42,41),(46,42),(39,47)],"#889a95")
    stroke(d,[(42,41),(41,45),(37,48),(38,51)],"#4a595a")
    stroke(d,[(29,53),(37,55),(46,51)],BRASS,3)
    casting(d,[(27,67),(33,63),(40,65),(42,73),(38,80),(31,81),
               (25,77),(24,72)],"#414d50","#b4ac91")
    stroke(d,[(26,72),(30,75),(39,72)],BRASS,2)
    for x,y in [(29,75),(33,76),(37,75)]: stroke(d,[(x,y),(x,y+3)],"#82908a",2)
    rivet(d,32,52)
    # Iron helmet under a particularly massive stone brow.
    casting(d,[(47,38),(52,32),(62,30),(69,33),(71,41),(67,47),
               (55,51),(48,48)],"#4b5150","#c0b89a")
    polygon(d,[(48,38),(54,33),(63,32),(60,36),(50,41)],"#a0a095")
    stroke(d,[(48,41),(59,37),(68,38)],BRASS,3)
    polygon(d,[(50,43),(59,40),(66,40),(64,43),(54,47),(50,46)],"#212b2e")
    stroke(d,[(52,44),(56,43)],"#ffbb57",2)
    stroke(d,[(61,42),(64,41)],"#ffda79",2)
    for x,y in [(53,47),(57,47),(61,45)]:
        polygon(d,[(x,y),(x+4,y-2),(x+4,y+1),(x+1,y+5)],"#a47e4e",COAL)
    # Two-handed forge hammer: a long wrapped handle and oversized square head.
    piston(d,(73,51),(78,61),8)
    casting(d,[(67,45),(72,39),(80,40),(86,47),(84,54),(75,57),(70,54)],
            "#495e67",EDGE)
    stroke(d,[(70,49),(76,52),(84,48)],BRASS,3)
    stroke(d,[(71,74),(88,41)],COAL,6)
    stroke(d,[(72,73),(88,41)],"#a67548",3)
    for x,y in [(74,69),(76,65),(82,52)]: stroke(d,[(x-2,y-1),(x+1,y+1)],GILT,2)
    casting(d,[(75,57),(79,54),(84,55),(85,60),(81,65),(77,65),(74,62)],
            "#536065","#ceae7b")
    casting(d,[(76,38),(81,31),(91,29),(100,34),(99,40),(94,46),
               (84,44),(78,41)],"#4c6067","#c4c9b5")
    polygon(d,[(77,37),(82,32),(90,31),(96,34),(90,38),(84,39)],"#94a39a")
    polygon(d,[(91,39),(99,35),(98,40),(94,44),(89,44)],"#34464e")
    stroke(d,[(84,32),(81,37),(83,41)],BRASS,3)
    stroke(d,[(94,35),(89,40),(88,43)],"#a98a55",2)
    stroke(d,[(82,36),(84,34)],"#f6cd86")
    stroke(d,[(85,35),(88,33),(90,34)],"#a9c9c0")
    stroke(d,[(93,41),(96,38)],"#93a198")


def stack(d,x,y,h):
    polygon(d,[(x-4,y),(x-3,y-h+4),(x-5,y-h),(x+4,y-h-1),
               (x+3,y-h+4),(x+3,y)],SLATE,INK)
    stroke(d,[(x-1,y-2),(x-1,y-h+3)],"#91a3a0",2)
    ellipse(d,x,y-h,5,2,BRASS,COAL)
    ellipse(d,x,y-h,3,1,"#1e292c")
    stroke(d,[(x-3,y-3),(x+3,y-4)],"#d1a260",2)


def tank(d):
    shadow(d,65,91,34,10)
    # Near and far continuous tracks, seen from the front-left quarter.
    casting(d,[(35,78),(53,66),(68,66),(76,73),(76,81),(55,93),
               (41,94),(34,88)],"#444f50","#84968e")
    casting(d,[(49,84),(76,70),(89,71),(93,77),(90,84),(65,98),
               (53,98),(48,93)],"#353e41","#859389")
    for x,y in [(55,90),(62,91),(69,87),(76,83),(83,79),(88,76)]:
        wheel(d,x,y,4)
    stroke(d,[(50,93),(54,97),(65,97),(90,83)],"#9b8d70",2)
    for x,y in [(55,96),(62,96),(70,93),(77,89),(84,85)]:
        stroke(d,[(x,y-1),(x+2,y+1)],"#4c4d46",2)
    casting(d,[(33,73),(52,62),(65,60),(85,68),(88,73),(79,79),
               (57,90),(39,84),(33,79)],"#556970","#b6b49b")
    polygon(d,[(35,73),(53,63),(65,62),(82,68),(59,81)],"#7a8a86")
    polygon(d,[(36,76),(57,84),(57,89),(39,83)],"#34444d")
    stroke(d,[(56,84),(62,84),(85,72)],"#bc935b",3)
    for x,y in [(40,78),(47,81),(67,81),(78,75)]: rivet(d,x,y)
    # Offset cylindrical steam boiler with firebox, steam dome and twin flues.
    casting(d,[(36,63),(39,56),(50,51),(59,52),(66,58),(65,65),
               (50,73),(42,73),(36,68)],"#627477","#bdbaa0")
    for x,y in [(42,55),(49,53),(55,52)]:
        stroke(d,[(x,y),(x+4,y+1),(x+9,y+7),(x+8,y+10)],"#413c34",4)
        stroke(d,[(x,y),(x+4,y+1),(x+8,y+7)],BRASS,2)
    ellipse(d,42,65,8,7,"#99764a",COAL)
    ellipse(d,42,65,5,5,"#493d36","#d1a166")
    for x in (39,42,45): stroke(d,[(x,63),(x,67)],"#efae59",2)
    stack(d,47,56,17); stack(d,56,54,11)
    conduit(d,[(35,68),(34,72),(43,76),(47,73)])
    # Sloped blue-steel turret and long rifled cannon. The wide dark muzzle
    # faces the viewer's right and keeps the tank unlike the vertical mortar.
    casting(d,[(53,60),(61,52),(73,49),(81,52),(84,61),(80,69),
               (67,76),(55,71)],"#344f61","#9baea7")
    polygon(d,[(55,60),(62,54),(72,51),(79,53),(73,58),(65,62)],"#728c93")
    polygon(d,[(68,61),(74,57),(78,57),(77,60),(70,66)],"#486d7b")
    stroke(d,[(56,67),(66,71),(78,65)],BRASS,2)
    ellipse(d,67,53,6,3,"#997e50",COAL)
    stroke(d,[(63,52),(68,51)],GILT)
    polygon(d,[(59,61),(66,62),(65,66),(59,66)],"#25353e")
    stroke(d,[(60,62),(64,63)],"#bfe1c8")
    casting(d,[(73,59),(77,54),(93,44),(99,45),(100,50),(82,63),
               (77,65)],"#546567","#babaa4")
    for x,y in [(80,54),(85,51),(92,46)]:
        stroke(d,[(x-1,y),(x+3,y+6)],COAL,4)
        stroke(d,[(x,y),(x+3,y+4)],BRASS,2)
    casting(d,[(91,44),(97,39),(102,40),(103,45),(99,52),(94,54),(91,50)],
            "#758485","#d1c9a8")
    polygon(d,[(96,44),(100,41),(101,44),(99,48),(96,50),(95,47)],COAL)
    stroke(d,[(97,45),(100,42)],"#8d9d97")
    for x,y in [(73,64),(58,68),(51,76)]: rivet(d,x,y)


def mortar(d):
    shadow(d,64,91,32,10)
    # A small two-wheel gun carriage, chocked with a trailing wooden spade.
    stroke(d,[(50,80),(79,93),(88,93)],COAL,7)
    stroke(d,[(50,79),(79,91),(86,91)],"#9b7350",4)
    wheel(d,60,76,8,True)
    casting(d,[(43,74),(56,67),(73,73),(71,82),(56,87),(44,82)],
            "#776147","#c8a36d")
    wheel(d,51,85,11,True)
    casting(d,[(50,71),(52,58),(64,58),(68,71),(64,79),(55,81)],
            "#50626b","#a1aaa0")
    # Thick, steeply inclined barrel. A facet and two retaining rings stay
    # visible behind the loading crew, including at roster-portrait scale.
    casting(d,[(42,47),(47,40),(62,37),(68,41),(74,67),(72,73),
               (63,78),(56,75),(50,64)],"#455861","#9caea5")
    polygon(d,[(46,47),(50,44),(55,45),(66,72),(61,74),(55,66)],"#81908c")
    polygon(d,[(61,44),(66,42),(72,65),(71,69),(66,71)],"#30434d")
    for x,y in [(49,53),(54,64)]:
        stroke(d,[(x-1,y),(x+6,y+2),(x+15,y-3)],COAL,5)
        stroke(d,[(x-1,y-1),(x+6,y+1),(x+15,y-4)],BRASS,3)
        stroke(d,[(x-1,y-2),(x+4,y)],GILT)
    ellipse(d,54,43,15,8,"#81684a",COAL)
    ellipse(d,53,41,15,8,"#c7a472",COAL)
    ellipse(d,53,41,11,5,"#25373f","#755a42")
    stroke(d,[(44,40),(48,37),(55,36)],"#c6c4a3",2)
    ellipse(d,64,73,5,5,BRASS,COAL)
    stroke(d,[(61,73),(64,70)],GILT)
    # Bearded gunner: ear protectors, raised shell and shoulder straps.
    for x,y in [(82,83),(74,86)]:
        stroke(d,[(x,y-3),(x-1,y+5)],"#343f48",5)
        polygon(d,[(x-4,y+4),(x+1,y+3),(x+4,y+6),(x+1,y+8),(x-5,y+7)],"#554736",INK)
    casting(d,[(72,67),(77,62),(84,61),(89,66),(86,77),(84,83),
               (78,86),(70,81)],"#304e62","#829ba2")
    polygon(d,[(76,66),(80,65),(84,69),(84,75),(80,78),(75,75)],"#78563b",COAL)
    stroke(d,[(75,66),(81,77),(85,78)],BRASS,2)
    ellipse(d,80,60,6,6,"#c09165","#463a32")
    polygon(d,[(74,60),(79,59),(84,61),(83,65),(79,70),(75,66)],"#a7583a",COAL)
    stroke(d,[(75,61),(78,63),(77,67)],"#db9359",2)
    casting(d,[(73,58),(73,53),(77,49),(83,50),(86,54),(86,58),
               (81,57),(75,60)],"#506a78","#abbbb2")
    stroke(d,[(73,56),(82,54),(86,55)],BRASS,2)
    ellipse(d,84,58,2,3,"#967246",COAL)
    d.point((76,59),fill="#ffdead")
    stroke(d,[(86,68),(89,65),(88,61)],COAL,5)
    stroke(d,[(86,67),(88,65),(88,61)],"#ce9b68",3)
    piston(d,(73,71),(69,63),3)
    casting(d,[(85,60),(85,54),(87,49),(91,52),(94,58),(92,62),(88,63)],
            "#43545e","#c6c3a5")
    polygon(d,[(86,54),(87,50),(90,52),(91,54),(88,55)],"#c39659")
    stroke(d,[(86,58),(91,56)],BRASS,2)
    for x,y in [(33,87),(38,90),(33,92)]:
        ellipse(d,x,y,3,3,"#536069",COAL)
        d.point((x-1,y-1),fill=EDGE)


def carapace(d,x,y,rx,ry,deep,mid,light):
    poly=[(x-rx,y),(x-rx+2,y-ry//2),(x-rx//2,y-ry),(x+1,y-ry-1),
          (x+rx//2+2,y-ry+2),(x+rx,y-2),(x+rx-1,y+ry//2),(x+rx//3,y+ry),
          (x-2,y+ry+1),(x-rx//2-2,y+ry-1)]
    polygon(d,poly,mid,INK)
    polygon(d,[(x-rx+2,y-2),(x-rx//2,y-ry+1),(x+1,y-ry+1),(x+4,y-ry+5),
               (x-4,y-3),(x-rx//2,y+1)],light)
    polygon(d,[(x+rx-2,y-4),(x+rx-1,y+ry//2-1),(x+rx//3,y+ry-1),(x-1,y+ry),
               (x+2,y+ry//2)],deep)
    stroke(d,[(x-rx//2,y-ry+1),(x-1,y-ry)],light,2)


# Chitin reflects the colour of desert stone. Wing glass, venom blisters,
# ensnaring claws and the hive carrier's ringing crest each get a distinct shape.
CHITIN = "#302e34"
UMBER = "#554637"
OCHRE = "#a1824e"
IVORY = "#e5d1a0"
RUBY = "#f37c5a"


def facet(d, pts, face, edge, shade):
    polygon(d,pts,face,CHITIN)
    stroke(d,pts[:3],edge,2)
    stroke(d,pts[-3:],shade,2)


def limb(d, root, knee, ankle, tip, main, shine):
    # Taper the shin and tibia; the bent joint remains visible at small scale.
    stroke(d,[root,knee],CHITIN,6)
    stroke(d,[root,knee],main,4)
    stroke(d,[(root[0],root[1]-1),(knee[0],knee[1]-1)],shine)
    stroke(d,[knee,ankle],CHITIN,4)
    stroke(d,[knee,ankle],main,2)
    stroke(d,[ankle,tip],CHITIN,2)
    d.point((knee[0],knee[1]-1),fill=shine)


def hook(d, pts, main, shine):
    polygon(d,pts,main,CHITIN)
    stroke(d,pts[:3],shine)


def firefly(d):
    shadow(d,65,93,30,8)
    for r,k,a,t in [((65,67),(53,57),(40,64),(37,69)),((72,71),(87,60),(97,65),(99,70)),
                    ((71,76),(91,73),(96,82),(100,83)),((60,78),(45,76),(34,84),(31,87))]:
        limb(d,r,k,a,t,"#8c7655","#cbbb88")
    # A gorget of overlapping sand-coloured plates around a moss-green,
    # split beetle shell; acid is carried in bright side bladders, not on top.
    facet(d,[(48,74),(51,62),(60,51),(74,48),(84,52),(88,62),
             (84,73),(72,84),(59,86),(50,81)],"#475951","#96a381","#2e3d39")
    facet(d,[(53,73),(56,61),(63,54),(73,51),(80,52),(74,58),
             (67,64),(62,74),(58,79),(54,80)],"#738574","#c1bea0","#485949")
    facet(d,[(65,73),(70,62),(79,54),(85,55),(86,63),(81,72),
             (71,80),(63,82)],"#647366","#a9b18d","#485147")
    for pts in [[(56,65),(62,62),(67,61)],[(60,60),(66,57),(71,57)],
                [(72,69),(78,66),(84,65)],[(68,75),(74,73),(79,70)]]:
        stroke(d,pts,"#343e38",2)
    for x,y,dx in [(67,53,4),(76,50,8),(85,55,7)]:
        hook(d,[(x-3,y+3),(x,y-1),(x+dx,y-8),(x+dx-2,y),(x+2,y+3)],
             "#997b51",IVORY)
    for x,y,rx in [(83,63,4),(80,71,4),(74,77,3)]:
        ellipse(d,x,y,rx,4,"#5a722e",CHITIN)
        ellipse(d,x-1,y-1,rx-1,2,"#b8cb55")
        stroke(d,[(x-2,y-1),(x,y-2)],"#e1e8a1")
    limb(d,(67,80),(77,86),(79,94),(82,97),"#777151","#b9b089")
    limb(d,(58,81),(47,88),(43,95),(37,97),"#7a7152","#c5b391")
    facet(d,[(44,72),(52,66),(63,66),(69,72),(65,79),(56,85),
             (47,84),(43,81)],"#8d7553","#d0b786","#62513f")
    polygon(d,[(46,73),(52,69),(60,68),(57,72),(50,77)],"#ac976e")
    facet(d,[(39,78),(43,74),(50,73),(57,78),(54,85),(45,89),
             (39,86)],"#47544d","#a8a58a","#33413c")
    stroke(d,[(40,80),(44,78)],RUBY,3)
    d.point((41,79),fill="#ffd28d")
    # Twin forward siphons and a visible ring of corrosive fluid.
    for pts in [[(40,82),(43,86),(35,94),(29,94),(32,89)],
                [(47,88),(51,85),(50,92),(46,97),(41,99)]]:
        hook(d,pts,"#a89161",IVORY)
    facet(d,[(39,84),(43,84),(47,88),(43,92),(36,91),(34,89)],
          "#4f5935","#adbc63","#3e442f")
    ellipse(d,40,89,3,2,"#bcd45b","#5f6b37")
    d.point((39,89),fill="#f2efa6")


def wing(d, rim, panels, shine):
    polygon(d,rim,(146,186,173,205),"#515b5b")
    for pts,col in panels: polygon(d,pts,col)
    stroke(d,rim[:4],shine,2)
    stroke(d,[rim[-1],rim[0]],"#5d716c",2)


def hornet(d):
    shadow(d,65,95,18,5)
    # Two backlit pairs of swept wings with branched veins and open space
    # around the legs. The sweeping diagonal distinguishes the flying piece.
    wing(d,[(63,60),(69,47),(83,35),(97,31),(100,34),(98,40),
            (91,46),(72,58)],[
             ([(69,52),(83,38),(94,34),(88,41)],"#d1d7b7"),
             ([(79,48),(89,43),(96,37),(93,43)],"#aabfac")],"#e2ddbb")
    stroke(d,[(66,58),(78,48),(91,40),(98,34)],"#697d76")
    stroke(d,[(79,48),(87,46),(94,41)],"#75867c")
    wing(d,[(58,64),(45,60),(31,52),(25,46),(26,43),(32,43),
            (46,48),(55,56)],[
             ([(28,45),(33,45),(45,50),(51,55)],"#d0d6b8"),
             ([(31,50),(41,54),(48,59),(40,56)],"#a1b8a9")],"#e3dcb8")
    stroke(d,[(55,61),(40,53),(27,45)],"#77897a")
    wing(d,[(64,64),(76,55),(90,50),(96,50),(93,56),(77,64),(67,66)],
         [([(79,56),(92,52),(88,56),(76,61)],"#c7ceb4")],"#c5cfb6")
    wing(d,[(55,65),(44,59),(32,58),(29,60),(38,65),(48,67)],[],"#c5cbb3")
    for r,k,a,t in [((58,72),(52,82),(44,82),(41,85)),((66,72),(67,82),(59,87),(56,88)),
                    ((67,68),(79,72),(80,78),(78,80))]:
        limb(d,r,k,a,t,"#816e53","#c4af85")
    # A long, downcurved, dark amber abdomen with articulated plates.
    facet(d,[(62,60),(66,55),(75,53),(83,56),(88,62),(89,70),
             (86,77),(80,83),(75,86),(77,77),(71,73),(66,68)],"#5c4638","#d0a963","#423a34")
    for pts,body in [([(68,57),(73,54),(79,56),(84,61),(82,65),(77,62),(73,60)],"#c09d5c"),
                     ([(80,61),(85,60),(88,64),(89,68),(86,71),(83,68)],"#bfa268"),
                     ([(84,69),(88,68),(87,74),(82,78),(81,76)],"#bc9a5c")]:
        polygon(d,pts,body,UMBER)
        stroke(d,pts[:2],IVORY)
    polygon(d,[(80,79),(85,75),(83,82),(74,91),(77,83)],"#493a35",CHITIN)
    stroke(d,[(82,79),(76,87)],"#bbad72")
    carapace(d,60,65,12,8,"#303b3a","#516257","#9aa187")
    for x,y in [(58,60),(65,59)]: hook(d,[(x-2,y+1),(x,y-4),(x+3,y-7),(x+3,y),(x,y+2)],OCHRE,IVORY)
    facet(d,[(43,69),(49,64),(56,64),(60,69),(56,75),(48,77),
             (43,75)],"#7f7453","#d2bf8a","#554c3f")
    ellipse(d,46,70,4,2,"#d57355","#654639")
    d.point((45,69),fill="#ffd087")
    hook(d,[(44,73),(48,74),(45,79),(38,84),(40,79)],"#c9ae77",IVORY)
    stroke(d,[(48,65),(47,59),(40,53),(36,54)],CHITIN,2)
    stroke(d,[(51,65),(54,58),(53,54)],"#57483b",2)


def claw(d,x,y,mirror=1):
    def shape(points): return [(x+i*mirror,y+j) for i,j in points]
    pts=shape([(6,1),(3,-6),(-2,-9),(-10,-8),(-16,-4),(-18,2),
               (-16,6),(-11,1),(-5,-1),(-3,1),(-7,5),(-13,9),
               (-9,10),(-1,8),(5,5)])
    facet(d,pts,"#8a6b4d","#cbaf7f","#564638")
    polygon(d,shape([(-12,-5),(-6,-7),(-1,-6),(2,-3),(-5,-3),(-11,-1)]),"#b5996e")
    stroke(d,shape([(-16,3),(-12,0),(-9,-1)]),IVORY,2)
    stroke(d,shape([(-10,8),(-6,5),(-4,4)]),"#e2bb89",2)


def scorpion(d):
    shadow(d,65,94,32,9)
    for r,k,a,t in [((70,75),(90,68),(95,74),(100,77)),((72,82),(88,81),(95,90),(97,91)),
                     ((57,81),(46,86),(43,94),(39,96)),((64,86),(68,91),(69,97),(72,99))]:
        limb(d,r,k,a,t,"#6b5244","#c2a979")
    # Upright silk-spinning paddles; their spools connect by three silk
    # strands, making a triangular negative space above the dorsal saddle.
    for x,y,ox in [(71,74,-1),(78,74,1)]:
        pts=[(x-4,y+2),(x-6+ox*4,y-10),(x-5+ox*9,y-20),
             (x-3+ox*11,y-30),(x+ox*10,y-36),(x+4+ox*9,y-31),
             (x+5+ox*7,y-22),(x+3+ox*4,y-13),(x+6,y-6),(x+3,y+2)]
        facet(d,pts,"#68574b","#aa9978","#483e3c")
        for dx,dy in [(8,23),(10,30)]:
            xx,yy=x+ox*dx,y-dy
            ellipse(d,xx,yy,3,3,"#80758a","#45414c")
            d.point((xx-1,yy),fill="#e0bfd1")
    # Tensioned silk fans into a knot on the near spinneret. Shorter
    # connecting strands sag between the radial fibres.
    for x,y in [(86,48),(88,54),(85,59)]:
        stroke(d,[(61,47),(71,52),(x,y)],"#ad9da8")
    stroke(d,[(70,51),(72,53),(73,53)],"#d3b8c6")
    stroke(d,[(78,50),(77,53),(79,56)],"#d3b8c6")
    for x,y in [(60,44),(88,48)]: ellipse(d,x,y,2,2,"#b088ab","#63586b")
    # A compact chest under a multilayer amber saddle.
    facet(d,[(48,76),(52,64),(64,57),(74,57),(83,63),(85,71),
             (78,83),(65,89),(54,86)],"#817052","#c8b28b","#51483a")
    for x,y in [(75,62),(69,66),(64,70)]:
        facet(d,[(x-9,y+1),(x-3,y-5),(x+5,y-4),(x+10,y),(x+7,y+4),
                 (x+1,y+3),(x-6,y+7)],"#97815d","#d8c598","#5d503c")
    facet(d,[(47,77),(53,72),(60,73),(65,78),(61,85),(53,87),
             (45,83)],"#53444a","#aa8e78","#473c3d")
    stroke(d,[(48,78),(53,77)],RUBY,2)
    d.point((49,77),fill="#ffd39c")
    stroke(d,[(48,82),(45,89),(43,89)],IVORY,2)
    # Chunky pincers open in different planes, so both gaps stay visible.
    limb(d,(53,75),(47,70),(43,71),(38,72),"#8b765b","#c1a67c")
    claw(d,44,71)
    limb(d,(61,84),(59,91),(54,94),(51,93),"#8a7058","#bca181")
    claw(d,51,92)


def psion(d):
    shadow(d,64,94,16,5)
    # A hovering hive conductor with a tall swept crest, folded side vanes,
    # and long freely hanging limbs; keep a clear gap above the ground shadow.
    for x,y,tail in [(53,69,45),(59,72,54),(68,72,68),(75,68,82)]:
        pts=[(x,y),(x-2,y+7),(x+1,y+11),(tail,y+17),(tail-3,y+18)]
        stroke(d,pts,CHITIN,4); stroke(d,pts,"#a08c82",2)
        stroke(d,pts[-2:],"#e2c8a1")
    for pts,base in [([(54,61),(48,53),(44,40),(46,34),(51,40),(57,46),(61,52)],"#64796e"),
                     ([(71,57),(74,44),(80,34),(84,33),(83,44),(80,54),(76,62)],"#777661")]:
        facet(d,pts,base,"#c2b99b","#4f5049")
        stroke(d,[pts[1],pts[3]],"#d0c19b")
    # Main crest curves backward around a central pearl and its ribbed casing.
    facet(d,[(45,61),(48,48),(55,39),(67,32),(78,31),(84,35),(78,36),
             (68,41),(64,46),(70,49),(78,53),(77,63),(66,72),(54,72)],
          "#5c6b69","#b3b79f","#39484c")
    polygon(d,[(48,56),(51,47),(58,40),(69,34),(77,33),(68,37),(59,44),(55,50)],"#92a191")
    for a,b in [((52,49),(57,51)),((56,43),(60,46)),((63,38),(66,40))]:
        stroke(d,[a,b],UMBER,3); stroke(d,[(a[0],a[1]-1),(b[0],b[1]-1)],"#d3b47f")
    facet(d,[(46,59),(52,53),(63,50),(72,53),(76,58),(74,66),
             (66,72),(55,75),(47,71)],"#76626f","#c4a58c","#4e4554")
    polygon(d,[(48,61),(55,55),(63,54),(70,57),(71,62),(65,66),
               (56,68),(49,66)],"#3c3746",CHITIN)
    polygon(d,[(50,62),(54,57),(61,55),(67,57),(68,61),(63,64),
               (55,66),(51,65)],"#b87b99","#6c4a69")
    polygon(d,[(53,61),(57,57),(62,57),(64,60),(60,63),(55,64)],"#eab4c1")
    ellipse(d,58,60,2,3,"#6b476c")
    d.point((57,58),fill="#fff4c4")
    stroke(d,[(49,61),(54,56),(62,53)],"#dbbd8e",2)
    for pts in [[(46,63),(49,71),(53,76),(52,81),(47,76),(43,70)],
                [(74,59),(80,59),(78,68),(69,77),(70,70),(74,65)]]:
        facet(d,pts,"#7f7867","#d2c39e","#4f5550")
    for x,y in [(64,68),(69,66),(73,63)]:
        ellipse(d,x,y,1,1,"#f2c2c8")


def pod(d):
    shadow(d,64,92,16,6)
    for sign in [-1,1]:
        polygon(d,[(64+sign*8,74),(64+sign*12,76),(64+sign*15,91),(64+sign*9,90)],
                "#8c7265",INK)
    plate(d,[(57,62),(64,57),(71,63),(73,78),(69,87),(63,91),(55,83),(54,73)],
          "#a4a798","#d7c7ab")
    plate(d,[(58,67),(63,63),(67,65),(67,76),(62,81),(57,77)],"#3d7884","#87c6c3")
    stroke(d,[(58,69),(64,66)],"#d6f2d4",2)
    for x,y in [(56,79),(69,78)]: rivet(d,x,y)
    stroke(d,[(58,83),(63,86),(69,81)],"#cca866",2)


def blaze(d):
    shadow(d,65,93,17,7)
    polygon(d,[(47,95),(43,86),(48,78),(48,66),(53,74),(59,65),(62,50),
               (71,61),(69,75),(76,68),(78,58),(85,71),(81,86),(76,95),(61,98)],
            "#af5239","#6b4834")
    polygon(d,[(50,94),(49,85),(55,76),(56,81),(65,69),(63,60),(69,66),
               (68,80),(75,75),(77,69),(78,78),(73,91),(65,96)],"#efa64e")
    polygon(d,[(56,94),(56,88),(63,82),(64,74),(68,80),(65,86),(72,83),
               (68,92),(63,95)],"#ffda7f")
    for x,y in [(55,61),(73,54),(78,46),(45,73)]:
        stroke(d,[(x,y),(x+1,y-3)],"#e9ac65",2)


def smoke(d):
    for x,y,rx,ry,col in [(66,87,19,7,"#536462"),(56,79,12,9,"#75837b"),
                          (67,74,14,11,"#83918b"),(64,65,11,9,"#93a29c"),
                          (74,59,12,10,"#a7b4ab"),(70,49,9,7,"#b3bcb0")]:
        tone=tuple(int(col[i:i+2],16) for i in (1,3,5))
        shape=[(x-rx,y+1),(x-rx+1,y-4),(x-rx//2,y-ry+2),(x-1,y-ry),
               (x+rx//2,y-ry+2),(x+rx-1,y-3),(x+rx,y+1),(x+rx//2,y+ry),
               (x-4,y+ry-1)]
        polygon(d,shape,(*tone,183))
        stroke(d,[(x-rx+2,y-2),(x-rx+4,y-ry+3),(x-2,y-ry+1)],(192,197,180,175),2)
    stroke(d,[(64,45),(61,41),(63,38),(68,36)],(173,184,168,110),2)


def wreck(d):
    shadow(d,63,92,26,7)
    box(d,-11,-10,18,17,0,4,("#867258","#665c50","#4f5050"))
    plate(d,[(44,87),(50,78),(62,77),(72,84),(69,91),(59,94),(47,91)],
          "#725844","#ad875c")
    polygon(d,[(46,86),(52,80),(60,80),(66,85),(59,89),(52,89)],"#556370",INK)
    stroke(d,[(48,85),(53,81),(58,81)],"#b58e56",2)
    for a in [[(54,85),(58,83),(61,84)],[(65,83),(68,77),(74,76),(77,72)]]:
        stroke(d,a,"#b1764c",2)
    gear(d,72,90,7)
    piston(d,(78,93),(86,88),4)
    for x,y in [(43,90),(54,95),(71,96),(82,83)]:
        polygon(d,[(x-3,y),(x-1,y-3),(x+3,y-2),(x+2,y+1)],"#90816a",INK)


def crack(d):
    lines=[[(40,95),(52,93),(56,89),(68,89),(74,82),(83,80)],
           [(60,89),(61,84),(54,81),(55,76)],[(69,88),(72,92),(82,94)]]
    for line in lines:
        stroke(d,[(x,y+1) for x,y in line],"#e5eee0",2)
        stroke(d,line,"#527f87",2)


def marker(d, index):
    diamond=[(64,66),(112,90),(64,114),(16,90)]
    white=(255,255,255,255)
    if index==24:
        polygon(d,diamond,white)
    elif index==25:
        stroke(d,diamond+[diamond[0]],white,3)
    elif index==26:
        polygon(d,[(36,95),(50,91),(46,88),(60,86),(65,80),(68,85),(86,82),
                   (79,88),(88,90),(69,93),(66,98),(60,93),(46,98),(49,94)],
                "#542f32","#663c31")
        stroke(d,[(39,95),(55,91),(54,89),(65,88),(78,84)],"#ff985e",2)
        stroke(d,[(70,89),(78,89),(85,90)],"#e36f4a",2)
        for x,y in [(48,84),(78,94),(68,79)]:
            polygon(d,[(x-3,y+1),(x-2,y-2),(x+2,y-1),(x+3,y+1)],"#b9a070","#614e42")
    elif index==27:
        for i,p in enumerate([(64,73),(98,90),(64,107),(30,90)]):
            x,y=p
            pts=[(-8,4),(0,0),(8,4)] if i==0 else (
                [(-8,-4),(0,0),(-8,4)] if i==1 else
                ([(-8,-4),(0,0),(8,-4)] if i==2 else [(8,-4),(0,0),(8,4)]))
            stroke(d,[(x+i,y+j) for i,j in pts],white,3)
    else:
        cx,cy=[(87,78),(87,102),(41,102),(41,78)][index-28]
        dx,dy=[(2,-1),(2,1),(-2,1),(-2,-1)][index-28]
        length=math.hypot(dx,dy)
        dx,dy=dx/length,dy/length
        def relative(along,across):
            return (round(cx+dx*along-dy*across), round(cy+dy*along+dx*across))
        polygon(d,[relative(8,0),relative(-1,6),relative(-1,2),relative(-8,2),
                   relative(-8,-2),relative(-1,-2),relative(-1,-6)],white)


def paint():
    tiles=[]
    calls=[lambda d:surface(d,"turf",0),lambda d:surface(d,"turf",1),
           lambda d:surface(d,"turf",2),water,
           lambda d:surface(d,"ice"),lambda d:(surface(d,"ice"),crack(d)),
           lambda d:surface(d,"chasm"),lambda d:surface(d,"sand"),
           forest, mountain,lambda d:mountain(d,True),lambda d:village(d,False),
           lambda d:village(d,True),pod,blaze,smoke,
           golem,tank,mortar,firefly,hornet,scorpion,psion,wreck]
    for index in range(32):
        tile=Image.new("RGBA",(128,128))
        draw=ImageDraw.Draw(tile)
        if index<len(calls): calls[index](draw)
        else: marker(draw,index)
        tiles.append(tile)
    return tiles


def contact_sheet(tiles,destination):
    from PIL import ImageFont
    names=("Meadow|Grass|Thicket|Water|Ice|Cracked ice|Chasm|Sand|Pines|Mountain|"
           "Damaged ridge|Homestead|Village|Time pod|Fire|Smoke|Siege golem|Steam tank|"
           "Mortar|Firefly|Hornet|Scorpion|Psion|Wreck|Highlight|Selection|Emergence|"
           "Threat focus|NE|SE|SW|NW").split("|")
    sheet=Image.new("RGBA",(8*128,4*134),"#18292c")
    d=ImageDraw.Draw(sheet)
    for i,tile in enumerate(tiles):
        x,y=(i%8)*128,(i//8)*134
        d.rectangle((x+1,y+2,x+125,y+129),fill="#26383a")
        if i in range(8,24) or i in range(26,32):
            sheet.alpha_composite(tiles[i%3],(x,y-3))
        sheet.alpha_composite(tile,(x,y-3))
        d.text((x+8,y+7),names[i],font=ImageFont.load_default(),fill="#d2c9ab")
    sheet.convert("RGB").save(destination)


def mini_board(tiles,overlays,destination):
    field=Image.new("RGBA",(880,540),"#192c31")
    board=["##...B~~","#...B~~~","..B...~~","....#.B.","...B....",".B..B...","...#..~~",".....~~~"]
    forest_cells={(1,2),(2,4),(6,3),(1,7),(3,1),(7,4),(5,7)}
    occupants={(4,4):16,(3,5):17,(5,5):18,(6,2):19,(2,1):20,(5,1):21,(4,0):22,(0,4):13}
    for diag in range(15):
        for y in range(8):
            x=diag-y
            if not 0<=x<=7: continue
            center=(440+(x-y)*48,115+(x+y)*24)
            origin=(center[0]-64,center[1]-90)
            c=board[y][x]
            local=3 if c=="~" else (x+2*y)%3
            field.alpha_composite(tiles[local],origin)
            if c=="~":
                for direction,(dx,dy) in enumerate([(0,-1),(1,0),(0,1),(-1,0)]):
                    nx,ny=x+dx,y+dy
                    if 0<=nx<8 and 0<=ny<8 and board[ny][nx]!="~":
                        field.alpha_composite(overlays[direction],origin)
            if c=="#": field.alpha_composite(tiles[9],origin)
            if c=="B": field.alpha_composite(tiles[11+(x+y)%2],origin)
            if c=="." and (x,y) in forest_cells: field.alpha_composite(tiles[8],origin)
            if (x,y) in occupants: field.alpha_composite(tiles[occupants[x,y]],origin)
    field.convert("RGB").save(destination)


def figure_sheet(tiles,overlays,destination):
    # Exact roster crop and a shoreline test at the standard in-game zoom.
    from PIL import ImageFont
    sheet = Image.new("RGBA",(880,472),"#1b2d32")
    d = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.truetype("segoeui.ttf",13)
    except OSError:
        font = ImageFont.truetype("DejaVuSans.ttf",13)
    labels = ["Осадный голем","Паровой танк","Мортирный расчёт","Огнеплюй","Крылатый силитид","Тенетник","Вестник роя"]
    for i,label in enumerate(labels):
        x,y=(i%4)*218+8,(i//4)*232+10
        d.rectangle((x,y,x+210,y+221),fill="#273a3b")
        portrait=tiles[i+16].crop((24,29,104,104)).resize((160,150),Image.Resampling.NEAREST)
        sheet.alpha_composite(portrait,(x+25,y+4))
        field=tiles[1].copy()
        field.alpha_composite(tiles[i+16])
        field=field.resize((96,96),Image.Resampling.NEAREST)
        sheet.alpha_composite(field,(x+6,y+121))
        d.text((x+93,y+196),label,font=font,fill="#e5d0a8")
    x,y=662,242
    d.rectangle((x,y,x+210,y+221),fill="#273a3b")
    example=Image.new("RGBA",(325,218))
    field=["tww","tww","ttt"]
    for diag in range(5):
        for b in range(3):
            a=diag-b
            if not 0<=a<3: continue
            tile=tiles[3] if field[b][a]=="w" else tiles[(a+b)%3]
            origin=(99+(a-b)*48,5+(a+b)*24)
            example.alpha_composite(tile,origin)
            if field[b][a]=="w":
                for direction,(da,db) in enumerate([(0,-1),(1,0),(0,1),(-1,0)]):
                    na,nb=a+da,b+db
                    if 0<=na<3 and 0<=nb<3 and field[nb][na]!="w":
                        example.alpha_composite(overlays[direction],origin)
    sheet.alpha_composite(example.crop((19,62,308,216)).resize((202,108),Image.Resampling.NEAREST),(x+5,y+45))
    d.text((x+31,y+196),"Пониженный уровень воды",font=font,fill="#e5d0a8")
    sheet.convert("RGB").save(destination)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--preview",type=Path,help="directory for PNG contact and board sheets")
    args=parser.parse_args()
    tiles=paint()
    atlas=Image.new("RGBA",(1024,512))
    for i,tile in enumerate(tiles):
        atlas.paste(tile,((i%8)*128,(i//8)*128))
    atlas.save(ART,compression=None)
    shores = shore_tiles()
    bank = Image.new("RGBA",(512,128))
    for i,tile in enumerate(shores): bank.paste(tile,(i*128,0))
    bank.save(ART.with_name("Shore.tga"),compression=None)
    if args.preview:
        args.preview.mkdir(parents=True,exist_ok=True)
        contact_sheet(tiles,args.preview/"iso-contact.png")
        mini_board(tiles,shores,args.preview/"iso-board.png")
        figure_sheet(tiles,shores,args.preview/"iso-foundry-and-shore.png")


if __name__=="__main__":
    main()
