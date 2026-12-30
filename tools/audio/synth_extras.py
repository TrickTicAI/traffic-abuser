#!/usr/bin/env python3
"""Placeholder sounds the audio lab did not make, synthesised in plain Python
(no packages), for the cues the player must always be able to read: leaving
and catching a roof, the double jump coming back, the cause of a death, being
thrown, a horn from a truck behind, the gantry arm, Flow up and down, pause.

    tools/audio/synth_extras.py            # writes into assets/audio/sfx/

Every random choice is seeded, so a rebuild writes the same samples. These are
tonal or stylised sounds, which the lab found synthesis does well; they are
drafts for their ids, replaced by dropping a file of the same name (see
the design notes, "Sound and music"). Files of 0.7 s or less are
16-bit WAV; longer ones are encoded to Ogg Vorbis with ffmpeg.
"""
import math
import os
import random
import struct
import subprocess
import tempfile
import wave

RATE = 48000
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(os.path.dirname(os.path.dirname(HERE)), "assets", "audio", "sfx")
TAU = 2.0 * math.pi


def n_of(seconds):
    return int(round(seconds * RATE))


def env_ad(n, attack, decay_pow=2.0):
    a = max(1, n_of(attack))
    return [min(i / a, 1.0) * (1.0 - i / n) ** decay_pow for i in range(n)]


def osc(freqs, kind="sine"):
    """freqs: one frequency per sample."""
    out, ph = [], 0.0
    for f in freqs:
        ph += f / RATE
        ph -= math.floor(ph)
        if kind == "sine":
            out.append(math.sin(TAU * ph))
        elif kind == "saw":
            out.append(2.0 * ph - 1.0)
        elif kind == "square":
            out.append(1.0 if ph < 0.5 else -1.0)
    return out


def noise(n, seed):
    r = random.Random(seed)
    return [r.uniform(-1.0, 1.0) for _ in range(n)]


def lowpass(x, cutoff):
    """One-pole low-pass; cutoff is a number or one per sample."""
    out, y = [], 0.0
    for i, s in enumerate(x):
        c = cutoff[i] if isinstance(cutoff, list) else cutoff
        a = 1.0 - math.exp(-TAU * c / RATE)
        y += a * (s - y)
        out.append(y)
    return out


def highpass(x, cutoff):
    lo = lowpass(x, cutoff)
    return [s - l for s, l in zip(x, lo)]


def mix(*parts):
    n = max(len(p) for p in parts)
    return [sum(p[i] for p in parts if i < len(p)) for i in range(n)]


def mul(a, b):
    return [x * y for x, y in zip(a, b)]


def gain(x, g):
    return [s * g for s in x]


def pad(x, at, n):
    """x placed at `at` seconds inside n samples."""
    out = [0.0] * n
    k = n_of(at)
    for i, s in enumerate(x):
        if k + i < n:
            out[k + i] = s
    return out


def glide(f0, f1, n, curve=1.0):
    return [f0 + (f1 - f0) * (i / n) ** curve for i in range(n)]


def metal(n, partials, decay, seed=1):
    r = random.Random(seed)
    out = [0.0] * n
    for f in partials:
        ph = r.random()
        d = decay * r.uniform(0.6, 1.2)
        amp = r.uniform(0.5, 1.0)
        for i in range(n):
            t = i / RATE
            out[i] += amp * math.sin(TAU * (f * t + ph)) * math.exp(-t / d)
    return out


def thump(n, f0, f1, decay):
    s = osc(glide(f0, f1, n, 0.5))
    return [v * math.exp(-(i / RATE) / decay) for i, v in enumerate(s)]


def normalise(x, peak_db):
    p = max(abs(s) for s in x) or 1.0
    g = 10 ** (peak_db / 20.0) / p
    # 4 ms fade at both ends: no click
    k = n_of(0.004)
    out = [s * g for s in x]
    for i in range(min(k, len(out))):
        out[i] *= i / k
        out[-1 - i] *= i / k
    return out


def write(name, x, peak_db=-3.0, fade=True):
    x = normalise(x, peak_db) if fade else x
    seconds = len(x) / RATE
    data = b"".join(struct.pack("<h", int(max(-1.0, min(1.0, s)) * 32767)) for s in x)
    for ext in (".wav", ".ogg"):
        old = os.path.join(OUT, name + ext)
        if os.path.exists(old):
            os.remove(old)
    if seconds <= 0.7:
        path = os.path.join(OUT, name + ".wav")
        with wave.open(path, "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(RATE)
            w.writeframes(data)
    else:
        with tempfile.TemporaryDirectory() as tmp:
            src = os.path.join(tmp, "x.wav")
            with wave.open(src, "wb") as w:
                w.setnchannels(1)
                w.setsampwidth(2)
                w.setframerate(RATE)
                w.writeframes(data)
            path = os.path.join(OUT, name + ".ogg")
            subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", src, "-c:a", "libvorbis", "-q:a", "5", path], check=True)
    print("%-22s %.2f s" % (os.path.basename(path), seconds))


# --- the sounds -----------------------------------------------------------------

def roof_leave():
    # A short falling sweep (the first tone, now a file).
    n = n_of(0.13)
    f = glide(880.0, 440.0, n)
    s = mix(osc(f), gain(osc([2 * v for v in f]), 0.3))
    return mul(s, [min(i / n * 40.0, 1.0) * (1.0 - i / n) ** 2 for i in range(n)])


def roof_catch():
    # A bright two-step rise: different from leaving at a glance of the ear.
    n = n_of(0.16)
    f = [620.0 if i < 0.45 * n else 1240.0 for i in range(n)]
    s = mix(osc(f), gain(osc([2 * v for v in f]), 0.3))
    return mul(s, [min(i / n * 40.0, 1.0) * (1.0 - i / n) ** 2 for i in range(n)])


def double_jump_ready():
    # A small high double tick: the double jump is back.
    n = n_of(0.12)
    a = pad(mul(osc([1760.0] * n_of(0.05)), env_ad(n_of(0.05), 0.002, 3)), 0.0, n)
    b = pad(mul(osc([2350.0] * n_of(0.06)), env_ad(n_of(0.06), 0.002, 3)), 0.05, n)
    return mix(a, b)


def death_road():
    # Body on asphalt at speed: a slap, a low thump and grit.
    n = n_of(0.4)
    slap = mul(highpass(noise(n, 11), 900.0), [math.exp(-(i / RATE) / 0.025) for i in range(n)])
    grit_env = [math.exp(-(i / RATE) / 0.12) for i in range(n)]
    r = random.Random(12)
    crackle = [r.choice([0.0, 0.0, 0.0, r.uniform(-1, 1)]) for _ in range(n)]
    grit = mul(lowpass(highpass(crackle, 1500.0), 6000.0), grit_env)
    body = thump(n, 120.0, 55.0, 0.09)
    return mix(gain(slap, 0.8), gain(grit, 1.2), gain(body, 0.9))


def death_fall():
    # A falling whoosh into a distant thud.
    n = n_of(0.8)
    cut = glide(5000.0, 350.0, n, 0.7)
    rush = lowpass(noise(n, 21), cut)
    level = [math.sin(math.pi * min(i / (0.62 * n), 1.0)) for i in range(n)]
    far = pad(thump(n_of(0.2), 70.0, 40.0, 0.06), 0.6, n)
    return mix(gain(mul(rush, level), 1.6), gain(far, 0.5))


def player_crush():
    # Metal closing with a deep crunch.
    n = n_of(0.5)
    clang = metal(n, [181.0, 433.0, 722.0, 1151.0, 1634.0], 0.12, seed=31)
    crunch = mul(lowpass(noise(n, 32), 900.0), [math.exp(-(i / RATE) / 0.09) for i in range(n)])
    sub = thump(n, 90.0, 38.0, 0.15)
    second = pad(metal(n_of(0.3), [247.0, 611.0, 980.0], 0.08, seed=33), 0.07, n)
    return mix(gain(clang, 0.5), gain(crunch, 1.4), sub, gain(second, 0.4))


def horn():
    # A deep two-tone air horn (Bb3 and D4), never comic: mono for 3D.
    n = n_of(1.0)
    vib = [1.0 + 0.004 * math.sin(TAU * 5.5 * i / RATE) for i in range(n)]
    a = osc([233.1 * v for v in vib], "saw")
    b = osc([293.7 * v for v in vib], "saw")
    body = lowpass(lowpass(mix(a, b), 2200.0), 2600.0)
    att, rel = n_of(0.04), n_of(0.15)
    e = [min(i / att, 1.0) * min((n - i) / rel, 1.0) for i in range(n)]
    return mul(body, e)


def gantry_warn():
    # A 1 s loop: an amber beacon tick and a two-tone bell, decaying inside the loop.
    n = n_of(1.0)
    tick = pad(mul(highpass(noise(n_of(0.012), 41), 2000.0), [1.0] * n_of(0.012)), 0.0, n)
    hi = pad(metal(n_of(0.45), [988.0, 2470.0, 3950.0], 0.12, seed=42), 0.0, n)
    lo = pad(metal(n_of(0.45), [740.0, 1850.0, 2960.0], 0.12, seed=43), 0.5, n)
    return mix(gain(tick, 0.5), hi, lo)


def gantry_swing():
    # The heavy whoosh of a steel arm going past.
    n = n_of(0.8)
    shape = [math.sin(math.pi * i / n) ** 2 for i in range(n)]
    cut = [300.0 + 2200.0 * s for s in shape]
    w = lowpass(lowpass(noise(n, 51), cut), cut)
    hum = mul(osc([62.0] * n), shape)
    return mix(gain(mul(w, shape), 2.0), gain(hum, 0.25))


def gantry_hit():
    # A steel beam clanging on metal.
    n = n_of(0.7)
    clang = metal(n, [312.0, 841.0, 1377.0, 2210.0, 3180.0], 0.22, seed=61)
    knock = mul(lowpass(noise(n, 62), 1200.0), [math.exp(-(i / RATE) / 0.03) for i in range(n)])
    return mix(clang, gain(knock, 1.2), gain(thump(n, 110.0, 60.0, 0.08), 0.7))


def player_thrown():
    # A body impact and a tumbling whoosh.
    n = n_of(0.7)
    hit = mix(thump(n, 140.0, 50.0, 0.07), gain(mul(lowpass(noise(n, 71), 1800.0), [math.exp(-(i / RATE) / 0.04) for i in range(n)]), 0.8))
    tumble_env = [math.sin(math.pi * min(max((i / n - 0.1) / 0.9, 0.0), 1.0)) * (1.0 + 0.35 * math.sin(TAU * 7.0 * i / RATE)) for i in range(n)]
    rush = mul(lowpass(noise(n, 72), [900.0 + 1600.0 * e for e in tumble_env]), tumble_env)
    return mix(hit, gain(rush, 1.1))


def ledge_assist():
    # A hand slap on metal and a shoe scrape.
    n = n_of(0.3)
    slap = mul(highpass(noise(n, 81), 1200.0), [math.exp(-(i / RATE) / 0.015) for i in range(n)])
    ring = metal(n, [520.0, 1290.0], 0.05, seed=82)
    scrape = pad(mul(lowpass(highpass(noise(n_of(0.15), 83), 1500.0), 5000.0), env_ad(n_of(0.15), 0.02, 1.5)), 0.1, n)
    return mix(slap, gain(ring, 0.35), gain(scrape, 0.5))


def brake_air():
    # An air-brake hiss with a squeal start.
    n = n_of(0.8)
    hiss = mul(highpass(noise(n, 91), 2500.0), [min(i / n_of(0.02), 1.0) * math.exp(-(i / RATE) / 0.3) for i in range(n)])
    sq_n = n_of(0.2)
    squeal = pad(mul(osc(glide(2300.0, 2100.0, sq_n)), env_ad(sq_n, 0.01, 1.5)), 0.0, n)
    return mix(hiss, gain(squeal, 0.35))


def tyre_squeal():
    # Rubber squeal, the pitch wavering.
    n = n_of(0.9)
    f = [1050.0 + 60.0 * math.sin(TAU * 6.0 * i / RATE) + 40.0 * math.sin(TAU * 2.3 * i / RATE) for i in range(n)]
    tone = mix(osc(f), gain(osc([2 * v for v in f]), 0.4))
    rough = lowpass(highpass(noise(n, 101), 800.0), 4000.0)
    e = [min(i / n_of(0.05), 1.0) * (1.0 - i / n) ** 1.2 for i in range(n)]
    return mul(mix(tone, gain(rough, 0.3)), e)


NOTES = [293.66, 349.23, 440.0, 587.33]          # D minor, the World 1 key: D4 F4 A4 D5


def flow_up(level):
    # A rising swell, one per Flow level, bigger at 4.
    n = n_of(0.5)
    top = NOTES[level - 1]
    f = glide(top * 0.75, top, n, 0.4)
    s = mix(osc(f), gain(osc([1.5 * v for v in f]), 0.35))
    if level == 4:
        s = mix(s, gain(osc([2.0 * v for v in f]), 0.5))
    e = [math.sin(0.5 * math.pi * min(i / (0.6 * n), 1.0)) * (1.0 - max(i / n - 0.6, 0.0) / 0.4) for i in range(n)]
    return mul(s, e)


def flow_down():
    # A soft falling tone.
    n = n_of(0.4)
    f = glide(587.33, 392.0, n, 0.8)
    return mul(mix(osc(f), gain(osc([0.5 * v for v in f]), 0.3)), env_ad(n, 0.02, 1.6))


def ui_pause(direction):
    # A muffle-down (in) or muffle-up (out) whoosh.
    n = n_of(0.25)
    cut = glide(4000.0, 400.0, n) if direction == "in" else glide(400.0, 4000.0, n)
    w = lowpass(noise(n, 111 if direction == "in" else 112), cut)
    tone = osc(glide(330.0, 220.0, n) if direction == "in" else glide(220.0, 330.0, n))
    e = [math.sin(math.pi * i / n) for i in range(n)]
    return mul(mix(gain(w, 1.4), gain(tone, 0.3)), e)


def main():
    os.makedirs(OUT, exist_ok=True)
    write("roof_leave", roof_leave(), -5.0)
    write("roof_catch", roof_catch(), -4.5)
    write("double_jump_ready", double_jump_ready(), -9.0)
    write("death_road", death_road(), -2.0)
    write("death_fall", death_fall(), -2.0)
    write("player_crush", player_crush(), -2.0)
    write("player_thrown", player_thrown(), -2.0)
    write("ledge_assist", ledge_assist(), -4.0)
    write("horn", horn(), -2.0)
    write("brake_air", brake_air(), -4.0)
    write("tyre_squeal", tyre_squeal(), -4.0)
    write("gantry_warn", gantry_warn(), -3.0)
    write("gantry_swing", gantry_swing(), -2.0)
    write("gantry_hit", gantry_hit(), -2.0)
    for level in range(1, 5):
        write("flow_up_%02d" % level, flow_up(level), -4.0)
    write("flow_down", flow_down(), -6.0)
    write("ui_pause_in", ui_pause("in"), -6.0)
    write("ui_pause_out", ui_pause("out"), -6.0)


if __name__ == "__main__":
    main()
