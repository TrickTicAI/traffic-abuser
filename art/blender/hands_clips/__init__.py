"""The runner's hand clips, one module per state group (see core.py and
../hands_motion.py, the registry). Each group module owns its clips:

    CLIPS      {name: frames at 30 fps}; a clip is sampled at frames 0..N
    LOOPS      names that loop (frame N equals frame 0)
    pose(glove, skeleton, clip, t)   pose one glove's bones at t in 0..1

and, for hands_check.py, optionally:

    STRIDE     loops driven by the stride clock (t = 0: left foot strikes, the
               right hand at its forward peak; t = 0.5: the mirror)
    SUSTAINED  loops that are a state the hands stay in: they keep under the
               HUD's hands line
    STARTS     {clip: (anchor clip, t)}: the pose a one-shot starts on
    ENDS       {clip: (anchor clip, t)}: the pose a one-shot ends on
    ADDITIVE   one-shots the game adds to whatever plays (a delta from their
               own frame 0, which is core.NEUTRAL)
    RIGHT_ONLY one-shots the game plays on the right arm alone
    PLACEHOLDER  names still to be authored
"""
