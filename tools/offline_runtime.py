"""Load the production addon and connect its WoW audio calls to a local host."""

from pathlib import Path, PureWindowsPath

from lupa.lua51 import LuaRuntime


PROJECT = Path(__file__).resolve().parents[1]
ADDON = PROJECT / "RiftWatch"


def resolve_sound(path, channel):
    asset = PureWindowsPath(path)
    if (channel != "SFX" or asset.parent != PureWindowsPath("Interface/AddOns/RiftWatch/Sound")
            or asset.suffix.lower() != ".ogg"):
        raise ValueError(f"Unknown RiftWatch audio request: {channel!r} {path!r}")
    return ADDON / "Sound" / asset.name


def load_addon(play_sound, stop_sound, clock):
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute((PROJECT / "tests/frame_mock.lua").read_text(encoding="utf-8-sig"))
    globals_ = lua.globals()
    globals_.PlaySoundFile = play_sound
    globals_.StopSound = stop_sound
    globals_.GetTime = clock
    for line in (ADDON / "RiftWatch.toc").read_text(encoding="utf-8-sig").splitlines():
        name = line.strip()
        if name.endswith(".lua") and not name.startswith("#"):
            lua.execute((ADDON / name).read_text(encoding="utf-8-sig"))
    globals_.AddonLoaded()
    return lua
