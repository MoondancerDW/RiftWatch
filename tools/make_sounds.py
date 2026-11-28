"""Build RiftWatch's short gameplay effects from the supplied WAV directory.

Usage: python tools/make_sounds.py path/to/extracted/WAV [--out DIR] [--demo FILE.ogg]
Requires numpy, scipy and soundfile >= 0.13. The packaged effects are ready for use.
"""
import argparse
import math
from pathlib import Path

import numpy as np
import soundfile as sf
from scipy.signal import resample_poly

RATE = 44100
OUTPUT = Path(__file__).resolve().parents[1] / "RiftWatch" / "Sound"

# Source WAV stem, start and length (seconds), target RMS for the loudest
# tenth of 20-ms blocks (dBFS). Excerpts follow the duration of replay beats.
CUES = {
    # One landing per tile; a complete source movement would repeat several steps.
    "metal_step": ("mech_prime_punch_move", .020, .17, -24),
    "tank_step": ("mech_brute_tank_move", .110, .18, -25),
    "light_step": ("mech_distance_artillery_move", .100, .15, -26),
    "insect_step": ("enemy_scorpion_1_move_02", .015, .14, -27),
    "wing_step": ("enemy_hornet_1_move_03", .055, .16, -27),
    "hover_step": ("enemy_jelly_1_move", .045, .17, -27),

    # Launch gestures; material impacts are dispatched separately by Audio.lua.
    "melee": ("mech_prime_skill_titanfist_null", .110, .27, -17),
    "cannon": ("mech_brute_skill_modified_cannons", .000, .43, -15),
    "mortar": ("mech_distance_skill_artillery_volley", .000, .51, -17),
    "reserve_cannon": ("mech_brute_skill_shrapnel", .000, .34, -18),
    "battery_fire": ("mech_distance_skill_raining_volley_01", .025, .39, -17),
    "spit": ("enemy_firefly_sold_1_attack_spit", .000, .32, -21),
    "claw": ("enemy_scorpion_1_attack_02", .000, .30, -19),
    "sting": ("enemy_hornet_1_attack_null", .065, .26, -19),

    "impact": ("impact_generic_explosion", .025, .32, -19),
    "armour_hit": ("impact_metal", .000, .29, -19),
    "chitin_hit": ("impact_insect", .033, .26, -20),
    "mech_down": ("mech_prime_punch_death", .025, .82, -17),
    "chitin_break": ("enemy_scorpion_1_death", .000, .65, -18),
    "masonry": ("prop_building_destroyed_partial_02", .025, .50, -18),
    "ward": ("impact_shield", .012, .46, -21),
    "push": ("mech_science_push_beam", .000, .26, -23),
    "collision": ("mech_brute_skill_charge_impact", .015, .36, -18),

    "emerge": ("enemy_shared_crawl_out_01", .025, .73, -20),
    "fissure": ("prop_ground_breaking_tile_01", .000, .48, -21),
    "breach_block": ("enemy_shared_blocked_entry_stream_295", .000, .44, -18),
    "silk": ("enemy_scorpion_1_attack_web", .040, .44, -22),
    "aura": ("ui_battle_enemy_buff_jellyboost", .075, .58, -23),

    "splash": ("impact_water", .010, .32, -22),
    "fall": ("prop_boulder_fall_01", .340, .76, -22),
    "ice_crack": ("prop_ice_break_01", .015, .41, -21),
    "dust": ("prop_smoke_cloud", .012, .31, -24),
    "fire_ignite": ("prop_forest_fire", .025, .49, -20),
    "fire_tick": ("prop_fire_damage_01", .065, .25, -24),
    "water_rush": ("prop_tides_line_01", .000, .41, -22),
    "aerial_blast": ("prop_airstrike_explosion", .035, .70, -16),
    "rune_blast": ("prop_exploding_mine", .000, .52, -17),
    "acid_burst": ("prop_acid_splash_01", .000, .39, -20),

    "rail_step": ("prop_train_move", .075, .34, -22),
    "rail_stop": ("sup_trainarmor_impact", .025, .36, -21),
    # Engine start, pressure and sustained thrust from successive portions of one launch.
    "rocket_engine": ("prop_satellite_launch", .055, .73, -22),
    "rocket_exhaust": ("prop_satellite_launch", .785, .42, -19),
    "rocket_liftoff": ("prop_satellite_launch", 1.205, 1.20, -17),

    "crystal_fall": ("prop_pod_incoming", .025, .53, -23),
    "crystal_contact": ("prop_pod_impact", .030, .42, -19),
    "crystal_collect": ("ui_battle_pod_secured", .000, .61, -21),
    "crystal_break": ("impact_generic_ice", .000, .41, -19),
    "repair": ("ui_map_mech_repair", .000, .73, -22),
    "rewind": ("ui_battle_undo_move", .000, .76, -22),
    "victory": ("ui_battle_victory", .115, 3.60, -18),
    "defeat": ("ui_battle_power_down", .000, 1.39, -20),
}


def master(path, start, length, body_db):
    with sf.SoundFile(path) as stream:
        sr = stream.samplerate
        stream.seek(round(start * sr))
        source_frames = round(length * sr)
        samples = stream.read(source_frames, always_2d=True).mean(axis=1)
    if len(samples) != source_frames or not np.isfinite(samples).all():
        raise ValueError(f"Invalid source excerpt in {path}")

    factor = math.gcd(sr, RATE)
    samples = resample_poly(samples, RATE // factor, sr // factor)
    # Smooth both edits without softening percussion. Longer cues keep a longer release.
    attack = round(.003 * RATE)
    release = round(min(length * .28, .17 if length < 1 else .45) * RATE)
    samples[:attack] *= np.sin(np.linspace(0, np.pi / 2, attack)) ** 2
    samples[-release:] *= np.cos(np.linspace(0, np.pi / 2, release)) ** 2

    block = round(.020 * RATE)
    blocks = samples[:len(samples) // block * block].reshape(-1, block)
    body = np.percentile(np.sqrt(np.mean(blocks ** 2, axis=1)), 90)
    peak = float(np.max(np.abs(samples)))
    if body <= 0 or peak <= 0:
        raise ValueError(f"Silent source excerpt in {path}")
    # Leave headroom for a shot, impact and multiple landing cues in flight together.
    gain = min(10 ** (body_db / 20) / body, 10 ** (-6 / 20) / peak)
    return samples * gain


def write_ogg(path, samples):
    sf.write(path, samples, RATE, format="OGG", subtype="VORBIS", compression_level=.65)
    with sf.SoundFile(path) as stream:
        decoded = stream.read()
        if (stream.subtype != "VORBIS" or stream.channels != 1 or stream.samplerate != RATE
                or len(decoded) != len(samples) or not np.isfinite(decoded).all()
                or not 0 < np.max(np.abs(decoded)) < .85):
            raise ValueError(f"OGG verification failed for {path}")
    return decoded


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("sources", type=Path, help="Directory containing the extracted WAV files")
    parser.add_argument("--out", type=Path, default=OUTPUT)
    parser.add_argument("--demo", type=Path, help="Optional short sequence for level checks")
    args = parser.parse_args()
    wanted = {entry[0] for entry in CUES.values()}
    files = {}
    for path in args.sources.rglob("*.wav"):
        if path.stem not in wanted:
            continue
        if path.stem in files:
            parser.error(f"Ambiguous source WAV basename: {path.stem}")
        files[path.stem] = path
    missing = sorted(wanted.difference(files))
    if missing:
        parser.error("Missing WAV sources: " + ", ".join(missing))

    # Read and prepare all selected excerpts before replacing any packaged cue.
    bank = {name: master(files[source], start, length, body)
            for name, (source, start, length, body) in CUES.items()}
    args.out.mkdir(parents=True, exist_ok=True)
    for name, samples in bank.items():
        bank[name] = write_ogg(args.out / (name + ".ogg"), samples)
    if args.demo:
        demo = np.zeros(round(5.9 * RATE))
        for seconds, name in ((.08, "metal_step"), (.24, "metal_step"), (.77, "tank_step"),
                              (1.20, "cannon"), (1.52, "armour_hit"), (2.04, "mortar"),
                              (2.53, "collision"), (3.20, "insect_step"), (3.46, "sting"),
                              (3.93, "melee"), (4.18, "push"), (4.86, "emerge")):
            start = round(seconds * RATE)
            demo[start:start + len(bank[name])] += bank[name]
        write_ogg(args.demo, demo)

    size = sum((args.out / (name + ".ogg")).stat().st_size for name in bank)
    print(f"Built {len(bank)} gameplay cues from {len(files)} WAV sources ({size:,} bytes).")


if __name__ == "__main__":
    main()
