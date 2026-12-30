"""Guards, roof balance and the runner's footfall-driven pumps and punches."""
from math import cos, radians, sin, tau

from mathutils import Quaternion, Vector

from hands_clips.core import apply, ease, turn
from rig import translate

FRAMES = {"idle": 90, "ride": 72, "jog": 24, "run": 18, "surge1": 18,
          "surge2": 18, "surge3": 16, "sprint": 16}
CLIPS = {name + take: frames for name, frames in FRAMES.items() for take in ("", "_b", "_c")}
LOOPS = list(CLIPS)
SUSTAINED = list(CLIPS)


def direction(side, pitch, inward):
    pitch, inward = radians(pitch), radians(inward)
    return Vector((-side * cos(pitch) * sin(inward), cos(pitch) * cos(inward), sin(pitch)))


def place(glove, skeleton, wrist, pitch, inward, hand_pitch, twist, curl):
    """Place the hidden elbow one forearm length behind the wrist."""
    side = glove.sign
    # Start with the shared finger curls and thumb opposition. Then solve the
    # arm and hand in camera space to keep the elbow beyond the screen edge.
    apply(glove, skeleton, (0, 0, 0, 0, 4, 0, curl), follow=False)
    arm = skeleton.pose.bones[glove.named("arm")]
    hand = skeleton.pose.bones[glove.named("hand")]
    rest_forearm = arm.bone.tail_local - arm.bone.head_local
    forearm = rest_forearm.rotation_difference(direction(side, pitch, inward))
    palm_axis = direction(side, hand_pitch, inward + 6)
    aim = glove.direction((0, 1, 0)).rotation_difference(palm_axis)
    palm = Quaternion(palm_axis, radians(twist * side)) @ aim
    wrist_position = Vector((side * wrist[0], wrist[1], wrist[2]))
    turn(arm, forearm)
    translate(arm, wrist_position - forearm @ rest_forearm - arm.bone.head_local)
    turn(hand, forearm.inverted() @ palm)


def relax_finger(glove, skeleton, digit, degrees):
    joint = skeleton.pose.bones[glove.named(f"{digit}_2")]
    hinge = glove.direction((1, 0, 0)) * glove.sign
    local_axis = joint.bone.matrix_local.to_quaternion().inverted() @ hinge
    joint.rotation_quaternion @= Quaternion(local_axis, radians(degrees))


def guard(glove, skeleton, t):
    side = glove.sign
    breath = sin(tau * t)
    weight = (1 - cos(tau * t)) * .5
    forward_hand = side == 1
    wrist = (.267 - side * .010 * weight,
             (.287 if forward_hand else .251) + side * .006 * weight + .003 * breath,
             (-.227 if forward_hand else -.259) + side * .004 * weight + .003 * breath)
    fingers = 43 + (3 if forward_hand else 0) + 3 * sin(tau * t - .45 * side)
    place(glove, skeleton, wrist, 45 + side * 2 * weight, 24, 32 + 2 * breath,
          24 + side * 3 * weight, fingers)
    relax_finger(glove, skeleton, "index", 5 * side * weight)
    relax_finger(glove, skeleton, "pinky", 3 * breath - 3 * side * weight)


def pulse(t, centre, width):
    """A soft accent that can straddle the loop join."""
    return ease(1 - abs((t - centre + .5) % 1 - .5) / width)


def idle(glove, skeleton, clip, t):
    side = glove.sign
    breath = sin(tau * t)
    if clip == "idle":
        # Preserve the relaxed guard at frame zero used by one-shot anchors.
        guard(glove, skeleton, t)
    elif clip == "idle_b":
        # Uncurl one glove at a time, thumb turning out to inspect the grip.
        beat = .30 if side == 1 else .68
        show = pulse(t, beat, .25)
        flex = pulse(t, beat + .04, .17)
        wrist = (.264 - .067 * show, .277 + .040 * show, -.245 + .017 * show + .006 * breath)
        place(glove, skeleton, wrist, 43 + 8 * show, 24 + 15 * show, 31 - 10 * flex,
              22 - 42 * show, 44 - 45 * flex)
        relax_finger(glove, skeleton, "index", 10 * pulse(t, beat, .15))
        relax_finger(glove, skeleton, "pinky", -7 * flex)
    else:
        # Exhale, let both elbows drop, then bring the left guard up first.
        drop = pulse(t, .38, .34)
        set_guard = pulse(t, .68 + side * .055, .23)
        wrist = (.267 + .039 * drop - .043 * set_guard,
                 .274 - .038 * drop + .043 * set_guard,
                 -.241 - .052 * drop + .015 * set_guard + .005 * breath)
        place(glove, skeleton, wrist, 44 - 15 * drop + 12 * set_guard, 26 - 9 * drop,
              30 - 14 * drop + 10 * set_guard, 24 + 12 * set_guard, 41 - 20 * drop + 14 * set_guard)
        relax_finger(glove, skeleton, "index", 9 * drop)


def ride(glove, skeleton, clip, t):
    # Both arms follow the roof, with a little give on the trailing side.
    side = glove.sign
    bank = sin(tau * t)
    load = side * bank
    heave = sin(2 * tau * t - .38 * side)
    if clip == "ride":
        # Ride the bend with loose, spread hands. Lift the outside glove.
        wrist = (.333 + .063 * load, .318 + .027 * load,
                 -.270 + .046 * load + .009 * heave)
        place(glove, skeleton, wrist, 36 + 3 * load, 14 - 12 * load, 18 - 6 * load,
              10 + 17 * load, 7 + 6 * heave)
        relax_finger(glove, skeleton, "index", 6 - 4 * load)
    elif clip == "ride_b":
        # Countersteer. One glove scoops across the ribs as the other opens.
        reach = pulse(t, .31 if side == -1 else .78, .26)
        wrist = (.282 + .083 * load, .264 + .083 * reach,
                 -.254 + .026 * reach + .011 * heave)
        place(glove, skeleton, wrist, 43 + 3 * reach, 25 - 18 * load, 26 - 8 * reach,
              25 + 24 * load, 36 - 33 * reach)
        relax_finger(glove, skeleton, "pinky", 7 * heave)
    else:
        # The suspension kicks twice. Catch the first bump on closed fists,
        # yield to the second, then release the knuckles as the roof settles.
        delay = side * .018
        kick = pulse(t, .29 + delay, .13) + .6 * pulse(t, .57 - delay, .11)
        give = pulse(t, .415 + delay, .12) + .6 * pulse(t, .68 - delay, .15)
        brace = pulse(t, .416, .39)
        wrist = (.294 + .028 * load - .038 * kick + .038 * give,
                 .280 + .057 * kick - .025 * give, -.249 + .020 * kick - .048 * give)
        place(glove, skeleton, wrist, 43 + 8 * kick - 8 * give, 23 - 7 * load,
              27 + 9 * kick, 21 + 12 * give, 25 + 29 * brace)
        relax_finger(glove, skeleton, "index", 7 * (1 - brace))


# Right glove at four beats of a stride: strike, pull across, hip, drive up.
# Wrist (out, forward, height) in cm, forearm pitch and inward yaw, palm
# pitch, roll and finger curl in degrees. The return takes a different path
# through the picture from the drive, even at constant speed.
GAITS = {
    # Jog: loose pendulum, low skimming flick, bouncy knuckles up.
    "jog": (
        (24, 31, -23, 48, 26, 29, 24, 40),
        (19, 26, -28, 35, 30, 20, 32, 33),
        (26, 18, -34, 15, 16, 14, 22, 28),
        (31, 27, -27, 36, 14, 24, 17, 35)),
    "jog_b": (
        (29, 32, -25, 34, 14, 14,  8, 22),
        (32, 26, -29, 27, 10, 10,  2, 14),
        (24, 16, -36, 14, 18,  8, 18, 34),
        (21, 28, -28, 40, 28, 26, 31, 30)),
    "jog_c": (
        (21, 29, -22, 55, 33, 39, 37, 46),
        (24, 24, -26, 48, 23, 35, 24, 38),
        (29, 17, -38, 19, 12, 12, 17, 30),
        (33, 27, -30, 35, 20, 23, 29, 42)),

    # Run: tight pump, elbow out and fist across, thumb up on the return.
    "run": (
        (22, 35, -23, 57, 25, 44, 29, 61),
        (16, 28, -28, 43, 29, 32, 37, 50),
        (29, 10, -46,  1, 15,  3, 24, 42),
        (32, 29, -31, 38, 18, 24, 17, 48)),
    "run_b": (
        (17, 33, -23, 56, 42, 38, 15, 62),
        (26, 27, -29, 37, 21, 22,  7, 42),
        (33, 12, -44,  7, 14,  3, 19, 35),
        (35, 28, -26, 47, 30, 33, 36, 52)),
    "run_c": (
        (28, 36, -23, 49, 12, 31, 44, 59),
        (32, 30, -27, 43, 11, 34, 34, 45),
        (25, 10, -45,  5, 22,  6, 22, 36),
        (20, 26, -32, 37, 32, 30, 40, 49)),

    # Flow 1: drive the elbow back low, scoop up from the hip. Tight lift,
    # flared elbow with a palm turn, then a close-in uppercut.
    "surge1": (
        (21, 34, -24, 65, 20, 54, 32, 63),
        (19, 30, -26, 56, 24, 46, 42, 46),
        (32,  6, -50, -7, 12, -2, 23, 36),
        (33, 25, -35, 29, 15, 21, 20, 51)),
    "surge1_b": (
        (29, 33, -23, 61, 32, 46, 10, 58),
        (35, 25, -35, 28, 20, 13, 22, 36),
        (36,  7, -49, -5, 14, -3, 29, 31),
        (22, 30, -26, 52, 40, 42, 41, 49)),
    "surge1_c": (
        (17, 31, -23, 70, 34, 56, 47, 62),
        (31, 28, -26, 49, 18, 32, 40, 48),
        (27,  6, -51, -6, 16,  1, 19, 39),
        (19, 24, -34, 46, 38, 37, 27, 52)),

    # Flow 2: brief straight jabs. Knuckles roll over at extension, then
    # pull into guard. Cross the body on B, punch out from the ribs on C.
    "surge2": (
        (20, 43, -23, 34, 13, 13,  4, 63),
        (25, 29, -25, 48, 24, 35, 30, 47),
        (28,  9, -47,  0, 16,  3, 28, 33),
        (28, 24, -30, 34, 18, 24, 38, 47)),
    "surge2_b": (
        (14, 41, -23, 35, 26, 18, -9, 61),
        (17, 27, -29, 43, 33, 29, 10, 49),
        (32,  7, -48, -3, 16,  5, 25, 38),
        (35, 30, -26, 38, 19, 21, 26, 52)),
    "surge2_c": (
        (29, 42, -22, 33,  5, 12, 30, 62),
        (34, 28, -24, 44, 13, 30, 18, 45),
        (29,  8, -48, -4, 18,  1, 10, 33),
        (19, 26, -32, 44, 32, 31, 25, 52)),

    # Flow 3: sweep through the strike. Hook in over the top, swing the
    # elbow wide on the backswing, then wind up low for a rising hook.
    "surge3": (
        (22, 38, -24, 49, 38, 31, 13, 62),
        (13, 28, -27, 41, 42, 24, -3, 46),
        (33,  7, -50, -4, 18,  3, 17, 37),
        (41, 29, -28, 42, 11, 32, 31, 50)),
    "surge3_b": (
        (31, 36, -23, 49, 16, 30, 38, 60),
        (42, 27, -30, 31,  7, 15, 20, 42),
        (34,  8, -51, -6, 12,  1,  9, 31),
        (14, 30, -26, 48, 46, 36, 20, 49)),
    "surge3_c": (
        (15, 36, -24, 58, 44, 43, 40, 63),
        (25, 32, -25, 48, 33, 31, 16, 51),
        (35,  6, -51, -5, 11,  3, 16, 37),
        (43, 23, -34, 31, 14, 17, 32, 51)),

    # Full Flow: punch through with the whole arm, cut the air with a
    # straight blade, or snap an open hand shut and flick it out on recoil.
    "sprint": (
        (16, 45, -24, 34, 12, 14,  6, 63),
        (25, 31, -25, 45, 23, 30, 29, 48),
        (33,  6, -52, -6, 14,  1, 22, 35),
        (36, 26, -33, 34, 14, 19, 34, 52)),
    "sprint_b": (
        (25, 40, -25, 48, 21, 31, 30, -9),
        (13, 29, -28, 39, 33, 29, 41, -5),
        (34,  6, -53, -7, 11, -5, 16, 12),
        (38, 28, -33, 33, 10, 17, 18, -5)),
    "sprint_c": (
        (31, 44, -24, 35,  8, 16, 33, 62),
        (38, 28, -28, 37, 13, 16, 10,  2),
        (31,  6, -51, -5, 18, -3, 15, 13),
        (17, 30, -27, 45, 31, 28, 32, 42)),
}
STRIDE = list(GAITS)


def arc(values, phase):
    """Periodic monotone cubic for one channel. A fist can keep moving
    sideways through the reversal without overshooting its forward peak."""
    def slope(a, b):
        return 2 * a * b / (a + b) if a * b > 0 else 0

    beat = (phase % 1) * 4
    i = int(beat)
    u = beat - i
    a, b, c, d = (values[(i + j) % 4] for j in (-1, 0, 1, 2))
    return (b + (c - b) * ease(u)
            + u * (1 - u) * ((1 - u) * slope(b - a, c - b) - u * slope(c - b, d - c)))


def tuck_thumb(glove, skeleton, curl):
    # On a blade the thumb lies beside the index. As the glove closes it
    # wraps around the outside of the fingers, tip last. Directions are
    # relative to the palm, so the opposition survives a rolling punch.
    blade = ((-22, 26, -4), (-13, 34, -3), (0, 27, 4))
    fist = ((-21, 23, -17), (-3, 25, -26), (21, 13, -12))
    parent = Quaternion()
    for i, (open_axis, shut_axis) in enumerate(zip(blade, fist)):
        bone = skeleton.pose.bones[glove.named(f"thumb_{i + 1}")]
        axis = glove.direction(open_axis).lerp(glove.direction(shut_axis), ease((curl - 5 * i) / 44))
        swing = (bone.bone.tail_local - bone.bone.head_local).rotation_difference(axis)
        turn(bone, parent.inverted() @ swing)
        parent = swing


def stride(glove, skeleton, clip, t):
    phase = t + (.5 if glove.sign < 0 else 0)
    # Short jabs snap out from guard. Hold a power punch longer. The timing
    # change is zero at both footfalls and both hand exchanges.
    if clip.startswith("surge2"):
        phase += .033 * sin(2 * tau * phase)
    elif clip.startswith("sprint"):
        phase -= .018 * sin(2 * tau * phase)

    # The elbow leads, the wrist rolls through the beat and the fingertips
    # follow. Offset rotations by fractions of a frame, never wrist travel.
    leads = (0, 0, 0, .30, .30, -.25, -.25, -.55)
    channels = zip(*GAITS[clip])
    x, y, z, pitch, inward, palm, roll, curl = (
        arc(values, phase + lead / CLIPS[clip]) for values, lead in zip(channels, leads, strict=True)
    )
    place(glove, skeleton, (x / 100, y / 100, z / 100), pitch, inward, palm, roll, curl)
    tuck_thumb(glove, skeleton, curl)
    relax_finger(glove, skeleton, "index", 3 * sin(tau * phase))
    relax_finger(glove, skeleton, "pinky", -4 * sin(tau * (phase - 1 / CLIPS[clip])))


def pose(glove, skeleton, clip, t):
    t %= 1
    if clip in STRIDE:
        stride(glove, skeleton, clip, t)
    elif clip.startswith("ride"):
        ride(glove, skeleton, clip, t)
    else:
        idle(glove, skeleton, clip, t)
