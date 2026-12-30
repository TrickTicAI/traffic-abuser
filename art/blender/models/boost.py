"""Nine-metre capacitor truck, ref-boost-b. Violet battery case, lime pad.
A shallow panel replaces the raised rim of the picture to retain a flat 3.4 m
roof. The three arrow tips face the cab; panel and arrow glass switch together.
R1: Ribbed battery case, flush green plate and forward arrows, twin power leads.
R2: Muted the pad reflection, striped the side frame and wound a five-turn
charger with insulator collars at each forward conduit.
R3: Routed return leads round the rear terminals, framed the finned service
door and continued the dark/yellow border across both roof ends.
R4: Broadened the pressed battery ribs, inset amber markers in the skirt,
and raised the review camera so the roof and capacitor read together.
"""

import kit
import truck
from kit import box, cyl, mat

NOSE, HEAD, TAIL = -4.44, -2.18, 4.45
W, ROOF = 2.48, 3.40
PAD_W, PAD_FRONT, PAD_REAR = 2.12, HEAD + 0.25, TAIL - 0.25
PAD_Y = ROOF + 0.008
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -52, 4.8, 1.07
PLAYER_VIEW = (3.2, 4.82, 8.15)


def build():
    paint = mat("livery_body", "493550", 0.52, 0.16)
    ribs = mat("livery_trim", "66466E", 0.50, 0.29)
    backing = mat("graphite", "302D39", 0.56, 0.20)
    green = mat("boost_glass", "61A320", 0.78, 0.0, 0.83)
    arrow = mat("boost_phosphor", "E2FF70", 0.29, 0.06, 2.3)
    neon = mat("conduit_glass", "96E82C", 0.35, 0.05, 2.4)
    axles = [-3.38, 2.83]
    truck.fleet_cab(NOSE, HEAD - NOSE, 2.64)
    truck.running_gear(axles, 1.14, radius=0.53)
    kit.hull_info(6900, (0, 1.01, 0.21), 1.14, *axles)
    truck.solid_box("battery_tray", (W - 0.10, 0.61, TAIL - HEAD - 0.19),
                    (0, 0.775, (HEAD + TAIL - 0.19)/2), truck.m_cab(), 0.055)
    truck.solid_box("battery_case", (W, ROOF - 1.03, TAIL - HEAD),
                    (0, (ROOF + 1.03)/2, (HEAD + TAIL)/2), paint, 0.095)
    for side in (-1, 1):
        x = side * W/2
        for i in range(6):
            z = HEAD + 1.14 + i * 0.79
            profile = [(z-0.12,1.15),(z+0.12,1.15),(z+0.17,1.50),
                       (z+0.17,3.10),(z+0.11,3.21),(z-0.11,3.21),(z-0.17,2.98),(z-0.17,1.49)]
            kit.prism("pressure_rib", profile, 0.115, (x,0,0), ribs, bevel=0.029)
        for z in (HEAD+0.72, HEAD+2.16, HEAD+3.60, TAIL-0.36):
            box("tray_bay", (0.08, 0.45, 0.69), (x-side*0.07, 0.79, z), backing, 0.04)
            box("amber_insert", (0.038, 0.045, 0.36), (x-side*0.02, 0.91, z), truck.m_amber_marker(), 0.009)
        for z in (HEAD + 0.55, TAIL - 0.50):
            box("vent_well", (0.085, 1.30, 0.64), (x, 2.08, z), truck.m_dark(), 0.05)
            for i in range(6):
                box("vent_louvre", (0.067, 0.073, 0.48), (x + side*0.049, 1.63+i*0.175, z),
                    truck.m_cab(), 0.015)
        stripe = mat("edge_yellow", "F8B32E", 0.62, 0.08)
        box("safety_frame", (0.08, 0.16, TAIL - HEAD - 0.14),
            (x, ROOF - 0.085, (TAIL + HEAD)/2), truck.m_dark(), 0.026)
        for i in range(17):
            z = HEAD + 0.17 + i * 0.374
            kit.prism("rail_flash", [(z, ROOF-0.15), (z+0.15, ROOF-0.15),
                      (z+0.25, ROOF-0.018), (z+0.10, ROOF-0.018)],
                      0.014, (x+side*0.044, 0, 0), stripe, bevel=0)
        conduit = []
        # Flush-mounted charger barrel, with insulating caps and live windings.
        coil_z = HEAD + 0.17
        coil_x = x - side*0.03
        cyl("ceramic_core", 0.168, 0.73, (coil_x, 1.87, coil_z),
            backing, axis="y", verts=16, bevel=0.02)
        for i in range(5):
            conduit.append(cyl("turn", 0.171, 0.064, (coil_x, 1.64+i*0.105, coil_z),
                               neon, axis="y", verts=16, bevel=0.012))
        for y in (1.52, 2.22):
            cyl("insulator", 0.179, 0.09, (coil_x, y, coil_z), truck.m_cab(), axis="y", verts=16)
        for y in (1.59, 2.16):
            box("terminal_brace", (0.073, 0.065, 0.46), (x+side*0.09, y, coil_z),
                truck.m_steel(), 0.018)
        for y, z, yy, zz in ((2.15, HEAD+0.17, 2.99, HEAD+0.17),
                             (2.99, HEAD+0.17, 3.27, HEAD+0.41),
                             (3.27, HEAD+0.41, 3.35, HEAD+0.75)):
            conduit.append(truck.side_beam("wire", x+side*0.053, z, y, zz, yy, 0.065, 0.073, neon))
        for y, z, yy, zz in ((3.35, TAIL-0.56, 3.22, TAIL-0.21),
                             (3.22, TAIL-0.21, 3.04, TAIL-0.12),
                             (3.04, TAIL-0.12, 2.36, TAIL-0.12)):
            conduit.append(truck.side_beam("return_lead", x+side*0.06, z, y, zz, yy,
                                           0.055, 0.062, neon))
        for y, z in ((2.75, HEAD+0.17), (2.61, TAIL-0.12)):
            box("cable_clamp", (0.105, 0.075, 0.14), (x+side*0.052, y, z), backing, 0.015)
        truck.lamp_group("light_conduit_" + ("l" if side<0 else "r"), conduit)
    kit.top("roof", -W/2+0.07, W/2-0.07, HEAD+0.05, TAIL-0.05, ROOF)
    kit.top("boost_pad", -PAD_W/2, PAD_W/2, PAD_FRONT, PAD_REAR, PAD_Y)
    box("pad_socket", (W-0.05, 0.13, TAIL-HEAD-0.06),
        (0, ROOF-0.065, (HEAD+TAIL)/2), backing, 0.035)
    start = len(kit.parts)
    box("pad", (PAD_W, 0.025, PAD_REAR-PAD_FRONT), (0, PAD_Y-0.0125, (PAD_FRONT+PAD_REAR)/2), green, 0.012)
    for z in (PAD_FRONT + 0.35, PAD_FRONT + 2.21, PAD_FRONT + 4.07):
        truck.chevron("phosphor", 1.72, z, 0.51, 0.39, lambda p: PAD_Y, arrow)
    truck.lamp_group("light_boost_pad", kit.parts[start:])
    box("rear_access_seal", (1.91, 1.63, 0.05), (0, 2.16, TAIL-0.005), backing, 0.07)
    box("rear_access_door", (1.77, 1.48, 0.062), (0, 2.16, TAIL+0.012), paint, 0.065)
    for i in range(6):
        box("rear_heat_fin", (0.064, 1.33, 0.082), ((i-2.5)*0.25, 2.16, TAIL+0.034), ribs, 0.017)
    for x in (-0.62, 0.62):
        box("power_latch", (0.22, 0.10, 0.065), (x, 1.44, TAIL+0.048), truck.m_steel(), 0.02)
    for end in (HEAD, TAIL):
        box("end_rail", (W, 0.155, 0.09), (0, ROOF-0.082, end), backing, 0.03)
        for i in range(7):
            x = -1.09 + i*0.32
            kit.prism("end_flash", [(x, ROOF-0.145), (x+0.14, ROOF-0.145),
                      (x+0.22, ROOF-0.025), (x+0.08, ROOF-0.025)], 0.018,
                      (0, 0, end + (-0.045 if end==HEAD else 0.045)), stripe, axis="z", bevel=0)
    truck.fleet_rear(TAIL, W-0.09, 1.38, blink_y=2.85)

