class_name Bandiere
extends RefCounted
## Le due bandiere del Golpe, disegnate (niente simboli di font):
## - il Presidente: la bandiera nazionale della Repubblica delle Banane (verde, giallo, verde con la banana)
## - i Ribelli: rosso e nero in diagonale con la stella bianca

const VERDE := Color(0.13, 0.45, 0.22)
const GIALLO := Color(0.98, 0.83, 0.2)
const ROSSO := Color(0.78, 0.12, 0.08)
const NERO := Color(0.1, 0.08, 0.07)

## disegna una bandiera che sventola: angolo in alto a sinistra in p, larghezza w, altezza h
static func disegna(ci: CanvasItem, p: Vector2, w: float, h: float, parte: String, alfa := 1.0, t := 0.0) -> void:
	var n := 10
	for i in n:
		var x0 := float(i) / n
		var x1 := float(i + 1) / n
		var o0 := sin(t * 5.0 + x0 * 6.0) * h * 0.08 * x0
		var o1 := sin(t * 5.0 + x1 * 6.0) * h * 0.08 * x1
		var a0 := p + Vector2(x0 * w, o0)
		var a1 := p + Vector2(x1 * w, o1)
		var luce := 0.9 + 0.1 * cos(t * 5.0 + x0 * 6.0)
		if parte == "r":
			# diagonale: sopra rosso, sotto nero
			var d0 := 1.0 - x0
			var d1 := 1.0 - x1
			ci.draw_colored_polygon(PackedVector2Array([a0, a1, a1 + Vector2(0, h * d1), a0 + Vector2(0, h * d0)]), _l(ROSSO, luce, alfa))
			ci.draw_colored_polygon(PackedVector2Array([a0 + Vector2(0, h * d0), a1 + Vector2(0, h * d1), a1 + Vector2(0, h), a0 + Vector2(0, h)]), _l(NERO, luce, alfa))
		else:
			for k in 3:
				var c := GIALLO if k == 1 else VERDE
				ci.draw_colored_polygon(PackedVector2Array([a0 + Vector2(0, h * k / 3.0), a1 + Vector2(0, h * k / 3.0),
					a1 + Vector2(0, h * (k + 1) / 3.0), a0 + Vector2(0, h * (k + 1) / 3.0)]), _l(c, luce, alfa))
	var c := p + Vector2(w * 0.5, h * 0.5 + sin(t * 5.0 + 3.0) * h * 0.04)
	if parte == "r":
		stella(ci, c, h * 0.26, Color(1, 1, 1, alfa))
	else:
		banana(ci, c, h * 0.3, alfa)

static func _l(c: Color, k: float, a: float) -> Color:
	return Color(c.r * k, c.g * k, c.b * k, a)

static func stella(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var ang := -PI / 2.0 + i * PI / 5.0
		var rr := r if i % 2 == 0 else r * 0.42
		pts.append(c + Vector2(cos(ang), sin(ang)) * rr)
	ci.draw_colored_polygon(pts, col)

static func banana(ci: CanvasItem, c: Vector2, r: float, alfa: float) -> void:
	# una banana stilizzata (mezzaluna) marrone sul giallo
	var pts := PackedVector2Array()
	for i in 13:
		var ang := PI * 0.15 + i * PI * 0.7 / 12.0
		pts.append(c + Vector2(cos(ang), sin(ang)) * r - Vector2(0, r * 0.6))
	for i in 13:
		var ang := PI * 0.85 - i * PI * 0.7 / 12.0
		pts.append(c + Vector2(cos(ang), sin(ang)) * r * 0.8 - Vector2(0, r * 0.75))
	ci.draw_colored_polygon(pts, Color(0.45, 0.3, 0.1, alfa))
