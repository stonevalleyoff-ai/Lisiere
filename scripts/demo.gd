extends RefCounted
# Lisière — LA DÉMO DE DIX MINUTES (scripts/demo.gd)
# Une démo à faire essayer à quelques personnes, pour savoir si le projet tient sa promesse : un monde vivant où chaque
# créature est unique, crédible, et réagit à soi (DEMO.md). On l'ouvre avec ?demo au bout de l'adresse du jeu web, ou
# -- --demo hors navigateur. Pas d'écran-titre : une page d'accueil, puis le monde test du tireur, aujourd'hui
# (donnees/tireur.json), pendant dix minutes de jeu (la pause et l'écran de fin ne comptent pas). Tomber n'arrête pas la
# démo : on recommence, le temps continue. Au bout des dix minutes (ou si l'on quitte), quelques questions, et un texte de
# réponses à copier et à envoyer à qui a donné le lien. Rien ne part tout seul : le jeu n'envoie rien.
#
# DEUX VARIANTES, pour savoir ce que vaut le comportement tiré par Stan (le joueur ne sait pas laquelle il a) :
#   a   tout : le profil de chaque lignée (refuge, quête, réaction acculée, vie sociale, domaine : scripts/profil.gd) et le
#       cerveau des proies (scripts/cerveau.gd) ;
#   b   les mêmes créatures, conduites par le jeu seul : ni profil ni cerveau. Les heures où elles sortent et leur distance de
#       fuite restent celles du tireur (elles passent par le plan : outils/tireur.js), et leurs traits évoluent pareil.
# ?demo=a ou ?demo=b l'impose (-- --demo a) ; sinon elle est tirée au hasard une fois, et gardée sur l'appareil (user://).
#
# Ce que la démo garde, sur toutes ses parties : le temps joué, les parties et les chutes, la plus longue nuit tenue, les
# lignées croisées (et le plus qu'on en a su à l'affût : observée, connue), les rencontres, les bêtes chassées. Puis les
# réponses : quatre questions à trois choix, une épreuve de reconnaissance (quatre bêtes dessinées : deux croisées, deux
# jamais vues ; lesquelles as-tu croisées ?), et l'envie de rejouer.

const Profil := preload("res://scripts/profil.gd")
const Cerveau := preload("res://scripts/cerveau.gd")

const VERSION := 1
const DUREE := 600.0                     # dix minutes de jeu
const RAPPELS := [[300.0, "Encore cinq minutes de démo."], [60.0, "Encore une minute de démo."]]
const VARIANTES := ["a", "b"]
const FICHIER := "user://demo.cfg"       # la variante tirée pour cet appareil
const JOURNAL := "user://demo-reponses.txt"
const OBSERVEE := 6.0                    # (scripts/pistage.gd : les secondes d'affût d'une bête observée, d'une bête connue)
const CONNUE := 18.0
const RECONNAISSANCE := "reconnaissance"
# les questions, dans l'ordre ; « reconnaissance » est l'épreuve des quatre dessins
const QUESTIONS := [
	{"cle": "differentes", "q": "Les bêtes que tu as croisées se conduisaient-elles différemment les unes des autres ?",
		"choix": ["Pas vraiment", "Un peu", "Beaucoup"]},
	{"cle": "credibles", "q": "Leurs réactions te semblaient-elles crédibles, comme celles de vraies bêtes ?",
		"choix": ["Non", "Plutôt", "Oui"]},
	{"cle": "reagir", "q": "Avais-tu l'impression que les bêtes réagissaient à ce que tu faisais ?",
		"choix": ["Non", "Parfois", "Souvent"]},
	{"cle": "connaitre", "q": "As-tu eu envie d'en observer une de plus près, pour savoir comment elle vit ?",
		"choix": ["Non", "Un peu", "Oui"]},
	{"cle": RECONNAISSANCE, "q": "Lesquelles de ces bêtes as-tu croisées ? Touche celles que tu reconnais, puis valide.",
		"choix": []},
	{"cle": "rejouer", "q": "Aurais-tu envie de rejouer, pour en découvrir d'autres ?",
		"choix": ["Non", "Peut-être", "Oui"]},
]

var variante := "a"
var imposee := false                     # la variante vient de l'adresse (ou de la ligne de commande)
var temps := 0.0                         # le temps de jeu de la démo, toutes parties comprises
var parties := 0
var chutes := 0
var fin := ""                            # temps · quittee
var nuits := 0                           # la plus longue partie, en nuits tenues
var vues := {}                           # id → nom : les lignées croisées, sur toutes les parties
var savoir := {}                         # id → secondes d'affût (le plus qu'on en a su)
var rencontres := 0
var chassees := 0
var reponses := {}                       # clé → 1, 2 ou 3 (l'ordre des choix)
var reco: Array = []                     # l'épreuve : [{id, nom, lignee, vue}], dans l'ordre où elles se montrent
var reco_dit := {}                       # id → vrai : le joueur dit l'avoir croisée
var _en_cours := false                   # une partie est en cours, pas encore comptée
var _rappels_dits := {}


# ce que demande le lancement : "" (pas de démo), "a" ou "b" (la variante imposée), "?" (tirée au hasard).
# args : les arguments après -- ; requete : ce que l'adresse du jeu web porte après ?demo (null : rien ; "=" : ?demo seul)
static func demandee(args: PackedStringArray, requete: String = "") -> String:
	if "--essai" in args:
		return ""
	var i := args.find("--demo")
	if i >= 0:
		var v := str(args[i + 1]).to_lower() if i + 1 < args.size() else ""
		return v if v in VARIANTES else "?"
	if requete.begins_with("="):
		var w := requete.substr(1).to_lower()
		return w if w in VARIANTES else "?"
	return ""


# la variante : imposée, ou celle déjà tirée pour cet appareil, ou tirée maintenant (et gardée)
func choisir(demande: String, rng: RandomNumberGenerator = null) -> void:
	if demande in VARIANTES:
		variante = demande
		imposee = true
		return
	imposee = false
	var cfg := ConfigFile.new()
	if cfg.load(FICHIER) == OK and str(cfg.get_value("demo", "variante", "")) in VARIANTES:
		variante = str(cfg.get_value("demo", "variante"))
		return
	var r := rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		r.randomize()
	variante = VARIANTES[r.randi_range(0, VARIANTES.size() - 1)]
	cfg.set_value("demo", "variante", variante)
	cfg.save(FICHIER)


# ce que la variante change dans le jeu : le profil des lignées et le cerveau des proies (avant que les bêtes naissent)
func appliquer() -> void:
	Profil.joue = variante == "a"
	Cerveau.actif = variante == "a"


# la démo finie : le jeu redevient lui-même
static func restaurer() -> void:
	Profil.joue = true
	Cerveau.actif = true


func debut_partie() -> void:
	_en_cours = true


# le temps de jeu avance ; ce qu'il faut dire (les rappels : il reste cinq minutes, une minute)
func avancer(delta: float) -> Array:
	temps += delta
	var dits := []
	for r in RAPPELS:
		if temps >= DUREE - float(r[0]) and not _rappels_dits.has(r[0]):
			_rappels_dits[r[0]] = true
			dits.append(str(r[1]))
	return dits


func finie() -> bool:
	return temps >= DUREE


# une partie se termine (chute, fin du temps, ou l'on quitte) : ce qu'elle a été s'ajoute à la démo. Une seule fois par partie.
func noter_partie(jeu, tombee: bool) -> void:
	if not _en_cours:
		return
	_en_cours = false
	parties += 1
	if tombee:
		chutes += 1
	nuits = maxi(nuits, int(jeu.nuits))
	for id in jeu.vues:
		vues[str(id)] = str(jeu.vues[id])
	for id in jeu.savoir:
		savoir[str(id)] = maxf(float(savoir.get(str(id), 0.0)), float(jeu.savoir[id]))
	rencontres += int(jeu.croisees)
	chassees += int(jeu.chassees)


func observees() -> int:
	return savoir.values().filter(func(s): return float(s) >= OBSERVEE).size()


func connues() -> int:
	return savoir.values().filter(func(s): return float(s) >= CONNUE).size()


# l'épreuve de reconnaissance : quatre bêtes du lieu (sa faune : scripts/donnees.gd, faune), deux croisées et deux jamais
# vues, mêlées. Parmi les croisées, celles qu'on a le plus regardées d'abord ; s'il en manque, plus de jamais vues.
# Une bête sans dessin (sans lignée) n'y va pas.
func tirer_reconnaissance(faune: Dictionary, rng: RandomNumberGenerator = null) -> Array:
	var r := rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		r.randomize()
	var toutes := {}
	for k in faune:
		for e in faune[k]:
			var id := str(e.get("id", ""))
			if id != "" and not toutes.has(id) and typeof(e.get("lignee")) == TYPE_DICTIONARY and not (e["lignee"] as Dictionary).is_empty():
				toutes[id] = e
	var croisees := []
	var jamais := []
	for id in toutes:
		(croisees if vues.has(id) else jamais).append(id)
	croisees.sort()
	jamais.sort()
	_melanger(croisees, r)
	_melanger(jamais, r)
	croisees.sort_custom(func(a, b): return float(savoir.get(a, 0.0)) > float(savoir.get(b, 0.0)))
	var prises := croisees.slice(0, 2)
	prises.append_array(jamais.slice(0, 4 - prises.size()))
	if prises.size() < 4:
		prises.append_array(croisees.slice(2, 2 + 4 - prises.size()))
	_melanger(prises, r)
	reco = []
	for id in prises:
		var e: Dictionary = toutes[id]
		reco.append({"id": id, "nom": str(vues.get(id, e.get("nom", id))), "lignee": e["lignee"], "vue": vues.has(id)})
	reco_dit = {}
	return reco


static func _melanger(a: Array, r: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := r.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t


# l'épreuve, comptée : [justes sur 4, croisées reconnues, croisées montrées, jamais vues prises pour croisées, jamais vues montrées]
func score_reconnaissance() -> Array:
	var justes := 0
	var vues_ok := 0
	var vues_n := 0
	var fausses := 0
	var fausses_n := 0
	for b in reco:
		var dit := bool(reco_dit.get(b["id"], false))
		if b["vue"]:
			vues_n += 1
			if dit:
				vues_ok += 1
		else:
			fausses_n += 1
			if dit:
				fausses += 1
		if dit == bool(b["vue"]):
			justes += 1
	return [justes, vues_ok, vues_n, fausses, fausses_n]


# le texte des réponses, à copier : une ligne par chose, « clé : valeur », que outils/demo.js sait relire.
# Les deux dernières lignes sont à compléter par le joueur, avec ses mots.
func texte(version_du_jeu: String = "") -> String:
	var l := ["LISIERE-DEMO %d" % VERSION]
	l.append("variante: %s%s" % [variante, "" if imposee else " (tirée)"])
	if version_du_jeu != "":
		l.append("jeu: %s" % version_du_jeu)
	l.append("temps: %d s" % int(round(minf(temps, DUREE))))
	l.append("fin: %s" % (fin if fin != "" else "temps"))
	l.append("parties: %d" % parties)
	l.append("chutes: %d" % chutes)
	l.append("nuits: %d" % nuits)
	l.append("lignees_croisees: %d" % vues.size())
	l.append("observees: %d" % observees())
	l.append("connues: %d" % connues())
	l.append("rencontres: %d" % rencontres)
	l.append("chassees: %d" % chassees)
	for q in QUESTIONS:
		var cle: String = q["cle"]
		if cle == RECONNAISSANCE:
			var s := score_reconnaissance()
			l.append("reconnaissance: %d/4 (croisées reconnues %d/%d, jamais vues prises %d/%d)" % s if not reco.is_empty() else "reconnaissance: -")
			continue
		var v := int(reponses.get(cle, 0))
		l.append("%s: %s" % [cle, ("%d %s" % [v, q["choix"][v - 1]]) if v >= 1 and v <= q["choix"].size() else "-"])
	l.append("une bête qui m'a marqué :")
	l.append("ce qui m'a gêné :")
	return "\n".join(PackedStringArray(l))


# garder les réponses sur l'appareil aussi (hors navigateur : le dossier de Godot, user://), à la suite des autres
func journaliser(t: String) -> void:
	var f := FileAccess.open(JOURNAL, FileAccess.READ_WRITE) if FileAccess.file_exists(JOURNAL) else FileAccess.open(JOURNAL, FileAccess.WRITE)
	if f == null:
		return
	f.seek_end()
	f.store_string(t + "\n\n")
	f.close()
