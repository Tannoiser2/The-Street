# res://scripts/view/gioca.gd
# La plancia giocabile. Si comincia dalla schermata di scelta - quanti
# giocatori, quanti bot - e i posti sono in ordine: prima gli umani, poi i
# bot. Se gli umani sono piu' di uno si gioca a turno sullo stesso schermo,
# e l'interfaccia e' sempre di chi ha il turno: le sue risorse in alto, il
# suo obiettivo segreto scoperto, i suoi posti accesi.
# Ogni modifica passa dal GameController, mai da qui: questo script legge lo
# stato, mostra le opzioni e chiama i comandi.
#
# COME SI GIOCA, ed e' anche il motivo per cui l'elenco a menu non c'e' piu':
# le carte stanno sul tavolo, quindi si scelgono sul tavolo. Clicchi una carta
# del mercato e si accendono tutti i posti dove quell'edificio puo' andare;
# clicchi un potenziamento o un personaggio e si accendono gli edifici che
# possono riceverlo; clicchi il posto acceso e l'azione e' fatta.
# Niente scritte che galleggiano sopra le carte: il nome e i numeri escono in
# un riquadro che segue il mouse, e solo per la carta puntata.
extends Node3D

# Chi siede al tavolo. Finche' `ctl` e' null siamo alla schermata di scelta:
# e' quello, e non una variabile in piu', a dire in che schermo siamo.
# Pubblica di proposito: e' la scelta che la schermata d'inizio mostra e che
# i test pilotano per cominciare una partita senza cliccare.
var inizio := ScelteInizio.new()

# La vista si preloada una volta sola: dallo stesso script viene anche il
# colore dei giocatori, che serve all'interfaccia pure a tavolo sparecchiato.
const VISTA := preload("res://scripts/view/board_view_3d.gd")

# Il giocatore per cui l'interfaccia sta lavorando: chi ha il turno, se e'
# umano. -1 quando tocca a un bot o la partita non e' cominciata, e allora
# non si puo' fare niente - nemmeno vedere l'obiettivo segreto di nessuno.
func _io() -> int:
	if ctl == null: return -1
	return ctl.gs.current_index if inizio.e_umano(ctl.gs.current_index) else -1

# Di chi mostrare risorse e punteggio in alto. Di norma e' chi ha il turno;
# in una partita di soli bot non c'e' nessun umano e si guarda giocare quello
# di turno, che e' meglio di una riga vuota.
# La v2 si riconosce dal file dati caricato, non da una variabile della vista.
func _v2() -> bool:
	return (str(CardDB.ruleset).begins_with("v2") or str(CardDB.ruleset).begins_with("v3"))

# LA V3 A SCHERMO (registro 176). Il lavoratore e' un Personaggio: prima di
# piazzarlo si sceglie quale, fra quelli presi al draft e non ancora usati;
# senza scegliere va il primo, come fa il controller. Dopo l'attivazione il
# gioco puo' chiedere quale edificio della colonna usare (la "scelta" stile
# Caylus, registro 170): e' una pending_choice di tipo "edificio", che si
# risolve cliccando l'edificio sul tavolo o un tasto sotto la barra.
func _v3() -> bool:
	return PersonaggiV3.attivo()

var _personaggio_scelto := ""

# Il Personaggio che il prossimo piazzamento usera' (v3): quello scelto se e'
# ancora libero, se no il primo libero; "" fuori dalla v3.
func _lavoratore() -> String:
	if ctl == null or not _v3() or _io() < 0: return ""
	var liberi: Array[String] = ctl.personaggi_liberi(ctl.gs.players[_io()])
	if liberi.is_empty(): return ""
	if _personaggio_scelto in liberi: return _personaggio_scelto
	return liberi[0]

func _nome_personaggio(cid: String) -> String:
	return str(CardDB.characters[cid]["name"]) if CardDB.characters.has(cid) else cid

func _in_vetrina() -> int:
	if ctl == null: return -1
	# A partita finita si mostra il vincitore, non chi ha mosso per ultimo:
	# e' l'unico giocatore che interessi ancora, e vederne un altro accanto
	# alla riga "vincitore: giocatore 3" confondeva e basta.
	if ctl.gs.phase == Enums.Phase.FINE_PARTITA: return Scoring.winner(ctl.gs)
	return ctl.gs.current_index

# Il mouse fa tre cose e non devono pestarsi i piedi: il sinistro trascinato
# gira il tabellone, il sinistro premuto e rilasciato fermo sceglie, il destro
# sposta e la rotella avvicina. Il confine fra "clic" e "trascinata" e' una
# soglia in pixel: sotto quella il gesto resta un clic, cosi' una mano che
# trema non fa girare il tavolo e non fa perdere la selezione.
const SOGLIA_TRASCINAMENTO := 5.0

var ctl: GameController
var vista: Node3D
var _hud: Control
var _colonna_sotto_mouse := -1
var _messaggio := ""
# La cronaca (registro 146): le ultime mosse raccontate, la piu' recente in
# testa. Ogni voce: {"righe": Array[String], "mia": bool}.
var _cronaca: Array = []
const CRONACA_VOCI := 6

# La carta scelta, {} se nessuna: {"kind": ..., "id": ...}. Da lei discendono
# i bersagli accesi.
var _scelta: Dictionary = {}
var _bersagli: Array = []            # AvailableActions.Voce, una per bersaglio
# Il bersaglio acceso che il mouse sta puntando adesso, null se nessuno: e'
# quello che la barra di stato descrive. Si ricalcola sempre dai `_bersagli`
# correnti, mai conservato oltre, cosi' non puo' restare indietro.
var _sotto_mouse: AvailableActions.Voce = null
var _bottoni: Array = []             # {"rect", "voce"} per le azioni senza carta

# Il riquadro che segue il mouse: sostituisce tutte le scritte che prima
# galleggiavano sul tavolo.
var _nota: PackedStringArray = PackedStringArray()
var _nota_dove := Vector2.ZERO

# Il riepilogo finale sta aperto appena la partita finisce; si chiude per
# guardare il tavolo con le eredita' scoperte, e si riapre col suo tasto.
var _riepilogo_aperto := true

# LA RIVELAZIONE DELL'EVENTO (registro 210). Il designer: "quando rivelato
# mettilo al centro dello schermo per rivelarlo e far vedere quali edifici
# crollano". A fine era la carta dell'evento compare al centro, con l'elenco
# degli edifici colpiti, e quegli edifici si accendono di rosso sul tavolo.
# Finche' resta aperta i bot aspettano; un clic la chiude.
var _rivelazione: Dictionary = {}
var _era_rivelata := 0
const ROSSO_CROLLO := Color(1.0, 0.36, 0.28)
var _tex_evento: Texture2D = null
# Dopo l'ok: i secondi che restano allo sgretolamento, e chi crolla.
var _attesa_crolli := 0.0
var _crollati_in_corso: Array = []

# Quanto manca al prossimo turno di bot, in secondi.
var _attesa := 0.0

var _orbita: CameraOrbita = null
var _premuto := MOUSE_BUTTON_NONE
var _partenza := Vector2.ZERO
var _trascinato := false

# IL TOCCO (iPad). Il tocco non diventa piu' un mouse finto
# (`emulate_mouse_from_touch` spento): un dito che trascinava era il tasto
# sinistro, cioe' solo rotazione, e un tocco tremava piu' dei 5 pixel di
# soglia e diventava una rotazione invece di una scelta. Qui: un dito ruota,
# tocca e trascina le carte; due dita pizzicano per lo zoom e scorrono per
# spostare il tavolo.
const SOGLIA_TOCCO := 22.0
var tocco := ToccoMappa.new()
var _tocchi: Dictionary = {}
var _pizzico := 0.0
var _centro_dita := Vector2.ZERO

# IL TRASCINAMENTO DELLE CARTE: premendo su una carta del mercato o della fila
# e trascinando, la carta si sceglie, i posti si accendono e la si lascia
# sul posto voluto. Senza trascinare resta il tocco-tocco di sempre.
var _carta_presa: Dictionary = {}
var _porta_carta := false

func _exit_tree() -> void:
	BoardLayout3D.mercato_a_schermo = false

func _ready() -> void:
	var strato := CanvasLayer.new()
	add_child(strato)
	_hud = Control.new()
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.draw.connect(_disegna_hud)
	strato.add_child(_hud)
	inizio.rimescola()
	_hud.queue_redraw()

# Dalla schermata di scelta al tavolo. E' anche il punto da cui si ricomincia
# a fine partita, quindi rifa' tutto da capo invece di rattoppare: via la
# vista vecchia, stato nuovo, inquadratura nuova.
func comincia() -> void:
	BoardLayout3D.mercato_a_schermo = true
	inizio.sistema()
	_riepilogo_aperto = true
	_rivelazione = {}
	_era_rivelata = 0
	_attesa_crolli = 0.0
	_crollati_in_corso = []
	if vista != null:
		remove_child(vista)
		vista.queue_free()
	_deseleziona(false)
	_personaggio_scelto = ""
	_messaggio = ""
	_cronaca = []
	_orbita = null
	_colonna_sotto_mouse = -1
	# Il regolamento e' il file dati: si carica prima di cominciare, ogni
	# volta, cosi' si puo' passare dalla v2 alla v1.5 e tornare senza
	# riavviare.
	CardDB.load_db(inizio.percorso_dati())
	ctl = GameController.new()
	# Le persone scelgono a schermo le tessere dell'era "a scelta".
	for i in inizio.giocatori:
		if inizio.e_umano(i): ctl.umani[i] = true
	ctl.new_game(inizio.giocatori, inizio.seme)
	vista = VISTA.new()
	add_child(vista)
	vista.scale = Vector3.ONE * BoardLayout3D.U
	_turni_dei_bot()
	_aggiorna()

# Torna alla schermata di scelta: il tavolo sparisce e si ricomincia.
func torna_alla_scelta() -> void:
	if vista != null:
		remove_child(vista)
		vista.queue_free()
		vista = null
	ctl = null
	_orbita = null
	_deseleziona(false)
	_nota = PackedStringArray()
	_messaggio = ""
	inizio.rimescola()
	_hud.queue_redraw()

func _aggiorna() -> void:
	if ctl == null or vista == null:
		_hud.queue_redraw()
		return
	# A turno sullo stesso schermo: l'obiettivo segreto scoperto e' quello di
	# chi ha il turno, e di nessun altro.
	vista.umano = _io()
	# Finche' il giocatore non tocca la telecamera, l'inquadratura continua a
	# calcolarsi da sola e arretra man mano che le torri salgono. Appena la
	# muove, comanda lui e nessun aggiornamento gliela riporta indietro.
	if _orbita == null or _orbita.e_iniziale():
		_orbita = CameraOrbita.da_stato(ctl.gs)
		var schermo := get_viewport().get_visible_rect().size
		var libero := schermo.x - PANNELLO_W - PANNELLO_SX
		if libero > 100.0:
			_orbita.allontana(clampf(schermo.x / libero * 0.8, 1.0, 1.6))
		vista.orbita = _orbita
	vista.margini = Vector4(BARRA_SU, PANNELLO_W, BARRA_GIU, PANNELLO_SX)
	_aggiorna_anteprima()
	# LA FINE DELL'ERA IN TRE TEMPI (registro 220). Il designer: "deve
	# apparire l'evento, all'ok si devono sgretolare le rovine e solo dopo si
	# inizia il draft". Con la carta aperta il tavolo resta com'era prima
	# dell'evento; chiusa, si mostra lo stato vero e partono i crolli; il
	# draft aspetta che finiscano.
	var da_mostrare: GameState = ctl.gs
	if not _rivelazione.is_empty() and _rivelazione.get("prima") is GameState:
		da_mostrare = _rivelazione["prima"]
	vista.mostra(da_mostrare, _colonna_sotto_mouse, _acceso())
	vista.scale = Vector3.ONE * BoardLayout3D.U
	# Il tavolo e' cambiato sotto un mouse fermo: quel che la barra prometteva
	# puo' non esistere piu', quindi si richiede a partire dai bersagli nuovi.
	_sotto_mouse = _bersaglio_sotto(_nota_dove)
	_hud.queue_redraw()

# Cosa la vista deve accendere: la carta scelta, i posti dove puo' andare, gli
# edifici che possono riceverla.
func _acceso() -> Dictionary:
	if not _rivelazione.is_empty():
		var colpiti: Array = []
		for c in _rivelazione["colpiti"]: colpiti.append(int(c["uid"]))
		return {"crollati": colpiti}
	if _attesa_crolli > 0.0: return {"crollati": _crollati_in_corso}
	# Le carte che si possono comprare davvero (registro 218): le altre del
	# mercato si spengono.
	if _scelta.is_empty():
		return {"comprabili": _comprabili} if _anteprima_attiva() else {}
	var slot: Array = []
	var uid: Array = []
	var etichette: Array = []
	for v in _bersagli:
		var pr: Dictionary = v.parametri.get("preventivo", {})
		if v.parametri.has("col_from"):
			var d: Dictionary = CardDB.buildings[str(v.parametri["card_id"])]
			slot.append({"col_from": int(v.parametri["col_from"]),
				"width": int(d["width"]), "level": int(v.parametri.get("level", 0)),
				"binario": int(v.parametri.get("binario", 0)), "depth": int(d.get("depth", 1)),
				"etichetta": _etichetta_preventivo(pr)})
		elif v.parametri.has("uid"):
			uid.append(int(v.parametri["uid"]))
			etichette.append({"uid": int(v.parametri["uid"]), "etichetta": _etichetta_preventivo(pr)})
	var out := {"carta": _scelta, "slot": slot, "uid": uid, "etichette_uid": etichette}
	if _anteprima_attiva(): out["comprabili"] = _comprabili
	return out

# C'e' un bot che deve muovere? Lo chiedono il motore dei turni, il tasto
# "Avanza" e il disegno, quindi la risposta e' una sola.
func bot_da_muovere() -> bool:
	return ctl != null and ctl.gs.phase != Enums.Phase.FINE_PARTITA \
		and not inizio.e_umano(ctl.gs.current_index)

# Un turno di bot, e il tavolo si ridisegna. E' il passo che il giocatore
# vede: prima i bot giocavano tutti i loro turni fra un clic e l'altro e sul
# tabellone comparivano tre edifici insieme, senza che si capisse chi avesse
# fatto cosa.
# Fa una mossa e la racconta: fotografia prima, differenza dopo.
func _racconta(mossa: Callable) -> Variant:
	if ctl == null: return mossa.call()
	var prima := Cronaca.fotografa(ctl.gs)
	var esito = mossa.call()
	_guarda_evento()
	# "Tu" e' l'umano che ha mosso, se gioca da solo; a turno sullo stesso
	# schermo ognuno e' "giocatore N". Si guarda chi ha mosso, non di chi e'
	# il turno adesso: finita la mossa tocca gia' a un altro.
	var chi := int(prima["chi"])
	var mio := inizio.e_umano(chi)
	var io := chi if mio and inizio.umani() <= 1 else -1
	var righe := Cronaca.racconta(ctl.gs, prima, io)
	if not righe.is_empty():
		_cronaca.push_front({"righe": righe, "mia": mio})
		while _cronaca.size() > CRONACA_VOCI: _cronaca.pop_back()
	_racconta_pv_fine_era()
	return esito

# I PV di fine era anche in cronaca (registro 222): la carta dell'evento si
# chiude, la cronaca resta, e si puo' tornare a leggere chi ha preso cosa.
var _era_pv_raccontata := -1

func _racconta_pv_fine_era() -> void:
	var u: Dictionary = ctl.ultima_fine_era
	if not u.has("pv") or int(u["era"]) == _era_pv_raccontata: return
	_era_pv_raccontata = int(u["era"])
	var righe: Array = ["Fine dell'era %d: i punti" % int(u["era"])]
	for g in _righe_pv(u["pv"]):
		righe.append(str(g["titolo"]) + ("" if (g["righe"] as Array).is_empty() else " — " + "; ".join(g["righe"])))
	_cronaca.push_front({"righe": righe, "mia": false})
	while _cronaca.size() > CRONACA_VOCI: _cronaca.pop_back()

# Il racconto dei PV di fine era, giocatore per giocatore: il titolo col
# totale e una riga per canale, col perche' (gli edifici del censimento, i
# Personaggi, il nome del Monumento). Chi ha preso di piu' sta in cima.
func _righe_pv(pv: Array) -> Array:
	var nomi := {}
	for v in Riepilogo.voci(): nomi[str(v["id"])] = str(v["nome"])
	var out: Array = []
	for g in pv:
		var i := int(g["player"])
		var chi := "Tu" if inizio.e_umano(i) and inizio.umani() <= 1 else "Giocatore %d" % i
		var righe: Array = []
		var voci: Array = (g["voci"] as Array).duplicate()
		voci.sort_custom(func(a, b): return int(a["pv"]) > int(b["pv"]))
		for v in voci:
			var nome := str(nomi.get(str(v["canale"]), str(v["canale"]).capitalize()))
			var parti: PackedStringArray = v["parti"]
			var riga := "%s %+d" % [nome, int(v["pv"])]
			if not parti.is_empty(): riga += " (" + ", ".join(parti) + ")"
			righe.append(riga)
		out.append({"player": i, "totale": int(g["totale"]),
			"titolo": "%s: %+d PV (ora %d)" % [chi, int(g["totale"]), ctl.gs.players[i].vp], "righe": righe})
	out.sort_custom(func(a, b): return int(a["totale"]) > int(b["totale"]))
	return out

func muovi_un_bot() -> void:
	if not bot_da_muovere(): return
	_racconta(func(): StrategyBot.play_turn(ctl, inizio.strategia(ctl.gs.current_index)))
	_attesa = maxf(inizio.pausa_bot(), 0.0)
	_aggiorna()

# Il tempo che passa muove i bot, uno alla volta. A "passo" non li muove
# nessuno: aspettano il tasto Avanza.
func _process(delta: float) -> void:
	# Le carte del draft che escono, poi quelle che entrano (registro 216).
	if _draft_uscita < DRAFT_USCITA or _draft_entrata < DRAFT_ENTRATA:
		if _draft_uscita < DRAFT_USCITA: _draft_uscita += delta
		else: _draft_entrata += delta
		_hud.queue_redraw()
	if not _rivelazione.is_empty(): return
	# Mentre si sgretola nessuno muove; finito, il tavolo si ridisegna e il
	# draft (o il riepilogo) compare.
	if _attesa_crolli > 0.0:
		_attesa_crolli -= delta
		if _attesa_crolli <= 0.0:
			_attesa_crolli = 0.0
			_crollati_in_corso = []
			_draft_entrata = 0.0
			_aggiorna()
		else:
			_hud.queue_redraw()
		return
	if not bot_da_muovere() or inizio.bot_a_mano() or inizio.bot_subito(): return
	_attesa -= delta
	if _attesa <= 0.0: muovi_un_bot()

# Il turno passa ai bot. A velocita' "subito" giocano tutti i loro turni in
# un colpo, com'e' sempre stato; altrimenti si mettono in coda e li muove il
# tempo, cosi' si vede una mossa per volta.
func _turni_dei_bot() -> void:
	_attesa = maxf(inizio.pausa_bot(), 0.0)
	if not inizio.bot_subito(): return
	var giri := 0
	while bot_da_muovere() and giri < 500:
		_racconta(func(): StrategyBot.play_turn(ctl, inizio.strategia(ctl.gs.current_index)))
		giri += 1

# ---- input -----------------------------------------------------------
func _unhandled_input(evento: InputEvent) -> void:
	if evento is InputEventMouseButton:
		_pulsante(evento)
	elif evento is InputEventMouseMotion:
		_movimento(evento)
	elif evento is InputEventScreenTouch:
		_tocco(evento)
	elif evento is InputEventScreenDrag:
		_trascina_dito(evento)
	elif evento is InputEventKey and evento.pressed and not evento.echo:
		if ctl == null and evento.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			comincia()
		elif evento.keycode in [KEY_HOME, KEY_R] and _orbita != null:
			_orbita.reimposta()
			_messaggio = "Inquadratura ripristinata."
			_aggiorna()
		elif evento.keycode == KEY_ESCAPE:
			_deseleziona()

func _pulsante(e: InputEventMouseButton) -> void:
	match e.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			if e.pressed: _zoom(1.0)
		MOUSE_BUTTON_WHEEL_DOWN:
			if e.pressed: _zoom(-1.0)
		MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
			if e.pressed: _premi(e.position, e.button_index)
			else: _rilascia(e.position)

func _movimento(e: InputEventMouseMotion) -> void:
	if ctl == null:
		_nota_dove = e.position
		return
	if _premuto != MOUSE_BUTTON_NONE:
		_sposta(e.position, e.relative, SOGLIA_TRASCINAMENTO)
		return
	_sopra(e.position)

# ---- un gesto, dal mouse o dal dito ------------------------------------
func _premi(pos: Vector2, tasto: int) -> void:
	_premuto = tasto
	_partenza = pos
	_trascinato = false
	_porta_carta = false
	_carta_presa = {}
	if tasto == MOUSE_BUTTON_LEFT and ctl != null and ctl.gs.phase != Enums.Phase.FINE_PARTITA \
			and ctl.gs.pending_choice.is_empty() and _io() >= 0:
		var c := _carta_puntata(pos)
		if not c.is_empty() and not c.has("player") and str(c["kind"]) in ["mercato", "potenziamento"]:
			_carta_presa = c

func _sposta(pos: Vector2, relativo: Vector2, soglia: float) -> void:
	if not _trascinato and pos.distance_to(_partenza) < soglia: return
	_trascinato = true
	if _premuto == MOUSE_BUTTON_LEFT and not _carta_presa.is_empty():
		if not _porta_carta:
			_porta_carta = true
			var gia := str(_scelta.get("kind", "")) == str(_carta_presa["kind"]) \
				and str(_scelta.get("id", "")) == str(_carta_presa["id"])
			if not gia: _seleziona(_carta_presa)
			if _scelta.is_empty():
				_porta_carta = false
				_carta_presa = {}
				return
		_nota_dove = pos
		_sotto_mouse = _bersaglio_sotto(pos)
		var kind := str(_carta_presa["kind"])
		var id := str(_carta_presa["id"])
		var misura := BoardLayout3D.misura_edificio(id) if kind == "mercato" and BoardLayout3D.grandezza_vera() \
			else BoardLayout3D.misura_carta(kind)
		vista.fantasma(BoardLayout3D.carta_path(kind, id), _sul_tavolo(pos, 60.0), misura)
		_hud.queue_redraw()
		return
	if _premuto == MOUSE_BUTTON_LEFT:
		_orbita.ruota(relativo)
	else:
		_orbita.trasla(relativo, get_viewport().get_visible_rect().size.y)
	# Si muove la sola telecamera: ricostruire la scena a ogni pixel di
	# trascinamento sarebbe uno spreco e la farebbe scattare.
	vista.muovi_telecamera()

func _rilascia(pos: Vector2) -> void:
	if _porta_carta:
		vista.fantasma_via()
		var v := _bersaglio_sotto(pos)
		if v != null: _esegui(v)
		else:
			_messaggio = "Lasciala su un posto acceso, oppure tocca un posto acceso."
			_aggiorna()
	elif _premuto == MOUSE_BUTTON_LEFT and not _trascinato:
		_sopra(pos)
		_clic(pos)
	elif _trascinato:
		# Durante la trascinata la scena non si ridisegna: a gesto finito si
		# riallinea quel che sta sotto il puntatore.
		_colonna_sotto_mouse = _colonna_puntata(pos)
		_aggiorna()
	_premuto = MOUSE_BUTTON_NONE
	_porta_carta = false
	_carta_presa = {}

# Il punto del tavolo sotto il pixel, sollevato di `alto` mm.
func _sul_tavolo(pixel: Vector2, alto: float) -> Vector3:
	var o := _origine(pixel)
	var d := _direzione(pixel)
	if absf(d.y) < 0.0001: return o
	return o + d * ((alto - o.y) / d.y)

# ---- le dita ------------------------------------------------------------
func _tocco(e: InputEventScreenTouch) -> void:
	tocco.evento(e)     # tiene il conto delle dita per i gesti a due dita
	if e.pressed:
		_tocchi[e.index] = e.position
		if _tocchi.size() == 1:
			if ctl != null: _sopra(e.position)
			_premi(e.position, MOUSE_BUTTON_LEFT)
		elif _tocchi.size() == 2:
			# Il secondo dito trasforma il gesto in pizzico: niente rotazione
			# e niente carta trascinata.
			if _porta_carta: vista.fantasma_via()
			_porta_carta = false
			_carta_presa = {}
			_premuto = MOUSE_BUTTON_NONE
			_inizia_pizzico()
		return
	var solo := _tocchi.size() == 1
	_tocchi.erase(e.index)
	if solo and _premuto != MOUSE_BUTTON_NONE:
		# Un tocco trema piu' di un clic: `_sposta` lo dice trascinamento solo
		# oltre SOGLIA_TOCCO, quindi qui un tocco fermo resta un tocco.
		_rilascia(e.position)
	elif _tocchi.size() < 2:
		_pizzico = 0.0
		if ctl != null and vista != null: _aggiorna()

func _trascina_dito(e: InputEventScreenDrag) -> void:
	# due dita (modulo comune ToccoMappa): pizzicano per lo zoom, ruotano il tavolo nello stesso
	# verso delle dita, scorrendo spostano e, salendo o scendendo insieme, inclinano la vista;
	# il dito che resta dopo un gesto a due dita non muove nulla finché non si staccano tutte
	var g := tocco.evento(e)
	_tocchi[e.index] = e.position
	if ctl == null: return
	if _tocchi.size() == 1:
		if _premuto != MOUSE_BUTTON_NONE: _sposta(e.position, e.relative, SOGLIA_TOCCO)
		return
	if _orbita == null or g["dita"] < 2: return
	if g["zoom"] != 1.0:
		_orbita.zoom(log(g["zoom"]) / log(CameraOrbita.PASSO_ZOOM))
	_orbita.imbardata = wrapf(_orbita.imbardata + rad_to_deg(g["ruota"]), -180.0, 180.0)
	# dita che salgono: vista più radente
	_orbita.inclinazione = clampf(_orbita.inclinazione + g["inclina"] * 0.23,
		CameraOrbita.INCLINAZIONE_MIN, CameraOrbita.INCLINAZIONE_MAX)
	_orbita.trasla(g["sposta"], get_viewport().get_visible_rect().size.y)
	vista.muovi_telecamera()

func _inizia_pizzico() -> void:
	var dita: Array = _tocchi.values()
	_pizzico = (dita[0] as Vector2).distance_to(dita[1])
	_centro_dita = ((dita[0] as Vector2) + (dita[1] as Vector2)) / 2.0

# Il puntatore e' sopra `pos` (il mouse che passa, o il dito che tocca): la
# barra e il riquadro dicono cosa c'e' li'.
func _sopra(pos: Vector2) -> void:
	_nota_dove = pos
	if ctl == null: return
	# Sulle fasce non c'e' tavolo: niente riquadro, niente posto acceso.
	var fuori := _sulle_fasce(pos) or _draft_al_centro()
	_nota = PackedStringArray() if fuori else _descrivi_sotto(pos)
	var sopra_mercato := _carta_nel_mercato(pos)
	if not sopra_mercato.is_empty():
		_nota = _descrivi_sotto_carta({"kind": str(sopra_mercato["kind"]), "id": str(sopra_mercato["id"])})
	_sotto_mouse = null if fuori else _bersaglio_sotto(pos)
	var col := -1 if fuori else _colonna_puntata(pos)
	if col != _colonna_sotto_mouse:
		_colonna_sotto_mouse = col
		_aggiorna()
	else:
		_hud.queue_redraw()      # il riquadro segue comunque il mouse

func _zoom(passi: float) -> void:
	if _orbita == null: return
	_orbita.zoom(passi)
	vista.muovi_telecamera()

# ---- dal pixel al tavolo ---------------------------------------------
func _origine(pixel: Vector2) -> Vector3:
	var cam := get_viewport().get_camera_3d()
	return Vector3.ZERO if cam == null else cam.project_ray_origin(pixel) / BoardLayout3D.U

func _direzione(pixel: Vector2) -> Vector3:
	var cam := get_viewport().get_camera_3d()
	return Vector3.DOWN if cam == null else cam.project_ray_normal(pixel)

func _colonna_puntata(pixel: Vector2) -> int:
	if ctl == null or get_viewport().get_camera_3d() == null: return -1
	var slot := BoardLayout3D.slot_at_ray(ctl.gs, _origine(pixel), _direzione(pixel))
	return int(slot.get("col", -1)) if not slot.is_empty() else -1

func _carta_puntata(pixel: Vector2) -> Dictionary:
	if ctl == null or get_viewport().get_camera_3d() == null: return {}
	return BoardLayout3D.card_at_ray(ctl.gs, _origine(pixel), _direzione(pixel), _io())

func _edificio_puntato(pixel: Vector2) -> Building:
	if ctl == null or get_viewport().get_camera_3d() == null: return null
	return _edificio(BoardLayout3D.at_ray_building(ctl.gs, _origine(pixel), _direzione(pixel)))

func _edificio(uid: int) -> Building:
	if uid < 0 or ctl == null: return null
	for b in ctl.gs.grid.buildings:
		if b.uid == uid: return b
	return null

# ---- il riquadro che segue il mouse ----------------------------------
# Quello che prima stava scritto sul tavolo, e lo copriva. I numeri vengono
# dai DATI e non dal disegno stampato: su 44 edifici su 60 lo Scavo del PDF
# non e' quello della v1.5.
func _descrivi_sotto(pixel: Vector2) -> PackedStringArray:
	var b := _edificio_puntato(pixel)
	if b != null: return _descrivi_sotto_edificio(b)
	var out := PackedStringArray()
	var c := _carta_puntata(pixel)
	if c.is_empty():
		# Ne' un edificio ne' una carta: se il mouse e' su una colonna, si
		# descrive la tessera, con quel che produce in quest'era e la regola.
		var col := _colonna_puntata(pixel)
		if col >= 0: return descrivi_tessera(col)
		return out
	return _descrivi_sotto_carta(c)

# Il riquadro di un edificio puntato.
func _descrivi_sotto_edificio(b: Building) -> PackedStringArray:
	var out := PackedStringArray()
	if b != null:
		var stato := "intatto"
		match b.state:
			Enums.BuildingState.RUDERE: stato = "rudere"
			Enums.BuildingState.ROVINA: stato = "rovina"
		if b.is_buried: stato += ", sepolto"
		# Nella v2 la rovina propria si ristruttura: il riquadro lo dice,
		# perche' e' l'unica cosa che una rovina in piedi invita a fare.
		elif b.state == Enums.BuildingState.ROVINA and BoardLayout3D.senza_rudere() \
				and b.owner == _io() and not TessereScavo.carte_restituite():
			stato += ", si puo' ristrutturare"
		out.append(str(b.data["name"]))
		# Nella v2 la Vetusta' non esiste (tetto 0): il riquadro la nominava
		# lo stesso, sempre a zero, e sembrava una regola ancora in gioco. Al
		# suo posto i cubetti neri, che sono la resistenza guadagnata.
		var riga := "G%d · %s · resistenza %d" % [b.owner, stato, b.effective_resistance()]
		if int(CardDB.constants.get("vetusta_max", 0)) > 0:
			riga += " · vetusta %d" % b.vetusta
		# Con le carte a grandezza vera i cubetti sono tutta la resistenza
		# (registro 221), che la riga dice gia': contarli a parte confonde.
		elif not BoardLayout3D.grandezza_vera() and BoardLayout3D.cubetti_neri(b) > 0:
			var nc := BoardLayout3D.cubetti_neri(b)
			riga += " (%d cubett%s ner%s)" % [nc, "o" if nc == 1 else "i", "o" if nc == 1 else "i"]
		out.append(riga)
		if not b.upgrades.is_empty():
			var nomi := PackedStringArray()
			for u in b.upgrades: nomi.append(str(CardDB.upgrades[u]["name"]))
			out.append("potenziamenti: " + ", ".join(nomi))
		if TessereScavo.fuori(b) and TessereScavo.quante(b) > 0:
			if TessereScavo.scheletri_personaggi():
				# Col sacchetto (registro 188) le tessere sono scheletri di
				# Personaggi: scoperte, dicono chi sono e chi incassa.
				if b.scavata:
					var nomi := PackedStringArray()
					for t in b.tessere:
						if not t.has("chi"): nomi.append("nessuno (sacchetto vuoto)"); continue
						var cid := str(t["chi"])
						var padrone := TessereScavo.proprietario_personaggio(ctl.gs, cid)
						nomi.append("%s %d%s" % [str(CardDB.characters[cid]["name"]), int(t.get("v", 0)),
							"" if padrone < 0 else " a G%d" % padrone])
					out.append("scheletri riportati alla luce: " + ", ".join(nomi))
				else:
					out.append("%d tessere scavo coperte dal sacchetto; la carta e' tornata a G%d" % [
						TessereScavo.quante(b), b.owner])
			else:
				out.append("%d tessere scavo di G%d, %s; la carta e' tornata al proprietario" % [
					TessereScavo.quante(b), b.owner, "scoperte" if b.scavata else "coperte"])
		var sc := descrivi_scheletro(b)
		if sc != "": out.append(sc)
		# V3: l'azione dell'edificio, e se in questo giro e' gia' stata usata.
		if _v3() and str(b.data.get("effect_text", "")) != "":
			out.append(str(b.data["effect_text"]))
			if str(ctl.gs.bruciati.get(b.uid, "")) == PersonaggiV3.giro_corrente(ctl.gs):
				out.append("gia' usato in questo giro")
	return out

# Chi sta sepolto sotto l'edificio e quanto vale: nella v2 il lavoratore del
# potenziamento, nella v1.5 il Personaggio di fine era. Prima il riquadro
# non lo diceva, e il gettone sulla basetta restava senza nome.
func descrivi_scheletro(b: Building) -> String:
	if b.buried_character == "": return ""
	var chi := "il lavoratore del potenziamento"
	if b.buried_character != Building.LAVORATORE:
		chi = str(CardDB.characters[b.buried_character]["name"]) \
			if CardDB.characters.has(b.buried_character) else b.buried_character
	return "scheletro: %s · era %d · vale %d" % [chi, b.buried_character_era,
		BoardLayout3D.scheletro_valore(b.buried_character_era)]

# Il riquadro di una carta puntata: {"kind": ..., "id": ...}.
func _descrivi_sotto_carta(c: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var id := str(c["id"])
	match str(c["kind"]):
		"mercato":
			var d: Dictionary = CardDB.buildings[id]
			var co: Dictionary = d["cost"]
			out.append(str(d["name"]))
			var costo := "%dp %do" % [int(co.get("pietra", 0)), int(co.get("oro", 0))]
			if _v2(): costo = "%d C %d D %d I" % [int(co.get("pietra", 0)), int(co.get("oro", 0)), int(co.get("idee", 0))]
			out.append("%s · res %d · scavo %d · %d slot" % [
				costo, int(d["resistance"]), int(d["scavo"]), int(d["width"])])
			out.append(", ".join(d["classes"]))
		"personaggio":
			var pe: Dictionary = CardDB.characters[id]
			out.append(str(pe["name"]))
			out.append("personaggio · %s" % pe["class"])
			if str(pe.get("effect_text", "")) != "": out.append(str(pe["effect_text"]))
			# Girato (registro 194): e' uno scheletro, la tessera e' nel
			# sacchetto o sotto una rovina; a fine partita, mai ritrovato.
			if bool(c.get("coperta", false)):
				out.append("scheletro mai ritrovato" if ctl.gs.phase == Enums.Phase.FINE_PARTITA
					else "era passata: e' uno scheletro, la sua tessera (Scavo %d) e' nel sacchetto o sotto una rovina" % int(pe.get("scavo", 0)))
			# V3: e' un lavoratore; si dice se e' gia' stato piazzato in quest'era.
			if _v3() and c.has("player") and int(c["player"]) == _io():
				var mio: PlayerState = ctl.gs.players[_io()]
				if id in mio.personaggi_piazzati: out.append("gia' piazzato in quest'era")
				elif id == _lavoratore(): out.append("e' il prossimo che piazzerai")
				else: out.append("da piazzare: clicca per sceglierlo")
		"potenziamento":
			var po: Dictionary = CardDB.upgrades[id]
			out.append(str(po["name"]))
			out.append("potenziamento · %s" % po["family"])
			if str(po.get("effect_text", "")) != "": out.append(str(po["effect_text"]))
		"mazzetto":
			if TessereScavo.scheletri_personaggi():
				out.append("Il sacchetto delle tessere scavo")
				out.append("%d dentro: una per Personaggio reclutato, pescate quando un edificio crolla" % TessereScavo.rimaste(ctl.gs, id.to_int()))
			else:
				out.append("Mazzetto rovine del giocatore %s" % id)
				out.append("%d tessere scavo ancora da pescare" % TessereScavo.rimaste(ctl.gs, int(id)))
		"token":
			var tk: Dictionary = CardDB.upgrades[id]
			out.append(str(tk["name"]))
			out.append("token riscattato · %s" % tk["family"] + (" · Scavo %d" % int(tk["scavo"]) if tk.has("scavo") else ""))
		"scheletro":
			var era := int(id)
			out.append("Scheletro")
			out.append("il lavoratore del potenziamento · era %d" % era)
			out.append("vale %d punti, comunque finisca l'edificio"
				% BoardLayout3D.scheletro_valore(era))
		"monumento":
			if CardDB.monuments.has(id):
				var mo: Dictionary = CardDB.monuments[id]
				out.append(str(mo["name"]))
				out.append(str(mo.get("effect_text", "")))
		"dinastia":
			out.append("Dinastia")
			# Nella v2 i lavoratori di base sono quattro: la Dinastia e' il quinto.
			out.append("un lavoratore in piu', permanente: il %s" % ("quinto" if _v2() else "quarto"))
			var din := AvailableActions.dinastia(ctl.gs, _in_vetrina())
			out.append("costa " + DescrizioneAzione.prezzo(din) if din.legale else str(din.motivo))
		"eredita":
			if CardDB.legacies.has(id):
				var er: Dictionary = CardDB.legacies[id]
				out.append("%s (il tuo obiettivo segreto)" % er["name"])
				out.append(str(er.get("effect_text", "")))
		"eredita_coperta":
			out.append("Obiettivo segreto")
			out.append("coperto: lo vede solo il suo giocatore")
	return out

# La tessera di una colonna, come la vede chi ci passa sopra col mouse: il
# terreno, la produzione di quest'era, la regola stampata, e nella v2 se
# l'effetto e' ancora da usare o la tessera e' gia' girata (registro 103).
func descrivi_tessera(col: int) -> PackedStringArray:
	var out := PackedStringArray()
	if ctl == null or col < 0 or col >= ctl.gs.grid.n_cols: return out
	var gs := ctl.gs
	var t_id := Enums.terrain_to_string(gs.grid.terrains[col])
	var tess: Dictionary = CardDB.terrains[t_id]
	# Le tessere dell'era (registro 121): la base del terreno, la tessera
	# posata in quest'era, il suo effetto e se si e' gia' girata.
	if TessereEra.attive():
		var pr := TessereEra.produzione(gs, col)
		out.append("Colonna %d · %s" % [col, t_id.capitalize()])
		out.append("produce " + _risorse_testo(pr) + " in quest'era (base %s)"
			% _risorse_testo(tess.get("produzione_base", {})))
		var te := TessereEra.tessera(gs, col)
		if not te.is_empty():
			out.append("%s: %s" % [te["name"], te["testo"]])
			out.append("tessera girata: l'effetto torna nell'era prossima" if not EraRules.tessera_disponibile(gs, col)
				else "effetto ancora da usare in quest'era")
		return out
	var base: Dictionary = tess["base_production"]
	var per_era = tess.get("base_production_by_era", null)
	if per_era != null and per_era.has(str(gs.era)): base = per_era[str(gs.era)]
	var pezzi := PackedStringArray()
	if int(base.get("pietra", 0)) > 0: pezzi.append("%d %s" % [int(base["pietra"]), "Costruzione" if _v2() else "pietra"])
	if int(base.get("oro", 0)) > 0: pezzi.append("%d %s" % [int(base["oro"]), "Denaro" if _v2() else "oro"])
	if int(base.get("idee", 0)) > 0: pezzi.append("%d Idee" % int(base["idee"]))
	out.append("Colonna %d · %s" % [col, t_id.capitalize()])
	out.append("produce " + (", ".join(pezzi) if not pezzi.is_empty() else "niente") + " in quest'era")
	if str(tess.get("rule", "")) != "": out.append(str(tess["rule"]))
	if EraRules.tessere_una_volta(gs):
		out.append("tessera girata: l'effetto torna nell'era prossima" if not EraRules.tessera_disponibile(gs, col)
			else "effetto ancora da usare in quest'era")
	return out

func _risorse_testo(pr: Dictionary) -> String:
	var pezzi := PackedStringArray()
	if int(pr.get("pietra", 0)) > 0: pezzi.append("%d Costruzione" % int(pr["pietra"]))
	if int(pr.get("oro", 0)) > 0: pezzi.append("%d Denaro" % int(pr["oro"]))
	if int(pr.get("idee", 0)) > 0: pezzi.append("%d Idee" % int(pr["idee"]))
	return ", ".join(pezzi) if not pezzi.is_empty() else "niente"

# ---- il clic ---------------------------------------------------------
func _clic(pixel: Vector2) -> void:
	# I tasti della schermata valgono sempre - anche a partita finita, che e'
	# proprio quando "Nuova partita" serve - quindi si provano per primi.
	for b in _bottoni:
		if b.has("scelta") and (b["rect"] as Rect2).has_point(pixel):
			_applica_scelta(b["scelta"])
			return
	if ctl == null: return
	if not _rivelazione.is_empty():
		_crollati_in_corso = []
		for c in _rivelazione["colpiti"]: _crollati_in_corso.append(int(c["uid"]))
		_rivelazione = {}
		_attesa_crolli = BoardLayout3D.CROLLO_DURATA + 0.4 if not _crollati_in_corso.is_empty() else 0.0
		_aggiorna()
		return
	if _attesa_crolli > 0.0: return
	# Il pannello del mercato (registro 220): la carta si sceglie li'.
	var nel_mercato := _carta_nel_mercato(pixel)
	if not nel_mercato.is_empty():
		_seleziona({"kind": str(nel_mercato["kind"]), "id": str(nel_mercato["id"])})
		return
	# Un clic sulle fasce che non cade su un tasto non arriva alla mappa sotto.
	# I tasti delle azioni (Fine turno, Dinastia, restauro) stanno proprio
	# nella barra in basso e si provano piu' giu': prima questo controllo li
	# scartava, e "Fine turno" non rispondeva piu'.
	if _sulle_fasce(pixel) and not _bottoni.any(func(b): return (b["rect"] as Rect2).has_point(pixel)):
		return
	var gs := ctl.gs
	if gs.phase == Enums.Phase.FINE_PARTITA: return
	# Una scelta in sospeso viene prima di tutto: finche' non e' risolta il
	# gioco non prosegue, quindi il clic serve solo a quella.
	if not gs.pending_choice.is_empty():
		if int(gs.pending_choice["player"]) != _io(): return
		# IL DRAFT (v2, registro 93 e 102): le opzioni sono posizioni nella
		# fila dei Personaggi, e si sceglie cliccando la carta nella fila.
		# Le altre scelte (l'edificio dove infilare una carta) si fanno
		# cliccando l'edificio.
		# V3: il draft a passaggio si fa con le carte al centro dello schermo.
		if _draft_al_centro():
			_clic_draft(pixel)
			return
		if str(gs.pending_choice.get("kind", "")) == "draft":
			var c := _carta_puntata(pixel)
			if c.is_empty() or str(c["kind"]) != "personaggio": return
			var posto := gs.char_row.find(str(c["id"]))
			if posto < 0 or not posto in (gs.pending_choice["options"] as Array):
				_messaggio = "Questo Personaggio non si puo' prendere ora."
				_aggiorna()
				return
			var nome := str(CardDB.characters[str(c["id"])]["name"])
			if _racconta(func(): return ctl.choose(posto)):
				_messaggio = "Hai preso %s." % nome
				_turni_dei_bot()
				_aggiorna()
			return
		# LA SCELTA DELL'EDIFICIO (v3, registro 170): le opzioni sono uid di
		# edifici della colonna, e si sceglie cliccandone uno (o un tasto).
		var scelto := _edificio_puntato(pixel)
		if scelto != null and str(gs.pending_choice.get("kind", "")) == "edificio" \
				and not scelto.uid in (gs.pending_choice["options"] as Array):
			_messaggio = "%s non si puo' usare ora: non e' in colonna, non ha un'azione o e' gia' stato usato in questo giro." % str(scelto.data["name"])
			_aggiorna()
			return
		if scelto != null and _racconta(func(): return ctl.choose(scelto.uid)):
			_messaggio = "Scelto." if str(gs.pending_choice.get("kind", "")) != "" else "Hai usato %s." % str(scelto.data["name"])
			_turni_dei_bot()
			_aggiorna()
		return
	if _io() < 0: return

	# V3: un clic su un proprio Personaggio ancora da piazzare lo sceglie come
	# prossimo lavoratore (il piazzamento resta il clic sulla colonna o sul
	# posto acceso).
	if _v3() and gs.phase == Enums.Phase.PIAZZA:
		var cp := _carta_puntata(pixel)
		if not cp.is_empty() and str(cp["kind"]) == "personaggio" and cp.has("player") \
				and int(cp["player"]) == _io() and str(cp["id"]) in ctl.personaggi_liberi(gs.players[_io()]):
			_scegli_personaggio(str(cp["id"]))
			return

	# I pulsanti delle azioni che non hanno una carta sul tavolo.
	for b in _bottoni:
		if (b["rect"] as Rect2).has_point(pixel):
			_deseleziona(false)
			if str(b.get("modo", "")) == "restauro":
				_scegli_restauro()
			else:
				_esegui(b["voce"])
			return

	# Col bersaglio gia' acceso, il clic sul posto acceso esegue - e se il
	# lavoratore non e' ancora piazzato lo piazza lui, nella colonna giusta.
	if not _scelta.is_empty() and _prova_bersaglio(pixel): return

	# Poi la scelta di una carta. Viene PRIMA del piazzamento: la carta si
	# sceglie senza aver ancora messo il lavoratore, ed e' il punto di tutto
	# il giro - prima si decide cosa, poi dove.
	var c := _carta_puntata(pixel)
	if not c.is_empty():
		_seleziona(c)
		return

	# CON UNA CARTA SCELTA, un clic fuori dai posti accesi non fa niente. Non
	# e' pignoleria: prima piazzava un lavoratore di nascosto, e il giocatore
	# si ritrovava una colonna attivata che non aveva chiesto - e con meno
	# posti accesi di prima, perche' il lavoratore li aveva ristretti a
	# quella colonna. Sembrava che la carta non si comprasse mai.
	if not _scelta.is_empty():
		_messaggio = "Li' non ci va. Clicca un posto acceso, o Esc per cambiare carta."
		_aggiorna()
		return

	# Senza carta scelta, il clic su una colonna mette il lavoratore e basta:
	# si attiva la colonna per la produzione anche senza fare azioni.
	if gs.phase == Enums.Phase.PIAZZA:
		_piazza_lavoratore(pixel)
		return
	_deseleziona()

# "Sopra un vostro edificio ancora in piedi": abitare da' +2 resistenza.
func _da_abitare(col: int) -> Building:
	for b in ctl.gs.grid.in_column(col):
		if b.owner == _io() and b.is_standing(): return b
	return null

func _piazza_in_colonna(col: int) -> void:
	if _personaggio_da_scegliere():
		_messaggio = "Prima scegli quale Personaggio piazzare, nella riga in basso."
		_aggiorna()
		return
	var chi := _lavoratore()
	if _racconta(func(): return ctl.place_worker(col, _da_abitare(col), chi)):
		_messaggio = _dopo_piazzamento(col, chi)
	else:
		_messaggio = "Non puoi piazzare un lavoratore nella colonna %d." % (col + 1)
	_aggiorna()

func _piazza_lavoratore(pixel: Vector2) -> void:
	var col := _colonna_puntata(pixel)
	if col < 0: return
	if _personaggio_da_scegliere():
		_messaggio = "Prima scegli quale Personaggio piazzare, nella riga in basso."
		_aggiorna()
		return
	var chi := _lavoratore()
	if _racconta(func(): return ctl.place_worker(col, _da_abitare(col), chi)):
		_messaggio = _dopo_piazzamento(col, chi)
	else:
		_messaggio = "Non puoi piazzare un lavoratore nella colonna %d." % (col + 1)
	_aggiorna()

# Il messaggio dopo il piazzamento: con la domanda "quale edificio usi?" in
# sospeso si dice quella, se no si invita a comprare.
func _dopo_piazzamento(col: int, chi: String) -> String:
	var con := "" if chi == "" else " con %s" % _nome_personaggio(chi)
	if str(ctl.gs.pending_choice.get("kind", "")) == "edificio":
		return "Colonna %d attivata%s: scegli quale edificio usare." % [col + 1, con]
	return "Colonna %d attivata%s: ora puoi costruire o potenziare, oppure Fine turno." % [col + 1, con]

# V3: il Personaggio scelto per il prossimo piazzamento.
func _scegli_personaggio(cid: String) -> void:
	_personaggio_scelto = cid
	var d: Dictionary = CardDB.characters.get(cid, {})
	_messaggio = "Piazzerai %s (%s): clicca una colonna, o una carta e poi un posto acceso." % [
		_nome_personaggio(cid), str(d.get("effect_text", ""))]
	_aggiorna()

# Il clic e' caduto su un bersaglio acceso? Allora l'azione si fa.
# I riquadri accesi SONO i riquadri cliccabili: si prova il raggio contro gli
# stessi rettangoli che la vista disegna, invece di risalire alla colonna dal
# piano del tavolo. Cosi' un posto in alto - costruire sopra una rovina,
# spianare un proprio edificio - si clicca dove lo si vede, e non serve piu'
# nessun tasto da tenere premuto.
func _prova_bersaglio(pixel: Vector2) -> bool:
	var v := _bersaglio_sotto(pixel)
	if v == null: return false
	_esegui(v)
	return true

# Il bersaglio acceso sotto quel pixel, null se il mouse e' altrove. Lo
# chiedono in due: il clic per eseguirlo, la barra di stato per dire cosa
# sarebbe. E' la stessa domanda, quindi e' la stessa funzione: non puo'
# succedere che la barra annunci una mossa e il clic ne faccia un'altra.
func _bersaglio_sotto(pixel: Vector2) -> AvailableActions.Voce:
	if ctl == null or _bersagli.is_empty(): return null
	if get_viewport().get_camera_3d() == null: return null
	var b := _edificio_puntato(pixel)
	if b != null:
		for v in _bersagli:
			if int(v.parametri.get("uid", -1)) == b.uid: return v
	var riquadri: Array = []
	var voci: Array = []
	for v in _bersagli:
		if not v.parametri.has("col_from"): continue
		var d: Dictionary = CardDB.buildings[str(v.parametri["card_id"])]
		riquadri.append(BoardLayout3D.box_piazzamento(ctl.gs,
			int(v.parametri["col_from"]), int(d["width"]),
			int(v.parametri.get("level", 0)), ctl.gs.era,
			int(v.parametri.get("binario", 0)), int(d.get("depth", 1))))
		voci.append(v)
	var i := BoardLayout3D.riquadro_al_raggio(riquadri, _origine(pixel), _direzione(pixel))
	return voci[i] if i >= 0 else null

# Le colonne dove il lavoratore puo' ancora andare. Sono quelle che aprono
# un'azione: se la carta si sceglie PRIMA di piazzare, i posti da accendere
# sono quelli raggiungibili da una qualsiasi di queste.
func _colonne_possibili() -> Array[int]:
	var out: Array[int] = []
	var p: PlayerState = ctl.gs.players[_io()]
	if p.workers_used >= p.workers: return out
	for c in ctl.gs.grid.n_cols:
		if c in p.worker_cols: continue     # "un solo vostro lavoratore per colonna"
		out.append(c)
	return out

func _voci_per(kind: String, id: String, col: int) -> Array:
	match kind:
		"mercato": return AvailableActions.piazzamenti(ctl.gs, _io(), col, id, _v3())
		"potenziamento": return AvailableActions.bersagli_potenziamento(ctl.gs, _io(), col, id)
		"personaggio": return AvailableActions.bersagli_reclutamento(ctl.gs, _io(), col, id)
	return []

# I bersagli di una carta. Se il lavoratore e' gia' piazzato valgono solo
# quelli della colonna attivata; se non lo e' ancora si guardano TUTTE le
# colonne dove potrebbe andare, e ogni bersaglio si porta dietro la colonna
# da attivare per raggiungerlo.
#
# Si puo' fare perche' AvailableActions e' pura e prende la colonna come
# parametro: si interroga per una colonna ipotetica senza attivarla davvero.
# E la legalita' non dipende dalle risorse - quelle contano nel `pagabile` -
# quindi chiedere prima o dopo l'attivazione da' la stessa risposta.
func _bersagli_di(kind: String, id: String) -> Array:
	if ctl.gs.phase != Enums.Phase.PIAZZA:
		return _voci_per(kind, id, ctl.colonna_attivata())
	var out: Array = []
	var visti := {}
	for c in _colonne_possibili():
		for v in _voci_per(kind, id, c):
			# La stessa posizione si raggiunge da piu' colonne: si tiene la
			# prima, e la colonna da attivare viaggia con lei.
			var chiave: String = "%s|%s|%s" % [v.parametri.get("col_from", -1),
				v.parametri.get("level", 0), v.parametri.get("uid", -1)]
			if visti.has(chiave): continue
			visti[chiave] = true
			v.parametri["attiva"] = c
			out.append(v)
	return out

func _seleziona(c: Dictionary) -> void:
	# Le carte gia' davanti a un giocatore non si scelgono: sono il suo
	# mazzetto, non il mercato. Senza questo, cliccare una propria carta
	# accendeva i posti e poi la costruzione veniva rifiutata, perche' quella
	# carta dal mercato era gia' uscita.
	if c.has("player"):
		_deseleziona()
		return
	var kind := str(c["kind"])
	var id := str(c["id"])
	if str(_scelta.get("kind", "")) == kind and str(_scelta.get("id", "")) == id:
		_deseleziona()
		return
	if not (kind in ["mercato", "potenziamento", "personaggio"]):
		_deseleziona()
		return
	var voci: Array = _bersagli_di(kind, id)
	# Il preventivo vero (registro 218): ogni posto si prova sullo stato dopo
	# l'attivazione, col prezzo scontato e i PV che porta; restano accesi solo
	# quelli che si possono pagare.
	if _anteprima_attiva() and kind in ["mercato", "potenziamento"]:
		# Lo stesso posto si raggiunge spesso da piu' colonne, ognuna con la sua
		# produzione: per ogni posto si tiene la colonna col preventivo migliore
		# (pagabile, poi piu' PV), non la prima trovata.
		# I posti si chiedono alle copie gia' attivate, le stesse che decidono
		# quali carte si accendono: cosi' le due risposte non possono divergere.
		var per_posto := {}
		for st in _stati:
			var g: GameState = st["gs"]
			var colonna := int(st["col"])
			var dalla_copia: Array = AvailableActions.piazzamenti(g, _io(), colonna, id, _v3()) if kind == "mercato" \
				else AvailableActions.bersagli_potenziamento(g, _io(), colonna, id)
			for v in dalla_copia:
				if not v.legale: continue
				var pr := _prova_mossa(g, v)
				if pr.is_empty(): continue
				if ctl.gs.phase == Enums.Phase.PIAZZA: v.parametri["attiva"] = colonna
				var chiave: String = "%s|%s|%s|%s|%s" % [v.parametri.get("col_from", -1), v.parametri.get("level", 0),
					v.parametri.get("binario", 0), v.parametri.get("above", false), v.parametri.get("uid", -1)]
				if per_posto.has(chiave) and int(per_posto[chiave].parametri["preventivo"]["pv"]) >= int(pr["pv"]): continue
				v.parametri["preventivo"] = pr
				per_posto[chiave] = v
		var buone: Array = []
		for v in per_posto.values():
			var pr: Dictionary = v.parametri["preventivo"]
			v.parametri["preventivo"] = pr
			# Il prezzo che la barra scrive e' quello vero, dopo l'attivazione.
			v.pietra = int(pr["pietra"])
			v.oro = int(pr["oro"])
			v.idee = int(pr["idee"])
			buone.append(v)
		if buone.is_empty():
			_messaggio = "%s: con le tue risorse (e quel che incasseresti attivando) non la puoi pagare in nessun posto." % _nome_carta(kind, id)
			_deseleziona()
			return
		voci = buone
	# Un personaggio senza bersaglio da scegliere non ha niente da accendere:
	# si recluta e basta, e chiedere un secondo clic sarebbe finto.
	if voci.size() == 1 and not voci[0].parametri.has("uid") \
			and not voci[0].parametri.has("col_from"):
		_esegui(voci[0])
		return
	if voci.is_empty():
		_messaggio = "%s: nessun posto dove metterla adesso." % _nome_carta(kind, id)
		_deseleziona()
		return
	_scelta = {"kind": kind, "id": id}
	_bersagli = voci
	_messaggio = "%s: scegli dove." % _nome_carta(kind, id)
	_aggiorna()

func _scegli_restauro() -> void:
	var voci := AvailableActions.restauri(ctl.gs, _io(), ctl.colonna_attivata())
	var buoni: Array = []
	for v in voci:
		if v.legale: buoni.append(v)
	if buoni.is_empty():
		_messaggio = "Nessuna tua rovina da ristrutturare in questa colonna." \
			if BoardLayout3D.senza_rudere() else "Nessun rudere da restaurare in questa colonna."
		_aggiorna()
		return
	_scelta = {"kind": "restauro", "id": "restauro"}
	_bersagli = buoni
	_messaggio = "Ristrutturazione: scegli la rovina." \
		if BoardLayout3D.senza_rudere() else "Restauro: scegli il rudere."
	_aggiorna()

func _deseleziona(ridisegna := true) -> void:
	_scelta = {}
	_bersagli = []
	_sotto_mouse = null
	if ridisegna: _aggiorna()

func _nome_carta(kind: String, id: String) -> String:
	match kind:
		"mercato": return str(CardDB.buildings[id]["name"])
		"personaggio": return str(CardDB.characters[id]["name"])
		"potenziamento": return str(CardDB.upgrades[id]["name"])
		"monumento":
			return str(CardDB.monuments[id]["name"]) if CardDB.monuments.has(id) else id
		"scheletro": return "scheletro"
	return id

func _esegui(v) -> void:
	# La mossa si racconta da sola (registro 146); i bot muovono dopo, e
	# ognuno ha la sua voce nella cronaca.
	_racconta(func(): _esegui_mossa(v))
	# V3: con la domanda "quale edificio usi?" in sospeso la carta resta scelta.
	if not str(ctl.gs.pending_choice.get("kind", "")) in ["edificio", "tessera"]: _deseleziona(false)
	_turni_dei_bot()
	_aggiorna()

func _esegui_mossa(v) -> void:
	var fatto := false
	_messaggio = ""
	# La carta si sceglie prima del lavoratore: il lavoratore lo piazza il
	# clic sul bersaglio, nella colonna che quel bersaglio richiede. Cosi' il
	# giocatore decide "questo edificio, li'" invece di dover indovinare
	# prima quale colonna gli aprira' la carta che vuole.
	if ctl.gs.phase == Enums.Phase.PIAZZA and v.parametri.has("attiva"):
		var dove := int(v.parametri["attiva"])
		# REGISTRO 217. Il designer: "mi ha piazzato uno dei lavoratori senza
		# attivare una carta personaggio, non avevo sufficienti risorse e non mi
		# ha fatto piazzare l'edificio: ha speso un lavoratore e ho perso un
		# turno". Due controlli PRIMA di piazzare: il Personaggio lo sceglie il
		# giocatore, e la mossa si prova su una copia della partita, attivazione
		# compresa; se nemmeno cosi' si puo' fare, il lavoratore resta in mano.
		if _personaggio_da_scegliere():
			_messaggio = "Prima scegli quale Personaggio piazzare, nella riga in basso."
			return
		var chi := _lavoratore()
		if not _fattibile_dopo_attivazione(v, dove, chi):
			_messaggio = "%s non si puo' fare nemmeno dopo aver attivato la colonna %d (risorse o posto): il Personaggio resta in mano." % [v.etichetta, dove + 1]
			return
		if not ctl.place_worker(dove, _da_abitare(dove), chi):
			_messaggio = "Non puoi piazzare un lavoratore nella colonna %d." % (dove + 1)
			return
		_messaggio = "Colonna %d attivata%s. " % [dove + 1, "" if chi == "" else " con " + _nome_personaggio(chi)]
		# V3: se il gioco chiede quale edificio usare, la mossa aspetta la
		# risposta; la carta scelta resta scelta e si eseguira' al prossimo clic.
		if str(ctl.gs.pending_choice.get("kind", "")) == "edificio":
			_messaggio += "Prima scegli quale edificio usare, poi la mossa."
			return
		# Lo stesso per la tessera dell'era a scelta (registro 219): con la
		# domanda aperta il motore rifiuta ogni mossa, e la costruzione saltava.
		if str(ctl.gs.pending_choice.get("kind", "")) == "tessera":
			_messaggio += "Prima scegli l'effetto della tessera, qui sotto; poi clicca di nuovo il posto."
			return
	fatto = _esegui_su(ctl, v)
	_messaggio += v.etichetta if fatto else "Rifiutata: %s" % v.etichetta

# La mossa su un controller: quello vero o una copia di prova. Gli edifici si
# cercano per uid nella partita di QUEL controller.
func _esegui_su(c: GameController, v) -> bool:
	match v.tipo:
		"costruisci":
			return c.build(str(v.parametri["card_id"]), int(v.parametri["col_from"]),
				bool(v.parametri["above"]), 0, null, int(v.parametri.get("binario", 0)))
		"potenzia":
			return c.upgrade(str(v.parametri["upg_id"]), _per_uid(c.gs, int(v.parametri.get("uid", -1))))
		"restaura":
			return c.restore(_per_uid(c.gs, int(v.parametri["uid"])))
		"recluta":
			return c.recruit(str(v.parametri["char_id"]), _per_uid(c.gs, int(v.parametri.get("uid", -1))))
		"dinastia":
			return c.buy_dynasty()
		"passa":
			c.pass_action()
			return true
	return false

static func _per_uid(g: GameState, uid: int) -> Building:
	for b in g.grid.buildings:
		if b.uid == uid: return b
	return null

# V3: con piu' di un Personaggio libero e nessuno scelto, il gioco non sceglie
# al posto del giocatore.
func _personaggio_da_scegliere() -> bool:
	if ctl == null or not _v3() or _io() < 0: return false
	var liberi: Array[String] = ctl.personaggi_liberi(ctl.gs.players[_io()])
	return liberi.size() > 1 and not _personaggio_scelto in liberi

# La prova: sulla copia si piazza il Personaggio e si attiva la colonna; se il
# gioco chiede quale edificio usare si provano tutte le risposte; la mossa e'
# fattibile se almeno una strada la permette.
func _fattibile_dopo_attivazione(v, dove: int, chi: String) -> bool:
	var prima := _copia_attivata(dove, chi, -1)
	if prima == null: return true      # il piazzamento vero dira' lui cosa non va
	var kind := str(prima.gs.pending_choice.get("kind", ""))
	if kind != "" and kind != "edificio": return true   # altre domande: non si prevede
	var scelte: Array = prima.gs.pending_choice.get("options", []) if kind == "edificio" else [-1]
	for sc in scelte:
		var c := _copia_attivata(dove, chi, int(sc))
		if c != null and _esegui_su(c, v): return true
	return false

func _copia_attivata(dove: int, chi: String, scelta: int) -> GameController:
	var c := GameController.new()
	c.gs = ctl.gs.duplica()
	var abita := _da_abitare(dove)
	if not c.place_worker(dove, _per_uid(c.gs, abita.uid) if abita != null else null, chi): return null
	if scelta >= 0 and str(c.gs.pending_choice.get("kind", "")) == "edificio":
		if not c.choose(scelta): return null
	return c

# ---- quel poco che resta a schermo ------------------------------------
const SFONDO := Color(0.09, 0.10, 0.13, 0.86)
# LE TRE FASCE DELLO SCHERMO (registro 213). Il designer: "il log in una
# finestra sulla destra in modo che non si sovrapponga alla mappa, le
# informazioni sopra in una barra di stato, e sotto tutti i tasti e le
# scelte". La barra di stato sta in alto, la cronaca in un pannello a destra
# e i comandi in basso; la telecamera centra il tavolo in quel che resta.
const BARRA_SU := 66.0
const BARRA_GIU := 112.0
const PANNELLO_W := 330.0
# Il pannello del mercato a sinistra (registro 220): edifici e potenziamenti.
const PANNELLO_SX := 300.0
const FASCIA := Color(0.07, 0.08, 0.10, 0.94)
const FILO := Color(1, 1, 1, 0.10)
const CHIARO := Color("#e8e6df")
const SPENTO := Color("#8b919c")
# Solo per il conto che non torna: e' l'unica cosa in tutta la barra che
# dice "questa mossa e' permessa ma non te la puoi permettere".
const ROSSO := Color("#e8795f")

func _riquadro(font: Font, righe: PackedStringArray, dove: Vector2,
		larghezza := 340.0) -> void:
	var alto := 14.0 + righe.size() * 19.0
	var r := Rect2(dove, Vector2(larghezza, alto))
	var schermo := _hud.get_viewport_rect().size
	if r.end.x > schermo.x - 8.0: r.position.x = schermo.x - 8.0 - r.size.x
	if r.end.y > schermo.y - 8.0: r.position.y = schermo.y - 8.0 - r.size.y
	_hud.draw_rect(r, SFONDO, true)
	_hud.draw_rect(r, Color(1, 1, 1, 0.16), false, 1.0)
	var y := r.position.y + 21.0
	for i in righe.size():
		_hud.draw_string(font, Vector2(r.position.x + 10.0, y), righe[i],
			HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 20.0, 14 if i == 0 else 12,
			CHIARO if i == 0 else SPENTO)
		y += 19.0

func _disegna_hud() -> void:
	var font: Font = ThemeDB.fallback_font
	_bottoni = []
	if ctl == null:
		_disegna_scelta(font)
		return
	var gs := ctl.gs
	var v := _in_vetrina()
	var p: PlayerState = gs.players[v]

	# Di chi e' il turno, col suo colore. Giocando a turno sullo stesso
	# schermo e' la prima cosa da sapere, e il colore e' lo stesso delle
	# basette sul tavolo.
	var chi := "giocatore %d" % v
	if _io() >= 0:
		chi = "tu" if inizio.umani() <= 1 else "tocca a te, giocatore %d" % v
	var risorse := "%d pietra, %d oro" % [p.pietra, p.oro]
	if _v2(): risorse = "%d Costruzione, %d Denaro, %d Idee" % [p.pietra, p.oro, p.idee]
	var testa := "Era %d · %s · %s: %d PV, %s, lavoratori %d/%d" % [
		gs.era, _nome_evento(gs), chi,
		p.vp, risorse, p.workers_used, p.workers]
	# Con le icone (registro 218) le risorse e i PV stanno a destra, grandi:
	# nella frase non si ripetono.
	if _v2() and _icona("costruzione") != null:
		testa = "Era %d · %s · %s · lavoratori %d/%d" % [gs.era, _nome_evento(gs), chi, p.workers_used, p.workers]
	# V3: lo sconto, il Lampo e l'acquisto in piu' valgono solo in questo turno.
	if _v3():
		if p.sconto_turno > 0: testa += " · sconto %d%s" % [p.sconto_turno, "" if p.sconto_se == "" else " (" + p.sconto_se + ")"]
		if p.lampo_turno > 0: testa += " · Lampo +%d" % p.lampo_turno
		if p.extra_turno > 0 or gs.acquisto_extra_aperto: testa += " · acquisto in piu'"
	# Le classi per la Continuita' (registro 139): edifici in piedi e carte
	# restituite, contati per classe, al posto del mazzetto davanti al
	# giocatore.
	if TessereScavo.carte_restituite() and CardDB.constants.has("continuita_collezione"):
		var classi := Scoring.classi_di(gs, v)
		var pezzi := PackedStringArray()
		for c in classi: pezzi.append("%s %d" % [str(c).capitalize(), int(classi[c])])
		if not pezzi.is_empty(): testa += " · classi: " + ", ".join(pezzi)
	# I token riscattati dalle proprie rovine (registro 131), col loro valore
	# di fine partita.
	if not p.potenziamenti_riscattati.is_empty():
		var valore := 0
		for u in p.potenziamenti_riscattati: valore += TessereScavo.costo(u)
		testa += ", token riscattati %d (%d PV)" % [p.potenziamenti_riscattati.size(), valore]
	_disegna_fasce()
	if _v2(): _disegna_risorse(font, p)
	_hud.draw_rect(Rect2(Vector2(20, 17), Vector2(13, 13)),
		VISTA.colore_giocatore(v), true)
	_hud.draw_string(font, Vector2(41, 30), _taglia(font, testa, 18, _largo_barra() - 41.0),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 18, CHIARO)

	# Col mouse su un posto acceso la barra smette di dare istruzioni e dice
	# che mossa sarebbe e quanto costa: i riquadri accesi si somigliano tutti,
	# e questo e' l'ultimo momento in cui si puo' cambiare idea gratis.
	if _sotto_mouse != null:
		_riga_azione(font, _sotto_mouse, p)
	else:
		var invito := _invito(gs)
		_hud.draw_string(font, Vector2(20, 54), _taglia(font, invito, 14, _largo_barra() - 20.0),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 14, SPENTO)
	_disegna_messaggio(font)

	if gs.phase == Enums.Phase.AZIONE and _io() >= 0 \
			and gs.pending_choice.is_empty():
		_disegna_bottoni(font, p)
	# REGISTRO 146: col lavoratore ancora da piazzare, un tasto per colonna
	# che si puo' attivare. E' la mossa che c'e' sempre, anche quando nessuna
	# carta ha un posto valido.
	if gs.phase == Enums.Phase.PIAZZA and _io() >= 0 and gs.pending_choice.is_empty():
		_disegna_attiva_colonne(font, p)
		if _v3(): _disegna_personaggi(font, p)
	if not _scelta.is_empty() and _io() >= 0:
		var schermo_a := _hud.get_viewport_rect().size
		_tasto(font, "Annulla la scelta", Vector2(schermo_a.x - 190.0, schermo_a.y - BARRA_GIU + 8.0), false, {"che": "annulla"}, 170.0)
	var kind := str(gs.pending_choice.get("kind", ""))
	var con_tasti := kind in ["tessera", "edificio"] and int(gs.pending_choice.get("player", -1)) == _io()
	_disegna_cronaca(font)
	_disegna_mercato(font)
	# La scelta di una tessera dell'era: un tasto per opzione, sotto l'invito.
	if kind == "tessera" and con_tasti:
		var tx := 20.0
		var etichette: Array = gs.pending_choice.get("etichette", [])
		for i in etichette.size():
			var r := _tasto(font, str(etichette[i]), Vector2(tx, _riga_alta()), i == 0,
				{"che": "scelta_tessera", "n": i})
			tx = r.end.x + 10.0
	# V3, "quale edificio usi?": un tasto per edificio, col nome e l'azione.
	if kind == "edificio" and con_tasti:
		var tx := 20.0
		var opzioni: Array = gs.pending_choice.get("options", [])
		for i in opzioni.size():
			var b := _edificio(int(opzioni[i]))
			if b == null: continue
			var testo := "%s%s: %s" % [str(b.data["name"]), "" if b.owner == _io() else " (G%d)" % b.owner,
				str(b.data.get("effect_text", "")).trim_prefix("Usa: ")]
			var r := _tasto(font, testo, Vector2(tx, _riga_alta()), i == 0, {"che": "scelta_edificio", "n": int(opzioni[i])})
			tx = r.end.x + 10.0

	var schermo := _hud.get_viewport_rect().size
	# Finita la partita si tira la somma. Il tasto per rifarne un'altra sta
	# li' dentro: senza, bisognava ricaricare la pagina.
	if gs.phase == Enums.Phase.FINE_PARTITA:
		if _riepilogo_aperto and _rivelazione.is_empty() and _attesa_crolli <= 0.0:
			_disegna_riepilogo(font, gs)
		else:
			_tasto(font, "Riepilogo", Vector2(20.0, _riga_bassa()), true,
				{"che": "riepilogo"}, 150.0)
			_tasto(font, "Nuova partita", Vector2(186.0, _riga_bassa()), false,
				{"che": "menu"}, 150.0)
	# La velocita' dei bot si cambia anche a partita iniziata: un tasto solo
	# che gira fra i cinque modi, perche' in fondo allo schermo per cinque
	# nomi non c'e' posto.
	if inizio.bot > 0 and gs.phase != Enums.Phase.FINE_PARTITA:
		var t := _tasto(font, "Bot: " + inizio.nome_velocita(),
			Vector2(schermo.x - 190.0, _riga_bassa()), false,
			{"che": "gira_velocita"}, 170.0)
		if inizio.bot_a_mano() and bot_da_muovere():
			_tasto(font, "Avanza", Vector2(t.position.x - 118.0, t.position.y),
				true, {"che": "avanza"}, 110.0)
	_hud.draw_string(font, Vector2(20, schermo.y - 10),
		"Trascina per girare il tabellone · rotella per avvicinare · "
		+ "tasto destro per spostare · R riporta l'inquadratura",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#6f7683"))

	_disegna_draft(font)
	if not _nota.is_empty():
		_riquadro(font, _nota, _nota_dove + Vector2(18, 18))
	if not _rivelazione.is_empty():
		_disegna_rivelazione(font)

# ---- i preventivi (registro 218) ---------------------------------------
# Il designer: "si devono illuminare solo quelli che si possono effettivamente
# comprare considerando le risorse possedute e gli eventuali sconti/bonus, e la
# possibilita' di posizionamento; poi spostandosi sulla mappa si illuminano le
# zone possibili, col costo per costruire e i PV conquistati".
#
# Si fa coi conti veri: per ogni colonna che si puo' attivare (e per ogni
# risposta a "quale edificio usi?") si prende una copia della partita gia'
# attivata; su quella si chiede alle regole cosa si puo' costruire e a che
# prezzo, e si esegue la mossa su un'altra copia per vedere i PV. Le copie si
# rifanno solo quando la partita cambia.
var _anteprima_chiave := ""
var _stati: Array = []          # [{"col": int, "gs": GameState}] dopo l'attivazione
var _comprabili: Dictionary = {}   # id carta -> true
var _tex_icone: Dictionary = {}

func _anteprima_attiva() -> bool:
	return ctl != null and _v2() and _io() >= 0 and ctl.gs.pending_choice.is_empty() \
		and ctl.gs.phase in [Enums.Phase.PIAZZA, Enums.Phase.AZIONE]

func _aggiorna_anteprima() -> void:
	if ctl == null: return
	var gs := ctl.gs
	var io := _io()
	var chiave := "%d|%d|%d|%s|%d|%d" % [gs.log.size(), gs.phase, gs.current_index, _personaggio_scelto,
		gs.pending_choice.size(), (gs.players[io] as PlayerState).workers_used if io >= 0 else -1]
	if chiave == _anteprima_chiave: return
	_anteprima_chiave = chiave
	_stati = []
	_comprabili = {}
	if not _anteprima_attiva(): return
	if gs.phase == Enums.Phase.AZIONE:
		_stati.append({"col": ctl.colonna_attivata(), "gs": gs})
	else:
		var chi: Array = []
		if _v3() and _personaggio_da_scegliere(): chi = ctl.personaggi_liberi(gs.players[io])
		else: chi = [_lavoratore()]
		for pers in chi:
			for c in _colonne_possibili():
				var base := _copia_attivata(c, str(pers), -1)
				if base == null: continue
				if str(base.gs.pending_choice.get("kind", "")) == "edificio":
					for sc in base.gs.pending_choice["options"]:
						var c2 := _copia_attivata(c, str(pers), int(sc))
						if c2 != null: _stati.append({"col": c, "gs": c2.gs})
				else:
					_stati.append({"col": c, "gs": base.gs})
	for st in _stati:
		var g: GameState = st["gs"]
		var pg: PlayerState = g.players[io]
		var col := int(st["col"])
		# Si compra DAVVERO su una copia: il preventivo delle regole non conta lo
		# sconto del turno ne' le opzioni di pagamento, che il controller applica
		# solo costruendo (registro 219: "avevo risorse sufficienti ma non mi
		# permetteva di comprare").
		for id in gs.market:
			if _comprabili.has(str(id)): continue
			for v in AvailableActions.piazzamenti(g, io, col, str(id), _v3()):
				if v.legale and not _prova_mossa(g, v).is_empty():
					_comprabili[str(id)] = true
					break
		for id in gs.upg_row:
			if _comprabili.has(str(id)): continue
			for v in AvailableActions.bersagli_potenziamento(g, io, col, str(id)):
				if v.legale and not _prova_mossa(g, v).is_empty():
					_comprabili[str(id)] = true
					break

# La mossa provata su una copia di `g`: {} se il motore la rifiuta, se no
# quanto e' costata davvero (risorse prima meno dopo, sconti compresi) e
# quanti PV ha portato.
func _prova_mossa(g: GameState, w) -> Dictionary:
	var io := _io()
	var c := GameController.new()
	c.gs = g.duplica()
	var p: PlayerState = c.gs.players[io]
	var prima := [p.pietra, p.oro, p.idee, p.vp]
	if not _esegui_su(c, w): return {}
	return {"ok": true, "pietra": maxi(0, prima[0] - p.pietra), "oro": maxi(0, prima[1] - p.oro),
		"idee": maxi(0, prima[2] - p.idee), "pv": p.vp - prima[3],
		"spiana": (w.parametri.get("spiana", PackedStringArray()) as PackedStringArray).size() if w.parametri.has("spiana") else 0,
		"terrapieni": int(w.parametri.get("terrapieni", 0))}

# Il cartellino sopra il posto, su una riga sola e corto, perche' i posti
# vicini non si accavallino (registro 219): costo con le iniziali (C, D, I) e
# PV. Il dettaglio intero (spianare, terrapieni) lo dice la barra in alto
# passando col mouse sul posto.
func _etichetta_preventivo(pr: Dictionary) -> String:
	if pr.is_empty(): return ""
	var parti := PackedStringArray()
	if int(pr["pietra"]) > 0: parti.append("%dC" % int(pr["pietra"]))
	if int(pr["oro"]) > 0: parti.append("%dD" % int(pr["oro"]))
	if int(pr["idee"]) > 0: parti.append("%dI" % int(pr["idee"]))
	var s := "0" if parti.is_empty() else " ".join(parti)
	if int(pr["pv"]) != 0: s += "  %+dPV" % int(pr["pv"])
	return s

# V3: i potenziamenti si comprano insieme a una costruzione (registro 160).
func potenziamento_dopo() -> bool:
	return ctl != null and ctl.potenziamento_con_costruzione()

func _icona(nome: String) -> Texture2D:
	if not _tex_icone.has(nome):
		var p := "res://assets/icone/%s.png" % nome
		_tex_icone[nome] = load(p) as Texture2D if ResourceLoader.exists(p) else null
	return _tex_icone[nome]

# Le risorse e i PV nella barra di stato, con le icone di Codex, a destra.
func _disegna_risorse(font: Font, p: PlayerState) -> void:
	var schermo := _hud.get_viewport_rect().size
	var x := schermo.x - PANNELLO_W + 16.0
	var voci := [["costruzione", p.pietra, "Costruzione"], ["denaro", p.oro, "Denaro"],
		["idee", p.idee, "Idee"], ["pv_immediati", p.vp, "PV"]]
	for voce in voci:
		var tex := _icona(str(voce[0]))
		if tex != null:
			_hud.draw_texture_rect(tex, Rect2(Vector2(x, 14.0), Vector2(38.0, 38.0)), false)
		else:
			_hud.draw_string(font, Vector2(x, 40.0), str(voce[2]).left(1), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, SPENTO)
		_hud.draw_string(font, Vector2(x + 42.0, 42.0), str(voce[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 26,
			ORO if str(voce[0]) == "pv_immediati" else CHIARO)
		x += 78.0

# ---- il mercato a sinistra (registro 220) -----------------------------
# Le carte in vendita e i potenziamenti, grandi, in un pannello: accese col
# filo verde quelle che si possono comprare, spente le altre, d'oro quella
# scelta. Si dispongono a riga che va a capo; se non ci stanno si rimpiccioliscono.
var _mercato_rects: Array = []      # [{"rect", "kind", "id"}]
var _tex_mercato: Dictionary = {}

func _tex_carta(kind: String, id: String) -> Texture2D:
	var chiave := kind + "|" + id
	if not _tex_mercato.has(chiave):
		var p := BoardLayout3D.carta_path(kind, id)
		_tex_mercato[chiave] = load(p) as Texture2D if p != "" and ResourceLoader.exists(p) else null
	return _tex_mercato[chiave]

# Le misure di ogni carta a una data altezza: l'immagine detta la larghezza.
func _misura_mercato(kind: String, id: String, alta: float) -> Vector2:
	var tex := _tex_carta(kind, id)
	var rapporto := 1.0
	if tex != null: rapporto = float(tex.get_width()) / float(tex.get_height())
	elif kind == "potenziamento": rapporto = 28.0 / 68.0
	elif CardDB.buildings.has(id): rapporto = float(int(CardDB.buildings[id]["width"]))
	return Vector2(alta * rapporto, alta)

# Dispone un gruppo di carte da (x0, y): righe che vanno a capo dentro `largo`.
func _righe_mercato(carte: Array, x0: float, y: float, largo: float, alta: float) -> Array:
	var out := []
	var x := x0
	var spazio := 8.0
	for c in carte:
		var m := _misura_mercato(str(c[0]), str(c[1]), alta)
		if m.x > largo: m *= largo / m.x
		if x > x0 and x + m.x > x0 + largo:
			x = x0
			y += alta + spazio
		out.append({"rect": Rect2(Vector2(x, y), m), "kind": c[0], "id": c[1]})
		x += m.x + spazio
	return out

# La disposizione del pannello, senza disegnare: la usano il disegno, il clic
# e il passaggio del mouse, cosi' non possono divergere.
func _disponi_mercato() -> Dictionary:
	var out := {"carte": [], "y_pot": 0.0, "ha_pot": false}
	if ctl == null or _hud == null: return out
	var gs := ctl.gs
	var schermo := _hud.get_viewport_rect().size
	var x0 := 12.0
	var largo := PANNELLO_SX - 24.0
	var fondo := schermo.y - BARRA_GIU - 10.0
	var edifici: Array = []
	# Solo carte che il file dati caricato conosce (fra un test e l'altro i
	# dati cambiano prima che la scena sparisca).
	for id in gs.in_vendita():
		if CardDB.buildings.has(str(id)): edifici.append(["mercato", str(id)])
	var pot: Array = []
	for id in gs.upg_row:
		if CardDB.upgrades.has(str(id)): pot.append(["potenziamento", str(id)])
	# L'altezza delle carte: si parte grandi e si scende finche' tutto ci sta.
	var alta_e := 86.0
	var alta_p := 110.0
	var disposte_e := []
	var disposte_p := []
	var y_pot := 0.0
	for prova in 8:
		disposte_e = _righe_mercato(edifici, x0, BARRA_SU + 36.0, largo, alta_e)
		var fine_e: float = BARRA_SU + 36.0
		for d in disposte_e: fine_e = maxf(fine_e, (d["rect"] as Rect2).end.y)
		y_pot = fine_e + 34.0
		disposte_p = _righe_mercato(pot, x0, y_pot, largo, alta_p)
		var fine_p := y_pot
		for d in disposte_p: fine_p = maxf(fine_p, (d["rect"] as Rect2).end.y)
		if fine_p <= fondo: break
		alta_e *= 0.88
		alta_p *= 0.88
	out["carte"] = disposte_e + disposte_p
	out["y_pot"] = y_pot
	out["ha_pot"] = not pot.is_empty()
	return out

func _carta_nel_mercato(pixel: Vector2) -> Dictionary:
	if pixel.x >= PANNELLO_SX: return {}
	for d in _disponi_mercato()["carte"]:
		if (d["rect"] as Rect2).has_point(pixel): return d
	return {}

func _disegna_mercato(font: Font) -> void:
	_mercato_rects = []
	var disp := _disponi_mercato()
	if (disp["carte"] as Array).is_empty() and not bool(disp["ha_pot"]): return
	var x0 := 12.0
	_hud.draw_string(font, Vector2(x0, BARRA_SU + 24.0), "EDIFICI IN VENDITA", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, SPENTO)
	if bool(disp["ha_pot"]):
		_hud.draw_string(font, Vector2(x0, float(disp["y_pot"]) - 10.0), "POTENZIAMENTI", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, SPENTO)
	var anteprima := _anteprima_attiva()
	for d in disp["carte"]:
		var r: Rect2 = d["rect"]
		var kind := str(d["kind"])
		var id := str(d["id"])
		var comprabile: bool = anteprima and _comprabili.has(id)
		var scelta: bool = str(_scelta.get("kind", "")) == kind and str(_scelta.get("id", "")) == id
		var tinta := Color.WHITE if (comprabile or not anteprima) else Color(0.45, 0.45, 0.47)
		var tex := _tex_carta(kind, id)
		if tex != null:
			_hud.draw_texture_rect(tex, r, false, tinta)
		else:
			_hud.draw_rect(r, Color(0.85, 0.82, 0.74) * tinta, true)
			_hud.draw_string(font, r.position + Vector2(6, 16), _nome_carta(kind, id),
				HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 12.0, 11, Color(0.1, 0.1, 0.1))
		if scelta: _hud.draw_rect(r.grow(3.0), ORO, false, 3.0)
		elif comprabile: _hud.draw_rect(r.grow(2.0), Color(0.42, 1.0, 0.52), false, 2.0)
		_mercato_rects.append(d)

# ---- il draft al centro (registro 216) -------------------------------
# Il designer: "il draft con le carte personaggio al centro dello schermo; una
# volta scelta la carta, le rimaste si muovono verso sinistra e verso destra e
# appaiono quelle per la nuova scelta". La mano di chi sceglie e' `char_row`
# (il controller ce la mette per il draft a passaggio): qui si disegna grande
# nello spazio libero, si sceglie con un clic, e la carta presa scende verso
# il giocatore mentre le altre escono di lato.
const DRAFT_ALTA := 300.0
const DRAFT_USCITA := 0.45
const DRAFT_ENTRATA := 0.35
var _draft_rects: Array = []        # [{"rect", "posto", "id"}] delle carte che si possono prendere
var _draft_mostrate: Array = []     # tutte quelle a schermo, anche le spente
var _draft_vista: Array = []        # la mano gia' mostrata, per accorgersi di una nuova
var _draft_uscenti: Array = []      # [{"id", "rect", "verso"}]: -1 sinistra, 1 destra, 0 presa
var _draft_uscita := DRAFT_USCITA
var _draft_entrata := DRAFT_ENTRATA
var _tex_draft: Dictionary = {}

func _draft_al_centro() -> bool:
	return ctl != null and _v3() and ctl.gs.draft_giro > 0 and _io() >= 0 \
		and _rivelazione.is_empty() and _attesa_crolli <= 0.0 \
		and str(ctl.gs.pending_choice.get("kind", "")) == "draft" \
		and int(ctl.gs.pending_choice.get("player", -1)) == _io()

# Il posto della carta i-esima di n: in fila, al centro dello spazio libero.
func _rect_draft(i: int, n: int) -> Rect2:
	var schermo := _hud.get_viewport_rect().size
	var libero := Rect2(PANNELLO_SX, BARRA_SU, schermo.x - PANNELLO_W - PANNELLO_SX, schermo.y - BARRA_SU - BARRA_GIU)
	var alta := minf(DRAFT_ALTA, libero.size.y * 0.7)
	var misura := Vector2(alta * 66.0 / 93.2, alta)
	var spazio := 24.0
	var totale := n * misura.x + (n - 1) * spazio
	if totale > libero.size.x - 40.0:
		var k := (libero.size.x - 40.0) / totale
		misura *= k
		spazio *= k
		totale *= k
	var x0 := libero.position.x + (libero.size.x - totale) / 2.0
	var y := libero.position.y + (libero.size.y - misura.y) / 2.0 + 14.0
	return Rect2(Vector2(x0 + i * (misura.x + spazio), y), misura)

func _carta_draft(id: String, r: Rect2, alfa: float, accesa: bool) -> void:
	if alfa <= 0.0: return
	if not _tex_draft.has(id):
		var p := BoardLayout3D.v3_path("personaggi", id)
		_tex_draft[id] = load(p) as Texture2D if p != "" else null
	var tex: Texture2D = _tex_draft[id]
	_hud.draw_rect(Rect2(r.position + Vector2(6, 8), r.size), Color(0, 0, 0, 0.45 * alfa), true)
	if tex != null:
		_hud.draw_texture_rect(tex, r, false, Color(1, 1, 1, alfa))
	else:
		_hud.draw_rect(r, Color(0.92, 0.88, 0.78, alfa), true)
		_hud.draw_string(ThemeDB.fallback_font, r.position + Vector2(10, 26), _nome_personaggio(id),
			HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 20.0, 15, Color(0.1, 0.1, 0.1, alfa))
	if accesa:
		_hud.draw_rect(r.grow(3.0), Color(ORO, alfa), false, 3.0)

func _disegna_draft(font: Font) -> void:
	_draft_rects = []
	_draft_mostrate = []
	# Le carte che se ne vanno: la presa scende verso il posto del giocatore,
	# le altre escono di lato, sfumando.
	var schermo := _hud.get_viewport_rect().size
	var k_u := clampf(_draft_uscita / DRAFT_USCITA, 0.0, 1.0)
	if k_u < 1.0:
		var corsa := ease(k_u, 2.2)
		for u in _draft_uscenti:
			var r: Rect2 = u["rect"]
			var verso := int(u["verso"])
			var d := Vector2(verso * schermo.x * 0.6 * corsa, 0.0) if verso != 0 \
				else Vector2(0.0, schermo.y * 0.55 * corsa)
			_carta_draft(str(u["id"]), Rect2(r.position + d, r.size), 1.0 - k_u * (0.4 if verso == 0 else 1.0), verso == 0)
	if not _draft_al_centro(): return
	var mano: Array = ctl.gs.char_row
	if mano != _draft_vista:
		_draft_vista = mano.duplicate()
		_draft_entrata = 0.0
	# La mano nuova entra solo quando la vecchia e' uscita.
	if k_u < 1.0: return
	var k_e := clampf(_draft_entrata / DRAFT_ENTRATA, 0.0, 1.0)
	var opzioni: Array = ctl.gs.pending_choice.get("options", [])
	var libero := Rect2(PANNELLO_SX, BARRA_SU, schermo.x - PANNELLO_W - PANNELLO_SX, schermo.y - BARRA_SU - BARRA_GIU)
	_hud.draw_rect(libero, Color(0, 0, 0, 0.55 * k_e), true)
	var prima := _rect_draft(0, mano.size())
	_hud.draw_string(font, Vector2(libero.position.x, prima.position.y - 22.0),
		"Giro %d: tieni un Personaggio, gli altri passano al vicino" % ctl.gs.draft_giro,
		HORIZONTAL_ALIGNMENT_CENTER, libero.size.x, 18, Color(ORO, k_e))
	for i in mano.size():
		var r := _rect_draft(i, mano.size())
		# Entrando le carte salgono di poco e si accendono.
		r.position.y += (1.0 - ease(k_e, 0.5)) * 40.0
		var si := i in opzioni
		var sopra := si and k_e >= 1.0 and r.has_point(_nota_dove)
		if sopra: r.position.y -= 14.0
		_carta_draft(str(mano[i]), r, k_e * (1.0 if si else 0.45), sopra)
		var voce := {"rect": r, "posto": i, "id": str(mano[i])}
		_draft_mostrate.append(voce)
		if si: _draft_rects.append(voce)

func _clic_draft(pixel: Vector2) -> void:
	for d in _draft_rects:
		if not (d["rect"] as Rect2).has_point(pixel): continue
		var posto := int(d["posto"])
		# Le carte che restano escono verso il lato su cui stanno; la presa scende.
		_draft_uscenti = []
		for e in _draft_mostrate:
			var verso := 0 if int(e["posto"]) == posto else (-1 if int(e["posto"]) < posto else 1)
			_draft_uscenti.append({"id": e["id"], "rect": e["rect"], "verso": verso})
		_draft_uscita = 0.0
		var nome := _nome_personaggio(str(d["id"]))
		if _racconta(func(): return ctl.choose(posto)):
			_messaggio = "Hai preso %s." % nome
			_turni_dei_bot()
			_aggiorna()
		return

# Il nome dell'evento nella barra. Coperto (registro 211) se ne sa solo la
# forza: il nome lo dice la rivelazione a fine era.
func _nome_evento(gs: GameState) -> String:
	if not gs.evento_coperto.is_empty():
		return "evento coperto, forza %d" % int(gs.current_event.get("force", 0))
	return str(gs.current_event.get("name", "nessun evento"))

# Se l'ultima mossa ha chiuso un'era, l'evento che ha colpito si rivela. Lo
# dice il controller (`ultima_fine_era`), che lo annota quando lo risolve:
# a mossa finita `current_event` e' gia' quello dell'era dopo.
func _guarda_evento() -> void:
	if ctl == null: return
	var u: Dictionary = ctl.ultima_fine_era
	if u.is_empty() or int(u["era"]) == _era_rivelata: return
	_era_rivelata = int(u["era"])
	if (u["evento"] as Dictionary).is_empty(): return
	_rivelazione = u

# La carta al centro, e sotto cosa ha fatto: chi crolla, chi resta rudere.
func _disegna_rivelazione(font: Font) -> void:
	var schermo := _hud.get_viewport_rect().size
	var ev: Dictionary = _rivelazione["evento"]
	var righe := PackedStringArray()
	for c in _rivelazione["colpiti"]:
		var b := _edificio(int(c["uid"]))
		if b == null: continue
		var cosa := "crolla" if int(c["dopo"]) == Enums.BuildingState.ROVINA else "diventa rudere"
		righe.append("%s (giocatore %d) %s" % [str(b.data["name"]), b.owner, cosa])
	if righe.is_empty(): righe.append("Nessun edificio cade.")
	var immagine := BoardLayout3D.v3_path("eventi", str(ev.get("id", "")))
	var carta := Vector2(260.0, 275.0) if immagine != "" else Vector2.ZERO
	var largo := 440.0
	var alto := 70.0 + carta.y + 46.0 + righe.size() * 19.0 + 44.0
	# A destra della carta, i PV di fine era (registro 222).
	var pv: Array = _righe_pv(_rivelazione["pv"]) if _rivelazione.has("pv") else []
	var largo_pv := 400.0 if not pv.is_empty() else 0.0
	if not pv.is_empty():
		alto = maxf(alto, 70.0 + _alto_pv(font, pv, largo_pv - 32.0) + 44.0)
	var r := Rect2((schermo - Vector2(largo + largo_pv, alto)) / 2.0, Vector2(largo + largo_pv, alto))
	_hud.draw_rect(Rect2(Vector2.ZERO, schermo), Color(0, 0, 0, 0.25), true)
	_hud.draw_rect(r, SFONDO, true)
	_hud.draw_rect(r, Color(1, 1, 1, 0.22), false, 1.0)
	if not pv.is_empty():
		_disegna_pv(font, pv, Rect2(r.position + Vector2(largo, 0.0), Vector2(largo_pv, alto)))
	var y := r.position.y + 30.0
	_hud.draw_string(font, Vector2(r.position.x, y), "Fine dell'era %d: si rivela l'evento" % int(_rivelazione["era"]),
		HORIZONTAL_ALIGNMENT_CENTER, largo, 13, SPENTO)
	y += 26.0
	_hud.draw_string(font, Vector2(r.position.x, y), str(ev.get("name", "")),
		HORIZONTAL_ALIGNMENT_CENTER, largo, 20, CHIARO)
	y += 14.0
	if immagine != "":
		# La texture si tiene in un campo: se muore con la funzione, il disegno
		# che arriva dopo trova una texture liberata e mostra un riquadro bianco.
		if _tex_evento == null or _tex_evento.resource_path != immagine:
			_tex_evento = load(immagine) as Texture2D
		if _tex_evento != null:
			_hud.draw_texture_rect(_tex_evento, Rect2(Vector2(r.position.x + (largo - carta.x) / 2.0, y), carta), false)
		y += carta.y
	y += 24.0
	_hud.draw_string(font, Vector2(r.position.x + 16.0, y), str(ev.get("effect_text", "")),
		HORIZONTAL_ALIGNMENT_LEFT, largo - 32.0, 13, CHIARO)
	y += 22.0
	for riga in righe:
		_hud.draw_string(font, Vector2(r.position.x + 16.0, y), riga,
			HORIZONTAL_ALIGNMENT_LEFT, largo - 32.0, 13, ROSSO_CROLLO if riga.ends_with("crolla") else SPENTO)
		y += 19.0
	_hud.draw_string(font, Vector2(r.position.x, r.end.y - 16.0), "Clic per continuare",
		HORIZONTAL_ALIGNMENT_CENTER, largo + largo_pv, 12, SPENTO)

func _alto_pv(font: Font, pv: Array, largo: float) -> float:
	var h := 0.0
	for g in pv:
		h += 24.0
		for riga in g["righe"]:
			h += font.get_multiline_string_size(str(riga), HORIZONTAL_ALIGNMENT_LEFT, largo - 12.0, 12).y + 2.0
		h += 8.0
	return h

func _disegna_pv(font: Font, pv: Array, r: Rect2) -> void:
	_hud.draw_line(Vector2(r.position.x, r.position.y + 20.0), Vector2(r.position.x, r.end.y - 36.0),
		Color(1, 1, 1, 0.15), 1.0)
	var x := r.position.x + 16.0
	var largo := r.size.x - 32.0
	var y := r.position.y + 30.0
	_hud.draw_string(font, Vector2(x, y), "I punti di fine era", HORIZONTAL_ALIGNMENT_LEFT, largo, 13, SPENTO)
	y += 32.0
	for g in pv:
		var colore: Color = VISTA.colore_giocatore(int(g["player"]))
		_hud.draw_rect(Rect2(x, y - 11.0, 10.0, 10.0), colore, true)
		_hud.draw_string(font, Vector2(x + 16.0, y), str(g["titolo"]), HORIZONTAL_ALIGNMENT_LEFT, largo - 16.0, 15,
			ORO if int(g["totale"]) > 0 else CHIARO)
		y += 8.0
		if (g["righe"] as Array).is_empty():
			_hud.draw_string(font, Vector2(x + 12.0, y + 12.0), "nessun punto", HORIZONTAL_ALIGNMENT_LEFT, largo - 12.0, 12, SPENTO)
			y += 16.0
		for riga in g["righe"]:
			var alto := font.get_multiline_string_size(str(riga), HORIZONTAL_ALIGNMENT_LEFT, largo - 12.0, 12).y
			_hud.draw_multiline_string(font, Vector2(x + 12.0, y + 12.0), str(riga), HORIZONTAL_ALIGNMENT_LEFT,
				largo - 12.0, 12, -1, CHIARO)
			y += alto + 2.0
		y += 22.0

# Che mossa sarebbe cliccare qui, e quanto costa. Il conto che non torna esce
# in coda e in rosso: il posto resta acceso perche' la mossa e' permessa, ed
# e' il prezzo a non essere alla portata - sono due cose diverse e il
# giocatore deve vederle diverse.
func _riga_azione(font: Font, v: AvailableActions.Voce, p: PlayerState) -> void:
	var riga := DescrizioneAzione.riga(ctl.gs, v, _io())
	# Col preventivo il posto e' pagabile per costruzione: niente ammanco, che
	# guarderebbe le risorse di prima dell'attivazione.
	var manca := "" if v.parametri.has("preventivo") else DescrizioneAzione.ammanco(v, p)
	if v.parametri.has("preventivo") and int(v.parametri["preventivo"]["pv"]) != 0:
		riga += " · %+d PV" % int(v.parametri["preventivo"]["pv"])
	if manca != "": manca = "  ·  " + manca
	riga = _taglia(font, riga, 14, _largo_barra() - 20.0)
	_hud.draw_string(font, Vector2(20, 54), riga, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, CHIARO)
	if manca == "": return
	var x := 20.0 + font.get_string_size(riga, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	_hud.draw_string(font, Vector2(x, 54), manca,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ROSSO)

# LA BARRA NON SBORDA (registro 219): a destra ci sono le risorse, e una
# frase lunga ci finiva sopra. Si taglia con i puntini; il messaggio
# dell'ultima mossa ha un riquadro suo sotto la barra, dove va a capo.
func _largo_barra() -> float:
	return _hud.get_viewport_rect().size.x - PANNELLO_W - 16.0

func _taglia(font: Font, testo: String, corpo: int, largo: float) -> String:
	if font.get_string_size(testo, HORIZONTAL_ALIGNMENT_LEFT, -1, corpo).x <= largo: return testo
	var t := testo
	while t.length() > 4 and font.get_string_size(t + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, corpo).x > largo:
		t = t.substr(0, t.length() - 1)
	return t + "…"

func _disegna_messaggio(font: Font) -> void:
	if _messaggio == "": return
	var largo := minf(_largo_barra() - 20.0, 760.0)
	var alto := font.get_multiline_string_size(_messaggio, HORIZONTAL_ALIGNMENT_LEFT, largo - 20.0, 14).y
	var r := Rect2(Vector2(PANNELLO_SX + 12.0, BARRA_SU + 8.0), Vector2(minf(largo, _largo_barra() - PANNELLO_SX - 24.0), alto + 14.0))
	_hud.draw_rect(r, Color(0.07, 0.08, 0.10, 0.88), true)
	_hud.draw_rect(r, Color(ORO, 0.45), false, 1.0)
	_hud.draw_multiline_string(font, r.position + Vector2(10.0, 21.0), _messaggio,
		HORIZONTAL_ALIGNMENT_LEFT, largo - 20.0, 14, -1, CHIARO)

# La riga di stato cade sul cielo dipinto, che e' chiaro: senza una striscia
# scura sotto, meta' frase si perde fra le nuvole. Larga quanto il testo e
# non quanto lo schermo, per non coprire il tabellone piu' del necessario.
func _striscia(font: Font, testo: String, sx: float, cima: float,
		corpo: int) -> void:
	var largo := font.get_string_size(testo, HORIZONTAL_ALIGNMENT_LEFT, -1, corpo).x
	_hud.draw_rect(Rect2(Vector2(12.0, cima),
		Vector2(sx - 12.0 + largo + 12.0, corpo + 8.0)), SFONDO, true)

# Cosa il gioco si aspetta adesso, quando il mouse non e' su niente.
func _invito(gs: GameState) -> String:
	var invito := ""
	if gs.phase == Enums.Phase.FINE_PARTITA:
		invito = "Partita finita. Vincitore: giocatore %d" % Scoring.winner(gs)
	elif _io() < 0:
		invito = "Tocca al giocatore %d" % gs.current_index
		if inizio.bot_a_mano(): invito += " — premi Avanza per farlo muovere"
	elif not gs.pending_choice.is_empty():
		invito = str(gs.pending_choice["prompt"])
		if str(gs.pending_choice.get("kind", "")) == "draft":
			if _v3() and gs.draft_giro > 0:
				invito += " — la tua mano e' al centro: clicca la carta che tieni, le altre passano al vicino"
			else:
				invito += " — clicca una carta della fila dei Personaggi: e' gratis"
		elif str(gs.pending_choice.get("kind", "")) == "tessera":
			invito += " — scegli qui sotto"
		elif str(gs.pending_choice.get("kind", "")) == "edificio":
			invito += " — clicca l'edificio sul tavolo, o un tasto qui sotto"
		else:
			invito += " — clicca l'edificio"
	elif gs.acquisto_extra_aperto and _v3():
		# Registro 219: si dice quanti potenziamenti si possono davvero prendere.
		var pot := 0
		for id in gs.upg_row:
			if _comprabili.has(str(id)): pot += 1
		invito = "Acquisto in piu': %s%s, oppure Fine turno." % [
			"nessun potenziamento alla tua portata" if pot == 0 else "%d potenziament%s alla tua portata (accesi in verde, si mettono su un tuo edificio intatto della colonna o accanto)" % [pot, "o" if pot == 1 else "i"],
			"" if gs.extra_solo_potenziamenti else " o una casa della riserva"]
	elif gs.phase == Enums.Phase.PIAZZA:
		invito = "Scegli una carta accesa e ti mostro dove puoi metterla, "
		invito += "oppure clicca una colonna per attivarla e basta."
		if _v3() and potenziamento_dopo():
			invito += " I potenziamenti si comprano dopo una costruzione, nello stesso turno."
		if _v3() and _lavoratore() != "":
			invito = "Piazzi %s. " % _nome_personaggio(_lavoratore()) + invito
	elif _scelta.is_empty():
		invito = "Clicca una carta per vedere dove puoi metterla."
	else:
		invito = "Clicca un posto acceso. Esc per lasciar perdere."
	return invito

# ---- il riepilogo finale ---------------------------------------------
# Alla fine restava un numero solo - "vincitore: giocatore 3" - e non si
# capiva DOVE fossero andati i punti. Il motore li divide gia' per canale
# mentre la partita va avanti: qui si mettono in tabella, in ordine di
# arrivo. Le eredita' segrete a questo punto sono scoperte sul tavolo, quindi
# in fondo si dice quale era ciascuna.

# LA LENTE (registro 140). Il designer, sull'iPad: "il menu iniziale e il
# resoconto finale sono troppo piccoli e non si legge nulla". I due pannelli
# si disegnano alla loro misura e poi si ingrandiscono fino a riempire buona
# parte dello schermo; i tasti si registrano gia' ingranditi, cosi' il tocco
# cade dove si vede.
var _lente := Transform2D.IDENTITY

func _metti_lente(largo: float, alto: float) -> Rect2:
	var schermo := _hud.get_viewport_rect().size
	# Anche sotto 1 (registro 145): il riepilogo in due parti e' piu' alto di
	# uno schermo da 900, e un pannello tagliato non si legge comunque.
	var k := clampf(minf(schermo.x * 0.9 / largo, schermo.y * 0.94 / alto), 0.6, 2.6)
	var origine := Vector2((schermo.x - largo * k) / 2.0, (schermo.y - alto * k) / 2.0)
	_lente = Transform2D(0.0, Vector2(k, k), 0.0, origine)
	_hud.draw_set_transform_matrix(_lente)
	return Rect2(Vector2.ZERO, Vector2(largo, alto))

func _togli_lente() -> void:
	_lente = Transform2D.IDENTITY
	_hud.draw_set_transform_matrix(_lente)

func _disegna_riepilogo(font: Font, gs: GameState) -> void:
	_disegna_riepilogo_dentro(font, gs)
	_togli_lente()

# IL RIEPILOGO GIRATO (registro 144). Il designer: "i giocatori in alto e
# ogni riga indica i punti vittoria divisi per categoria, e sotto in basso il
# totale". Prima ogni giocatore era una riga e le voci colonne strette da 86
# px, coi nomi tagliati; ora le voci sono righe con il loro nome intero, e
# sotto ognuna le sottovoci che dicono da dove vengono i punti (i premi di
# scavo, le tessere, gli scheletri, l'arte...).
const RIEP_VOCE := 210.0      # la colonna dei nomi delle voci
const RIEP_GIOC := 160.0      # una colonna per giocatore
const RIEP_RIGA := 26.0
const RIEP_SOTTO := 20.0

func _disegna_riepilogo_dentro(font: Font, gs: GameState) -> void:
	var righe := Riepilogo.righe(gs)
	# Le righe della tabella, prima di disegnarle: servono per l'altezza. Due
	# parti (registro 145): in alto i PV presi giocando, in basso quelli del
	# conto finale, ognuna col suo subtotale.
	var voci: Array[Dictionary] = []
	for fine in [false, true]:
		voci.append({"id": "_titolo", "nome": "A fine partita" if fine else "Durante il gioco",
			"sotto": false, "voce": "", "fine": fine})
		for c in Riepilogo.colonne_fase(gs, righe, fine):
			var id := str(c["id"])
			voci.append({"id": id, "nome": str(c["nome"]), "sotto": false, "voce": "", "fine": fine})
			for v in Riepilogo.sottovoci_fase(righe, id, fine):
				voci.append({"id": id, "nome": Riepilogo.nome_voce(v), "sotto": true, "voce": v, "fine": fine})
		voci.append({"id": "_parziale", "nome": "totale a fine partita" if fine else "totale in gioco",
			"sotto": false, "voce": "", "fine": fine})
	var resti := false
	for riga in righe:
		if Riepilogo.altro(gs, riga) != 0: resti = true
	if resti: voci.append({"id": "_altro", "nome": "altro", "sotto": false, "voce": "", "fine": true})
	var alto_voci := 0.0
	var prima_sotto := false
	for v in voci:
		if not bool(v["sotto"]) and prima_sotto: alto_voci += 6.0
		alto_voci += RIEP_SOTTO if bool(v["sotto"]) else RIEP_RIGA
		if str(v["id"]) == "_titolo": alto_voci += 4.0
		if str(v["id"]) == "_parziale": alto_voci += 8.0
		prima_sotto = bool(v["sotto"])
	var largo: float = RIEP_VOCE + righe.size() * RIEP_GIOC + 48.0
	var alto: float = 46.0 + 36.0 + 44.0 + alto_voci + 14.0 + 34.0 + 44.0 + 64.0
	var r := _metti_lente(largo, alto)
	_hud.draw_rect(r, Color(0.07, 0.08, 0.10, 1.0), true)
	_hud.draw_rect(r, Color(1, 1, 1, 0.18), false, 1.0)
	var x := r.position.x + 24.0
	var y := r.position.y + 46.0
	_hud.draw_string(font, Vector2(x, y), "Riepilogo finale",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 24, CHIARO)
	# Il seme, come promemoria (registro 178): con lo stesso seme la partita si
	# rigioca uguale, e un difetto visto al tavolo si racconta col suo numero.
	_hud.draw_string(font, Vector2(x, y), promemoria_seme(),
		HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 48.0, 13, SPENTO)
	y += 36.0

	# In alto i giocatori, in ordine di arrivo: posto, colore e nome, e sotto
	# la testa del bot. I numeri stanno allineati a destra sotto il nome.
	var x0 := x + RIEP_VOCE
	for j in righe.size():
		var pl := int(righe[j]["player"])
		var cx := x0 + j * RIEP_GIOC
		_hud.draw_rect(Rect2(Vector2(cx + RIEP_GIOC - 22.0, y - 11.0), Vector2(11, 11)),
			VISTA.colore_giocatore(pl), true)
		var nome := "tu" if inizio.e_umano(pl) and inizio.umani() <= 1 else "giocatore %d" % pl
		_hud.draw_string(font, Vector2(cx, y), "%d. %s" % [int(righe[j]["posto"]), nome],
			HORIZONTAL_ALIGNMENT_RIGHT, RIEP_GIOC - 28.0, 13, CHIARO)
		if not inizio.e_umano(pl):
			_hud.draw_string(font, Vector2(cx, y + 17.0), "bot · %s" % inizio.nome_strategia(pl),
				HORIZONTAL_ALIGNMENT_RIGHT, RIEP_GIOC - 10.0, 11, SPENTO)
	y += 30.0
	_hud.draw_line(Vector2(x, y), Vector2(r.end.x - 24.0, y), Color(1, 1, 1, 0.15), 1.0)
	y += 14.0 + RIEP_RIGA - 8.0

	var era_sotto := false
	for v in voci:
		var sotto := bool(v["sotto"])
		var id := str(v["id"])
		var fine := bool(v["fine"])
		if not sotto and era_sotto: y += 6.0
		era_sotto = sotto
		if id == "_titolo":
			# Il titolo della parte: piccolo, in maiuscolo, color oro.
			y += 4.0
			_hud.draw_string(font, Vector2(x, y), str(v["nome"]).to_upper(),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#c9a24a"))
			y += RIEP_RIGA
			continue
		if id == "_parziale":
			_hud.draw_line(Vector2(x + RIEP_VOCE - 40.0, y - 16.0), Vector2(r.end.x - 24.0, y - 16.0),
				Color(1, 1, 1, 0.10), 1.0)
		var corpo := 12 if sotto else 14
		_hud.draw_string(font, Vector2(x + (18.0 if sotto else 0.0), y), str(v["nome"]),
			HORIZONTAL_ALIGNMENT_LEFT, RIEP_VOCE - 24.0, corpo,
			SPENTO if sotto or id == "_parziale" else CHIARO)
		for j in righe.size():
			var n: int
			if id == "_altro": n = Riepilogo.altro(gs, righe[j])
			elif id == "_parziale":
				n = 0
				for c in Riepilogo.colonne(gs): n += Riepilogo.punti_fase(righe[j], str(c["id"]), fine)
			elif sotto: n = Riepilogo.punti_voce_fase(righe[j], id, str(v["voce"]), fine)
			else: n = Riepilogo.punti_fase(righe[j], id, fine)
			# Lo zero si scrive come un trattino: una colonna di zeri veri
			# nasconde i numeri che contano.
			var colore := (SPENTO if sotto else CHIARO) if n != 0 else Color("#5b616c")
			_hud.draw_string(font, Vector2(x0 + j * RIEP_GIOC, y), str(n) if n != 0 else "–",
				HORIZONTAL_ALIGNMENT_RIGHT, RIEP_GIOC - 10.0, corpo, colore)
		y += RIEP_SOTTO if sotto else RIEP_RIGA
		if id == "_parziale": y += 8.0

	# In fondo il totale, e sotto l'eredita' segreta e gli edifici in piedi.
	y += 2.0
	_hud.draw_line(Vector2(x, y - 14.0), Vector2(r.end.x - 24.0, y - 14.0), Color(1, 1, 1, 0.15), 1.0)
	y += 10.0
	_hud.draw_string(font, Vector2(x, y), "Totale", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, CHIARO)
	for j in righe.size():
		_hud.draw_string(font, Vector2(x0 + j * RIEP_GIOC, y), str(int(righe[j]["vp"])),
			HORIZONTAL_ALIGNMENT_RIGHT, RIEP_GIOC - 10.0, 20, CHIARO)
	y += 26.0
	_hud.draw_string(font, Vector2(x, y), "eredita' segreta", HORIZONTAL_ALIGNMENT_LEFT,
		RIEP_VOCE - 24.0, 12, SPENTO)
	for j in righe.size():
		var ered := str(righe[j]["eredita_nome"])
		_hud.draw_string(font, Vector2(x0 + j * RIEP_GIOC, y), ered if ered != "" else "nessuna",
			HORIZONTAL_ALIGNMENT_RIGHT, RIEP_GIOC - 10.0, 12, SPENTO)
	y += RIEP_SOTTO
	_hud.draw_string(font, Vector2(x, y), "edifici in piedi", HORIZONTAL_ALIGNMENT_LEFT,
		RIEP_VOCE - 24.0, 12, SPENTO)
	for j in righe.size():
		_hud.draw_string(font, Vector2(x0 + j * RIEP_GIOC, y), str(int(righe[j]["edifici"])),
			HORIZONTAL_ALIGNMENT_RIGHT, RIEP_GIOC - 10.0, 12, SPENTO)

	var t := _tasto(font, "Nuova partita", Vector2(x, r.end.y - 48.0), true,
		{"che": "menu"}, 150.0)
	_tasto(font, "Guarda il tavolo", Vector2(t.end.x + 10.0, t.position.y),
		false, {"che": "tavolo"}, 160.0)

# "seme 1234 · v3 · 3 giocatori": la riga che il riepilogo mette in alto a destra.
func promemoria_seme() -> String:
	return "seme %d · %s · %d giocatori" % [inizio.seme, inizio.nome_regolamento(), inizio.giocatori]

# Il nome senza la strategia, per la colonna stretta del riepilogo.
func _nome_corto(i: int) -> String:
	if not inizio.e_umano(i): return "giocatore %d (bot)" % i
	return _nome_giocatore(i)

func _nome_giocatore(i: int) -> String:
	# Il bot dice anche che testa ha: guardarlo giocare senza sapere cosa
	# insegue e' come guardare qualcuno muovere pezzi a caso.
	if not inizio.e_umano(i): return "giocatore %d (bot · %s)" % [i, inizio.nome_strategia(i)]
	return "tu" if inizio.umani() <= 1 else "giocatore %d" % i

# ---- la schermata d'inizio -------------------------------------------
# Prima la partita cominciava da sola: tre giocatori e seme 7, scritti nel
# codice. Per provarne altri bisognava ricompilare, e in due o in quattro non
# ci si giocava affatto.
#
# I posti sono in ordine - prima gli umani, poi i bot - quindi chi gioca da
# solo e' sempre il giocatore 0 e sa dove guardare. Con piu' umani si gioca a
# turno sullo stesso schermo; con zero si guarda giocare.
const SCELTA_LARGO := 900.0
# Il titolo, il motto e la fila delle carte sopra le scelte.
const TESTA_MENU := 134.0
const SCELTA_ALTO := 296.0
const RIGA_ALTA := 46.0

func _disegna_scelta(font: Font) -> void:
	_sfondo_menu()
	_disegna_scelta_dentro(font)
	_togli_lente()

# IL MENU INIZIALE (registro 213). Il designer: "scarno e poco attraente".
# Dietro, il paesaggio del tavolo a tutto schermo, scurito verso il basso
# perche' il pannello si legga; sopra il titolo, una carta per era, dalla
# Preistoria al Novecento: la strada che si costruira'.
const ORO := Color("#e2bd73")
const CARTE_MENU := ["ed_dolmen", "ed_tempio", "ed_torre_civica", "ed_osservatorio", "ed_museo"]
var _tex_menu: Dictionary = {}

func _texture_menu(percorso: String) -> Texture2D:
	if not _tex_menu.has(percorso):
		_tex_menu[percorso] = load(percorso) as Texture2D if ResourceLoader.exists(percorso) else null
	return _tex_menu[percorso]

func _sfondo_menu() -> void:
	var schermo := _hud.get_viewport_rect().size
	_hud.draw_rect(Rect2(Vector2.ZERO, schermo), Color("#14171d"), true)
	var tex := _texture_menu("res://assets/sfondo.png")
	if tex != null:
		# Copre tutto lo schermo senza deformarsi: si scala sul lato che manca.
		var k := maxf(schermo.x / tex.get_width(), schermo.y / tex.get_height())
		var misura := Vector2(tex.get_width(), tex.get_height()) * k
		_hud.draw_texture_rect(tex, Rect2((schermo - misura) / 2.0, misura), false)
	# Il velo: leggero in alto, dove si vede il paesaggio, scuro in basso.
	var su := Color(0.05, 0.06, 0.08, 0.35)
	var giu := Color(0.05, 0.06, 0.08, 0.88)
	_hud.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(schermo.x, 0.0), schermo, Vector2(0.0, schermo.y)]),
		PackedColorArray([su, su, giu, giu]))

func _disegna_scelta_dentro(font: Font) -> void:
	# Il pannello cresce con la riga della velocita', che c'e' solo se al
	# tavolo siede almeno un bot.
	var alto := SCELTA_ALTO + RIGA_ALTA + (RIGA_ALTA if inizio.bot > 0 else 0.0) + TESTA_MENU
	var r := _metti_lente(SCELTA_LARGO, alto)
	_hud.draw_rect(r, Color(0.07, 0.08, 0.10, 0.90), true)
	_hud.draw_rect(r, Color(ORO, 0.55), false, 1.5)
	_hud.draw_rect(r.grow(-5.0), Color(ORO, 0.18), false, 1.0)
	var x := r.position.x + 28.0
	var y := r.position.y + 58.0
	# Il titolo, con un'ombra che lo stacca, e il motto sotto.
	_hud.draw_string(font, Vector2(x + 2.0, y + 2.0), "La Strada delle Ere",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 38, Color(0, 0, 0, 0.6))
	_hud.draw_string(font, Vector2(x, y), "La Strada delle Ere",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 38, ORO)
	y += 28.0
	_hud.draw_string(font, Vector2(x, y), "Cinque ere, una strada: costruisci, resisti agli eventi, scava fra le rovine.",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, CHIARO)
	y += 16.0
	# Una carta per era, in fila come sulla strada: alte uguali, larghe
	# quanto vuole il loro disegno.
	var cx := x
	var alta := 62.0
	for id in CARTE_MENU:
		var tex := _texture_menu("res://assets/carte/v3/edifici/%s.jpg" % id)
		if tex == null: continue
		var largo := alta * tex.get_width() / tex.get_height()
		if cx + largo > r.end.x - 28.0: break
		_hud.draw_rect(Rect2(Vector2(cx, y) + Vector2(3, 3), Vector2(largo, alta)), Color(0, 0, 0, 0.5), true)
		_hud.draw_texture_rect(tex, Rect2(Vector2(cx, y), Vector2(largo, alta)), false)
		cx += largo + 10.0
	y += alta + 14.0
	_hud.draw_line(Vector2(x, y), Vector2(r.end.x - 28.0, y), Color(ORO, 0.35), 1.0)
	y += 22.0

	# Il regolamento per primo: e' la scelta che cambia tutto il resto.
	_hud.draw_string(font, Vector2(x, y + 20.0), "Regolamento",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, SPENTO)
	var rx := x + 130.0
	for i in ScelteInizio.REGOLAMENTI.size():
		var t := _tasto(font, str(ScelteInizio.REGOLAMENTI[i]["nome"]),
			Vector2(rx, y), i == inizio.regolamento, {"che": "regolamento", "n": i}, 60.0)
		rx += t.size.x + 8.0
	_hud.draw_string(font, Vector2(rx + 8.0, y + 20.0), inizio.descrizione_regolamento(),
		HORIZONTAL_ALIGNMENT_LEFT, SCELTA_LARGO - (rx + 8.0 - r.position.x) - 20.0, 12, Color("#6f7683"))
	y += RIGA_ALTA
	y = _riga_scelta(font, "Giocatori", x, y,
		range(ScelteInizio.MIN_GIOCATORI, ScelteInizio.MAX_GIOCATORI + 1),
		inizio.giocatori, "giocatori")
	y = _riga_scelta(font, "di cui bot", x, y,
		range(0, inizio.giocatori + 1), inizio.bot, "bot")
	if inizio.bot > 0:
		y = _riga_velocita(font, x, y)

	# Il seme resta in vista e si puo' cambiare: tutto il progetto e'
	# deterministico, quindi con lo stesso numero si rigioca la stessa
	# partita - e un difetto si racconta col suo seme.
	_hud.draw_string(font, Vector2(x, y + 20.0), "Seme %d" % inizio.seme,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, SPENTO)
	_tasto(font, "cambia", Vector2(x + 130.0, y), false, {"che": "seme"})
	y += 50.0

	var via := _tasto(font, "Comincia", Vector2(x, y), true, {"che": "via"}, 150.0, true)
	_hud.draw_string(font, Vector2(via.end.x + 16.0, y + 20.0),
		inizio.descrizione(), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, SPENTO)
	var coda := "I posti sono in ordine: prima gli umani, poi i bot. "
	coda += "Invio per cominciare."
	if inizio.umani() == 0:
		# Senza nessun umano i bot giocano tutto in un colpo: meglio dirlo
		# prima, o il tavolo gia' finito sembra un difetto.
		coda = "Senza umani la partita si gioca da sola: "
		coda += "vedrai il tavolo gia' finito." if inizio.bot_subito() \
			else "la guardi e basta, alla velocita' che hai scelto."
	_hud.draw_string(font, Vector2(x, r.end.y - 18.0), coda,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#6f7683"))

# La velocita' dei bot: i nomi al posto dei numeri, ma e' la stessa riga.
func _riga_velocita(font: Font, x: float, y: float) -> float:
	_hud.draw_string(font, Vector2(x, y + 20.0), "che si muovono",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, SPENTO)
	var bx := x + 130.0
	for i in ScelteInizio.VELOCITA.size():
		var t := _tasto(font, str(ScelteInizio.VELOCITA[i]["nome"]),
			Vector2(bx, y), i == inizio.velocita, {"che": "velocita", "n": i})
		bx += t.size.x + 8.0
	return y + RIGA_ALTA

# Una riga di scelta: l'etichetta e i numeri, quello scelto acceso.
func _riga_scelta(font: Font, etichetta: String, x: float, y: float,
		numeri, scelto: int, che: String) -> float:
	_hud.draw_string(font, Vector2(x, y + 20.0), etichetta,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, SPENTO)
	var bx := x + 130.0
	for n in numeri:
		var t := _tasto(font, str(n), Vector2(bx, y), n == scelto,
			{"che": che, "n": n}, 40.0)
		bx += t.size.x + 8.0
	return y + RIGA_ALTA

# Un tasto: lo disegna e lo mette fra quelli cliccabili. `dato` e' quello che
# il clic eseguira', cosi' il disegno e il clic non possono divergere.
func _tasto(font: Font, testo: String, dove: Vector2, acceso: bool,
		dato: Dictionary, minimo := 0.0, pieno := false) -> Rect2:
	var largo := maxf(minimo,
		font.get_string_size(testo, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 24.0)
	var r := Rect2(dove, Vector2(largo, 32.0))
	# Acceso = filo d'oro; `pieno` (il tasto che fa partire la cosa) e' d'oro tutto.
	var fondo := Color(ORO, 0.92) if pieno else (Color(ORO, 0.16) if acceso else Color(0, 0, 0, 0.30))
	_hud.draw_rect(r, fondo, true)
	_hud.draw_rect(r, Color(ORO, 0.85) if acceso else Color(1, 1, 1, 0.18), false, 1.0)
	var m := font.get_string_size(testo, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	_hud.draw_string(font, r.position + Vector2((largo - m) / 2.0, 21.0), testo,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#1b1712") if pieno else (CHIARO if acceso else SPENTO))
	# Il tasto si registra dove si vede: con la lente, ingrandito.
	_bottoni.append({"rect": Rect2(_lente * r.position, r.size * _lente.get_scale()), "scelta": dato})
	return r

func _applica_scelta(d: Dictionary) -> void:
	match str(d["che"]):
		"giocatori": inizio.con_giocatori(int(d["n"]))
		"bot": inizio.con_bot(int(d["n"]))
		"seme": inizio.rimescola()
		"velocita": inizio.con_velocita(int(d["n"]))
		"regolamento": inizio.con_regolamento(int(d["n"]))
		"gira_velocita": inizio.velocita_dopo()
		"riepilogo": _riepilogo_aperto = true
		"tavolo": _riepilogo_aperto = false
		"avanza":
			muovi_un_bot()
			return
		"scelta_tessera":
			if ctl != null and _racconta(func(): return ctl.choose(int(d["n"]))):
				_messaggio = "Fatto."
				_aggiorna()
			return
		"scelta_edificio":
			if ctl != null:
				var b := _edificio(int(d["n"]))
				if _racconta(func(): return ctl.choose(int(d["n"]))):
					_messaggio = "Hai usato %s." % (str(b.data["name"]) if b != null else "l'edificio")
					_turni_dei_bot()
					_aggiorna()
			return
		"personaggio":
			if ctl != null: _scegli_personaggio(str(d["id"]))
			return
		"via":
			comincia()
			return
		# REGISTRO 146: attivare una colonna e basta, con un tasto. Sull'iPad
		# il clic sulla colonna poteva cadere su un edificio o su una carta,
		# e con una carta scelta senza posti validi non c'era Esc: restava
		# solo Passa, e la colonna non si attivava.
		"attiva_colonna":
			_deseleziona(false)
			_piazza_in_colonna(int(d["n"]))
			_turni_dei_bot()
			return
		"annulla":
			_deseleziona()
			_messaggio = "Scelta annullata."
			_aggiorna()
			return
		"menu":
			torna_alla_scelta()
			return
	_hud.queue_redraw()

# I tasti "attiva la colonna N": numero e terreno, uno per colonna libera.
func _disegna_attiva_colonne(font: Font, p: PlayerState) -> void:
	var schermo := _hud.get_viewport_rect().size
	var y := _riga_bassa()
	_hud.draw_string(font, Vector2(20.0, y + 20.0), "Attiva e incassa:",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, SPENTO)
	var x := 150.0
	if p.workers_used >= p.workers: return
	for c in ctl.gs.grid.n_cols:
		if c in p.worker_cols: continue
		var r := _tasto(font, "%d %s" % [c + 1, Cronaca._terreno(ctl.gs, c)], Vector2(x, y),
			false, {"che": "attiva_colonna", "n": c})
		x = r.end.x + 8.0

# V3: i Personaggi ancora da piazzare, un tasto ciascuno sopra la riga delle
# colonne; quello che il prossimo piazzamento usera' e' acceso.
func _disegna_personaggi(font: Font, p: PlayerState) -> void:
	var liberi: Array[String] = ctl.personaggi_liberi(p)
	if liberi.is_empty(): return
	var schermo := _hud.get_viewport_rect().size
	var y := _riga_alta()
	# Acceso solo il Personaggio scelto davvero (registro 217): prima il primo
	# della riga sembrava gia' scelto, e il gioco lo piazzava senza chiedere.
	var da_scegliere := _personaggio_da_scegliere()
	_hud.draw_string(font, Vector2(20.0, y + 20.0), "Scegli chi:" if da_scegliere else "Piazza:",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ORO if da_scegliere else SPENTO)
	var x := 150.0
	var scelto := "" if da_scegliere else _lavoratore()
	for cid in liberi:
		var r := _tasto(font, _nome_personaggio(cid), Vector2(x, y), cid == scelto,
			{"che": "personaggio", "id": cid})
		x = r.end.x + 8.0

# La cronaca sotto la barra: la mossa piu' recente per intero, le altre una
# riga sola. Le proprie in chiaro, quelle degli altri spente.
func _disegna_cronaca(font: Font) -> void:
	var schermo := _hud.get_viewport_rect().size
	var x := schermo.x - PANNELLO_W + 14.0
	var largo := PANNELLO_W - 28.0
	var fondo := schermo.y - BARRA_GIU - 10.0
	var y := BARRA_SU + 26.0
	_hud.draw_string(font, Vector2(x, y), "CRONACA", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, SPENTO)
	y += 14.0
	# La piu' recente in cima, per intero; le altre sotto finche' c'e' posto.
	# Le righe lunghe vanno a capo dentro il pannello invece di sbordare sulla
	# mappa.
	for k in _cronaca.size():
		var voce: Dictionary = _cronaca[k]
		var righe: Array = voce["righe"]
		y += 8.0
		for j in righe.size():
			var testo := str(righe[j])
			var corpo := 13 if j == 0 else 12
			var rientro := 0.0 if j == 0 else 12.0
			var alto := font.get_multiline_string_size(testo, HORIZONTAL_ALIGNMENT_LEFT,
				largo - rientro, corpo).y
			if y + alto > fondo: return
			_hud.draw_multiline_string(font, Vector2(x + rientro, y + corpo), testo,
				HORIZONTAL_ALIGNMENT_LEFT, largo - rientro, corpo, -1,
				CHIARO if bool(voce["mia"]) and k == 0 else SPENTO)
			y += alto + 3.0
		_hud.draw_line(Vector2(x, y + 4.0), Vector2(x + largo, y + 4.0), FILO, 1.0)

# Le tre fasce: sotto tutto il resto, e opache quanto basta a staccarle dal
# tavolo. Il filo chiaro sul bordo dice dove finisce la mappa.
func _disegna_fasce() -> void:
	var schermo := _hud.get_viewport_rect().size
	_hud.draw_rect(Rect2(0.0, 0.0, schermo.x, BARRA_SU), FASCIA, true)
	_hud.draw_line(Vector2(0.0, BARRA_SU), Vector2(schermo.x, BARRA_SU), FILO, 1.0)
	_hud.draw_rect(Rect2(0.0, schermo.y - BARRA_GIU, schermo.x, BARRA_GIU), FASCIA, true)
	_hud.draw_line(Vector2(0.0, schermo.y - BARRA_GIU), Vector2(schermo.x, schermo.y - BARRA_GIU), FILO, 1.0)
	var pannello := Rect2(schermo.x - PANNELLO_W, BARRA_SU, PANNELLO_W, schermo.y - BARRA_SU - BARRA_GIU)
	_hud.draw_rect(pannello, FASCIA, true)
	_hud.draw_line(pannello.position, Vector2(pannello.position.x, pannello.end.y), FILO, 1.0)
	var sx := Rect2(0.0, BARRA_SU, PANNELLO_SX, schermo.y - BARRA_SU - BARRA_GIU)
	_hud.draw_rect(sx, FASCIA, true)
	_hud.draw_line(Vector2(sx.end.x, sx.position.y), sx.end, FILO, 1.0)

func _sulle_fasce(pixel: Vector2) -> bool:
	var schermo := _hud.get_viewport_rect().size
	return pixel.y < BARRA_SU or pixel.y > schermo.y - BARRA_GIU or pixel.x > schermo.x - PANNELLO_W \
		or pixel.x < PANNELLO_SX

# Le due righe di tasti della barra bassa.
func _riga_alta() -> float:
	return _hud.get_viewport_rect().size.y - BARRA_GIU + 10.0

func _riga_bassa() -> float:
	return _hud.get_viewport_rect().size.y - BARRA_GIU + 52.0

# Le azioni che non hanno una carta da cliccare sul tavolo. Sono tre, e stanno
# in un angolo: non e' piu' un menu, e' quello che avanza.
func _disegna_bottoni(font: Font, p: PlayerState) -> void:
	var schermo := _hud.get_viewport_rect().size
	var voci: Array = []
	# Il tasto della Dinastia solo dove il regolamento la prevede: nella v3
	# restava spento per tutta la partita, a ricordare una carta che non c'e'.
	if BoardLayout3D.dinastia_in_gioco():
		var din := AvailableActions.dinastia(ctl.gs, _io())
		voci.append({"voce": din, "testo": "Dinastia  " + DescrizioneAzione.prezzo(din),
			"attiva": din.legale and din.pagabile(p)})
	# Con le carte restituite non si ristruttura (registro 131): niente tasto.
	if not TessereScavo.carte_restituite():
		var restauri := AvailableActions.restauri(ctl.gs, _io(), ctl.colonna_attivata())
		var quanti := 0
		for r in restauri:
			if r.legale: quanti += 1
		voci.append({"voce": null, "modo": "restauro",
			"testo": "%s  (%d)" % [DescrizioneAzione.verbo_restauro(), quanti], "attiva": quanti > 0})
	var tutte := AvailableActions.tutte(ctl.gs, _io(), ctl.colonna_attivata())
	# "Passa" sembrava rinunciare al turno: la colonna e' gia' attivata e
	# incassata, e questo tasto chiude il turno senza un'azione.
	voci.append({"voce": tutte[tutte.size() - 1], "testo": "Fine turno", "attiva": true})

	var y := _riga_bassa()
	var x := 20.0
	for v in voci:
		var largo := font.get_string_size(str(v["testo"]), HORIZONTAL_ALIGNMENT_LEFT,
			-1, 14).x + 24.0
		var r := Rect2(Vector2(x, y), Vector2(largo, 28.0))
		_hud.draw_rect(r, SFONDO, true)
		_hud.draw_rect(r, Color(1, 1, 1, 0.22 if bool(v["attiva"]) else 0.08), false, 1.0)
		_hud.draw_string(font, r.position + Vector2(12, 19), str(v["testo"]),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
			CHIARO if bool(v["attiva"]) else SPENTO)
		if bool(v["attiva"]):
			var b := {"rect": r, "voce": v["voce"]}
			if v.has("modo"): b["modo"] = v["modo"]
			_bottoni.append(b)
		x += largo + 10.0
