"""Mobile lattice crane, ref-crane. Its bridge is stowed, 2.5 m ahead of the
12 m chassis and 2.1 m behind it. A starboard transport saddle leaves a
0.78 m clear strip on the port cab roof. Travel forks and a rear A-frame
exclude a standing capsule under the longer overhangs. The lower truss
chords are 1.05 m above the service deck. Cyan rails rise 0.124 m.
R1: Four-axle carrier, rear turret, stowed bridge, end packs and level rails.
R2: Separated the folded hoist and ballast into compact hanging packs, added
side plates, and laid bright steel grating over the closed walkway.
R3: Added four striped travel jacks with folded shoes, chassis service doors,
turret ventilation and the boom hinge pins.
R4: Recessed a folded J-hook inside the tip housing, banded the aft ballast
face and marked the edges of both bridge ends with cast shoes and amber lamps.
R5: Replaced the repeated hanging packs with a single end pack on each folded
transport fork. Sloping links reopen the silhouette without full-height gaps.
R6: Opened the aft rest into a yellow A-frame with striped shoes and a rung
cradle. A grooved sheave feeds the striped front block. Closer diagonal bays
and paired hydraulic pipes run along the full bridge.
R7: Widened the sheave cheeks to meet the nose chords. Marked the block
sides and pulled the fork back to clear the hook silhouette. Exposed the
striped feet and added a cross-braced end and a cast, vented ballast stack.
R8: Turned the forged hook on its swivel to expose the open throat in the
approach view. Seated the A-frame on three visible pins and deepened the
orange sheave lamps against the yellow cheeks.
"""

import math

import kit
import truck
from kit import box, cyl, mat, prism

FRONT, REAR = -5.95, 5.96
CAB_BACK, CAB_TOP = -3.48, 2.77
BOOM_X, WIDTH, WALK = 0.54, 1.68, 3.60
TIP, END = FRONT-2.5, REAR+2.10
BOTTOM, DECK = 2.89, 1.84
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -37, 4.25, 1.03
PLAYER_VIEW = (3.60, 4.82, 11.7)


def front_hoist(yellow, gold, web):
    """A grooved sheave between two cheek plates, with a reeved travel block."""
    z = TIP + 0.27
    hub_y = 3.215
    cheek = [(TIP + 0.025, WALK - 0.09), (TIP + 0.53, WALK - 0.09),
             (TIP + 0.55, 3.13), (TIP + 0.37, 2.90), (TIP + 0.07, 2.89),
             (TIP + 0.005, 2.95)]
    for side in (-1, 1):
        x = BOOM_X + side * 0.69
        truck.solid_profile("sheave_cheek_" + str(side), cheek, 0.21, gold, 0.027, x)
        cyl("head_axle", 0.126, 0.036, (x + side * 0.114, hub_y, z),
            truck.m_steel(), axis="x", verts=12, bevel=0)
        box("head_lamp_socket", (0.23, 0.28, 0.18),
            (x, 3.39, TIP + 0.045), yellow, 0.03)
        box("light_tip_" + ("l" if side < 0 else "r"), (0.140, 0.162, 0.032),
            (x, 3.39, TIP - 0.045), mat("hoist_lens", "FF6912", 0.3, 0.08, 2.0), 0.014)
    cyl("sheave_shaft", 0.10, 1.47, (BOOM_X, hub_y, z), truck.m_steel(),
        axis="x", verts=12, bevel=0)
    radius = 0.28
    shell = [(z + radius * math.cos(i * math.tau / 14),
              hub_y + radius * math.sin(i * math.tau / 14)) for i in range(14)]
    kit.hull_prism("sheave", shell, 1.07, center=BOOM_X)
    cyl("sheave_barrel", radius - 0.022, 1.06, (BOOM_X, hub_y, z),
        web, axis="x", verts=14, bevel=0)
    for dx in (-0.45, -0.29, -0.13, 0.13, 0.29, 0.45):
        cyl("rope_groove", radius, 0.046, (BOOM_X + dx, hub_y, z),
            truck.m_steel(), axis="x", verts=14, bevel=0)

    # The stowed block sits on short falls. Its anti-sway fork closes the
    # longer opening back to the cab; the two pockets are each <1.6 m high.
    z -= 0.13
    for side in (-1, 1):
        x = BOOM_X + side * 0.187
        cyl("hoist_fall", 0.036, 0.41, (x, 2.85, z), web, axis="y", verts=8, bevel=0)
        kit.hull_box("fall_" + str(side), (0.076, 0.41, 0.076), (x, 2.85, z))
    block = [(-0.33, 2.53), (-0.23, 2.67), (0.23, 2.67), (0.33, 2.53),
             (0.33, 2.27), (0.21, 2.14), (-0.21, 2.14), (-0.33, 2.27)]
    block = [(BOOM_X + dx, y) for dx, y in block]
    prism("hook_block", block, 0.32, (0, 0, z), yellow, axis="z", bevel=0.027)
    kit.hull_prism("hook_block", block, 0.34, center=z, axis="z")
    for side in (-1, 1):
        for stripe in ([(-0.309, 2.37), (-0.309, 2.49), (-0.14, 2.65), (0.00, 2.65)],
                       [(-0.22, 2.16), (-0.08, 2.16), (0.309, 2.54), (0.23, 2.63)]):
            prism("block_stripe", [(BOOM_X + dx, y) for dx, y in stripe], 0.008,
                  (0, 0, z + side * 0.162), truck.m_dark(), axis="z", bevel=0)
        side_stripe = [(z - 0.152, 2.31), (z + 0.141, 2.49),
                       (z + 0.141, 2.56), (z - 0.152, 2.38)]
        prism("block_side_stripe", side_stripe, 0.008, (BOOM_X + side * 0.333, 0, 0),
              truck.m_dark(), bevel=0)
    cyl("swivel_collar", 0.115, 0.092, (BOOM_X, 2.137, z), truck.m_cab(),
        axis="y", verts=12, bevel=0)
    # The broad face of the forging faces the passing lane. Its J opens
    # toward the nose, clear of the anti-sway fork behind it.
    hook = [(-0.105, 2.15), (0.015, 2.15), (0.015, 1.91), (0.058, 1.858),
            (0.13, 1.866), (0.186, 1.934), (0.213, 2.028), (0.247, 1.94),
            (0.225, 1.826), (0.147, 1.752), (0.05, 1.726), (-0.059, 1.763),
            (-0.125, 1.846), (-0.136, 1.947)]
    hook = [(z - dx, y) for dx, y in hook]
    prism("forged_hook", hook, 0.137, (BOOM_X, 0, 0),
          mat("hook_forging", "ABB2BA", 0.50, 0.38), bevel=0.015)
    envelope = [hook[i] for i in (0, 1, 6, 7, 8, 9, 10, 11, 12, 13)]
    kit.hull_prism("stowed_hook", envelope, 0.14, center=BOOM_X)
    a, b = TIP + 0.47, FRONT + 0.04
    shoe = [(a, 1.52), (b, 1.50), (b, 1.75), (a + 0.4, 1.67), (a, 1.61)]
    truck.solid_profile("anti_sway_fork", shoe, 1.13, web, 0.026, BOOM_X)
    for side in (-1, 1):
        brace = [(a + 0.23, 1.62), (a + 0.48, 1.64), (b, BOTTOM),
                 (b - 0.19, BOTTOM)]
        truck.solid_profile("fork_stay_" + str(side), brace, 0.105, truck.m_steel(), 0.015,
                            BOOM_X + side * 0.46)


def aft_rest(yellow, gold):
    """A braced travel cradle, open across the player's rear sightline."""
    a, b = REAR - 0.32, END - 0.08
    # Two runner beams and closely spaced crossbars. There is only 1.49 m
    # under the runners and 1.24 m from the crossbars to the bridge.
    for side in (-1, 1):
        x = BOOM_X + side * 0.54
        truck.solid_box("rest_runner_" + str(side), (0.22, 0.19, b-a),
                        (x, 1.585, (a+b)/2), yellow, 0.025)
    for i in range(6):
        z = a + 0.09 + i * (b - a - 0.18) / 5
        truck.solid_box("cradle_rung_" + str(i), (1.16, 0.12, 0.16),
                        (BOOM_X, 1.59, z), truck.m_steel(), 0)
    station = b - 0.15
    cyl("saddle_lock_pin", 0.108, 0.31, (BOOM_X, BOTTOM - 0.012, station),
        truck.m_steel(), axis="z", verts=12, bevel=0)
    for side in (-1, 1):
        # Two diagonal legs meet under the boom, with a real opening between
        # them. Both the visual casting and the collision follow the taper.
        x = BOOM_X
        leg = [(x + side * dx, y) for dx, y in
               ((0.44, 1.63), (0.67, 1.63), (0.13, BOTTOM + 0.045), (0, BOTTOM + 0.045))]
        prism("rest_leg", leg, 0.24, (0, 0, station), gold, axis="z", bevel=0.021)
        kit.hull_prism("rest_leg_" + str(side), leg, 0.24, center=station, axis="z")
        foot_x = x + side * 0.55
        truck.solid_box("rest_foot_" + str(side), (0.39, 0.28, 0.38),
                        (foot_x, 1.645, station), yellow, 0.024)
        cyl("shoe_lock_pin", 0.062, 0.10, (foot_x - side * 0.055, 1.793, station + 0.115),
            truck.m_steel(), axis="z", verts=10, bevel=0)
        for dx in (-0.17, -0.005):
            stripe = [(foot_x + dx, 1.526), (foot_x + dx + 0.081, 1.526),
                      (foot_x + dx + 0.175, 1.761), (foot_x + dx + 0.094, 1.761)]
            prism("foot_stripe", stripe, 0.012, (0, 0, station + 0.194),
                  truck.m_dark(), axis="z", bevel=0)
        stay = [(a, BOTTOM), (a + 0.19, BOTTOM), (station + 0.04, 1.66),
                (station - 0.17, 1.66)]
        truck.solid_profile("rest_backstay_" + str(side), stay, 0.12, yellow, 0.011,
                            x + side * 0.53)


def build():
    yellow = mat("livery_body", "DEA32E", 0.53, 0.19)
    gold = mat("livery_trim", "F4BA37", 0.48, 0.18)
    web = mat("retracted_sections", "484746", 0.63, 0.28)
    tread = mat("grating", "62696D", 0.70, 0.23)
    cyan = mat("bridge_light", "59E8ED", 0.38, 0.05, 2.6)
    axles = [-4.72, -2.10, 2.63, 4.13]
    truck.fleet_cab(FRONT, CAB_BACK-FRONT, CAB_TOP)
    # Only the exposed shoulder has standing headroom at the lower cab top.
    kit.top("cab", -1.12, BOOM_X-WIDTH/2-0.04, FRONT+1.10, CAB_BACK, CAB_TOP)
    with kit.running_gear():
        truck.wheels(axles, 1.11, radius=0.50)
    kit.hull_info(22800, (0.09,1.09,0.63), 1.11, axles[0], axles[-1])
    base_length = REAR-CAB_BACK
    truck.solid_box("drive_frame", (2.06,0.91,base_length-0.18),
                    (0,0.915,(REAR+CAB_BACK-0.18)/2), truck.m_dark(), 0.055)
    truck.solid_box("service_deck", (2.43,DECK-1.13,base_length),
                    (0,(1.13+DECK)/2,(REAR+CAB_BACK)/2), yellow, 0.07)
    truck.solid_box("slew_ring", (2.21,0.21,2.80), (0.04,DECK+0.105,3.27), web, 0.085)
    turret = [(1.71,2.02),(3.32,2.02),(3.32,2.76),(2.94,2.99),(2.10,2.99),(1.71,2.59)]
    for s in (-1,1):
        # Four upright travel jacks on the carrier; the feet are locked up.
        for z in (CAB_BACK+0.33, REAR-0.38):
            x = s*1.17
            truck.solid_box("jack_"+str((s,z)), (0.30,1.29,0.40), (x,1.24,z), truck.m_cab(), 0.04)
            box("shoe", (0.33,0.12,0.53), (x,0.62,z), truck.m_steel(), 0.022)
            box("jack_face", (0.041,1.04,0.29), (s*1.323,1.25,z), gold, 0.018)
            for i in range(3):
                y = 0.76+i*0.25
                prism("jack_stripe", [(z-0.14,y),(z+0.14,y+0.16),
                      (z+0.14,y+0.255),(z-0.14,y+0.095)], 0.012,
                      (s*1.348,0,0), truck.m_dark(), axis="x", bevel=0)
        for z in (-0.62,0.55,1.72):
            box("service_door", (0.062,0.54,1.08), (s*1.216,1.48,z), gold, 0.028)
            box("door_latch", (0.036,0.049,0.15), (s*1.25,1.66,z+0.34), web, 0)
        for z in (-0.62,0.55):
            for i in range(3):
                box("cooling_slot", (0.024,0.043,0.77), (s*1.25,1.39+i*0.076,z), web, 0)
    # Two convex castings: rear counterweight and the forward hinge cheeks.
    weight = [(3.13, 2.06), (5.37, 2.06), (5.57, 2.19), (5.57, 2.51),
              (5.38, 2.73), (3.23, 2.73), (3.10, 2.59)]
    truck.solid_profile("turret_counterweight", weight, 2.27, yellow, 0.055, 0.046)
    box("ballast_grille", (1.05, 0.26, 0.04), (0.046, 2.36, 5.57), web, 0.019)
    for y in (2.28, 2.36, 2.44):
        box("ballast_louvre", (0.92, 0.029, 0.05), (0.046, y, 5.59), gold, 0)
    for side in (-1, 1):
        box("ballast_corner_marker", (0.28, 0.05, 0.032),
            (0.046 + side * 0.81, 2.25, 5.57), truck.m_amber_marker(), 0)

    truck.solid_profile("headstock", turret, 1.79, gold, 0.06, 0.20)
    # Retracted sections and hoses sit behind the yellow truss. The full
    # grating above and flanges below enclose these shallow mechanical bays.
    core_front = TIP + 0.53
    core_mid = (core_front + END) / 2
    kit.hull_box("retracted_boom", (WIDTH - 0.18, WALK - 0.10 - BOTTOM, END - core_front),
                 (BOOM_X, (WALK - 0.10 + BOTTOM) / 2, core_mid))
    box("inner_section", (1.20, 0.36, END - core_front),
        (BOOM_X, 3.19, core_mid), web, 0.043)
    box("lower_flange", (WIDTH - 0.12, 0.09, END - core_front),
        (BOOM_X, BOTTOM + 0.045, core_mid), truck.m_cab(), 0.018)
    for side in (-1, 1):
        for y in (3.08, 3.31):
            cyl("slide_tube", 0.075, END - core_front,
                (BOOM_X + side * 0.63, y, core_mid), truck.m_steel(), axis="z", verts=8, bevel=0)
    truck.solid_box("walkway", (WIDTH,0.10,END-TIP),
                    (BOOM_X,WALK-0.05,(TIP+END)/2), tread, 0.026)
    stringer = mat("galvanised_grate", "ABB3AF", 0.72, 0.18)
    for i in range(56):
        z = TIP+0.14+i*(END-TIP-0.28)/55
        box("grate_bar", (WIDTH-0.13,0.014,0.038), (BOOM_X,WALK+0.002,z), stringer, 0)
    for dx in (-0.48,0,0.48):
        box("grate_stringer", (0.033,0.012,END-TIP-0.15), (BOOM_X+dx,WALK+0.006,(TIP+END)/2), stringer, 0)
    kit.top("boom", BOOM_X-WIDTH/2, BOOM_X+WIDTH/2, TIP, END, WALK)
    for side in (-1,1):
        x = BOOM_X+side*(WIDTH/2-0.045)
        for y in (BOTTOM+0.045,WALK-0.09):
            box("box_chord", (0.12,0.10,END-TIP), (x,y,(TIP+END)/2), gold, 0.02)
        step = (END - TIP) / 22
        for i in range(22):
            z = TIP + i * step
            ya, yb = (BOTTOM + 0.052, WALK - 0.10) if i % 2 == 0 else (WALK - 0.10, BOTTOM + 0.052)
            diagonal = [(z, ya - 0.047), (z + step, yb - 0.047),
                        (z + step, yb + 0.047), (z, ya + 0.047)]
            prism("lattice_diagonal", diagonal, 0.09, (x, 0, 0), gold, bevel=0)
        for i in range(2, 22, 4):
            z = TIP + i * step
            box("lattice_splice", (0.133, WALK - BOTTOM - 0.047, 0.145),
                (x, (WALK + BOTTOM - 0.047) / 2, z), yellow, 0.009)
        with kit.looks_only():
            box("light_rail_"+("l" if side<0 else "r"), (0.046,0.042,END-TIP-0.13),
                (x,WALK+0.103,(TIP+END)/2), cyan, 0.012)
            for i in range(9):
                box("rail_clip", (0.05,0.11,0.066), (x,WALK+0.044,TIP+0.15+i*(END-TIP-0.3)/8),
                    truck.m_cab(), 0)
    for side in (-1, 1):
        end_web = [(BOOM_X + side * dx, y) for dx, y in
                   ((0.01, BOTTOM + 0.07), (0.15, BOTTOM + 0.07),
                    (0.75, WALK - 0.12), (0.59, WALK - 0.12))]
        prism("rear_end_diagonal", end_web, 0.058, (0, 0, END + 0.021),
              gold, axis="z", bevel=0.007)
    box("end_sill", (WIDTH - 0.08, 0.09, 0.092), (BOOM_X, BOTTOM + 0.052, END),
        yellow, 0.013)
    front_hoist(yellow, gold, web)
    aft_rest(yellow, gold)
    for end, sign in ((TIP,-1),(END,1)):
        box("bridge_end_casting", (WIDTH,0.21,0.09), (BOOM_X,WALK-0.11,end-sign*0.015), gold, 0.022)
        for dx in (-0.60,0.60):
            box("end_marker", (0.18,0.065,0.025), (BOOM_X+dx,WALK-0.10,end+sign*0.037),
                truck.m_amber_marker(), 0.008)
    for s in (-1,1):
        for i in range(4):
            box("turret_vent", (0.032,0.049,0.75), (0.046+s*1.14,2.22+i*0.092,4.50), web, 0)
        cyl("hinge_boss",0.23,0.08,(0.20+s*0.90,2.67,2.41),truck.m_cab(),axis="x",verts=12,bevel=0)
        cyl("hinge_pin",0.14,0.09,(0.20+s*0.93,2.67,2.41),gold,axis="x",verts=8,bevel=0)
    truck.fleet_rear(REAR, 2.38, 1.36, blink_y=1.70)

