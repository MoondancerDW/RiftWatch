"""Compare two RiftWatch releases against admissible GOG move-and-target pairs."""
from argparse import ArgumentParser
from collections import Counter, defaultdict
from pathlib import Path
from zipfile import ZipFile
import os

from lupa.lua51 import LuaRuntime

PROJECT = Path(__file__).resolve().parents[2]
TOOL_DIR = Path(__file__).resolve().parent
SAMPLES_PER_BOARD = 256


def addon_choices(before=None):
    lua = LuaRuntime()
    lua.execute((PROJECT / "tests/frame_mock.lua").read_text(encoding="utf-8-sig"))
    root = PROJECT / "RiftWatch"
    for name in (root / "RiftWatch.toc").read_text(encoding="utf-8-sig").splitlines():
        if name.endswith(".lua"):
            code = before if name == "Encounter.lua" and before else (root / name).read_text(encoding="utf-8-sig")
            lua.execute(code)
    lua.execute("AddonLoaded()")
    return lua.execute((TOOL_DIR / "addon_ai.lua").read_text(encoding="utf-8-sig")).splitlines()


def read_gog(path):
    sets = {}
    best = defaultdict(dict)
    for line in path.read_text(encoding="utf-8-sig").splitlines():
        case, set_name, kind, pos, target, label, _, _, allowed = line.split("\t")
        if case == "id" or case.startswith(("frozen-", "powerless-")):
            continue
        sets[case] = set_name
        if allowed == "1":
            best[case][(pos, target)] = label
    assert set(best) == set(sets)
    return sets, best


def shares(name, categories, total, matched=None):
    attacks = total - categories["none"]
    house, mech = categories["house"], categories["mech"]
    suffix = f"; exact pair in reference group {matched}/{total} ({matched/total:.1%})" if matched is not None else ""
    print(f"{name}: houses {house/attacks:.2%}, mechs {mech/attacks:.2%}, "
          f"no order {categories['none']/total:.2%}{suffix}")


def report(sets, best, snapshots, group):
    cases = {case for case, set_name in sets.items() if set_name == group}
    print(f"{group}: {len(cases)} boards")
    categories = Counter()
    for case in cases:
        for label in best[case].values():
            categories[label] += 1 / len(best[case])
    shares("GOG best ties, equal weighted per board", categories, len(cases))
    for name, rows in snapshots:
        counts, matched = Counter(), 0
        for line in rows:
            case, _, _, pos, target, label = line.split("\t")
            if case in cases:
                counts[label] += 1
                matched += (pos, target) in best[case]
        total = sum(counts.values())
        assert total == len(cases) * SAMPLES_PER_BOARD
        shares(name, counts, total, matched)


if __name__ == "__main__":
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("reference", type=Path, help="UTF-8 output of compare_gog.ps1 -EnemyPlanning")
    parser.add_argument("--before", type=Path, required=True, help="version 0.9.0 addon runtime ZIP")
    args = parser.parse_args()
    args.reference = args.reference.resolve()
    args.before = args.before.resolve()
    os.chdir(PROJECT)
    with ZipFile(args.before) as archive:
        source = archive.read("RiftWatch/Encounter.lua").decode("utf-8-sig")
    sets, best = read_gog(args.reference)
    snapshots = [("RiftWatch 0.9.0", addon_choices(source)), ("RiftWatch current", addon_choices())]
    for group in ("calibration","test"):
        report(sets, best, snapshots, group)
