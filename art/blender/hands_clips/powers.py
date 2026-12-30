"""Powers, tools and pickup uses. One-shot choreography at 30 fps."""
from math import radians

from mathutils import Quaternion

from hands_clips import core, events


# A mark gives the wrist (out, forward, up in cm from the eye), the forearm
# (inward yaw, pitch, roll), then finger curl, fan and how far the little
# finger leads the index. Positive roll turns the thumb up. The left mirrors
# this coordinate system. Unmarked heads and tails ease to the named anchors.
def key(frame, out, depth, height, inward, pitch, roll, curl, fan=0, lead=0):
    return frame, (out, depth, height, inward, pitch, roll, curl, fan, lead)



def later(track, frames):
    return [(time + frames, mark) for time, mark in track]


# A straight right, a rising southpaw cross, then a fast one-two.
JAB = [
    key(2, 30, 29, -21, 34, 40, 12, 40, 1, 8),
    key(4, 23, 41, -20, 13, 33, 25, 56),
    key(6, 22, 42, -20, 12, 33, 36, 54),
    key(7, 26, 38, -20, 20, 35, 42, 42, 1, 5)]
DRAG = [
    key(3, 38, 17, -32, 35, 39, 68, 11, 5, 11),
    key(5, 39, 15, -35, 43, 41, 81, 19, 3, 10),
    key(7, 34, 23, -27, 41, 43, 52, 6, 5, 5)]
CROSS = [
    key(2, 34, 29, -25, 25, 39, -14, 27, 2, 16),
    key(4, 36, 37, -16, 19, 36, 5, 52),
    key(6, 33, 37, -13, 16, 34, 12, 55),
    key(7, 30, 36, -16, 22, 35, 19, 40, 0, 6)]
TUCK = [
    key(2, 25, 34, -22, 36, 36, 22, 24, 3, 12),
    key(5, 32, 20, -25, 54, 48, -8, 48),
    key(7, 35, 24, -21, 45, 45, -5, 30)]
ONE = [
    key(3, 25, 39, -19, 21, 35, 51, 55),
    key(4, 24, 40, -19, 20, 36, 53, 54),
    key(7, 36, 19, -27, 35, 44, 15, 39)]
TWO = [
    key(3, 33, 20, -25, 42, 42, 0, 42, 0, 8),
    key(6, 29, 39, -17, 15, 34, 26, 56),
    key(7, 28, 39, -18, 16, 35, 34, 52)]

# Spring Heels. Sink into the load, turn the fist under the chin and lift.
# The second take scoops wide from the hip. In the third both fists coil in.
UPPERCUT = [
    key(3, 22, 26, -30, 50, 50, 10, 38, 0, 13),
    key(5, 32, 25, -19, 31, 59, -22, 52),
    key(7, 36, 28, 0, 8, 48, -46, 54),
    key(9, 36, 28, -2, 12, 52, -53, 54),
    key(10, 33, 28, -7, 25, 54, -35, 41, 0, 6)]
COUNTER = [
    key(3, 32, 33, -17, 32, 41, 33, 11, 8, 12),
    key(7, 31, 19, -29, 38, 47, 64, 43),
    key(10, 27, 25, -22, 46, 42, 40, 30, 0, 6)]
SCOOP = [
    key(3, 37, 21, -31, 19, 47, 14, 47),
    key(5, 41, 30, -13, 22, 40, -10, 52),
    key(8, 32, 24, -3, 38, 53, -42, 54),
    key(10, 32, 25, -9, 47, 59, -40, 39, 1, 8)]
PUSH_OFF = [
    key(3, 26, 35, -24, 31, 33, 49, -9, 12),
    key(6, 33, 30, -32, 21, 23, 43, -12, 15),
    key(9, 37, 25, -26, 19, 33, 28, -3, 12, 7)]
COIL = [
    key(3, 21, 29, -29, 49, 43, 30, 15, 4, 18),
    key(5, 28, 28, -21, 46, 54, 8, 49),
    key(7, 35, 28, -5, 24, 59, -15, 54),
    key(10, 33, 30, -10, 34, 54, -29, 39, 2, 9)]

# Jet Burst. Flatten the palms to push the air under the runner. In the
# sustained thrust the arms trim the tilt, pump twice, or fan out and bank.
JET = [
    key(3, 27, 32, -18, 39, 44, 23, 6, 5, 8),
    key(6, 31, 35, -32, 24, 21, 39, -13, 15),
    key(9, 32, 37, -30, 19, 28, 36, -10, 14, 3),
    key(12, 35, 35, -32, 18, 24, 45, -13, 17),
    key(14, 36, 32, -28, 22, 32, 35, -8, 12, 4)]
PUMP = [
    key(3, 34, 34, -16, 28, 39, 37, 2, 5, 5),
    key(6, 27, 35, -33, 27, 23, 43, -14, 14),
    key(9, 24, 34, -22, 42, 35, 21, 2, 6, 8),
    key(12, 31, 37, -33, 22, 22, 42, -13, 15),
    key(14, 35, 32, -31, 19, 25, 39, -10, 11)]
BANK_OUT = [
    key(3, 22, 37, -22, 29, 32, 45, -6, 7, 6),
    key(6, 29, 35, -31, 18, 24, 35, -12, 13),
    key(10, 44, 32, -25, 6, 23, 18, -13, 15),
    key(13, 42, 32, -23, 8, 28, 26, -9, 12, 3)]
BANK_IN = [
    key(3, 33, 32, -18, 30, 42, 22, 1, 4, 6),
    key(7, 37, 34, -29, 12, 21, 33, -13, 14),
    key(11, 22, 38, -32, 32, 24, 49, -12, 15),
    key(14, 25, 36, -28, 34, 32, 55, -7, 9, 5)]

# Grapple. Leave a beat between casting and pulling so the fingers visibly
# take the strain. An overarm throw, a low side cast and a two-handed haul.
CAST = [
    key(2, 32, 25, -19, 35, 48, 3, 18, 2, 13),
    key(5, 33, 38, -17, 15, 33, 20, -12, 17),
    key(7, 32, 39, -17, 16, 34, 30, -7, 12, 9),
    key(9, 31, 39, -17, 16, 34, 37, 47, 1, 6),
    key(12, 29, 24, -22, 37, 51, 14, 54),
    key(14, 34, 21, -25, 42, 47, -7, 38, 2, 8)]
BRACE = [
    key(4, 35, 20, -31, 34, 37, 47, 21, 2, 13),
    key(8, 32, 23, -22, 44, 46, 21, 38),
    key(12, 28, 37, -19, 28, 33, 47, 28, 2, 12),
    key(14, 28, 36, -22, 32, 36, 38, 4, 8, 11)]
SIDE_CAST = [
    key(3, 36, 24, -27, 24, 37, -28, 22, 3, 15),
    key(6, 22, 43, -24, 18, 28, 2, -10, 15),
    key(8, 21, 43, -23, 20, 30, 16, 24, 4, 21),
    key(10, 24, 40, -22, 21, 37, 4, 55),
    key(13, 38, 24, -11, 42, 55, -26, 51),
    key(14, 38, 24, -13, 41, 53, -20, 46)]
SPOT = [
    key(4, 30, 35, -17, 26, 36, 24, -7, 3, 43),
    key(7, 32, 36, -16, 21, 35, 31, -6, 3, 45),
    key(11, 30, 26, -23, 36, 43, 20, 38, 0, 9),
    key(14, 36, 22, -31, 40, 44, 14, 34)]
HAUL = [
    key(4, 20, 42, -23, 24, 29, 39, -10, 13),
    key(6, 19, 43, -23, 22, 31, 41, 0, 7, 16),
    key(8, 18, 42, -21, 24, 33, 31, 52),
    key(11, 25, 25, -26, 44, 46, 9, 54),
    key(13, 28, 23, -23, 47, 50, 5, 43)]

# Stomp and its rebound meet at the same low mark. A paired hammer, an
# alternating slam and a scissoring sweep. Open the fingers on the way up.
IMPACT = key(9, 25, 32, -33, 39, 25, 38, 47)
HAMMER = [
    key(2, 33, 30, -14, 34, 44, 4, 43, 1, 8),
    key(3, 34, 31, -12, 28, 45, 7, 54),
    key(6, 26, 34, -34, 32, 20, 48, 56),
    IMPACT]
SNAP = [
    (0, IMPACT[1]),
    key(3, 33, 32, -14, 30, 42, 23, 30, 2, 11),
    key(5, 41, 27, -5, 9, 46, -7, -12, 14),
    key(8, 37, 30, -13, 24, 39, 2, -9, 12, 5)]
SLAM = [
    key(2, 36, 27, -9, 20, 48, -8, 52),
    key(4.5, 34, 30, -34, 23, 21, 49, 55),
    key(7, 32, 30, -32, 32, 25, 42, 52),
    IMPACT]
FOLLOW = [
    key(2, 29, 26, -20, 43, 46, 26, 25, 3, 15),
    key(4, 35, 28, -10, 23, 47, 4, 53),
    key(7, 23, 35, -32, 35, 22, 43, 55),
    IMPACT]
SWEEP = [
    key(2, 23, 34, -19, 41, 36, 14, 31, 1, 13),
    key(4, 34, 35, -17, 28, 39, 30, 51),
    key(7, 39, 30, -34, 13, 24, 58, 54),
    IMPACT]
KICK_UP = [
    (0, IMPACT[1]),
    key(3, 38, 28, -15, 28, 45, 5, 48),
    key(5, 34, 27, -6, 35, 49, -27, 51),
    key(8, 31, 28, -16, 40, 45, -12, 13, 8, 12)]
FLARE = [
    (0, IMPACT[1]),
    key(3, 21, 38, -21, 33, 35, 44, 8, 4, 9),
    key(6, 35, 36, -15, 21, 35, 31, -11, 16),
    key(8, 41, 32, -18, 15, 35, 19, -10, 14)]

# Airbag. Cup around the impact first, then spring apart. The second
# inflation spins the runner left, the third ripples from right to left.
CUP = [
    key(3, 15, 34, -23, 40, 36, 18, 10, 5, 8),
    key(6, 41, 28, -8, 22, 39, -6, -12, 18),
    key(8, 43, 28, -10, 11, 36, -17, -10, 16),
    key(10, 34, 30, -17, 24, 41, 4, 1, 8, 8)]
SPILL = [
    key(3, 18, 32, -23, 48, 40, 20, 26, 3, 11),
    key(6, 39, 27, -5, 12, 47, -23, -9, 16),
    key(9, 40, 29, -10, 19, 45, -38, -12, 17)]
CATCH = [
    key(3, 16, 33, -23, 41, 39, 22, 20, 3, 10),
    key(6, 39, 34, -25, 15, 31, 40, -10, 16),
    key(8, 44, 30, -31, 6, 23, 49, -14, 13),
    key(10, 35, 29, -28, 31, 31, 40, -9, 11)]
RIPPLE = [
    key(2, 17, 34, -23, 38, 32, 46, 25, 4, 8),
    key(5, 36, 35, -17, 19, 33, 30, -13, 14),
    key(7, 40, 30, -14, 10, 34, 7, -10, 15),
    key(9, 34, 28, -21, 26, 43, 7, 8, 7, 11)]

# Nitro. Tight blades split the wind together, alternate like a speed
# skater, or peel apart from the centre. Keep the fingers together.
SLICE = [
    key(3, 26, 40, -24, 21, 30, 5, -8),
    key(5, 20, 45, -24, 16, 27, 1, -11),
    key(8, 23, 43, -23, 18, 30, 9, -10)]
SKATE = [
    key(3, 27, 41, -22, 24, 33, 2, -11),
    key(5, 19, 44, -23, 24, 29, -4, -10),
    key(9, 38, 20, -32, 29, 43, 28, 4, 4, 9)]
SKATE_BACK = [
    key(3, 38, 18, -30, 29, 37, 32, 5, 5, 8),
    key(5, 36, 24, -27, 27, 39, 17, -4, 1, 5),
    key(8, 22, 44, -23, 22, 30, 0, -12)]
SPLIT = [
    key(3, 15, 40, -25, 25, 29, 16, -9),
    key(5, 17, 43, -24, 22, 30, 11, -12),
    key(8, 40, 34, -17, 10, 30, 0, -10, 2)]

# Slow Motion. Let the fingertips lag as a dial winds in, unwinds,
# or ratchets through two clicks.
DIAL = [
    key(3, 31, 29, -15, 46, 49, 48, 14, 4, 11),
    key(6, 34, 28, -10, 40, 54, 3, 4, 6, 21),
    key(9, 35, 27, -9, 31, 55, -63, 19, 3, 17),
    key(11, 32, 26, -13, 33, 54, -72, 39, 2, 7)]
UNWIND = [
    key(4, 33, 25, -15, 38, 55, -63, 41, 0, 7),
    key(7, 36, 28, -10, 29, 49, -19, 24, 3, 11),
    key(10, 34, 30, -15, 29, 46, 55, -6, 10, 9),
    key(11, 33, 31, -17, 33, 44, 66, -8, 11, 3)]
RATCHET = [
    key(3, 29, 31, -18, 32, 42, 33, -2, 3, 33),
    key(5, 34, 30, -12, 27, 41, -18, 28, 1, 15),
    key(7, 34, 30, -14, 31, 44, 3, 1, 3, 27),
    key(10, 34, 26, -10, 34, 52, -60, 36, 2, 13),
    key(11, 32, 26, -12, 36, 51, -59, 46)]

# Pulse Launcher. Fingers fly open on the pulse and buckle a beat after
# the wrist snaps back. Straight palm, upward kick, sweeping backhand.
PULSE = [
    key(3, 35, 36, -16, 20, 36, 19, -12, 15),
    key(4, 35, 37, -15, 19, 36, 16, -13, 17),
    key(6, 33, 23, -12, 28, 54, -8, -7, 13, 5),
    key(8, 29, 26, -18, 43, 47, 5, 19, 4, 16)]
KICK = [
    key(3, 28, 39, -22, 22, 32, 33, -10, 13),
    key(4, 29, 39, -21, 19, 32, 36, -14, 15),
    key(7, 37, 27, -6, 13, 45, -22, -9, 16),
    key(9, 34, 26, -12, 27, 51, -22, 12, 5, 10)]
BACKHAND = [
    key(2, 22, 32, -22, 48, 38, 49, 24, 4, 9),
    key(4, 36, 37, -16, 19, 34, 42, -11, 12),
    key(6, 42, 28, -14, 9, 40, 35, -13, 16),
    key(8, 35, 24, -18, 40, 52, 16, 7, 7, 9)]

# Truck Call. A double beckon, an index hook and a sweeping hail.
BECKON = [
    key(4, 36, 31, -15, 19, 44, -60, -10, 10, 5),
    key(6, 36, 29, -12, 21, 48, -83, -9, 7, 7),
    key(8, 34, 25, -12, 29, 57, -83, 33, 1, 9),
    key(10, 36, 30, -14, 22, 45, -80, -9, 9, 6),
    key(13, 33, 25, -12, 29, 55, -78, 39, 1, 7)]
HOOK = [
    key(4, 34, 30, -14, 28, 44, -35, -6, 2, 56),
    key(7, 33, 24, -9, 32, 55, -65, -8, 1, 57),
    key(10, 29, 22, -14, 47, 56, -79, 41, 0, 12),
    key(12, 34, 24, -11, 31, 53, -58, -6, 2, 54),
    key(14, 30, 23, -16, 41, 55, -43, 42, 0, 9)]
HAIL = [
    key(4, 41, 28, -7, 11, 47, -8, -10, 15),
    key(7, 38, 28, -5, 21, 48, -41, -12, 12, 3),
    key(10, 38, 31, -11, 13, 41, -72, -7, 8, 10),
    key(13, 30, 24, -13, 44, 54, -63, 32, 3, 11)]

# Shield. Raise the knuckle plates, take a glancing hit on the outside,
# or close the guard with a sharp inward roll from the outside.
GUARD = [
    key(3, 29, 28, -17, 45, 48, 14, 51),
    key(5, 31, 26, -9, 48, 57, 4, 55),
    key(9, 32, 26, -9, 47, 56, -1, 54),
    key(11, 29, 27, -14, 48, 52, 10, 47)]
PARRY = [
    key(3, 26, 34, -19, 37, 39, 44, 39, 1, 8),
    key(6, 37, 33, -11, 22, 40, 30, 56),
    key(8, 39, 29, -12, 18, 44, 8, 55),
    key(11, 30, 26, -15, 44, 53, 9, 49)]
BLOCK = [
    key(3, 37, 32, -17, 24, 37, 29, 18, 4, 13),
    key(6, 32, 23, -7, 44, 50, -33, 51),
    key(8, 29, 21, -8, 50, 54, -50, 54),
    key(11, 29, 24, -14, 43, 55, -21, 50)]

# Coin Magnet. Splay first and roll the outer fingers into the haul.
# Pull straight in, rake in a sideways arc, or scoop up from below.
DRAW = [
    key(4, 34, 38, -17, 21, 36, 26, -11, 17),
    key(6, 34, 39, -16, 18, 35, 17, -8, 14, 14),
    key(9, 31, 29, -18, 33, 48, -17, 17, 4, 27),
    key(12, 24, 24, -21, 54, 50, -22, 52)]
RAKE = [
    key(4, 43, 31, -14, 6, 34, 10, -12, 16),
    key(7, 37, 35, -15, 19, 35, 23, -5, 13, 21),
    key(10, 22, 31, -21, 44, 39, 50, 30, 2, 17),
    key(12, 20, 27, -23, 50, 43, 56, 52)]
SCOOP_IN = [
    key(4, 28, 38, -28, 18, 26, -23, -11, 14),
    key(7, 34, 35, -21, 18, 36, -50, -7, 13, 11),
    key(10, 35, 27, -11, 23, 50, -71, 25, 4, 18),
    key(12, 30, 24, -15, 33, 54, -54, 51)]

# Freeze. The last few millimetres are a hard stop. Spread from a fist,
# swing in from the side, or unfurl the fingers successively from the index.
STOP = [
    key(2, 29, 27, -18, 37, 48, 18, 48),
    key(5, 32, 22, -12, 8, 72, 0, -18, 15),
    key(10, 32, 22, -12, 8, 72, 0, -18, 15),
    key(11, 32, 23, -13, 11, 69, 2, -11, 12, 4)]
STOP_SIDE = [
    key(3, 41, 27, -18, 10, 41, 31, 7, 6, 11),
    key(6, 35, 23, -11, 24, 64, 11, -18, 10),
    key(10, 35, 23, -11, 24, 64, 11, -18, 10),
    key(11, 34, 24, -12, 26, 61, 13, -10, 9, 4)]
STOP_HIGH = [
    key(3, 32, 28, -13, 24, 46, 9, -3, 4, 33),
    key(5, 37, 25, -4, 4, 56, -13, -15, 11, 10),
    key(6, 37, 25, -4, 4, 56, -13, -18, 16),
    key(10, 37, 25, -4, 4, 56, -13, -18, 16)]

# The three takes share a duration and a blend target. Pairs are left,
# right. The six single-arm gestures leave the other arm to the stride.
BOTH = {
    "air_dash": (10, (DRAG, JAB), (CROSS, TUCK), (ONE, TWO)),
    "spring_heels": (14, (COUNTER, UPPERCUT), (SCOOP, PUSH_OFF), (COIL, later(COIL, 1))),
    "jet_burst": (18, (JET, later(JET, 1)), (later(PUMP, 1), PUMP), (BANK_IN, BANK_OUT)),
    "grapple": (18, (BRACE, CAST), (SIDE_CAST, SPOT), (later(HAUL, 1), HAUL)),
    "stomp": (9, (HAMMER, HAMMER), (SLAM, FOLLOW), (SWEEP, SLAM)),
    "bounce": (12, (SNAP, SNAP), (later(SNAP, 1), KICK_UP), (FLARE, later(FLARE, 1))),
    "airbag": (14, (CUP, CUP), (SPILL, CATCH), (later(RIPPLE, 2), RIPPLE)),
    "nitro": (12, (SLICE, later(SLICE, 1)), (SKATE, SKATE_BACK), (SPLIT, SPLIT)),
}
SINGLE = {
    "slow_motion": (15, DIAL, UNWIND, RATCHET),
    "pulse_launcher": (12, PULSE, KICK, BACKHAND),
    "truck_call": (18, BECKON, HOOK, HAIL),
    "shield": (15, GUARD, PARRY, BLOCK),
    "coin_magnet": (16, DRAW, RAKE, SCOOP_IN),
    "freeze": (15, STOP, STOP_SIDE, STOP_HIGH),
}

CLIPS, TRACKS, STARTS, ENDS = {}, {}, {}, {}
LOOPS, RIGHT_ONLY = [], []
for _name, (_duration, *_takes) in {**BOTH, **SINGLE}.items():
    for _suffix, _take in zip(("", "_b", "_c"), _takes, strict=True):
        _clip = _name + _suffix
        CLIPS[_clip] = _duration
        if _name in SINGLE:
            TRACKS[_clip] = (None, _take)
            RIGHT_ONLY.append(_clip)
            STARTS[_clip] = ENDS[_clip] = ("idle", 0)
        else:
            TRACKS[_clip] = _take
            STARTS[_clip] = ("stomp" + _suffix, 1) if _name == "bounce" else ("air", 0)
            if _name != "stomp":
                ENDS[_clip] = ("air", 0)


def pose(glove, skeleton, clip, t):
    track = TRACKS[clip][glove.sign > 0]
    if track is None:
        core.anchor(glove, skeleton, *STARTS[clip])
        return
    frame = t * CLIPS[clip]
    first, last = track[0][0], track[-1][0]
    anchor = None
    if frame < first:
        anchor = core.anchor(glove, skeleton, *STARTS[clip])
        weight = 1 - core.ease(frame / first)
    elif frame > last:
        anchor = core.anchor(glove, skeleton, *ENDS[clip])
        weight = core.ease((frame - last) / (CLIPS[clip] - last))

    out, depth, height, yaw, pitch, roll, curl, fan, lead = events.mark(track, frame)
    # Start with the sleeve's bind yaw (61 degrees) so changes in elevation
    # leave its roll alone. Twist the entire sleeve around its local long axis
    # and take a little of the bend out of the glove's resting wrist.
    events.arm_and_hand(glove, skeleton, (out, depth, height, yaw, pitch),
                        (61 - yaw, 0, 0, curl, fan), lead)
    arm = skeleton.pose.bones[glove.named("arm")]
    arm.rotation_quaternion @= Quaternion((0, 1, 0), radians(glove.sign * roll))
    along = arm.bone.tail_local - arm.bone.head_local
    straighten = glove.direction((0, 1, 0)).rotation_difference(along)
    core.turn(skeleton.pose.bones[glove.named("hand")], Quaternion().slerp(straighten, .24))
    if anchor:
        core.mix(glove, skeleton, anchor, weight)
