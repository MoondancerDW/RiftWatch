"""Windows desktop playtest for the addon's own Lua UI and battle engine."""

from argparse import ArgumentParser
import os
from pathlib import Path
from time import perf_counter
from types import SimpleNamespace
import tkinter as tk

from PIL import ImageTk
os.environ.setdefault("PYGAME_HIDE_SUPPORT_PROMPT", "1")
from pygame import error as MixerError, mixer

from offline_runtime import ADDON, PROJECT, load_addon, resolve_sound
from render_preview import draw_frames


FONT = str(Path(os.environ["WINDIR"]) / "Fonts" / "segoeui.ttf") if "WINDIR" in os.environ else "DejaVuSans.ttf"
BUTTONS = {1: "LeftButton", 2: "MiddleButton", 3: "RightButton"}


class DesktopAudio:
    def __init__(self):
        mixer.set_num_channels(16)
        self.sounds = {path: mixer.Sound(file=str(path)) for path in (ADDON / "Sound").glob("*.ogg")}
        self.handles = {}
        self.serial = 0

    def play(self, path, channel):
        sound = self.sounds[resolve_sound(path, channel)]
        voice = mixer.find_channel(True)
        voice.play(sound)
        self.serial += 1
        self.handles[voice.id] = self.serial
        return True, self.serial

    def stop(self, handle, fade_ms=0):
        # A finished voice may have been reused before Lua releases its old handle.
        for slot, current in self.handles.items():
            if current == handle:
                voice = mixer.Channel(slot)
                if fade_ms:
                    voice.fadeout(round(fade_ms))
                else:
                    voice.stop()
                del self.handles[slot]
                return


class Playtest:
    def __init__(self, root, audio, audio_error=None):
        self.root = root
        root.title("Дозор Разлома · офлайн-проверка")
        self.audio = audio
        self.lua = load_addon(audio.play if audio else None, audio.stop if audio else None, perf_counter)
        self.g = self.lua.globals()
        if audio_error:
            self.g.RiftWatch.Audio.SetEnabled(False)
        self.g.SlashCmdList.RIFTWATCH("")
        self.window = self.g.RiftWatchWindow
        self.width, self.height = round(self.window.w), round(self.window.h)
        self.canvas = tk.Canvas(root, width=self.width, height=self.height, bd=0, highlightthickness=0, background="#101719")
        self.canvas.pack(fill=tk.BOTH, expand=True)
        self.surface = self.canvas.create_image(0, 0, anchor=tk.NW)
        self.canvas.bind("<Motion>", self.move)
        self.canvas.bind("<Leave>", self.leave)
        self.canvas.bind("<MouseWheel>", self.wheel)
        for number in BUTTONS:
            self.canvas.bind(f"<ButtonPress-{number}>", self.press)
            self.canvas.bind(f"<ButtonRelease-{number}>", self.release)
        root.bind("<KeyPress>", self.key)
        self.cursor = (0, 0)
        self.grabbed = None
        self.focus = None
        self.clock = perf_counter()
        self.requested = True
        help_text = "F2 — выбор карты     Esc — закрыть диалог"
        if audio_error:
            help_text = f"Звук недоступен ({audio_error})     •     {help_text}"
        tk.Label(root, text=help_text,
                 background="#132022", foreground="#c6d7d2", pady=6).pack(fill=tk.X)
        root.minsize(min(760,self.width),min(520,self.height))

    def geometry(self):
        factor = max(0.1,min(self.canvas.winfo_width()/self.width,self.canvas.winfo_height()/self.height))
        return factor,(self.canvas.winfo_width()-self.width*factor)/2,(self.canvas.winfo_height()-self.height*factor)/2

    def dispatch(self, event):
        factor, left, top = self.geometry()
        self.cursor = (event.x,event.y)
        x, y = (event.x-left)/factor, (event.y-top)/factor
        candidates = []
        wnd = self.window.index
        for _, frame in self.g.Frames.items():
            scripts = frame.scripts
            interactive = frame.mouseEnabled or scripts.OnClick or scripts.OnMouseWheel or frame.kind=="EditBox"
            if not interactive:
                continue
            if frame.enabled is False and not (frame.motionWhileDisabled or frame.motionScriptsWhileDisabled or frame.allowMotionWhileDisabled):
                continue
            parent = frame
            while parent and parent.shown:
                if parent.index == frame.index or parent.clips or parent.clipsChildren:
                    fx,fy,w,h = self.g.MockBounds(parent,self.window)
                    if not (fx <= x < fx+w and fy <= y < fy+h):
                        break
                if parent.index == wnd:
                    candidates.append((frame.GetFrameLevel(frame),frame.index,frame))
                    break
                parent = parent.parent
        under = max(candidates,default=(0,0,self.window))[-1]
        self.g.MockCursorAt(self.window,x,y,under)
        self.requested = True
        return under

    def move(self,event):
        self.dispatch(event)

    def leave(self,_event):
        self.g.MockResetPointer()
        self.requested = True

    def wheel(self,event):
        frame = self.dispatch(event)
        if frame.scripts.OnMouseWheel:
            frame.scripts.OnMouseWheel(frame,1 if event.delta>0 else -1)

    def press(self,event):
        frame = self.dispatch(event)
        self.grabbed = frame
        if self.focus and self.focus.index != frame.index:
            self.focus.ClearFocus(self.focus)
        self.focus = frame if frame.kind == "EditBox" else None
        if self.focus:
            frame.SetFocus(frame)
        if frame.scripts.OnMouseDown:
            frame.scripts.OnMouseDown(frame,BUTTONS[event.num])
        self.canvas.focus_set()

    def release(self,event):
        frame = self.dispatch(event)
        start,self.grabbed = self.grabbed,None
        if start and start.scripts.OnMouseUp:
            start.scripts.OnMouseUp(start,BUTTONS[event.num])
        if start and start.index==frame.index and frame.scripts.OnClick and frame.enabled:
            frame.scripts.OnClick(frame,BUTTONS[event.num])
        if not self.window.shown:
            self.g.SlashCmdList.RIFTWATCH("")

    def key(self,event):
        frame = self.focus
        copy = self.g.RiftWatchSeedCopy
        if copy and copy.focus:
            frame = copy
        if event.keysym=="F2":
            self.g.SlashCmdList.RIFTWATCH("new")
        elif frame and frame.focus:
            if frame==self.g.RiftWatchSeedCopy and event.keysym.lower()=="c" and getattr(event,"state",0)&4:
                self.root.clipboard_clear()
                self.root.clipboard_append(frame.GetText(frame))
            elif event.keysym in ("Return","Escape"):
                callback = frame.scripts.OnEnterPressed if event.keysym=="Return" else frame.scripts.OnEscapePressed
                if callback:
                    callback(frame)
            elif frame.scripts.OnTextChanged:
                current=frame.GetText(frame)
                if event.keysym=="BackSpace":
                    updated=current[:-1]
                elif event.keysym.lower()=="v" and getattr(event,"state",0)&4:
                    try:
                        updated=current+self.root.clipboard_get()
                    except tk.TclError:
                        updated=current
                elif event.char and event.char.isprintable():
                    updated=current+event.char
                else:
                    updated=current
                if updated[:15]!=current:
                    frame.SetText(frame,updated[:15])
                    frame.scripts.OnTextChanged(frame,True)
        elif event.keysym=="Escape":
            # Escape toggles the addon window and dismisses its dialogue.
            self.g.SlashCmdList.RIFTWATCH("")
            self.g.SlashCmdList.RIFTWATCH("")
        self.requested = True

    def draw(self):
        image,_ = draw_frames(self.g.Frames,FONT,scale=1,bounds=self.g.MockBounds,preview=False)
        factor,left,top = self.geometry()
        if abs(factor-1)>.001:
            from PIL import Image
            image = image.resize((round(self.width*factor),round(self.height*factor)),Image.Resampling.BILINEAR)
        self.picture = ImageTk.PhotoImage(image)
        self.canvas.itemconfigure(self.surface,image=self.picture)
        self.canvas.coords(self.surface,left,top)
        self.canvas.delete("tooltip")
        tip = self.g.GameTooltip
        if tip.shown and tip.lines and len(tip.lines)>0:
            lines = "\n".join(str(tip.lines[i][1]) for i in range(1,len(tip.lines)+1))
            x,y = self.cursor
            text = self.canvas.create_text(min(x+16,max(8,self.canvas.winfo_width()-350)),
                                           min(y+18,max(8,self.canvas.winfo_height()-146)),
                                           anchor=tk.NW,text=lines,width=330,fill="#f4ebd1",
                                           font=("Segoe UI",10),tags="tooltip")
            a,b,c,d=self.canvas.bbox(text)
            back=self.canvas.create_rectangle(a-6,b-5,c+6,d+5,fill="#172224",outline="#88816a",tags="tooltip")
            self.canvas.tag_lower(back,text)

    def update(self):
        now=perf_counter()
        ticking = any(frame.shown and frame.scripts.OnUpdate
                      for _,frame in self.g.Frames.items())
        if ticking:
            self.g.MockTick(min(now-self.clock,.13))
        self.clock=now
        if self.requested or ticking:
            self.draw()
            self.requested=False
        self.root.after(45,self.update)

    def smoke_test(self, preview_dir=None, all_maps=False):
        def visible(f):
            return f.shown and (not f.parent or visible(f.parent))

        def pointer_args(x,y):
            scale,left,top=self.geometry()
            return {"x":round(left+x*scale), "y":round(top+y*scale)}

        def click_at(x,y):
            at=pointer_args(x,y)
            self.canvas.event_generate("<ButtonPress-1>",**at)
            self.canvas.event_generate("<ButtonRelease-1>",**at)
            self.root.update()

        def button_center(name,roster=False):
            candidates = []
            for _, f in self.g.Frames.items():
                label = f.title if roster else f.caption
                if label and label.text and label.text.startswith(name) and f.enabled and visible(f):
                    candidates.append(f)
            f=max(candidates,key=lambda button:button.GetFrameLevel(button))
            x,y,w,h = self.g.MockBounds(f,self.window)
            return x+w/2,y+h/2

        def press_caption(name,roster=False):
            click_at(*button_center(name,roster))

        def settle():
            for _ in range(240):
                self.g.MockTick(.1)

        def capture(name):
            if preview_dir:
                image, _ = draw_frames(self.g.Frames,FONT,bounds=self.g.MockBounds)
                image.save(preview_dir / name)

        def verify_score(state):
            score=self.g.RiftWatch.Score(state)
            report=self.g.RiftWatchBattleReport
            assert report.shown and report.grade.text==score.grade
            assert report.total.text==f"{score.total} / {score.maxTotal}"
            for i,row in score.rows.items():
                assert report.rows[i].points.text==f"{row.points} / {row.max}"
            return score

        def start(name, seed, difficulty="normal", balance_version=1):
            press_caption(name)
            press_caption(self.g.RiftWatch.Difficulty(difficulty).name)
            field = next(f for _,f in self.g.Frames.items() if f.kind=="EditBox" and visible(f))
            x,y,w,h=self.g.MockBounds(field,self.window)
            click_at(x+w/2,y+h/2)
            for _ in field.GetText(field):
                self.key(SimpleNamespace(keysym="BackSpace",char=""))
            for digit in str(seed):
                self.key(SimpleNamespace(keysym=digit,char=digit))
            # Version the recorded fixtures independently of the playable simulator.
            game = self.g.RiftWatch
            start_battle = game.New
            with_balance = self.lua.eval(
                "function(start, version) return function(seed, map, mode) "
                "return start(seed, map, mode, version, version) end end"
            )
            game.New = with_balance(start_battle, balance_version)
            try:
                press_caption("Высадиться")
            finally:
                game.New = start_battle
            s=game.state
            assert s.phase=="deploy" and s.seed==seed and s.difficulty==difficulty and s.balanceVersion==balance_version
            return s

        routes = self.lua.execute((PROJECT / "tests/player_routes.lua").read_text(encoding="utf-8-sig"))
        first=routes[1]
        s=start("На подступах к Лесоречью",first[2])
        assert s.phase=="deploy" and s.scenarioId==first[1]=="defense"
        iso = self.g.RiftWatch.Iso
        default = self.g.MockBounds(iso.scene,self.window)
        press_caption("+")
        enlarged = self.g.MockBounds(iso.scene,self.window)
        assert enlarged[2] > default[2]
        x,y = button_center("Сдвиг")
        self.canvas.event_generate("<ButtonPress-1>",**pointer_args(x,y))
        self.canvas.event_generate("<Motion>",**pointer_args(x-84,y+45))
        self.g.MockTick(.03)
        self.canvas.event_generate("<ButtonRelease-1>",**pointer_args(x-84,y+45))
        displaced = self.g.MockBounds(iso.scene,self.window)
        assert displaced[:2] != enlarged[:2] and displaced[2] == enlarged[2]
        assert all(s.units[unit].pos is None for unit in range(1,4))
        press_caption("Сброс")
        assert self.g.MockBounds(iso.scene,self.window) == default

        def tile(p):
            x,y,w,_=self.g.MockBounds(iso.scene,self.window)
            cx,cy=iso.Center(p)
            click_at(x+cx*w/640,y+cy*w/640)

        for unit in range(1,4):
            p=first[3][unit]
            tile(p)
            assert s.units[unit].pos==p
        press_caption("Начать бой")
        # Camera gestures remain available while the engine replays the opening enemy actions.
        assert iso.ordersLocked
        self.canvas.event_generate("<ButtonPress-3>",**pointer_args(330,330))
        self.canvas.event_generate("<Motion>",**pointer_args(362,350))
        self.g.MockTick(.03)
        self.canvas.event_generate("<ButtonRelease-3>",**pointer_args(362,350))
        assert self.g.MockBounds(iso.scene,self.window)[:2] != default[:2]
        assert iso.ordersLocked and not s.units[1].acted
        press_caption("Сброс")
        settle()
        # Check the production UI mute button against actual mixer voices.
        press_caption("Звук: вкл.")
        serial = self.audio.serial
        self.g.RiftWatch.Audio.Result("won")
        assert self.audio.serial == serial
        press_caption("Звук: выкл.")
        self.g.RiftWatch.Audio.Result("won")
        assert self.audio.serial == serial + 1
        self.g.RiftWatch.Audio.StopAll()
        assert not mixer.get_busy()
        press_caption(self.g.RiftWatch.Names.combat,roster=True)
        self.canvas.event_generate("<Motion>", **pointer_args(*button_center("Орудие")))
        assert self.g.GameTooltip.shown
        assert "Урон 2" in " ".join(
            self.g.GameTooltip.lines[i][1] for i in range(1, len(self.g.GameTooltip.lines)+1))
        for turn in range(1,len(first[4])+1):
            orders=first[4][turn]
            assert s.turn == turn and s.phase == "player"
            for unit in range(1,4):
                pilot=s.units[unit]
                if pilot.hp<=0:
                    continue
                position,attack=orders[unit*2-1],orders[unit*2]
                press_caption(self.g.RiftWatch.Names[s.units[unit].kind],roster=True)
                if position:
                    press_caption("Движение")
                    tile(position)
                    settle()
                    assert s.units[unit].pos==position
                if attack:
                    press_caption("Орудие")
                    tile(attack)
                    press_caption("Подтвердить удар")
                elif not pilot.acted and not s.smoke[pilot.pos] and (
                        pilot.hp<pilot.maxHp or pilot.burning or s.fire[pilot.pos]):
                    press_caption("Ремонт +1")
                settle()
                assert not attack or pilot.acted
            press_caption("Завершить ход")
            if s.turn==turn and s.phase=="player":
                press_caption("Завершить ход")
            settle()
        assert s.phase=="won" and s.losses<s.maxLosses and s.reputation==1
        assert self.audio.serial > serial + 1, "the battle produced no audio"
        assert not self.g.RiftWatchDefeatBanner.shown
        verify_score(s)
        self.key(SimpleNamespace(keysym="F2",char=""))
        s=start("Разбитая плотина",30)
        assert s.scenarioId=="tide" and s.turns==3
        positions=[p for p in range(41,65) if s.deploy[p]][:3]
        for unit, p in enumerate(positions,1):
            tile(p)
            assert s.units[unit].pos==p
        press_caption("Начать бой")
        settle()
        assert any(v=="water" for _,v in s.scenario.hazards.items())
        capture("preview-classic.png")
        for _ in range(3):
            if s.phase != "player":
                break
            turn=s.turn
            press_caption("Завершить ход")
            if s.turn==turn and s.phase=="player":
                press_caption("Завершить ход")
            settle()
        assert s.phase=="lost" and s.losses==3
        defeat=self.g.RiftWatchDefeatBanner
        assert defeat.shown and defeat.title.text=="Поражение"
        verify_score(s)
        houses=set(s.buildings.keys()) | set(s.ruins.keys())
        assert len(houses)>1 and any(s.ruins.keys())
        assert all(iso.cells[p].blaze.shown == (p in houses) for p in range(1,65))
        capture("preview-defeat.png")
        if all_maps:
            # Drive real Tk mouse events. Lua only supplies the recorded orders
            # and verifies what the player sees after a click.
            assert len(routes)==30
            cases = [(routes[index], "normal", True, 1) for index in range(1,len(routes)+1)]
            for file, difficulty, version in (("finale_normal_routes.lua","normal",2), ("heroic_routes.lua","heroic",1)):
                extras = self.lua.execute((PROJECT/"tests"/file).read_text(encoding="utf-8-sig"))
                cases.extend((extras[index], difficulty, False, version) for index in range(1,len(extras)+1))
            press_caption(">>")
            assert self.g.RiftWatch.Replay.Fast()
            support_moved=set()
            grades=set()
            for index,(route,difficulty,full_main,version) in enumerate(cases,1):
                scenario, seed, drops, turns = (route[i] for i in range(1,5))
                rules=self.g.RiftWatch.ScenarioById[scenario]
                press_caption("Новая игра")
                s=start(rules.name,seed,difficulty,version)
                for unit in range(1,4):
                    tile(drops[unit])
                    assert s.units[unit].pos==drops[unit]
                press_caption("Начать бой")
                assert s.phase=="player"
                for turn in range(1,len(turns)+1):
                    orders=turns[turn]
                    if scenario in ("reservists","battery") and scenario not in support_moved:
                        for source in sorted(s.scenario.props.keys()):
                            moves=self.g.RiftWatch.ScenarioSupportMoves(s,source)
                            destination=next((p for p in sorted(moves.keys()) if p!=source),None)
                            if destination is None:
                                continue
                            tile(source)
                            tile(destination)
                            assert not s.scenario.props[source] and s.scenario.props[destination].movedTurn==turn
                            press_caption("Отменить шаг")
                            assert s.scenario.props[source] and not s.scenario.props[destination]
                            support_moved.add(scenario)
                            break
                    for n in range(1,4):
                        pilot=s.units[n]
                        if pilot.hp<=0:
                            continue
                        press_caption(self.g.RiftWatch.Names[pilot.kind],roster=True)
                        move,target=orders[2*n-1],orders[2*n]
                        if move:
                            press_caption("Движение")
                            tile(move)
                            assert pilot.pos==move,(scenario,seed,turn,n,"move",move)
                        if target:
                            press_caption("Орудие")
                            tile(target)
                            press_caption("Подтвердить удар")
                            assert pilot.acted,(scenario,seed,turn,n,"fire",target)
                        elif pilot.hp>0 and not pilot.acted and not s.smoke[pilot.pos] and (
                                pilot.hp<pilot.maxHp or pilot.burning or s.fire[pilot.pos]):
                            press_caption("Ремонт +1")
                    if orders[7]:
                        press_caption("Поддержка")
                        tile(orders[7])
                        press_caption("Подтвердить удар")
                        assert s.scenario.lastSupport and any(
                            t==turn for _,t in s.scenario.lastSupport.items())
                    press_caption("Завершить ход")
                    if s.phase=="player" and s.turn==turn:
                        press_caption("Завершить ход")
                assert s.phase=="won",(difficulty,scenario,seed)
                if full_main:
                    assert s.scenarioSuccess and s.reputation==rules.maxReward,(scenario,seed)
                score=verify_score(s)
                if score.grade in ("A","S","SS","SSS") and score.grade not in grades:
                    capture(f"preview-grade-{score.grade}.png")
                grades.add(score.grade)
                print("Tk route %02d/%d: %s %s, seed %d, %s %d" %
                      (index,len(cases),difficulty,scenario,seed,score.grade,score.total),flush=True)
            assert support_moved=={"reservists","battery"}
            assert {"A","S","SS","SSS"}<=grades
            press_caption(">>")
            assert not self.g.RiftWatch.Replay.Fast()
        self.draw()


def main():
    parser=ArgumentParser(description=__doc__)
    parser.add_argument("--smoke-test",action="store_true")
    parser.add_argument("--all-maps",action="store_true",help="play all authored layouts and reflections using mouse controls")
    parser.add_argument("--preview-dir",type=Path,help="save two preview frames from the smoke test")
    args=parser.parse_args()
    root=tk.Tk()
    try:
        audio = None
        audio_error = None
        try:
            mixer.init(frequency=44100, size=-16, channels=2, buffer=512)
        except MixerError as exc:
            if args.smoke_test or args.all_maps:
                raise
            audio_error = str(exc)
        else:
            audio = DesktopAudio()
        app=Playtest(root, audio, audio_error)
        root.bind("<Configure>",lambda _: setattr(app,"requested",True))
        root.update()
        if args.smoke_test or args.all_maps:
            app.smoke_test(args.preview_dir, args.all_maps)
            print(f"Tk UI passed: combat, victory and defeat, audio toggle and {audio.serial} audio calls.")
            root.destroy()
        else:
            app.update()
            root.mainloop()
    finally:
        mixer.quit()


if __name__=="__main__":
    main()
