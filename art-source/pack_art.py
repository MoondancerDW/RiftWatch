"""Build the RiftWatch art atlases from the included PNG illustrations.

An optional input folder can override these defaults, and --output selects
where the TGA files are placed. The original plates are clipped from source pixels.
All on-board objects use the same 128px slot and (64,90) ground origin.
"""
import argparse
from math import sin
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, ImageOps

SOURCE=Path(__file__).resolve().parent
ROOT=SOURCE.parent
ART=ROOT/"RiftWatch"/"Art"
FILES={
    "mech":("assault-golem.png","b5e438de-c1ec-42b8-ae58-4cb741ee8904"),
    "tank":("steam-tank-options.png","1c43089d-5d06-43bf-913e-e6eba2cf03f8"),
    "bugs":("silithid-roster-sheet.png","4ce0624e-2eb0-400f-ba0c-7589a042faa3"),
    "props":("mission-objects.png","bb3af54d-0438-4422-a12a-bb253ddf58b7"),
    "engine_rear":("locomotive-rear.png","bdedf940-bae8-4ea6-9ae8-092318639acc"),
    "biomes":("settlements-and-terrain.png","c82bec9d-a0f5-47a4-9c47-2abd22352695"),
}
TILE=128
HOUSE_STYLES=("goldshire","lakeshire","westfall")


def blank():
    return Image.new("RGBA",(TILE,TILE))


def slot(img,i,columns=4):
    x,y=i%columns*TILE,i//columns*TILE
    return img.crop((x,y,x+TILE,y+TILE))


def put(atlas,i,tile):
    atlas.paste(tile,((i%4)*TILE,(i//4)*TILE))


def cropped(image):
    box=image.getchannel("A").getbbox()
    if box is None:
        raise ValueError("Expected visible artwork")
    return image.crop(box)


def fitted(image,wh,bottom=99,shadow=0):
    art=ImageOps.contain(image,wh,method=Image.Resampling.LANCZOS)
    out=blank()
    if shadow:
        draw=ImageDraw.Draw(out)
        draw.ellipse((64-shadow,90-shadow//4,64+shadow,91+shadow//4),fill=(25,35,39,70))
    out.alpha_composite(art,((128-art.width)//2,bottom-art.height))
    return out


def extract_roster(src,key,box,outline,grass_from):
    # Boundaries follow the visible feet and tracks where the original ground
    # plate meets them. Artwork within the silhouette keeps its source colours.
    image=src[key].crop(box).convert("RGBA")
    mask=Image.new("L",image.size)
    ImageDraw.Draw(mask).polygon([(x-box[0],y-box[1]) for x,y in outline],fill=255)
    alpha=mask.load()
    pixels=image.load()
    for y in range(image.height):
        for x in range(image.width):
            if not alpha[x,y]:
                continue
            r,g,b,_=pixels[x,y]
            background=(abs(r-28)<=9 and abs(g-43)<=10 and abs(b-46)<=10
                        and 4<=g-r<=23 and -1<=b-g<=12)
            grass=(y+box[1]>=grass_from and g>=r*.89 and b<g*.53 and g>28)
            if key=="bugs" and box[0]==505 and y+box[1]>=715:
                # The original spit pool is luminous lime. The dark olive
                # patch behind its legs belongs to the removable grass plate.
                grass=grass or (g<159 and r<158 and g>r*.8 and b<g*.61)
            if background or grass:
                alpha[x,y]=0
    image.putalpha(mask)
    return cropped(image)


def roster(src):
    # Pixel coordinates refer to the original, full-size approved sheets.
    specs=[
        ("mech",(190,22,1115,822),[(190,22),(1115,22),(1115,690),(945,690),
        (923,672),(886,670),(886,723),(916,762),(913,808),(886,818),(794,816),
        (740,794),(736,752),(747,716),(707,696),(688,678),(654,679),(657,738),
        (645,773),(607,788),(495,778),(468,767),(468,727),(503,687),(509,662),
        (462,657),(422,701),(317,707),(196,668)],646),
        ("tank",(685,22,1336,656),[(685,22),(1336,22),(1336,478),(1308,521),
        (1278,552),(1218,591),(1110,632),(1052,655),(1005,654),(970,635),
        (908,616),(846,600),(765,577),(726,558),(696,527),(690,503)],523),
        None,  # The unmanned mortar already has its own transparent source.
        ("bugs",(505,511,851,802),[(505,511),(851,511),(851,759),(817,760),
        (817,742),(794,737),(784,756),(773,766),(751,772),(748,793),
        (730,798),(719,785),(721,760),(697,753),(646,741),(633,755),
        (595,755),(592,784),(541,786),(516,778),(525,752),(523,730),(505,724)],855),
        ("bugs",(899,459,1290,754),[(899,459),(1290,459),(1290,706),(1138,722),
        (1095,748),(1080,751),(1076,747),(1095,726),(1043,712),(899,718)],900),
        ("bugs",(46,509,438,807),[(46,509),(438,509),(438,755),(418,753),(409,733),
        (391,727),(372,742),(371,769),(350,779),(350,751),(324,745),(295,752),
        (274,744),(241,756),(212,797),(189,800),(187,769),(147,762),(137,747),
        (96,743),(90,756),(46,762)],727),
        ("bugs",(1346,430,1706,769),[(1346,430),(1706,430),(1706,709),(1621,732),
        (1589,743),(1584,762),(1574,763),(1570,744),(1535,732),(1499,731),
        (1457,731),(1346,710)],743),
    ]
    subjects=[extract_roster(src,*s) if s else src["mortar-machine"] for s in specs]
    atlas=Image.new("RGBA",(512,512))
    dims=[(103,99),(63,53),(42,35),(78,61),(86,63),(81,63),(75,68)]
    # Portraits crop heads, armour and weapons directly from the same pixels.
    faces=[(.22,.18,.86,.81),(.04,.19,.90,.91),(.15,.15,.94,.92),
           (.01,.22,.83,.96),(.23,.18,.88,.83),(.13,.12,.92,.88),(.24,.18,.78,.74)]
    for i,img in enumerate(subjects):
        shadow=(29,18,13,23,23,23,23)[i]
        put(atlas,i,fitted(img,dims[i],86 if i in (4,6) else 99,shadow))
        x1,y1,x2,y2=faces[i]
        face=cropped(img.crop((int(img.width*x1),int(img.height*y1),
                               int(img.width*x2),int(img.height*y2))))
        portrait=blank()
        portrait.alpha_composite(ImageOps.fit(face,(116,114),method=Image.Resampling.LANCZOS),(6,7))
        put(atlas,i+8,portrait)
    return atlas


def sheet_subjects(sheet):
    # The approved transparent sheets are laid out in four columns and two rows.
    result=[]
    for i in range(8):
        x,y=i%4,i//4
        item=sheet.crop((round(x*sheet.width/4),round(y*sheet.height/2),
                         round((x+1)*sheet.width/4),round((y+1)*sheet.height/2)))
        # Generated PNGs carry extremely faint matte at some tile edges.
        a=item.getchannel("A")
        box=a.point(lambda v:255 if v>=95 else 0).getbbox()
        result.append(item.crop(box))
    return result


def rail(upcoming=False):
    out=blank()
    d=ImageDraw.Draw(out)
    def pt(a,b): return (round(64+a-b),round(90+(a+b)/2))
    for a in (-21,-13,-5,3,11,19):
        corners=[pt(a,-14),pt(a+4,-14),pt(a+4,14),pt(a,14)]
        d.polygon(corners,fill="#ad8054" if upcoming else "#72523c",outline="#48392e")
        d.line([pt(a+1,-13),pt(a+1,13)],fill="#a27e51")
    for b in (-10,10):
        d.line([pt(-24,b),pt(24,b)],fill="#343c41",width=4)
        d.line([pt(-24,b-1),pt(24,b-1)],fill="#ffe18a" if upcoming else "#bbc7b7",width=2)
    return out


def fieldwork(sheet,rear,shores):
    engine,wagon,rocket,reserve,mortar,mine,sluice,rip=sheet_subjects(sheet)
    atlas=Image.new("RGBA",(512,512))
    entries=[(rip,(72,34),105),(rocket,(55,71),99),(reserve,(74,58),98),
             (mortar,(70,57),98),(mine,(53,32),99),(sluice,(75,55),99),
             (ImageOps.mirror(engine),(75,63),100),(cropped(rear),(76,68),100),
             (ImageOps.mirror(wagon),(68,48),100),(ImageOps.mirror(wagon),(68,48),100)]
    for i,(img,size,base) in enumerate(entries):
        # The fissure is a horizontal scar in the ground, not an upright prop.
        if i==0: img=img.resize(size,Image.Resampling.LANCZOS)
        put(atlas,i,fitted(img,size,base,0 if i==0 else 20))
    put(atlas,10,rail())
    put(atlas,11,rail(upcoming=True))
    for i in range(4):
        edge=slot(shores,i)
        cold=ImageOps.colorize(edge.convert("L"),"#24495c","#e9eff1").convert("RGBA")
        cold.putalpha(edge.getchannel("A"))
        put(atlas,12+i,cold)
    return atlas


def frost_ground(tile,index):
    out=tile.copy()
    pix=out.load()
    for y in range(128):
        for x in range(128):
            r,g,b,a=pix[x,y]
            if not a: continue
            # Keep the exact 2:1 top and exposed bank depth of the summer tile.
            top=abs(x-64)/48+abs(y-90)/24<=1.015
            if index==3:
                light=(r*.2+g*.6+b*.2)/255
                rgb=(41+light*115,102+light*131,130+light*137)
            elif index in (4,5,6): continue
            elif top:
                tone=max(0,min(1,(g-62)/104))
                rgb=(143+tone*83,173+tone*69,190+tone*59)
                if index==7: rgb=(121+tone*89,133+tone*72,141+tone*77)
            else:
                tone=(r*.24+g*.55+b*.21)/255
                rgb=(40+tone*115,54+tone*123,67+tone*130)
            pix[x,y]=tuple(max(0,min(255,round(c))) for c in rgb)+(a,)
    if index in (0,1,2):
        d=ImageDraw.Draw(out); rng=random.Random(573+index)
        for i in range(12):
            a,b=rng.randint(-17,17),rng.randint(-17,17)
            x,y=64+a-b,90+(a+b)//2
            w=rng.randint(2,6)
            d.line([(x-w,y),(x-1,y-1),(x+2,y-1)],fill="#dce7e9")
        for i in range(2):
            a,b=rng.randint(-15,15),rng.randint(-15,15); x,y=64+a-b,90+(a+b)//2
            d.polygon([(x-5,y+1),(x-2,y-2),(x+3,y-2),(x+6,y),(x+3,y+1)],
                      fill="#a8b7ae")
            d.line([(x-2,y),(x-3,y-3),(x,y),(x+1,y-2)],fill="#7d9284")
    return out


def dam_sections(gate,damaged):
    art=ImageOps.contain(gate,(120,88),Image.Resampling.LANCZOS)
    if damaged:
        # Fractures cross both courses of the stone gate.
        silhouette=art.getchannel("A")
        d=ImageDraw.Draw(art)
        for path in [[(34,29),(39,34),(37,38),(44,43),(42,47),(48,53)],
                     [(76,43),(72,48),(76,52),(71,55),(75,62)]]:
            d.line([(x+1,y) for x,y in path],fill="#afb6c3",width=2)
            d.line(path,fill="#292b37",width=2)
        d.line([(50,60),(58,62),(60,67)],fill="#3a3030")
        art.putalpha(silhouette)
    # In this two-tile canvas the water centers are (64,90) and (112,114).
    # Scale along the water perspective so both towers stay inside the channel.
    width,height=0.68,0.70
    x,y=48,73
    shear=(width-height)/2
    stage=art.transform((176,152),Image.Transform.AFFINE,
        (1/width,0,-x/width,-shear/(width*height),1/height,(shear*x/width-y)/height),
        Image.Resampling.BICUBIC)
    pixels=stage.load()
    for x in range(47,128):
        waterline=round(x/2+66+sin(x/4))
        for y in range(waterline,136):
            r,g,b,a=pixels[x,y]
            if a:
                depth=y-waterline
                blend=min(.83,.37+depth*.13)
                shade=(46,104,130) if depth else (95,156,172)
                pixels[x,y]=tuple(round(value+(water-value)*blend)
                    for value,water in zip((r,g,b),shade))+(round(a*max(.30,1-depth*.12)),)
    foam=ImageDraw.Draw(stage)
    foam.line([(53,95),(57,97),(62,99),(65,99)],fill=(99,165,182,176))
    foam.line([(109,124),(114,126),(118,128),(123,128)],fill=(99,165,182,176))
    # The second isometric tile is offset by (+48,+24) relative to the first.
    # The two masks form a single image with no shared or missing pixels.
    left=stage.crop((0,0,128,128))
    ImageDraw.Draw(left).rectangle((88,0,127,127),fill=(0,0,0,0))
    right=stage.crop((48,24,176,152))
    ImageDraw.Draw(right).rectangle((0,0,39,127),fill=(0,0,0,0))
    return left,right


def grassy_foot(tile):
    pixels=tile.load()
    for x in range(21,107):
        edge=78+round(3*sin(x*.13)+2*sin(x*.41))
        for y in range(edge,102):
            r,g,b,a=pixels[x,y]
            if a<120:
                continue
            light=(2*r+3*g+b)//6
            meadow=(43+light//2,57+light*3//5,24+light//4)
            blend=min(1,(y-edge+1)/4)
            pixels[x,y]=tuple(round(value+(green-value)*blend)
                for value,green in zip((r,g,b),meadow))+(a,)
    return tile


def terrain(biomes,ground,gate):
    snowhouse,snowvillage,pines,peak,house,village,forest,mountain=sheet_subjects(biomes)
    winter=Image.new("RGBA",(512,512))
    summer=Image.new("RGBA",(512,512))
    for i in range(8):
        put(winter,i,frost_ground(slot(ground,i,8),i))
    for damaged in (False,True):
        for side,part in enumerate(dam_sections(gate,damaged)):
            put(summer,2*int(damaged)+side,part)
    for atlas,objs in ((winter,(pines,peak,snowhouse,snowvillage)),(summer,(forest,mountain,house,village))):
        trees,rock,home,town=objs
        cracked=rock.crop((0,int(rock.height*.29),rock.width,rock.height))
        # A broken summit has a jagged contour rather than a straight cutoff.
        cut=ImageDraw.Draw(cracked)
        cut.polygon([(0,0),(cracked.width,0),(cracked.width,cracked.height*.13),
                     (cracked.width*.71,cracked.height*.06),(cracked.width*.61,cracked.height*.21),
                     (cracked.width*.49,0),(cracked.width*.39,cracked.height*.04),(0,cracked.height*.2)],fill=(0,0,0,0))
        for i,img,size,base in [(8,trees,(73,66),99),(9,rock,(78,66),101),
                                (10,cracked,(78,49),101),(11,home,(56,53),99),(12,town,(76,62),101)]:
            tile=fitted(img,size,base,23)
            put(atlas,i,grassy_foot(tile) if atlas is summer and i in (9,10) else tile)
    return winter,summer


def clean_subject(path):
    with Image.open(path) as source:
        image=source.convert("RGBA")
    mask=image.getchannel("A")
    box=mask.point(lambda a: 255 if a>=70 else 0).getbbox()
    if not box: raise ValueError("Empty subject: "+str(path))
    return image.crop(box)


def neighbourhood(home,neighbor=None):
    town=blank()
    # Set the foundations along the board's downhill diagonal, leaving a
    # margin on both sides of the diamond. Roofs and chimneys rise above it.
    for building,x,y,limit in ((neighbor or home,47,92,(38,39)),(home,80,102,(43,44))):
        art=ImageOps.contain(building,limit,Image.Resampling.LANCZOS)
        town.alpha_composite(art,(x-art.width//2,y-art.height))
    return town


def summer_homes(homes):
    atlas=Image.new("RGBA",(512,512))
    for i,home in enumerate(homes):
        put(atlas,i,fitted(home,(58,52),99,17))
        for j,neighbor in enumerate(homes):
            put(atlas,3+3*i+j,neighbourhood(home,neighbor))
    return atlas


def channel_bed(ground,variant):
    # The original grass flood_0 tile resembles pale damp soil with very
    # narrow disconnected blue-grey channels running inside the surface.
    tile=ground.copy()
    px=tile.load()
    for y in range(65,115):
        for x in range(15,114):
            r,g,b,a=px[x,y]
            if a and abs(x-64)/48+abs(y-90)/24<=.99:
                n=(r+2*g+b)/4
                px[x,y]=(int(93+n*.56),int(86+n*.58),int(63+n*.62),a)
    d=ImageDraw.Draw(tile)
    rng=random.Random(578+variant)
    for a,b in [(-8,-9),(6,-9),(-10,7),(7,10),(0,0)]:
        u=64+a-b+rng.randint(-4,4);v=90+(a+b)//2+rng.randint(-2,2)
        length=rng.randint(6,12)
        path=[(u-length,v+1),(u-length+3,v+2),(u-3,v),(u,v),(u+3,v-2)]
        d.line(path,fill="#819993")
        d.line(path[1:3],fill="#98aaa0")
    return tile


def rocket_parts(sheet):
    # Split the very same source pixels as Fieldwork[1]. The boundary follows
    # the bottom edge of both fins where they overlap the mount.
    w,h=sheet.size
    cell=sheet.crop((round(w/2),0,round(3*w/4),round(h/2)))
    box=cell.getchannel("A").point(lambda a:255 if a>=95 else 0).getbbox()
    mask=Image.new("L",cell.size)
    boundary=[(0,0),(1,0),(1,.70),(.68,.70),(.638,.725),(.597,.68),
              (.563,.58),(.534,.592),(.482,.603),(.445,.594),(.405,.57),
              (.364,.55),(.32,.598),(0,.625)]
    ImageDraw.Draw(mask).polygon([(round(x*cell.width),round(y*cell.height)) for x,y in boundary],fill=255)
    body=Image.new("RGBA",cell.size);body.paste(cell,mask=mask)
    base=Image.new("RGBA",cell.size);base.paste(cell,mask=ImageOps.invert(mask))
    mount=fitted(base.crop(box),(55,71),99,20)
    projectile=fitted(body.crop(box),(55,71),99)
    # Brass on the rear ring, a dark round socket where the missile was.
    d=ImageDraw.Draw(mount)
    d.ellipse((59,73,72,80),fill="#444454",outline="#322a36")
    d.arc((59,73,72,79),190,355,fill="#d9a84e",width=2)
    d.ellipse((63,75,69,78),fill="#201e28")
    return mount,projectile


def landed_shard(shard, depth):
    # The lower third of the descending shard passes through a fixed soil line.
    plane=94
    frame=blank()
    draw=ImageDraw.Draw(frame)
    if depth:
        draw.ellipse((52,plane-3,76,plane+3),fill=(28,47,54,130))
        cracks=[[(63,94),(55,95),(51,92),(44,94),(39,92)],
                [(57,94),(54,90),(50,89)],[(66,94),(72,90),(77,91),(83,88)],
                [(65,95),(68,100),(74,100),(78,104)],
                [(62,95),(57,100),(54,100),(50,104)]]
        for path in cracks:
            points=path[:min(len(path),2+int(depth*len(path)))]
            draw.line(points,fill=(20,52,67,int(200*depth)),width=3)
            draw.line(points,fill=(94,206,242,int(245*depth)),width=1)
    visible=shard.height-round(shard.height*depth/3)
    frame.alpha_composite(shard.crop((0,0,shard.width,visible)),
                          ((128-shard.width)//2,plane-visible))
    return frame


def expedition(src,ground):
    atlas=Image.new("RGBA",(512,512))
    shard=ImageOps.contain(src["sky-shard"],(35,44),Image.Resampling.LANCZOS)
    put(atlas,0,landed_shard(shard,1))
    for step in range(8):
        put(atlas,8+step,landed_shard(shard,step/7))
    flame=src["fire"]
    put(atlas,1,fitted(flame,(64,62),101))
    wrap=blank()
    for x,y,lim,im in [(28,99,(34,46),flame),(67,90,(24,30),ImageOps.mirror(flame))]:
        art=ImageOps.contain(im,lim,Image.Resampling.LANCZOS)
        wrap.alpha_composite(art,(x,y-art.height))
    put(atlas,2,wrap)
    base,body=rocket_parts(src["props"])
    put(atlas,3,base);put(atlas,4,body)
    for i in range(3):
        put(atlas,5+i,channel_bed(slot(ground,i,8),i))
    return atlas


def preview(atlases,path,summer):
    try:
        font=ImageFont.truetype("segoeui.ttf",17)
        heading=ImageFont.truetype("segoeuib.ttf",22)
    except OSError:
        font=ImageFont.truetype("DejaVuSans.ttf",17)
        heading=ImageFont.truetype("DejaVuSans-Bold.ttf",22)
    page=Image.new("RGBA",(1280,1008),"#192b2f")
    d=ImageDraw.Draw(page)
    field=atlases["Fieldwork"]
    frost=atlases["Winter"]
    wood=atlases["Woodland"]
    homes=atlases["SummerHomes"]
    grass=slot(summer,1,8)
    snow=slot(frost,1)
    rails=slot(field,10)
    track=grass.copy();track.alpha_composite(rails)
    def prop(name,ground,atlas,i):
        item=ground.copy();item.alpha_composite(slot(atlas,i))
        return name,item
    groups=[
        ("Путь через рудник",[
            prop("Паровоз на восток",track,field,6),prop("Паровоз на запад",track,field,7),
            prop("Рудный вагон",track,field,8),("Узкоколейка",track),prop("Подкоп роя",grass,field,0)]),
        ("Объекты миссий",[
            prop("Сигнальная ракета",snow,field,1),prop("Резервный танк",snow,field,2),
            prop("Опытная мортира",grass,field,3),prop("Взрывная руна",snow,field,4),
            ("Плотина",joined_gate(slot(summer,3,8),wood))]),
        ("Лесной край",[
            prop("Дом",grass,homes,0),prop("Жилой квартал",grass,homes,4),prop("Роща",grass,wood,8),
            prop("Скала",grass,wood,9),("Река",slot(summer,3,8))]),
        ("Зимнее нагорье",[
            prop("Дворфийский дом",snow,frost,11),prop("Жилой квартал",snow,frost,12),
            prop("Ельник",snow,frost,8),prop("Заснеженная скала",snow,frost,9),("Холодная река",slot(frost,3))])]
    for row,(title,items) in enumerate(groups):
        y=10+row*250
        d.text((22,y),title,fill="#edcea0",font=heading)
        d.line((22,y+34,1258,y+34),fill="#45574e")
        for col,(name,item) in enumerate(items):
            x=col*251+131
            tile=item.crop((12,24,116,128)).resize((174,174),Image.Resampling.NEAREST)
            page.alpha_composite(tile,(x-tile.width//2,y+37))
            d.text((x,y+225),name,fill="#e8e9d9",font=font,anchor="mm")
    path.parent.mkdir(parents=True,exist_ok=True)
    page.convert("RGB").save(path)


def joined_gate(floor,wood):
    scene=Image.new("RGBA",(176,152))
    scene.alpha_composite(floor);scene.alpha_composite(floor,(48,24))
    scene.alpha_composite(slot(wood,0));scene.alpha_composite(slot(wood,1),(48,24))
    cut=cropped(scene)
    out=blank()
    scaled=ImageOps.contain(cut,(102,89),method=Image.Resampling.NEAREST)
    out.alpha_composite(scaled,((128-scaled.width)//2,126-scaled.height))
    return out


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source",type=Path,nargs="?",default=SOURCE)
    parser.add_argument("--output",type=Path,default=ART,help="destination folder for TGA textures")
    parser.add_argument("--preview",type=Path)
    args=parser.parse_args()
    src={}
    for key,(filename,uid) in FILES.items():
        path=args.source/filename
        if not path.exists():
            path=args.source/("exec-"+uid+".png")
        with Image.open(path) as image:
            src[key]=image.convert("RGBA")
    def base_image(name):
        path=args.source/name
        with Image.open(path if path.exists() else SOURCE/name) as image:
            return image.convert("RGBA")
    ground,shores=base_image("ground.png"),base_image("shores.png")
    for name in ("mortar-machine","goldshire","lakeshire","westfall","dam-diagonal","snow-cottage","sky-shard","fire"):
        src[name]=clean_subject(args.source/(name+".png"))
    winter,summer=terrain(src["biomes"],ground,src["dam-diagonal"])
    for plate,home in ((summer,src["goldshire"]),(winter,src["snow-cottage"])):
        put(plate,11,fitted(home,(58,52),99,17))
        put(plate,12,neighbourhood(home))
    atlases={"Units":roster(src),"Fieldwork":fieldwork(src["props"],src["engine_rear"],shores),
             "Winter":winter,"Woodland":summer,"Expedition":expedition(src,ground),
             "SummerHomes":summer_homes([src[name] for name in HOUSE_STYLES])}
    args.output.mkdir(parents=True,exist_ok=True)
    for name,atlas in atlases.items():
        atlas.save(args.output/(name+".tga"),compression=None)
    if args.preview: preview(atlases,args.preview,ground)

if __name__=="__main__":
    main()
