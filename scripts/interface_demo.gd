extends RefCounted
# Lisière — les pages de la démo (scripts/interface_demo.gd)
# Dans le papier et l'encre du carnet (scripts/interface_carnet.gd) : l'accueil (ce qu'on va faire, les touches, « Commencer »),
# puis, au bout des dix minutes, les questions, une par page (trois choix ; l'épreuve des quatre dessins), et la dernière page :
# le texte des réponses, à copier et à envoyer. La démo elle-même, ce qu'elle compte et ce qu'elle écrit : scripts/demo.gd.
# scripts/interface.gd les montre (montrer_demo_accueil, montrer_demo_questions).

const P := preload("res://scripts/palette.gd")
const T := preload("res://scripts/interface_theme.gd")
const I := preload("res://scripts/interface_icones.gd")
const Bouton := preload("res://scripts/interface_bouton.gd")
const Carnet := preload("res://scripts/interface_carnet.gd")
const Bestiaire := preload("res://scripts/bestiaire.gd")
const Demo := preload("res://scripts/demo.gd")


# une page de la démo : le voile sur le lieu, le papier au milieu, qui arrive en glissant
class Feuille extends Control:
	var compact := false
	var page: Carnet.Page
	var corps: VBoxContainer
	var _voile: ColorRect
	var _t := 0.0

	func _init(graine: float) -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_STOP
		_voile = ColorRect.new()
		_voile.color = Color(P.NUIT, 0.0)
		_voile.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_voile)
		page = Carnet.Page.new(graine)
		add_child(page)
		corps = VBoxContainer.new()
		corps.add_theme_constant_override("separation", 8)
		corps.mouse_filter = Control.MOUSE_FILTER_IGNORE
		page.contenu.add_child(corps)
		resized.connect(_disposer)

	func mettre_compact(oui: bool) -> void:
		compact = oui
		page.marges(24 if oui else 46, 14 if oui else 28)
		_disposer()

	func _disposer() -> void:
		var s := size
		var ps := Vector2(minf(900.0, s.x - (20.0 if compact else 60.0)), minf(640.0, s.y - (14.0 if compact else 40.0)))
		page.size = ps
		page.position = (s - ps) * 0.5

	func entrer() -> void:
		_t = 0.0
		_disposer()

	func _process(d: float) -> void:
		if not visible:
			return
		_t += d
		var u := smoothstep(0.0, 0.8, _t)
		_voile.color.a = 0.8 * u
		page.modulate.a = smoothstep(0.1, 0.7, _t)
		page.position.y = (size.y - page.size.y) * 0.5 + 20.0 * (1.0 - smoothstep(0.05, 0.8, _t))

	func libelle(t: String, f: Font, taille: int, c: Color = P.ENCRE) -> Label:
		var l := Carnet.Encre.libelle(t, f, taille, c)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		return l

	# le bouton qui prend le focus (au clavier) ; plus tard, s'il est encore là (une page refaite entre-temps l'a retiré)
	func viser(b: Control) -> void:
		if compact or b == null:
			return
		_viser_plus_tard.call_deferred(b)

	func _viser_plus_tard(b: Control) -> void:
		if is_instance_valid(b) and b.is_inside_tree():
			b.grab_focus()

	func vider() -> void:
		for c in corps.get_children():
			corps.remove_child(c)
			c.queue_free()

	func ressort() -> Control:
		var r := Control.new()
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.size_flags_vertical = Control.SIZE_EXPAND_FILL
		return r

	func rangee(boutons: Array) -> HBoxContainer:
		var h := HBoxContainer.new()
		h.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_theme_constant_override("separation", 16 if compact else 28)
		for b in boutons:
			h.add_child(b)
		return h


# --- l'accueil ---

class Accueil extends Feuille:
	signal commencer

	var _bouton: Bouton

	func _init() -> void:
		super(17.0)

	func remplir(tactile: bool) -> void:
		vider()
		corps.add_child(libelle("Dix minutes à la lisière", T.titre(), 34 if compact else 48))
		corps.add_child(libelle("une démo", T.titre_italique(), 16 if compact else 20, P.ENCRE_DOUCE))
		corps.add_child(Carnet.Filet.new(0.5))
		var tx := 15 if compact else 21
		for t in ["Tu es la veilleuse. Autour du campement vivent des bêtes : prends le temps de les regarder.",
				"Explore, approche-les, et reste immobile près de l'une d'elles pour l'observer : ton carnet se remplit. La nuit, tiens près d'un feu.",
				"Au bout de dix minutes de jeu, quelques questions. Si tu tombes, tu recommences : le temps continue."]:
			corps.add_child(libelle(t, T.texte(), tx))
		corps.add_child(ressort())
		var touches := "Le doigt guide la veilleuse ; les boutons à l'écran font le reste." if tactile else \
			"ZQSD, WASD ou les flèches : marcher · Espace ou clic : récolter, frapper\n1 : un feu · 2 : une torche · 3 : le lance-pierre · Échap : la pause"
		corps.add_child(libelle(touches, T.texte_moyen(), 13 if compact else 16, P.ENCRE_DOUCE))
		_bouton = Bouton.new("Commencer", 22 if compact else 28, true, true)
		_bouton.pressed.connect(func(): commencer.emit())
		corps.add_child(rangee([_bouton]))
		entrer()
		viser(_bouton)

	func _unhandled_input(e: InputEvent) -> void:
		if visible and e.is_action_pressed("valider"):
			accept_event()
			commencer.emit()


# --- les questions, puis les réponses ---

class Questions extends Feuille:
	signal repondu              # toutes les questions ont leur réponse : le texte est prêt (demo.texte)
	signal continuer            # « Continuer à jouer » : la démo est finie, le jeu reprend sa forme

	var demo                    # scripts/demo.gd
	var version_du_jeu := ""
	var etape := 0              # la question montrée ; QUESTIONS.size() : la page des réponses
	var texte := ""             # le texte des réponses, une fois toutes données
	var _choix: Array = []      # les boutons de la question montrée
	var _vignettes
	var _dit_copie: Label

	func _init() -> void:
		super(23.0)

	func ouvrir(d, version: String) -> void:
		demo = d
		version_du_jeu = version
		etape = 0
		texte = ""
		_montrer()

	func _montrer() -> void:
		vider()
		_choix = []
		_vignettes = null
		_dit_copie = null
		var n: int = Demo.QUESTIONS.size()
		if etape >= n:
			_page_des_reponses()
			entrer()
			return
		var q: Dictionary = Demo.QUESTIONS[etape]
		corps.add_child(libelle("Question %d sur %d" % [etape + 1, n], T.capitales(), 13 if compact else 15, P.ENCRE_DOUCE))
		corps.add_child(Carnet.Filet.new(0.4))
		corps.add_child(libelle(str(q["q"]), T.titre_italique(), 21 if compact else 28))
		if str(q["cle"]) == Demo.RECONNAISSANCE:
			_vignettes = Vignettes.new()
			_vignettes.size_flags_vertical = Control.SIZE_EXPAND_FILL
			_vignettes.remplir(demo.reco, demo.reco_dit)
			corps.add_child(_vignettes)
			var v := Bouton.new("Valider", 20 if compact else 26, true, true)
			v.pressed.connect(_valider_reconnaissance)
			_choix = [v]
			corps.add_child(rangee([v]))
		else:
			corps.add_child(ressort())
			var k := 0
			for c in q["choix"]:
				k += 1
				# (aucun choix mis en avant : le bouton « principal » attirerait la réponse)
				var b := Bouton.new(str(c), 20 if compact else 26, true, false)
				var val := k
				b.pressed.connect(func(): choisir(val))
				_choix.append(b)
			corps.add_child(rangee(_choix))
			corps.add_child(ressort())
		entrer()
		# (le focus seulement sur « Valider » : posé sur un choix, il le soulignerait, et attirerait la réponse ; au clavier : 1, 2, 3)
		if _vignettes != null and not _choix.is_empty():
			viser(_choix[0])

	# une réponse (1, 2 ou 3 : l'ordre des choix) à la question montrée ; puis la suivante
	func choisir(val: int) -> void:
		if etape >= Demo.QUESTIONS.size():
			return
		var q: Dictionary = Demo.QUESTIONS[etape]
		if str(q["cle"]) == Demo.RECONNAISSANCE:
			return
		demo.reponses[str(q["cle"])] = clampi(val, 1, q["choix"].size())
		_suivante()

	func _valider_reconnaissance() -> void:
		if _vignettes != null:
			demo.reco_dit = _vignettes.prises.duplicate()
		_suivante()

	func _suivante() -> void:
		etape += 1
		if etape >= Demo.QUESTIONS.size():
			texte = demo.texte(version_du_jeu)
			repondu.emit()
		_montrer()

	func _page_des_reponses() -> void:
		corps.add_child(libelle("Merci !", T.titre(), 34 if compact else 46))
		corps.add_child(libelle("Copie tes réponses et envoie-les à la personne qui t'a donné le lien. Sous le texte, ajoute avec tes mots une bête qui t'a marqué, et ce qui t'a gêné.",
			T.texte(), 14 if compact else 17))
		var zone := TextEdit.new()
		zone.text = texte
		zone.editable = false
		zone.size_flags_vertical = Control.SIZE_EXPAND_FILL
		zone.custom_minimum_size = Vector2(0, 120)
		zone.add_theme_font_override("font", T.texte())
		zone.add_theme_font_size_override("font_size", 12 if compact else 14)
		zone.add_theme_color_override("font_readonly_color", P.ENCRE)
		zone.add_theme_color_override("font_color", P.ENCRE)
		zone.add_theme_color_override("selection_color", Color(P.SANG, 0.25))
		for s in ["normal", "read_only", "focus"]:
			var bx := StyleBoxFlat.new()
			bx.bg_color = Color(P.ENCRE, 0.05)
			bx.border_color = Color(P.ENCRE, 0.3)
			bx.set_border_width_all(1)
			bx.set_content_margin_all(8)
			zone.add_theme_stylebox_override(s, bx)
		corps.add_child(zone)
		_dit_copie = libelle("", T.titre_italique(), 13 if compact else 16, P.SANG)
		corps.add_child(_dit_copie)
		var c := Bouton.new("Copier mes réponses", 20 if compact else 24, true, true)
		c.pressed.connect(copier)
		var j := Bouton.new("Continuer à jouer", 20 if compact else 24, true)
		j.pressed.connect(func(): continuer.emit())
		_choix = [c, j]
		corps.add_child(rangee(_choix))
		viser(c)

	func copier() -> void:
		DisplayServer.clipboard_set(texte)
		if _dit_copie != null:
			_dit_copie.text = "Copié. Colle-le dans ton message — ou fais une capture de cette page."

	func _unhandled_input(e: InputEvent) -> void:
		if not visible or not e is InputEventKey or not e.pressed or e.echo:
			return
		var k: int = (e as InputEventKey).physical_keycode
		if etape < Demo.QUESTIONS.size():
			var q: Dictionary = Demo.QUESTIONS[etape]
			# (au clavier : 1, 2, 3 pour les choix ; pour les dessins, 1 à 4 les prennent ou les laissent, Entrée valide)
			if k >= KEY_1 and k <= KEY_4:
				if _vignettes != null:
					_vignettes.basculer(k - KEY_1)
				elif k - KEY_1 < q["choix"].size():
					choisir(k - KEY_1 + 1)
				accept_event()
			elif _vignettes != null and e.is_action_pressed("valider"):
				accept_event()
				_valider_reconnaissance()


# l'épreuve : quatre bêtes dessinées comme dans la partie, côte à côte ; un toucher en prend une (« croisée » : un cercle
# d'encre autour, une coche dessous), un autre la laisse
class Vignettes extends Control:
	const LARGEUR := 150.0
	var betes: Array = []
	var prises := {}            # id → vrai
	var _portraits := {}
	var _t := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		custom_minimum_size = Vector2(0, 150)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func remplir(liste: Array, deja: Dictionary = {}) -> void:
		betes = liste.slice(0, 4)
		prises = deja.duplicate()
		_portraits.clear()
		for b in betes:
			var lignee: Dictionary = b.get("lignee", {})
			_portraits[b["id"]] = Bestiaire.portrait(lignee, LARGEUR) if not lignee.is_empty() else {}
		_t = 0.0

	func basculer(i: int) -> void:
		if i < 0 or i >= betes.size():
			return
		var id = betes[i]["id"]
		if prises.has(id):
			prises.erase(id)
		else:
			prises[id] = true
		queue_redraw()

	func _case(i: int) -> Rect2:
		var n := maxi(1, betes.size())
		var cw := size.x / n
		return Rect2(Vector2(cw * i, 0.0), Vector2(cw, size.y))

	func _gui_input(e: InputEvent) -> void:
		# (un doigt arrive ici en clic : Godot le traduit, comme pour le reste de l'interface)
		if not (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT):
			return
		for i in betes.size():
			if _case(i).has_point(e.position):
				basculer(i)
				accept_event()
				return

	func _process(d: float) -> void:
		if is_visible_in_tree():
			_t += d
			queue_redraw()

	func _draw() -> void:
		var g := T.texte()
		for i in betes.size():
			var b: Dictionary = betes[i]
			var r := _case(i)
			var a := smoothstep(0.1 + 0.12 * i, 0.6 + 0.12 * i, _t)
			var pris := prises.has(b["id"])
			var marque := 26.0
			var lw := minf(r.size.x - 22.0, (r.size.y - marque - 10.0) * 170.0 / 90.0)
			var lh := lw * 90.0 / 170.0
			var c := r.position + Vector2(r.size.x * 0.5, (r.size.y - marque) * 0.5)
			var sol := c + Vector2(0.0, lh * 0.45)
			I.trait_encre(self, sol + Vector2(-lw * 0.42, 0.0), sol + Vector2(lw * 0.42, 0.0), 1.4, Color(P.ENCRE, 0.35 * a))
			var po: Dictionary = _portraits.get(b["id"], {})
			if not po.is_empty():
				var t: Vector2 = po["taille"]
				var k := minf(lw * 0.92 / t.x, lh * 0.98 / t.y)
				var centre_x: float = po["pos"].x + t.x * 0.5
				draw_texture_rect(po["tex"], Rect2(sol + Vector2(po["pos"].x - centre_x, po["pos"].y) * k, t * k), false, Color(1, 1, 1, a))
			else:
				I.icone(self, "patte", c, lh * 0.7, Color(1, 1, 1, 0.5 * a))
			# (prise : un cercle d'encre autour, tracé à la main)
			if pris:
				var pts := PackedVector2Array()
				var rx := lw * 0.55
				var ry := lh * 0.62
				for s in 41:
					var ang := -0.4 + TAU * 1.04 * s / 40.0
					var j := 1.0 + 0.03 * sin(ang * 3.0 + float(i))
					pts.append(c + Vector2(cos(ang) * rx, sin(ang) * ry) * j)
				draw_polyline(pts, Color(P.SANG, 0.85 * a), 2.4, true)
			# (dessous : une case, cochée si prise ; le numéro, pour le clavier)
			var m := Vector2(c.x, r.end.y - marque * 0.5)
			var bx := Rect2(m - Vector2(8.0, 8.0), Vector2(16.0, 16.0))
			draw_rect(bx, Color(P.ENCRE, 0.6 * a), false, 1.4)
			if pris:
				I.trait_encre(self, m + Vector2(-6.0, 0.0), m + Vector2(-1.5, 5.0), 2.2, Color(P.SANG, a))
				I.trait_encre(self, m + Vector2(-1.5, 5.0), m + Vector2(8.0, -8.0), 2.2, Color(P.SANG, a))
			var num := str(i + 1)
			draw_string(g, m + Vector2(14.0, 5.0), num, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(P.ENCRE_DOUCE, 0.7 * a))
