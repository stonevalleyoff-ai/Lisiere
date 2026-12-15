extends RefCounted
# Lisière — LE CERVEAU D'UNE LIGNÉE (un essai, dans le monde test ; scripts/arene_cerveau.gd l'entraîne)
# Une bête qui a un cerveau ne suit plus seulement les règles de son profil (scripts/profil.gd) : un petit réseau de neurones,
# le même pour toute sa lignée, choisit quatre fois par seconde ce qu'elle a l'intention de faire. Le code du jeu l'exécute
# (marcher, fuir, gagner son refuge) : le cerveau choisit l'intention, pas les gestes.
#
#   LES INTENTIONS
#     vaquer    sa vie ordinaire : brouter, cueillir, aller et venir autour de chez elle (seule à la nourrir) ;
#     guetter   la tête levée, immobile, elle regarde : elle voit de plus loin, mais ne mange pas ;
#     ecarter   elle s'éloigne au pas, sans s'affoler ;
#     fuir      elle court droit devant elle ;
#     refuge    elle gagne le refuge de sa lignée (son profil : l'envol, le terrier, l'arbre, le couvert…) et y reste.
#   CE QU'ELLE PERÇOIT (ENTREES) : la veilleuse, si elle la voit — de combien loin elle la voit dépend de ce qu'elle fait : la
#   tête dans l'herbe, d'aussi loin que sa lignée fuit une veilleuse qui marche (scripts/bete.gd, _distance_fuite : son flair et
#   sa méfiance) ; aux aguets, 1,6 fois plus loin ; sinon 1,3 fois —, à quelle distance, si elle approche et à
#   quelle vitesse ; son refuge, s'il est à portée et du bon côté ; sa santé, sa faim, depuis quand tout est calme, la méfiance
#   que sa population a apprise des joueurs (scripts/evolution.gd) ; ce qu'elle faisait, et depuis combien de temps.
#   LES RÉFLEXES restent ceux du jeu : frappée, elle réagit comme sa lignée (scripts/profil.gd, frappee) ; elle charge ou fait
#   front comme avant ; débusquée, elle file. Le cerveau reprend la main à la décision suivante, aussitôt.
#
# Le réseau : ENTREES → 32 neurones (tanh) → une note par intention ; elle prend la meilleure. Ses poids sont dans
# donnees/cerveaux.json, par lignée et par époque (la clé « lignée@il y a », en millions d'années : une même lignée n'avait
# pas le même corps ni le même refuge il y a 54 millions d'années), en variantes : « imite » (appris à imiter la conduite du
# profil), « herite » (le cerveau de sa lignée, ou de celle dont elle descend, à l'époque d'avant) et « evolue » (l'un ou
# l'autre, trié ensuite par la survie dans l'arène). Le jeu prend « evolue ». Une lignée sans cerveau, une bête qui n'est pas
# une proie du monde test, se conduit comme avant (outils/cerveaux.js les fait toutes, époque après époque).

const Profil := preload("res://scripts/profil.gd")

const INTENTIONS := ["vaquer", "guetter", "ecarter", "fuir", "refuge"]
const VAQUER := 0
const GUETTER := 1
const ECARTER := 2
const FUIR := 3
const REFUGE := 4
const ENTREES := ["vue", "proche", "a_portee", "se_rapproche", "bouge", "sa_vitesse", "abri", "abri_loin", "abri_du_bon_cote",
	"a_l_abri", "sante", "calme", "faim", "mefiance", "vaquait", "guettait", "s_ecartait", "fuyait", "se_refugiait", "depuis"]
const PAS := 0.25                 # elle décide quatre fois par seconde
const VUE := [1.0, 1.6, 1.3, 1.3, 1.3]   # de combien loin elle voit la veilleuse (fois sa distance de fuite), selon ce qu'elle fait
const FAIM_MONTE := 40.0          # sans manger, sa faim monte de 0 à 1 en tant de secondes ; elle redescend en FAIM_BAISSE
const FAIM_BAISSE := 15.0
const SOURCE := "res://donnees/cerveaux.json"

static var actif := true          # (l'essai l'éteint pour jouer les conduites du profil seules)
static var variante := "evolue"   # « evolue », « imite » ; ou « » : aucun cerveau (l'arène, pour la conduite du profil)
static var _lu := false
static var _toutes := {}

var w: PackedFloat32Array
var n_in := 0
var n_h := 0
var n_out := 0
var intention := VAQUER
var t_int := 0.0                  # depuis quand elle a cette intention
var faim := 0.25
var t_calme := 30.0               # depuis quand elle ne voit plus la veilleuse
var _pas := 0.0
var _neuve := true                # elle vient de changer d'intention : on l'y fait entrer
var _dj_avant := -1.0
var _j_avant := Vector2.INF
var _dernieres: PackedFloat32Array   # ses dernières entrées (l'arène les relève)
var observer := false             # (l'arène) elle ne décide rien : on relève ce que fait le profil, en intentions
# (l'arène) ce qu'elle a fait de son temps
var mange_t := 0.0
var fuite_t := 0.0
var vol_t := 0.0
var envols := 0                  # combien de fois elle a pris son envol
var _etat_avant := ""
var guet_t := 0.0
var ecart_t := 0.0
var refuge_t := 0.0
var alerte_d := -1.0              # à quelle distance de la veilleuse elle a choisi, la première fois, de partir (fuir, refuge)


# son cerveau, si sa lignée en a un à l'époque qu'on joue (null : elle se conduit comme avant)
static func pour(b):
	if not actif or variante == "" or b.role != "proie" or b.profil.is_empty():
		return null
	# (le monde test seulement ; le cerveau de l'époque qu'on joue : il a été fait pour le corps et le refuge que la lignée avait
	# alors — dans les anciens mondes, le Babarot grimpait aux arbres il y a 54 millions d'années et s'envolait aujourd'hui)
	if b.jeu == null or not bool(b.jeu.get("monde_test")):
		return null
	var x: Dictionary = poids_de(cle(str(b.id), int(b.jeu.donnees.epoque_test)), variante)
	# (un cerveau évolué qui, dans l'arène, ne fait pas mieux que le profil — « joue » : non — laisse le profil la conduire)
	if x.is_empty() or (variante == "evolue" and not bool(x.get("joue", true))):
		return null
	var c = new()
	c.regler(x)
	return c


# la clé d'une lignée à une époque, dans donnees/cerveaux.json
static func cle(id: String, il_y_a: int) -> String:
	return "%s@%d" % [id, il_y_a]


# les poids d'une lignée à une époque (sa clé), dans donnees/cerveaux.json ({} : elle n'en a pas)
static func poids_de(id: String, quelle: String) -> Dictionary:
	if not _lu:
		_lu = true
		if FileAccess.file_exists(SOURCE):
			var d = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
			if typeof(d) == TYPE_DICTIONARY:
				_toutes = d.get("lignees", {})
	var l: Dictionary = _toutes.get(id, {})
	return l.get(quelle, {})


func regler(x: Dictionary) -> void:
	n_in = int(x["n_in"])
	n_h = int(x["n_h"])
	n_out = int(x["n_out"])
	w = PackedFloat32Array(x["poids"])


static func taille(n_in_: int, n_h_: int, n_out_: int) -> int:
	return n_h_ * n_in_ + n_h_ + n_out_ * n_h_ + n_out_


# le réseau : les notes de chaque intention (W1, b1, W2, b2, à la suite)
static func propager(w_: PackedFloat32Array, n_in_: int, n_h_: int, n_out_: int, x: PackedFloat32Array) -> PackedFloat32Array:
	var h := PackedFloat32Array()
	h.resize(n_h_)
	var k := 0
	for i in n_h_:
		var s := 0.0
		for j in n_in_:
			s += w_[k + j] * x[j]
		h[i] = s
		k += n_in_
	for i in n_h_:
		h[i] = tanh(h[i] + w_[k + i])
	k += n_h_
	var o := PackedFloat32Array()
	o.resize(n_out_)
	var kb := k + n_out_ * n_h_
	for i in n_out_:
		var s := w_[kb + i]
		for j in n_h_:
			s += w_[k + j] * h[j]
		o[i] = s
		k += n_h_
	return o


# --- ce qu'elle perçoit ---

# son refuge : [à portée (0 ou 1), à quelle distance (0 à 1), du bon côté (-1 à 1)]
static func refuge_dispo(b, depuis: Vector2) -> Array:
	var ref := str(b.profil.get("refuge", "course"))
	var p := Vector2.INF
	match ref:
		"envol":
			return [1.0, 0.0, 1.0]
		"terrier":
			p = b._terrier if b._terrier != Vector2.INF else b.maison
		"arbre":
			var a = Profil._objet(b, ["arbre", "sapin"], depuis)
			if a != null:
				p = a.position
		"couvert", "eau":
			var c = Profil._objet(b, ["buisson"], depuis, Profil.couvert_mini(b))
			if c == null:
				c = Profil._objet(b, ["arbre", "sapin"], depuis)
			if c != null:
				p = c.position
	if p == Vector2.INF or b.position.distance_to(p) > Profil.ABRI_PORTEE:
		return [0.0, 1.0, 0.0]
	var vers: Vector2 = p - b.position
	var loin: Vector2 = b.position - depuis
	var cote := 1.0 if vers.length() < 4.0 or loin.length() < 1.0 else vers.normalized().dot(loin.normalized())
	return [1.0, clampf(vers.length() / Profil.ABRI_PORTEE, 0.0, 1.0), cote]


func entrees(b, dj: float) -> PackedFloat32Array:
	var j = b.jeu.joueur
	var x := PackedFloat32Array()
	x.resize(ENTREES.size())
	var base: float = maxf(b._distance_fuite(true), 1.0)
	var porte: float = base * float(VUE[intention])
	var vue := dj < porte and not bool(j.get("morte"))
	if vue:
		var rapproche := 0.0
		var vitesse_j := 0.0
		if _dj_avant >= 0.0 and _j_avant != Vector2.INF:
			rapproche = (_dj_avant - dj) / PAS
			vitesse_j = j.position.distance_to(_j_avant) / PAS
		x[0] = 1.0
		x[1] = clampf(1.0 - dj / (base * 1.6), 0.0, 1.0)
		x[2] = clampf(1.0 - (dj - 46.0 - b.largeur * 0.3) / 150.0, 0.0, 1.0)
		x[3] = clampf(rapproche / 165.0, -1.0, 1.0)
		x[4] = 1.0 if j.en_mouvement else 0.0
		x[5] = clampf(vitesse_j / 165.0, 0.0, 1.2)
		_dj_avant = dj
		_j_avant = j.position
	else:
		_dj_avant = -1.0
		_j_avant = Vector2.INF
	var r := refuge_dispo(b, j.position)
	x[6] = r[0]
	x[7] = r[1]
	x[8] = r[2] if vue else 0.0
	x[9] = 1.0 if (b.etat == "abritee" or b.etat == "envol" or b.perchee > 0.5 or b.terree > 0.5) else 0.0
	x[10] = clampf(b.pv / maxf(b.pv_max, 1.0), 0.0, 1.0)
	x[11] = clampf(t_calme / 10.0, 0.0, 1.0)
	x[12] = faim
	x[13] = clampf(b.crainte, 0.0, 1.0)
	x[14 + intention] = 1.0
	x[19] = clampf(t_int / 5.0, 0.0, 1.0)
	return x


# --- sa conduite, à chaque image (bete.gd, _proie) : vrai si elle a fait ce qu'elle avait à faire ---

func conduire(b, delta: float, dj: float) -> bool:
	# (ses réflexes : charger, faire front — scripts/bete.gd, scripts/profil.gd)
	if b.etat == "attaque" or b.etat == "front":
		_pas = 0.0
		return false
	t_int += delta
	_pas -= delta
	if _etat_avant == "envol" and b.etat != "envol":
		# (elle vient de se poser : elle décide tout de suite, avant de repartir sur l'élan de son vol)
		_pas = 0.0
	if _pas <= 0.0:
		_pas = PAS
		var x := entrees(b, dj)
		_dernieres = x
		if x[0] > 0.5:
			t_calme = 0.0
		else:
			t_calme += PAS
		if observer:
			var avant := intention
			intention = _ce_que_fait_le_profil(b)
			if intention != avant:
				t_int = 0.0
		elif b.etat == "envol":
			# (en l'air, elle finit son vol : elle se pose quand sa lignée se pose — scripts/profil.gd, _en_vol —, puis décide.
			# Libre de se poser à tout instant, l'évolution la faisait s'envoler et se reposer sans arrêt.)
			if intention != REFUGE:
				intention = REFUGE
				t_int = 0.0
				_neuve = false
		else:
			var o := propager(w, n_in, n_h, n_out, x)
			var mieux := 0
			for i in range(1, n_out):
				if o[i] > o[mieux]:
					mieux = i
			if mieux != intention:
				intention = mieux
				t_int = 0.0
				_neuve = true
				if (mieux == FUIR or mieux == REFUGE) and alerte_d < 0.0:
					alerte_d = dj
	_compter(b, delta)
	if observer:
		return false
	_faire(b, delta, dj)
	return true


# (l'arène, pour imiter : ce que fait la conduite du profil, en intentions)
func _ce_que_fait_le_profil(b) -> int:
	match str(b.etat):
		"fuit":
			return FUIR
		"refuge", "abritee", "envol", "fige":
			return REFUGE
	return VAQUER


func _compter(b, delta: float) -> void:
	var mange: bool = intention == VAQUER and (b.etat == "repos" or b.etat == "marche")
	if observer:
		mange = b.etat == "repos" or b.etat == "marche"
	if mange:
		mange_t += delta
		faim = maxf(0.0, faim - delta / FAIM_BAISSE)
	else:
		faim = minf(1.0, faim + delta / FAIM_MONTE)
	if b.etat == "fuit":
		fuite_t += delta
	elif b.etat == "envol":
		vol_t += delta
		if _etat_avant != "envol":
			envols += 1
	elif b.etat == "refuge" or b.etat == "abritee" or b.etat == "fige":
		refuge_t += delta
	if intention == GUETTER:
		guet_t += delta
	elif intention == ECARTER:
		ecart_t += delta
	if observer and alerte_d < 0.0 and (b.etat == "fuit" or b.etat == "envol" or b.etat == "refuge"):
		alerte_d = b.position.distance_to(b.jeu.joueur.position)
	_etat_avant = b.etat


func _faire(b, delta: float, dj: float) -> void:
	var j = b.jeu.joueur
	if _neuve:
		_neuve = false
		_entrer(b, dj)
	match intention:
		VAQUER:
			if b.etat != "repos" and b.etat != "marche":
				b._changer("repos", randf_range(0.5, 1.5))
			Profil.relacher(b, delta)
			if not b._tentee(delta):
				b._errer(delta)
		GUETTER:
			if b.etat != "guet":
				b._changer("guet", 999.0)
			Profil.relacher(b, delta)
			b.mange = move_toward(b.mange, 0.0, delta * 3.0)
			if absf(j.position.x - b.position.x) > 2.0 and dj < b.flair * 2.0:
				b.regard = signf(j.position.x - b.position.x)
		ECARTER:
			if b.etat != "marche":
				b._changer("marche", 999.0)
			Profil.relacher(b, delta)
			b.mange = 0.0
			b._aller(b._loin_de(j.position), b.vitesse * 0.55, delta)
		FUIR:
			if b.etat != "fuit":
				b._fuir(j.position, 999.0)
			Profil.relacher(b, delta)
			b.mange = 0.0
			# (rattrapée en pleine course : sa lignée se retourne, ou non)
			if dj < Profil.DEBUSQUE + b.largeur * 0.3 and b._t > 0.7 and Profil.volte_face(b):
				return
			b._aller(b._loin_de(j.position if dj < 400.0 else b._fuite_de), b.vitesse, delta)
		REFUGE:
			if b.etat == "repos" or b.etat == "marche" or b.etat == "guet":
				# (posée, ressortie : elle y retourne)
				Profil.alerter(b, j.position, dj)
			match str(b.etat):
				"refuge":
					Profil._vers_l_abri(b, delta, dj)
				"abritee":
					# (elle y reste tant qu'elle le veut : le cerveau décide quand elle en sort)
					b._t = 0.0
					Profil._a_l_abri(b, delta, dj)
				"fige":
					b._t = 0.0
					Profil._figee(b, delta, dj)
				"envol":
					# (elle se pose d'elle-même, assez loin : scripts/profil.gd, _en_vol ; si elle le veut encore, elle repart)
					Profil._en_vol(b, delta, dj)
				"fuit":
					# (pas de refuge à portée : elle court)
					b._aller(b._loin_de(j.position if dj < 400.0 else b._fuite_de), b.vitesse, delta)
				_:
					pass


# ce qu'elle quitte, ce qu'elle commence : une fois, quand l'intention change
func _entrer(b, dj: float) -> void:
	var j = b.jeu.joueur
	match intention:
		VAQUER:
			# (elle quitte son abri, se pose, se relève, cesse de fuir ; celle qui tient un domaine y retourne)
			if (b.etat == "fuit" or b.etat == "envol") and not Profil.revient(b):
				b.maison = b.position
			b._changer("repos", randf_range(0.5, 1.5))
		GUETTER:
			b._changer("guet", 999.0)
		ECARTER:
			b._changer("marche", 999.0)
		FUIR:
			if b.etat != "fuit":
				b._fuir(j.position, 999.0)
		REFUGE:
			if b.etat != "refuge" and b.etat != "abritee" and b.etat != "envol" and b.etat != "fige":
				Profil.alerter(b, j.position, dj)


# frappée : elle décide tout de suite de la suite (bete.gd, blesser)
func secouee() -> void:
	_pas = 0.0
	t_calme = 0.0
