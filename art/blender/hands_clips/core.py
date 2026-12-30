"""Shared by every clip group: the low-level pose of one glove, anchors and
blending between poses. Frozen while the groups are authored in parallel: a
group that needs more adds it to its own module.

Camera space: x right, y forward (into the view), z up; the eye is the origin
and looks along +y. `side` (glove.sign) is +1 for the right hand, -1 the left.
"""
from math import radians
from mathutils import Quaternion, Vector

from rig import translate

## clip name -> the module that owns it; filled by hands_motion.
REGISTRY = {}
## The relaxed low pose every parameter set is an offset from: all zeros.
NEUTRAL = (0, 0, 0, 0, 0, 0, 0)


def beat(t, peak):
    """Ease into contact, then recover; zero velocity at the apex and joins."""
    segment = t/peak if t < peak else (1-t)/(1-peak)
    return segment*segment*(3-2*segment)


def ease(x):
    """Smoothstep of x clamped to 0..1."""
    x = min(1, max(0, x))
    return x*x*(3-2*x)


def turn(bone, rotation):
    rest = bone.bone.matrix_local.to_quaternion()
    bone.rotation_quaternion = rest.inverted() @ rotation @ rest


def apply(glove, skeleton, params, follow=True):
    """Pose one glove from seven numbers: outward, forward, lift (m), forearm
    pitch, wrist pitch, roll, finger curl (deg), all offsets from NEUTRAL.
    With `follow` a fixed-length forearm turns about the intended wrist so the
    elbow stays below the frame while the hand reaches forward."""
    side = glove.sign
    out, forward, up, pitch, wrist, roll, curl = params
    bones = skeleton.pose.bones
    axis = glove.direction((1, 0, 0))*side
    lengthwise = glove.direction((0, 1, 0))*side
    normal = glove.direction((0, 0, 1))*side
    arm = bones[glove.named("arm")]
    drive = Quaternion(axis, radians(pitch))
    swing = drive
    delta = Vector(((.0015+out)*side, forward, up))
    if follow:
        # Rotate a fixed-length forearm about the intended wrist so that the
        # elbow follows from below the frame while the hands reach forward.
        forearm = arm.bone.tail_local-arm.bone.head_local
        reach = Vector((-.16*side, .815, .56)).normalized()
        amount = min(1, max(0, (up+forward)*5.8))
        target = forearm.rotation_difference(reach)
        # Protect the eye plane even when the wrist flails high. Use the most
        # elbow follow that keeps the back of the sleeve clear of the near plane.
        wrist_position = arm.bone.head_local + delta + drive @ forearm
        lo, hi = 0, amount
        for _ in range(8):
            trial = (lo+hi)*.5
            if (wrist_position - drive.slerp(target, trial) @ forearm).y < .177:
                hi = trial
            else:
                lo = trial
        swing = drive.slerp(target, lo)
        delta += drive @ forearm - swing @ forearm
    turn(arm, swing)
    translate(arm, delta)
    hand = bones[glove.named("hand")]
    turn(hand, swing.inverted() @ drive @ Quaternion(lengthwise, radians(roll)) @ Quaternion(axis, radians(wrist-4)))
    for j, digit in enumerate(("index", "middle", "ring", "pinky", "thumb")):
        for i, strength in enumerate((.80, 1, .76)):
            bone = bones[glove.named(f"{digit}_{i+1}")]
            if digit == "thumb":
                # Opposition: sweep the metacarpal across the index, then fold
                # the two thumb joints around it. The thumb has its own hinge.
                crossing = Quaternion(normal, radians(-(10+curl*.85) if i == 0 else -curl*.12))
                bend = Quaternion(axis, radians(-(13+curl)*(.46 if i == 0 else .31)))
                turn(bone, crossing @ bend)
            else:
                bend = (13+curl)*(1+j*.035)*strength
                turn(bone, Quaternion(axis, radians(-bend)))


def glove_bones(glove, skeleton):
    """This glove's pose bones: the arm, the hand and the fifteen finger bones."""
    suffix = "_" + glove.side
    return [b for b in skeleton.pose.bones if b.name.endswith(suffix) and not b.name.startswith("attach_")]


def snapshot(glove, skeleton):
    """{bone name: (location, rotation)} of this glove as posed now."""
    return {b.name: (b.location.copy(), b.rotation_quaternion.copy()) for b in glove_bones(glove, skeleton)}


def mix(glove, skeleton, snap, weight):
    """Move this glove's pose toward a snapshot: 0 leaves it, 1 is the snapshot."""
    if weight <= 0:
        return
    for b in glove_bones(glove, skeleton):
        location, rotation = snap[b.name]
        b.location = b.location.lerp(location, weight)
        b.rotation_quaternion = b.rotation_quaternion.slerp(rotation, weight)


def anchor(glove, skeleton, clip, t=0.0):
    """Snapshot of another clip's pose (whichever group owns it) for this
    glove, for a one-shot that starts or ends on it. Leaves the bones there:
    pose your own clip afterwards, then mix() toward the snapshot."""
    REGISTRY[clip].pose(glove, skeleton, clip, t)
    return snapshot(glove, skeleton)
