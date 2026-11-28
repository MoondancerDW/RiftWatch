"""Compare three art choices on the same unmodified Lua-generated field."""
from argparse import ArgumentParser
from pathlib import Path
import os
import sys

from lupa.lua51 import LuaRuntime
from PIL import Image, ImageDraw, ImageFont

import render_preview

PROJECT=render_preview.PROJECT
sys.path.insert(0,str(PROJECT/"art-source"))
import pack_art


def find_village(mixed=False):
    vm=LuaRuntime(unpack_returned_tuples=True)
    vm.execute((PROJECT/"tests"/"frame_mock.lua").read_text(encoding="utf-8-sig"))
    for name in (PROJECT/"RiftWatch"/"RiftWatch.toc").read_text(encoding="utf-8-sig").splitlines():
        if name.endswith(".lua"):
            vm.execute((PROJECT/"RiftWatch"/name).read_text(encoding="utf-8-sig"))
    cell1,cell2,seed=vm.execute("""
        AddonLoaded()
        local mixed=...
        for seed=1,450 do
            local s=RiftWatch.New(seed,"defense")
            if mixed then
                local styles={}
                local mixedDistrict
                for pos,hp in pairs(s.buildings) do
                    local slot=RiftWatch.Iso.TerrainSprite(s,pos)
                    if hp==1 then styles[slot-112]=true
                    else
                        local front,back=math.floor((slot-115)/3),(slot-115)%3
                        styles[front],styles[back]=true,true
                        if front~=back then mixedDistrict=pos end
                    end
                end
                if styles[0] and styles[1] and styles[2] and mixedDistrict then
                    local placed=0
                    for p=41,64 do
                        if s.deploy[p] and not RiftWatch.UnitAt(s,p) and s.terrain[p]~="water" then
                            placed=placed+1
                            assert(RiftWatch.Deploy(s,placed,p))
                            if placed==3 then break end
                        end
                    end
                    assert(RiftWatch.ConfirmDeployment(s))
                    SlashCmdList.RIFTWATCH("")
                    return mixedDistrict,nil,seed
                end
            else
                for pos=19,47 do
                    local other=RiftWatch.Step(pos,2)
                    if other and s.buildings[pos]==1 and s.buildings[other]==2
                        and not RiftWatch.UnitAt(s,pos) and not RiftWatch.UnitAt(s,other) then
                        SlashCmdList.RIFTWATCH("")
                        return pos,other,seed
                    end
                end
            end
        end
        error("Cannot find an adjacent home and district")
    """,mixed)
    return vm,cell1,cell2,seed


def main(target):
    vm,first,second,seed=find_village()
    g=vm.globals()
    directory=PROJECT/"art-source"
    ground=Image.open(directory/"ground.png").convert("RGBA")
    native_atlas=render_preview.atlas
    base=pack_art.slot(ground,1,8)
    scale=2
    fontdir=Path(os.environ["WINDIR"])/"Fonts"
    title=ImageFont.truetype(str(fontdir/"segoeuib.ttf"),27)
    sub=ImageFont.truetype(str(fontdir/"segoeui.ttf"),18)
    top=ImageFont.truetype(str(fontdir/"segoeuib.ttf"),32)
    page=Image.new("RGB",(1256,545),"#12232a")
    d=ImageDraw.Draw(page)
    d.text((30,16),"Дома Альянса",font=top,fill="#efdfba")
    d.text((31,62),"Один дом и жилой квартал. Внизу — те же две соседние клетки в игре.",font=sub,fill="#a5bec2")
    d.line((30,99,1226,99),fill="#43585b")
    wx,wy,w,_=g.MockBounds(g.RiftWatch.Iso.scene,g.RiftWatchWindow)
    x1,y1=g.RiftWatch.Iso.Center(first)
    x2,y2=g.RiftWatch.Iso.Center(second)
    cx=round((wx+(x1+x2)/2*w/640)*scale);cy=round((wy+(y1+y2)/2*w/640-13)*scale)
    choices=[("goldshire","Коттедж Златоземья"),("lakeshire","Дом из Приозерья"),("westfall","Ферма Западного Края")]
    try:
        for index,(name,label) in enumerate(choices):
            x=25+index*411
            d.text((x+7,112),label,font=title,fill="#eed49e")
            house=pack_art.clean_subject(directory/(name+".png"))
            single=pack_art.fitted(house,(58,52),99,17)
            pair=pack_art.neighbourhood(house)
            # Both the large examples and actual grid use the shipped atlas cells.
            for offset,cluster in ((0,single),(192,pair)):
                displayed=base.copy();displayed.alpha_composite(cluster)
                cut=displayed.crop((15,41,114,122)).resize((183,150),Image.Resampling.NEAREST)
                page.paste(cut,(x+8+offset,161),cut)
            atlas=pack_art.summer_homes([house]*3)
            render_preview.atlas=lambda path: atlas if path.endswith("SummerHomes") else native_atlas(path)
            frame,_=render_preview.draw_frames(g.Frames,str(fontdir/"segoeui.ttf"),scale=2,bounds=g.MockBounds,preview=False)
            crop=frame.crop((cx-295,cy-135,cx+295,cy+136)).resize((392,180),Image.Resampling.LANCZOS)
            page.paste(crop,(x+5,327));d.rectangle((x+4,326,x+397,507),outline="#536768")
    finally:
        render_preview.atlas=native_atlas
    d.text((30,516),"«На подступах к Лесоречью»     ·     Код поля "+str(seed),font=sub,fill="#98afb0")
    target.parent.mkdir(parents=True,exist_ok=True)
    page.save(target)


def mixed_preview(target):
    vm,_,_,_=find_village(mixed=True)
    g=vm.globals()
    font=Path(os.environ["WINDIR"])/"Fonts"/"segoeui.ttf"
    field,_=render_preview.draw_frames(g.Frames,str(font),scale=2,bounds=g.MockBounds,preview=False)
    target.parent.mkdir(parents=True,exist_ok=True)
    field.resize((1255,795),Image.Resampling.LANCZOS).save(target)


if __name__=="__main__":
    cli=ArgumentParser(description=__doc__)
    cli.add_argument("path",type=Path)
    cli.add_argument("--mixed",action="store_true",help="render the addon's in-game distribution")
    args=cli.parse_args()
    (mixed_preview if args.mixed else main)(args.path)
