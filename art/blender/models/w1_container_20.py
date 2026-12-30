"""A 20-foot rust-red box for the quay, with the doors toward +z.
R1 set the dimensions, twin doors and folded, widely spaced sidewalls.
R2 replaced the smooth lid with pressed channels and fitted rod guides, handles
and twistlock cheeks. R3 added blank manifest plates, split reflectors and wear
on the lower rails. The final roof sockets and backed reflectors stay inside the
6.1 m envelope. The drop gantry and hazard equipment belong to the moving prop."""
import w1_containers as containers

PLAYER_VIEW = (-6.6, 4.82, 8)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -125, 3.35, 1.23


def build():
    containers.single(6.1)
