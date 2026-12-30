"""Channelising drum with a weighted rubber base, two tapes and an amber flasher.
Absent from the approved pictures. Built as the real object, twice as bold in the roadblock family colours.

R1 matched the drum diameter, two bands and weighted base.
R2 replaced the indistinct little dome with a double-faced disk lamp, added
the carry bridge and reinforced the shell with raised rolling hoops.
R3 widened the lower tape and gave the flashing disk a hotter Fresnel centre.
R4 extended the black visor over the disk to sharpen its profile.
"""
import w1_props

EYE_YAW = 145
EYE_HEIGHT = 1.12
EYE_DISTANCE = 2.35
PLAYER_VIEW = (3.6, 4.82, 10)
PLAYER_EYE = PLAYER_VIEW


def build():
    w1_props.barrel()
