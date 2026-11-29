"""Record complete scripted RiftWatch battles through the addon's UI and SFX API.

Requires the offline simulator dependencies, NumPy, and FFmpeg (on PATH or
installed via imageio-ffmpeg). Run: python tools/record_battles.py OUTPUT_DIR
"""

import argparse
import os
import shutil
import subprocess
import tempfile
import wave
from dataclasses import dataclass
from pathlib import Path

import numpy as np

from offline_runtime import PROJECT, load_addon, resolve_sound
from render_preview import draw_frames


BATTLES = {
    "convoy": (11, "Рельсы Стальгорна"),
    "beacons": (5, "Огни над Гномреганом"),
    "tide": (7, "Разбитая плотина"),
}
FONT = str(Path(os.environ["WINDIR"]) / "Fonts" / "segoeui.ttf") if "WINDIR" in os.environ else "DejaVuSans.ttf"
RATE = 48000


@dataclass
class Clip:
    path: Path
    start: float
    end: float | None = None


class Battle:
    def __init__(self, scenario, fps):
        self.fps = fps
        self.index = 0
        self.clips = []
        self.lua = load_addon(self.play_sound, self.stop_sound, self.time)
        self.g = self.lua.globals()
        seed, _ = BATTLES[scenario]
        routes = self.lua.execute((PROJECT / "tests/player_routes.lua").read_text(encoding="utf-8-sig"))
        self.route = next(route for _, route in routes.items() if route[1] == scenario and route[2] == seed)
        self.game = self.g.RiftWatch
        self.state = self.game.New(seed, scenario, "normal")
        self.g.SlashCmdList.RIFTWATCH("")
        self.window = self.g.RiftWatchWindow
        self.iso = self.game.Iso
        self.get_button = self.lua.eval("""
            function(caption, roster)
                local function visible(f)
                    return f.shown and (not f.parent or visible(f.parent))
                end
                local best
                for _,f in ipairs(Frames) do
                    local text = roster and f.title or f.caption
                    if text and text.text and text.text:sub(1,#caption) == caption
                            and f.enabled and f.scripts.OnClick and visible(f)
                            and (not best or f:GetFrameLevel() > best:GetFrameLevel()) then best = f end
                end
                assert(best, "Missing button: "..caption)
                return best
            end""")

    def time(self):
        return self.index / self.fps

    def play_sound(self, path, channel):
        self.clips.append(Clip(resolve_sound(path, channel), self.time()))
        return True, len(self.clips)

    def stop_sound(self, handle, fade_ms=0):
        self.clips[int(handle) - 1].end = self.time() + (fade_ms or 0) / 1000

    def button(self, caption, roster=False):
        f = self.get_button(caption, roster)
        f.Click(f)

    def tile(self, p):
        x, y, width, _ = self.g.MockBounds(self.iso.scene, self.window)
        cx, cy = self.iso.Center(p)
        self.g.MockCursorAt(self.window, x + cx * width / self.iso.width,
                            y + cy * width / self.iso.width, False)
        self.iso.input.Click(self.iso.input, "LeftButton")

    def frames(self, count):
        for _ in range(count):
            yield
            self.index += 1
            self.g.MockTick(1 / self.fps)

    def settle(self):
        limit = self.index + self.fps * 90
        while self.iso.ordersLocked:
            if self.index >= limit:
                raise RuntimeError("Replay stalled")
            yield from self.frames(1)
        yield from self.frames(max(1, round(self.fps * .18)))

    def run(self):
        _, _, drops, turns = (self.route[i] for i in range(1, 5))
        for i in range(1, 4):
            self.tile(drops[i])
            assert self.state.units[i].pos == drops[i]
        yield from self.frames(self.fps)
        self.button("Начать бой")
        yield from self.settle()
        for turn in range(1, len(turns) + 1):
            orders = turns[turn]
            assert self.state.turn == turn and self.state.phase == "player"
            for i in range(1, 4):
                pilot = self.state.units[i]
                if pilot.hp <= 0:
                    continue
                self.button(self.game.Names[pilot.kind], roster=True)
                move, target = orders[2*i-1], orders[2*i]
                if move:
                    self.button("Движение")
                    self.tile(move)
                    yield from self.settle()
                    assert pilot.pos == move
                if target:
                    self.button("Орудие")
                    self.tile(target)
                    yield from self.frames(max(1, round(self.fps * .32)))
                    self.button("Подтвердить удар")
                    yield from self.settle()
                    assert pilot.acted
                elif not pilot.acted and not self.state.smoke[pilot.pos] and (
                        pilot.hp < pilot.maxHp or pilot.burning or self.state.fire[pilot.pos]):
                    self.button("Ремонт +1")
                    yield from self.settle()
            if orders[7]:
                self.button("Поддержка")
                self.tile(orders[7])
                self.button("Подтвердить удар")
                yield from self.settle()
            self.button("Завершить ход")
            if self.state.turn == turn and self.state.phase == "player":
                self.button("Завершить ход")
            yield from self.settle()
        assert self.state.phase == "won" and self.g.RiftWatchBattleReport.shown
        yield from self.frames(4 * self.fps)
        assert self.clips, "No calls received from the addon audio API"

    def image(self):
        return draw_frames(self.g.Frames, FONT, scale=1, bounds=self.g.MockBounds, preview=False)[0]


def ffmpeg_path():
    exe = shutil.which("ffmpeg")
    if exe:
        return exe
    try:
        import imageio_ffmpeg
        return imageio_ffmpeg.get_ffmpeg_exe()
    except ImportError as exc:
        raise SystemExit("Install FFmpeg or run python -m pip install imageio-ffmpeg") from exc


def record_picture(battle, ffmpeg, path):
    size = f"{int(battle.window.w)}x{int(battle.window.h)}"
    cmd = [ffmpeg, "-nostdin", "-loglevel", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24",
           "-s", size, "-r", str(battle.fps), "-i", "pipe:0", "-an", "-c:v", "libx264", "-threads", "2",
           "-preset", "veryfast", "-crf", "18", "-pix_fmt", "yuv420p", str(path)]
    with subprocess.Popen(cmd, stdin=subprocess.PIPE) as enc:
        try:
            for _ in battle.run():
                enc.stdin.write(battle.image().tobytes())
        finally:
            enc.stdin.close()
        if enc.wait():
            raise RuntimeError("FFmpeg failed while encoding the battle")


def mix_audio(clips, duration, ffmpeg, output):
    decoded = {}
    mix = np.zeros(round(duration * RATE), dtype=np.float32)
    for clip in clips:
        if clip.path not in decoded:
            data = subprocess.check_output([ffmpeg, "-nostdin", "-v", "error", "-i", str(clip.path),
                                            "-f", "f32le", "-ar", str(RATE), "-ac", "1", "pipe:1"])
            decoded[clip.path] = np.frombuffer(data, dtype="<f4")
        samples = decoded[clip.path]
        start = round(clip.start * RATE)
        end = min(len(mix), start + len(samples))
        if clip.end is not None:
            end = min(end, round(clip.end * RATE))
        if end > start:
            mix[start:end] += samples[:end-start]
    peak = np.abs(mix).max()
    if peak <= .001:
        raise RuntimeError("Captured soundtrack is silent")
    mix *= min(1, .92 / peak)
    pcm = np.round(mix * 32767).astype("<i2")
    with wave.open(str(output), "wb") as wav:
        wav.setparams((1, 2, RATE, len(pcm), "NONE", "not compressed"))
        wav.writeframes(pcm.tobytes())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--scenario", choices=BATTLES, action="append", help="limit recordings to a scenario")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    ffmpeg = ffmpeg_path()
    for scenario in args.scenario or BATTLES:
        battle = Battle(scenario, 24)
        seed, title = BATTLES[scenario]
        with tempfile.TemporaryDirectory(dir=args.output) as temp:
            folder = Path(temp)
            picture, soundtrack = folder / "picture.mp4", folder / "sound.wav"
            record_picture(battle, ffmpeg, picture)
            mix_audio(battle.clips, battle.time(), ffmpeg, soundtrack)
            mp4 = folder / "battle.mp4"
            subprocess.run([ffmpeg, "-nostdin", "-v", "error", "-i", str(picture), "-i", str(soundtrack),
                            "-map", "0:v", "-map", "1:a", "-c:v", "copy", "-c:a", "aac", "-b:a", "128k",
                            "-movflags", "+faststart", str(mp4)], check=True)
            mp4.replace(args.output / f"{title}.mp4")
        print(f"{title}, seed {seed}: {battle.time():.1f}s, {len(battle.clips)} SFX calls.", flush=True)


if __name__ == "__main__":
    main()
