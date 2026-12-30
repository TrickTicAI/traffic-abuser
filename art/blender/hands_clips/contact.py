"""The runner touches the roof or a wall. All targets are in camera metres."""
from math import radians, sin, tau
from typing import NamedTuple

from mathutils import Matrix, Quaternion, Vector

from hands_clips import core
from rig import translate

FRAMES = {"slide_in": 8, "slide": 24, "catch": 8, "climb": 15, "ledge_assist": 10,
          "wall_kick_r": 12, "wall_kick_l": 12, "wall_kick_f": 12}
TAKES = ("", "_b", "_c")
MOVES = {move + take: (move, take) for move in FRAMES for take in TAKES}
CLIPS = {clip: FRAMES[move] for clip, (move, _) in MOVES.items()}
LOOPS = ["slide" + take for take in TAKES]
SUSTAINED = LOOPS
STARTS = {"climb" + take: ("catch" + take, 1) for take in TAKES}
ENDS = {"slide_in" + take: ("slide" + take, 0) for take in TAKES}
ENDS.update({move + take: ("idle", 0) for move in ("ledge_assist", "climb") for take in TAKES})
ENDS.update({move + take: ("air", 0) for move in ("wall_kick_r", "wall_kick_l", "wall_kick_f")
             for take in TAKES})


class Contact(NamedTuple):
    """Right-hand pattern space. The other hand reflects these targets in X."""
    wrist: tuple        # position
    forearm: tuple      # direction from elbow to wrist
    fingers: tuple      # direction the palm points from wrist to knuckles
    back: tuple         # dorsal normal
    bend: tuple         # additional bends of the three finger joints, degrees
    fan: float          # fan the four fingers apart at their roots, degrees


def _between(a, b, amount):
    vectors = [Vector(u).lerp(Vector(v), amount) for u, v in zip(a[:4], b[:4])]
    # The fingertips follow the knuckles without delaying contact itself.
    lag = amount * (1 - amount)
    bend = tuple(u + (v - u) * (amount - .32 * i * lag)
                 for i, (u, v) in enumerate(zip(a.bend, b.bend)))
    return Contact(*vectors, bend, a.fan + (b.fan - a.fan) * amount)


def _keys(frame, poses):
    for (start, a), (end, b) in zip(poses, poses[1:]):
        if frame <= end:
            return _between(a, b, core.ease((frame - start) / (end - start)))
    return poses[-1][1]


def _basis(forward, back):
    y = Vector(forward).normalized()
    x = y.cross(Vector(back)).normalized()
    return Matrix((x, y, x.cross(y))).transposed().to_quaternion()


def _set(glove, skeleton, contact):
    side = glove.sign
    bones = skeleton.pose.bones
    arm = bones[glove.named("arm")]
    wrist, toward = Vector(contact.wrist), Vector(contact.forearm).normalized()
    wrist.x *= side
    toward.x *= side
    rest = arm.bone.tail_local - arm.bone.head_local
    swing = rest.rotation_difference(toward)
    core.turn(arm, swing)
    translate(arm, wrist - arm.bone.head_local - swing @ rest)

    # The palm keeps its contact plane as the elbow swings behind the frame.
    rotation = _basis(contact.fingers, contact.back) @ _basis(glove.forward, glove.back).inverted()
    if side < 0:
        rotation = Quaternion((rotation.w, rotation.x, -rotation.y, -rotation.z))
    core.turn(bones[glove.named("hand")], swing.inverted() @ rotation)

    hinge = glove.direction((1, 0, 0)) * side
    normal = glove.direction((0, 0, 1)) * side
    for index, digit in enumerate(("index", "middle", "ring", "pinky")):
        for joint, degrees in enumerate(contact.bend):
            bend = Quaternion(hinge, radians(-degrees * (0.92 + 0.05 * index)))
            if joint == 0:
                bend = Quaternion(normal, radians((1.4 - index) * contact.fan)) @ bend
            core.turn(bones[glove.named(f"{digit}_{joint + 1}")], bend)
    opposition = max(0, contact.bend[0] + contact.bend[1]) * .60
    for joint, share in enumerate((.58, .28, .25)):
        rotation = Quaternion(hinge, radians(-(6 + opposition) * share))
        if joint == 0:
            rotation = Quaternion(normal, radians(-8 - opposition * .78 + contact.fan)) @ rotation
        core.turn(bones[glove.named(f"thumb_{joint + 1}")], rotation)


SKIM = Contact((.306, .277, -.290), (-.30, .84, .48), (-.12, 1, .02), (0, 0, 1),
               (-3, -9, -10), 4)
GUARD = Contact((.264, .257, -.168), (-.74, .61, .56), (-.83, .52, .13), (.18, -.46, .87),
                (43, 56, 29), 1)
WIND = Contact((.274, .330, -.211), (-.42, .69, .68), (-.40, .68, .38), (-.51, -.35, .78),
               (27, 35, 18), 1)
LOW = Contact((.342, .208, -.293), (-.22, .73, .65), (-.28, .66, .64), (-.52, -.39, .70),
              (35, 46, 23), 0)
BLADE = Contact((.264, .374, -.224), (-.45, .78, .43), (-.54, .85, .01), (-.60, -.28, .76),
                (1, -4, -8), 2)
SLAP = SKIM._replace(wrist=(.325, .268, -.318), fingers=(-.09, 1, -.06), fan=8)


def _slide(side, frame, take):
    # Left skates on the roof. The right guards the chest, cuts the air
    # through a turn, or drops to brace against a second bump.
    if side < 0:
        if take == "":
            bank = SKIM._replace(wrist=(.360, .262, -.284), fingers=(-.34, .94, .06), fan=8)
            rebound = SKIM._replace(wrist=(.265, .322, -.259), bend=(8, 13, 8))
            keys = [(0, SKIM), (6, bank), (10, SLAP), (14, rebound), (18, SKIM), (24, SKIM)]
        elif take == "_b":
            reach = SKIM._replace(wrist=(.238, .349, -.278), fingers=(.08, 1, .08), fan=9)
            keys = [(0, SKIM), (5, SLAP), (13, reach), (18, reach._replace(fan=3)), (24, SKIM)]
        else:
            hop = BLADE._replace(wrist=(.316, .325, -.220), fingers=(-.18, 1, .18), fan=7)
            keys = [(0, SKIM), (5, hop), (9, SLAP), (13, hop), (17, SLAP), (24, SKIM)]
        skim = _keys(frame, keys)
        # Two wavelengths of roof seams. Let the fingers give a beat later.
        phase = tau * frame / FRAMES["slide"]
        bump = .004 * sin(4 * phase) + .002 * sin(7 * phase)
        return skim._replace(wrist=Vector(skim.wrist) + Vector((0, .007 * sin(phase), bump)),
                             fan=skim.fan + sin(4 * phase - .6) - sin(-.6))
    tuck = GUARD._replace(wrist=(.316, .218, -.208), bend=(49, 63, 34))
    if take == "":
        roll = GUARD._replace(wrist=(.213, .299, -.202), fingers=(-.68, .72, .19))
        return _keys(frame, [(0, GUARD), (7, roll), (12, tuck), (18, WIND), (24, GUARD)])
    if take == "_b":
        return _keys(frame, [(0, GUARD), (7, tuck), (12, BLADE), (17, WIND), (24, GUARD)])
    brace = SKIM._replace(wrist=(.367, .315, -.286), fingers=(.02, 1, .03), fan=10)
    return _keys(frame, [(0, GUARD), (7, WIND), (12, brace), (17, tuck), (24, GUARD)])


def _entry(side, frame, take):
    # Sweep down from a running punch, scoop low then skip, or slap with
    # both hands. Every entry hands off to the same pose on the seam.
    sweep = SKIM._replace(wrist=(.303, .321, -.228), fingers=(-.34, 1, -.16),
                          forearm=(-.34, .89, .30), bend=(0, 4, 6))
    bounce = SKIM._replace(wrist=(.310, .286, -.253), fingers=(-.10, 1, .06), bend=(3, -7, -9))
    raised = GUARD._replace(wrist=(.248, .266, -.152), fingers=(-.86, .43, .31), bend=(45, 55, 31))
    if take == "_b":
        if side < 0:
            return _keys(frame, [(0, LOW), (3, SLAP), (5, BLADE), (8, SKIM)])
        return _keys(frame, [(0, WIND), (3, raised), (5, LOW), (8, GUARD)])
    if take == "_c":
        if side < 0:
            return _keys(frame, [(0, BLADE), (3, sweep), (5, SLAP), (8, SKIM)])
        return _keys(frame, [(0, WIND), (2, sweep), (3, SLAP), (5, bounce), (8, GUARD)])
    if side < 0:
        anticipate = WIND._replace(wrist=(.269, .336, -.182), bend=(14, 30, 16))
        return _keys(frame, [(0, WIND), (1, anticipate), (3, sweep), (4, SLAP),
                             (6, bounce), (8, SKIM)])
    return _keys(frame, [(0, LOW), (2, LOW._replace(wrist=(.331, .219, -.284))),
                         (5, raised), (8, GUARD)])


WALL = Contact((.352, .290, -.143), (.24, .73, .64), (0, .37, .93), (-1, -.04, .02),
               (-1, -9, -10), 5)
THRUST = WALL._replace(wrist=(.474, .253, -.162), forearm=(.51, .61, .61), fingers=(0, .53, .85),
                       bend=(0, -4, -5), fan=6)
PEEL = THRUST._replace(wrist=(.535, .199, -.205), forearm=(.76, .50, .43),
                       fingers=(.34, .68, .65), back=(-.89, .12, .46), bend=(2, 8, 16), fan=3)
LEAD = Contact((.315, .349, -.149), (-.24, .78, .55), (.13, .86, .26), (-.40, -.26, .90),
               (10, 16, 12), 3)
FIST = WIND._replace(wrist=(.272, .367, -.159), fingers=(-.21, .87, .37), bend=(43, 57, 29))


def _side_wall(planted, frame, take):
    # The wall hand always strikes first. Opposite it the free hand
    # drives open, throws a tight punch, or slices low for balance.
    if take == "_b":
        if planted:
            high = WALL._replace(wrist=(.382, .291, -.072), fingers=(0, .68, .74), fan=8)
            rake = PEEL._replace(wrist=(.466, .256, -.316), fingers=(.35, .90, .29))
            windup = WALL._replace(wrist=(.366, .298, -.212), bend=(12, 16, 9))
            return _keys(frame, [(0, windup), (2, high), (3, high), (6, rake)])
        return _keys(frame, [(0, LOW), (2, LOW), (5, FIST), (7, WIND)])
    if take == "_c":
        if planted:
            low = WALL._replace(wrist=(.341, .33, -.248), fingers=(0, .76, .65), fan=10)
            spring = THRUST._replace(wrist=(.432, .295, -.088))
            return _keys(frame, [(0, low), (2, low), (4, spring), (7, GUARD)])
        return _keys(frame, [(0, WIND), (3, LOW), (6, BLADE)])
    if planted:
        return _keys(frame, [(0, WALL), (1, WALL), (2, WALL._replace(wrist=(.362, .283, -.143))),
                             (4, THRUST), (6, PEEL)])
    drive = LEAD._replace(wrist=(.248, .294, -.218), fingers=(-.64, .72, .28), bend=(29, 36, 23))
    return _keys(frame, [(0, LOW), (2, LOW._replace(wrist=(.338, .222, -.287))),
                         (4, drive), (6, LEAD)])


FRONT = Contact((.389, .327, -.237), (.01, .77, .64), (.11, .34, .94), (0, -.94, .34),
                (-3, -8, -8), 5)
PRESS = FRONT._replace(wrist=(.382, .375, -.188), forearm=(.12, .78, .65), fingers=(.08, .48, .87))
RELEASE = FRONT._replace(wrist=(.403, .267, -.353), forearm=(.29, .84, .45),
                         fingers=(.12, .76, .64), bend=(3, 13, 15), fan=3)


def _front(frame, side, take):
    if take == "_b":
        # Right slaps first and springs into a fist as the left breaks free.
        if side > 0:
            high = PRESS._replace(wrist=(.425, .320, -.114), fan=9)
            return _keys(frame, [(0, WIND), (2, high), (3, high), (5, RELEASE), (7, GUARD)])
        return _keys(frame, [(0, LOW), (3, FRONT), (5, PRESS), (7, RELEASE)])
    if take == "_c":
        # Start tucked, shove apart in a V and snap both elbows back.
        wide = PRESS._replace(wrist=(.477, .354, -.142), fingers=(.36, .51, .83), fan=8)
        return _keys(frame, [(0, GUARD), (2, FRONT), (4, wide), (7, WIND)])
    # The left hand takes a little more weight on the straight shove.
    return _keys(frame - (.5 if side < 0 else 0),
                 [(0, FRONT), (1, FRONT), (3, PRESS), (6, RELEASE)])


EDGE = Contact((.345, .327, -.257), (-.42, .87, .28), (-.30, 1, -.19), (.04, 0, 1),
               (0, -6, -10), 11)
LOADED = EDGE._replace(wrist=(.344, .328, -.264), forearm=(-.46, .87, .20),
                       fingers=(-.30, 1, -.17), bend=(-2, -8, -12), fan=12)
PRESS_DOWN = LOADED._replace(wrist=(.340, .293, -.318), forearm=(-.50, .85, .15),
                             fingers=(-.27, 1, -.10))
PUSH_PAST = LOADED._replace(wrist=(.337, .206, -.417), forearm=(-.49, .87, -.08),
                            fingers=(-.16, 1, .12), bend=(5, 10, 8), fan=4)
LIFT_OFF = PUSH_PAST._replace(wrist=(.298, .239, -.309), forearm=(-.46, .83, .29),
                              fingers=(-.38, .91, .30), bend=(18, 28, 18), fan=2)


def _ledge(frame, side, take):
    # The game can show frame zero before the lift. Both palms are already
    # on the deck, even on the take that rolls over the right shoulder.
    if take == "_b":
        if side > 0:
            hook = EDGE._replace(wrist=(.276, .323, -.225), fingers=(-.62, .87, -.14))
            return _keys(frame, [(0, hook), (2, LOADED), (5, PUSH_PAST), (8, WIND)])
        reach = EDGE._replace(wrist=(.377, .395, -.254), fingers=(.03, 1, -.10))
        return _keys(frame, [(0, reach), (3, reach), (5, PRESS_DOWN), (7, LIFT_OFF)])
    if take == "_c":
        wide = EDGE._replace(wrist=(.423, .357, -.235), forearm=(-.33, .89, .28), fingers=(.04, .97, -.12))
        push = PUSH_PAST._replace(wrist=(.420, .234, -.366))
        return _keys(frame, [(0, wide), (2, wide), (4, push), (7, GUARD)])
    # Both heels settle, the spread fingers stay on the deck. The left
    # pushes through and releases a frame before the right.
    delay = 1 if side > 0 else 0
    pose = _keys(frame, [(0, EDGE), (2 + delay, LOADED), (3.5 + delay, PRESS_DOWN),
                         (5.6 + delay, PUSH_PAST), (7.7 + delay, LIFT_OFF)])
    if side < 0:
        pose = pose._replace(wrist=Vector(pose.wrist) + Vector((.002, .012, 0)))
    return pose


# The fall pulls the wrists down against the grip before the fingers bite.
# Hold the last frame as long as needed. Any climb can pick up either hand.
REACH = FRONT._replace(wrist=(.406, .323, -.108), fingers=(.12, .54, .86), fan=9)
GRIP = REACH._replace(wrist=(.371, .300, -.167), forearm=(-.15, .68, .73),
                      fingers=(-.03, .54, .84), bend=(18, 38, 25), fan=3)


def _catch(frame, side, take):
    if take == "_b":
        # Right snatches high while the low hand swings in from the side.
        if side > 0:
            high = REACH._replace(wrist=(.456, .298, -.048))
            return _keys(frame, [(0, WIND), (3, high), (6, GRIP), (8, GRIP)])
        return _keys(frame, [(0, LOW), (3, RELEASE), (6, FRONT), (8, GRIP)])
    if take == "_c":
        # Both palms splay at once. Skid down the face and tighten.
        wide = REACH._replace(wrist=(.426, .326, -.112), fingers=(.28, .44, .87))
        skid = FRONT._replace(wrist=(.379, .311, -.201), bend=(3, 11, 7))
        return _keys(frame, [(0, GUARD), (3, wide), (5, skid), (8, GRIP)])
    # The left gets there a beat ahead and stops the fall.
    delay = 1.5 if side > 0 else 0
    return _keys(frame, [(0, LOW), (3 + delay, REACH), (6 + delay, GRIP), (8, GRIP)])


def _climb(frame, side, take):
    # Draw the grip down, roll the heels over the lip, then push it past
    # the hips. The free arm can already be starting the stride on top.
    pull = GRIP._replace(wrist=(.285, .278, -.268), fingers=(-.18, .82, .60), bend=(29, 48, 27))
    if take == "_b":
        if side > 0:
            over = EDGE._replace(wrist=(.299, .409, -.216), fan=8)
            return _keys(frame, [(0, GRIP), (4, over), (7, PRESS_DOWN), (10, PUSH_PAST), (12, LIFT_OFF)])
        return _keys(frame, [(0, GRIP), (3, pull), (6, LOW), (10, FIST), (12, WIND)])
    if take == "_c":
        if side < 0:
            # Long reach over the corner. Swing around this palm.
            corner = EDGE._replace(wrist=(.427, .37, -.214), fingers=(-.56, .87, -.12))
            return _keys(frame, [(0, GRIP), (4, corner), (7, LOADED), (10, PUSH_PAST), (12, LIFT_OFF)])
        return _keys(frame, [(0, GRIP), (4, pull), (7, LOW), (10, BLADE), (12, GUARD)])
    delay = .8 if side < 0 else 0
    return _keys(frame, [(0, GRIP), (3 + delay, pull), (6 + delay, LOADED),
                         (9 + delay, PUSH_PAST), (12, LIFT_OFF)])


def pose(glove, skeleton, clip, t):
    side = glove.sign
    frame = t * CLIPS[clip]
    move, take = MOVES[clip]
    recover = CLIPS[clip]
    if move == "slide":
        contact = _slide(side, frame, take)
    elif move == "slide_in":
        contact = _entry(side, frame, take)
    elif move == "catch":
        contact = _catch(frame, side, take)
    elif move == "climb":
        contact = _climb(frame, side, take)
        recover = 11
    elif move == "ledge_assist":
        contact = _ledge(frame, side, take)
        recover = 7 if side > 0 else 6
    elif move == "wall_kick_f":
        contact = _front(frame, side, take)
        recover = 7
    else:
        planted = (move == "wall_kick_r") == (side > 0)
        contact = _side_wall(planted, frame, take)
        recover = 6 if take == "" else 7

    if frame <= recover:
        _set(glove, skeleton, contact)
        return
    end = core.anchor(glove, skeleton, *ENDS[clip])
    _set(glove, skeleton, contact)
    core.mix(glove, skeleton, end, core.ease((frame - recover) / (CLIPS[clip] - recover)))
