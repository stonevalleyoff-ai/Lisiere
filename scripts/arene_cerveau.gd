extends RefCounted
# Lisière — L'ARÈNE DU CERVEAU (un essai : -- --essai --seulement arene-cerveau <quoi> <lignée> …)
# Le vrai jeu, sans écran : une bête d'une lignée du monde test, seule, et une veilleuse scriptée qui fait l'une de cinq choses.
# La bête vit par le code du jeu (scripts/bete.gd, scripts/profil.gd), pas à pas ; son cerveau (scripts/cerveau.gd), s'il en
# a un, choisit ses intentions. Une épreuve dure DUREE secondes de jeu.
#
#   LES CINQ VEILLEUSES (la part de chacune dans les épreuves : PARTS)
#     absente    elle reste loin, immobile : la bête n'a rien à craindre ;
#     passe      elle passe à côté, de 110 à 260 pixels, sans s'arrêter ni la regarder ;
#     observe    elle s'approche au pas, s'arrête à 110-200 pixels et la regarde ; elle la suit si elle s'éloigne ; elle ne
#                frappe jamais ;
#     approche   elle s'approche au pas et frappe à la lance dès qu'elle la touche ; elle renonce au bout de 20 secondes ;
#     poursuite  elle s'approche au pas, puis court sur elle à 220 pixels, et frappe ; elle renonce au bout de 12 secondes.
#   Et une sixième, que l'évolution ne voit jamais (comparer la joue à part : ce que le cerveau fait de ce qu'il n'a pas appris) :
#     charge     elle lui court dessus dès le départ, de 450 à 700 pixels, et frappe ; elle renonce au bout de 12 secondes.
#   Elle commence après un délai tiré (0 à 8 s), de 450 à 700 pixels, d'une direction tirée. La lance la tue d'un coup ; elle ne
#   peut rien contre une bête en l'air, perchée ou terrée (comme la veilleuse du jeu : scripts/principal.gd, agir).
#   Toujours le même lieu (GRAINE_LIEU), et la bête n'y mange pas les plantes : une épreuve rejouée donne la même chose.
#
#   LA NOTE D'UNE ÉPREUVE (ce que la sélection garde) : le temps passé à se nourrir — vaquer, au repos ou en marche —, moins
#   0,5 par seconde de course, 1 par seconde de vol et 3 par envol (ce que ça coûte : le départ est la part la plus chère d'un
#   vol ; sans lui, et sans le vol qu'elle finit — scripts/cerveau.gd —, l'évolution la faisait s'envoler et se reposer sans
#   arrêt), moins 120 si elle meurt (et elle ne mange plus ; à 40, le prix d'une épreuve passée à manger, les cerveaux
#   apprenaient à ignorer le danger). Ces poids sont posés à la main.
#
#   UNE LIGNÉE, c'est une lignée à une époque : « tireur-59-l4@18 » (le Babarot il y a 18 millions d'années ; sans « @ » :
#   aujourd'hui). Une proie de jour ou de nuit : l'arène est à midi pour toutes — rien, dans la conduite d'une proie
#   (scripts/bete.gd, scripts/profil.gd), ne dépend de l'heure.
#
#   CE QU'ELLE FAIT (quoi)
#     lister <fichier>                          les proies du monde test, époque par époque (la plus ancienne d'abord), avec
#                                               leur ascendance : de quoi les faire toutes (outils/cerveaux.js)
#     chrono <lignée> [n]                       le temps d'une épreuve
#     trace <lignée> [n]                        une ligne par épreuve (deux fois de suite : la même chose, au chiffre près)
#     relever <lignée> <n> <fichier> [jeu]      n épreuves conduites par le profil seul : ce qu'elle perçoit et ce qu'elle fait,
#                                               en intentions (de quoi imiter : outils/cerveau.js), et ses notes ; « jeu » :
#                                               conduites par ce que le jeu joue (son cerveau évolué s'il joue, sinon le
#                                               profil), de quoi faire un cerveau commun (CERVEAU-COMMUN.md)
#     evoluer <lignée> <départ> <point> <g>     g générations d'une stratégie d'évolution (OpenAI-ES, paires opposées, rangs
#                                               centrés, Adam) partant des poids <départ> ; reprend où <point> s'est arrêté
#     comparer <lignée> <n> [fichier]           le profil seul, le cerveau de départ (imité ou hérité), le cerveau évolué
#                                               (donnees/cerveaux.json) — et le cerveau commun, s'il y est (variante
#                                               « commun », CERVEAU-COMMUN.md) — sur les mêmes n épreuves, jamais vues pendant
#                                               l'évolution, veilleuse par veilleuse ; [graine] : d'autres épreuves (celles
#                                               où outils/cerveaux.js choisit entre le départ et l'évolué)
#     filmer : scripts/vitrine.gd --cerveau

const Cerveau := preload("res://scripts/cerveau.gd")

const SCENARIOS := ["absente", "passe", "observe", "approche", "poursuite"]
const PARTS := [0.15, 0.20, 0.20, 0.20, 0.25]
# (une génération : chaque candidat joue ces dix épreuves, les mêmes pour tous — la part de chaque veilleuse, à peu près)
const LOT := ["absente", "passe", "passe", "observe", "observe", "approche", "approche", "poursuite", "poursuite", "poursuite"]
const DUREE := 40.0
const DT := 0.05
const MORT := 120.0
const COUT_COURSE := 0.5
const COUT_VOL := 1.0
const COUT_ENVOL := 3.0
const N_H := 32
# (l'évolution)
const PAIRES := 8
const SIGMA := 0.05
const PAS_ADAM := 0.02
const DECLIN := 0.002
const GRAINE_TEST := 900000        # les épreuves de comparer : jamais jouées pendant l'évolution
const GRAINE_CHOIX := 1300000      # celles où l'on choisit entre le départ et l'évolué : ni les unes ni les autres
const GRAINE_LIEU := 20261214

var jeu
var entree: Dictionary = {}
var id := ""
var epoque := 0                    # il y a combien de millions d'années
var origine := Vector2.ZERO
var veille := Callable()           # (l'essai : qu'on le sache vivant pendant un long calcul, scripts/essai.gd, _garder)


func _init(jeu_) -> void:
	jeu = jeu_


# le monde test, à l'époque de la lignée, à midi ; plus une bête : on la fera naître à chaque épreuve
func preparer(cle_: String) -> bool:
	id = cle_.get_slice("@", 0)
	epoque = int(cle_.get_slice("@", 1)) if cle_.contains("@") else 0
	var D = jeu.donnees
	D.epoque_test = epoque
	Cerveau.variante = ""
	# (toujours le même lieu : la graine de la partie vient du hasard du jeu, qu'on fixe — scripts/principal.gd, _nouvelle_partie)
	seed(GRAINE_LIEU)
	await jeu._commencer(D.TEST)
	for e in jeu.faune["proies_jour"] + jeu.faune["proies_nuit"]:
		if str(e["id"]) == id and entree.is_empty():
			entree = e
	if entree.is_empty():
		print("  ✗ la lignée %s n'est pas une proie du monde test il y a %d millions d'années" % [id, epoque])
		return false
	_vider()
	origine = jeu.joueur.position
	jeu.horloge = float(jeu.jour) * jeu.R.DUREE + jeu.R.DUREE * 0.25
	return true


func _vider() -> void:
	for b in jeu.get_tree().get_nodes_in_group("betes"):
		b.remove_from_group("betes")
		b.queue_free()


# --- une épreuve ---
# poids : ceux d'un cerveau ; vide : la conduite du profil seule (son cerveau observe, en intentions). releve : y ajoute, à
# chaque décision, [entrées…, intention].
func epreuve(graine: int, scenario: String, poids: PackedFloat32Array, releve = null) -> Dictionary:
	if veille.is_valid():
		veille.call()
	var E = jeu.evolution
	var R_ = jeu.R
	var jo = jeu.joueur
	seed(graine)
	if E != null:
		E._r.seed = graine
	var h := RandomNumberGenerator.new()
	h.seed = graine * 7919 + 13
	var c_pos := origine + Vector2.from_angle(h.randf() * TAU) * h.randf_range(0.0, 120.0)
	var b = jeu._creer(entree, "proie", c_pos)
	# (elle ne mange pas les plantes du lieu : l'arène reste la même d'une épreuve à l'autre ; sa nourriture est comptée à part)
	b._tentation_t = 1e9
	var c = Cerveau.new()
	if poids.is_empty():
		c.observer = true
		c.n_in = Cerveau.ENTREES.size()
		c.n_h = N_H
		c.n_out = Cerveau.INTENTIONS.size()
	else:
		c.n_in = Cerveau.ENTREES.size()
		c.n_out = Cerveau.INTENTIONS.size()
		# (N_H neurones, sauf un cerveau d'une autre taille : le cerveau commun, compilé pour la lignée)
		c.n_h = int(round(float(poids.size() - c.n_out) / float(c.n_in + 1 + c.n_out)))
		c.w = poids
	b.cerveau = c
	# la veilleuse
	var dir0 := Vector2.from_angle(h.randf() * TAU)
	var d0 := h.randf_range(450.0, 700.0)
	if scenario == "absente":
		d0 = h.randf_range(900.0, 1100.0)
	var delai := h.randf_range(0.0, 8.0)
	var lateral := h.randf_range(110.0, 260.0) * (1.0 if h.randf() < 0.5 else -1.0)
	var allure_passe := h.randf_range(0.45, 1.0)
	var arret := h.randf_range(110.0, 200.0)
	var n := dir0.orthogonal()
	var depart := c_pos + dir0 * d0
	var arrivee := depart
	if scenario == "passe":
		depart = c_pos + dir0 * 600.0 + n * lateral
		arrivee = c_pos - dir0 * 600.0 + n * lateral
	jo.position = depart
	jo.sante = 100.0
	jo.morte = false
	var t := 0.0
	var attente := 0.0
	var depuis_course := -1.0
	var observe_va := true
	var morte := false
	var t_mort := DUREE
	var n_rel := 0
	while t < DUREE:
		t += DT
		jo.sante = 100.0
		var vers: Vector2 = b.position - jo.position
		var dj := vers.length()
		var dir := Vector2.ZERO
		if t > delai:
			match scenario:
				"passe":
					var reste: Vector2 = arrivee - jo.position
					if reste.length() > 4.0:
						dir = reste.normalized() * allure_passe
				"observe":
					if observe_va and dj <= arret:
						observe_va = false
					elif not observe_va and dj > arret + 120.0:
						observe_va = true
					if observe_va:
						dir = vers.normalized() * 0.5
				"approche":
					if t - delai < 20.0 and dj > 30.0:
						dir = vers.normalized() * 0.5
				"charge":
					if t - delai < 12.0 and dj > 30.0:
						dir = vers.normalized()
				"poursuite":
					if depuis_course < 0.0 and dj < 220.0:
						depuis_course = t
					if depuis_course < 0.0:
						dir = vers.normalized() * 0.5
					elif t - depuis_course < 12.0 and dj > 30.0:
						dir = vers.normalized()
		jo.deplacer(dir, DT, jeu.monde)
		# (la lance : à portée, si elle n'est ni en l'air, ni perchée, ni terrée)
		attente -= DT
		if (scenario == "approche" or scenario == "poursuite" or scenario == "charge") and t > delai and attente <= 0.0:
			if b.pv > 0.0 and b.terree <= 0.5 and b.perchee <= 0.5 and dj - b.largeur * 0.3 <= R_.PORTEE_COUP:
				if scenario == "approche" and t - delai >= 20.0:
					pass
				elif scenario == "charge" and t - delai >= 12.0:
					pass
				elif scenario == "poursuite" and depuis_course >= 0.0 and t - depuis_course >= 12.0:
					pass
				else:
					attente = 0.55
					b.blesser(R_.DEGATS_LANCE, jo.position)
		if b.pv <= 0.0 or b._mort >= 0.0:
			morte = true
			t_mort = t
			break
		var avant_pas: float = c._pas
		var en_l_air: bool = b.etat == "envol"
		b._conduire(DT)
		b._animer(DT)
		# (en l'air, son cerveau ne décide pas — scripts/cerveau.gd, conduire — : ces instants-là ne sont pas relevés)
		if releve != null and c._pas > avant_pas and c._dernieres.size() > 0 and not en_l_air:
			# (ce qu'elle percevait en décidant, et ce que le profil lui a fait faire, cette image)
			var ligne: Array = Array(c._dernieres)
			ligne.append(c._ce_que_fait_le_profil(b) if c.observer else c.intention)
			releve.append(ligne)
			n_rel += 1
	var note: float = c.mange_t - COUT_COURSE * c.fuite_t - COUT_VOL * c.vol_t - COUT_ENVOL * c.envols - (MORT if morte else 0.0)
	var r := {"scenario": scenario, "note": note, "morte": morte, "t_mort": t_mort, "mange": c.mange_t, "fuite": c.fuite_t,
		"vol": c.vol_t, "envols": c.envols, "guet": c.guet_t, "ecart": c.ecart_t, "refuge": c.refuge_t, "alerte_d": c.alerte_d, "releves": n_rel}
	# (elle s'en va tout de suite — l'arène ne laisse pas passer d'image ; sa cohorte d'aujourd'hui aussi, qu'elle ne grossisse pas)
	b.remove_from_group("betes")
	b.get_parent().remove_child(b)
	b.free()
	if E != null and E.lignees.has(id):
		E.lignees[id]["cohorte"].clear()
	return r


func scenario_de(graine: int) -> String:
	var h := RandomNumberGenerator.new()
	h.seed = graine * 104729 + 7
	var u := h.randf()
	var cumul := 0.0
	for i in SCENARIOS.size():
		cumul += float(PARTS[i])
		if u < cumul:
			return SCENARIOS[i]
	return SCENARIOS[SCENARIOS.size() - 1]


# --- chrono ---
func chrono(n: int) -> void:
	var t0 := Time.get_ticks_usec()
	var aucun := PackedFloat32Array()
	for k in n:
		epreuve(1000 + k, SCENARIOS[k % SCENARIOS.size()], aucun)
	var profil_s := float(Time.get_ticks_usec() - t0) / 1e6 / float(n)
	var w := _au_hasard(7, 0.3)
	t0 = Time.get_ticks_usec()
	for k in n:
		epreuve(1000 + k, SCENARIOS[k % SCENARIOS.size()], w)
	var cerveau_s := float(Time.get_ticks_usec() - t0) / 1e6 / float(n)
	print("Chrono : une épreuve de %d s de jeu — profil seul %.3f s, avec un cerveau %.3f s" % [int(DUREE), profil_s, cerveau_s])


func _au_hasard(graine: int, ecart: float) -> PackedFloat32Array:
	var h := RandomNumberGenerator.new()
	h.seed = graine
	var w := PackedFloat32Array()
	w.resize(Cerveau.taille(Cerveau.ENTREES.size(), N_H, Cerveau.INTENTIONS.size()))
	for i in w.size():
		w[i] = h.randfn(0.0, ecart)
	return w


# --- trace : chaque épreuve, une ligne (pour vérifier qu'une épreuve rejouée donne la même chose) ---
func trace(n: int) -> void:
	var aucun := PackedFloat32Array()
	for k in n:
		var g := GRAINE_TEST + k
		var r := epreuve(g, scenario_de(g), aucun)
		print("trace %d %s %.4f %.4f %.4f" % [k, r["scenario"], float(r["note"]), float(r["mange"]), float(r["alerte_d"])])


# --- relever : de quoi imiter le profil ---
# maitre : « » (le profil seul) ou « jeu » (ce que le jeu joue : le cerveau évolué s'il joue, sinon le profil)
func relever(n: int, fichier: String, maitre: String = "") -> void:
	var lignes := []
	var notes := {}
	var poids := PackedFloat32Array()
	var qui := "profil"
	if maitre == "jeu":
		var x: Dictionary = Cerveau.poids_de(Cerveau.cle(id, epoque), "evolue")
		if not x.is_empty() and bool(x.get("joue", true)):
			poids = PackedFloat32Array(x["poids"])
			qui = "evolue"
	for k in n:
		var g := 1 + k
		var r := epreuve(g, scenario_de(g), poids, lignes)
		_cumuler(notes, r)
	var f := FileAccess.open(fichier, FileAccess.WRITE)
	f.store_string(JSON.stringify({"lignee": id, "cle": Cerveau.cle(id, epoque), "maitre": qui, "entrees": Cerveau.ENTREES,
		"intentions": Cerveau.INTENTIONS, "lignes": lignes}))
	f.close()
	print("Relevé : %d épreuves, %d décisions → %s" % [n, lignes.size(), fichier])
	_imprimer("profil seul" if qui == "profil" else "cerveau évolué", notes)


func _cumuler(notes: Dictionary, r: Dictionary) -> void:
	var s: String = r["scenario"]
	if not notes.has(s):
		notes[s] = {"n": 0, "note": 0.0, "vivantes": 0, "mange": 0.0, "fuite": 0.0, "vol": 0.0, "envols": 0.0, "guet": 0.0, "ecart": 0.0, "alertes": []}
	var x: Dictionary = notes[s]
	x["n"] += 1
	x["note"] += float(r["note"])
	x["vivantes"] += 0 if r["morte"] else 1
	for k in ["mange", "fuite", "vol", "envols", "guet", "ecart"]:
		x[k] += float(r[k])
	if float(r["alerte_d"]) >= 0.0:
		x["alertes"].append(float(r["alerte_d"]))


func _imprimer(qui: String, notes: Dictionary) -> Dictionary:
	print("  %s :" % qui)
	print("    veilleuse   épreuves  note  vivantes  mange(s)  course(s)  vol(s)  envols  guet(s)  écart(s)  partie à (px, médiane ; part)")
	var tout := {"n": 0, "note": 0.0}
	for s in SCENARIOS + ["charge"]:
		if not notes.has(s):
			continue
		var x: Dictionary = notes[s]
		var nn := float(x["n"])
		var a: Array = x["alertes"]
		a.sort()
		var med := "—" if a.is_empty() else "%d" % int(a[a.size() / 2])
		print("    %-10s  %8d  %5.1f  %7d%%  %8.1f  %9.1f  %6.1f  %6.1f  %7.1f  %8.1f  %s ; %d%%" % [s, int(nn), float(x["note"]) / nn,
			int(round(100.0 * float(x["vivantes"]) / nn)), float(x["mange"]) / nn, float(x["fuite"]) / nn, float(x["vol"]) / nn,
			float(x["envols"]) / nn, float(x["guet"]) / nn, float(x["ecart"]) / nn, med, int(round(100.0 * float(a.size()) / nn))])
		tout["n"] += int(nn)
		tout["note"] += float(x["note"])
	var moy := float(tout["note"]) / maxf(1.0, float(tout["n"]))
	print("    toutes      %8d  %5.1f" % [int(tout["n"]), moy])
	return {"moyenne": moy}


# --- evoluer : une stratégie d'évolution, génération après génération, reprise si on l'arrête ---
func _note(w: PackedFloat32Array, gen: int) -> float:
	var s := 0.0
	for k in LOT.size():
		s += float(epreuve(gen * 1000 + k + 1, LOT[k], w)["note"])
	return s / float(LOT.size())


func evoluer(depart: String, point: String, generations: int) -> void:
	var etat := {}
	if FileAccess.file_exists(point):
		etat = JSON.parse_string(FileAccess.get_file_as_string(point))
		print("Évolution : reprise à la génération %d" % int(etat["gen"]))
	else:
		var d = JSON.parse_string(FileAccess.get_file_as_string(depart))
		var w0: Array = d["poids"]
		var zeros := []
		zeros.resize(w0.size())
		zeros.fill(0.0)
		etat = {"lignee": id, "gen": 0, "theta": w0, "m": zeros.duplicate(), "v": zeros.duplicate(), "histoire": []}
		print("Évolution : départ de %s" % depart)
	var theta := PackedFloat32Array(etat["theta"])
	var m := PackedFloat32Array(etat["m"])
	var v := PackedFloat32Array(etat["v"])
	var n := theta.size()
	var g0 := int(etat["gen"])
	for gen in range(g0, g0 + generations):
		var t0 := Time.get_ticks_msec()
		var h := RandomNumberGenerator.new()
		h.seed = 31337 + gen * 7
		var eps := []
		var notes := []
		for p in PAIRES:
			var e := PackedFloat32Array()
			e.resize(n)
			for i in n:
				e[i] = h.randfn(0.0, 1.0)
			eps.append(e)
			for signe in [1.0, -1.0]:
				var w := PackedFloat32Array()
				w.resize(n)
				for i in n:
					w[i] = theta[i] + signe * SIGMA * e[i]
				notes.append(_note(w, gen))
		var moyenne := _note(theta, gen)
		# rangs centrés (-0,5 … 0,5)
		var ordre := range(notes.size())
		ordre.sort_custom(func(a, b): return notes[a] < notes[b])
		var rang := []
		rang.resize(notes.size())
		for k in ordre.size():
			rang[ordre[k]] = float(k) / float(notes.size() - 1) - 0.5
		var grad := PackedFloat32Array()
		grad.resize(n)
		for p in PAIRES:
			var dr: float = float(rang[2 * p]) - float(rang[2 * p + 1])
			var e: PackedFloat32Array = eps[p]
			for i in n:
				grad[i] += dr * e[i]
		var t_adam := float(gen + 1)
		for i in n:
			# (on monte : la note est à maximiser ; un léger rappel vers zéro)
			var gi: float = -grad[i] / (float(PAIRES) * SIGMA) + DECLIN * theta[i]
			m[i] = 0.9 * m[i] + 0.1 * gi
			v[i] = 0.999 * v[i] + 0.001 * gi * gi
			var mh: float = m[i] / (1.0 - pow(0.9, t_adam))
			var vh: float = v[i] / (1.0 - pow(0.999, t_adam))
			theta[i] -= PAS_ADAM * mh / (sqrt(vh) + 1e-8)
		var meilleure: float = notes.max()
		var moy_c := 0.0
		for x in notes:
			moy_c += float(x)
		moy_c /= float(notes.size())
		etat["histoire"].append({"gen": gen, "moyenne": moyenne, "candidats": moy_c, "meilleur": meilleure})
		etat["gen"] = gen + 1
		etat["theta"] = Array(theta)
		etat["m"] = Array(m)
		etat["v"] = Array(v)
		var f := FileAccess.open(point, FileAccess.WRITE)
		f.store_string(JSON.stringify(etat))
		f.close()
		print("  génération %d : le cerveau %.2f, ses candidats %.2f (meilleur %.2f) — %.0f s" % [gen, moyenne, moy_c, meilleure,
			float(Time.get_ticks_msec() - t0) / 1000.0])


# --- comparer : le profil, l'imité, l'évolué, sur des épreuves jamais vues ---
func comparer(n: int, fichier: String, base: int = GRAINE_TEST) -> void:
	var qui := [["profil seul", PackedFloat32Array()]]
	for variante in ["imite", "herite", "evolue", "commun"]:
		var x: Dictionary = Cerveau.poids_de(Cerveau.cle(id, epoque), variante)
		if not x.is_empty():
			qui.append(["cerveau " + {"imite": "imité", "herite": "hérité", "evolue": "évolué", "commun": "commun"}[variante], PackedFloat32Array(x["poids"])])
	var res := {}
	for q in qui:
		var notes := {}
		for k in n:
			var g := base + k
			_cumuler(notes, epreuve(g, scenario_de(g), q[1]))
		var toutes := _imprimer(q[0], notes)
		# (à part : la veilleuse qui charge dès le départ, jamais vue pendant l'évolution ; pas dans la moyenne)
		var hors := {}
		for k in maxi(1, n / 5):
			_cumuler(hors, epreuve(base + 50000 + k, "charge", q[1]))
		var x: Dictionary = hors["charge"]
		var nn := float(x["n"])
		print("    hors arène : charge %d épreuves, note %.1f, vivantes %d%%, vol %.1f s" % [int(nn), float(x["note"]) / nn,
			int(round(100.0 * float(x["vivantes"]) / nn)), float(x["vol"]) / nn])
		notes["charge"] = x
		res[q[0]] = {"veilleuses": notes, "moyenne": toutes["moyenne"]}
	if fichier != "":
		var f := FileAccess.open(fichier, FileAccess.WRITE)
		f.store_string(JSON.stringify({"lignee": Cerveau.cle(id, epoque), "epreuves": n, "resultats": res}))
		f.close()


# --- lister : les proies du monde test, époque par époque, la plus ancienne d'abord ---
# [{ cle, id, il_y_a, nom, parent, ancetres (du plus ancien au plus proche), refuge, activite, masse }]
static func lister(jeu_, fichier: String) -> void:
	var D = jeu_.donnees
	var eps: Array = D.epoques_test()
	eps.sort_custom(func(a, b): return int(a["il_y_a"]) > int(b["il_y_a"]))
	var out := []
	for ep in eps:
		var a := int(ep["il_y_a"])
		var F: Dictionary = D.faune(D.instantane_test(a), D.TEST)
		var vus := {}
		for e in F["proies_jour"] + F["proies_nuit"]:
			var idl := str(e["id"])
			if vus.has(idl):
				continue
			vus[idl] = true
			var t: Dictionary = e["lignee"]
			var x = t.get("plan", {}).get("corps", {}).get("tireur", {})
			if typeof(x) != TYPE_DICTIONARY:
				x = {}
			out.append({"cle": Cerveau.cle(idl, a), "id": idl, "il_y_a": a, "nom": str(e["nom"]), "parent": str(x.get("parent", "")),
				"ancetres": (x.get("ancetres", []) as Array).map(func(z): return str(z.get("id", ""))),
				"refuge": str(t.get("plan", {}).get("comportement", {}).get("refuge", "")), "activite": str(e["activite"]), "masse": float(e["masse"])})
	var f := FileAccess.open(fichier, FileAccess.WRITE)
	f.store_string(JSON.stringify(out, " "))
	f.close()
	print("Les proies du monde test : %d, sur %d époques → %s" % [out.size(), eps.size(), fichier])
