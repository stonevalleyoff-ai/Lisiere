extends Node
# Lisière — L'ÉVOLUTION EN DIRECT, dans le monde test du tireur (scripts/evolution.gd)
# Un essai : deux traits de chaque population glissent d'une nuit à l'autre, sous ce que la partie leur fait — la méfiance
# (de quelle distance une bête fuit) et la taille (sa longueur, donc sa masse, ce qu'elle encaisse et ce qu'elle donne).
# Rien n'est noté par une formule pour la chasse : ce sont les bêtes qui meurent vraiment qui décident.
#   - Chaque bête qui naît dans le lieu tire son audace et sa taille autour de la moyenne de sa population (individu) ;
#   - celles que la veilleuse tue ou prend, celles que le ciel foudroie, sont rayées (morte) ;
#   - à l'aube, on compare les survivantes à toutes celles de la journée : c'est l'écart de sélection. La population en
#     transmet une part (HERITABILITE), et la moyenne se déplace : la génération qui vient naît autour de la nouvelle moyenne.
#     C'est l'équation de l'éleveur (réponse = héritabilité × écart de sélection).
# Qui tue les bêtes qui se laissent approcher rend la population craintive ; qui prend les plus grosses la fait rapetisser.
# Le temps qu'il fait trie aussi, mais par une règle posée ici, pas par ce qui se voit : une nuit froide emporte surtout les
# petites (un petit corps perd sa chaleur plus vite), un jour brûlant surtout les grosses.
# Ce que l'essai force : une nuit y vaut GENERATIONS générations. Au rythme du réel, on ne verrait rien en une partie.
# Seulement dans le monde test (scripts/principal.gd, monde_test) : les lignées d'Orvane ont leur mémoire, tenue par Orvane.

const Bestiaire := preload("res://scripts/bestiaire.gd")
const Donnees := preload("res://scripts/donnees.gd")

const GENERATIONS := 3.0      # ce qu'une nuit vaut de générations : l'accélérateur de l'essai
const HERITABILITE := 0.5     # la part de l'écart de sélection que la génération suivante garde
const DILUTION := 4.0         # les bêtes du coin qu'on n'a pas vues : elles diluent l'écart (n / (n + DILUTION))
const PAS_AUDACE := 0.7       # ce qu'un écart-type d'audace change à la méfiance d'une bête (le pas du kit : Orvane.individu)
const MEFIANCE_0 := 0.25      # la méfiance d'une population que personne n'a encore chassée
const SD_TAILLE := 0.06       # l'écart-type de la taille dans une population : 6 % en longueur, 18 % environ en masse
const TAILLE_MAX := 0.35      # jusqu'où la taille peut glisser, en logarithme de la longueur (de −30 % à +42 %)
const CRAN := 0.04            # une bête se dessine à la taille du cran le plus proche (4 %) : un dessin par cran, pas par bête
const AIR_FROID := 0.36       # sous cet air, la nuit commence à trier (scripts/climat.gd, air : 0,5 est doux)
const AIR_GLACE := 0.2        # … et à celui-ci, elle trie tant qu'elle peut
const AIR_CHAUD := 0.66       # au-dessus de cet air, le jour commence à trier (une canicule monte à 0,8 ou 0,9)
const AIR_FOUR := 0.82
const MORTS_DU_TEMPS := 0.35  # la part d'une population qu'emporte la pire nuit (ou le pire jour), pour une bête de taille moyenne
const ROLES := ["proie", "rodeur", "chasseur"]

var jeu
# lignée → { nom, masse0, largeur0, logit0, logit (la méfiance moyenne, en logit), taille (le logarithme de la longueur, 0 au
# premier soir), cohorte: [{ ecart, z, morte }], suite: [{ nuit, mefiance, taille, vues, chasse, temps }] }
var lignees := {}
var nuit := 0
var _r := RandomNumberGenerator.new()
var _air_min := 1.0
var _air_max := 0.0
var _air_vu := false


static func _logit(x: float) -> float:
	var p := clampf(x, 0.001, 0.999)
	return log(p / (1.0 - p))


static func _de_logit(l: float) -> float:
	return 1.0 / (1.0 + exp(-l))


# une partie commence : chaque lignée du lieu, telle qu'elle est ce soir-là
func commencer(faune: Dictionary) -> void:
	lignees = {}
	nuit = 0
	_r.randomize()
	_oublier_le_temps()
	for k in ["proies_jour", "proies_nuit", "rodeurs", "chasseurs_nuit"]:
		for e in faune.get(k, []):
			var id := str(e.get("id", ""))
			if id == "" or lignees.has(id):
				continue
			var plan: Dictionary = e.get("lignee", {}).get("plan", {})
			var masse := maxf(float(e.get("masse", 1.0)), 0.01)
			var largeur := float(e["largeur"]) if e.has("largeur") else Bestiaire.largeur_de(masse, Bestiaire.est_chasseur(plan))
			lignees[id] = {"nom": Donnees.nom_court(e.get("lignee", {})), "masse0": masse, "largeur0": largeur,
				"logit0": _logit(MEFIANCE_0), "logit": _logit(MEFIANCE_0), "taille": 0.0, "cohorte": [], "suite": []}


# une bête va naître : ce qu'elle a d'elle (son audace, sa taille), tiré autour de la moyenne de sa population. Rend l'entrée
# que lit scripts/bete.gd (preparer), avec sa masse, sa largeur, son écart d'audace et la méfiance de sa population ; et son
# rang dans la cohorte de la journée (« evo »). Une lignée qu'on ne suit pas, un rôle qui n'évolue pas : l'entrée telle quelle
func individu(e: Dictionary, role: String) -> Dictionary:
	var id := str(e.get("id", ""))
	if not lignees.has(id) or not ROLES.has(role):
		return e
	var l: Dictionary = lignees[id]
	var ecart := clampf(_r.randfn(0.0, 1.0), -2.5, 2.5)
	var z := clampf(_r.randfn(0.0, 1.0), -2.5, 2.5)
	var t: float = float(l["taille"]) + SD_TAILLE * z
	var o := e.duplicate()
	o["masse"] = float(l["masse0"]) * exp(3.0 * t)
	o["largeur"] = float(l["largeur0"]) * exp(CRAN * roundf(t / CRAN))
	o["ecart"] = ecart
	var m: Dictionary = (e.get("memoire", {}) as Dictionary).duplicate()
	m["mefiance"] = _de_logit(float(l["logit"]))
	o["memoire"] = m
	o["evo"] = [id, (l["cohorte"] as Array).size(), nuit, ecart, z]
	l["cohorte"].append({"ecart": ecart, "z": z, "morte": ""})
	return o


# elle est née : on retient où la retrouver dans sa cohorte, et ce qu'elle a d'elle
func inscrire(b, e: Dictionary) -> void:
	if e.has("evo"):
		b.set_meta("evo", e["evo"])


# elle est morte : "chasse" (la lance, le filet), "ciel" (la foudre, l'incendie)
func morte(b, cause: String) -> void:
	if b == null or not b.has_meta("evo"):
		return
	var m: Array = b.get_meta("evo")
	# (une bête née avant l'aube d'hier n'est plus de la cohorte d'aujourd'hui)
	if int(m[2]) != nuit or not lignees.has(m[0]):
		return
	var c: Array = lignees[m[0]]["cohorte"]
	if int(m[1]) < c.size() and str(c[int(m[1])]["morte"]) == "":
		c[int(m[1])]["morte"] = cause


# le temps qu'il fait, suivi d'une aube à l'autre : l'air le plus froid, le plus chaud
func noter_air(air: float) -> void:
	_air_vu = true
	_air_min = minf(_air_min, air)
	_air_max = maxf(_air_max, air)


func _oublier_le_temps() -> void:
	_air_min = 1.0
	_air_max = 0.0
	_air_vu = false


# (l'air est celui d'où se tient la veilleuse : sous terre, sous un toit, ce n'est pas celui que les bêtes endurent dehors)
func _process(_delta: float) -> void:
	if jeu == null or not bool(jeu.get("en_partie")) or jeu.get("climat") == null:
		return
	if float(jeu.get("sous_terre")) < 0.02 and float(jeu.climat.get("toit")) < 0.02:
		noter_air(float(jeu.climat.air))


# l'aube : chaque population passe à la génération suivante. Rend ce qu'il y a à en dire (au plus deux lignes)
func aube() -> Array:
	var froid := clampf((AIR_FROID - _air_min) / (AIR_FROID - AIR_GLACE), 0.0, 1.0) if _air_vu else 0.0
	var chaud := clampf((_air_max - AIR_CHAUD) / (AIR_FOUR - AIR_CHAUD), 0.0, 1.0) if _air_vu else 0.0
	var dits := []
	for id in lignees:
		var l: Dictionary = lignees[id]
		var c: Array = l["cohorte"]
		var n := c.size()
		var chasse := 0
		var temps := 0
		# (le temps trie parmi celles qui ont échappé au reste : la nuit froide emporte surtout les petites, le jour brûlant les grosses)
		for x in c:
			if str(x["morte"]) != "":
				chasse += 1 if str(x["morte"]) == "chasse" else 0
				continue
			var z := float(x["z"])
			var p := MORTS_DU_TEMPS * 2.0 * (froid / (1.0 + exp(1.6 * z)) + chaud / (1.0 + exp(-1.6 * z)))
			if p > 0.0 and _r.randf() < p:
				x["morte"] = "froid" if froid >= chaud else "chaud"
				temps += 1
		var vivantes: Array = c.filter(func(x): return str(x["morte"]) == "")
		var s_logit := 0.0
		var s_taille := 0.0
		if n > 0 and vivantes.size() > 0 and vivantes.size() < n:
			var moy := func(a: Array, cle: String) -> float:
				var s := 0.0
				for x in a:
					s += float(x[cle])
				return s / float(a.size())
			var dilue := float(n) / (float(n) + DILUTION)
			# (une bête hardie est moins méfiante : sa méfiance, en logit, est celle de sa population moins PAS_AUDACE × son audace)
			s_logit = -PAS_AUDACE * (moy.call(vivantes, "ecart") - moy.call(c, "ecart")) * dilue
			s_taille = SD_TAILLE * (moy.call(vivantes, "z") - moy.call(c, "z")) * dilue
		var avant_m := _de_logit(float(l["logit"]))
		var avant_t := float(l["taille"])
		l["logit"] = clampf(float(l["logit"]) + HERITABILITE * GENERATIONS * s_logit, _logit(0.02), _logit(0.98))
		l["taille"] = clampf(avant_t + HERITABILITE * GENERATIONS * s_taille, -TAILLE_MAX, TAILLE_MAX)
		l["suite"].append({"nuit": nuit + 1, "mefiance": _de_logit(float(l["logit"])), "taille": float(l["taille"]), "vues": n, "chasse": chasse, "temps": temps})
		l["cohorte"] = []
		var dm := _de_logit(float(l["logit"])) - avant_m
		var dt := float(l["taille"]) - avant_t
		if chasse + temps > 0 and (absf(dm) >= 0.01 or absf(dt) >= 0.004):
			dits.append([absf(dm) / 0.05 + absf(dt) / 0.02, _dire_aube(str(l["nom"]), dm, dt, chasse, temps, froid >= chaud)])
	nuit += 1
	_oublier_le_temps()
	_garder_les_vivantes()
	dits.sort_custom(func(a, b): return float(a[0]) > float(b[0]))
	return dits.slice(0, 2).map(func(x): return x[1])


# celles qui ont passé la nuit sont encore là demain : elles comptent dans la journée qui commence
func _garder_les_vivantes() -> void:
	if jeu == null or not is_inside_tree():
		return
	for b in get_tree().get_nodes_in_group("betes"):
		if not is_instance_valid(b) or not b.has_meta("evo"):
			continue
		var m: Array = b.get_meta("evo")
		if not lignees.has(m[0]):
			continue
		var c: Array = lignees[m[0]]["cohorte"]
		b.set_meta("evo", [m[0], c.size(), nuit, m[3], m[4]])
		c.append({"ecart": float(m[3]), "z": float(m[4]), "morte": ""})


# ce que l'aube dit d'une population : ce qui a le plus bougé, et qui est mort. Ce n'est que ce qui s'est passé : « celles que
# tu as prises étaient plus hardies » ne dit pas qu'elle les a choisies — sur deux ou trois bêtes, le hasard en fait autant
func _dire_aube(nom: String, dm: float, dt: float, chasse: int, temps: int, par_le_froid: bool) -> String:
	var taille_d_abord := absf(dt) / 0.02 > absf(dm) / 0.05
	if chasse == 0 or (temps > chasse and taille_d_abord):
		if par_le_froid:
			return "%s : la nuit froide a pris surtout les plus %s. Celles qui naissent seront plus %s." % [nom, "petites" if dt > 0.0 else "grosses", "grosses" if dt > 0.0 else "petites"]
		return "%s : la chaleur a pris surtout les plus %s. Celles qui naissent seront plus %s." % [nom, "grosses" if dt < 0.0 else "petites", "petites" if dt < 0.0 else "grosses"]
	var une := chasse == 1
	if taille_d_abord:
		return "%s : celle%s que tu as prise%s étai%s plus %s que les autres. Celles qui naissent seront plus %s." % [nom, "" if une else "s", "" if une else "s", "t" if une else "ent",
			("grosse" if dt < 0.0 else "petite") + ("" if une else "s"), "petites" if dt < 0.0 else "grosses"]
	return "%s : celle%s que tu as prise%s étai%s plus %s que les autres. Celles qui naissent %s." % [nom, "" if une else "s", "" if une else "s", "t" if une else "ent",
		("hardie" if dm > 0.0 else "craintive") + ("" if une else "s"), "fuiront de plus loin" if dm > 0.0 else "se laisseront mieux approcher"]


# où en est une population, depuis le premier soir ({} : on ne la suit pas) : sa méfiance, sa taille, et ce que cela change
# (fuite : la distance d'où elle fuit qui marche vers elle — scripts/bete.gd, _distance_fuite ; longueur, masse)
func etat(id: String) -> Dictionary:
	if not lignees.has(id):
		return {}
	var l: Dictionary = lignees[id]
	var m := _de_logit(float(l["logit"]))
	return {"mefiance": m, "taille": float(l["taille"]), "fuite": pow(1.8, m - _de_logit(float(l["logit0"]))), "longueur": exp(float(l["taille"])),
		"masse": exp(3.0 * float(l["taille"])), "nuits": nuit, "suite": l["suite"]}


# ce que le carnet en dit, sous la bête ("" : rien n'a bougé qui vaille d'être dit)
func dire(id: String) -> String:
	var e := etat(id)
	if e.is_empty():
		return ""
	var mots := []
	var f := roundi((float(e["fuite"]) - 1.0) * 100.0)
	if absi(f) >= 3:
		mots.append("fuit de %d %% plus %s" % [absi(f), "loin" if f > 0 else "près"])
	var g := roundi((float(e["longueur"]) - 1.0) * 100.0)
	if absi(g) >= 2:
		mots.append("%d %% plus %s" % [absi(g), "grande" if g > 0 else "petite"])
	return " · ".join(PackedStringArray(mots))
