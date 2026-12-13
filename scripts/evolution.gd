extends Node
# Lisière — L'ÉVOLUTION EN DIRECT, dans le monde test du tireur (scripts/evolution.gd)
# Un essai : huit traits de chaque population glissent d'une aube à l'autre, sous ce que la partie leur fait (TRAITS) — sa
# méfiance, sa taille, sa vitesse à la course, son flair, son cuir (ce qu'elle encaisse), sa morsure, sa peur du feu, son calme
# (ce qui fait une monture : elle tient dans le noir, elle ne se cabre pas pour un rien).
#   - Chaque bête qui naît tire chacun de ses traits autour de la moyenne de sa population (individu), et les porte (inscrire) :
#     elle court, sent, encaisse, mord à sa façon ;
#   - celles que la veilleuse tue ou prend, celles que le ciel foudroie, celles que la Noire emporte sont rayées (morte) ;
#   - à l'aube, on compare les survivantes à toutes celles de la journée, trait par trait : c'est l'écart de sélection. La
#     population en transmet une part (HERITABILITE), et sa moyenne se déplace : la génération qui vient naît autour.
#     C'est l'équation de l'éleveur (réponse = héritabilité × écart de sélection) ;
#   - les bêtes qu'elle a apprivoisées, encore à elle à l'aube, comptent plusieurs fois (TROUPEAU) : nourries, gardées du noir,
#     elles laissent plus de petits que les autres. Celle qui garde les calmes et laisse filer les nerveuses fait, de nuit en
#     nuit, une population plus calme : c'est ainsi qu'on a fait les bêtes de selle.
# Rien n'est noté par une formule pour la chasse ni pour l'élevage : ce sont les bêtes qui meurent, celles qui restent, qui
# décident. Trois règles sont posées, elles, et dites comme telles :
#   - le temps trie la taille : une nuit froide emporte surtout les petites (un petit corps perd sa chaleur plus vite), un jour
#     brûlant surtout les grosses ;
#   - les bêtes se chassent entre elles, loin d'elle (entre_elles) : chaque nuit, les chasseurs du lieu prennent une part des
#     proies (PRISES) — surtout celles qui courent moins vite qu'eux, les sentent venir de moins loin, encaissent mal leur
#     morsure ; et la faim emporte une part des chasseurs (FAIM) — surtout ceux qui courent moins vite que les proies, les
#     sentent de moins loin, mordent trop faiblement pour leur cuir. C'est une course : ce que gagne un camp presse l'autre.
#     Ce qu'elle fait y pèse : les chasseurs qu'elle tue ne chassent plus (les proies respirent, et reperdent ce qui ne leur
#     sert plus), les proies qu'elle prend manquent aux chasseurs (la faim trie plus fort) ;
#   - tout écart coûte (COUT) : le tireur a placé chaque lignée où sa niche la veut, et une population que rien ne pousse y
#     revient, lentement. Ce qui ne sert plus se perd. Et le cuir pèse (CUIR_PESE) : qui encaisse mieux court moins vite.
# Ce que l'essai force : une nuit y vaut GENERATIONS générations. Au rythme du réel, on ne verrait rien en une partie.
# Seulement dans le monde test (scripts/principal.gd, monde_test) : les lignées d'Orvane ont leur mémoire, tenue par Orvane.

const Bestiaire := preload("res://scripts/bestiaire.gd")
const Donnees := preload("res://scripts/donnees.gd")

const GENERATIONS := 3.0      # ce qu'une nuit vaut de générations : l'accélérateur de l'essai
const HERITABILITE := 0.5     # la part de l'écart de sélection que la génération suivante garde
const DILUTION := 4.0         # les bêtes du coin qu'elle n'a pas vues : elles diluent ce que fait sa main (n / (n + DILUTION))
# (ce que le temps, les dents et la faim trient chaque nuit : celles qu'elle a vues, et assez d'autres du coin pour faire ce
# nombre — une population qu'elle n'a pas croisée vit sa nuit quand même)
const PEUPLE := 24
const PRISES := 0.25          # la part d'une population de proies que les chasseurs du lieu prennent en une nuit, à forces égales
const FAIM := 0.25            # la part d'une population de chasseurs que la faim emporte en une nuit, à forces égales
const SEUIL_DIT := 0.16       # ce qu'un trait doit bouger, en écarts-types, pour que l'aube en parle (par sa main)
const SEUIL_MONDE := 0.2      # … et quand c'est le temps qui trie : il parle un peu moins
const PAS_CAMP := 0.04        # ce qu'un camp doit gagner ou perdre (4 %) pour que l'aube le dise : la course des dents se dit par camp
const COUT := 0.02            # ce qu'une population reperd de son écart à chaque génération, si rien ne la pousse
const TROUPEAU := 4.0         # ce que compte, à l'aube, une bête apprivoisée encore à elle : autant de survivantes
const MEFIANCE_0 := 0.25      # la méfiance d'une population que personne n'a encore chassée
const CRAN := 0.04            # une bête se dessine à la taille du cran le plus proche (4 %) : un dessin par cran, pas par bête
const CUIR_PESE := 0.4        # ce que le cuir coûte de vitesse : 10 % de points de vie en plus, 4 % de vitesse en moins
const AIR_FROID := 0.36       # sous cet air, la nuit commence à trier (scripts/climat.gd, air : 0,5 est doux)
const AIR_GLACE := 0.2        # … et à celui-ci, elle trie tant qu'elle peut
const AIR_CHAUD := 0.66       # au-dessus de cet air, le jour commence à trier (une canicule monte à 0,8 ou 0,9)
const AIR_FOUR := 0.82
const MORTS_DU_TEMPS := 0.35  # la part d'une population qu'emporte la pire nuit (ou le pire jour), pour une bête de taille moyenne
const ROLES := ["proie", "rodeur", "chasseur"]

# Les traits. « sd » : l'écart-type d'une bête à l'autre, dans l'unité du trait ; « max » : jusqu'où la moyenne peut glisser ;
# « plus », « moins » : ce qu'on dit d'une bête qui en a plus, ou moins, que les siennes (au singulier, au pluriel) ;
# « dit » : ce que le carnet en dit (%d : le changement, en pour cent ; sans %d, rien à chiffrer).
#   mefiance : en logit de la méfiance du kit (scripts/bete.gd, crainte) — elle fuit de plus loin, lâche prise plus tôt
#   taille   : en logarithme de la longueur — sa masse (au cube), ses points de vie, sa viande, son dessin ; ce qu'il faut
#              pour porter un licol, des sacoches, une selle (scripts/elevage.gd)
#   vitesse  : en logarithme — sa course (bete.vitesse) ; et son allure, sellée
#   flair    : en logarithme — d'où elle sent venir (bete.flair)
#   cuir     : en logarithme — ses points de vie ; il pèse (CUIR_PESE)
#   morsure  : en logarithme — ce que prend sa morsure (scripts/principal.gd, mordre)
#   feu      : de −1 à 1, ajouté à sa peur du feu (bete.peur_feu) — un chasseur qui le craint se tient plus loin du foyer et
#              de la torche ; une monture qui ne le craint pas souffre la torche
#   calme    : en logarithme — apprivoisée, le temps qu'elle tient dans le noir avant de rompre sa longe, et de combien près
#              un chasseur doit venir pour qu'elle se cabre (scripts/elevage.gd)
const TRAITS := [
	{"id": "mefiance", "sd": 0.7, "max": 2.6, "plus": ["craintive", "craintives"], "moins": ["hardie", "hardies"], "dit": ["fuit de %d %% plus loin", "fuit de %d %% plus près"]},
	{"id": "taille", "sd": 0.06, "max": 0.35, "plus": ["grosse", "grosses"], "moins": ["petite", "petites"], "dit": ["%d %% plus grande", "%d %% plus petite"]},
	{"id": "vitesse", "sd": 0.07, "max": 0.35, "plus": ["rapide", "rapides"], "moins": ["lente", "lentes"], "dit": ["court %d %% plus vite", "court %d %% moins vite"]},
	{"id": "flair", "sd": 0.08, "max": 0.35, "plus": ["fine de nez", "fines de nez"], "moins": ["courte de nez", "courtes de nez"], "dit": ["sent de %d %% plus loin", "sent de %d %% moins loin"]},
	{"id": "cuir", "sd": 0.1, "max": 0.45, "plus": ["coriace", "coriaces"], "moins": ["fragile", "fragiles"], "dit": ["encaisse %d %% de plus", "encaisse %d %% de moins"]},
	{"id": "morsure", "sd": 0.1, "max": 0.45, "plus": ["forte de mâchoire", "fortes de mâchoire"], "moins": ["faible de mâchoire", "faibles de mâchoire"], "dit": ["mord %d %% plus fort", "mord %d %% moins fort"]},
	{"id": "feu", "sd": 0.2, "max": 0.9, "plus": ["craintive du feu", "craintives du feu"], "moins": ["à l'aise près du feu", "à l'aise près du feu"], "dit": ["craint plus le feu", "craint moins le feu"]},
	{"id": "calme", "sd": 0.25, "max": 1.0, "plus": ["calme", "calmes"], "moins": ["nerveuse", "nerveuses"], "dit": ["plus calme", "plus nerveuse"]},
]

var jeu
# lignée → { nom, camp ("proie" ou "chasseur"), masse0, largeur0, logit0 (sa méfiance au premier soir, en logit), feu0 (sa peur
# du feu au premier soir), moy: { trait: l'écart de sa moyenne au premier soir }, cohorte: celles qu'elle a vues [{ z: { trait:
# son écart à elle, en écarts-types }, morte, poids }], suite: [{ nuit, moy, vues, chasse, gardees ; monde (celles que le monde a
# triées), temps, dents, faim (ce qu'il en a pris, en espérance) }] }
var lignees := {}
var nuit := 0
var entre_elles := true        # la chasse des bêtes entre elles (l'essai la coupe, pour vérifier le reste une chose à la fois)
var _dit_camp := {}            # camp → { course, flair, cuir, morsure } : où il en était la dernière fois que l'aube en a parlé

# ce que l'aube dit d'un camp : comment il a changé ; et pourquoi, quand il gagne (quand il perd : ce qui ne sert plus se perd)
const CAMPS := {
	"proie": {"nom": "Les proies du lieu", "course": ["courent plus vite", "courent moins vite", "Les chasseurs prennent les lentes."],
		"flair": ["sentent venir de plus loin", "sentent venir de moins loin", "Les chasseurs prennent celles qui ne les sentent pas venir."],
		"cuir": ["encaissent mieux", "encaissent moins bien", "Les chasseurs prennent les fragiles."]},
	"chasseur": {"nom": "Les chasseurs du lieu", "course": ["courent plus vite", "courent moins vite", "La faim prend les lents."],
		"flair": ["sentent de plus loin", "sentent de moins loin", "La faim prend ceux qui sentent mal."],
		"morsure": ["mordent plus fort", "mordent moins fort", "La faim prend les faibles de mâchoire."]},
}
var _r := RandomNumberGenerator.new()
var _air_min := 1.0
var _air_max := 0.0
var _air_vu := false


static func _logit(x: float) -> float:
	var p := clampf(x, 0.001, 0.999)
	return log(p / (1.0 - p))


static func _de_logit(l: float) -> float:
	return 1.0 / (1.0 + exp(-l))


static func trait_de(id: String) -> Dictionary:
	for t in TRAITS:
		if str(t["id"]) == id:
			return t
	return {}


# une partie commence : chaque lignée du lieu, telle qu'elle est ce soir-là
func commencer(faune: Dictionary) -> void:
	lignees = {}
	nuit = 0
	_dit_camp = {}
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
			var moy := {}
			for t in TRAITS:
				moy[t["id"]] = 0.0
			var m0: Dictionary = e.get("memoire", {})
			lignees[id] = {"nom": Donnees.nom_court(e.get("lignee", {})), "camp": "proie" if k.begins_with("proies") else "chasseur", "masse0": masse, "largeur0": largeur, "logit0": _logit(MEFIANCE_0),
				"feu0": clampf((float(m0.get("neophobie", 0.5)) - 0.5) * 2.0, -1.0, 1.0), "moy": moy, "cohorte": [], "suite": []}


# ce qu'une bête vaut, trait par trait : la moyenne de sa population, plus ce qu'elle a d'elle
func _valeurs(l: Dictionary, z: Dictionary) -> Dictionary:
	var v := {}
	for t in TRAITS:
		v[t["id"]] = float(l["moy"][t["id"]]) + float(t["sd"]) * float(z.get(t["id"], 0.0))
	return v


# ce que ces valeurs font d'une bête (pour elle, ou pour la moyenne de sa population : z vide) :
#   masse, largeur ; mefiance (de 0 à 1) ; vitesse, flair, pv, morsure (des facteurs) ; feu (sa peur du feu, de −1 à 1) ;
#   noir (le temps qu'elle tient dans le noir, un facteur), effroi (la distance où un chasseur la fait se cabrer, un facteur)
func _corps(l: Dictionary, v: Dictionary) -> Dictionary:
	var taille := float(v["taille"])
	return {"masse": float(l["masse0"]) * exp(3.0 * taille), "largeur": float(l["largeur0"]) * exp(CRAN * roundf(taille / CRAN)),
		"mefiance": _de_logit(float(l["logit0"]) + float(v["mefiance"])), "vitesse": exp(float(v["vitesse"]) - CUIR_PESE * float(v["cuir"])),
		"flair": exp(float(v["flair"])), "pv": exp(float(v["cuir"])), "morsure": exp(float(v["morsure"])),
		"feu": clampf(float(l["feu0"]) + float(v["feu"]), -1.0, 1.0), "noir": exp(float(v["calme"])), "effroi": exp(-0.6 * float(v["calme"]))}


# une bête va naître : ce qu'elle a d'elle, tiré autour de la moyenne de sa population. Rend l'entrée que lit scripts/bete.gd
# (preparer), avec sa masse, sa largeur, son écart d'audace et la méfiance de sa population ; et, sous « evo », ce qu'il faut
# pour la retrouver dans la cohorte de la journée et lui donner le reste (inscrire). Une lignée qu'on ne suit pas, un rôle qui
# n'évolue pas : l'entrée telle quelle
func individu(e: Dictionary, role: String) -> Dictionary:
	var id := str(e.get("id", ""))
	if not lignees.has(id) or not ROLES.has(role):
		return e
	var l: Dictionary = lignees[id]
	var z := {}
	for t in TRAITS:
		z[t["id"]] = clampf(_r.randfn(0.0, 1.0), -2.5, 2.5)
	var c := _corps(l, _valeurs(l, z))
	var o := e.duplicate()
	o["masse"] = c["masse"]
	o["largeur"] = c["largeur"]
	# (son audace, pour le kit : une bête hardie est moins méfiante que les siennes — Orvane.individu, au pas de 0,7)
	o["ecart"] = -float(z["mefiance"])
	var m: Dictionary = (e.get("memoire", {}) as Dictionary).duplicate()
	m["mefiance"] = _de_logit(float(l["logit0"]) + float(l["moy"]["mefiance"]))
	o["memoire"] = m
	o["evo"] = {"id": id, "i": (l["cohorte"] as Array).size(), "nuit": nuit, "z": z}
	l["cohorte"].append({"z": z, "morte": "", "poids": 1.0})
	return o


# elle est née (scripts/bete.gd, preparer, vient de la faire) : on retient où la retrouver, et on lui donne ce qu'elle a d'elle
# — sa course, son flair, son cuir, sa morsure, sa peur du feu, son calme
func inscrire(b, e: Dictionary) -> void:
	if not e.has("evo") or not lignees.has(str(e["evo"]["id"])):
		return
	var evo: Dictionary = e["evo"]
	b.set_meta("evo", evo)
	var l: Dictionary = lignees[evo["id"]]
	var c := _corps(l, _valeurs(l, evo["z"]))
	b.vitesse = float(b.vitesse) * float(c["vitesse"])
	b.flair = float(b.flair) * float(c["flair"])
	b.pv_max = float(b.pv_max) * float(c["pv"])
	b.pv = b.pv_max
	# (sa peur du feu à elle ; la première nuit, celle qui s'y est faite ne l'est qu'à moitié, comme le veut scripts/bete.gd)
	var feu := float(c["feu"])
	if feu < 0.0 and jeu != null and "nuits" in jeu and int(jeu.nuits) == 0:
		feu *= 0.5
	b.peur_feu = feu
	# (et ce qu'en lit scripts/bete.gd, faite_au_feu : sa mémoire à elle, pas celle de l'entrée du lieu)
	var m: Dictionary = (b.memoire as Dictionary).duplicate()
	m["neophobie"] = 0.5 + 0.5 * float(c["feu"])
	b.memoire = m
	b.set_meta("morsure", c["morsure"])
	b.set_meta("allure", c["vitesse"])
	b.set_meta("noir", c["noir"])
	b.set_meta("effroi", c["effroi"])


# elle est morte : "chasse" (la lance, le filet), "ciel" (la foudre, l'incendie), "noire" (la Noire l'a prise à son piquet)
func morte(b, cause: String) -> void:
	if b == null or not b.has_meta("evo"):
		return
	var m: Dictionary = b.get_meta("evo")
	# (une bête née avant l'aube d'hier n'est plus de la cohorte d'aujourd'hui)
	if int(m["nuit"]) != nuit or not lignees.has(m["id"]):
		return
	var c: Array = lignees[m["id"]]["cohorte"]
	if int(m["i"]) < c.size() and str(c[int(m["i"])]["morte"]) == "":
		c[int(m["i"])]["morte"] = cause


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


# ses bêtes apprivoisées, encore à elle : chacune compte TROUPEAU fois parmi les survivantes de sa population
func _peser_le_troupeau() -> void:
	if jeu == null or jeu.get("elevage") == null:
		return
	for b in jeu.elevage.betes:
		if not is_instance_valid(b) or not b.has_meta("evo") or float(b.pv) <= 0.0:
			continue
		var m: Dictionary = b.get_meta("evo")
		if int(m["nuit"]) != nuit or not lignees.has(m["id"]):
			continue
		var c: Array = lignees[m["id"]]["cohorte"]
		if int(m["i"]) < c.size() and str(c[int(m["i"])]["morte"]) == "":
			c[int(m["i"])]["poids"] = TROUPEAU


# ce que vaut un camp ("proie", "chasseur"), en moyenne de ses populations, depuis le premier soir : sa course (cuir
# compris), son flair, son cuir, sa morsure, en logarithme
func camp(nom: String) -> Dictionary:
	var v := {"course": 0.0, "flair": 0.0, "cuir": 0.0, "morsure": 0.0}
	var n := 0
	for id in lignees:
		var l: Dictionary = lignees[id]
		if str(l["camp"]) != nom:
			continue
		n += 1
		v["course"] += float(l["moy"]["vitesse"]) - CUIR_PESE * float(l["moy"]["cuir"])
		for k in ["flair", "cuir", "morsure"]:
			v[k] += float(l["moy"][k])
	for k in v:
		v[k] /= maxf(1.0, float(n))
	return v


# ce que les chasseurs du lieu prennent d'une proie comme celle-ci (une chance, de 0 à 1) : elle leur échappe si elle court
# plus vite qu'eux, si elle les sent venir de plus loin ; prise, elle en réchappe si son cuir vaut leur morsure
func _prise(v: Dictionary, chasseurs: Dictionary, pression: float) -> float:
	var echappe := 0.6 * (float(v["vitesse"]) - CUIR_PESE * float(v["cuir"]) - float(chasseurs["course"])) / float(trait_de("vitesse")["sd"]) \
		+ 0.4 * (float(v["flair"]) - float(chasseurs["flair"])) / float(trait_de("flair")["sd"])
	var encaisse := (float(v["cuir"]) - float(chasseurs["morsure"])) / float(trait_de("cuir")["sd"])
	return clampf(PRISES * pression * 4.0 / ((1.0 + exp(1.2 * echappe)) * (1.0 + exp(0.8 * encaisse))), 0.0, 0.9)


# ce que la faim prend d'un chasseur comme celui-ci : il mange s'il court plus vite que les proies, s'il les sent de plus
# loin, si sa morsure vaut leur cuir
func _disette(v: Dictionary, proies: Dictionary, manque: float) -> float:
	var mange := 0.45 * (float(v["vitesse"]) - CUIR_PESE * float(v["cuir"]) - float(proies["course"])) / float(trait_de("vitesse")["sd"]) \
		+ 0.25 * (float(v["flair"]) - float(proies["flair"])) / float(trait_de("flair")["sd"]) \
		+ 0.3 * (float(v["morsure"]) - float(proies["cuir"])) / float(trait_de("morsure")["sd"])
	return clampf(FAIM * (1.0 + manque) * 2.0 / (1.0 + exp(1.2 * mange)), 0.0, 0.9)


# l'aube : chaque population passe à la génération suivante. Rend ce qu'il y a à en dire (au plus deux lignes).
# Deux tris s'ajoutent, trait par trait :
#   - ce que fait sa main, sur celles qu'elle a vues : les survivantes (ses bêtes comptent TROUPEAU fois) auprès de toutes ;
#   - ce que fait le monde, sur celles-là et d'autres du coin (PEUPLE) : chacune y pèse sa chance de passer la nuit — le
#     temps, puis les dents ou la faim. Une chance, pas un tirage : sur vingt bêtes, un tirage ferait plus de bruit que de tri
func aube() -> Array:
	var froid := clampf((AIR_FROID - _air_min) / (AIR_FROID - AIR_GLACE), 0.0, 1.0) if _air_vu else 0.0
	var chaud := clampf((_air_max - AIR_CHAUD) / (AIR_FOUR - AIR_CHAUD), 0.0, 1.0) if _air_vu else 0.0
	_peser_le_troupeau()
	# (les deux camps, tels qu'ils étaient cette nuit ; et ce qu'elle leur a fait : les chasseurs qu'elle a tués ne chassent
	# plus, les proies qu'elle a prises manquent aux chasseurs)
	var chasseurs := camp("chasseur")
	var proies := camp("proie")
	var vus := {"proie": 0, "chasseur": 0}
	var pris := {"proie": 0, "chasseur": 0}
	for id in lignees:
		for x in lignees[id]["cohorte"]:
			vus[lignees[id]["camp"]] += 1
			pris[lignees[id]["camp"]] += 1 if str(x["morte"]) == "chasse" else 0
	var pression := 1.0 - float(pris["chasseur"]) / float(vus["chasseur"]) if int(vus["chasseur"]) > 0 else 1.0
	var manque := float(pris["proie"]) / float(vus["proie"]) if int(vus["proie"]) > 0 else 0.0
	var rendu := pow(1.0 - COUT, GENERATIONS)
	var dits := []
	for id in lignees:
		var l: Dictionary = lignees[id]
		var c: Array = l["cohorte"]
		var vues := c.size()
		# sa main : celles qu'elle a tuées ou prises (et la foudre, la Noire) ; ses bêtes, encore à elle
		var morts := {}
		var gardees := 0
		var vivantes := []
		var poids := 0.0
		for x in c:
			if str(x["morte"]) != "":
				morts[x["morte"]] = int(morts.get(x["morte"], 0)) + 1
				continue
			vivantes.append(x)
			poids += float(x["poids"])
			gardees += 1 if float(x["poids"]) > 1.0 else 0
		# le monde : celles qui restent (pas ses bêtes : au feu, à l'abri, ni le temps ni les dents ne les trient), et d'autres du coin
		var monde: Array = vivantes.filter(func(x): return float(x["poids"]) <= 1.0)
		for i in maxi(0, PEUPLE - monde.size()):
			var z := {}
			for t in TRAITS:
				z[t["id"]] = clampf(_r.randfn(0.0, 1.0), -2.5, 2.5)
			monde.append({"z": z})
		var du_temps := 0.0
		var des_dents := 0.0
		var p_temps := 0.0
		var p_dents := 0.0
		for x in monde:
			# (le temps : la nuit froide emporte surtout les petites, le jour brûlant les grosses)
			var zt := float(x["z"]["taille"])
			var p := clampf(MORTS_DU_TEMPS * 2.0 * (froid / (1.0 + exp(1.6 * zt)) + chaud / (1.0 + exp(-1.6 * zt))), 0.0, 0.9)
			# (les dents des chasseurs du lieu, pour une proie ; la faim, pour un chasseur)
			var q := 0.0
			if entre_elles:
				var v := _valeurs(l, x["z"])
				q = _prise(v, chasseurs, pression) if str(l["camp"]) == "proie" else _disette(v, proies, manque)
			x["t"] = 1.0 - p
			x["d"] = 1.0 - q
			du_temps += p
			des_dents += (1.0 - p) * q
			p_temps += 1.0 - p
			p_dents += (1.0 - p) * (1.0 - q)
		var de_sa_main := ""
		var de_sa_main_n := 0.0
		var du_temps_n := 0.0
		for t in TRAITS:
			var k := str(t["id"])
			# (sa main, en écarts-types)
			var s_elle := 0.0
			if vues > 0 and poids > 0.0 and (vivantes.size() < vues or gardees > 0):
				var m_v := 0.0
				for x in vivantes:
					m_v += float(x["z"][k]) * float(x["poids"])
				var m_t := 0.0
				for x in c:
					m_t += float(x["z"][k])
				s_elle = (m_v / poids - m_t / float(vues)) * float(vues) / (float(vues) + DILUTION)
			# (le monde : le temps, puis les dents ou la faim)
			var s_temps := 0.0
			var s_dents := 0.0
			if froid + chaud > 0.0 or entre_elles:
				var m0 := 0.0
				var m1 := 0.0
				var m2 := 0.0
				for x in monde:
					var zk := float(x["z"][k])
					m0 += zk
					m1 += zk * float(x["t"])
					m2 += zk * float(x["t"]) * float(x["d"])
				m0 /= float(monde.size())
				m1 = m1 / p_temps if p_temps > 0.0 else m0
				m2 = m2 / p_dents if p_dents > 0.0 else m1
				s_temps = m1 - m0
				s_dents = m2 - m1
			# (la réponse à la sélection ; puis ce que coûte l'écart : elle en reperd un peu à chaque génération)
			var v_ := (float(l["moy"][k]) + HERITABILITE * GENERATIONS * float(t["sd"]) * (s_elle + s_temps + s_dents)) * rendu
			l["moy"][k] = clampf(v_, -float(t["max"]), float(t["max"]))
			if absf(s_elle) > absf(de_sa_main_n):
				de_sa_main_n = s_elle
				de_sa_main = k
			if k == "taille":
				du_temps_n = s_temps
		l["suite"].append({"nuit": nuit + 1, "moy": (l["moy"] as Dictionary).duplicate(), "vues": vues, "chasse": int(morts.get("chasse", 0)), "gardees": gardees, "monde": monde.size(),
			"temps": roundi(du_temps), "dents": roundi(des_dents) if str(l["camp"]) == "proie" else 0, "faim": roundi(des_dents) if str(l["camp"]) != "proie" else 0})
		l["cohorte"] = []
		# ce qu'on en dit. Par sa main : le trait que ses prises, ou ses bêtes, ont le plus déplacé, et par quoi
		de_sa_main_n *= HERITABILITE * GENERATIONS
		if de_sa_main != "" and absf(de_sa_main_n) >= SEUIL_DIT:
			var m_t := 0.0
			for x in c:
				m_t += float(x["z"][de_sa_main])
			m_t /= float(vues)
			var pousse := {}
			for x in c:
				var d := float(x["z"][de_sa_main]) - m_t
				if str(x["morte"]) != "":
					pousse[x["morte"]] = float(pousse.get(x["morte"], 0.0)) - d
				elif float(x["poids"]) > 1.0:
					pousse["gardees"] = float(pousse.get("gardees", 0.0)) + (float(x["poids"]) - 1.0) * d
			var cause := ""
			var mieux := 0.0
			for k in pousse:
				if float(pousse[k]) * signf(de_sa_main_n) > mieux:
					mieux = float(pousse[k]) * signf(de_sa_main_n)
					cause = k
			var ligne := _dire_aube(str(l["nom"]), de_sa_main, de_sa_main_n > 0.0, cause, gardees if cause == "gardees" else int(morts.get(cause, 0)), froid >= chaud)
			if ligne != "":
				dits.append([absf(de_sa_main_n) + 10.0, ligne])
		# Par le temps : la taille, d'une population qu'elle a croisée ce jour-là. (Les dents et la faim trient un peu chaque
		# nuit, partout : on le dit par camp, plus bas)
		du_temps_n *= HERITABILITE * GENERATIONS
		if vues > 0 and absf(du_temps_n) >= SEUIL_MONDE:
			dits.append([absf(du_temps_n), _dire_aube(str(l["nom"]), "taille", du_temps_n > 0.0, "temps", roundi(du_temps), froid >= chaud)])
	nuit += 1
	_oublier_le_temps()
	_garder_les_vivantes()
	dits.sort_custom(func(a, b): return float(a[0]) > float(b[0]))
	var lignes: Array = dits.slice(0, 2).map(func(x): return x[1])
	# (la course des dents : ce qu'un camp a gagné, ou reperdu, depuis la dernière fois qu'on en a parlé — une ligne au plus)
	var du_camp := _dire_les_camps()
	if du_camp != "":
		lignes = lignes.slice(0, 1) + [du_camp]
	return lignes


# ce que les deux camps sont devenus : le trait qui a le plus changé depuis qu'on en a parlé, s'il a changé d'un pas (PAS_CAMP)
func _dire_les_camps() -> String:
	var mieux := 0.0
	var dit := ""
	var ou := []
	for nom in CAMPS:
		var v := camp(nom)
		if not _dit_camp.has(nom):
			_dit_camp[nom] = {"course": 0.0, "flair": 0.0, "cuir": 0.0, "morsure": 0.0}
		for k in CAMPS[nom]:
			if k == "nom":
				continue
			var d := float(v[k]) - float(_dit_camp[nom][k])
			if absf(d) >= PAS_CAMP and absf(d) > mieux:
				mieux = absf(d)
				ou = [nom, k, float(v[k])]
				var mots: Array = CAMPS[nom][k]
				dit = "%s %s : %+d %% depuis le premier soir. %s" % [str(CAMPS[nom]["nom"]), str(mots[0 if d > 0.0 else 1]), roundi((exp(float(v[k])) - 1.0) * 100.0),
					str(mots[2]) if d > 0.0 else "Ce qui ne sert plus se perd."]
	if dit != "":
		_dit_camp[ou[0]][ou[1]] = ou[2]
	return dit


# celles qui ont passé la nuit sont encore là demain : elles comptent dans la journée qui commence
func _garder_les_vivantes() -> void:
	if jeu == null or not is_inside_tree():
		return
	for b in get_tree().get_nodes_in_group("betes"):
		if not is_instance_valid(b) or not b.has_meta("evo"):
			continue
		var m: Dictionary = b.get_meta("evo")
		if not lignees.has(m["id"]):
			continue
		var c: Array = lignees[m["id"]]["cohorte"]
		b.set_meta("evo", {"id": m["id"], "i": c.size(), "nuit": nuit, "z": m["z"]})
		c.append({"z": m["z"], "morte": "", "poids": 1.0})


# ce que l'aube dit d'une population : le trait qui a le plus bougé, et par qui (cause : "chasse", "gardees", "temps", "dents",
# "faim", "noire"). Ce n'est que ce qui s'est passé : « celles que tu as prises étaient plus lentes » ne dit pas qu'elle les a
# choisies — sur deux ou trois bêtes, le hasard en fait autant
func _dire_aube(nom: String, k: String, monte: bool, cause: String, combien: int, par_le_froid: bool) -> String:
	var t := trait_de(k)
	var vers: Array = t["plus"] if monte else t["moins"]
	var contre: Array = t["moins"] if monte else t["plus"]
	var suite := "Celles qui naissent seront plus %s." % str(vers[1])
	var une := combien == 1
	match cause:
		"gardees":
			# (ce qu'elle garde : ses bêtes ressemblent à ce que la population devient)
			return "%s : celle%s que tu gardes %s plus %s que les autres. %s" % [nom, "" if une else "s", "est" if une else "sont", str(vers[0 if une else 1]), suite]
		"chasse":
			return "%s : celle%s que tu as prise%s étai%s plus %s que les autres. %s" % [nom, "" if une else "s", "" if une else "s", "t" if une else "ent", str(contre[0 if une else 1]), suite]
		"temps":
			return "%s : %s a pris surtout les plus %s. %s" % [nom, "la nuit froide" if par_le_froid else "la chaleur", str(contre[1]), suite]
		"dents":
			return "%s : les chasseurs du lieu ont pris surtout les plus %s. %s" % [nom, str(contre[1]), suite]
		"faim":
			return "%s : la faim a pris surtout les plus %s. %s" % [nom, str(contre[1]), suite]
		"noire":
			return "%s : la Noire a pris les plus %s. %s" % [nom, str(contre[1]), suite]
	return ""


# où en est une population, depuis le premier soir ({} : on ne la suit pas) : l'écart de chaque trait (moy), et ce que cela
# change (corps : la masse, la méfiance, les facteurs de sa course, de son flair, de ses points de vie, de sa morsure…) ;
# fuite : la distance d'où elle fuit qui marche vers elle, un facteur (scripts/bete.gd, _distance_fuite) ; longueur : un facteur
func etat(id: String) -> Dictionary:
	if not lignees.has(id):
		return {}
	var l: Dictionary = lignees[id]
	var c := _corps(l, _valeurs(l, {}))
	return {"moy": l["moy"], "corps": c, "mefiance": c["mefiance"], "taille": float(l["moy"]["taille"]), "fuite": pow(1.8, float(c["mefiance"]) - _de_logit(float(l["logit0"]))),
		"longueur": exp(float(l["moy"]["taille"])), "masse": exp(3.0 * float(l["moy"]["taille"])), "nuits": nuit, "suite": l["suite"]}


# ce qu'un trait a changé, en pour cent de ce qu'il commande (la distance de fuite, la longueur, la course…)
func _pour_cent(e: Dictionary, k: String) -> float:
	var c: Dictionary = e["corps"]
	match k:
		"mefiance":
			return (float(e["fuite"]) - 1.0) * 100.0
		"taille":
			return (float(e["longueur"]) - 1.0) * 100.0
		"vitesse":
			return (float(c["vitesse"]) - 1.0) * 100.0
		"flair":
			return (float(c["flair"]) - 1.0) * 100.0
		"cuir":
			return (float(c["pv"]) - 1.0) * 100.0
		"morsure":
			return (float(c["morsure"]) - 1.0) * 100.0
	return 0.0


# ce que le carnet en dit, sous la bête ("" : rien n'a bougé qui vaille d'être dit) : les deux traits qui ont le plus changé,
# s'ils ont bougé d'un tiers d'écart-type au moins
func dire(id: String) -> String:
	var e := etat(id)
	if e.is_empty():
		return ""
	var bouge := []
	for t in TRAITS:
		var d := float(e["moy"][t["id"]]) / float(t["sd"])
		if absf(d) >= 0.33:
			bouge.append([absf(d), t, d > 0.0])
	bouge.sort_custom(func(a, b): return float(a[0]) > float(b[0]))
	var mots := []
	for x in bouge:
		if mots.size() >= 2:
			break
		var t: Dictionary = x[1]
		if str(t["dit"][0]).contains("%d"):
			# (ce qu'on chiffre est ce qui se joue : la course, cuir compris)
			var pc := roundi(_pour_cent(e, str(t["id"])))
			if pc != 0:
				mots.append(str(t["dit"][0 if pc > 0 else 1]) % absi(pc))
		else:
			mots.append(str(t["dit"][0 if x[2] else 1]))
	return " · ".join(PackedStringArray(mots))


# une bête, auprès des siennes : ce qu'elle a de plus marqué, en quelques mots ("" : rien qui se voie) — pour celle qui vient
# de lui passer le licol, et qui choisit qui garder. « plus rapide et plus calme que les siennes »
func portrait(b) -> String:
	if b == null or not b.has_meta("evo"):
		return ""
	var z: Dictionary = b.get_meta("evo")["z"]
	var traits_ := []
	for t in TRAITS:
		var d := float(z.get(t["id"], 0.0))
		if absf(d) >= 0.8:
			traits_.append([absf(d), "plus " + str((t["plus"] if d > 0.0 else t["moins"])[0])])
	traits_.sort_custom(func(a, c): return float(a[0]) > float(c[0]))
	var mots: Array = traits_.slice(0, 3).map(func(x): return x[1])
	if mots.is_empty():
		return ""
	return (", ".join(PackedStringArray(mots.slice(0, mots.size() - 1))) + " et " + str(mots[-1]) if mots.size() > 1 else str(mots[0])) + " que les siennes"
