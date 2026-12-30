## The meaning colours of every signal a player must read (lamps, lasers,
## outlines, the HUD's good and bad), one palette per colour-vision setting,
## and the flash rule. Settings "Colour-blind signals" (colour_mode) and
## "Reduce flashing" (reduce_flashing); Feel applies the run's settings here
## (apply), so a bot's run uses the defaults.
##
## Roles: danger (stop, live, deadly), warn (about to, charging), go (open,
## safe to take), info (the landing side, neutral marks), good and bad (the
## HUD's split and finish against the best). The palettes were picked so the
## four world roles stay at least 30 apart (CIELAB distance) under the
## simulated colour vision each mode is for (Machado 2009, full severity;
## tests/look/test_signal_palette.gd measures it):
##   normal       red, amber, green, cyan; good green, bad red
##   red_green    (deuteranopia, protanopia) deep red, yellow, blue, pale
##                cyan; good blue, bad orange
##   blue_yellow  (tritanopia) deep red, amber, blue, cyan; good blue, bad red
## The deep red has almost no green: an emissive red with more clips toward
## orange on screen (Standard view), and orange beside yellow is what a
## deuteranope cannot tell apart.
## Colour is never the only cue: every signal also differs by shape, pattern,
## position, text or rhythm (the design notes, "Signals without
## colour").
##
## swap(colour) maps any lamp colour of the normal palette to its role in the
## current mode by hue (a red lamp to danger, amber or orange to warn, green to
## go, cyan to info; white, grey and dark colours stay), at the lamp's own
## brightness. tint(material) keeps a material's colours swapped, now and
## whenever the mode changes, so a setting changed in the pause menu shows at
## once.
##
## Flashing: blink(t, hz) and pulse(t, hz) are what every strobe, beacon and
## warning lamp asks. Normally a square wave at the asked rate. With Reduce
## flashing on, blink() holds steady (the lamp is lit while it warns) and
## pulse() is a gentle swell, at most REDUCED_HZ times a second and never
## darker than REDUCED_FLOOR of full brightness (under the three flashes a
## second of the photosensitivity guidance, and low contrast).
class_name SignalPalette
extends RefCounted

const MODES := ["normal", "red_green", "blue_yellow"]
const REDUCED_HZ := 1.5
const REDUCED_FLOOR := 0.6
## A one-off burst (an explosion's fireball and light) peaks this much lower.
const REDUCED_PEAK := 0.5

const PALETTES := {
	"normal": {
		"danger": Color(1.0, 0.12, 0.08), "warn": Color(1.0, 0.58, 0.06), "go": Color(0.2, 1.0, 0.4),
		"info": Color(0.2, 0.95, 1.0), "good": Color(0.45, 1.0, 0.6), "bad": Color(1.0, 0.36, 0.3),
	},
	"red_green": {
		"danger": Color(1.0, 0.03, 0.01), "warn": Color(1.0, 0.95, 0.1), "go": Color(0.1, 0.45, 1.0),
		"info": Color(0.6, 0.9, 1.0), "good": Color(0.4, 0.7, 1.0), "bad": Color(1.0, 0.55, 0.1),
	},
	"blue_yellow": {
		"danger": Color(1.0, 0.03, 0.01), "warn": Color(1.0, 0.58, 0.06), "go": Color(0.1, 0.5, 1.0),
		"info": Color(0.2, 0.95, 1.0), "good": Color(0.4, 0.7, 1.0), "bad": Color(1.0, 0.36, 0.3),
	},
}

static var mode := "normal"
static var reduce_flashing := false
## Goes up by one at every change of mode or flashing (a node that caches a look compares it).
static var revision := 0
static var _tinted: Array = []        # [WeakRef(material), albedo or colour, emission, gap-lamp low or -1]

## The run's settings (a GameSettings or anything with colour_mode and reduce_flashing).
static func apply(settings: Object) -> void:
	if settings == null:
		configure("normal", false)
		return
	var m: Variant = settings.get("colour_mode") if "colour_mode" in settings else "normal"
	var r: Variant = settings.get("reduce_flashing") if "reduce_flashing" in settings else false
	configure(String(m), bool(r))

static func configure(p_mode: String, p_reduce: bool) -> void:
	var want := p_mode if p_mode in MODES else "normal"
	if want == mode and p_reduce == reduce_flashing:
		return
	mode = want
	reduce_flashing = p_reduce
	revision += 1
	_refresh()

## The colour of a role in the current mode.
static func colour(role: String) -> Color:
	return (PALETTES[mode] as Dictionary).get(role, Color.WHITE)

## The role a lamp colour of the normal palette plays ("" for white, grey or dark).
static func role_of(c: Color) -> String:
	if c.s < 0.35 or c.v < 0.25:
		return ""
	var h := c.h
	if h < 0.045 or h > 0.93:
		return "danger"
	if h < 0.18:
		return "warn"
	if h >= 0.22 and h < 0.47:
		return "go"
	if h >= 0.47 and h < 0.56:
		return "info"
	return ""

## A lamp colour in the current mode: its role's colour at the lamp's own
## brightness (HSV value), alpha kept; the colour itself in the normal mode or
## when it plays no role.
static func swap(c: Color) -> Color:
	if mode == "normal":
		return c
	var role := role_of(c)
	if role == "":
		return c
	var to := colour(role)
	return Color(to.r * c.v, to.g * c.v, to.b * c.v, c.a)

## Keep `material`'s signal colours in the current mode, now and after every
## change of mode: a StandardMaterial3D's albedo and emission as it has them
## now (swapped), a gap lamp's (a ShaderMaterial's) `color` and, with Reduce
## flashing, a shallower pulse (`low`). In the normal mode it is left as made.
static func tint(material: Material) -> Material:
	if material == null:
		return material
	var e: Array
	if material is StandardMaterial3D:
		var m := material as StandardMaterial3D
		e = [weakref(material), m.albedo_color, m.emission, -1.0]
	elif material is ShaderMaterial:
		var sm := material as ShaderMaterial
		var low: Variant = sm.get_shader_parameter("low")
		var c: Variant = sm.get_shader_parameter("color")
		e = [weakref(material), c if c is Color else Color.WHITE, Color.BLACK, float(low) if low != null else 0.45]
	else:
		return material
	_tinted.append(e)
	if _tinted.size() > 4096 and _tinted.size() % 512 == 0:
		_prune()
	_paint(e)
	return material

static func _paint(e: Array) -> void:
	var material: Variant = (e[0] as WeakRef).get_ref()
	if material is StandardMaterial3D:
		var m := material as StandardMaterial3D
		m.albedo_color = swap(e[1])
		m.emission = swap(e[2])
	elif material is ShaderMaterial:
		var s := material as ShaderMaterial
		s.set_shader_parameter("color", swap(e[1]))
		s.set_shader_parameter("low", maxf(float(e[3]), REDUCED_FLOOR) if reduce_flashing else float(e[3]))

static func _refresh() -> void:
	_prune()
	for e: Array in _tinted:
		_paint(e)

static func _prune() -> void:
	_tinted = _tinted.filter(func(e: Array) -> bool: return (e[0] as WeakRef).get_ref() != null)

# --- Flashing -----------------------------------------------------------------------

## Whether a blinking lamp is lit at time `t` (seconds) blinking `hz` times a
## second, lit for `duty` of each blink. Steady with Reduce flashing.
static func blink(t: float, hz: float, duty := 0.5) -> bool:
	if reduce_flashing:
		return true
	return fposmod(t * hz, 1.0) < duty

## How bright a flashing lamp is at time `t` (0..1): a square wave of `hz`
## normally; with Reduce flashing a swell between REDUCED_FLOOR and 1 at no
## more than REDUCED_HZ.
static func pulse(t: float, hz: float, duty := 0.5) -> float:
	if not reduce_flashing:
		return 1.0 if fposmod(t * hz, 1.0) < duty else 0.0
	return pulse_cycles(t * minf(hz, REDUCED_HZ))

## The reduced swell at `cycles` full cycles (for a lamp whose rate changes:
## pass its own cycle count, slowed to REDUCED_HZ at most).
static func pulse_cycles(cycles: float) -> float:
	return REDUCED_FLOOR + (1.0 - REDUCED_FLOOR) * (0.5 + 0.5 * cos(TAU * cycles))

## A one-off burst's brightness scale (an explosion).
static func burst_scale() -> float:
	return REDUCED_PEAK if reduce_flashing else 1.0

# --- Colour vision (for the tests and the docs) ------------------------------------

## Machado, Oliveira and Fernandes (2009), severity 1, on linear RGB.
const SIMULATE := {
	"protan": [Vector3(0.152286, 1.052583, -0.204868), Vector3(0.114503, 0.786281, 0.099216), Vector3(-0.003882, -0.048116, 1.051998)],
	"deutan": [Vector3(0.367322, 0.860646, -0.227968), Vector3(0.280085, 0.672501, 0.047413), Vector3(-0.011820, 0.042940, 0.968881)],
	"tritan": [Vector3(1.255528, -0.076749, -0.178779), Vector3(-0.078411, 0.930809, 0.147602), Vector3(0.004733, 0.691367, 0.303900)],
}

## `c` as seen with `kind` ("protan", "deutan", "tritan") colour vision, in linear RGB.
static func simulate(c: Color, kind: String) -> Vector3:
	var l := Vector3(c.srgb_to_linear().r, c.srgb_to_linear().g, c.srgb_to_linear().b)
	if not SIMULATE.has(kind):
		return l
	var m: Array = SIMULATE[kind]
	return Vector3(clampf((m[0] as Vector3).dot(l), 0.0, 1.0), clampf((m[1] as Vector3).dot(l), 0.0, 1.0), clampf((m[2] as Vector3).dot(l), 0.0, 1.0))

## CIELAB of a linear RGB colour (D65).
static func lab(l: Vector3) -> Vector3:
	var x := (0.4124 * l.x + 0.3576 * l.y + 0.1805 * l.z) / 0.95047
	var y := 0.2126 * l.x + 0.7152 * l.y + 0.0722 * l.z
	var z := (0.0193 * l.x + 0.1192 * l.y + 0.9505 * l.z) / 1.08883
	var f := func(t: float) -> float: return pow(t, 1.0 / 3.0) if t > 0.008856 else 7.787 * t + 16.0 / 116.0
	var fx: float = f.call(x)
	var fy: float = f.call(y)
	var fz: float = f.call(z)
	return Vector3(116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz))

## How far apart two colours look with `kind` colour vision ("" for normal).
static func distance(a: Color, b: Color, kind := "") -> float:
	return lab(simulate(a, kind)).distance_to(lab(simulate(b, kind)))
