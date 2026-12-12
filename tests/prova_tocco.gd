extends Node
## Prova dei gesti con le dita sulla mappa:
## la rotazione segue le dita, due dita inclinano la vista 3D, la mappa non salta quando si staccano le dita.

var errori := 0
var invia: Callable

func controlla(ok: bool, cosa: String) -> void:
	print(("OK    " if ok else "ERRORE ") + cosa)
	if not ok:
		errori += 1

func tocca(i: int, p: Vector2, giu: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = p
	e.pressed = giu
	invia.call(e)

func trascina(i: int, da: Vector2, a: Vector2) -> void:
	# a piccoli passi, come le dita vere
	var passi := 10
	for k in passi:
		var e := InputEventScreenDrag.new()
		e.index = i
		var p0 := da.lerp(a, float(k) / passi)
		var p1 := da.lerp(a, float(k + 1) / passi)
		e.position = p1
		e.relative = p1 - p0
		invia.call(e)

## due dita che girano insieme attorno al loro centro (il punto medio resta fermo: niente spostamento)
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
			invia.call(e)

## due dita che salgono insieme di 100 px
func sali_due(c: Vector2) -> void:
	tocca(0, c + Vector2(-120, 100), true)
	tocca(1, c + Vector2(120, 100), true)
	trascina(0, c + Vector2(-120, 100), c + Vector2(-120, 0))
	trascina(1, c + Vector2(120, 100), c + Vector2(120, 0))
	tocca(0, c + Vector2(-120, 0), false)
	tocca(1, c + Vector2(120, 0), false)

## pizzico: le dita si allontanano
func pizzico(c: Vector2) -> void:
	tocca(0, c + Vector2(-100, 0), true)
	tocca(1, c + Vector2(100, 0), true)
	trascina(0, c + Vector2(-100, 0), c + Vector2(-160, 0))
	tocca(0, c + Vector2(-160, 0), false)
	tocca(1, c + Vector2(100, 0), false)

func ruota_intorno(c: Vector2, p: Vector2, gradi: float) -> Vector2:
	return c + (p - c).rotated(deg_to_rad(gradi))

func fine() -> void:
	print("PROVA TOCCO: ", "tutto a posto" if errori == 0 else "%d errori" % errori)
	get_tree().quit(1 if errori > 0 else 0)

## godot --headless --path . tests/prova_tocco.tscn
## (la vista ricostruisce la sua telecamera: la si chiede ogni volta)
## (un dito, sul tavolo della Strada, gira la vista o trascina le carte: qui si provano i gesti a due dita)
func _ready() -> void:
	var s = preload("res://scenes/gioca.tscn").instantiate()
	add_child(s)
	s.inizio.regolamento = 1
	s.inizio.giocatori = 3
	s.inizio.bot = 2
	s.inizio.velocita = s.inizio.VELOCITA.size() - 1
	s.comincia()
	var gs: GameState = s.ctl.gs
	while not gs.pending_choice.is_empty():
		s.ctl.choose(int((gs.pending_choice["options"] as Array)[0]))
	s._turni_dei_bot()
	s._aggiorna()
	await get_tree().process_frame
	await get_tree().process_frame
	invia = func(e): s._unhandled_input(e)
	var c := Vector2(get_viewport().get_visible_rect().size) / 2.0
	var terra: Vector3 = s._orbita.mira * BoardLayout3D.U + Vector3(200, 0, 100) * BoardLayout3D.U
	var s0: Vector2 = s.vista._cam.unproject_position(terra)
	var a := c + Vector2(-150, 0)
	var b := c + Vector2(150, 0)
	tocca(0, a, true)
	tocca(1, b, true)
	gira_due(c, a, b, 20)
	var s1: Vector2 = s.vista._cam.unproject_position(terra)
	var giro := (s0 - c).angle_to(s1 - c)
	controlla(giro > 0.05, "il tavolo gira nello stesso verso delle dita (%.1f gradi)" % rad_to_deg(giro))
	tocca(0, ruota_intorno(c, a, 20), false)
	var prima := [s._orbita.mira, s._orbita.distanza, s._orbita.imbardata, s._orbita.inclinazione]
	b = ruota_intorno(c, b, 20)
	trascina(1, b, b + Vector2(-90, 120))
	controlla(s._orbita.mira.is_equal_approx(prima[0]) and s._orbita.distanza == prima[1] and s._orbita.imbardata == prima[2] and s._orbita.inclinazione == prima[3], "staccando un dito la vista non salta")
	tocca(1, b + Vector2(-90, 120), false)
	var d0: float = s._orbita.distanza
	pizzico(c)
	controlla(s._orbita.distanza < d0 * 0.9, "il pizzico avvicina (distanza %.0f -> %.0f)" % [d0, s._orbita.distanza])
	var m0: Vector3 = s._orbita.mira
	var i0: float = s._orbita.inclinazione
	sali_due(c)
	controlla(absf(s._orbita.inclinazione - i0) > 5.0 and s._orbita.inclinazione < i0, "due dita che salgono insieme inclinano la vista (inclinazione %.0f -> %.0f)" % [i0, s._orbita.inclinazione])
	controlla(not s._orbita.mira.is_equal_approx(m0), "due dita che scorrono spostano il tavolo")
	fine()
