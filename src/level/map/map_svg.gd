## A small SVG writer for the level map.
##
## Godot's SVG rasteriser draws no <text>, so text is drawn as glyph outlines
## taken from the engine's built-in font: each glyph used becomes one path in
## <defs> and every letter is a <use> of it. The saved .svg and the PNG made
## from it therefore look the same, and nothing outside Godot is needed.
##
## Coordinates are pixels of the finished picture, y down. Numbers are written
## with one decimal to keep files small.
class_name MapSvg
extends RefCounted

## Glyph outlines are read at this size and scaled to the size asked for.
const GLYPH_SIZE := 64

static var _font_rid: RID
static var _glyph_path := {}     # glyph index -> path data at GLYPH_SIZE ("" for an empty glyph)
static var _char := {}           # character code -> [glyph index, advance at GLYPH_SIZE]

var width := 0.0
var height := 0.0
var _out := PackedStringArray()
var _used := {}                  # glyph index -> true: the glyphs <defs> must hold

# ---- shapes -----------------------------------------------------------------------

## Opens a group. `id` is written as given (see safe_id()); `attrs` is raw
## attribute text such as 'opacity="0.5"'.
func open(id := "", attrs := "") -> void:
	var a := ""
	if id != "":
		a += ' id="%s"' % id
	if attrs != "":
		a += " " + attrs
	_out.append("<g%s>" % a)

func close() -> void:
	_out.append("</g>")

func rect(x: float, y: float, w: float, h: float, fill: String, stroke := "", stroke_width := 1.0, dash := "", id := "", extra := "") -> void:
	_out.append('<rect%s x="%s" y="%s" width="%s" height="%s"%s%s/>' % [_id(id), n(x), n(y), n(maxf(w, 0.0)), n(maxf(h, 0.0)),
		_paint(fill, stroke, stroke_width, dash), _extra(extra)])

func line(x1: float, y1: float, x2: float, y2: float, stroke: String, stroke_width := 1.0, dash := "", id := "") -> void:
	_out.append('<line%s x1="%s" y1="%s" x2="%s" y2="%s"%s/>' % [_id(id), n(x1), n(y1), n(x2), n(y2),
		_paint("none", stroke, stroke_width, dash)])

func polyline(points: PackedVector2Array, stroke: String, stroke_width := 1.0, dash := "", id := "") -> void:
	if points.size() < 2:
		return
	_out.append('<polyline%s points="%s"%s stroke-linejoin="round" stroke-linecap="round"/>' % [_id(id), _points(points),
		_paint("none", stroke, stroke_width, dash)])

func polygon(points: PackedVector2Array, fill: String, stroke := "", stroke_width := 1.0, dash := "", id := "") -> void:
	if points.size() < 3:
		return
	_out.append('<polygon%s points="%s"%s stroke-linejoin="round"/>' % [_id(id), _points(points),
		_paint(fill, stroke, stroke_width, dash)])

func circle(cx: float, cy: float, r: float, fill: String, stroke := "", stroke_width := 1.0, id := "") -> void:
	_out.append('<circle%s cx="%s" cy="%s" r="%s"%s/>' % [_id(id), n(cx), n(cy), n(r), _paint(fill, stroke, stroke_width, "")])

func path(d: String, fill: String, stroke := "", stroke_width := 1.0, dash := "", id := "") -> void:
	_out.append('<path%s d="%s"%s stroke-linejoin="round" stroke-linecap="round"/>' % [_id(id), d, _paint(fill, stroke, stroke_width, dash)])

## Raw SVG, for the rare shape the helpers above do not cover.
func raw(text: String) -> void:
	_out.append(text)

# ---- text -------------------------------------------------------------------------

## Draws one line of text with its baseline at y. `anchor` is "start",
## "middle" or "end". `halo` draws a white outline under the letters so they
## stay readable over lines. Returns the text's width.
func text(x: float, y: float, s: String, size: float, color: String, anchor := "start", halo := false) -> float:
	var w := text_width(s, size)
	if s.strip_edges() == "":
		return w
	var left := x
	if anchor == "middle":
		left = x - w * 0.5
	elif anchor == "end":
		left = x - w
	var k := size / float(GLYPH_SIZE)
	var uses := PackedStringArray()
	var pen := 0.0
	for i in s.length():
		var g: Array = _glyph(s.unicode_at(i))
		var gi := int(g[0])
		if String(_glyph_path[gi]) != "":
			_used[gi] = true
			uses.append('<use href="#gl%d" x="%s"/>' % [gi, n(pen)])
		pen += float(g[1])
	var body := "".join(uses)
	var place := 'transform="translate(%s %s) scale(%s)"' % [n(left), n(y), str(snappedf(k, 0.0001))]
	if halo:
		_out.append('<g %s fill="#ffffff" stroke="#ffffff" stroke-width="%s" stroke-linejoin="round">%s</g>' % [place, n(3.0 / k), body])
	_out.append('<g %s fill="%s">%s</g>' % [place, color, body])
	return w

## Width in pixels of a line of text at a font size.
static func text_width(s: String, size: float) -> float:
	var total := 0.0
	for i in s.length():
		total += float(_glyph(s.unicode_at(i))[1])
	return total * size / float(GLYPH_SIZE)

## Cuts a text to fit a width, ending it with "..." when it was cut.
static func fit(s: String, size: float, max_width: float) -> String:
	if text_width(s, size) <= max_width:
		return s
	var cut := s
	while cut.length() > 1 and text_width(cut + "...", size) > max_width:
		cut = cut.substr(0, cut.length() - 1)
	return cut.strip_edges() + "..."

## Splits a text into lines no wider than max_width, at spaces.
static func wrap(s: String, size: float, max_width: float) -> PackedStringArray:
	var lines := PackedStringArray()
	var current := ""
	for word in s.split(" ", false):
		var tried := word if current == "" else current + " " + word
		if current != "" and text_width(tried, size) > max_width:
			lines.append(current)
			current = word
		else:
			current = tried
	if current != "":
		lines.append(current)
	return lines

# ---- output -----------------------------------------------------------------------

func to_svg() -> String:
	var defs := PackedStringArray()
	var keys := _used.keys()
	keys.sort()
	for gi: int in keys:
		defs.append('<path id="gl%d" d="%s"/>' % [gi, _glyph_path[gi]])
	return ('<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="%d" height="%d" viewBox="0 0 %d %d">\n'
		% [ceili(width), ceili(height), ceili(width), ceili(height)]
		+ "<defs>%s</defs>\n" % "".join(defs) + "\n".join(_out) + "\n</svg>\n")

func to_image(scale := 1.0) -> Image:
	var img := Image.new()
	if img.load_svg_from_string(to_svg(), scale) != OK:
		return null
	return img

# ---- helpers ----------------------------------------------------------------------

## An id usable in SVG and stable for a level: letters, digits, dots, dashes
## and underscores are kept, anything else becomes "-".
static func safe_id(s: String) -> String:
	var out := ""
	for i in s.length():
		var c := s[i]
		var keep := (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9") or c == "." or c == "_" or c == "-"
		out += c if keep else "-"
	return out

## A number as SVG text with at most one decimal.
static func n(v: float) -> String:
	var r := snappedf(v, 0.1)
	if r == floorf(r):
		return str(int(r))
	return "%.1f" % r

static func _points(points: PackedVector2Array) -> String:
	var parts := PackedStringArray()
	for p in points:
		parts.append("%s,%s" % [n(p.x), n(p.y)])
	return " ".join(parts)

static func _paint(fill: String, stroke: String, stroke_width: float, dash: String) -> String:
	var a := ' fill="%s"' % (fill if fill != "" else "none")
	if stroke != "" and stroke != "none":
		a += ' stroke="%s" stroke-width="%s"' % [stroke, n(stroke_width) if stroke_width >= 0.1 else "0.1"]
		if dash != "":
			a += ' stroke-dasharray="%s"' % dash
	return a

static func _id(id: String) -> String:
	return ' id="%s"' % id if id != "" else ""

static func _extra(extra: String) -> String:
	return " " + extra if extra != "" else ""

## [glyph index, advance] for a character, read once from the built-in font.
## A character the font does not have is drawn as "?".
static func _glyph(code: int) -> Array:
	if _char.has(code):
		return _char[code]
	var ts := TextServerManager.get_primary_interface()
	if not _font_rid.is_valid():
		_font_rid = ThemeDB.fallback_font.get_rids()[0]
	var gi := ts.font_get_glyph_index(_font_rid, GLYPH_SIZE, code, 0)
	if gi == 0 and code != "?".unicode_at(0):
		_char[code] = _glyph("?".unicode_at(0))
		return _char[code]
	if not _glyph_path.has(gi):
		_glyph_path[gi] = _outline(ts, gi)
	var entry := [gi, ts.font_get_glyph_advance(_font_rid, GLYPH_SIZE, gi).x]
	_char[code] = entry
	return entry

## The glyph's contours as SVG path data. Font outlines are quadratic: points
## marked on the curve are corners or ends, the others are control points,
## and two control points in a row imply an on-curve point half way between.
static func _outline(ts: TextServer, gi: int) -> String:
	var c: Dictionary = ts.font_get_glyph_contours(_font_rid, GLYPH_SIZE, gi)
	if c.is_empty():
		return ""
	var pts: PackedVector3Array = c.points
	var out := ""
	var start := 0
	for end: int in c.contours:
		var count := end - start + 1
		if count < 2:
			start = end + 1
			continue
		var first := -1
		for i in count:
			if pts[start + i].z != 0.0:
				first = i
				break
		var begin: Vector2
		if first < 0:
			begin = (_p2(pts[start]) + _p2(pts[start + 1])) * 0.5
			first = 0
		else:
			begin = _p2(pts[start + first])
		out += "M%s %s" % [n(begin.x), n(begin.y)]
		var ctrl := Vector2.INF
		for j in range(1, count + 1):
			var q: Vector3 = pts[start + (first + j) % count]
			var v := _p2(q)
			if q.z != 0.0:
				if ctrl == Vector2.INF:
					out += "L%s %s" % [n(v.x), n(v.y)]
				else:
					out += "Q%s %s %s %s" % [n(ctrl.x), n(ctrl.y), n(v.x), n(v.y)]
					ctrl = Vector2.INF
			else:
				if ctrl != Vector2.INF:
					var mid := (ctrl + v) * 0.5
					out += "Q%s %s %s %s" % [n(ctrl.x), n(ctrl.y), n(mid.x), n(mid.y)]
				ctrl = v
		if ctrl != Vector2.INF:
			out += "Q%s %s %s %s" % [n(ctrl.x), n(ctrl.y), n(begin.x), n(begin.y)]
		out += "Z"
		start = end + 1
	return out

static func _p2(v: Vector3) -> Vector2:
	return Vector2(v.x, v.y)
