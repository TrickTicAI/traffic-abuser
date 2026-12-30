"""Driverless electric city bus, ref-bus. A continuous glazed ivory saloon
wraps the fleet cab; two plug doors are on the right. The flat roof is split
into unobstructed rectangles around its three hop-height equipment covers.
R1: Integrated fleet nose, dark glazing belt, teal skirt and three roof pods.
R2: Continued the ivory/teal paint around the nose; added the rear panoramic
window, fascia and belt stripe, and turned the view toward the doors and bow.
R3: Differentiated the battery cooling ribs from the twin circular fan grilles;
added roof panel joints and brought the bow skirt up to the belt line.
R4: Lightened the glazing, trimmed the two door reveals and thresholds,
and added skirt locker pulls and low amber end markers.
"""

import kit
import truck
from kit import box, cyl, mat

FRONT, JOIN, REAR = -7.44, -5.58, 7.45
W, ROOF = 2.47, 3.10
POD_W = 1.54
PODS = (("battery", -2.65, -0.66, 0.29), ("ac_front", -0.26, 0.91, 0.34),
        ("ac_rear", 1.32, 2.51, 0.34))
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 44, 4.70, 1.01
PLAYER_VIEW = (3.6, 4.82, 11.8)


def build():
    ivory = mat("livery_body", "E5DBCB", 0.60, 0.12)
    teal = mat("livery_skirt", "275657", 0.57, 0.18)
    orange = mat("livery_trim", "EE782D", 0.52, 0.14)
    glass = mat("smoked_passenger_glass", "34434A", 0.40, 0.15)
    roof_metal = mat("condenser", "A99E92", 0.52, 0.32)
    axles = [-4.76, 4.31, 5.76]
    truck.fleet_cab(FRONT, JOIN-FRONT, ROOF, W-0.075, nose=0.22)
    truck.running_gear(axles, 1.055, radius=0.50, color=teal)
    kit.hull_info(14500, (0, 0.98, 0.13), 1.055, axles[0], axles[-1])
    # Carry the coachbuilder's shell over the approved cab. Leave the actual
    # windscreen, roof sensor, bumper and headlamp lenses exposed.
    box("cab_roof_cap", (W-0.05, 0.12, JOIN-FRONT-0.60),
        (0, ROOF-0.054, (FRONT+0.60+JOIN)/2), ivory, 0.045)
    box("nose_apron", (W-0.23, 0.27, 0.083), (0, 0.94, FRONT+0.014), ivory, 0.04)
    box("teal_bumper", (W-0.10, 0.12, 0.15), (0, 0.54, FRONT-0.002), teal, 0.04)
    for side in (-1, 1):
        cheek = [(FRONT+0.05, 0.71), (JOIN+0.04, 0.71), (JOIN+0.04, 1.60),
                 (FRONT+0.16, 1.40), (FRONT+0.05, 1.17)]
        kit.prism("front_cheek", cheek, 0.05, (side*(W/2-0.018), 0, 0), ivory, bevel=0.025)
        apron = [(FRONT+0.08, 0.45), (JOIN, 0.45), (JOIN, 1.19), (FRONT+0.08, 0.76)]
        kit.prism("front_skirting", apron, 0.062, (side*(W/2-0.009), 0, 0), teal, bevel=0.024)
    waist = 1.19
    truck.solid_box("saloon", (W, ROOF-waist, REAR-JOIN),
                    (0, (ROOF+waist)/2, (REAR+JOIN)/2), ivory, 0.075)
    belly_end = REAR-0.21
    truck.solid_box("underfloor", (1.97, waist-0.43, belly_end-JOIN),
                    (0, (waist+0.43)/2, (belly_end+JOIN)/2), truck.m_dark(), 0.06)
    for side in (-1, 1):
        # Skirts end at the wheel housings; narrow floor runs behind all wheels.
        for a, b in ((JOIN, axles[0]-0.68), (axles[0]+0.68, axles[1]-0.68),
                     (axles[-1]+0.68, REAR-0.16)):
            truck.solid_box("skirt_"+str((side,a)), (0.25, waist-0.43, b-a),
                            (side*(W/2-0.126), (waist+0.43)/2, (a+b)/2), teal, 0.035)
        x = side*(W/2+0.004)
        start = FRONT+0.57
        box("window_gasket", (0.041, 1.36, REAR-start-0.20),
            (x, 2.22, (start+REAR-0.20)/2), truck.m_dark(), 0.018)
        count = 12
        step = (REAR-start-0.3)/count
        for i in range(count):
            z = start + (i+0.5)*step
            box("window", (0.044, 1.21, step-0.056), (x+side*0.018, 2.23, z), glass, 0.02)
        box("waist_stripe", (0.045, 0.115, REAR-start-0.07), (x, 1.31, (REAR+start-0.07)/2), orange, 0.012)
    # Body decks are level around each raised box. Give every uncovered region
    # a footprint so game top_height is defined on the aisle and between pods.
    left, right = -W/2+0.06, W/2-0.06
    roof_start, roof_end = FRONT+1.02, REAR-0.06
    kit.top("roof", left, right, roof_start, PODS[0][1], ROOF)
    kit.top("roof_left", left, -POD_W/2, PODS[0][1], PODS[-1][2], ROOF)
    kit.top("roof_right", POD_W/2, right, PODS[0][1], PODS[-1][2], ROOF)
    for index, (name, a, b, height) in enumerate(PODS):
        mid = (a+b)/2
        truck.solid_box(name, (POD_W, height, b-a), (0, ROOF+height/2, mid), roof_metal, 0.042)
        kit.top(name, -POD_W/2, POD_W/2, a, b, ROOF+height)
        if name == "battery":
            for i in range(11):
                z = a+0.12+i*0.172
                box("cooling_ridge", (POD_W-0.12, 0.018, 0.091),
                    (0, ROOF+height+0.001, z), truck.m_cab(), 0.008)
                for side in (-1, 1):
                    box("cooling_edge", (0.035, 0.16, 0.091),
                        (side*(POD_W/2-0.015), ROOF+height-0.09, z), truck.m_cab(), 0.011)
        else:
            fan_y = ROOF+height
            cyl("fan_recess", 0.46, 0.016, (0, fan_y+0.001, mid),
                truck.m_dark(), axis="y", verts=24, bevel=0)
            for i in range(-4,5):
                x = i*0.089
                length = 2*(0.43**2-x**2)**0.5
                box("fan_grille", (0.025, 0.009, length), (x, fan_y+0.013, mid),
                    roof_metal, 0)
            for side in (-1, 1):
                box("intake_well", (0.03, 0.16, (b-a)*0.73),
                    (side*POD_W/2, fan_y-0.18, mid), truck.m_dark(), 0.012)
        next_start = PODS[index+1][1] if index+1<len(PODS) else roof_end
        kit.top("roof_after_"+name, left, right, b, next_start, ROOF)
    for z in (-5.1, -3.27, 3.21, 4.99, 6.64):
        box("roof_joint", (W-0.16, 0.010, 0.017), (0, ROOF+0.002, z), roof_metal, 0)
    for z in (-2.88, 2.72):
        box("door_seal", (0.065, 2.37, 1.36), (W/2+0.025, 1.73, z), truck.m_dark(), 0.025)
        for edge_z in (z-0.655, z+0.655):
            box("door_reveal", (0.041, 2.24, 0.044), (W/2+0.060, 1.73, edge_z), roof_metal, 0.009)
        box("door_threshold", (0.08, 0.075, 1.25), (W/2+0.039, 0.58, z), roof_metal, 0.015)
        for leaf in (-1, 1):
            zz = z + leaf*0.329
            box("door_leaf", (0.05, 2.27, 0.60), (W/2+0.051, 1.73, zz), glass, 0.019)
    box("rear_window_seal", (W-0.24, 1.24, 0.067), (0, 2.24, REAR-0.006), truck.m_dark(), 0.032)
    box("rear_glass", (W-0.34, 1.12, 0.061), (0, 2.24, REAR+0.011), glass, 0.027)
    box("rear_stripe", (W-0.09, 0.11, 0.066), (0, 1.31, REAR+0.01), orange, 0.018)
    truck.solid_box("rear_fascia", (W-0.09, 0.37, 0.18), (0, 0.99, REAR-0.104), teal, 0.04)
    for side in (-1, 1):
        for z in (-1.65, -0.39, 0.87):
            box("locker_outline", (0.034, 0.51, 1.15), (side*1.235, 0.80, z), teal, 0.015)
            box("locker_pull", (0.033, 0.03, 0.14), (side*1.259, 0.99, z+0.40), truck.m_cab(), 0.006)
        for z in (JOIN+0.48, -1.85, 1.98, REAR-0.32):
            box("clearance_marker", (0.042, 0.055, 0.15), (side*1.25, 1.22, z),
                truck.m_amber_marker(), 0.009)
        box("roof_end_marker", (0.13, 0.048, 0.11), (side*1.11, ROOF-0.028, REAR-0.059),
            truck.m_amber_marker(), 0.01)
    truck.fleet_rear(REAR, W-0.05, 1.37, blink_y=2.84)

