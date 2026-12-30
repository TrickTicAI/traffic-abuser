"""The runner balances, commits to a roof, then braces for contact."""
from math import cos, pi, radians, sin, tau
from typing import NamedTuple

from mathutils import Matrix, Quaternion, Vector

from hands_clips import core
from rig import translate

FRAMES = {"jump": 12, "coyote": 13, "slide_jump": 14, "double_jump": 14,
          "air": 24, "reach": 24, "fall": 30, "land_soft": 7, "land": 10, "land_hard": 14}
TAKES = {name + suffix: (name, i) for name in FRAMES for i, suffix in enumerate(("", "_b", "_c"))}
CLIPS = {name: FRAMES[move] for name, (move, _) in TAKES.items()}
LOOPS = [name for name, (move, _) in TAKES.items() if move in ("air", "reach", "fall")]
SUSTAINED = LOOPS
ADDITIVE = [name for name, (move, _) in TAKES.items() if move.startswith("land")]
STARTS = {name: ("slide" if move == "slide_jump" else "air", 0)
          for name, (move, _) in TAKES.items() if move in ("slide_jump", "coyote", "double_jump")}
ENDS = {name: ("air", 0) for name in CLIPS if name not in LOOPS and name not in ADDITIVE}


def direction(side, yaw, pitch):
    """Unit vector in camera space; positive yaw is away from the runner's centre."""
    yaw, pitch = radians(yaw), radians(pitch)
    return Vector((side*sin(yaw)*cos(pitch), cos(yaw)*cos(pitch), sin(pitch)))


def spread(glove, skeleton, degrees, ripple=0, phase=0):
    """Fan at the knuckles. The longer fingers yield first in the slipstream."""
    normal = glove.direction((0, 0, 1)) * glove.sign
    across = glove.direction((1, 0, 0)) * glove.sign
    for j, (digit, fan) in enumerate((("index", .77), ("middle", .22), ("ring", -.26), ("pinky", -1))):
        for joint, bend in enumerate((.38, .85, .72), start=1):
            bone = skeleton.pose.bones[glove.named(f"{digit}_{joint}")]
            rest = bone.bone.matrix_local.to_quaternion()
            flex = Quaternion(across, radians(ripple * bend * sin(phase - .43*j - .24*joint)))
            if joint == 1:
                flex = Quaternion(normal, radians(degrees*fan)) @ flex
            bone.rotation_quaternion = rest.inverted() @ flex @ rest @ bone.rotation_quaternion


def place(glove, skeleton, wrist, sleeve, palm, curl, fan, ripple=0, phase=0, twist=0):
    """Place the wrist in metres, aim the fixed length sleeve up from its hidden elbow,
    and aim the palm independently. Angles are yaw, pitch, and (for the palm) roll.
    """
    core.apply(glove, skeleton, (0, 0, 0, 0, 0, 0, curl), follow=False)
    side = glove.sign
    arm = skeleton.pose.bones[glove.named("arm")]
    forearm = arm.bone.tail_local - arm.bone.head_local
    target = direction(side, *sleeve)
    swing = forearm.rotation_difference(target)
    if twist:
        swing = Quaternion(target, radians(side*twist)) @ swing
    out, depth, height = wrist
    elbow = Vector((side*out, depth, height)) - target*forearm.length
    core.turn(arm, swing)
    translate(arm, elbow - arm.bone.head_local)

    forward = direction(side, *palm[:2])
    across = forward.cross(Vector((0, 0, 1))).normalized()
    across = Quaternion(forward, radians(side*palm[2])) @ across
    target_basis = Matrix((across, forward, across.cross(forward))).transposed()
    rest_basis = Matrix((glove.direction((1, 0, 0))*side, glove.direction((0, 1, 0)),
                         glove.direction((0, 0, 1)))).transposed()
    hand = skeleton.pose.bones[glove.named("hand")]
    core.turn(hand, swing.inverted() @ target_basis.to_quaternion() @ rest_basis.to_quaternion().inverted())
    spread(glove, skeleton, fan, ripple, phase)


class Mark(NamedTuple):
    wrist: tuple     # out, forward, up from the eye in metres
    sleeve: tuple    # yaw and pitch from elbow to wrist
    palm: tuple      # yaw, pitch and roll of the knuckles
    curl: float
    fan: float = 0
    twist: float = 0


def arc(glove, skeleton, frame, keys, bow):
    """Curve out on the drive and in on the return. Lead with the sleeve,
    follow with the knuckles and then the tips, all meeting at the mark."""
    for (start, a), (end, b) in zip(keys, keys[1:]):
        if frame <= end:
            break
    u = min(1, max(0, (frame-start)/(end-start)))
    swing = core.ease(u)
    lag = u*(1-u)*min(1, 2.4/(end-start))
    elbow, hand, grip = core.ease(u+.4*lag), core.ease(u-.5*lag), core.ease(u-lag)

    def between(x, y, weight):
        return tuple(p+(q-p)*weight for p, q in zip(x, y))

    x, y, z = between(a.wrist, b.wrist, swing)
    bend = sin(pi*swing)
    x += bow*bend*((b.wrist[1]-a.wrist[1]) + (b.wrist[2]-a.wrist[2]))
    z += .10*bend*(b.wrist[1]-a.wrist[1])
    fan = a.fan + (b.fan-a.fan)*grip
    place(glove, skeleton, (x, y, z), between(a.sleeve, b.sleeve, elbow),
          between(a.palm, b.palm, hand), a.curl+(b.curl-a.curl)*grip, fan,
          ripple=4*fan/(16+3*glove.sign), phase=2*tau*frame/keys[-1][0]+.7*glove.sign,
          twist=a.twist+(b.twist-a.twist)*elbow)


def open_hand(side):
    # The original frame zero. Wall kicks and air dash also land on this pose.
    return Mark((.300+.029*side, .303, -.238), (-34-5*side, 39),
                (-32+8*side, 6, -9+8*side), -10, 16+3*side)


# Gather by the ribs, uppercut, high outside hook, then release the fingers.
LOW = Mark((.287, .206, -.310), (-34, 48), (-25, 28, -22), 33)
GUARD = Mark((.249, .282, -.211), (-42, 47), (-43, 29, -26), 49, twist=-12)
HIGH = Mark((.389, .288, -.025), (-19, 46), (-8, 62, -48), 60, twist=-30)
HOOK = Mark((.407, .309, -.083), (-25, 36), (-25, 46, -8), 56, twist=10)
LIFT = Mark((.343, .354, -.139), (-23, 35), (-16, 30, -27), 57, twist=-15)
FREE = Mark((.392, .316, -.153), (-16, 31), (-9, 20, -34), -8, 17, -19)
SCOOP = Mark((.229, .349, -.312), (-29, 24), (-32, -4, -46), -12, 14, -26)
SKIM = Mark((.382, .240, -.339), (-22, 30), (-8, 4, -12), -9, 18)


def jump(side, take):
    # A two-fist launch, a single rising right with a tucked left, a wide
    # left hook with the other arm following through in front.
    if take == 0:
        return [(0, GUARD), (1.5, LOW), (6+.5*side, HIGH), (8, HOOK)]
    if take == 1:
        if side > 0:
            return [(0, LOW), (5, HIGH), (7, HIGH), (9, FREE)]
        return [(0, GUARD), (3, LOW), (7, GUARD), (9, LIFT)]
    if side < 0:
        return [(0, LOW), (4.5, HOOK), (7, HIGH), (9, FREE)]
    return [(0, GUARD), (3.5, LOW), (8, LIFT)]


def coyote(side, take):
    # One hand misses the edge. The other steadies the body while the
    # scooping fingers close. On a big save both hands claw back together.
    if take == 2:
        return [(0, open_hand(side)), (3+.5*side, SKIM), (5+.5*side, SCOOP),
                (9+.5*side, HOOK)]
    if side == (-1 if take == 0 else 1):
        return [(0, open_hand(side)), (3, SCOOP), (5, LOW),
                (9, HIGH if take == 0 else LIFT)]
    return [(0, open_hand(side)), (3, FREE), (7, GUARD if take == 0 else HOOK),
            (9, GUARD)]


def slide_jump(side, take):
    # Peel the low hand off the roof. Swing it out past the hip, slash
    # diagonally in, or push off with both hands before snapping them up.
    if take == 2:
        return [(2, SKIM), (4, LOW), (8+.75*side, HIGH), (10, FREE)]
    if side < 0:
        if take == 0:
            return [(2, SKIM), (7, HOOK), (9, FREE)]
        return [(2, SCOOP), (6, LIFT), (9, HIGH)]
    if take == 0:
        return [(2, GUARD), (5, LOW), (9, LIFT)]
    return [(2, LOW), (6, HOOK), (9, GUARD)]


def double_jump(side, take):
    # Offset by three frames so the second punch reads over the recoil of
    # the first. A straight one-two, a wide return, then a high-low switch.
    lead = 1 if take == 1 else -1
    if side == lead:
        peak = (HIGH, HOOK, HIGH)[take]
        back = (GUARD, FREE, LOW)[take]
        return [(0, open_hand(side)), (2, LOW), (6, peak), (7, peak), (11, back)]
    peak = (HIGH, HIGH, HOOK)[take]
    return [(0, open_hand(side)), (2, GUARD), (5, LOW), (9.5, peak), (10, peak)]


LAUNCH = {"jump": jump, "coyote": coyote, "slide_jump": slide_jump, "double_jump": double_jump}


def launch(glove, skeleton, clip, move, take, frame):
    side = glove.sign
    start = core.anchor(glove, skeleton, *STARTS[clip]) if move == "slide_jump" and frame < 2 else None
    marks = LAUNCH[move](side, take)
    arc(glove, skeleton, frame, [*marks, (CLIPS[clip], open_hand(side))],
        bow=(.12, -.09, .19)[take])
    if start:
        core.mix(glove, skeleton, start, 1-core.ease(frame/2))


# Keep both flight rhythms on the same clock so the long jump can grow
# out of the short one. Knuckles pass across the lower corners of the HUD.
PUMP = Mark((.203, .337, -.205), (-36, 39), (-39, 24, -42), 57, twist=-23)
WIDE = Mark((.358, .356, -.207), (-31, 35), (-46, 20, -4), 58)
DRAW = Mark((.327, .201, -.327), (-36, 50), (-26, 28, -31), 44, twist=-15)
JAB = Mark((.203, .422, -.211), (-18, 27), (-8, 8, 6), 61, twist=12)
CROSS = Mark((.155, .371, -.206), (-30, 27), (-32, 9, -24), 60, twist=-12)
REACH = Mark((.260, .409, -.240), (-18, 30), (-21, 6, -13), -10, 15)
FAN = Mark((.372, .314, -.249), (-9, 31), (2, 12, -27), -13, 24, -12)


def balance(side, take):
    palm = open_hand(side)
    if take == 0:
        # Right then left, pulling each fist back to the ribs before opening.
        if side > 0:
            keys = [(3, DRAW), (7, PUMP), (12, DRAW), (18, FAN)]
        else:
            keys = [(6, FAN), (10, DRAW), (15, PUMP), (19, GUARD)]
    elif take == 1:
        # Scoop from outside to inside, leading with the left.
        if side < 0:
            keys = [(2, LOW), (6, WIDE), (9, PUMP), (14, DRAW), (20, REACH)]
        else:
            keys = [(5, REACH), (9, LOW), (14, WIDE), (17, PUMP), (21, FAN)]
    else:
        # Both fists drive together, then one last short right.
        keys = [(3, LOW), (7+.5*side, PUMP), (11, DRAW)]
        keys += [(16, WIDE), (20, REACH)] if side > 0 else [(17, FAN), (21, REACH)]
    return [(0, palm), *keys, (FRAMES["air"], palm)]


def reach(side, take):
    # Full extension versus a close guard, a pair of crossing hooks, or
    # two quick right jabs and a long left that opens to find the roof.
    end = FRAMES["reach"]
    if take == 0:
        if side > 0:
            return [(0, DRAW), (6, JAB), (8, JAB), (13, DRAW), (19, GUARD), (end, DRAW)]
        return [(0, GUARD), (7, DRAW), (14, JAB), (17, REACH), (22, LOW), (end, GUARD)]
    if take == 1:
        if side < 0:
            return [(0, LOW), (4, WIDE), (7, CROSS), (12, DRAW), (18, GUARD), (end, LOW)]
        return [(0, GUARD), (7, DRAW), (13, WIDE), (16, CROSS), (21, LOW), (end, GUARD)]
    if side > 0:
        return [(0, LOW), (5, JAB), (9, GUARD), (13, CROSS), (18, DRAW), (21, GUARD), (end, LOW)]
    return [(0, FAN), (5, GUARD), (11, LOW), (18, JAB), (21, REACH), (end, FAN)]


def brace(glove, skeleton, take, phase):
    # Trade weight from palm to palm, cup the wind with both hands, or
    # bank hard to one side and throw a hand wide to right the body.
    side = glove.sign
    turn = phase+.18*sin(phase+.65)
    if take == 0:
        pressure, sweep = side*sin(turn), side*cos(turn+.31*side)
    elif take == 1:
        pressure, sweep = sin(2*turn+.25*side), cos(turn+.32*side)
    else:
        pressure, sweep = cos(turn+.55*side), side*sin(turn-.25)
    place(glove, skeleton, (.321+.079*sweep, .296+.054*pressure-.025*sweep, -.276+.048*pressure),
          (-12-3*sweep, 31-5*pressure), (-3+15*sweep, 16+4*pressure, -12-26*sweep),
          -8-6*pressure, 21+7*pressure, 7, 2*phase+.85*side, twist=-18*sweep)


def land(glove, skeleton, move, take, frame):
    # Author offsets against neutral. Ease the elbow out around the wrist
    # and unwind it again before the stride takes the full weight.
    if frame <= 0 or frame >= FRAMES[move]:
        core.apply(glove, skeleton, core.NEUTRAL)
        return
    side = glove.sign
    if move == "land_soft":
        depth, width, delay, bottom, hold, rise = .027, .010, .35, 1.6, .4, 2.3
    elif move == "land":
        depth, width, delay, bottom, hold, rise = .097, .056, .7, 2, 1.3, 3.1
    else:
        depth, width, delay, bottom, hold, rise = .165, .083, 1.7, 2.7, 1.6, 4.4
    # Knees square, a left-foot stomp throwing the right out, or a
    # right-foot catch drawing the fists in and back under the chest.
    lean = (0, side, -side)[take]
    if take == 0:
        start = delay if side > 0 and move == "land_hard" else 0
    else:
        start = delay if lean > 0 else 0
    lift = start + bottom + hold
    top = lift + rise
    sink = core.ease((frame-start)/bottom) * (1-core.ease((frame-lift)/rise))
    rebound = core.ease((frame-lift)/rise) * (1-core.ease((frame-top)/(FRAMES[move]-top)))
    fingers = core.ease((frame-start-.45)/bottom) * (1-core.ease((frame-lift-.65)/rise))
    size = depth/.10
    down = depth*(-(1-.23*lean)*sink+(.21+.1*lean)*rebound)
    out = width*((1, .7+.65*side, -.55)[take]*sink-.18*rebound)
    forward = depth*((.31, -.24*side, .54)[take]*sink-.13*rebound)
    # Open on impact, catch on one palm, or tighten both fists. The
    # underlying stride can already have a full curl or a flat blade.
    wrist = size*(6*sink-10*fingers+3*rebound)
    roll = size*(-7, 7*side, 5)[take]*fingers
    curl = size*(-8, 6*side, 7)[take]*fingers
    fan = size*(12, 7*(1-side), 0)[take]*fingers
    core.apply(glove, skeleton, (out, forward, down, 0, wrist, roll, curl), follow=False)
    arm = skeleton.pose.bones[glove.named("arm")]
    hand = skeleton.pose.bones[glove.named("hand")]
    forearm = arm.bone.tail_local - arm.bone.head_local
    flare = Quaternion((0, 1, 0), radians(-7*side*size*sink))
    core.turn(arm, flare)
    displacement = arm.bone.matrix_local.to_quaternion() @ arm.location
    translate(arm, displacement + forearm - flare @ forearm)
    rest = hand.bone.matrix_local.to_quaternion()
    hand.rotation_quaternion = rest.inverted() @ flare.inverted() @ rest @ hand.rotation_quaternion
    spread(glove, skeleton, fan)


def pose(glove, skeleton, clip, t):
    move, take = TAKES[clip]
    frame = t*CLIPS[clip]
    if move == "fall":
        brace(glove, skeleton, take, tau*(t % 1))
    elif move in ("air", "reach"):
        keys = balance if move == "air" else reach
        arc(glove, skeleton, frame, keys(glove.sign, take), bow=(.12, .19, -.08)[take])
    elif clip in ADDITIVE:
        land(glove, skeleton, move, take, frame)
    else:
        launch(glove, skeleton, clip, move, take, frame)
