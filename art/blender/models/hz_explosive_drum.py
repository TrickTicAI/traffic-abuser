"""Oxide-red drum with a flame diamond and two live warning rims."""
from w1_rolling_cargo import drum

EYE_YAW = 145
EYE_HEIGHT = 1.4
EYE_DISTANCE = 1.85


def build():
    drum(explosive=True)
