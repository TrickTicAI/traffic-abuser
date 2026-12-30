"""Runner choreography in camera space: the registry of every clip. Each state
group owns one module under hands_clips/ (locomotion, air, contact, events, powers);
this file only gathers them for the model script (models/hands.py)."""
from hands_clips import core, locomotion, air, contact, events, powers

GROUPS = (locomotion, air, contact, events, powers)
CLIPS, LOOPS = {}, []
for _group in GROUPS:
    for _name, _frames in _group.CLIPS.items():
        assert _name not in CLIPS, f"two groups own {_name}"
        CLIPS[_name] = _frames
        core.REGISTRY[_name] = _group
    assert set(_group.LOOPS) <= set(_group.CLIPS), _group.__name__
    LOOPS += _group.LOOPS


def listed(key):
    """Every group's list or dict of that name, merged."""
    merged = None
    for group in GROUPS:
        value = getattr(group, key, None)
        if value is None:
            continue
        if isinstance(value, dict):
            merged = {**(merged or {}), **value}
        else:
            merged = (merged or []) + list(value)
    return merged if merged is not None else []


def pose(glove, skeleton, clip, phase):
    core.REGISTRY[clip].pose(glove, skeleton, clip, phase)
