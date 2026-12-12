extends SceneTree
## Prova dei gesti con le dita sulla vista 3D: la rotazione segue le dita, due dita che salgono
## inclinano la vista, staccando un dito la vista non salta, un dito sposta, il pizzico ingrandisce.
## godot --headless --path . -s tests/prova_tocco.gd

var errori := 0
var passate := 0

func controlla(ok: bool, cosa: String) -> void:
	print(("OK    " if ok else "ERRORE ") + cosa)
	if ok:
		passate += 1
	else:
		errori += 1

func tocca(i: int, p: Vector2, giu: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = p
	e.pressed = giu
	invia(e)

func trascina(i: int, da: Vector2, a: Vector2) -> void:
	var passi := 10
	for k in passi:
		var e := InputEventScreenDrag.new()
		e.index = i
		var p0 := da.lerp(a, float(k) / passi)
		var p1 := da.lerp(a, float(k + 1) / passi)
		e.position = p1
		e.relative = p1 - p0
		invia(e)

## due dita che girano insieme attorno al loro centro (il punto medio resta fermo)
func gira_due(c: Vector2, a: Vector2, b: Vector2, gradi: float) -> void:
	var passi := 10
	for k in passi:
		for coppia in [[0, a], [1, b]]:
			var e := InputEventScreenDrag.new()
			e.index = coppia[0]
			var p0 := ruota_intorno(c, coppia[1], gradi * k / passi)
			var p1 := ruota_intorno(c, coppia[1], gradi * (k + 1) / passi)
			e.position = p1
			e.relative = p1 - p0
			invia(e)

func ruota_intorno(c: Vector2, p: Vector2, gradi: float) -> Vector2:
	return c + (p - c).rotated(deg_to_rad(gradi))

func prova_3d(c3: Vector2, terra: Vector3) -> void:
	# (a) rotazione: due dita girano in senso orario, un punto della mappa gira in senso orario attorno al centro
	var s0 := proietta(terra)
	var a3 := c3 + Vector2(-150, 0)
	var b3 := c3 + Vector2(150, 0)
	tocca(0, a3, true)
	tocca(1, b3, true)
	gira_due(c3, a3, b3, 20)
	var s1 := proietta(terra)
	var giro := (s0 - c3).angle_to(s1 - c3)
	controlla(giro > 0.05, "3D: la mappa gira nello stesso verso delle dita (%.1f gradi)" % rad_to_deg(giro))
	# (b) stacco un dito e trascino l'altro: la vista non cambia
	tocca(0, ruota_intorno(c3, a3, 20), false)
	var prima := camera().global_transform
	b3 = ruota_intorno(c3, b3, 20)
	trascina(1, b3, b3 + Vector2(-90, 120))
	await process_frame
	controlla(camera().global_transform.origin.distance_to(prima.origin) < 0.001 and camera().global_transform.basis.is_equal_approx(prima.basis), "3D: staccando un dito la vista non salta")
	tocca(1, b3 + Vector2(-90, 120), false)
	# (c) un dito solo sposta
	prima = camera().global_transform
	tocca(0, c3, true)
	trascina(0, c3, c3 + Vector2(120, -80))
	tocca(0, c3 + Vector2(120, -80), false)
	await process_frame
	controlla(camera().global_transform.origin.distance_to(prima.origin) > 0.05, "3D: un dito sposta la vista")
	# (d) pizzico: le dita si allontanano, la camera si avvicina
	var d0 := distanza()
	tocca(0, c3 + Vector2(-100, 0), true)
	tocca(1, c3 + Vector2(100, 0), true)
	trascina(0, c3 + Vector2(-100, 0), c3 + Vector2(-160, 0))
	tocca(0, c3 + Vector2(-160, 0), false)
	tocca(1, c3 + Vector2(100, 0), false)
	controlla(distanza() < d0 * 0.9, "3D: il pizzico ingrandisce (distanza %.2f -> %.2f)" % [d0, distanza()])
	# (e) due dita che salgono insieme: cambia l'inclinazione
	var p_prima := inclinazione()
	tocca(0, c3 + Vector2(-120, 100), true)
	tocca(1, c3 + Vector2(120, 100), true)
	trascina(0, c3 + Vector2(-120, 100), c3 + Vector2(-120, 20))
	trascina(1, c3 + Vector2(120, 100), c3 + Vector2(120, 20))
	tocca(0, c3 + Vector2(-120, 20), false)
	tocca(1, c3 + Vector2(120, 20), false)
	controlla(absf(inclinazione() - p_prima) > 0.1, "3D: due dita che salgono insieme inclinano la vista (%.2f -> %.2f)" % [p_prima, inclinazione()])

func fine() -> void:
	print("PROVA TOCCO: ", ("tutto a posto (%d verifiche)" % passate) if errori == 0 else ("%d errori, %d verifiche passate" % [errori, passate]))
	quit(1 if errori > 0 else 0)

# ---------------------------------------------------------------- adattamento a Junta (Mappa2D e Mappa3D)
var n: Control       # vista che riceve gli eventi
var m3: Mappa3D

func invia(e: InputEvent) -> void:
	n._gui_input(e)

func proietta(p: Vector3) -> Vector2:
	return m3.cam.unproject_position(p) * (m3.size / Vector2(m3.vp.size))

func camera() -> Camera3D:
	return m3.cam

func distanza() -> float:
	return m3.dist

func inclinazione() -> float:
	return m3.pitch

func prova_2d(m2: Mappa2D) -> void:
	n = m2
	var c := m2.size / 2.0
	m2.zoom = 0.8
	m2.off = Vector2(-200, -150)
	# un dito sposta: il punto sotto il dito resta sotto il dito
	var p0 := c + Vector2(40, 30)
	var w0 := m2._a_mappa(p0)
	tocca(0, p0, true)
	trascina(0, p0, p0 + Vector2(120, -80))
	tocca(0, p0 + Vector2(120, -80), false)
	controlla(m2._a_mappa(p0 + Vector2(120, -80)).distance_to(w0) * m2.zoom < 3.0, "2D: un dito trascina la mappa")
	# pizzico: lo zoom cresce
	var z0 := m2.zoom
	tocca(0, c + Vector2(-100, 0), true)
	tocca(1, c + Vector2(100, 0), true)
	trascina(0, c + Vector2(-100, 0), c + Vector2(-160, 0))
	controlla(m2.zoom > z0 * 1.2, "2D: il pizzico ingrandisce (%.2f -> %.2f)" % [z0, m2.zoom])
	# stacco un dito e trascino l'altro: la mappa non salta
	tocca(0, c + Vector2(-160, 0), false)
	var prima := [m2.off, m2.zoom]
	trascina(1, c + Vector2(100, 0), c + Vector2(200, 60))
	controlla(m2.off.distance_to(prima[0]) < 0.01 and is_equal_approx(m2.zoom, prima[1]), "2D: staccando un dito la mappa non salta")
	tocca(1, c + Vector2(200, 60), false)

func _initialize() -> void:
	root.size = Vector2i(1200, 800)
	var radice := Control.new()
	radice.size = Vector2(1200, 800)
	root.add_child(radice)
	await process_frame
	var m2 := Mappa2D.new()
	m2.size = Vector2(1200, 800)
	radice.add_child(m2)
	await process_frame
	m2.size = Vector2(1200, 800)
	prova_2d(m2)
	m3 = Mappa3D.new()
	m3.size = Vector2(1200, 800)
	radice.add_child(m3)
	await process_frame
	await process_frame
	m3.size = Vector2(1200, 800)
	await process_frame
	m3._camera()
	n = m3
	await prova_3d(proietta(m3.centro), m3.centro + Vector3(1.5, 0, 0.5))
	fine()
