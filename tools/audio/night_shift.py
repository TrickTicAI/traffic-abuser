"""Synthesize Night Shift effects from scratch (numpy and ffmpeg).

Run before build_manifest.py. Only writes the named patches. Each layer is
sine partials or filtered noise, with its own envelope. No samples required.
"""
import json
import subprocess
from pathlib import Path
import zlib

import numpy as np

ROOT = Path(__file__).resolve().parents[2] / 'assets/audio'
RATE = 48000
# Percussive voices: body resonance, material ring, decay, secondary strikes.
HITS = {
    'glass_shatter': (2650, 5130, .12, 18), 'vehicle_land': (81, 435, .21, 4),
    'ramp_rumble': (77, 246, .11, 9), 'brutal_badge': (86, 850, .28, 2),
    'pulse_empty': (335, 1710, .02, 1), 'rank_reveal': (213, 560, .24, 2),
    'step_grate': (270, 1630, .056, 3), 'step_wood': (135, 490, .035, 1),
    'step_pad': (95, 325, .024, 1), 'step_ice': (200, 3800, .043, 5),
    'truck_grab': (105, 820, .065, 2), 'land_wreck_layer': (144, 1320, .125, 6),
    'wreck_impact': (83, 670, .14, 4), 'crash_medium': (54, 395, .32, 12),
    'crate_hit': (146, 385, .053, 3), 'crate_break': (120, 760, .09, 10),
    'debris_settle': (440, 2780, .044, 4), 'impact_container': (47, 248, .43, 3),
    'hammer_hit': (62, 404, .16, 2), 'strap_snap': (345, 2170, .084, 1),
    'barrel_roll': (127, 531, .09, 8), 'ram_push': (52, 309, .23, 5),
    'plough_hit': (64, 925, .21, 7), 'boom_break': (205, 1730, .105, 6),
    'bridge_lock': (72, 303, .14, 2), 'grapple_latch': (280, 1430, .06, 2),
    'stomp_impact': (51, 227, .23, 4), 'star_empty': (165, 457, .047, 1),
    'ui_toggle': (545, 2140, .016, 2), 'ui_equip': (212, 1390, .057, 2),
    'shield_block': (272, 1090, .175, 2), 'laser_zap': (693, 3120, .087, 4),
    'burn': (116, 1570, .103, 5), 'pulse_hit': (310, 1244, .09, 3),
}
# Wind/noise centre (Hz), initial and final pitch, pitched component.
SWEEPS = {
    'fall_into_gap': (650, 660, 42, .18), 'grapple_miss': (2640, 840, 197, .16),
    'slide_jump_layer': (1100, 180, 460, .12), 'near_miss_whoosh': (720, 355, 95, .09),
    'air_dash': (1440, 605, 145, .18), 'spring_heels': (780, 123, 505, .19),
    'boost_pad': (960, 112, 682, .26), 'hammer_pass': (338, 115, 54, .36),
    'grapple_fire': (2340, 180, 1190, .17), 'stomp_dive': (870, 1280, 245, .36),
    'slowmo_in': (292, 325, 43, .48), 'slowmo_out': (1050, 80, 416, .31),
    'pulse_fire': (770, 741, 81, .49), 'freeze': (3800, 880, 2050, .21),
    'nitro': (430, 71, 265, .38), 'airbag_deploy': (600, 136, 372, .17),
    'laser_off': (2250, 1510, 171, .47), 'laser_charge': (1250, 311, 1568, .62),
    'crates_slide': (880, 168, 116, .16), 'restart_level': (1720, 149, 902, .22),
    'ui_tab': (2750, 710, 537, .07), 'broadcast_out': (2950, 440, 160, .24),
    'finish_gate': (1420, 215, 423, .13), 'broadcast_in': (2470, 221, 884, .21),
    'truck_call': (940, 1630, 90, .42), 'engine_die': (273, 131, 32, .64),
}
# Chimes, including the radio's A-E-A signature.
NOTES = {
    'pulse_recharge': (880, 1320), 'trick_small': (784,), 'trick_medium': (784, 988),
    'trick_big': (784, 988, 1319), 'amb_w1_detail': (131, 196),
    'level_start': (440, 659, 880), 'broadcast_in': (330, 440, 659),
    'finish_gate': (880, 1109, 1319, 1760), 'ui_select': (988,), 'ui_back': (494,),
    'ui_move': (1210,), 'ui_slider': (1520,), 'subtitle_tick': (2040,),
    'ui_error': (175, 165), 'ability_denied': (185, 147), 'ability_ready': (1175,),
    'pickup_collect': (659, 1319), 'ui_purchase': (988, 1319, 1480, 1976),
    'ui_unlock': (220, 440, 554, 659), 'new_best': (440, 554, 659, 988, 1319),
}
# Continuous loops: motor/pulse pitch, coloured noise centre, periodic modulation.
LOOPS = {
    'tyre_roar': (91, 1310, 5), 'trailer_creak': (181, 2190, 3),
    'scrape_loop': (592, 3140, 14), 'score_tally': (1109, 3720, 12),
    'amb_tunnel': (47, 231, .5),
    'engine_van': (103, 415, 13), 'engine_bus': (68, 285, 8),
    'engine_sweeper': (54, 1750, 4), 'engine_boost': (126, 711, 7),
    'traffic_bed': (61, 482, .25), 'amb_w1_port': (50, 315, .2),
    'roadblock_alarm': (370, 715, 2), 'falling_whistle': (1190, 1490, 1),
    'tanker_leak': (1485, 3200, 9), 'laser_hum': (622, 2380, 16),
    'hammer_creak': (248, 1940, 2), 'bridge_bell': (830, 1810, 2),
    'bridge_motor': (73, 368, 6), 'jet_burst': (81, 620, 17),
    'shield_on': (220, 1100, 3), 'magnet_on': (554, 840, 5),
    'flame_burst': (55, 466, 11), 'grapple_reel': (794, 1660, 21),
    'slowmo_loop': (58, 155, 1.5), 'flow_rush': (880, 2700, 2),
}
PATCHES = set(HITS) | set(SWEEPS) | set(NOTES) | set(LOOPS)


def render(name, variant, seconds, part):
    rng = np.random.default_rng(zlib.crc32(f'{name}:{variant}:{part}'.encode()))
    t = np.arange(round(seconds * RATE)) / RATE
    x = t / seconds
    tau = 2 * np.pi
    y = np.zeros_like(t)
    detune = rng.uniform(.95, 1.05)

    def tone(f, end=None):
        return np.sin(tau * t * (f if end is None else f + .5 * (end - f) * x))

    def noise(centre):
        # Circular filtering avoids a seam in the road and engine beds.
        f = np.fft.rfftfreq(len(t), 1 / RATE) / centre
        z = np.fft.irfft(np.fft.rfft(rng.standard_normal(len(t))) * f / (1 + f ** 3), len(t))
        return z / z.std()

    if name in HITS:
        body, ring, decay, strikes = HITS[name]
        grit = noise(ring * 1.7)
        for i in range(strikes):
            at = seconds * (.73 * i / strikes) ** 1.45
            if name == 'truck_grab':
                at = .048 * i
            u = t - at
            f = body * detune * (1 if not i else rng.uniform(.81, 1.45))
            env = (u >= 0) * np.exp(-np.maximum(u, 0) / decay)
            clang = np.sin(tau * ring * detune * u) + .45 * np.sin(tau * ring * 1.43 * u)
            thud = np.sin(tau * f * u + 4 * (1 - env))
            y += env * (thud + .35 * clang + .58 * grit * env) / (1 + i * .4)
        if name in ('truck_grab', 'plough_hit', 'crash_medium', 'ram_push'):
            y += .35 * noise(1100) * np.sin(np.pi * x) ** 2
    if name in SWEEPS:
        band, start, end, amount = SWEEPS[name]
        shape = np.sin(np.pi * x ** (.46 if name in ('air_dash', 'pulse_fire', 'airbag_deploy') else 1.3))
        y += shape ** 2 * ((1 - amount) * noise(band) * .34 + amount * tone(start * detune, end))
        if name == 'truck_call':
            y += np.where(x > .8, tone(89, 45) * x, 0)
    if name in NOTES:
        notes = NOTES[name]
        for i, pitch in enumerate(notes):
            u = t - seconds * (.47 if name in SWEEPS else .0) - i * seconds * (.36 if name in SWEEPS else .57) / len(notes)
            f = pitch * (1.25 if variant == 2 else 1)
            env = (u >= 0) * np.exp(-np.maximum(u, 0) * 4 / seconds)
            y += env * (np.sin(tau * f * u) + .18 * np.sin(tau * 2 * f * u) + .16 * noise(3250) * env ** 6)
    if name in LOOPS:
        f, band, rate = LOOPS[name]
        pulse = .5 - .5 * np.cos(tau * t * rate)
        wash = noise(band)
        y += (.65 + .35 * pulse) * (tone(f) + .35 * tone(f * 2) + .43 * wash)
        if name in ('traffic_bed', 'amb_w1_port', 'tanker_leak', 'jet_burst', 'flame_burst', 'flow_rush'):
            y += wash * (2.8 + pulse)
        if name in ('tyre_roar', 'scrape_loop', 'amb_tunnel'):
            y += 3 * wash
        if name == 'score_tally':
            y *= pulse ** 6
        if name == 'amb_w1_port':
            y += np.exp(-((t - 17) / 1.35) ** 2) * (tone(131) + tone(196)) * 3
        if name in ('engine_boost', 'engine_bus', 'bridge_motor'):
            y += .44 * tone(5 * f) * pulse
        if name in ('bridge_bell', 'roadblock_alarm', 'hammer_creak'):
            y += .53 * tone(round(1.5 * f))
            y *= np.exp(-6 * (t * rate % 1)) if name == 'bridge_bell' else pulse ** 2
        if name == 'falling_whistle':
            y = (tone(f, 564) + .27 * wash) * x
        if part == 'start':
            y *= x
        if part == 'end':
            y *= (1 - x) ** 2
    if part != 'loop' or name == 'falling_whistle':
        y *= np.minimum(1, t / .002) * np.minimum(1, (seconds - t) / .012)
    peak = .33 if part == 'loop' else .69
    return (y * (peak * 32767 / np.max(np.abs(y)))).astype('<i2')


def main():
    events = json.loads((ROOT / 'manifest.json').read_text())['events']
    sources = {}
    for name in sorted(PATCHES):
        e = events[name]
        durations = [float(v) for v in e['length'].replace('loop ', '').split() if v[0].isdigit() and '-' not in v]
        parts = {'': durations[0] if durations else {'rank_reveal': 1.2, 'amb_w1_detail': 2.7, 'wreck_impact': .65}.get(name, .24)}
        if name.startswith('step_') or name == 'debris_settle':
            parts = {'': .24}
        if e['loop'] == 'set':
            parts = dict(zip(('start', 'loop', 'end'), durations if len(durations) == 3 else [.12, durations[0], .28], strict=True))
        elif e['loop'] == 'loop':
            parts = {'loop': durations[0]}
        for part, length in parts.items():
            for i in range(1, e['variations'] + 1):
                stem = name + ('_' + part if e['loop'] == 'set' else '')
                if e['variations'] > 1:
                    stem += '_%02d' % i
                pcm = render(name, i, length, part)
                sources[stem + ".ogg"] = "Synthesised by tools/audio/night_shift.py; no third-party audio"
                subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-f', 's16le', '-ar', str(RATE),
                                '-ac', '1', '-i', '-', '-c:a', 'libvorbis', '-q:a', '5',
                                ROOT / 'sfx' / (stem + '.ogg')], input=pcm.tobytes(), check=True)
    manifest = ROOT / 'manifest.json'
    data = json.loads(manifest.read_text())
    data['sources'].update(sources)
    manifest.write_text(json.dumps(data, indent=1) + '\n')


if __name__ == '__main__':
    main()
