"""The runner's rewards, recoveries and end-of-run celebrations."""
from math import cos, pi, radians, sin

from mathutils import Quaternion, Vector

from hands_clips import core
from rig import translate

# A wrist mark is (out, depth, height) in cm from the eye, then the inward
# yaw and upward pitch of the sleeve, measured from the direction of travel.
# A hand mark is outward yaw, lift, twist, curl, and finger spread in degrees.
# Separate tracks let the elbow lead, or let the fingers close on contact.
REST = (24.65, 27.5, -24.5, 61, 56)
RELAX = (0, -4, 0, 0, 0)


def tangent(keys, i, channel):
    """Keep momentum through a mark and come to rest at a reversal or hold."""
    if i == 0 or i == len(keys) - 1:
        return 0
    (prev, a), (now, b), (after, c) = keys[i-1:i+2]
    incoming = (b[channel] - a[channel]) / (now - prev)
    outgoing = (c[channel] - b[channel]) / (after - now)
    if incoming * outgoing <= 0:
        return 0
    return 2 * incoming * outgoing / (incoming + outgoing)


def mark(keys, frame):
    for i, ((start, a), (end, b)) in enumerate(zip(keys, keys[1:])):
        if frame <= end:
            span = end - start
            u = max(0, (frame - start) / span)
            weight = core.ease(u)
            return tuple(
                x + (y - x) * weight
                + span * u * (1 - u) * ((1 - u) * tangent(keys, i, j) - u * tangent(keys, i + 1, j))
                for j, (x, y) in enumerate(zip(a, b)))
    return keys[-1][1]


def arm_and_hand(glove, skeleton, wrist, hand, finger_lead):
    out, depth, height, sleeve_yaw, sleeve_pitch = wrist
    yaw, pitch, twist, curl, spread = hand
    side = glove.sign
    core.apply(glove, skeleton, (0, 0, 0, 0, 0, 0, curl), follow=False)

    bones = skeleton.pose.bones
    arm = bones[glove.named("arm")]
    rest = arm.bone.tail_local - arm.bone.head_local
    sy, sp = radians(sleeve_yaw), radians(sleeve_pitch)
    along = Vector((-side * sin(sy) * cos(sp), cos(sy) * cos(sp), sin(sp)))
    width = glove.direction((1, 0, 0)) * side
    length = glove.direction((0, 1, 0)) * side
    rotation = (Quaternion((0, 0, 1), radians(-side * yaw))
                @ Quaternion(width, radians(pitch))
                @ Quaternion(length, radians(twist)))
    # Roll the forearm with the palm. Swing it back onto the elbow-to-wrist
    # line about the wrist so the two overlapping cuff rings turn together.
    sleeve = (rotation @ rest).rotation_difference(along) @ rotation
    core.turn(arm, sleeve)
    target_wrist = Vector((side * out, depth, height)) * .01
    translate(arm, target_wrist - sleeve @ rest - arm.bone.head_local)
    bones[glove.named("hand")].rotation_quaternion.identity()

    normal = glove.direction((0, 0, 1)) * side
    for digit, fan, lead in (("index", .90, -.12), ("middle", .27, .38),
                             ("ring", -.30, .82), ("pinky", -1.05, 1)):
        if finger_lead:
            for j, strength in enumerate((.8, 1, .76), start=1):
                joint = bones[glove.named(f"{digit}_{j}")]
                bind = joint.bone.matrix_local.to_quaternion()
                flex = Quaternion(width, radians(-finger_lead * lead * strength))
                joint.rotation_quaternion = bind.inverted() @ flex @ bind @ joint.rotation_quaternion
        knuckle = bones[glove.named(digit + "_1")]
        bind = knuckle.bone.matrix_local.to_quaternion()
        knuckle.rotation_quaternion = (bind.inverted() @ Quaternion(normal, radians(fan * spread))
                                       @ bind @ knuckle.rotation_quaternion)


def case_hold(glove, skeleton, t):
    # The right palm closes around the case handle. Its mass damps the breathing.
    wave = sin(2*pi*t)
    if glove.sign > 0:
        params = (-.077, .114+.004*wave, .111+.005*wave, 2, -22, 8, 54)
    else:
        params = (.030, .026+.002*wave, -.020+.005*wave, -4, 1, -4, -1)
    core.apply(glove, skeleton, params)


# Each beat pairs the five wrist channels above with a grip:
# roll, bend from straight, curl, spread, outer-finger lead (degrees).
# The last channel lets the little fingers gather while the index still
# points, and trails the fingers through the reversals of a swing.
GUARD = (27, 28, -23, 24, 45)
LOAD = (27, 23, -29, 39, 51)
RIB = (25, 23, -20, 46, 53)
READY = (20, -12, 44, 0, 0)
COIL = (6, -15, 34, 1, 13)
FIST = (24, -4, 54, 0, 2)
HOOK = (62, -7, 53, 0, 3)
LOOSE = (9, -18, 5, 4, 9)
FAN = (-31, 7, -14, 13, 5)
PALM = (37, 12, -13, 10, 3)

# Right arm only. The other glove belongs to the stride throughout.
REWARDS = {
    # Scoop low and tuck it in. Sweep in from outside. Snatch from above
    # and bury the fist down by the pocket. Keep the grip through the pull.
    "pickup": [
        (0, GUARD + READY), (2, (21, 37, -25, 20, 33) + (-32, -20, -6, 8, 10)),
        (4, (18, 39, -21, 21, 38) + (-43, -8, 48, 0, 7)),
        (7, RIB + FIST), (9, (26, 23, -21, 43, 48) + FIST), (12, GUARD + READY)],
    "pickup_b": [
        (0, GUARD + READY), (3, (35, 33, -21, 22, 37) + (57, -18, -10, 8, 7)),
        (5, (27, 36, -18, 20, 32) + HOOK), (8, (19, 25, -21, 57, 45) + FIST),
        (10, RIB + COIL), (12, GUARD + READY)],
    "pickup_c": [
        (0, GUARD + READY), (2, (34, 26, -14, 0, 44) + FAN),
        (4, (33, 31, -11, 9, 37) + (-39, -2, 54, 0, 4)),
        (8, (30, 22, -30, 31, 44) + HOOK), (10, LOAD + COIL), (12, GUARD + READY)],

    # Flick the index up, roll two fingers out to the side, or snap them
    # forward at the very end of a low underhand toss.
    "coin": [
        (0, GUARD + READY), (2, (28, 27, -23, 28, 42) + (31, -21, 21, 1, 29)),
        (4, (30, 28, -18, 12, 53) + (44, 9, -5, 4, 54)),
        (6, (30, 28, -19, 15, 51) + (38, 5, 0, 3, 49)), (10, GUARD + READY)],
    "coin_b": [
        (0, GUARD + READY), (3, (30, 26, -18, 21, 49) + (-19, -14, 27, 0, 21)),
        (5, (33, 27, -17, -6, 41) + (-52, 13, -8, 11, 40)),
        (7, (32, 27, -21, 4, 39) + (-21, -8, 9, 6, 28)), (10, GUARD + READY)],
    "coin_c": [
        (0, GUARD + READY), (3, (23, 28, -26, 32, 32) + (58, -16, 21, 2, 22)),
        (5, (27, 34, -22, 6, 31) + (66, 6, -6, 2, 53)),
        (7, (29, 31, -21, 13, 37) + (51, -11, 6, 3, 40)), (10, GUARD + READY)],

    # Tight uppercut, hook across the runner's ribs, two quick piston beats.
    "streak": [
        (0, GUARD + READY), (2, LOAD + COIL), (5, (31, 25, -10, 24, 58) + HOOK),
        (7, (32, 26, -9, 17, 54) + HOOK), (10, RIB + FIST), (14, GUARD + READY)],
    "streak_b": [
        (0, GUARD + READY), (3, (35, 25, -23, 10, 37) + COIL),
        (6, (32, 33, -13, 21, 37) + (-27, 1, 53, 0, 1)),
        (9, (20, 29, -18, 54, 45) + (2, -9, 54, 0, 0)),
        (11, RIB + FIST), (14, GUARD + READY)],
    "streak_c": [
        (0, GUARD + READY), (3, (30, 31, -14, 17, 44) + FIST),
        (6, (27, 24, -23, 43, 49) + HOOK), (9, (34, 29, -9, 8, 43) + FIST),
        (11, (32, 27, -13, 22, 47) + COIL), (14, GUARD + READY)],

    # Duck inside the guard and swat out. Shield the temple, shake down.
    # Drop the hand out of danger, then brush it off with the fingertips.
    "near_miss": [
        (0, GUARD + READY), (3, (24, 23, -15, 40, 61) + HOOK),
        (5, (28, 24, -13, 22, 56) + (51, -18, 31, 3, 12)),
        (8, (36, 27, -12, -6, 32) + FAN), (10, (35, 27, -19, 3, 27) + LOOSE),
        (14, GUARD + READY)],
    "near_miss_b": [
        (0, GUARD + READY), (3, (34, 23, -7, 9, 58) + (69, 4, 7, 3, 6)),
        (5, (35, 23, -8, 5, 53) + (72, 1, -6, 5, 11)),
        (8, (34, 29, -22, 2, 25) + (-17, -24, -8, 15, 4)),
        (10, (31, 28, -17, 14, 38) + FAN), (14, GUARD + READY)],
    "near_miss_c": [
        (0, GUARD + READY), (3, (22, 22, -30, 44, 34) + COIL),
        (5, (31, 24, -23, 2, 37) + (-45, -19, 17, 5, 16)),
        (8, (36, 26, -10, -3, 43) + PALM),
        (10, (35, 25, -13, -9, 42) + (63, -9, -10, 9, 19)), (14, GUARD + READY)],

    # Salute the gate. Drive straight up, pull a wide fist down to the
    # shoulder, or roll from a knuckle tap forward into a vertical pump.
    "checkpoint": [
        (0, GUARD + READY), (3, RIB + COIL), (6, (36, 26, -2, 9, 49) + FIST),
        (9, (36, 26, -1, 9, 48) + FIST), (13, RIB + HOOK), (16, GUARD + READY)],
    "checkpoint_b": [
        (0, GUARD + READY), (4, (37, 28, -8, 4, 39) + (-46, -4, 50, 1, 4)),
        (6, (37, 28, -6, 3, 40) + (-43, -1, 54, 0, 2)),
        (9, (29, 23, -15, 29, 58) + HOOK), (12, (27, 24, -14, 34, 59) + HOOK),
        (16, GUARD + READY)],
    "checkpoint_c": [
        (0, GUARD + READY), (3, (26, 38, -20, 17, 31) + (-18, -9, 53, 0, 1)),
        (5, (34, 31, -13, 9, 38) + FIST), (8, (35, 25, -3, 7, 54) + HOOK),
        (11, (34, 25, -4, 11, 52) + HOOK), (13, (31, 27, -14, 21, 46) + FIST),
        (16, GUARD + READY)],
}

# Two arms, left first. In a throw one hand is already falling while
# the other is still clawing for air. A save ends with a palm press and
# a smaller counter-movement to find the runner's centre again.
HIGH = (38, 25, 3, 5, 42)
WIDE = (39, 27, -12, 2, 31)
SKIM = (28, 36, -25, 17, 22)
CLAW = (68, 2, -6, 17, 15)
FLARE = (-61, 8, -14, 13, 3)
PRESS = (-12, -21, -7, 10, 1)

REACTIONS = {
    # Roll right shoulder first, the loose hand comes round over the top.
    "thrown": (
        [(0, LOAD + LOOSE), (3, (34, 34, -25, 6, 22) + PRESS), (5, (38, 26, -5, 0, 36) + PALM),
         (6, HIGH + CLAW), (8, (38, 25, 0, 0, 37) + PALM), (11, WIDE + PRESS), (14, GUARD + READY)],
        [(0, (33, 24, -21, 1, 47) + LOOSE), (3, (38, 24, 3, 2, 44) + FLARE), (5, WIDE + FAN),
         (8, (31, 23, -31, 25, 22) + LOOSE), (11, RIB + PALM), (14, GUARD + READY)]),
    # Wind the other way, left hand wheels down across the chest.
    "thrown_b": (
        [(0, (40, 26, -12, 1, 31) + PRESS), (3, (38, 26, 1, 9, 43) + PALM),
         (6, (35, 24, -11, 17, 48) + CLAW), (9, (19, 29, -25, 45, 35) + COIL),
         (12, (29, 29, -19, 14, 34) + FAN), (14, GUARD + READY)],
        [(0, RIB + COIL), (3, (34, 22, -32, 2, 45) + LOOSE),
         (6, WIDE + FLARE), (8, HIGH + FAN), (11, (32, 27, -14, 1, 44) + PALM),
         (14, GUARD + READY)]),
    # A forward tumble. Reach long, fling wide, then scull a second time.
    "thrown_c": (
        [(0, GUARD + LOOSE), (3, (25, 41, -25, 16, 31) + PRESS),
         (6, WIDE + FAN), (8, HIGH + FLARE), (10, (35, 25, -9, 7, 46) + PALM),
         (14, GUARD + READY)],
        [(0, (33, 25, -16, 6, 43) + COIL), (2, (38, 23, -5, 0, 47) + PALM),
         (5, (33, 33, -25, 3, 22) + PRESS), (8, (35, 23, -24, 5, 48) + LOOSE),
         (11, (37, 25, -10, 3, 42) + CLAW), (14, GUARD + READY)]),

    # Brace forward and level both hands, one palm testing the air first.
    "save": (
        [(0, (35, 25, -11, 14, 44) + CLAW), (4, WIDE + FAN),
         (8, (29, 39, -24, 11, 27) + PRESS), (12, (30, 33, -20, 11, 33) + LOOSE),
         (15, RIB + COIL), (18, GUARD + READY)],
        [(0, RIB + LOOSE), (3, (36, 29, -16, 4, 38) + PALM),
         (6, (26, 40, -25, 15, 26) + PRESS), (9, SKIM + PRESS),
         (13, (32, 32, -19, 12, 34) + FAN), (18, GUARD + READY)]),
    # Catch a sideways stumble with a wide counterweight and a soft rebound.
    "save_b": (
        [(0, LOAD + COIL), (4, SKIM + PRESS), (7, (37, 29, -14, 2, 34) + FAN),
         (10, WIDE + FLARE), (14, (31, 31, -22, 20, 37) + LOOSE), (18, GUARD + READY)],
        [(0, WIDE + FAN), (3, (37, 25, -6, 5, 42) + CLAW),
         (5, (36, 26, -15, 4, 35) + LOOSE),
         (8, (23, 34, -26, 31, 28) + PRESS), (11, (28, 32, -21, 21, 37) + LOOSE),
         (15, RIB + COIL), (18, GUARD + READY)]),
    # Pull both hands in before throwing them out like a tightrope walker.
    "save_c": (
        [(0, SKIM + PRESS), (4, RIB + HOOK), (8, (36, 26, -11, 2, 42) + PALM),
         (11, WIDE + FAN), (14, (32, 31, -21, 12, 30) + PRESS), (18, GUARD + READY)],
        [(0, (36, 25, -12, 4, 43) + FAN), (3, LOAD + COIL),
         (6, WIDE + FLARE), (10, (36, 31, -19, 4, 29) + PRESS),
         (13, (30, 34, -22, 16, 28) + PRESS), (18, GUARD + READY)]),
}

# Lose the grip, then the elbow. The game holds the last sample: leave
# both hands below the picture, with the last few frames spent at rest.
DROP = (26, 19, -62, 22, -12)
LIMP = (17, -24, 3, 6, 8)
FALLEN = (24, DROP + LIMP)
DEATHS = {
    # Recoil, hang at the apex, collapse with the right hand leading.
    "death": (
        [(0, (32, 24, -21, 10, 45) + LOOSE), (4, (38, 24, 3, 2, 42) + FLARE), (7, (38, 25, 4, 6, 38) + FLARE),
         (10, (38, 24, -4, 1, 20) + FAN), (15, (30, 25, -36, 9, -14) + LIMP),
         (21, DROP + LIMP), FALLEN],
        [(0, (28, 23, -20, 40, 50) + COIL), (5, (39, 23, 2, 0, 46) + PALM), (7, HIGH + CLAW),
         (11, (37, 23, -25, 1, 13) + LOOSE), (18, DROP + LIMP), FALLEN]),
    # Spin out sideways. Left hand slips, right makes a last futile grab.
    "death_b": (
        [(0, RIB + LOOSE), (3, WIDE + CLAW), (6, (40, 23, -18, -11, 17) + PALM),
         (11, (35, 20, -47, 5, -9) + LIMP), (16, DROP + LIMP), FALLEN],
        [(0, GUARD + READY), (4, (26, 38, -23, 22, 28) + PRESS),
         (7, (38, 26, -10, 0, 40) + FAN), (11, (35, 24, -5, 9, 49) + HOOK),
         (14, (33, 27, -15, 11, 18) + LOOSE), (21, DROP + LIMP), FALLEN]),
    # Buckle forward. The knuckles turn under and slide out of sight.
    "death_c": (
        [(0, GUARD + READY), (3, RIB + FIST), (7, (33, 35, -15, 17, 34) + LOOSE),
         (10, (36, 32, -14, 9, 18) + FLARE), (15, (31, 26, -35, 6, -20) + PRESS),
         (22, DROP + LIMP), FALLEN],
        [(0, GUARD + COIL), (4, (38, 25, -9, 2, 40) + FAN),
         (7, (38, 32, -16, 5, 19) + PRESS), (11, (28, 27, -38, 27, -18) + LIMP),
         (18, DROP + LIMP), FALLEN]),
}

# Finish on the same clock whatever the star count. One long exhale,
# a double pump, then three punches alternating across the screen.
CROWN = (37, 26, 6, 5, 42)
PUMP = (36, 25, 3, 5, 42)
CHAMBER = (28, 23, -20, 34, 51)
RAISE = (35, 26, -7, 16, 51)
DRIVE = (32, 35, -15, 14, 34)
START = (0, GUARD + READY)
END = (45, GUARD + READY)

FINISHES = {
    # One star: a right lift and shake out, a left hook and long sigh,
    # or a late rally with one glove pressed to the runner's chest.
    "finish1": (
        [START, (9, RIB + FIST), (19, RIB + COIL), (26, SKIM + PRESS),
         (31, LOAD + LOOSE), (39, GUARD + COIL), END],
        [START, (5, LOAD + COIL), (12, RAISE + FIST), (17, (35, 26, -6, 16, 52) + FIST),
         (24, RIB + HOOK), (28, (32, 28, -21, 11, 31) + FAN),
         (32, RIB + LOOSE), (36, (29, 27, -22, 21, 41) + LOOSE), END]),
    "finish1_b": (
        [START, (7, (33, 27, -26, 10, 33) + LOOSE), (13, (35, 30, -10, 12, 37) + FIST),
         (18, (30, 24, -11, 28, 58) + HOOK), (23, (29, 24, -12, 30, 56) + HOOK),
         (32, LOAD + LOOSE), (39, GUARD + COIL), END],
        [START, (8, SKIM + PRESS), (16, LOAD + LOOSE), (23, RIB + COIL),
         (31, (32, 30, -24, 15, 31) + LOOSE), (38, GUARD + READY), END]),
    "finish1_c": (
        [START, (6, (20, 26, -23, 50, 44) + HOOK), (20, RIB + FIST),
         (28, (24, 24, -24, 45, 42) + COIL), (33, LOAD + LOOSE), END],
        [START, (6, SKIM + PRESS), (11, LOAD + LOOSE), (15, RIB + COIL),
         (20, (35, 26, -4, 6, 46) + (-25, -5, 54, 0, 2)), (24, RAISE + FIST),
         (31, RIB + COIL), (36, (31, 28, -23, 10, 37) + LOOSE), END]),

    # Two stars: both elbows pull down twice, a pair of left pumps with
    # an answering right, or two hooks that start wide and finish high.
    "finish2": (
        [START, (5, LOAD + COIL), (10, RAISE + FIST), (12, RAISE + FIST),
         (17, CHAMBER + HOOK), (22, PUMP + FIST), (26, PUMP + FIST),
         (32, CHAMBER + HOOK), (37, LOAD + LOOSE), END],
        [START, (4, LOAD + COIL), (9, RAISE + HOOK), (11, RAISE + HOOK),
         (16, CHAMBER + FIST), (21, PUMP + HOOK), (25, PUMP + HOOK),
         (31, CHAMBER + FIST), (36, (32, 28, -22, 18, 37) + LOOSE), END]),
    "finish2_b": (
        [START, (5, CHAMBER + COIL), (10, PUMP + HOOK), (14, RAISE + HOOK),
         (18, LOAD + FIST), (23, CROWN + FIST), (28, CROWN + FIST),
         (34, RAISE + HOOK), (38, RIB + LOOSE), END],
        [START, (7, (30, 25, -24, 27, 46) + COIL), (13, DRIVE + FIST),
         (18, RIB + FIST), (24, (26, 23, -21, 40, 55) + HOOK),
         (30, RAISE + FIST), (35, RIB + HOOK), (40, LOAD + LOOSE), END]),
    "finish2_c": (
        [START, (4, (33, 26, -21, 10, 35) + COIL), (9, DRIVE + FIST),
         (13, (29, 25, -13, 29, 54) + HOOK), (17, RIB + FIST),
         (23, (38, 29, -4, 5, 37) + FIST), (28, RAISE + HOOK),
         (33, RIB + FIST), (38, LOAD + LOOSE), END],
        [START, (6, DRIVE + FIST), (10, (30, 25, -12, 28, 55) + HOOK),
         (15, RIB + HOOK), (21, (37, 28, -3, 7, 39) + FIST), (26, RAISE + HOOK),
         (30, RIB + FIST), (36, SKIM + PRESS), (40, GUARD + LOOSE), END]),

    # Three stars: right-left-right rising punches, a left-led sprint
    # into a held overhead strike, or a wide hook, jab and uppercut.
    "finish3": (
        [START, (7, RIB + HOOK), (10, LOAD + FIST), (16, PUMP + FIST),
         (18, PUMP + FIST), (24, LOAD + HOOK), (29, RIB + FIST),
         (35, DRIVE + FIST), (39, RIB + LOOSE), END],
        [START, (4, LOAD + COIL), (9, RAISE + HOOK), (11, RAISE + HOOK),
         (17, LOAD + FIST), (21, (30, 23, -20, 37, 50) + COIL), (26, CROWN + FIST),
         (31, CROWN + FIST), (37, RAISE + HOOK), (41, RIB + LOOSE), END]),
    "finish3_b": (
        [START, (4, LOAD + FIST), (8, PUMP + FIST), (11, RAISE + HOOK),
         (16, (29, 22, -31, 33, 43) + COIL), (21, (37, 31, -15, 6, 35) + FIST),
         (25, CROWN + HOOK), (32, CROWN + HOOK), (35, (36, 26, -7, 16, 48) + FIST), (38, RIB + FIST),
         (41, LOAD + LOOSE), END],
        [START, (6, DRIVE + FIST), (9, LOAD + HOOK), (15, CROWN + HOOK),
         (18, PUMP + FIST), (23, LOAD + FIST), (28, RIB + HOOK),
         (34, (31, 28, -16, 19, 44) + FIST), (39, SKIM + PRESS), END]),
    "finish3_c": (
        [START, (5, RIB + COIL), (11, (33, 23, -28, 20, 39) + FIST),
         (16, (37, 32, -15, 8, 35) + FIST), (20, (39, 27, 0, 5, 41) + FIST),
         (25, RIB + HOOK), (30, LOAD + FIST), (36, RIB + COIL), END],
        [START, (5, (36, 30, -18, 6, 34) + FIST), (9, PUMP + FIST),
         (13, (30, 24, -12, 27, 57) + HOOK), (18, LOAD + COIL),
         (24, (28, 22, -23, 31, 56) + HOOK), (29, CROWN + HOOK),
         (34, CROWN + HOOK), (38, RAISE + FIST), (42, RIB + LOOSE), END]),
}

TRACKS = {name: (None, keys) for name, keys in REWARDS.items()}
TRACKS.update(REACTIONS)
TRACKS.update(DEATHS)
TRACKS.update(FINISHES)
CLIPS = {name: right[-1][0] for name, (_, right) in TRACKS.items()}
CLIPS["kill_switch_hold"] = 60
LOOPS = ["kill_switch_hold"]
SUSTAINED = []
RIGHT_ONLY = list(REWARDS)
STARTS = {name: ("idle", 0) for name in REWARDS}
ENDS = {name: ("idle", 0) for name in TRACKS if name not in DEATHS}
PLACEHOLDER = []


def pose(glove, skeleton, clip, t):
    if clip == "kill_switch_hold":
        case_hold(glove, skeleton, t)
        return
    keys = TRACKS[clip][glove.sign > 0]
    if keys is None or (t == 0 and clip in STARTS) or (t == 1 and clip in ENDS):
        core.anchor(glove, skeleton, "idle", 0)
        return

    frame = t * CLIPS[clip]
    weight = 0
    if clip in STARTS:
        weight = 1 - core.ease(frame / 2)
    if clip in ENDS:
        weight = max(weight, 1 - core.ease((CLIPS[clip] - frame) / 3))
    if weight:
        anchor = core.anchor(glove, skeleton, "idle", 0)

    beat = mark(keys, frame)
    roll, bend, curl, spread, lead = beat[5:]
    arm_and_hand(glove, skeleton, beat[:5], (0, 0, roll, curl, spread), lead)
    # The bind pose bends the wrist. Straighten along the sleeve first,
    # then flex on the palm's own hinge so a rolled fist still drives true.
    arm = skeleton.pose.bones[glove.named("arm")].bone
    straight = glove.direction((0, 1, 0)).rotation_difference(arm.tail_local - arm.head_local)
    hinge = glove.direction((1, 0, 0)) * glove.sign
    core.turn(skeleton.pose.bones[glove.named("hand")], straight @ Quaternion(hinge, radians(bend)))
    if weight:
        core.mix(glove, skeleton, anchor, weight)
