extends Node2D
# Lisière — une bête (scripts/bete.gd)
# Une lignée vraie du monde d'Orvane, dessinée par Lisière d'après son plan de corps, à la taille que lui donne sa masse.
# Sa vitesse, son flair, son audace viennent de son plan (vitesse_rel, perception, temperament). Quatre conduites :
#  - proie : elle broute, s'éloigne, fuit quand on approche (plus tôt si l'on court vers elle) ;
#  - rodeur : un chasseur qui vit le jour ; il laisse passer, mais se retourne si l'on s'approche trop ou si on le frappe ;
#  - chasseur : la nuit, il vient vers la veilleuse ; il n'entre pas dans la lumière d'un feu, tourne à sa lisière, et garde
#    ses distances avec une torche (sauf les plus audacieux) ; dans le noir, il mord. À l'aube, il repart ;
#  - echo : une bête qu'on a tuée, revenue la nuit quand la peur est haute ; pâle, lente, elle ne mord pas : elle traverse ;
#  - noire : la Noire (scripts/noire.gd), qui n'est pas d'Orvane. Elle ne décide rien ici : noire.gd lui donne un ordre (aller
#    là, guetter, charger, dormir), son corps le suit. Le feu la tient comme les autres ; les coups ne la tuent pas.
# Et ce que sa population a appris des joueurs (la mémoire d'Orvane, docs/50 : _apprendre) : craintive, elle fuit de plus loin et
# guette ; habituée, elle se laisse approcher ; traqueuse, elle suit la veilleuse, revient après un coup, passe la torche (en
# s'annonçant) ; selon qu'elle craint le feu ou s'y est faite, elle s'en tient plus ou moins loin. Sans mémoire, rien ne change.
# Elle dit aussi au jeu ce qu'Orvane en retiendra : un feu ou une torche qui l'arrêtent, un assaut, une blessure dont elle réchappe.
# Elle bouge d'après ce que sa planche rend (scripts/bestiaire_planche.gd ; à défaut scripts/squelette.gd) :
#  - ses pieds tiennent au sol : un pied posé ne bouge plus dans le lieu, c'est le corps qui passe au-dessus ; levé, il va se
#    poser en avant. La cadence vient de la vitesse et de la longueur des pattes ; trop vite pour elles, elle vole entre deux
#    appuis. À l'arrêt, chaque pied revient à sa place, d'un petit pas ;
#  - son corps est porté par ses pattes : il descend là où une patte ne peut plus atteindre son pied (le dos roule au pas), il
#    rebondit à la course, s'étire dans le bond ; une bête lourde va le pas, lente et basse, une légère trottine ;
#  - sa queue vit autour de sa racine (un ressort : elle traîne au départ, dépasse à l'arrêt, se lève dans la fuite, fouette ou
#    frémit au repos selon son caractère) ; sa tête broute, guette, hume ; elle respire, elle cligne de l'œil ;
#  - frappée, elle sursaute ; tuée, elle tombe sur le flanc (sur le dos, à six pattes), l'œil clos, et son encre s'efface ;
#    sans pattes, tout son corps ondule ; revenue en écho, c'est une fumée d'encre pâle.

const R := preload("res://scripts/regles.gd")
const Donnees := preload("res://scripts/donnees.gd")
const P := preload("res://scripts/palette.gd")
const Squelette := preload("res://scripts/squelette.gd")
const Bestiaire := preload("res://scripts/bestiaire.gd")
const Profil := preload("res://scripts/profil.gd")
const Cerveau := preload("res://scripts/cerveau.gd")
const SHADER_ENCRE := preload("res://shaders/bete_encre.gdshader")
const CHUTE := 0.55              # elle tombe (secondes)
const GISANT := 0.7              # elle reste couchée
const EFFACEMENT := 1.6          # son encre s'efface
const BARRE := 2.6               # la barre de vie reste visible, après un coup
# ce qui rend juste une conduite apprise : elle s'annonce (docs/7)
const R_POISON := 22.0          # secondes : ce que met le poison d'un appât à l'éteindre (Botanique.POISON_BETE)
const REARME := 6.0              # secondes sans mordre, après lesquelles une morsure ouvre un nouvel assaut
const GUET := 0.6                # un rôdeur qui traque s'arrête et regarde, avant de charger
const PRESAGE := 1.0             # un chasseur qui a appris à passer la torche s'aplatit et gronde, avant
const FRONT_SEUIL := 0.4         # l'agressivité à partir de laquelle une bête fait front au lieu de fuir
const FRONT := 0.9               # elle s'arrête, fait face et gronde ce temps-là, avant de pouvoir charger
const FRONT_MASSE := 1.0         # en dessous (en kilos), elle tient sa place et menace, sans charger

# (une couche dessinée par la bête : les pattes de derrière, celles de devant, la barre, la traîne d'un écho)
class Calque extends Node2D:
	var peindre: Callable

	func _draw() -> void:
		if peindre.is_valid():
			peindre.call(self)


var lignee: Dictionary = {}
var id := ""
var nom := ""
var role := "proie"
var masse := 1.0
var pv := 10.0
var pv_max := 10.0
var vitesse := 80.0
var flair := 160.0
var audace := 0.3
var largeur := 30.0
var vue := false
var regard := 1.0
var conduite := true            # (la vitrine du bestiaire : faux, elle la mène à la main pour la regarder marcher)
var etat := "repos"
var maison := Vector2.ZERO
# le comportement de sa lignée, dans le monde test du tireur (scripts/profil.gd) ; vide : une lignée d'Orvane, rien ne change
var profil := {}
# le cerveau de sa lignée, si elle en a un (scripts/cerveau.gd) ; null : elle suit son profil, ou les règles d'Orvane
var cerveau = null
var terree := 0.0                # de 0 à 1 : au fond de son terrier (on ne la voit plus, on ne l'atteint plus)
var perchee := 0.0               # de 0 à 1 : montée à l'arbre, ou en l'air (la main ne l'atteint plus ; un galet, si)
var tapie := 0.0                 # de 0 à 1 : tapie sous un couvert, ou figée
var _abri := ""                  # son refuge du moment : terrier, arbre, couvert, eau
var _abri_p := Vector2.ZERO
var _abri_h := 0.0               # la hauteur où elle se perche, où elle vole (pixels)
var _abri_t := 0.0               # depuis combien de temps tout est calme autour de son abri
var _terrier := Vector2.INF      # l'entrée de son terrier (là où elle est née)
var _trou_pose := false
var _accule := 0.0               # le temps qu'il lui faut avant de refaire volte-face
var oeil := Vector3(150.0, 40.0, 2.0)
var jeu
var sprite: Sprite2D
var robe := Color(0.4, 0.33, 0.25)
var _cible := Vector2.ZERO
var _t := 0.0
var _duree := 2.0
var _morsure := 0.0
var _apparition := 0.0
var _fuite_de := Vector2.ZERO
var _retenu := false
var _sens := 1.0
var _du_ciel := false            # (le coup en cours vient de la foudre ou de l'incendie)
# ce que sa population a appris des joueurs (la mémoire d'Orvane : donnees.gd la pose dans l'entrée de faune, _apprendre la lit).
# Tout à zéro, elle se conduit comme avant.
var crainte := 0.0               # (mefiance) elle fuit de plus loin, guette, lâche prise plus tôt
var confiance := 0.0             # (habituation) elle se laisse approcher
var traque := 0.0                # la veilleuse est une proie : elle la suit, revient, passe la torche
var attrait := 0.0               # la veilleuse et son camp l'attirent : elle vient voir
var peur_feu := 0.0              # (neophobie) de -1, faite au feu, à 1, elle le craint
var agressivite := 0.0           # elle fait front au lieu de fuir : elle tient sa place, menace, charge qui l'approche
var ecart := 0.0                 # son audace à elle, en écarts-types de celle de sa population : une bête n'est pas sa population
var attitude := ""
var memoire := {}                # ce que sa population a appris des joueurs, tel qu'Orvane le dit (avant son audace à elle)
var touchee := false             # frappée par la veilleuse, et en vie : une « blessure », si elle s'en va ainsi
var _effarouchee := -1           # le jour du jeu où un feu, une torche l'ont arrêtée (c'est compté une fois par nuit)
var _assaut := 0.0               # le temps pendant lequel une morsure est encore du même assaut
var _presage := 0.0              # ce qu'elle a déjà annoncé, avant de passer la torche
var _a_la_torche := false        # un chasseur, tenu à la lisière de la torche (il la longe ; il lui faut s'en écarter pour la quitter)
var _suit := false               # elle suit la veilleuse de loin
# l'affût d'un chasseur, la nuit, devant un feu où la veilleuse se tient : ce que sa conduite (_chasseur) dit à son dessin et à
# ses yeux (scripts/yeux.gd). Lissés tous les deux.
var poste := 0.0                 # 0 : il marche ; 1 : posté dans le noir, à l'écart du feu, immobile, tourné vers la veilleuse
var detourne := 0.0              # 1 : il s'est détourné du feu (il change de poste) : on le perd
const Affut := preload("res://scripts/affut.gd")
var _poste_a := 0.0              # l'angle de son poste, autour du feu
var _poste_t := 0.0              # sa patience : le temps qu'il lui reste à ce poste
var _poste_p := Vector2.ZERO     # son poste, dans le lieu
var _poste_k := 0.0              # de combien ce poste est plus loin que sa distance (un couvert, un peu en arrière)
var _poste_feu = null            # le feu qu'il guette
var _af := 0                     # où il en est de son affût (scripts/affut.gd : il vient voir, tenu, posté, il change de poste…)
var _af_t := 0.0                 # le temps de ce moment-là
var _gagne := 0.0                # ce qu'il a gagné sur la lisière, dans le dos de la veilleuse (pixels)
var _pas_t := 0.0                # avant son prochain pas, quand elle ne le regarde pas
var _vue_t := 0.0                # depuis quand elle le regarde
var _furtif := false             # il gagne un pas dans son dos : qu'elle se retourne, il se fige
var _de_face := false            # ce déplacement est court : il le fait sans la quitter des yeux
var _presse := 0.0               # depuis quand elle marche sur lui
var _dj0 := 0.0                  # sa distance à elle, l'image d'avant
var _elan_t := -1.0              # elle est sortie de la lumière : son tour de venir, dans… (-1 : rien)
var _tourne := false             # à la torche : il cherche le dos de la veilleuse
var _dos_n := -1                 # … et la place qu'il y prend (scripts/affut.gd, AU_DOS ; -1 : aucune)
const LISERE := 2.6              # la Noire : la force du liseré que le feu accroche sur son échine (le shader de son encre)
# la Noire : ce que scripts/noire.gd lui fait faire
var ordre := ""                  # « va » (vers ordre_but, à ordre_allure), « guette », « charge », « efface » (elle s'en va les yeux clos), « dort »,
									# « fouille » (la faim, scripts/noire_faim.gd : immobile, de profil, tournée vers ordre_but)
var ordre_but := Vector2.ZERO
var ordre_allure := 0.3
var aplatie := 0.0               # de 0 à 1 : elle s'aplatit, avant de charger
var couchee := 0.0               # de 0 à 1 : elle est couchée (elle dort)
var yeux_clos := 0.0             # de 0 à 1 : ses yeux se ferment (elle dort, elle s'efface dans le noir)
var de_face := 0.0               # de 0 à 1 : elle regarde la veilleuse en face, et l'on voit ses deux yeux (scripts/yeux.gd)
var _claque := -1.0              # son coup de gueule, de 0 à 1 (-1 : rien) : le corps se jette en avant, la tête claque
var _tic := 0.0                  # un mouvement de tête brusque, qui retombe
# (la faim, scripts/noire_faim.gd : ce qu'elle fait d'une chose posée, d'une bête attachée)
var fouille := 0.0               # de 0 à 1 : la tête basse, le museau sur ce qu'elle flaire, ce qu'elle mange
var secoue := 0.0                # de 0 à 1 : elle secoue ce qu'elle tient dans sa gueule
var _fouille := 0.0              # … l'un et l'autre, sans à-coups
var _secoue := 0.0
# (son dessin, scripts/noire_corps.gd : ce que sa planche a de plus que les autres)
var _machoire: Sprite2D          # sa mâchoire, derrière sa tête : montrée seulement quand sa gueule s'ouvre
var _gueule := 0.0               # de combien sa gueule est ouverte (radians)
var _roulee: Sprite2D            # endormie : son corps roulé, à la place de tout le reste
var _guet := 0.0                 # de 0 à 1 : elle guette, ramassée sur ses épaules
var _oeil_axe := 0.0             # de combien son museau pique sur sa planche (axe_oeil) ; 0 pour les autres bêtes
var _tic_t := 2.0
# (la fin de la Noire : scripts/noire_collet.gd)
var flaire := 0.0                # de 0 à 1 : le nez au sol, elle flaire (un appât, un collet)
var tenue_a := Vector2.INF       # le pieu du collet qui la tient par la patte (INF : rien ne la tient)
var tenue_long := 0.0            # et jusqu'où son corps va, de ce pieu, au bout du filin
var sonnee := 0.0                # de 0 à 1 : l'à-coup du filin l'a sonnée (la tête pend et ballotte, elle ne mord pas)
var _flaire_l := 0.0
var _sonnee_l := 0.0
var _boite_i := -1               # la patte dont elle boite : celle qu'on a prise deux fois (-1 : aucune)
var _prise_i := -1               # sa patte de devant, de notre côté : celle que prend le collet
# la bête apprivoisée (rôle « compagne », scripts/elevage.gd), et ce qui tente une proie (un appât, un jardin)
var harnais := {}                # « licol », « selle », « sacoche » : vrai quand elle le porte (son dessin les montre)
var longe = null                 # où tient le bout de sa longe, dans le lieu (la main de la veilleuse, un piquet) ; null : aucune
var montee := false              # la veilleuse est en selle : c'est elle qui la mène
var mange := 0.0                 # de 0 à 1 : la tête au sol, elle mange (un appât, une mangeoire, un carré de jardin, l'herbe)
var suit_la := true              # (compagne) elle suit la veilleuse ; faux : elle reste là où on l'a laissée (maison)
var faim := 100.0                # (compagne) de 0 à 100 : affamée trop longtemps, elle s'en va
var lait := 0.0                  # (compagne) de 0 à 1 : à 1, on peut la traire
const ECART := 1.2               # (compagne) secondes : l'écart d'une bête tenue qu'une chose effraie, au bout de sa longe
const ECART_PIQUET := 46.0       # (compagne) au piquet, jusqu'où l'écart la mène depuis sa place (elle broute à 40 pixels)
var _tressailli := 0.0           # (compagne) secondes : elle vient de tressaillir, à l'abri d'un feu (pas deux fois de suite)
var _tentation = null            # ce qui la tente (une chose posée : scripts/campement.gd ; une herbe : scripts/objet.gd)
var endormie := 0.0              # secondes : un appât dormant l'a couchée (scripts/botanique.gd) ; un coup la réveille
var empoisonnee := 0.0           # secondes : un appât empoisonné la tue à petit feu
var _tentation_t := 0.0
# ses empreintes (scripts/traces.gd) : là où chaque pied se pose, quand on la voit de profil ; sinon une à chaque foulée
const PIEDS := {"coussinet": 0, "doigts": 1, "sabot": 3, "main": 4, "griffes": 5}
var _trace_ou: Array[Vector2] = []   # où chaque pied a laissé sa dernière empreinte
var _lourd := 0.3                # son poids vrai, de 0 à 1 (_poids, lui, règle son allure : la Noire est plus vive que sa masse)
var _trace_pas := 0.0            # la longueur d'une foulée (0 : elle n'en laisse pas)
var _trace_d := 0.0
var _trace_cote := 1.0
var _trace_taille := 6.0
var _trace_duree := 45.0
var _trace_genre := 0

# l'animation
var _sq: Dictionary = {}
var _pivot: Node2D
var _loin: Calque
var _pres: Calque
var _dessus: Sprite2D
var _queue: Polygon2D
var _tete: Sprite2D
var _haut: Calque
var _traine: Calque
var _mat: ShaderMaterial
var _fin := true                 # qualité haute (un ordinateur)
var _premiere := true
var _avant := Vector2.ZERO
var _vit := Vector2.ZERO
var _accel := 0.0
var _avance := 0.0               # ce que le sol a reculé sous elle, cette image (vu de profil)
var _proj := 1.0                 # la part de sa marche qui se voit de profil (elle piétine quand elle va vers nous)
var _poids := 0.3                # de 0 (200 g) à 1 (300 kg) : ce qui pèse est lent, bas, et bouge peu
var _phase := 0.0
var _foulee_eff := 1.0
var _face := 1.0
var _marche := 0.0
var _affut := 0.0
var _course := 0.0
var _bond := 0.0
var _foulee := 0.9
var _appui := 0.62
var _levee := 0.3
var _bas := 0.0
var _s_max := 10.0               # la plus longue foulée que ses pattes couvrent sans quitter le sol
var _f_max := 4.2                # sa cadence la plus vive (pas par seconde)
var _f_pose := 2.0               # la cadence des petits pas qui la remettent d'aplomb
var _f_course := 2.0             # la cadence de sa course : celle de ses pattes (courtes, elles battent vite)
var _etire := 0.03               # ce qu'une patte tendue peut s'allonger (le pied qui se déroule)
var _a_poser := false
var _pietine := 0.0
var _vol_y := 0.0                # le rebond de la course (pixels ; négatif : en l'air)
var _air := 0.0
var _air_px := 0.0
var _porte := 0.0
var _porte_a := 0.0
var _hors := true
var _tangage := 0.0
var _souffle := 0.0
var _essouffle := 0.0
var _anim := 0.0
var _recul := Vector2.ZERO
var _ressort := 0.0
var _ressort_v := 0.0
var _derobe := 0.0
var _eclat := 0.0
var _depuis_coup := 99.0
var _geste := ""
var _geste_t := 1.0
var _geste_age := 0.0
var _broute_rot := 0.3
var _broute_penche := 0.05
var _tete_rot := 0.0
var _tete_d := Vector2.ZERO
var _penche := 0.0
var _leve := 0.0                 # de combien le corps est levé (un bond, un écho qui flotte), pour l'ombre
var _onde_phase := 0.0
var _mort := -1.0
var _cote_chute := 1.0
var _impact := false
var _dissipe := -1.0
var _t_corps := Transform2D.IDENTITY
var _t_tete := Transform2D.IDENTITY
var _pieds: Array = []
var _rot_pieds := PackedFloat32Array()
var _dec_pas := PackedFloat32Array()
var _dec_affut := PackedFloat32Array()
var _dec_bond := PackedFloat32Array()
var _sillage := PackedVector2Array()
var _sillage_t := 0.0
var _miettes: Array = []
var _params := {}
var _a_l_ecran := true
# (lu à chaque image : sorti du squelette une fois pour toutes)
var _H := 10.0
var _c := Vector2.ZERO
var _ventre := 0.0
var _n_cote := 0
var _sans := true
var _p_pts: Array[PackedVector2Array] = []
var _p_rel: Array[PackedVector2Array] = []
var _p_l1 := PackedFloat32Array()
var _p_l2 := PackedFloat32Array()
var _p_plie := PackedFloat32Array()
var _p_ang := PackedFloat32Array()
var _p_portee := PackedFloat32Array()
var _p_devant: Array[bool] = []
var _p_loin: Array[bool] = []
var _p_ang0 := PackedFloat32Array()      # l'angle de la cuisse, au repos
var _p_lim := PackedFloat32Array()       # de combien elle peut s'en écarter
var _p_atteint := PackedFloat32Array()   # jusqu'où la patte va, tendue
var _p_jeu := PackedFloat32Array()       # de combien son bas peut s'allonger ou se tasser, en plus
# (chaque pied, dans son pas)
var _p_dec := PackedFloat32Array()       # sa phase dans le cycle, cette image
var _p_hate := PackedFloat32Array()      # ce dont il a devancé son tour (un pied resté trop loin derrière se lève sans attendre)
var _p_off := PackedFloat32Array()       # où il est, d'avant en arrière, depuis sa place au repos
var _p_dep := PackedFloat32Array()       # d'où il s'est levé
var _p_lev := PackedFloat32Array()       # de combien il est levé (pixels)
var _p_pose := PackedByteArray()         # 1 : posé
var _p_etire := PackedFloat32Array()     # l'allongement du bas de la patte (pour le dessin)
# (une patte à trois os — la cuisse, la jambe, le canon ou le pied : celles d'une bête à quatre pattes, d'un oiseau)
var _p_trois: Array[bool] = []
var _p_seg: Array[PackedFloat32Array] = []   # la longueur de chaque morceau, au repos
var _p_ang3 := PackedFloat32Array()      # l'angle de son dernier os, au repos
var _p_ang_hp := PackedFloat32Array()    # l'angle de la hanche au pied, au repos
var _p_plie2 := PackedFloat32Array()     # de quel côté plie le genou, entre la cuisse et la jambe
var _p_suit3 := PackedFloat32Array()     # ce que le dernier os suit du balancement de la patte
var _p_tour3 := PackedFloat32Array()     # de quel côté son jarret plie (le signe du pli entre la jambe et le dernier os ; 0 : droit)
# le galop (une proie qui fuit bondit haut ; un chasseur lancé galope bas et long)
var _g_foulee := 1.0
var _g_appui := 0.27
var _g_arc := 0.3
var _g_tangage := 0.1
var _g_ref := 0.05
# la queue
var _q_pivot := Vector2.ZERO
var _q_axe := Vector2.LEFT
var _q_long := 10.0
var _q_souple := 1.0
var _q_repos := PackedVector2Array()
var _q_t := PackedFloat32Array()
var _q_pts := PackedVector2Array()
var _q_a := 0.0
var _q_av := 0.0
var _q_b := 0.0
var _q_bv := 0.0
var _q_avant := Vector2.ZERO
var _q_vit := Vector2.ZERO
var _q_neuve := true
var _q_geste := ""
var _q_geste_t := 0.0
var _q_geste_d := 0.5
var _q_geste_s := 1.0
var _q_attente := 2.0
# l'œil
var _a_oeil := false
var _oeil_local := Vector2.ZERO
var _oeil_rayon := 1.5
var _cligne := -1.0              # depuis quand elle cligne (-1 : l'œil ouvert)
var _cligne_t := 2.0             # le prochain clignement, dans…
var _cligne_d := 0.2
var _tapi := 0.0                 # de 0 à 1 : le chasseur posté dans le noir (poste) est tapi ; le dessin seulement
const TAPI_BAS := 0.13           # de combien il s'abaisse alors, en hauteurs de patte (en plus de l'affût)
var _haut_sale := false
static var _ombre_tex: ImageTexture
static var _vue_image := -1
static var _vue := Rect2()
static var _cercle := PackedVector2Array()


func preparer(e: Dictionary, r: String, j, biome: String) -> void:
	jeu = j
	lignee = e["lignee"]
	id = str(e["id"])
	nom = Donnees.nom_court(lignee)
	role = r
	masse = float(e["masse"])
	var plan: Dictionary = lignee.get("plan", {})
	# (sa taille à l'écran : celle du bestiaire de Lisière, qui se lit en jouant)
	largeur = float(e["largeur"]) if e.has("largeur") else Bestiaire.largeur_de(masse, Bestiaire.est_chasseur(plan))
	pv_max = 8.0 + 22.0 * log(masse + 1.0) / log(10.0)
	pv = pv_max
	vitesse = 45.0 + 15.0 * float(plan.get("vitesse_rel", 4.0))
	flair = 90.0 + 230.0 * float(plan.get("perception", 0.5))
	audace = float(plan.get("temperament", 0.3))
	profil = Profil.de(plan) if role == "proie" or role == "rodeur" else {}
	cerveau = Cerveau.pour(self)
	if role == "noire":
		# (chaque cicatrice gardée du collet ralentit sa charge : scripts/noire_collet.gd)
		vitesse = R.NOIRE_VITESSE * (1.0 - R.NOIRE_CICATRICE_FREIN * float(int(plan.get("cicatrices", 0))))
	# (ses empreintes : assez grande pour qu'on les voie, et des pattes pour les faire ; un chasseur marque plus longtemps)
	var forme_ := str(plan.get("corps", {}).get("forme", "")) if typeof(plan.get("corps", {})) == TYPE_DICTIONARY else ""
	if role != "echo" and largeur >= 58.0 and forme_ in ["quadrupede", "bipede", "oiseau"]:
		_trace_pas = largeur * (0.46 if forme_ == "quadrupede" else 0.36)
		_trace_taille = largeur * 0.05
		_trace_duree = 45.0 if role == "proie" else 150.0
		_trace_genre = 0 if forme_ == "quadrupede" else 1
		if role == "noire":
			_trace_pas = largeur * 0.2
			_trace_taille = largeur * 0.052
			_trace_duree = 420.0
			_trace_genre = 2
	if role != "echo" and role != "noire":
		# (son audace à elle, tirée une fois : plus hardie que les siennes, elle craint moins et ose plus ; l'essai la fixe)
		ecart = clampf(float(e["ecart"]) if e.has("ecart") else randfn(0.0, 1.0), -2.5, 2.5)
		_apprendre(e.get("memoire", {}))
	_poids = clampf(log(maxf(masse, 0.2) / 0.2) / log(1500.0), 0.0, 1.0)
	_lourd = _poids
	if role == "noire":
		# (elle pèse, mais elle est vive : ses pas, ses ressorts, ses demi-tours sont ceux d'une bête deux fois plus légère)
		_poids = 0.56
	_sens = 1.0 if randf() < 0.5 else -1.0
	var k = plan.get("corps", {}).get("couleurs", {}).get("robe", [])
	if typeof(k) == TYPE_ARRAY and k.size() >= 3:
		robe = Color8(int(k[0]), int(k[1]), int(k[2]))
	_fin = j == null or str(j.qualite) != "mobile"
	var y: Array = Orvane.yeux(id, biome)
	if not y.is_empty():
		oeil = y[0]
		_a_oeil = true
	# la bête dessinée par Lisière d'après son plan de corps (scripts/bestiaire.gd) ; à défaut (une forme qu'on ne sait pas encore
	# dessiner), sa planche d'Orvane (le squelette tiré de la planche : le corps, la tête à part, chaque patte)
	_sq = Bestiaire.lire(lignee, largeur)
	if _sq.is_empty():
		_sq = Squelette.lire(id + "|" + biome, Orvane._silhouette(id, biome), largeur)
	else:
		robe = Bestiaire.tons(plan)["robe"]
		_a_oeil = not _sq["yeux"].is_empty()
		if _a_oeil:
			# (son œil, là où Lisière l'a dessiné, dans le cadre que lit point_oeil)
			var y0: Vector3 = _sq["yeux"][0]
			var k170 := largeur / 170.0
			oeil = Vector3(85.0 + y0.x / k170, 86.0 + y0.y / k170, y0.z / k170 / 1.25)
	_oeil_local = Vector2((oeil.x - 85.0), (oeil.y - 86.0)) * largeur / 170.0
	_oeil_rayon = maxf(1.2, oeil.z * largeur / 170.0 * 1.25)
	if not _sq.is_empty():
		_monter()
		# (le genre de ses empreintes : celui de son pied — un sabot, des coussinets, des griffes, une main)
		if _trace_pas > 0.0 and role != "noire" and _trace_genre == 0 and not _sq["pattes"].is_empty():
			_trace_genre = int(PIEDS.get(str(_sq["pattes"][0].get("pied_genre", "")), 0))
		for i in _p_pts.size():
			_trace_ou.append(Vector2(INF, INF))
			# (la Noire : la patte que prend le collet ; à deux cicatrices, elle en boite)
			if role == "noire" and _p_devant[i] and not _p_loin[i]:
				_prise_i = i
				if int(plan.get("cicatrices", 0)) >= 2:
					_boite_i = i
	regard = 1.0 if randf() < 0.5 else -1.0
	_face = regard
	_souffle = randf() * TAU
	_phase = randf()
	_cligne_t = randf_range(0.5, 5.0)
	_q_attente = randf_range(1.0, 5.0)
	if role == "echo":
		modulate = Color(1.0, 1.0, 1.0, 0.0)


# ce que sa population a appris des joueurs (Orvane.dispositions : mefiance, habituation, traque, attrait, neophobie,
# agressivite), puis ce qu'elle en a retenu, elle (Orvane.individu, à son écart d'audace) : dans un troupeau qui fuit, la plus
# hardie peut faire front. La première nuit, ce qui la rend dangereuse ne compte que pour moitié : qui s'éveille dans un lieu que
# d'autres ont rendu hostile a une nuit pour le comprendre.
func _apprendre(m) -> void:
	if typeof(m) != TYPE_DICTIONARY or m.is_empty():
		return
	memoire = m
	if ecart != 0.0:
		m = Orvane.individu(m, ecart)
	crainte = clampf(float(m.get("mefiance", 0.0)), 0.0, 1.0)
	confiance = clampf(float(m.get("habituation", 0.0)), 0.0, 1.0)
	traque = clampf(float(m.get("traque", 0.0)), 0.0, 1.0)
	# (une bête qui craint les joueurs ne vient pas les voir)
	attrait = clampf(float(m.get("attrait", 0.0)), 0.0, 1.0) * (1.0 - crainte)
	peur_feu = clampf((float(m.get("neophobie", 0.5)) - 0.5) * 2.0, -1.0, 1.0)
	agressivite = clampf(float(m.get("agressivite", 0.0)), 0.0, 1.0)
	attitude = str(m.get("attitude", ""))
	if jeu != null and "nuits" in jeu and int(jeu.nuits) == 0:
		traque *= 0.5
		agressivite *= 0.5
		peur_feu = maxf(peur_feu, peur_feu * 0.5)
	# (son audace : celle de son plan, que la traque enhardit et que la crainte rabat)
	if traque > 0.0 or crainte > 0.0:
		audace = clampf(audace + 0.35 * traque - 0.35 * crainte, 0.0, maxf(audace, 0.95))


func _monter() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER_ENCRE
	_mat.set_shader_parameter("hauteur", maxf(4.0, -float(_sq["haut"])))
	_mat.set_shader_parameter("fin", _fin)
	_mat.set_shader_parameter("couleur_encre", P.ENCRE)
	_mat.set_shader_parameter("couleur_eclat", P.PAPIER.lightened(0.55))
	_mat.set_shader_parameter("couleur_echo", P.ECHO)
	if role == "echo":
		_mat.set_shader_parameter("echo", 1.0)
		_traine = Calque.new()
		_traine.peindre = _peindre_traine
		_traine.material = _mat
		add_child(_traine)
	_pivot = Node2D.new()
	add_child(_pivot)
	var avec_pattes: bool = not _sq["sans_pattes"]
	_H = _sq["jambe"]
	_c = _sq["centre"]
	_ventre = _sq["ventre"]
	_sans = _sq["sans_pattes"]
	_n_cote = 0 if _sq["pattes"].is_empty() else int(_sq["pattes"][0]["n_cote"])
	# ce que le poids change : une patte lourde se tend davantage avant que le dos ne descende, la cadence plafonne plus bas
	_etire = lerpf(0.02, 0.05, _poids)
	_f_max = lerpf(5.2, 3.0, _poids) * (1.0 if _fin else 0.82)
	_f_pose = lerpf(2.6, 1.4, _poids)
	_f_course = minf(_f_max, 2.3 / sqrt(maxf(_H, 2.0) / 18.0))
	var hanches := 0.0
	for p in _sq["pattes"]:
		hanches += p["pts"][0].x
	if not _sq["pattes"].is_empty():
		hanches /= _sq["pattes"].size()
	var s_max := INF
	for p in _sq["pattes"]:
		var pts: PackedVector2Array = p["pts"]
		var n := pts.size() - 1
		var l1: float = p["l1"]
		var l2: float = p["l2"]
		var portee: float = p["portee"]
		_p_pts.append(pts)
		_p_rel.append(p["rel"])
		_p_l1.append(l1)
		_p_l2.append(l2)
		_p_plie.append(p["plie"])
		_p_ang.append(p["ang_bas"])
		_p_portee.append(portee)
		_p_loin.append(p["loin"])
		# (devant : sa hanche est en avant du milieu des hanches ; c'est ce qui fait rouler le dos)
		_p_devant.append(pts[0].x > hanches)
		_p_ang0.append((pts[1] - pts[0]).angle())
		# une patte dessinée presque repliée sur elle-même (un insecte) : sa cuisse ne s'écarte guère de son repos
		var mou := (portee - absf(l1 - l2)) / maxf(l1 + l2 - absf(l1 - l2), 0.01)
		_p_lim.append(lerpf(0.4, 1.2, smoothstep(0.05, 0.3, mou)))
		_p_jeu.append(0.25 * (1.0 - smoothstep(0.05, 0.3, mou)))
		var atteint := maxf(portee, 0.985 * (l1 + l2)) * (1.0 + _etire)
		_p_atteint.append(atteint)
		var hy := (pts[n].y - pts[0].y) * 0.75
		s_max = minf(s_max, 2.0 * (sqrt(maxf(atteint * atteint - hy * hy, 0.0)) - absf(pts[n].x - pts[0].x)))
		_p_dec.append(0.0)
		_p_hate.append(0.0)
		_p_off.append(0.0)
		_p_dep.append(0.0)
		_p_lev.append(0.0)
		_p_pose.append(1)
		_p_etire.append(1.0)
		# (ses morceaux ; à trois os, ce qu'il faut pour que le jarret plie : voir _ik3)
		var seg := PackedFloat32Array()
		for k in n:
			seg.append(maxf(pts[k].distance_to(pts[k + 1]), 0.01))
		_p_seg.append(seg)
		var trois: bool = pts.size() == 4 and int(p.get("n_cote", 2)) <= 2
		_p_trois.append(trois)
		var dernier := pts[n] - pts[n - 1]
		_p_ang3.append(dernier.angle())
		_p_ang_hp.append((pts[n] - pts[0]).angle())
		_p_plie2.append(signf((pts[1] - pts[0]).cross(pts[2] - pts[0])) if trois else 0.0)
		# (un long pied posé à plat — un sauteur — reste à plat tant qu'il porte ; un canon dressé suit la patte à moitié)
		_p_suit3.append(0.12 if absf(dernier.y) < absf(dernier.x) * 0.7 else 0.5)
		var tour := wrapf(dernier.angle() - (pts[n - 1] - pts[n - 2]).angle(), -PI, PI) if trois else 0.0
		_p_tour3.append(signf(tour) if absf(tour) > 0.12 else 0.0)
	_s_max = maxf(_H * 0.5, s_max) if s_max < INF else _H
	if avec_pattes:
		_loin = Calque.new()
		_loin.peindre = _peindre_loin
		_loin.material = _mat
		_pivot.add_child(_loin)
	# (la queue, quand Lisière l'a dessinée à part : derrière le corps ; une bande de peau qui plie autour de sa racine)
	if not _sq.get("queue", {}).is_empty():
		_monter_queue(_sq["queue"])
	sprite = _calque_sprite(_sq["corps"])
	if avec_pattes:
		_pres = Calque.new()
		_pres.peindre = _peindre_pres
		_pres.material = _mat
		_pivot.add_child(_pres)
	if not _sq["dessus"].is_empty():
		_dessus = _calque_sprite(_sq["dessus"])
	if not _sq["tete"].is_empty():
		if _sq.has("plus"):
			# (la Noire : sa mâchoire, derrière sa tête ; cachée tant que sa gueule est fermée)
			_machoire = _calque_sprite(_sq["plus"]["machoire"])
			_machoire.visible = false
		_tete = _calque_sprite(_sq["tete"])
		# (jusqu'où la tête descend pour brouter : le museau vers le sol, sans tordre le cou)
		var rt: Rect2 = _sq["tete"]["rect"]
		var pv_t: Vector2 = _sq["tete"]["pivot"]
		var museau := Vector2(rt.end.x, rt.position.y + rt.size.y * 0.55) - pv_t
		var bas := clampf((-_H * 0.12 - pv_t.y) / maxf(museau.length(), 1.0), -1.0, 1.0)
		_broute_rot = clampf(asin(bas) - museau.angle(), 0.22, 0.6)
		# (ce qui manque encore, ce sont les épaules qui le donnent : elle s'incline)
		var reste := -(pv_t.y + museau.rotated(_broute_rot).y) - _H * 0.12
		_broute_penche = clampf(reste / maxf(pv_t.x + museau.x - _c.x, _H * 0.5), 0.03, 0.15)
	if _sq.has("plus"):
		# (la Noire endormie : son corps roulé, par-dessus le reste ; et l'axe de son museau, qui pique sur sa planche)
		_roulee = _calque_sprite(_sq["plus"]["roulee"])
		_roulee.visible = false
		var axe: Vector2 = _sq["reperes"]["axe"]
		_oeil_axe = axe.angle()
	_haut = Calque.new()
	_haut.peindre = _peindre_haut
	add_child(_haut)
	if avec_pattes:
		_decalages()
		for p in _sq["pattes"]:
			_pieds.append(p["pts"])
			_rot_pieds.append(0.0)
	else:
		_mat.set_shader_parameter("onde_vagues", 1.2 if largeur < 60.0 else 1.6)


func _calque_sprite(c: Dictionary) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = c["tex"]
	s.centered = false
	s.offset = c["pos"] * 2.0
	s.scale = Vector2(0.5, 0.5)
	s.material = _mat
	_pivot.add_child(s)
	return s


# la queue : son dessin, coupé en tranches le long de son axe (de sa racine vers son bout) ; chaque tranche tourne autour de
# la racine, le bout plus que la base : elle plie, elle ne pivote pas comme un bâton. Une seule image, un seul appel de dessin.
func _monter_queue(c: Dictionary) -> void:
	var rect: Rect2 = c["rect"]
	_q_pivot = c.get("pivot", Vector2(rect.end.x, rect.get_center().y))
	var vers := rect.get_center() - _q_pivot
	_q_axe = vers.normalized() if vers.length() > 1.0 else Vector2.LEFT
	var orth := _q_axe.orthogonal()
	var t0 := 0.0
	var t1 := 1.0
	var s0 := 0.0
	var s1 := 0.0
	var r := rect.grow(1.5)
	for k in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		var d: Vector2 = k - _q_pivot
		t0 = minf(t0, d.dot(_q_axe))
		t1 = maxf(t1, d.dot(_q_axe))
		s0 = minf(s0, d.dot(orth))
		s1 = maxf(s1, d.dot(orth))
	_q_long = maxf(4.0, t1)
	# (une queue longue et fine fouette ; un moignon ne fait que frémir)
	_q_souple = clampf((_q_long / maxf(2.0, s1 - s0) - 0.6) / 2.2, 0.2, 1.0)
	var n := 6 if _fin else 3
	if role == "noire":
		# (la sienne est longue et balaie large : plus de tranches, pour qu'elle plie sans se casser ; toujours un seul appel)
		n = 12 if _fin else 6
	var uv := PackedVector2Array()
	var pos: Vector2 = c["pos"]
	var tri: Array = []
	for k in n + 1:
		var t := lerpf(t0, t1, float(k) / n)
		for s in [s0, s1]:
			var v: Vector2 = _q_pivot + _q_axe * t + orth * s
			_q_repos.append(v)
			uv.append((v - pos) * 2.0)
		_q_t.append(clampf(t / _q_long, 0.0, 1.0))
		if k < n:
			var a := 2 * k
			tri.append(PackedInt32Array([a, a + 1, a + 3]))
			tri.append(PackedInt32Array([a, a + 3, a + 2]))
	_q_pts = _q_repos.duplicate()
	_queue = Polygon2D.new()
	_queue.texture = c["tex"]
	_queue.polygon = _q_repos
	_queue.uv = uv
	_queue.polygons = tri
	_queue.material = _mat
	_pivot.add_child(_queue)


# la phase de chaque patte dans le cycle (0 à 1), pour chaque allure. Une patte se pose quand le cycle passe par 1 − sa phase.
#  - le pas : à quatre pattes, l'arrière puis l'avant du même côté (au trot chez une bête légère : les diagonales ensemble ; au
#    pas chez une lourde : une patte après l'autre) ; à six, en trépied ; à deux, en alternance ;
#  - l'affût : une patte après l'autre ;
#  - le galop : les deux arrière, puis les deux avant (presque ensemble chez une proie qui bondit, étalés chez un chasseur).
func _decalages() -> void:
	var chasse := role != "proie"
	# (une bête légère trottine, une lourde marche)
	var suit := lerpf(0.42, 0.27, smoothstep(0.25, 0.75, _poids))
	if chasse:
		_g_foulee = lerpf(1.25, 1.12, _poids)
		_g_appui = 0.3
		_g_arc = lerpf(0.22, 0.1, _poids)
		_g_tangage = lerpf(0.09, 0.055, _poids)
	else:
		_g_foulee = lerpf(1.2, 1.0, _poids)
		_g_appui = 0.27
		_g_arc = lerpf(0.5, 0.2, _poids)
		_g_tangage = lerpf(0.14, 0.08, _poids)
	for p in _sq["pattes"]:
		var rg: int = p["rang"]
		var n: int = p["n_cote"]
		var loin: bool = p["loin"]
		var a := 0.0
		var b := 0.0
		var c := 0.0
		if n == 1:
			a = 0.5 if loin else 0.0
			b = a
			c = a
		elif n == 2:
			var cote := 0.5 if loin else 0.0
			if rg == 0:
				a = fposmod(1.0 - suit - cote, 1.0)
				b = fposmod(0.75 - cote, 1.0)
				c = 1.0 - ((0.4 if loin else 0.52) if chasse else (0.5 if loin else 0.56))
			else:
				a = fposmod(1.0 - cote, 1.0)
				b = a
				c = 0.0 if loin else 1.0 - (0.11 if chasse else 0.05)
		else:
			a = 0.5 * float((rg + (1 if loin else 0)) % 2)
			b = fposmod(float(rg) * 0.2 + (0.5 if loin else 0.0), 1.0)
			c = a
		_dec_pas.append(a)
		_dec_affut.append(b)
		_dec_bond.append(c)


# (la Noire) où est le pied de cette patte, dans le monde (là où ses pattes l'ont mis ; hors de l'écran, où elles ne se
# posent pas une à une, sous son épaule)
func _pied_dans_le_lieu(i: int) -> Vector2:
	var cote := regard
	if _pivot != null and _pivot.scale.x != 0.0:
		cote = signf(_pivot.scale.x)
	if _a_l_ecran and i >= 0 and i < _pieds.size() and _pieds[i] != null and _pieds[i].size() > 0:
		var pied: Vector2 = _pieds[i][_pieds[i].size() - 1]
		return position + Vector2(pied.x * cote, pied.y)
	return position + Vector2(0.15 * largeur * cote, 0.0)


# (la Noire) où est sa patte de devant, celle que prend le collet, dans le monde : le filin s'y tend (scripts/collet_dessin.gd)
func pied_pris() -> Vector2:
	return _pied_dans_le_lieu(_prise_i)


# (la Noire) une de ses pattes de devant est-elle posée dans ce rond du sol (son milieu, ses demi-axes) ? Celle de notre côté
# d'abord. C'est alors celle-là que le collet prend (scripts/noire_collet.gd)
func pose_la_patte_dans(centre: Vector2, rx: float, ry: float) -> bool:
	var devant: Array = []
	for i in _p_pts.size():
		if _p_devant[i]:
			if _p_loin[i]:
				devant.append(i)
			else:
				devant.push_front(i)
	if devant.is_empty() or not _a_l_ecran:
		var q0: Vector2 = pied_pris() - centre
		return absf(q0.x) < rx and absf(q0.y) < ry
	for i in devant:
		if i < _p_pose.size() and _p_pose[i] == 1 and _p_lev[i] < 1.0:
			var q: Vector2 = _pied_dans_le_lieu(i) - centre
			if absf(q.x) < rx and absf(q.y) < ry:
				_prise_i = i
				return true
	return false


# où brille son œil, dans le monde : il suit la tête, le pas, le souffle, le retournement
func point_oeil() -> Vector2:
	if _pivot == null:
		return position + Vector2(_oeil_local.x * regard, _oeil_local.y)
	if _roulee != null and _roulee.visible and _roulee.self_modulate.a > 0.6:
		# (la Noire endormie : l'œil clos de son corps roulé)
		var o: Vector2 = _sq["reperes"]["oeil_roulee"]
		return position + _pivot.transform * o
	return position + _pivot.transform * (_t_corps * (_t_tete * _oeil_local))


func rayon_oeil() -> float:
	var r := maxf(1.3, _oeil_rayon)
	if _pivot != null:
		r *= 0.55 + 0.45 * absf(_pivot.scale.x)
	return r


# la Noire, de face (de_face) : son autre œil, là où sa tête le porte — plus loin, plus petit, à demi caché par le chanfrein ;
# (x et y dans le monde, son rayon). Une bête qui n'en a qu'un de dessiné : le même que point_oeil et rayon_oeil.
func oeil_loin() -> Vector3:
	var p := point_oeil()
	var r := rayon_oeil()
	if _pivot != null and _sq.get("yeux", []).size() > 1 and not (_roulee != null and _roulee.visible and _roulee.self_modulate.a > 0.6):
		var y1: Vector3 = _sq["yeux"][1]
		p = position + _pivot.transform * (_t_corps * (_t_tete * Vector2(y1.x, y1.y)))
		r *= y1.z / maxf(_oeil_rayon, 0.01)
	return Vector3(p.x, p.y, r)


# vers où pointe son museau, dans le monde : la lueur de son œil s'effile de ce côté (scripts/yeux.gd)
func axe_oeil() -> Vector2:
	if _pivot == null:
		return Vector2(regard, 0.0)
	return (_pivot.transform * (_t_corps * _t_tete)).basis_xform(Vector2.from_angle(_oeil_axe)).normalized()


# sa paupière : 1, l'œil ouvert ; 0, fermé (elle cligne, elle ferme l'œil sous un coup, elle meurt). La nuit, la lueur s'éteint.
func paupiere() -> float:
	if _mort >= 0.0:
		return 1.0 - smoothstep(0.1, 0.38, _mort)
	var o := 1.0
	if _cligne >= 0.0:
		var t := _cligne / _cligne_d
		o = 1.0 - smoothstep(0.0, 0.3, t) * (1.0 - smoothstep(0.5, 1.0, t))
	return minf(minf(o, 1.0 - yeux_clos), 1.0 - smoothstep(0.3, 0.75, _derobe))


func blesser(n: float, depuis: Vector2) -> void:
	if not _du_ciel:
		endormie = 0.0
	if pv <= 0.0:
		return
	if terree > 0.5 and not _du_ciel:
		# (au fond de son terrier : rien ne l'atteint ; scripts/profil.gd)
		return
	pv -= n
	var recul := (position - depuis).normalized() * 10.0
	position += recul
	# (le recul se voit : le corps glisse en arrière, au lieu de sauter ; et ce n'est pas une vitesse)
	_avant += recul
	_recul -= recul
	_eclat = 1.0
	# (elle s'écrase sous le coup : une bête lourde encaisse)
	_ressort_v -= 0.19 * lerpf(22.0, 13.0, _poids) * (1.0 - 0.3 * _poids)
	_derobe = 1.0
	_depuis_coup = 0.0
	# (sa queue claque)
	_q_av += 7.0 * (1.0 if randf() < 0.5 else -1.0)
	if role == "noire":
		# (elle ne tombe pas : elle encaisse ; noire.gd compte ce qu'elle a pris cette nuit, et la retire quand c'est trop)
		pv = pv_max
		if not _du_ciel and jeu != null and jeu.get("noire") != null:
			jeu.noire.frappee(n)
		return
	if pv <= 0.0:
		# (hors du groupe tout de suite, pour qu'un second coup ne la tue pas deux fois ; elle tombe, puis s'efface)
		remove_from_group("betes")
		if _du_ciel:
			# (la foudre ou l'incendie : ce n'est pas une chasse, rien n'est compté)
			jeu.bete_foudroyee(self)
		else:
			jeu.bete_tuee(self)
		_mourir(depuis)
		return
	if not _du_ciel:
		touchee = true
	match role:
		"proie":
			# (agressive et de taille, elle se retourne sur qui la frappe, tant qu'il lui reste de la force ; sinon elle fuit)
			if agressivite >= FRONT_SEUIL and masse >= FRONT_MASSE and pv > pv_max * lerpf(0.3, 0.6, crainte):
				_charger_de_front()
			elif not profil.is_empty():
				# (le monde test : elle charge ou gagne son refuge, d'après sa lignée ; scripts/profil.gd)
				Profil.frappee(self, depuis)
				if cerveau != null:
					cerveau.secouee()
			else:
				_fuir(depuis, 4.0 * (1.0 + 0.6 * crainte))
		"rodeur":
			# (craintif, il ne se retourne que s'il lui reste presque toute sa force ; agressif, même entamé)
			if masse >= 4.0 and pv > pv_max * (lerpf(0.4, 0.75, crainte) - 0.25 * agressivite):
				_charger()
			else:
				_fuir(depuis, 4.0)
		"chasseur":
			# (craintif, il lâche prise plus tôt, plus souvent, plus longtemps ; traqueur, il revient ; agressif, il ne lâche pas)
			if pv < pv_max * lerpf(0.4, 0.7, crainte) * (1.0 - 0.5 * agressivite) or randf() < lerpf(0.25, 0.6, crainte) * (1.0 - traque) * (1.0 - agressivite):
				_fuir(depuis, maxf(1.0, 2.5 + 4.0 * crainte - 1.2 * traque))
			elif _poste_feu != null and is_instance_valid(_poste_feu) and _af != Affut.RIEN and _af != Affut.CHANGE and position.distance_to(depuis) > 90.0:
				# (touché de loin, à son affût — un galet venu du feu : il ne reste pas là à en attendre un autre. Il se détourne,
				# on le perd, et il reparaît ailleurs)
				_prendre_poste(_poste_feu, true)


# la foudre, l'incendie : elle est blessée, mais personne ne l'a chassée
func foudroyer(n: float, depuis: Vector2) -> void:
	_du_ciel = true
	blesser(n, depuis)
	_du_ciel = false


# quelque chose l'effraie là-bas (la foudre qui tombe) : une proie s'enfuit, un chasseur recule un moment
func effrayer(depuis: Vector2, duree: float) -> void:
	if pv <= 0.0 or role == "echo" or role == "noire":
		return
	if tenue():
		# (sa bête, tenue en licol ou au piquet, ne s'enfuit pas. Dans la lumière d'un feu, elle est à l'abri : elle tressaille,
		# sans plus ; ailleurs, elle fait un écart, au bout de sa longe, et se reprend)
		if jeu != null and jeu.feu_qui_protege(position) != null:
			_tressaillir()
		else:
			_fuir(depuis, minf(duree, ECART))
		return
	_fuir(depuis, duree if role != "chasseur" else duree * 0.6)


# sa lignée s'est faite au feu, ici : le carnet le dit (« le feu ne l'effraie plus », scripts/donnees.gd, dire_memoire). C'est
# ce que sa population a appris, pas son audace à elle : montée, elle souffre la torche (scripts/elevage.gd)
func faite_au_feu() -> bool:
	return (0.5 - float(memoire.get("neophobie", 0.5))) * 2.0 > Donnees.SEUIL_DIT


# la bête apprivoisée, tenue : sa longe dans la main de la veilleuse, ou nouée à un piquet (scripts/elevage.gd)
func tenue() -> bool:
	return role == "compagne" and not montee and longe != null


# elle tressaille, sur place : son corps se tasse, sa queue bat (une fois de temps en temps, même si la chose dure)
func _tressaillir() -> void:
	if _tressailli > 0.0:
		return
	_tressailli = 2.5
	_ressort_v -= 0.08 * lerpf(22.0, 13.0, _poids)
	_q_av += 4.0 * (1.0 if randf() < 0.5 else -1.0)


# la Noire sursaute (une gerbe d'étincelles, un coup) : son corps se tasse, sa tête part en arrière, sa queue claque
func sursauter() -> void:
	_ressort_v -= 2.6
	_derobe = maxf(_derobe, 0.4)
	_tic = -0.22
	_q_av += 7.0 * _sens
	if _cligne < 0.0:
		_cligne = 0.0


# une bûche dans un feu de camp, une gerbe d'étincelles : une population qui craint le feu recule un moment
func gerbe(feu) -> void:
	if role == "noire":
		# (elle ne fuit pas : elle sursaute et s'écarte d'un pas ; noire.gd)
		if pv > 0.0 and ordre != "dort" and position.distance_to(feu.position) < feu.rayon() * 1.7:
			sursauter()
			jeu.noire.gerbe()
		return
	# (sa bête : le feu est son abri, quoi que sa population en pense ; une bûche ne lui fait rien, et rien n'est compté)
	if role == "compagne":
		return
	# (posté devant ce feu, il voit la gerbe d'aussi loin qu'il se tient)
	if pv <= 0.0 or role == "echo" or peur_feu <= 0.2 or (position.distance_to(feu.position) > feu.rayon() * 1.3 and _poste_feu != feu):
		return
	effrayer(feu.position, 1.0 + 2.5 * peur_feu)
	_effaroucher("feu")


# un feu de camp, la torche l'ont arrêtée sans lui faire de mal : Orvane le retiendra, une fois par bête et par nuit (le jour
# du jeu ne change qu'à l'aube)
func _effaroucher(moyen: String) -> void:
	if jeu == null or _effarouchee == int(jeu.jour):
		return
	_effarouchee = int(jeu.jour)
	jeu.bete_effarouchee(self, moyen)


# un assaut sur la veilleuse, compté une fois : une série de morsures n'en fait qu'un, la charge d'un rôdeur aussi, qu'elle morde
# ou non ; il faut REARME secondes sans mordre pour qu'une morsure en ouvre un autre
func _assaillir(duree: float) -> void:
	if _assaut <= 0.0 and jeu != null:
		jeu.bete_attaque(self)
	_assaut = maxf(_assaut, duree)


# le rôdeur charge (plus longtemps s'il traque)
func _charger() -> void:
	_changer("attaque", 6.0 + 4.0 * traque)
	_assaillir(_duree)


# une proie qui fait front charge (plus longtemps si elle est plus agressive) : un assaut, comme celui d'un rôdeur
func _charger_de_front() -> void:
	_changer("attaque", 3.0 + 4.0 * agressivite)
	_assaillir(_duree)


# à quelle distance de la veilleuse une proie qui fait front charge : une part de sa distance de fuite, d'autant plus grande
# qu'elle est agressive (50 pixels au moins, 200 au plus)
func _portee_front() -> float:
	return clampf(_distance_fuite(true) * (0.3 + 0.5 * agressivite), 50.0, 200.0)


# elle s'en va (trop loin, à l'aube) frappée par la veilleuse et en vie : une blessure, dont sa population se souviendra
func _exit_tree() -> void:
	if touchee and pv > 0.0 and jeu != null and is_instance_valid(jeu):
		touchee = false
		jeu.bete_echappee(self)


func _mourir(depuis: Vector2) -> void:
	etat = "mort"
	_mort = 0.0
	_retenu = false
	_cote_chute = 1.0 if position.x >= depuis.x else -1.0
	if _pivot == null:
		queue_free()
		return
	for i in 12:
		_miettes.append(Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf()))


# un écho qui se défait (il a traversé la veilleuse) : il se dissipe, puis s'en va
func dissiper() -> void:
	remove_from_group("betes")
	if _dissipe < 0.0:
		_dissipe = 0.0


func _changer(e: String, duree: float) -> void:
	etat = e
	_t = 0.0
	_duree = duree


func _fuir(depuis: Vector2, duree: float) -> void:
	_fuite_de = depuis
	_suit = false
	_changer("fuit", duree)


func _process(delta: float) -> void:
	if jeu == null or jeu.joueur == null or jeu.en_pause:
		return
	if _mort >= 0.0 or _dissipe >= 0.0:
		# (morte, ou un écho qui se défait : plus rien qu'elle-même)
		_finir(delta)
		return
	if conduite:
		_conduire(delta)
	_animer(delta)
	_redessiner()


# sa conduite, cette image (l'essai l'appelle aussi tout droit, pour la jouer sans attendre)
func _conduire(delta: float) -> void:
	_t += delta
	_morsure = maxf(0.0, _morsure - delta)
	_assaut = maxf(0.0, _assaut - delta)
	# (les herbes : le poison la ronge ; l'herbe à dormir la couche, les yeux clos, jusqu'à ce qu'elle passe ou qu'on la frappe)
	if empoisonnee > 0.0 and pv > 0.0:
		empoisonnee -= delta
		_du_ciel = true
		blesser(pv_max * delta / R_POISON, position + Vector2(regard, 0.0))
		_du_ciel = false
		if pv <= 0.0:
			return
	if endormie > 0.0:
		endormie -= delta
		couchee = move_toward(couchee, 1.0, delta * 1.4)
		yeux_clos = move_toward(yeux_clos, 1.0, delta * 2.0)
		mange = move_toward(mange, 0.0, delta * 3.0)
		if endormie <= 0.0:
			maison = position
			_changer("repos", 2.0)
		return
	if role != "noire" and (couchee > 0.0 or yeux_clos > 0.0):
		couchee = move_toward(couchee, 0.0, delta * 1.6)
		yeux_clos = move_toward(yeux_clos, 0.0, delta * 2.5)
	match role:
		"proie":
			_proie(delta)
		"rodeur":
			_rodeur(delta)
		"chasseur":
			_chasseur(delta)
		"echo":
			_echo(delta)
			_process_sillage(delta)
		"noire":
			_noire(delta)
		"compagne":
			_compagne(delta)


func _aller(vers: Vector2, v: float, delta: float) -> void:
	var d := vers - position
	var l := d.length()
	if l < 1.5:
		return
	# (la boue, l'eau, la neige la freinent aussi : moins une bête légère)
	if jeu != null and role != "echo":
		v *= float(jeu.allure_sol(position, masse))
	var pas := d / l * minf(l, v * delta)
	position += pas
	# (elle ne se retourne que si elle va vraiment de l'autre côté : pas à chaque pas de travers, quand elle monte ou descend)
	if absf(pas.x) > 0.02 and (signf(pas.x) == regard or absf(pas.x) > 0.3 * pas.length()):
		regard = signf(pas.x)
	if jeu != null and jeu.monde != null and jeu.monde.ouvert:
		# (un lieu sans bord : celle qu'on a laissée loin derrière s'en va)
		if role != "echo" and role != "noire" and role != "compagne" and etat != "mort" and jeu.joueur != null and position.distance_to(jeu.joueur.position) > 2600.0:
			queue_free()
		elif role != "echo" and jeu.monde.carte != null:
			position = jeu.monde.carte.retenir(position)
	else:
		position = Vector2(clampf(position.x, -R.DEMI, R.DEMI), clampf(position.y, -R.DEMI, R.DEMI))


func _errer(delta: float) -> void:
	if etat == "repos":
		if _t > _duree:
			_cible = maison + Vector2.from_angle(randf() * TAU) * randf_range(30.0, 190.0)
			if not profil.is_empty():
				# (près des siennes, aux buissons : d'après sa vie sociale et sa quête ; scripts/profil.gd)
				_cible = Profil.ou_aller(self, _cible)
			_changer("marche", randf_range(2.0, 6.0))
			_suivre()
	else:
		_aller(_cible, vitesse * (0.5 if _suit else 0.3), delta)
		if _t > _duree or position.distance_to(_cible) < 4.0:
			if _suit:
				maison = position
			_changer("repos", randf_range(1.0, 4.0))


# la mémoire : un rôdeur qui traque suit la veilleuse de loin, hors de portée de sa charge ; une bête que les joueurs attirent
# vient voir, juste hors de sa distance de fuite. Deux à la fois, pas plus : qu'on puisse les reconnaître. Elle reste de son
# côté (elle ne traverse pas la veilleuse), et n'entre jamais d'elle-même à portée de coup.
func _suivre() -> void:
	_suit = false
	var envie := 0.5 * attrait
	if role == "rodeur":
		envie = maxf(envie, 0.6 * traque)
	var j = jeu.joueur
	var d: Vector2 = position - j.position
	if envie <= 0.0 or d.length() > 900.0 or randf() >= envie:
		return
	var deja := 0
	for b in get_tree().get_nodes_in_group("betes"):
		if b != self and b._suit:
			deja += 1
	if deja >= 2:
		return
	var loin := randf_range(180.0, 260.0) if role == "rodeur" else _distance_fuite(true) + randf_range(30.0, 80.0)
	_cible = j.position + Vector2.from_angle(d.angle() + randf_range(-0.6, 0.6)) * loin
	_suit = true
	_duree = clampf(position.distance_to(_cible) / maxf(vitesse * 0.5, 1.0), 2.0, 8.0)


# à quelle distance de la veilleuse une proie s'enfuit : à son flair (un peu plus de la moitié si la veilleuse ne bouge pas).
# Craintive, de plus loin, mais jamais hors de l'écran (420 pixels) ; habituée, de plus près (60 au moins, si l'on marche vers
# elle), et qui ne bouge pas la voit venir brouter à ses pieds.
func _distance_fuite(en_marche: bool) -> float:
	# (la tête dans un appât, elle laisse venir : c'est là qu'on lui passe le licol ; scripts/elevage.gd)
	if mange > 0.6 and _tentation != null and is_instance_valid(_tentation) and str(_tentation.genre) == "appat":
		return 26.0
	if crainte <= 0.0 and confiance <= 0.0:
		return flair * (1.0 if en_marche else 0.55)
	if not en_marche:
		return flair * lerpf(0.55, 0.72, crainte) * (1.0 - confiance)
	var k := clampf(pow(1.8, crainte) * pow(0.55, confiance), 0.5, 1.8)
	return clampf(flair * k, minf(flair, 60.0), maxf(flair, 420.0))


func _loin_de(p: Vector2) -> Vector2:
	var d := position - p
	return position + (d.normalized() if d.length() > 0.01 else Vector2.RIGHT) * 240.0


func _proie(delta: float) -> void:
	var j = jeu.joueur
	var dj := position.distance_to(j.position)
	# (l'incendie : elle fuit ses flammes)
	var au_feu := false
	if jeu.incendie != null and jeu.incendie.brule():
		au_feu = etat == "fuit"
		if etat != "fuit":
			for f in jeu.incendie.foyers:
				if position.distance_to(f.position) < f.rayon() * 0.9:
					_fuir(f.position, 4.0)
					au_feu = true
					break
	# (le cerveau de sa lignée choisit ce qu'elle a l'intention de faire ; devant l'incendie, elle fuit sans réfléchir)
	if cerveau != null and not au_feu and cerveau.conduire(self, delta, dj):
		return
	# (dans le monde test, sa lignée a son comportement : son refuge, ce qu'elle fait acculée ; scripts/profil.gd)
	if not profil.is_empty() and Profil.proie(self, delta, dj):
		return
	# (l'agressivité : elle ne fuit plus. Elle charge ; ou elle s'est arrêtée, tournée vers la veilleuse, et gronde)
	if etat == "attaque":
		_aller(j.position, vitesse * 0.85, delta)
		_mordre_si_pres(dj)
		if _t > _duree:
			maison = position
			_changer("repos", 2.0)
		return
	if etat == "front":
		if absf(j.position.x - position.x) > 2.0:
			regard = signf(j.position.x - position.x)
		if masse >= FRONT_MASSE and Profil.charge_de_front(self):
			# (de taille à charger : si la veilleuse insiste, après le présage)
			if _t >= FRONT and dj < _portee_front():
				_charger_de_front()
		elif dj < (36.0 if profil.is_empty() else 36.0 + largeur * 0.3):
			# (trop petite : elle a tenu sa place jusqu'au bout, puis file)
			_fuir(j.position, randf_range(3.0, 5.0))
		# (la veilleuse a reculé : elle a tenu, et retourne à ce qu'elle faisait)
		if etat == "front" and dj > _distance_fuite(true) * 1.25:
			_changer("repos", 1.0)
		return
	if etat != "fuit" and dj < _distance_fuite(j.en_mouvement):
		if agressivite >= FRONT_SEUIL:
			_changer("front", 999.0)
			jeu.grognement(self, true)
			return
		_fuir(j.position, randf_range(3.0, 5.0) * (1.0 + 0.6 * crainte))
	if etat == "fuit":
		_aller(_loin_de(j.position if dj < 400.0 else _fuite_de), vitesse, delta)
		if _t > _duree:
			# (celle qui tient un domaine, qui a un terrier, y reviendra : scripts/profil.gd)
			if not Profil.revient(self):
				maison = position
			_changer("repos", 1.0)
	elif not _tentee(delta):
		_errer(delta)


# un appât, un carré de jardin où ça pousse : elle y vient manger, si rien ne l'inquiète (scripts/elevage.gd, scripts/jardin.gd)
func _tentee(delta: float) -> bool:
	_tentation_t -= delta
	if _tentation_t <= 0.0:
		_tentation_t = 1.0
		_tentation = jeu.tentation(self) if jeu.has_method("tentation") else null
	if _tentation == null or not is_instance_valid(_tentation):
		_tentation = null
		mange = move_toward(mange, 0.0, delta * 3.0)
		return false
	var vers: Vector2 = _tentation.position - position
	var pres := 12.0 + largeur * 0.22
	if vers.length() > pres + 4.0:
		mange = move_toward(mange, 0.0, delta * 3.0)
		_aller(_tentation.position - vers.normalized() * pres, vitesse * 0.35, delta)
	else:
		# (elle y est : la tête au sol)
		if absf(vers.x) > 2.0:
			regard = signf(vers.x)
		mange = move_toward(mange, 1.0, delta * 2.5)
		maison = position
		jeu.mangee(self, _tentation, delta)
	return true


# la bête apprivoisée : en selle, la veilleuse la mène ; « suis-moi », elle marche à ses côtés ; sinon elle reste là où on
# l'a laissée, et broute autour. Ce qui lui fait peur (le noir, la Noire) : scripts/elevage.gd, qui l'effraie (effrayer).
# Le feu ne lui fait pas peur : c'est son abri. Tenue, elle ne s'enfuit pas : ce qui l'effraie la mène au bout de sa longe.
func _compagne(delta: float) -> void:
	var j = jeu.joueur
	_tressailli = maxf(0.0, _tressailli - delta)
	if montee:
		mange = 0.0
		return
	if etat == "fuit":
		mange = 0.0
		var but := _loin_de(_fuite_de)
		var tenue_la := tenue()
		if tenue_la:
			# (au piquet, pas plus loin que le cercle où elle broute ; en licol, pas plus loin que la longe tendue)
			var centre: Vector2 = Vector2(longe) if suit_la else maison
			var bout: float = 58.0 + largeur * 0.4 + Harnais.LONGE_MOU if suit_la else ECART_PIQUET
			if but.distance_to(centre) > bout:
				but = centre + (but - centre).normalized() * bout
		_aller(but, vitesse * (0.7 if tenue_la else 1.0), delta)
		if _t > _duree:
			# (au piquet, sa place reste au piquet : elle y revient)
			if not (tenue_la and not suit_la):
				maison = position
			_changer("repos", 1.0)
		return
	# (elle ne se tient pas dans les flammes)
	for f in jeu.feux:
		if is_instance_valid(f):
			var ecart := 34.0 + largeur * 0.22
			var d: Vector2 = position - f.position
			if d.length() < ecart:
				position = f.position + (d.normalized() if d.length() > 0.5 else Vector2.RIGHT) * ecart
				maison = position if not suit_la and maison.distance_to(f.position) < ecart else maison
	var dj := position.distance_to(j.position)
	if suit_la:
		mange = move_toward(mange, 0.0, delta * 3.0)
		var marge := 58.0 + largeur * 0.4
		if dj > marge:
			# (elle tient son pas ; distancée, elle trotte pour revenir)
			var v := maxf(vitesse, R.VITESSE * 1.2) if dj > marge + 90.0 else R.VITESSE * 0.95
			_aller(j.position + (position - j.position).normalized() * (marge - 8.0), v, delta)
			etat = "marche"
		elif etat != "repos":
			_changer("repos", 2.0)
		maison = position
		return
	# à l'attache (ou laissée là) : quelques pas autour, la tête dans l'herbe
	if etat == "repos":
		mange = move_toward(mange, 1.0 if fmod(_t, 7.0) > 2.5 else 0.0, delta * 2.0)
		if _t > _duree:
			_cible = maison + Vector2.from_angle(randf() * TAU) * randf_range(8.0, 40.0)
			_changer("marche", randf_range(2.0, 4.0))
	else:
		mange = move_toward(mange, 0.0, delta * 3.0)
		_aller(_cible, vitesse * 0.25, delta)
		if _t > _duree or position.distance_to(_cible) < 4.0:
			_changer("repos", randf_range(4.0, 9.0))


# un appât dormant : elle se couche et dort ce temps-là
func endormir(duree: float) -> void:
	if pv <= 0.0 or role == "noire" or role == "echo":
		return
	endormie = duree
	_tentation = null
	etat = "repos"


# un appât empoisonné : elle s'en va mourir plus loin
func empoisonner(duree: float) -> void:
	if pv <= 0.0 or role == "noire" or role == "echo":
		return
	empoisonnee = duree
	_tentation = null
	vitesse *= 0.6
	_fuir(jeu.joueur.position, duree)


# où s'assied qui la monte, dans le lieu (le creux de son dos)
func siege() -> Vector2:
	if _harnais_n != null:
		return _harnais_n.siege()
	return global_position + Vector2(0.0, -largeur * 0.42)


func _rodeur(delta: float) -> void:
	# (un appât empoisonné : il y va, et le mange ; scripts/botanique.gd)
	if etat != "fuit" and empoisonnee <= 0.0 and _tentee(delta):
		return
	var j = jeu.joueur
	var dj := position.distance_to(j.position)
	if etat == "fuit":
		_aller(_loin_de(j.position), vitesse, delta)
		if _t > _duree:
			maison = position
			_changer("repos", 1.0)
		return
	# (habitué, il laisse passer de plus près ; traqueur ou agressif, il charge de plus loin, 130 pixels au plus)
	var portee := clampf(70.0 - 30.0 * confiance + 60.0 * traque + 40.0 * agressivite, 40.0, 130.0) + largeur * 0.3
	# (le monde test : à l'affût, il charge de près et sans attendre ; à la course, de plus loin ; scripts/profil.gd)
	var ardeur := 1.0
	if not profil.is_empty():
		portee = (portee - largeur * 0.3) * Profil.portee(self) + largeur * 0.3
		ardeur = Profil.ardeur(self)
	if etat == "guet":
		# (une charge apprise s'annonce : il s'arrête, tourné vers elle, et gronde ; si elle s'est éloignée, il renonce)
		if absf(j.position.x - position.x) > 2.0:
			regard = signf(j.position.x - position.x)
		if _t > _duree:
			if dj < portee * 1.6:
				_charger()
			else:
				_changer("repos", 1.0)
		return
	if etat != "attaque" and dj < portee and masse >= 4.0 and randf() < (audace + 0.3 * agressivite) * delta * 3.0 * ardeur:
		if traque > 0.0 or agressivite >= FRONT_SEUIL:
			_changer("guet", GUET)
			jeu.grognement(self, true)
		else:
			_charger()
			if not profil.is_empty():
				_duree *= Profil.souffle(self)
	if etat == "attaque":
		_aller(j.position, vitesse * 0.85, delta)
		_mordre_si_pres(dj)
		if _t > _duree:
			_changer("repos", 2.0)
		return
	_errer(delta)


func _chasseur(delta: float) -> void:
	# (un appât empoisonné : il y va, et le mange ; scripts/botanique.gd)
	if etat != "fuit" and empoisonnee <= 0.0 and _tentee(delta):
		return
	var j = jeu.joueur
	var dj := position.distance_to(j.position)
	_retenu = false
	if jeu.est_jour() and etat != "part":
		_changer("part", 30.0)
	if etat == "part" or etat == "fuit":
		# (il s'en va, il fuit : il n'est plus à son poste)
		poste = move_toward(poste, 0.0, delta * 1.2)
		detourne = move_toward(detourne, 0.0, delta * 2.0)
		_dj0 = dj
	if etat == "part":
		_aller(_loin_de(j.position), vitesse, delta)
		if dj > 1100.0 or _t > _duree:
			queue_free()
		return
	if etat == "fuit":
		_aller(_loin_de(j.position), vitesse * 1.1, delta)
		if _t > _duree:
			_changer("chasse", 999.0)
		return
	# la cible : la veilleuse ; mais pas dans la lumière d'un feu, ni trop près d'une torche
	var but: Vector2 = j.position
	var retenu := false
	var pousse := false
	var au_poste := false       # posté : immobile dans le noir, tourné vers elle
	var fige := false           # immobile, sans être posté (tenu à la lisière, il regarde ; il gronde)
	var change := false         # détourné : on le perd
	var face := false           # il marche sans la quitter des yeux (il recule, il gagne un pas)
	var pas := 0.0              # son allure, quand l'affût la décide (0 : celle d'un chasseur tenu)
	var attend := false         # elle est sortie de la lumière : son tour n'est pas venu
	# (de combien elle vient sur lui, en pixels par seconde : posté, il ne bouge pas, c'est donc elle qui marche)
	var vient: float = (_dj0 - dj) / maxf(delta, 0.001)
	_dj0 = dj
	var feu = jeu.feu_qui_protege(j.position)
	if feu != null:
		# --- l'affût : elle se tient dans la lumière d'un feu. Il ne tourne pas autour : il vient voir, puis il se poste dans
		# le noir, et n'en bouge que pour une raison (scripts/affut.gd : le choix du poste, l'entente de la meute)
		_a_la_torche = false
		_elan_t = -1.0
		retenu = true
		var c: Vector2 = feu.position
		var ici := position - c
		var r: float = feu.rayon()
		var bord: float = r * _lisiere()
		if feu != _poste_feu or _af == Affut.RIEN:
			# un feu qu'il ne guettait pas. Un feu de camp : il vient voir, une fois ; un incendie : il s'en tient à l'écart
			_poste_feu = feu
			if jeu.feux.has(feu) and _af == Affut.RIEN:
				_af = Affut.VIENT
			else:
				_prendre_poste(feu, false)
		# (sa distance, sans ce qu'il a gagné dans son dos : elle suit le rayon du feu)
		var voulu: float = Affut.distance(self, feu) + _poste_k
		if (_af == Affut.GAGNE or _af == Affut.CHANGE) and _poste_p.distance_to(c) < bord + 6.0:
			# (le feu a grandi jusque sur son poste, une bûche, la fumée âcre : il le prend plus loin, sur le même côté)
			_poste_p = c + Vector2.from_angle(_poste_a) * maxf(voulu - _gagne, bord + 8.0)
		match _af:
			Affut.VIENT:
				# il vient voir : droit sur la lisière, où le feu l'arrête
				but = c + ici.normalized() * (bord + 4.0)
				# (arrivé à la lisière d'un feu de camp, il est tenu : Orvane le retiendra ; un incendie n'est le fait de personne)
				if ici.length() < bord + 40.0 and jeu.feux.has(feu):
					_effaroucher("feu")
				if ici.length() < bord + 12.0:
					# (venus en bande, ils ne repartent pas tous dans la même image : l'un recule, les autres regardent encore)
					_af = Affut.TENU
					_af_t = 1.2 + 1.8 * audace + randf() * 2.5
			Affut.TENU:
				# le feu le tient : arrêté à sa lisière, il la regarde ; puis il recule dans le noir
				fige = true
				_af_t -= delta
				if _af_t <= 0.0:
					_prendre_poste(feu, false)
			Affut.GAGNE:
				but = _poste_p
				var reste := position.distance_to(_poste_p)
				_af_t += delta
				if _af_t > 20.0:
					# (il n'y arrive pas, un autre feu lui barre le chemin : il se poste où il est)
					reste = 0.0
					_poste_p = position
					_poste_a = ici.angle()
					_poste_k = ici.length() - Affut.distance(self, feu)
					_gagne = 0.0
				if _furtif and _vue_d_elle(j):
					# « un, deux, trois, soleil » : elle se retourne, il se fige là où il est
					_poste_p = position
					_gagne = voulu - ici.length()
					_furtif = false
					_af = Affut.POSTE
					au_poste = true
				elif reste < 4.0:
					_furtif = false
					_af = Affut.POSTE
					au_poste = true
				else:
					face = _de_face
					# (un long chemin qui l'éloigne du feu : il lui tourne le dos, ses yeux s'éteignent)
					change = not _de_face and _poste_p.distance_to(c) > ici.length() - 20.0
					pas = 0.3 if _furtif else 0.0
			Affut.POSTE:
				au_poste = true
				# elle marche sur lui, dans la lumière : il recule, se détourne, et va se poster ailleurs
				_presse = _presse + delta if vient > 50.0 and dj < ici.length() - 0.2 * r else maxf(0.0, _presse - delta * 2.0)
				if _presse > 0.25:
					_prendre_poste(feu, true)
				elif absf(voulu - _gagne - ici.length()) > 16.0 + 0.04 * r or position.distance_to(_poste_p) > 14.0:
					# le feu baisse : il avance d'autant, d'un coup, et s'arrête (le cercle se resserre par à-coups) ; une bûche,
					# la fumée âcre : il recule
					_vers_poste(c + Vector2.from_angle(_poste_a) * maxf(voulu - _gagne, bord + 8.0), false)
				else:
					if _vue_d_elle(j):
						_vue_t += delta
						_pas_t = maxf(_pas_t, 1.0)
						# (elle le regarde depuis un moment, lui qui s'était avancé : il rend ce qu'il a gagné)
						if _gagne > 0.0 and _vue_t > 2.0 + 3.0 * audace:
							_gagne = 0.0
					else:
						# elle a le dos tourné, elle est occupée : il gagne quelques pas vers la lisière (moins s'il la craint)
						_vue_t = 0.0
						_pas_t -= delta
						var jusque: float = (voulu - bord - 14.0) * (1.0 - clampf(maxf(crainte, peur_feu), 0.0, 1.0))
						if _pas_t <= 0.0 and _gagne < jusque - 4.0:
							_pas_t = randf_range(2.5, 5.0) - audace
							_gagne = minf(jusque, _gagne + randf_range(14.0, 22.0))
							_vers_poste(c + Vector2.from_angle(_poste_a) * (voulu - _gagne), true)
					# l'impatience (plus vive s'il s'est posté là où on ne le voit pas : hors de l'écran, il ne fait peur à personne)
					_poste_t -= delta * (1.0 if Affut.hors_ecran(jeu, position) <= 0.0 else 2.5)
					if _poste_t <= 0.0 and _af == Affut.POSTE:
						if Affut.un_autre_bouge(self, jeu, c):
							# (jamais tous à la fois : quand l'un bouge, les autres tiennent)
							_poste_t = randf_range(3.0, 6.0)
						elif audace + 0.3 * traque + 0.3 * agressivite >= 0.55 and maxf(crainte, peur_feu) < 0.3 and randf() < 0.3:
							# la feinte des plus hardis
							_poste_t = _patience() * randf_range(0.75, 1.35) / Affut.hate
							_af = Affut.FEINTE
							_af_t = 0.0
						else:
							_prendre_poste(feu, true)
			Affut.CHANGE:
				# détourné, il passe par le noir, au large (pas le long de la lisière), et reparaît ailleurs
				var reste2 := position.distance_to(_poste_p)
				var da := wrapf(_poste_a - ici.angle(), -PI, PI)
				_af_t += delta
				change = reste2 > 30.0
				pas = 0.75
				if reste2 < 4.0 or _af_t > 30.0:
					_poste_p = position
					_poste_a = ici.angle()
					_poste_k = ici.length() - Affut.distance(self, feu)
					_af = Affut.POSTE
					au_poste = true
				elif absf(da) > 0.4:
					but = c + Vector2.from_angle(ici.angle() + signf(da) * 0.5) * (voulu + 0.2 * r + 30.0) / cos(0.5)
				else:
					but = _poste_p
			Affut.FEINTE:
				# la feinte : quelques pas vifs jusqu'à la lisière…
				_af_t += delta
				but = c + ici.normalized() * (bord + 4.0)
				pas = 0.95
				if ici.length() < bord + 10.0 or _af_t > 2.5:
					_af = Affut.GRONDE
					_af_t = 0.7 + 0.6 * audace
					jeu.grognement(self, true)
			Affut.GRONDE:
				# … un grondement, et il s'en retourne à son poste
				fige = true
				_af_t -= delta
				if _af_t <= 0.0:
					_gagne = 0.0
					_vers_poste(c + Vector2.from_angle(_poste_a) * voulu, false)
	elif _af != Affut.RIEN:
		# --- elle sort de la lumière (ou son feu meurt) : ils viennent, de leurs postes, donc de plusieurs côtés ; le plus près
		# ou le plus hardi d'abord, les autres une ou deux secondes après
		if _elan_t < 0.0:
			_elan_t = Affut.tour(self, jeu, j.position)
		_elan_t -= delta
		if _elan_t <= 0.0:
			_af = Affut.RIEN
			_poste_feu = null
			_elan_t = -1.0
			_gagne = 0.0
			_furtif = false
		else:
			attend = true
	if feu != null:
		pass
	elif j.torche > 0.0 or (jeu.get("atelier") != null and float(jeu.atelier.eclaire(position)) > 0.4):
		# (la torche ; ou le faisceau de sa lampe, tant qu'il est sur lui : hors du faisceau, rien ne le tient)
		var tenue := _tenue_torche()
		var tient := audace < 0.75 + 0.2 * maxf(peur_feu, 0.0)
		# (il a appris à passer la torche : il s'aplatit et gronde d'abord, le temps qu'on le voie venir)
		var gronde := not tient and traque > 0.0 and _presage < PRESAGE
		# à sa lisière ? Un peu d'élan pour y entrer, davantage pour en sortir : sans cela il avançait dès qu'il en était
		# sorti et reculait dès qu'il y rentrait, d'un pas à l'autre, en faisant volte-face à chaque fois
		if dj < tenue + (70.0 if _a_la_torche else 12.0) and (tient or gronde):
			_a_la_torche = true
			retenu = true
			pousse = dj < tenue - 22.0
			var de_elle: Vector2 = position - j.position
			# tenu, il garde sa distance, face à elle : il recule quand elle avance, la suit quand elle s'éloigne
			but = j.position + de_elle.normalized() * tenue
			face = true
			if tient:
				if dj < tenue + 12.0:
					_effaroucher("lumiere")
				# il cherche son dos, puis s'arrête : plus de manège. Devant elle, il attend qu'elle l'ait regardé un moment ;
				# alors il passe derrière (un peu de côté : à deux, ils ne se marchent pas dessus), et n'en bouge plus
				var ecart := wrapf(Vector2(-float(j.regard), 0.0).angle() + Affut.AU_DOS[maxi(_dos_n, 0)] - de_elle.angle(), -PI, PI)
				if _tourne:
					_tourne = absf(ecart) > 0.3
				else:
					_vue_t = _vue_t + delta if absf(ecart) > 1.3 else 0.0
					if _vue_t > 1.5 + 2.5 * (1.0 - audace):
						_tourne = true
						_vue_t = 0.0
						_dos_n = Affut.place_au_dos(self, jeu)
				if _tourne and not pousse:
					# (visant un point en avant sur le cercle, il couperait par la corde : on le vise un peu plus loin, et il s'y tient)
					but = j.position + Vector2.from_angle(de_elle.angle() + signf(ecart) * 0.45) * tenue / cos(0.45)
					face = false
				else:
					# (arrêté, il lui faut un vrai écart pour se remettre en marche : il ne piétine pas)
					au_poste = absf(dj - tenue) < (14.0 if poste > 0.5 else 4.0)
			else:
				# (il s'annonce : aplati, il gronde, sans avancer)
				fige = not pousse
				if _presage <= 0.0:
					jeu.grognement(self, true)
				_presage += delta
		else:
			_a_la_torche = false
			_tourne = false
			_dos_n = -1
			if dj > tenue + 80.0:
				_presage = 0.0
	else:
		_a_la_torche = false
		_tourne = false
		_dos_n = -1
	if attend and not retenu:
		au_poste = true
	_retenu = retenu
	var allure := 0.5 if retenu else 0.9
	if traque > 0.0:
		# (traqueur, il gagne et quitte ses postes plus vite, et vient plus droit, sans jamais gagner sur elle ce qu'il ne gagnait pas déjà)
		allure = 0.5 + 0.25 * traque if retenu else maxf(0.9, minf(lerpf(0.9, 1.0, traque), 0.97 * R.VITESSE / maxf(vitesse, 1.0)))
	if pas > 0.0:
		allure = pas if pas < 0.5 else maxf(pas, allure)
	if pousse:
		# (la veilleuse marche sur lui, la torche haute : il recule plus vite qu'il ne rôde)
		allure = maxf(allure, 0.9)
	poste = move_toward(poste, 1.0 if au_poste else 0.0, delta * 1.2)
	detourne = move_toward(detourne, 1.0 if change else 0.0, delta * 2.0)
	if not au_poste and not fige:
		_aller(but, vitesse * allure, delta)
	if (au_poste or fige or face) and absf(j.position.x - position.x) > 2.0:
		# (posté, tenu, ou reculant de quelques pas : tourné vers elle)
		regard = signf(j.position.x - position.x)
	# (le feu a grandi sous elle : la bête recule hors de sa lumière ; plus loin encore si elle le craint)
	var lisiere := _lisiere()
	for f in jeu.feux_et_foyers():
		if f.allume():
			var ici2: Vector2 = position - f.position
			var bord2: float = f.rayon() * lisiere
			if ici2.length() < bord2:
				position = f.position + ici2.normalized() * bord2
	if not retenu:
		_mordre_si_pres(dj)
	# (posté, il se tait : on n'entend de lui qu'un grondement bas, rare ; scripts/sons_ambiance.gd)
	if poste < 0.5 and randf() < delta * 0.08 and dj < 420.0:
		jeu.grognement(self)


# il prend un poste autour de ce feu (« ailleurs » : il quitte le sien, détourné, par le noir), et sa patience repart
func _prendre_poste(feu, ailleurs: bool) -> void:
	var p: Vector2 = Affut.poste(self, feu, jeu, ailleurs)
	var vers: Vector2 = p - feu.position
	_poste_a = vers.angle()
	_poste_k = vers.length() - Affut.distance(self, feu)
	_poste_t = _patience() * randf_range(0.75, 1.35) / Affut.hate
	_gagne = 0.0
	_pas_t = randf_range(2.0, 4.0)
	_vue_t = 0.0
	_presse = 0.0
	_af_t = 0.0
	_vers_poste(p, false)
	# (loin, ou ailleurs : il se détourne et passe au large ; à deux pas : il recule sans la quitter des yeux)
	if ailleurs or position.distance_to(p) > 0.5 * float(feu.rayon()) + 60.0:
		_af = Affut.CHANGE


# il gagne ce point, et s'y postera (« furtif » : dans le dos de la veilleuse, à pas lents)
func _vers_poste(p: Vector2, furtif: bool) -> void:
	_poste_p = p
	_furtif = furtif
	_af_t = 0.0
	_de_face = position.distance_to(p) < 90.0
	_af = Affut.GAGNE


# combien de temps il tient un poste avant de s'impatienter : de cinquante secondes à vingt, selon son caractère (hardi,
# traqueur, agressif, il tient moins longtemps en place)
func _patience() -> float:
	return lerpf(50.0, 20.0, clampf(0.45 * audace + 0.4 * traque + 0.35 * agressivite, 0.0, 1.0))


# la veilleuse le regarde-t-elle ? Non si elle lui tourne le dos, si elle dort, si elle est à l'ouvrage ou une page ouverte
func _vue_d_elle(j) -> bool:
	if j.endormie or str(j.atelier) != "" or (jeu.get("page") != null and str(jeu.page) != ""):
		return false
	return (position.x - j.position.x) * float(j.regard) > -24.0


# jusqu'où un chasseur entre dans la lumière d'un feu, en parts de son rayon : 0,8, jamais moins (le feu reste une loi) ; plus
# loin s'il craint le feu ou les joueurs, jusqu'à 1,05 : on ne voit plus alors que ses yeux
func _lisiere() -> float:
	# (la fumée âcre d'une botte jetée au feu le tient moitié plus loin : scripts/botanique.gd)
	var fumee: float = float(jeu.botanique.garde(position)) if jeu.get("botanique") != null else 1.0
	return (0.8 + maxf(0.25 * maxf(peur_feu, 0.0), 0.15 * crainte)) * fumee


# à quelle distance la torche le tient : 145 pixels ; de plus loin s'il craint le feu, de plus près s'il s'y est fait ou s'il
# est habitué aux veilleuses (100 au moins : il s'y tient à quelques pixels près, hors de portée de morsure)
func _tenue_torche() -> float:
	return clampf(145.0 - 35.0 * confiance + 60.0 * peur_feu, 100.0, 205.0)


func _mordre_si_pres(dj: float) -> void:
	if role == "noire":
		# (sa gueule porte loin devant elle ; elle mord moins vite qu'un chasseur, mais chaque morsure compte)
		# (tenue au collet par une patte, elle porte moins loin : scripts/noire_collet.gd)
		# (et tenue, elle ne mord pas qui se tient dans la lumière d'un feu : un feu vif la tient toujours)
		if dj < (R.NOIRE_COLLET_MORD if tenue_a != Vector2.INF else 100.0) and _morsure <= 0.0 \
				and not (tenue_a != Vector2.INF and jeu.feu_qui_protege(jeu.joueur.position) != null):
			_morsure = 1.6
			_claque = 0.0
			jeu.mordre(self)
		return
	if dj < 24.0 + largeur * 0.3 and _morsure <= 0.0:
		_morsure = 1.15
		_assaillir(REARME)
		jeu.mordre(self)


# la Noire : son corps fait ce que scripts/noire.gd lui dit. « va » : elle marche vers ordre_but ; « guette » : immobile,
# tournée vers la veilleuse, les deux yeux ouverts ; « charge » : elle court sur elle et mord ; « dort » : couchée, les yeux clos.
# Le feu reste une loi pour elle aussi : elle ne tient pas dans sa lumière.
func _noire(delta: float) -> void:
	var j = jeu.joueur
	var dj := position.distance_to(j.position)
	var face := 0.0
	var clos := 0.0
	var couche := 0.0
	match ordre:
		"dort":
			clos = 1.0
			couche = 1.0
		"guette":
			if absf(j.position.x - position.x) > 8.0:
				regard = signf(j.position.x - position.x)
			face = 1.0
		"fouille":
			# (la faim : elle ne regarde plus la veilleuse, mais ce qu'elle a sous le museau ; on la voit de profil)
			if absf(ordre_but.x - position.x) > 8.0:
				regard = signf(ordre_but.x - position.x)
		"va", "charge", "efface":
			_aller(ordre_but, vitesse * ordre_allure, delta)
			if tenue_a != Vector2.INF:
				# (tenue au collet : son corps ne va pas plus loin que son filin ; scripts/noire_collet.gd)
				var au_pieu: Vector2 = position - tenue_a
				if au_pieu.length() > tenue_long:
					position = tenue_a + au_pieu.normalized() * tenue_long
				dj = position.distance_to(j.position)
			if ordre == "charge":
				_mordre_si_pres(dj)
			elif ordre == "efface":
				clos = 1.0
	if tenue_a != Vector2.INF and position.distance_to(tenue_a) > tenue_long:
		# (tenue au collet, quoi qu'elle fasse — prise par la patte au bord du nœud, sonnée, ramassée —, son corps ne va pas
		# plus loin que son filin : il la ramène d'un coup)
		position = tenue_a + (position - tenue_a).normalized() * tenue_long
	yeux_clos = move_toward(yeux_clos, clos, delta * (0.6 if clos > yeux_clos else 3.0))
	couchee = move_toward(couchee, couche, delta * (0.5 if couche > couchee else 1.6))
	de_face = move_toward(de_face, face, delta * 1.6)
	if ordre != "dort":
		for f in jeu.feux_et_foyers():
			if f.allume():
				var ici: Vector2 = position - f.position
				var bord: float = f.rayon() * 0.98
				if ici.length() < bord:
					position = f.position + (ici.normalized() if ici.length() > 0.01 else Vector2.RIGHT) * bord


func _echo(delta: float) -> void:
	var j = jeu.joueur
	_apparition = minf(1.0, _apparition + delta * 0.4)
	var fin: bool = jeu.est_jour() or j.peur < 30.0
	if fin:
		_apparition = maxf(0.0, _apparition - delta * 0.9)
		if _apparition <= 0.0:
			queue_free()
	var but: Vector2 = j.position + Vector2(sin(_t * 0.7) * 50.0, cos(_t * 0.5) * 30.0)
	_aller(but, 32.0, delta)
	# (une transparence qui respire, lentement)
	modulate = Color(1.0, 1.0, 1.0, (0.6 + 0.18 * sin(_t * 1.9)) * _apparition)
	if not fin and position.distance_to(j.position) < 22.0:
		jeu.toucher_echo(self)


# --- l'animation ---

func _animer(delta: float) -> void:
	_anim += delta
	_depuis_coup += delta
	if _premiere:
		_premiere = false
		_avant = position
	# la vitesse vraie, lissée (un saut de position, une bête qu'on déplace, n'en est pas une)
	var d := position - _avant
	var vi := d / maxf(delta, 0.0001)
	_avant = position
	if vi.length() > vitesse * 3.0 + 80.0:
		vi = _vit
		d = Vector2.ZERO
	var v0 := _vit.length()
	_vit = _vit.lerp(vi, 1.0 - exp(-delta * 9.0))
	var v := _vit.length()
	_accel = lerpf(_accel, (v - v0) / maxf(delta, 0.0001), 1.0 - exp(-delta * 4.0))
	# le sol qui passe sous elle, vu de profil : c'est ce dont ses pieds posés reculent. Quand elle monte ou descend dans le
	# lieu, on ne le voit presque pas passer : elle piétine, plutôt que de marcher de côté
	var dl := d.length()
	_avance = maxf(absf(d.x), 0.4 * dl)
	if dl > 0.02:
		_proj = lerpf(_proj, _avance / dl, 1.0 - exp(-delta * 8.0))
	_cligner(delta)
	if _trace_pas > 0.0 and dl > 0.02 and _mort < 0.0 and jeu != null and jeu.get("traces") != null and not _par_pieds():
		# (hors de l'écran, ou vue de face : une empreinte à chaque foulée, d'un côté puis de l'autre ; scripts/traces.gd)
		_trace_d += dl
		if _trace_d >= _trace_pas:
			_trace_d = 0.0
			_trace_cote = -_trace_cote
			var sens := d / dl
			var ou := position + sens.orthogonal() * _trace_cote * largeur * 0.07
			jeu.traces.poser(ou, sens.angle(), _trace_taille, _trace_duree, _trace_genre, id, _trace_fond())
			if role == "noire":
				jeu.noire.pas(self, ou)
	if _pivot == null:
		_face = move_toward(_face, regard, delta / 0.16)
		return
	if _mort < 0.0:
		_allure(v, delta)
	var lisse := 1.0 - exp(-delta * 9.0)
	_eclat = maxf(0.0, _eclat - delta / 0.09)
	_derobe = maxf(0.0, _derobe - delta / 0.32)
	_recul = _recul.lerp(Vector2.ZERO, 1.0 - exp(-delta * 15.0))
	# (le ressort du corps : vif chez une bête légère, lourd chez une grosse)
	# (par petits pas : sur une image longue — un à-coup, un téléphone qui peine — le ressort d'un coup reçu s'emballait, et
	# la bête enflait jusqu'à couvrir l'écran)
	var wr := lerpf(22.0, 13.0, _poids)
	var reste := minf(delta, 0.25)
	while reste > 0.0:
		var h := minf(reste, 0.02)
		_ressort_v += (-wr * wr * _ressort - 0.82 * wr * _ressort_v) * h
		_ressort += _ressort_v * h
		reste -= h
	# le retournement : un demi-tour de papier, sans saut ; plus lent chez une bête lourde
	var avant_face := _face
	_face = move_toward(_face, regard, delta / (0.12 if role == "noire" else lerpf(0.15, 0.26, _poids)))
	if avant_face == regard * -1.0 and _face != avant_face:
		# (elle se retourne : elle cligne, ses pieds piétinent, sa queue suit avec du retard)
		if _cligne < 0.0:
			_cligne = 0.0
		_pietine = 1.0
		_q_av += 5.0
	var fx := sin(_face * PI * 0.5)
	if absf(fx) < 0.05:
		fx = 0.05 if _face >= 0.0 else -0.05
	_pivot.scale = Vector2(fx, 1.0)
	if _mort >= 0.0 and perchee > 0.0:
		# (tuée dans l'arbre, en l'air : elle tombe)
		perchee = move_toward(perchee, 0.0, delta * 2.5)
	# (perchée, en vol : le corps est plus haut que son ombre ; scripts/profil.gd)
	# (en vol, elle monte et descend un peu, au rythme de ses ailes)
	_pivot.position = _recul + Vector2(0.0, -_abri_h * smoothstep(0.0, 1.0, perchee) + (sin(_t * 11.0) * 2.5 * perchee if etat == "envol" else 0.0))
	# (hors de l'écran, elle marche toujours, mais on ne la dessine pas)
	_a_l_ecran = role == "echo" or _mort >= 0.0 or _sur_l_ecran()
	if not _a_l_ecran:
		_hors = true
		return
	if _mort < 0.0 and not _p_pts.is_empty():
		if _hors:
			_caler_pieds()
		_rebondir()
		_cibles_pieds()
	_hors = false
	_corps(v, delta, lisse, fx)
	_pas_des_pattes()
	if _queue != null:
		_animer_queue(delta)
	_parametres()


# ce que montre la caméra, dans le lieu (calculé une fois par image, pour toutes les bêtes)
func _sur_l_ecran() -> bool:
	var f := Engine.get_process_frames()
	if f != _vue_image:
		_vue_image = f
		var vp := get_viewport()
		_vue = vp.get_canvas_transform().affine_inverse() * vp.get_visible_rect()
	return _vue.grow(largeur * 1.5 + 40.0).has_point(global_position)


# l'allure, d'après ce qu'elle fait et sa vitesse : le pas, l'affût (bas, de longs pas lents), la course, le galop (une proie
# qui fuit bondit ; un chasseur lancé galope)
func _allure(v: float, delta: float) -> void:
	# (la Noire change d'allure d'un coup : du guet au galop sans transition molle)
	var lisse := 1.0 - exp(-delta * (14.0 if role == "noire" else 6.0))
	var nuit: bool = role == "chasseur" and not jeu.est_jour()
	var affut := 1.0 if nuit and _retenu else 0.0
	if role == "noire":
		affut = aplatie
	var vite := clampf((v / maxf(vitesse, 1.0) - 0.42) / 0.3, 0.0, 1.0) * (1.0 - affut)
	var bond := vite if _n_cote == 2 and (role != "proie" or etat == "fuit" or etat == "attaque") else 0.0
	_marche = lerpf(_marche, smoothstep(2.5, 12.0, v), 1.0 - exp(-delta * 10.0))
	_affut = lerpf(_affut, affut, lisse)
	_bond = lerpf(_bond, bond, lisse)
	_course = lerpf(_course, vite - bond, lisse)
	var w_pas := maxf(0.0, 1.0 - _affut - _course - _bond)
	# la foulée (en longueurs de patte), la part du cycle où le pied est posé, la hauteur où il se lève : une bête lourde
	# garde ses pieds au sol plus longtemps et les lève à peine
	_foulee = 0.85 * w_pas + 1.05 * _affut + 1.15 * _course + _g_foulee * _bond
	_appui = lerpf(0.6, 0.68, _poids) * w_pas + 0.76 * _affut + 0.42 * _course + _g_appui * _bond
	_levee = lerpf(0.26, 0.14, _poids) * w_pas + 0.15 * _affut + lerpf(0.4, 0.26, _poids) * _course + lerpf(0.42, 0.3, _poids) * _bond
	# (posté dans le noir, il se tapit : _tapi, ci-dessous dans _corps)
	_bas = lerpf(_bas, (0.08 if nuit else 0.0) + 0.14 * affut + (0.07 if role != "proie" else 0.03) * vite + 0.6 * couchee + 0.13 * aplatie + TAPI_BAS * _tapi + 0.42 * tapie, lisse)
	if role == "echo":
		_appui = 0.7
		_levee = 0.2
	# la cadence : le pied posé recule avec le sol, le temps d'une foulée. Trop vite pour l'œil, la cadence plafonne : le pied
	# reste moins longtemps au sol (elle vole entre deux appuis), et seulement après la foulée s'allonge
	var s := clampf(_foulee * _H, 0.5, _s_max)
	var f := _appui * v / s
	# (à la course, ce sont ses pattes qui donnent la cadence : elles battent à leur rythme, d'une foulée plus courte)
	f = maxf(f, _f_course * (_course + _bond) * minf(1.0, v / maxf(vitesse * 0.7, 1.0)))
	if f > _f_max:
		f = _f_max
		_appui = clampf(s * f / maxf(v, 1.0), 0.22, _appui)
	_foulee_eff = (_appui * v / f) if f > 0.01 else s
	# (à l'arrêt, le cycle continue tant qu'un pied n'est pas revenu à sa place : elle se remet d'aplomb)
	if _marche < 0.15 and (_a_poser or _pietine > 0.0):
		f = maxf(f, _f_pose)
	_pietine = maxf(0.0, _pietine - delta / 0.8)
	_phase = fposmod(_phase + f * delta, 1.0)
	for i in _p_dec.size():
		var dec := _dec_pas[i]
		if _bond > 0.001:
			dec = lerp_angle(dec * TAU, _dec_bond[i] * TAU, _bond) / TAU
		if _affut > 0.001:
			dec = lerp_angle(dec * TAU, _dec_affut[i] * TAU, _affut) / TAU
		# (un pied qui a devancé son tour y revient peu à peu)
		_p_hate[i] = move_toward(_p_hate[i], 0.0, delta * 0.3)
		_p_dec[i] = dec + _p_hate[i]
	if _sans:
		# (sans pattes : la vague court à la vitesse de la bête, et ne s'arrête jamais tout à fait)
		_onde_phase += delta * (1.1 + v / maxf(6.0, _H * 1.2))


# la course : quand plus aucun pied ne touche le sol, elle vole (d'autant plus haut que le vol est long) ; quand ses pattes
# la reçoivent, elle s'écrase un peu dessus. Rien au pas : il y a toujours un pied posé.
func _rebondir() -> void:
	_vol_y = 0.0
	_air = 0.0
	_air_px = 0.0
	var n_p := _p_dec.size()
	if _marche < 0.05 or _appui > 0.56 or role == "echo":
		return
	# quand chaque patte se pose, dans le cycle ; un vol : l'écart entre deux poses dépasse le temps d'appui
	var poses: Array = []
	for i in n_p:
		poses.append(fposmod(-_p_dec[i], 1.0))
	poses.sort()
	var vols: Array = []          # [début, durée]
	for k in n_p:
		var ecart: float = fposmod(poses[(k + 1) % n_p] - poses[k], 1.0)
		if n_p == 1:
			ecart = 1.0
		if ecart > _appui + 0.015:
			vols.append(Vector2(fposmod(poses[k] + _appui, 1.0), ecart - _appui))
	if vols.is_empty():
		return
	var arc := _g_arc * _bond + lerpf(0.16, 0.07, _poids) * (1.0 - _bond)
	if _n_cote >= 3:
		arc *= 0.25
	var haut := arc * _H * _marche
	var u := _phase
	var avant_fin := 2.0
	var apres_debut := 2.0
	var h_avant := 0.0
	var h_apres := 0.0
	for g in vols:
		var h: float = haut * minf(pow(g.y / 0.2, 2.0), 1.5)
		var t := fposmod(u - g.x, 1.0)
		if t < g.y:
			# en l'air
			var b := pow(sin(PI * t / g.y), 2.0)
			_vol_y = -h * b
			_air = b * minf(1.0, h / maxf(0.08 * _H, 0.01))
			_air_px = h * b
			return
		# (sinon : entre deux vols, sur ses pattes ; on cherche le vol d'avant et celui d'après)
		var depuis: float = t - g.y
		if depuis < avant_fin:
			avant_fin = depuis
			h_avant = h
		var jusqu := fposmod(g.x - u, 1.0)
		if jusqu < apres_debut:
			apres_debut = jusqu
			h_apres = h
	var duree_ := avant_fin + apres_debut
	if duree_ > 0.001:
		_vol_y = 0.3 * 0.5 * (h_avant + h_apres) * pow(sin(PI * avant_fin / duree_), 2.0)


# ses pieds, remis dans leur pas d'après le cycle (au départ, et quand elle revient à l'écran)
func _caler_pieds() -> void:
	var cible := 0.5 * _foulee_eff * _proj * _marche
	for i in _p_pts.size():
		var u := fposmod(_phase + _p_dec[i], 1.0)
		if u < _appui:
			_p_pose[i] = 1
			_p_off[i] = cible * (1.0 - 2.0 * u / maxf(_appui, 0.01))
		else:
			_p_pose[i] = 0
			_p_dep[i] = -cible
		_p_lev[i] = 0.0


# où va chaque pied, sous le corps : posé, il tient au sol, et c'est le sol qui recule sous la bête ; levé, il va de là où il
# a quitté le sol à là où il se posera, en avant, d'une demi-foulée
func _cibles_pieds() -> void:
	var H := _H
	var m := _marche
	var cible := 0.5 * _foulee_eff * _proj * m
	var lim := _s_max * 0.6
	var hauteur := _levee * H
	var seuil := H * 0.04
	var marge := H * 0.14
	var a_poser := false
	for i in _p_pts.size():
		var u := fposmod(_phase + _p_dec[i], 1.0)
		var off := _p_off[i]
		if u < _appui:
			if _p_pose[i] == 0:
				_pied_pose(i, off)
			_p_pose[i] = 1
			off = clampf(off - _avance, -lim, lim)
			_p_lev[i] = 0.0
			if absf(off) > seuil:
				a_poser = true
			if off < -(cible + marge) and m > 0.3:
				# (resté trop loin derrière, au départ, dans un coup de frein : il se lève sans attendre son tour)
				var hate := wrapf(_p_hate[i] + _appui - u, -0.5, 0.5)
				_p_dec[i] += hate - _p_hate[i]
				_p_hate[i] = hate
				u = _appui
		if u >= _appui:
			if _p_pose[i] == 1:
				_p_pose[i] = 0
				_p_dep[i] = off
			var t := (u - _appui) / (1.0 - _appui)
			var dep := _p_dep[i]
			off = lerpf(dep, cible, t * t * (3.0 - 2.0 * t))
			# (il se lève d'autant plus qu'il va loin ; en l'air avec elle, il suit le corps)
			var ampleur := maxf(sqrt(clampf((absf(cible - dep) - seuil) / (0.6 * H), 0.0, 1.0)), 0.4 * _pietine)
			_p_lev[i] = sin(PI * pow(t, 0.75)) * hauteur * ampleur + _air_px * smoothstep(0.0, 0.2, t) * (1.0 - smoothstep(0.75, 1.0, t))
			if absf(dep) > seuil:
				a_poser = true
		_p_off[i] = off
	_a_poser = a_poser


# ce qu'il manque à ses pattes pour atteindre leurs pieds, le corps étant là : devant, derrière (en pixels dont il faudrait
# descendre), et l'écart entre ses épaules et ses hanches (0 : on ne sait pas la faire tanguer)
# ses pieds font-ils eux-mêmes ses empreintes ? Quand on la voit, de profil, et qu'elle a des pattes
func _par_pieds() -> bool:
	return _a_l_ecran and not _hors and _proj >= 0.55 and not _p_pts.is_empty() and _pivot != null


# ce que pèse son pas : une bête lourde marque davantage, et plus encore quand elle court
func _trace_fond() -> float:
	return clampf(0.4 + 0.34 * _lourd + 0.26 * (_course + _bond), 0.35, 1.0)


# un pied vient de se poser : son empreinte, là où il est (à l'écran, de profil : les pattes du côté qu'on ne voit pas
# marquent un peu plus haut, les autres un peu plus bas) ; la Noire s'entend, et soulève la terre
func _pied_pose(i: int, off: float) -> void:
	if _trace_pas <= 0.0 or _mort >= 0.0 or jeu == null or jeu.get("traces") == null or _marche < 0.2 or not _par_pieds():
		return
	var pts := _p_pts[i]
	var cote := signf(_pivot.scale.x) if _pivot.scale.x != 0.0 else regard
	var ou := position + Vector2((pts[pts.size() - 1].x + off) * cote, (-1.0 if _p_loin[i] else 1.0) * largeur * 0.062)
	# (un pied qui se repose au même endroit ne marque pas deux fois)
	if i < _trace_ou.size():
		if ou.distance_to(_trace_ou[i]) < _trace_taille * 1.7:
			return
		_trace_ou[i] = ou
	var sens := _vit.normalized() if _vit.length() > 4.0 else Vector2(cote, 0.0)
	jeu.traces.poser(ou, sens.angle(), _trace_taille, _trace_duree, _trace_genre, id, _trace_fond())
	_trace_d = 0.0
	if role == "noire":
		jeu.noire.pas(self, ou)


func _besoin(t: Transform2D) -> Vector3:
	var df := 0.0
	var dh := 0.0
	var xf := 0.0
	var xh := 0.0
	var nf := 0
	var nh := 0
	var ecart := 0.18 * _derobe
	for i in _p_pts.size():
		var pts := _p_pts[i]
		var n := pts.size() - 1
		var h := t * pts[0]
		var dx := pts[n].x + _p_off[i] + (pts[n].x - _c.x) * ecart - h.x
		var dy := pts[n].y - _p_lev[i] - h.y
		var r := _p_atteint[i]
		var manque := dy - sqrt(maxf(r * r - dx * dx, r * r * 0.09))
		if _p_devant[i]:
			df = maxf(df, manque)
			xf += h.x
			nf += 1
		else:
			dh = maxf(dh, manque)
			xh += h.x
			nh += 1
	if nf == 0 or nh == 0:
		return Vector3(maxf(df, dh), maxf(df, dh), 0.0)
	var large := xf / nf - xh / nh
	return Vector3(df, dh, large if large > _H * 0.5 else 0.0)


# le corps : porté par ses pattes, la pente, le rebond, l'affût, le souffle, le sursaut ; la tête qui suit
func _corps(v: float, delta: float, lisse: float, fx: float) -> void:
	var H := _H
	var marche := _marche
	var y := 0.0
	var x := 0.0
	var tang := 0.0
	var sx := 1.0
	var sy := 1.0
	var six := _n_cote >= 3
	var u := _phase
	var leger := 1.0 - _poids
	if _sans:
		y -= H * 0.04 * sin(_onde_phase * 0.5)
	# la pente de sa course, et son élan (une bête lourde met plus longtemps à se redresser)
	var pente := clampf(_vit.y / maxf(v, 25.0), -1.0, 1.0) * marche
	var cible_t := pente * 0.09 + clampf(_accel / maxf(vitesse * 4.0, 1.0), -1.0, 1.0) * 0.07
	_tangage = lerpf(_tangage, cible_t, 1.0 - exp(-delta * lerpf(5.0, 2.4, _poids)))
	tang += _tangage
	# la course, le bond : étirée en l'air, tassée sur ses appuis ; au galop, elle bascule de l'arrière sur l'avant
	y += _vol_y
	sx *= 1.0 + 0.07 * _air * leger
	sy *= 1.0 - 0.04 * _air * leger
	if _vol_y > 0.0:
		sy *= 1.0 - 0.5 * _vol_y / maxf(H, 1.0)
	if _bond > 0.01:
		tang -= _g_tangage * sin((u - _g_ref) * TAU) * _bond * marche
	var vol := -minf(_vol_y, 0.0)
	# à l'affût, et la nuit pour un chasseur : plus bas
	y += H * _bas
	# le souffle, au repos : lent chez une grande bête ; court et fort après une course
	var repos := 1.0 - marche
	var noire := role == "noire"
	var pose_y := 0.0
	_essouffle = clampf(_essouffle + delta * ((_course + _bond) * 0.5 - 0.16 + 0.5 * aplatie), 0.0, 1.0)
	_souffle += delta * TAU / (1.3 + 1.1 * log(masse + 1.0) / log(10.0)) * (1.0 + 1.5 * _essouffle) * (1.5 if noire else 1.0)
	var ampleur := (0.026 + 0.02 * _essouffle) * (0.35 + 0.65 * repos) * (1.5 if noire else 1.0)
	sy *= 1.0 + ampleur * sin(_souffle)
	sx *= 1.0 + ampleur * 0.3 * sin(_souffle)
	# (les herbes, scripts/botanique.gd — le dessin seulement) endormie par un appât : son souffle se voit, plus ample ;
	# empoisonnée : elle titube (son poids part d'un côté, puis de l'autre, son dos tangue) et tremble
	if not noire and _mort < 0.0:
		sy *= 1.0 + 0.032 * sin(_souffle) * couchee
		if empoisonnee > 0.0:
			x += H * (0.07 * sin(_anim * 2.1) + 0.03 * sin(_anim * 5.3))
			tang += 0.05 * sin(_anim * 1.7 + 0.6) + 0.006 * sin(_anim * 37.0)
			y += H * 0.05
	# frappée : elle s'écrase, ses pattes se dérobent
	sy *= 1.0 + _ressort
	sx *= 1.0 - _ressort * 0.55
	y += H * lerpf(0.34, 0.2, _poids) * (1.0 - pow(1.0 - _derobe, 2.0)) * (1.0 if _mort < 0.0 else 0.0)
	# elle s'ébroue : un frisson, de la tête à la queue
	var frisson := 0.0
	if _geste == "frisson":
		frisson = sin(_geste_age * 34.0) * sin(PI * clampf(_geste_age / 0.5, 0.0, 1.0))
		sx *= 1.0 + 0.018 * frisson
		tang += 0.012 * frisson
	if noire and _mort < 0.0:
		# la Noire : tendue avant de charger (le poitrail au sol, la croupe haute, tout le corps qui vibre) ; jamais tout à fait
		# immobile quand elle guette (son poids passe d'une patte à l'autre) ; et le coup de gueule, quand elle mord
		tang += 0.1 * aplatie
		sx *= 1.0 + 0.011 * sin(_anim * 39.0) * aplatie
		if ordre == "guette":
			x += H * 0.02 * sin(_anim * 0.9) * (1.0 - aplatie)
			tang += 0.011 * sin(_anim * 0.63 + 1.0) * (1.0 - aplatie)
		if _claque >= 0.0:
			_claque += delta / 0.3
			if _claque >= 1.0:
				_claque = -1.0
			else:
				x += H * 0.26 * sin(PI * _claque)
				tang += 0.07 * sin(PI * _claque)
		# la faim : le museau sur une chose, les épaules s'abaissent, la croupe reste haute ; quand elle la secoue, tout
		# l'avant-main suit sa tête, d'un côté, de l'autre, et elle tire en arrière
		_fouille = lerpf(_fouille, fouille, 1.0 - exp(-delta * 3.2))
		_secoue = lerpf(_secoue, secoue, 1.0 - exp(-delta * 9.0))
		var branle := sin(_anim * 19.0) * (0.55 + 0.45 * sin(_anim * 5.3 + 1.0))
		tang += 0.085 * _fouille + 0.022 * branle * _secoue
		y += H * 0.03 * _fouille
		x += H * (0.035 * branle - 0.07 * (0.5 + 0.5 * sin(_anim * 4.1))) * _secoue
		sx *= 1.0 + 0.014 * branle * _secoue
		# elle guette : ramassée, les épaules plus basses que la croupe
		_guet = lerpf(_guet, 1.0 if ordre == "guette" else 0.0, 1.0 - exp(-delta * 2.5))
		y += H * 0.07 * _guet * (1.0 - aplatie)
		tang += 0.03 * _guet * (1.0 - aplatie)
		pose_y = H * (_bas + 0.07 * _guet * (1.0 - aplatie))
		# (la fin : scripts/noire_collet.gd) elle flaire, le nez au sol : ses épaules s'abaissent
		_flaire_l = lerpf(_flaire_l, flaire, 1.0 - exp(-delta * 3.2))
		y += H * 0.06 * _flaire_l
		tang += 0.09 * _flaire_l
		# sonnée par l'à-coup : elle plie sur ses pattes de devant, et vacille
		_sonnee_l = lerpf(_sonnee_l, sonnee, 1.0 - exp(-delta * (11.0 if sonnee > _sonnee_l else 4.0)))
		y += H * 0.07 * _sonnee_l
		tang += 0.07 * _sonnee_l
		x += H * 0.03 * sin(_anim * 7.0) * _sonnee_l
		if _boite_i >= 0 and marche > 0.05:
			# deux cicatrices : elle boite de la patte prise. Son garrot se relève quand cette patte touche (elle ne s'y
			# appuie pas), et retombe sur l'autre
			var ub := fposmod(_phase + _p_dec[_boite_i], 1.0)
			if ub < _appui:
				tang -= 0.04 * sin(PI * ub / maxf(_appui, 0.01)) * marche
			else:
				var wb := sin(PI * (ub - _appui) / maxf(1.0 - _appui, 0.01)) * marche
				tang += 0.035 * wb
				y += H * 0.022 * wb
		# sa gueule : fermée, une fente. Elle s'ouvre grand et claque quand elle mord ; entrouverte tant qu'elle charge
		var ouvre := 0.0
		if _claque >= 0.0:
			ouvre = 0.44 * smoothstep(0.0, 0.2, _claque) * (1.0 - smoothstep(0.46, 0.6, _claque))
		elif ordre == "charge":
			ouvre = 0.2 + 0.05 * sin(_anim * 9.0)
		elif _secoue > 0.05:
			# (ce qu'elle tient, elle le tient à pleines dents : la gueule entrouverte, qui se referme à chaque coup)
			ouvre = (0.17 + 0.06 * sin(_anim * 19.0)) * _secoue
		_gueule = lerpf(_gueule, ouvre, 1.0 - exp(-delta * 28.0))
	# le chasseur posté dans le noir (poste) : tapi. Les épaules plus basses que la croupe, ramassé sur ses pattes ; il ne bouge
	# plus que de son souffle. (On ne le voit ainsi que lorsqu'une lumière le touche : la lampe, un éclair, l'aube, la voyance.)
	_tapi = lerpf(_tapi, poste if role == "chasseur" and _mort < 0.0 else 0.0, 1.0 - exp(-delta * 3.0))
	tang += 0.05 * _tapi
	# elle broute, elle flaire le sol : ses épaules s'abaissent un peu
	var penche := 0.0
	if _geste == "broute" or _geste == "flaire":
		penche = _broute_penche
	# (elle mange, la tête au sol : ses épaules s'abaissent de ce que son cou ne donne pas ; voir _tete_au_sol)
	if mange > 0.01 and _mort < 0.0 and _tete != null:
		penche = lerpf(penche, _tete_au_sol().z, mange)
	_penche = lerpf(_penche, penche, 1.0 - exp(-delta * 4.0))
	tang += _penche
	# le demi-tour : un petit saut chez une bête légère, le temps de se retourner
	var saut := H * 0.1 * (1.0 - absf(fx)) * leger
	y -= saut
	# un écho flotte, ses pieds ne touchent plus le sol
	if role == "echo":
		y -= H * (0.32 + 0.12 * sin(_anim * 1.4))
	var c := _c
	var ventre := _ventre
	if _mort >= 0.0:
		# morte : un insecte se retourne sur le dos, d'un sursaut ; les autres s'affaissent sur le flanc, le ventre au sol
		tang = 0.0
		if six:
			var roule := smoothstep(0.04, CHUTE, _mort)
			sy *= cos(PI * 0.96 * roule)
			y -= H * 0.8 * sin(PI * roule)
		else:
			var t := smoothstep(0.0, CHUTE, _mort)
			var t2 := t * t
			y += -ventre * 0.9 * t2
			# (poussée par le coup : elle glisse un peu à l'opposé)
			x += _cote_chute * signf(fx) * H * 0.3 * t
			sy *= 1.0 - 0.14 * t2
			tang = 0.1 * t2
	_leve = -y if (role == "echo" or _mort >= 0.0) else vol + saut
	# (le corps se plie autour de son centre, et s'écrase vers ses hanches : le dos bouge, le ventre tient)
	y += (ventre - c.y) * (1.0 - sy)
	# porté par ses pattes : là où une patte tendue n'atteint plus son pied, la hanche descend ; l'avant et l'arrière chacun
	# pour soi (le dos roule), puis le corps entier de ce qu'il manque encore
	if _mort < 0.0 and role != "echo" and not _p_pts.is_empty():
		var t0 := Transform2D(tang, Vector2(sx, sy), 0.0, c + Vector2(x, y)) * Transform2D(0.0, -c)
		var b := _besoin(t0)
		var roulis := clampf((b.x - b.y) / b.z, -0.1, 0.1) if b.z > 0.0 else 0.0
		_porte_a = lerpf(_porte_a, roulis, 1.0 - exp(-delta * 14.0))
		tang += _porte_a
		var t1 := Transform2D(tang, Vector2(sx, sy), 0.0, c + Vector2(x, y)) * Transform2D(0.0, -c)
		var b1 := _besoin(t1)
		var manque := maxf(b1.x, b1.y)
		# (il descend aussitôt qu'il le faut, et remonte en douceur : le poids)
		_porte = maxf(manque, lerpf(_porte, manque, 1.0 - exp(-delta * lerpf(30.0, 14.0, _poids))))
		y += _porte
	else:
		_porte = 0.0
		_porte_a = 0.0
	_t_corps = Transform2D(tang, Vector2(sx, sy), 0.0, c + Vector2(x, y)) * Transform2D(0.0, -c)
	# la tête suit le corps, un peu en retard ; au repos, elle broute, guette, hume
	_gestes_repos(delta)
	var rot := 0.0
	var d := Vector2.ZERO
	var souple := 0.4 if six else 1.0
	match _geste:
		"broute":
			# (elle arrache l'herbe : de petits coups de tête)
			rot = _broute_rot + 0.035 * sin(_anim * 9.0)
			d = Vector2(0.05, 0.14) * H
		"flaire":
			rot = _broute_rot * 0.85 + 0.05 * sin(_geste_age * 2.6)
			d = Vector2(0.07, 0.12) * H
		"guette":
			rot = -0.13
			d = Vector2(-0.02, -0.07) * H
		"hume":
			# (le nez au vent : deux ou trois petits coups)
			rot = -0.2 + 0.04 * sin(_geste_age * 13.0) * sin(PI * clampf(_geste_age / 1.1, 0.0, 1.0))
			d = Vector2(0.03, -0.05) * H
		"frisson":
			rot = 0.05 * frisson
		"tique":
			# (posté : une oreille qui tique. Sa tête tressaille à peine, et revient)
			rot = -0.11 if _geste_age < 0.13 else 0.0
	if mange > 0.01 and _mort < 0.0 and _tete != null:
		# (elle mange : le museau au sol, de petits coups de mâchoire ; elle relève la tête comme mange redescend)
		var au_sol := _tete_au_sol()
		rot = lerpf(rot, au_sol.x + 0.035 * sin(_anim * 9.0) * mange, mange)
		d = d.lerp(Vector2(0.03 * H, au_sol.y), mange)
	rot += 0.12 * _affut + 0.06 * _course + 0.07 * _bond
	d += Vector2(0.06, 0.12) * H * _affut
	if _tapi > 0.01 and jeu != null and jeu.joueur != null:
		# (tapi, il la fixe : la tête basse, en avant du poitrail, le museau levé vers elle — plus bas si elle est en dessous de
		# lui dans le lieu, plus haut si elle est au-dessus)
		var vers_elle: Vector2 = jeu.joueur.position - position
		rot += (-0.1 + 0.1 * clampf(vers_elle.y / 220.0, -1.0, 1.0)) * _tapi
		d += Vector2(0.07, 0.03) * H * _tapi
	var raide := 1.0 - exp(-delta * lerpf(6.0, 3.6, _poids))
	if noire and _mort < 0.0 and _tete != null and jeu != null and jeu.joueur != null:
		if ordre == "dort":
			# (la tête posée au sol)
			rot += 0.34 * couchee
			d += Vector2(0.04, 0.24) * H * couchee
		else:
			# elle ne quitte pas la veilleuse des yeux : sa tête la suit, où qu'elle aille, autant que son cou le permet
			# (elle la domine : sa tête plonge d'autant plus que la veilleuse est près ; un peu plus encore si elle est
			# devant elle, vers nous, un peu moins si elle est derrière. Dans son dos, le cou ne suit plus.)
			var pv0: Vector2 = _sq["tete"]["pivot"]
			var pieds: Vector2 = jeu.joueur.position - position
			var devant := pieds.x * signf(fx) > -20.0
			var visee := clampf(atan2(maxf(-pv0.y - 36.0, 0.0), maxf(absf(pieds.x), 40.0)) * 0.6 + 0.3 * clampf(pieds.y / 160.0, -1.0, 1.0), -0.3, 0.55)
			rot = lerpf(rot, visee, (0.45 if ordre == "charge" else 0.9) * (1.0 if devant else 0.25) * (1.0 - _flaire_l) * (1.0 - 0.8 * _sonnee_l))
			# (sonnée : la tête pend, de côté, et ballotte)
			rot += (0.3 + 0.06 * sin(_anim * 13.0)) * _sonnee_l
			d += Vector2(-0.05, 0.16) * H * _sonnee_l
			# (elle flaire : le nez au sol, qui cherche, à petits coups ; scripts/noire_collet.gd)
			rot += (0.4 + 0.03 * sin(_anim * 11.0) + 0.02 * sin(_anim * 4.3)) * _flaire_l
			d += Vector2(0.07 + 0.012 * sin(_anim * 2.7), 0.3) * H * _flaire_l
			# (un tic : de temps en temps sa tête se penche d'un coup, puis revient)
			_tic_t -= delta
			if _tic_t <= 0.0:
				_tic_t = randf_range(1.6, 4.5)
				_tic = (1.0 if randf() < 0.5 else -1.0) * randf_range(0.07, 0.13)
			_tic = lerpf(_tic, 0.0, 1.0 - exp(-delta * 3.5))
			rot += _tic
			# (avant de charger : la tête au ras du sol, qui tremble ; quand elle mord : elle claque)
			rot += 0.2 * aplatie + 0.014 * sin(_anim * 43.0) * aplatie
			d += Vector2(0.1, 0.2) * H * aplatie
			if _fouille > 0.01:
				# (la faim : elle quitte la veilleuse des yeux. La tête plonge au bout du cou, le museau sur la chose ;
				# elle la flaire, à petits coups ; elle la secoue, la tête d'un côté puis de l'autre, et l'arrache)
				var flair := 0.035 * sin(_anim * 10.5) * (0.5 + 0.5 * sin(_anim * 1.9)) * (1.0 - _secoue)
				var branle_t := sin(_anim * 19.0) * (0.55 + 0.45 * sin(_anim * 5.3 + 1.0))
				rot = lerpf(rot, 0.5 + flair + 0.2 * branle_t * _secoue - 0.14 * _secoue, _fouille)
				d = d.lerp(Vector2(0.03 + 0.04 * branle_t * _secoue, 0.2 - 0.05 * _secoue) * H, _fouille)
			if _claque >= 0.0:
				rot += 0.5 * sin(TAU * _claque) * (1.0 - _claque)
				d += Vector2(0.12, 0.0) * H * sin(PI * _claque)
		raide = 1.0 - exp(-delta * 12.0)
	# (les herbes — le dessin seulement) endormie : la tête posée au sol, qui se soulève à peine à son souffle ; empoisonnée :
	# la tête basse, qui ballotte
	if not noire and _mort < 0.0 and _tete != null:
		if couchee > 0.01:
			rot += (0.34 + 0.03 * sin(_souffle)) * couchee
			d += Vector2(0.04, 0.24) * H * couchee
		if empoisonnee > 0.0:
			rot += 0.24 + 0.08 * sin(_anim * 2.3)
			d += Vector2(0.03 + 0.02 * sin(_anim * 1.1), 0.13) * H
	_tete_rot = lerpf(_tete_rot, rot * souple, raide)
	_tete_d = _tete_d.lerp(d * souple, raide)
	var td := _tete_d
	# (la tête ne suit pas tout à fait le roulis du dos, ni le bond : elle regarde droit)
	var tr := _tete_rot - 0.6 * _porte_a - 0.5 * (tang - _porte_a - _penche) * (1.0 if _mort < 0.0 else 0.0)
	td.y -= 0.35 * _porte
	if noire and _mort < 0.0 and _tete != null:
		# la Noire : sa tête ne bouge presque pas quand elle marche. Ce sont ses épaules qui roulent, son corps qui tourne
		# autour : on la retient là où elle serait si le corps ne tanguait ni ne rebondissait (moins au galop).
		var tient := lerpf(0.85, 0.4, _bond) * (1.0 - couchee)
		var pv0: Vector2 = _sq["tete"]["pivot"]
		td += _t_corps.basis_xform_inv(pv0 + Vector2(x, pose_y) - _t_corps * pv0) * tient
		tr = lerpf(tr, _tete_rot - tang, tient)
	if _n_cote == 1:
		# (un oiseau, un bipède : la tête va de l'avant à chaque pas, puis attend)
		var w := fposmod(u * 2.0, 1.0)
		td.x += H * 0.09 * (smoothstep(0.0, 0.3, w) - w) * marche * (1.0 - _bond)
	if _mort >= 0.0 and not six:
		# (la tête retombe au sol)
		tr += 0.42 * smoothstep(0.1, CHUTE + 0.1, _mort)
		td.y += H * 0.3 * smoothstep(0.1, CHUTE + 0.1, _mort)
	if _tete == null:
		_t_tete = Transform2D.IDENTITY
	else:
		var pv_t: Vector2 = _sq["tete"]["pivot"]
		_t_tete = Transform2D(tr, Vector2.ONE, 0.0, pv_t + td) * Transform2D(0.0, -pv_t)
	var demi := Transform2D(0.0, Vector2(0.5, 0.5), 0.0, Vector2.ZERO)
	sprite.transform = _t_corps * demi
	if _dessus != null:
		_dessus.transform = _t_corps * demi
	if _tete != null:
		_tete.transform = _t_corps * _t_tete * demi
	if _machoire != null:
		_noire_images(demi)


# la Noire (scripts/noire_corps.gd) : sa gueule et son sommeil sont d'autres images que sa planche. La gueule fermée, sa tête
# est d'un seul tenant ; ouverte, on montre la tête sans sa mâchoire (les dents du haut) et la mâchoire à part, derrière, qui
# tourne autour de sa charnière. Endormie, son corps roulé vient par-dessus le reste, qu'on ne dessine plus ensuite.
func _noire_images(demi: Transform2D) -> void:
	var ouverte := _gueule > 0.02 and _mort < 0.0
	if ouverte != _machoire.visible:
		_machoire.visible = ouverte
		var c: Dictionary = _sq["plus"]["gueule"] if ouverte else _sq["tete"]
		_tete.texture = c["tex"]
		_tete.offset = c["pos"] * 2.0
	if ouverte:
		var ch: Vector2 = _sq["reperes"]["machoire"]
		_machoire.transform = _t_corps * _t_tete * Transform2D(_gueule, ch) * Transform2D(0.0, -ch) * demi
	var k := smoothstep(0.55, 0.9, couchee) if _mort < 0.0 else 0.0
	if (k > 0.0) != _roulee.visible or (k < 1.0) != sprite.visible:
		_roulee.visible = k > 0.0
		for n in _pivot.get_children():
			if n != _roulee and n != _machoire:
				n.visible = k < 1.0
	if k > 0.0:
		# (elle respire : son dos se soulève, lentement)
		_roulee.self_modulate.a = k
		_roulee.transform = Transform2D(0.0, Vector2(1.0 - 0.01 * sin(_souffle), 1.0 + 0.03 * sin(_souffle)), 0.0, Vector2.ZERO) * demi


# ce qu'elle fait quand elle ne va nulle part : une proie broute, guette, hume ; un chasseur guette, hume, flaire le sol ;
# toutes piétinent, s'ébrouent, se retournent (une bête lourde moins souvent)
func _gestes_repos(delta: float) -> void:
	_geste_t -= delta
	_geste_age += delta
	if _marche > 0.3 or role == "echo" or _mort >= 0.0:
		_geste = ""
		_geste_t = maxf(_geste_t, 0.6)
		return
	if etat == "guet" or etat == "front":
		# (le rôdeur qui va charger, la bête qui fait front : la tête levée, sans la quitter des yeux)
		_geste = "guette"
		_geste_t = 0.3
		return
	if role == "chasseur" and poste > 0.4:
		# (posté dans le noir : il ne flaire pas le sol, ne piétine pas, ne se détourne pas. Il fixe ; de loin en loin une
		# oreille tique, ou il prend le vent)
		if _geste == "flaire" or _geste == "pietine":
			_geste = ""
			_geste_t = minf(_geste_t, 0.4)
		if _geste_t > 0.0:
			return
		_geste_age = 0.0
		var hasard_p := randf()
		if hasard_p < 0.3:
			_geste = "tique"
			_geste_t = 0.4
		elif hasard_p < 0.4:
			_geste = "hume"
			_geste_t = randf_range(1.1, 1.5)
		else:
			_geste = ""
			_geste_t = randf_range(2.5, 6.0)
		return
	if _geste_t > 0.0:
		return
	_geste_age = 0.0
	if role == "noire":
		# (elle ne broute ni ne flaire, et ne se détourne pas : elle gratte le sol d'une patte, s'ébroue ; noire.gd décide du reste)
		var hasard := randf()
		if ordre == "dort":
			_geste = ""
			_geste_t = 2.0
		elif hasard < 0.5:
			_geste = "pietine"
			_pietine = 1.0
			_geste_t = randf_range(1.2, 2.6)
		elif hasard < 0.62:
			_geste = "frisson"
			_geste_t = 0.5
		else:
			_geste = ""
			_geste_t = randf_range(0.8, 2.0)
		return
	var x := randf()
	var tourne := 0.12 * (1.0 - 0.6 * _poids)
	if role == "proie":
		# (le monde test : sa quête décide d'une part de ses gestes — le nez au sol, le nez levé ; scripts/profil.gd)
		if not profil.is_empty() and Profil.geste(self, x):
			return
		# (craintive, elle broute moins et guette plus : on le voit avant de l'approcher)
		if x < 0.4 - 0.25 * crainte:
			_geste = "broute"
			_geste_t = randf_range(1.6, 3.6)
		elif x < 0.62:
			_geste = "guette"
			_geste_t = randf_range(0.8, 1.8)
		elif x < 0.7:
			_geste = "hume"
			_geste_t = randf_range(1.1, 1.5)
		elif x < 0.7 + tourne:
			# (un regard qui se détourne)
			_geste = ""
			regard = -regard
			_geste_t = randf_range(1.0, 2.0)
		elif x < 0.88:
			_geste = "pietine"
			_pietine = 1.0
			_geste_t = randf_range(0.8, 1.2)
		elif x < 0.93:
			_geste = "frisson"
			_geste_t = 0.5
		else:
			_geste = ""
			_geste_t = randf_range(0.8, 2.0)
	else:
		if x < 0.32:
			_geste = "guette"
			_geste_t = randf_range(1.0, 2.2)
		elif x < 0.47:
			_geste = "hume"
			_geste_t = randf_range(1.1, 1.6)
		elif x < 0.6:
			_geste = "flaire"
			_geste_t = randf_range(1.6, 2.8)
		elif x < 0.6 + tourne:
			_geste = ""
			regard = -regard
			_geste_t = randf_range(1.5, 3.0)
		elif x < 0.8:
			_geste = "pietine"
			_pietine = 1.0
			_geste_t = randf_range(0.8, 1.3)
		elif x < 0.85:
			_geste = "frisson"
			_geste_t = 0.5
		else:
			_geste = ""
			_geste_t = randf_range(1.0, 2.5)


# chaque patte : la hanche suit le corps, le pied est là où son pas l'a mis ; le genou plie du côté de la planche
func _pas_des_pattes() -> void:
	var n_p := _p_pts.size()
	if n_p == 0:
		return
	var H := _H
	var c := _c
	var plie := smoothstep(0.08, 0.45, _mort) if _mort >= 0.0 else 0.0
	var haut := maxf(_levee * H, 0.5)
	for i in n_p:
		var pts := _p_pts[i]
		var n := pts.size() - 1
		var devant := _p_devant[i]
		var hanche := _t_corps * pts[0]
		var pied := pts[n] + Vector2(_p_off[i], -_p_lev[i])
		# (frappée : les pieds s'écartent, les pattes plient)
		pied.x += (pts[n].x - c.x) * 0.18 * _derobe
		if i == _boite_i and plie <= 0.0:
			# (la Noire, deux cicatrices : la patte prise, elle la pose à peine ; à l'arrêt, elle la tient levée)
			pied.y -= H * lerpf(0.075, 0.03, _marche)
		var lev := clampf(_p_lev[i] / haut, 0.0, 1.0)
		if plie > 0.0:
			# morte : les pattes ne portent plus. Sur le dos, elles se replient et frémissent ; sur le flanc, celles de devant
			# s'étalent au sol (vers nous), celles de derrière se perdent sous le corps
			var v := pts[n] - pts[0]
			var portee := _p_portee[i]
			var replie := pts[0]
			if _n_cote >= 3:
				var fremit := 0.35 * sin(_mort * 23.0 + float(i) * 1.7) * (1.0 - smoothstep(CHUTE, CHUTE + GISANT + 0.6, _mort))
				replie += v.rotated(0.6 * (1.0 if devant else -1.0) + fremit) * 0.5
			elif _p_loin[i]:
				replie += Vector2(v.x * 0.5, v.y * 0.2)
			else:
				replie += Vector2(v.x * 0.4 + portee * (0.4 if devant else -0.3), portee * 0.62)
			pied = pied.lerp(_t_corps * replie, plie)
			lev = plie
		var libre := plie > 0.0 or role == "echo"
		if _p_trois[i] and not libre:
			var j3 := _ik3(i, hanche, pied, lev)
			_pieds[i] = j3
			_rot_pieds[i] = wrapf((j3[n] - j3[n - 1]).angle() - _p_ang3[i], -PI, PI) * clampf(lev * 1.4, 0.0, 1.0)
			continue
		var j := _ik(i, hanche, pied, libre)
		_pieds[i] = j
		var bas: Vector2 = j[n] - j[1]
		_rot_pieds[i] = wrapf(bas.angle() - _p_ang[i], -PI, PI) * clampf(lev * 1.4, 0.0, 1.0)


# deux os : la cuisse, et le reste de la patte d'un seul tenant ; le genou du côté où la planche le plie. La cuisse ne
# s'écarte pas trop de son repos (une patte ne se retourne pas, ne s'arrache pas de l'épaule) ; ce qui manque alors pour
# atteindre le pied, le bas de la patte le rattrape en s'allongeant ou en se tassant un peu (le pied qui se déroule)
func _ik(i: int, h: Vector2, f: Vector2, libre: bool) -> PackedVector2Array:
	var l1 := _p_l1[i]
	var l2 := _p_l2[i]
	var d := f - h
	var l := d.length()
	var dist := clampf(l, absf(l1 - l2) + 0.01, l1 + l2 - 0.001)
	var dir := d / l if l > 0.0001 else Vector2.DOWN
	var a := acos(clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0))
	var ang := dir.angle() - a * _p_plie[i]
	if not libre:
		var da := wrapf(ang - _p_ang0[i], -PI, PI)
		var lim := _p_lim[i]
		if absf(da) > lim:
			ang = _p_ang0[i] + clampf(da, -lim, lim)
	var genou := h + Vector2.from_angle(ang) * l1
	var bas := f - genou
	var lb := bas.length()
	var etire := 1.0 if libre else clampf(lb / l2, 0.82 - _p_jeu[i], 1.0 + _etire + 0.05 + _p_jeu[i])
	var vers := bas / lb if lb > 0.0001 else Vector2.DOWN
	var pied := genou + vers * l2 * etire
	_p_etire[i] = etire
	var out := PackedVector2Array([h, genou])
	var rel := _p_rel[i]
	if not rel.is_empty():
		var ang_b := vers.angle()
		for r in rel:
			out.append(genou + r.rotated(ang_b) * etire)
	out.append(pied)
	return out


# trois os : la cuisse, la jambe, et le canon (ou le long pied d'un sauteur). Posé, le dernier os suit à moitié le balancement
# de la patte ; levé, il pend sous le jarret (un peu en arrière quand le pied vient de quitter le sol). La cuisse et la jambe
# vont de la hanche au jarret : quand le pied se lève, c'est la jambe qui remonte et le jarret qui se ferme. La cuisse bouge
# peu, et le jarret ne plie que d'un côté, celui de sa pose : la patte arrière ne part plus sous le ventre d'un bloc
func _ik3(i: int, h: Vector2, f: Vector2, lev: float) -> PackedVector2Array:
	var c := _p_seg[i][2]
	var phi := wrapf((f - h).angle() - _p_ang_hp[i], -PI, PI)
	# (derrière : la patte a tourné vers l'arrière de sa pose)
	var derriere := smoothstep(-0.3, 0.3, phi)
	# (levé, le dernier os pend sous le jarret plutôt qu'il ne suit la patte : c'est la jambe qui remonte, et le jarret se ferme)
	var a3 := _p_ang3[i] + _p_suit3[i] * clampf(phi, -0.9, 0.9) * (1.0 - 0.6 * lev) + lev * lerpf(-0.08, 0.2, derriere)
	var haut: Array = _ik3_haut(i, h, f - Vector2.from_angle(a3) * c)
	# le jarret ne se retourne pas : sinon le dernier os revient presque dans le prolongement de la jambe, et l'on refait le haut
	var sens := _p_tour3[i]
	if sens != 0.0:
		var jambe: float = (Vector2(haut[1]) - Vector2(haut[0])).angle()
		if wrapf(a3 - jambe, -PI, PI) * sens < 0.12:
			a3 = jambe + 0.12 * sens
			haut = _ik3_haut(i, h, f - Vector2.from_angle(a3) * c)
	var genou: Vector2 = haut[0]
	var jarret: Vector2 = haut[1]
	# (le dernier os revient vers le pied posé, s'allonge ou se tasse un peu : le pied tient au sol)
	var fin: Vector2 = f - jarret
	var lf: float = fin.length()
	var e3: float = clampf(lf / c, 0.88, 1.0 + _etire + 0.06)
	var pied: Vector2 = jarret + (fin / lf if lf > 0.0001 else Vector2.DOWN) * c * e3
	return PackedVector2Array([h, genou, jarret, pied])


# la cuisse et la jambe, de la hanche h jusqu'au jarret voulu : [le genou, le jarret atteint]. Le genou du côté où la planche
# le plie ; la cuisse ne s'écarte pas trop de son repos ; la jambe s'allonge ou se tasse un peu si le jarret est hors de portée
func _ik3_haut(i: int, h: Vector2, voulu: Vector2) -> Array:
	var a := _p_seg[i][0]
	var b := _p_seg[i][1]
	var dj := voulu - h
	var lj := dj.length()
	var dist := clampf(lj, absf(a - b) + 0.01, a + b - 0.001)
	var vers_j := dj / lj if lj > 0.0001 else Vector2.DOWN
	var ouvre := acos(clampf((a * a + dist * dist - b * b) / (2.0 * a * dist), -1.0, 1.0))
	var ang := vers_j.angle() - ouvre * _p_plie2[i]
	var da := wrapf(ang - _p_ang0[i], -PI, PI)
	var lim := minf(_p_lim[i], 0.62)
	if absf(da) > lim:
		ang = _p_ang0[i] + clampf(da, -lim, lim)
	var genou := h + Vector2.from_angle(ang) * a
	var bas := voulu - genou
	var lb := bas.length()
	var e2 := clampf(lb / b, 0.86, 1.0 + _etire + 0.06)
	_p_etire[i] = e2
	return [genou, genou + (bas / lb if lb > 0.0001 else Vector2.DOWN) * b * e2]


# --- la queue ---

# elle vit autour de sa racine : un ressort la ramène à sa pose (levée dans la fuite, basse à l'affût, à plat quand elle
# meurt), ce que fait le corps la secoue (elle traîne au départ, dépasse à l'arrêt, bat au pas), son bout suit sa base avec
# du retard ; au repos, selon son caractère, elle fouette (les audacieux, les chasseurs) ou frémit (les craintifs)
func _animer_queue(delta: float) -> void:
	var dt := minf(delta, 0.05)
	# ce qui la secoue : la racine, portée par le corps, et l'élan de la bête
	var racine := _t_corps * _q_pivot
	var vr := (racine - _q_avant) / maxf(dt, 0.001)
	_q_avant = racine
	if _q_neuve:
		_q_neuve = false
		vr = Vector2.ZERO
		_q_vit = Vector2.ZERO
	var acc := ((vr - _q_vit) / maxf(dt, 0.001)).limit_length(2200.0)
	_q_vit = vr
	acc.x += clampf(_accel, -700.0, 700.0)
	var dir := _q_axe.rotated(_q_a)
	var couple := 1.1 * (acc.x * dir.y - acc.y * dir.x) / maxf(_q_long, 6.0)
	# sa pose
	var cible := 0.0
	var cible_b := 0.0
	var vif_a := 0.0              # (ce qui frémit va droit au dessin : le ressort l'étoufferait)
	var vif_b := 0.0
	var w := lerpf(15.0, 8.0, _poids)
	var z := 0.36
	var repos := 1.0 - _marche
	if _mort >= 0.0:
		# (elle retombe, molle, à plat derrière elle)
		cible = wrapf(Vector2(-1.0, 0.25).angle() - _q_axe.angle(), -PI, PI) * smoothstep(0.0, CHUTE, _mort)
		w *= 0.7
		z = 0.7
	elif role == "echo":
		# (une fumée : elle ondule lentement)
		cible = 0.22 * sin(_anim * 1.1)
		cible_b = 0.3 * sin(_anim * 1.1 - 1.2)
		w *= 0.5
		z = 0.8
	else:
		var vite := _course + _bond
		# (dans la fuite, la queue d'une proie se dresse ; celle d'un chasseur lancé file droit derrière lui)
		var levee := Vector2(-0.5, -0.87) if role == "proie" else Vector2(-1.0, -0.1)
		if role == "noire":
			# (la sienne, longue et maigre, traîne derrière elle sans se lever)
			levee = Vector2(-1.0, 0.3)
		cible += wrapf(levee.angle() - _q_axe.angle(), -PI, PI) * (0.55 if role == "proie" else 0.8) * vite
		cible += wrapf(Vector2(-1.0, 0.42).angle() - _q_axe.angle(), -PI, PI) * 0.6 * _affut
		cible += 0.02 * sin(_souffle * 0.5 + 1.0) * repos
		# (au pas, elle bat la mesure)
		cible += 0.06 * _q_souple * sin(_phase * TAU) * _marche * (1.0 - vite) * (1.0 - _affut)
		if _geste == "guette":
			cible += 0.1
		if _geste == "frisson":
			vif_b += 0.22 * sin(_geste_age * 34.0 - 1.0) * sin(PI * clampf(_geste_age / 0.5, 0.0, 1.0))
		# ses gestes à elle, au repos ; à l'affût, son bout bat
		_q_attente -= dt
		if _q_geste == "" and _q_attente <= 0.0 and (_marche < 0.2 or _affut > 0.5 or (role == "noire" and ordre != "charge" and ordre != "dort")):
			var hardi := audace > 0.55 or (role != "proie" and audace > 0.3) or _affut > 0.5
			_q_geste = "fouette" if hardi else "fremit"
			_q_geste_t = 0.0
			_q_geste_s = 1.0 if randf() < 0.65 else -1.0
			if hardi:
				_q_geste_d = lerpf(0.5, 0.85, _poids)
				_q_attente = randf_range(2.2, 5.5) * (1.4 - 0.7 * audace)
				if _tapi > 0.5:
					# (posté : seul son bout bat, de loin en loin)
					_q_attente *= 1.8
				if role == "noire":
					# (sa queue fouette sans cesse, de plus en plus vite quand elle va charger)
					_q_geste_d = lerpf(0.5, 0.3, aplatie)
					_q_attente *= lerpf(0.38, 0.1, aplatie)
			else:
				_q_geste_d = 0.42
				_q_attente = randf_range(1.8, 5.0) * (0.6 + audace)
		if _q_geste != "":
			_q_geste_t += dt
			var g := clampf(_q_geste_t / _q_geste_d, 0.0, 1.0)
			if _q_geste == "fouette":
				# (un coup lent, puis le bout qui claque)
				cible += 0.42 * _q_souple * _q_geste_s * sin(PI * g) * (1.0 if _affut < 0.5 else 0.3)
				cible_b += 0.5 * _q_souple * _q_geste_s * sin(TAU * g - 0.9) * sin(PI * g)
			else:
				vif_b += 0.26 * sin(TAU * 9.0 * _q_geste_t) * sin(PI * g)
				vif_a += 0.05 * sin(TAU * 9.0 * _q_geste_t) * sin(PI * g)
			if g >= 1.0:
				_q_geste = ""
	cible = clampf(cible, -1.15, 1.15)
	_q_av += (-w * w * (_q_a - cible) - 2.0 * z * w * _q_av + couple) * dt
	_q_a = clampf(_q_a + _q_av * dt, -1.3, 1.3)
	# le bout : il suit la base, en retard
	var wb := w * 0.8
	cible_b += clampf(-_q_av * 0.085, -0.7, 0.7) * _q_souple
	_q_bv += (-wb * wb * (_q_b - cible_b) - 2.0 * 0.32 * wb * _q_bv + couple * 0.7 * _q_souple) * dt
	_q_b = clampf(_q_b + _q_bv * dt, -1.2, 1.2)
	# les tranches du dessin, chacune tournée autour de la racine
	for k in _q_t.size():
		var t := _q_t[k]
		var a := (_q_a + vif_a) * smoothstep(0.0, 0.3, t) + (_q_b + vif_b) * t * t
		var co := cos(a)
		var si := sin(a)
		for s in 2:
			var r := _q_repos[2 * k + s] - _q_pivot
			_q_pts[2 * k + s] = _q_pivot + Vector2(r.x * co - r.y * si, r.x * si + r.y * co)
	_queue.polygon = _q_pts
	_queue.transform = _t_corps


# --- l'œil ---

# elle cligne : de temps en temps, parfois deux fois de suite ; moins quand elle guette
func _cligner(delta: float) -> void:
	if _cligne >= 0.0:
		_cligne += delta
		if _cligne >= _cligne_d:
			_cligne = -1.0
		return
	# (posté dans le noir, il fixe : un clignement lent, rare, jamais deux de suite ; scripts/yeux.gd éteint alors ses deux yeux)
	var fixe := role == "chasseur" and poste > 0.5
	_cligne_t -= delta * (0.45 if fixe else (0.4 if _geste == "guette" else (0.3 if role == "noire" else 1.0)))
	if _cligne_t <= 0.0:
		_cligne = 0.0
		_cligne_d = lerpf(0.17, 0.27, _poids) * (2.3 if fixe else 1.0)
		_cligne_t = randf_range(0.22, 0.4) if randf() < 0.16 and not fixe else randf_range(2.4, 6.5)


# ce que lit le shader de son encre
func _parametres() -> void:
	_param("eclat", _eclat * 0.85)
	if role == "noire":
		# le liseré du feu : la nuit, au bord de sa lumière, le feu accroche ce que son dessin a de clair (les poils de son
		# échine, le dessus de sa tête, ses dents) ; le reste demeure une ombre (shaders/bete_encre.gdshader, lisere)
		var force := 0.0
		if jeu != null and not jeu.est_jour():
			for f in jeu.feux_et_foyers():
				if f.allume():
					var r: float = f.rayon()
					force = maxf(force, 1.0 - smoothstep(r * 1.15, r * 2.4, position.distance_to(f.position)))
		# (la braise, tirée vers le rouge : la nuit bleuit tout ce qu'elle touche)
		_param("lisere", Vector3(P.BRAISE.r, P.BRAISE.g * 0.7, P.BRAISE.b * 0.4) * (LISERE * force))
	if role == "echo" or _mort >= 0.0 or _dissipe >= 0.0:
		_param("origine", global_position)
		_param("temps", fmod(_anim, 600.0))
	if _sans:
		var H := _H
		var hauteur := maxf(4.0, float(_sq["corps"]["taille"].y))
		_param("onde", clampf(H * (0.1 + 0.16 * _marche) / hauteur, 0.0, 0.09))
		_param("onde_phase", fmod(_onde_phase, TAU * 100.0))


func _param(n: String, v) -> void:
	if _params.get(n) != v:
		_params[n] = v
		_mat.set_shader_parameter(n, v)


# --- la mort, la dissipation d'un écho ---

func _finir(delta: float) -> void:
	if _dissipe >= 0.0:
		_dissipe += delta
		modulate.a = maxf(0.0, modulate.a - delta * 2.2)
		if _pivot != null:
			_pivot.scale *= 1.0 + delta * 0.8
			_param("temps", fmod(_anim + _dissipe * 3.0, 600.0))
		_anim += delta
		if _dissipe > 0.5:
			queue_free()
		_redessiner()
		return
	_mort += delta
	# elle tombe (_corps, _pas_des_pattes) : lentement d'abord, puis vite ; un rebond quand elle touche le sol
	var t := clampf(_mort / CHUTE, 0.0, 1.0)
	if t >= 1.0 and not _impact:
		_impact = true
		_ressort_v -= 0.12 * lerpf(22.0, 13.0, _poids)
		_q_av -= 4.0
	_vit = Vector2.ZERO
	_marche = 0.0
	_bond = 0.0
	_course = 0.0
	_affut = 0.0
	_animer(delta)
	# puis son encre s'efface (sur un téléphone : un fondu)
	var ef := clampf((_mort - CHUTE - GISANT) / EFFACEMENT, 0.0, 1.0)
	if _fin:
		_param("dissolution", ef)
	else:
		modulate.a = 1.0 - ef
	if _mort > CHUTE + GISANT + EFFACEMENT:
		queue_free()
	_redessiner()


func _redessiner() -> void:
	if _harnais_n != null or not harnais.is_empty():
		_harnacher()
	if not _a_l_ecran:
		return
	queue_redraw()
	if _loin != null:
		_loin.queue_redraw()
		_pres.queue_redraw()
	if _traine != null:
		_traine.queue_redraw()
	# (la barre, la paupière, les miettes : seulement quand elles se voient, et une image de plus pour les effacer)
	if _haut != null and (_haut_sale or _depuis_coup < BARRE + 0.1 or _mort >= 0.0 or _cligne >= 0.0 or _derobe > 0.0):
		_haut.queue_redraw()


# --- ce qui se dessine ---

func _peindre_loin(c: CanvasItem) -> void:
	_peindre_pattes(c, true)


func _peindre_pres(c: CanvasItem) -> void:
	_peindre_pattes(c, false)


func _peindre_pattes(c: CanvasItem, loin: bool) -> void:
	var atlas: Texture2D = _sq["atlas"]
	var pattes: Array = _sq["pattes"]
	var demi := Vector2(0.5, 0.5)
	for i in pattes.size():
		if _p_loin[i] != loin:
			continue
		var p: Dictionary = pattes[i]
		var j: PackedVector2Array = _pieds[i]
		var cel: Array = p["cellules"]
		# (le bas de la patte, un peu allongé ou tassé pour que le pied tienne au sol : chaque morceau à la longueur qu'il a
		# entre ses deux articulations)
		var seg := _p_seg[i]
		for s in cel.size():
			var a := j[s]
			var bas := Vector2(0.5 * clampf(a.distance_to(j[s + 1]) / seg[s], 0.8, 1.2), 0.5)
			c.draw_set_transform(a, (j[s + 1] - a).angle(), demi if s == 0 else bas)
			c.draw_texture_rect_region(atlas, Rect2(-cel[s]["debut"], cel[s]["region"].size), cel[s]["region"])
		var pied: Dictionary = p["pied"]
		if not pied.is_empty():
			c.draw_set_transform(j[j.size() - 1], _rot_pieds[i], demi)
			c.draw_texture_rect_region(atlas, Rect2(-pied["ancre"], pied["region"].size), pied["region"])
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# la traîne d'un écho : son corps, là où il était, qui se défait
func _peindre_traine(c: CanvasItem) -> void:
	if _pivot == null:
		return
	var corps: Dictionary = _sq["corps"]
	var n := _sillage.size()
	for i in n:
		var k := float(i + 1) / float(n + 1)
		var off := _sillage[n - 1 - i] - position
		var s := 1.0 + 0.1 * k
		# (la traîne monte, comme une fumée)
		c.draw_set_transform(off + Vector2(0.0, -_leve - k * float(_sq["jambe"]) * 0.5), 0.0, Vector2(_pivot.scale.x * s, s))
		c.draw_texture_rect(corps["tex"], Rect2(corps["pos"], corps["taille"]), false, Color(1.0, 1.0, 1.0, 0.34 * (1.0 - k)))
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# au-dessus de tout : la barre de vie, un moment après un coup ; la paupière, le temps d'un clignement ; les miettes d'encre
# d'une bête qui s'efface. Rien n'y est dessiné le reste du temps.
func _peindre_haut(c: CanvasItem) -> void:
	_haut_sale = false
	var a := 1.0 - smoothstep(BARRE - 0.7, BARRE, _depuis_coup)
	if a > 0.0 and pv > 0.0 and pv < pv_max and _mort < 0.0:
		_haut_sale = true
		var w := clampf(largeur * 0.5, 14.0, 44.0)
		var y: float = float(_sq.get("haut", -largeur * 0.6)) - 5.0
		var g := Vector2(-w * 0.5, y)
		c.draw_line(g, g + Vector2(w, 0.0), Color(P.PAPIER, 0.42 * a), 2.6, true)
		c.draw_line(g, g + Vector2(w * pv / pv_max, 0.0), Color(P.ENCRE, 0.92 * a), 1.3, true)
	var ef := clampf((_mort - CHUTE - GISANT) / EFFACEMENT, 0.0, 1.0) if _mort >= 0.0 else 0.0
	var ferme := 1.0 - paupiere()
	if ferme > 0.03 and _a_oeil and role != "echo" and _pivot != null and absf(_pivot.scale.x) > 0.5 and ef < 0.3 and (_roulee == null or not _roulee.visible or _roulee.self_modulate.a < 0.6):
		_haut_sale = true
		_peindre_paupiere(c, ferme, 1.0 - ef / 0.3)
	if _mort > CHUTE + GISANT and _fin and not _miettes.is_empty():
		_haut_sale = true
		var ctr: Vector2 = _pivot.transform * (_t_corps * Vector2(_sq["centre"]))
		var r := Vector2(largeur * 0.32, largeur * 0.12)
		var encre := robe.darkened(0.6)
		for m in _miettes:
			var age: float = (ef - m.z * 0.6) / 0.4
			if age <= 0.0 or age >= 1.0:
				continue
			var q: Vector2 = ctr + Vector2(m.x * r.x, m.y * r.y) + Vector2(m.x * 3.0, -largeur * 0.25) * age
			c.draw_circle(q, 0.55 + 0.5 * (1.0 - age), Color(encre, 0.8 * sin(PI * age)))


# la paupière : la peau descend sur l'œil (et monte d'en dessous), son bord est un trait d'encre ; fermée, il ne reste que ce
# trait, un peu courbe. Des traits seulement : un seul appel de dessin, et seulement le temps du clignement.
func _peindre_paupiere(c: CanvasItem, ferme: float, alpha: float) -> void:
	var t := _pivot.transform * (_t_corps * _t_tete)
	var o := t * _oeil_local
	var ax := t.basis_xform(Vector2.RIGHT).normalized()
	var bas := t.basis_xform(Vector2.DOWN).normalized()
	var r := _oeil_rayon * 1.04
	var peau := Color(robe.lerp(P.ENCRE, 0.2), alpha)
	var encre := Color(P.ENCRE, alpha)
	# (les deux paupières se rejoignent un peu sous le milieu de l'œil)
	var joint := r * 0.25
	var y_haut := lerpf(-r, joint, ferme)
	var y_bas := lerpf(r, joint, ferme)
	for k in 3:
		var y0 := lerpf(-r, y_haut, float(k) / 3.0)
		var y1 := lerpf(-r, y_haut, float(k + 1) / 3.0)
		var ym := (y0 + y1) * 0.5
		var demi := sqrt(maxf(r * r - ym * ym, 0.0))
		if y1 - y0 > 0.02 and demi > 0.05:
			c.draw_line(o + bas * ym - ax * demi, o + bas * ym + ax * demi, peau, y1 - y0 + 0.25)
	if r - y_bas > 0.05:
		var ym2 := (r + y_bas) * 0.5
		var demi2 := sqrt(maxf(r * r - ym2 * ym2, 0.0))
		c.draw_line(o + bas * ym2 - ax * demi2, o + bas * ym2 + ax * demi2, peau, r - y_bas + 0.25)
	# le bord de la paupière : un trait d'encre, qui se creuse quand l'œil se ferme
	var demi3 := sqrt(maxf(r * r - y_haut * y_haut, 0.0)) * lerpf(1.0, 1.12, ferme)
	var creux := r * 0.22 * ferme
	var gros := maxf(0.55, r * 0.3)
	var p0 := o + bas * (y_haut - creux) - ax * demi3
	var p1 := o + bas * (y_haut + creux * 0.6)
	var p2 := o + bas * (y_haut - creux) + ax * demi3
	c.draw_line(p0, p1, encre, gros)
	c.draw_line(p1, p2, encre, gros)


func _draw() -> void:
	if _pivot != null:
		if role == "echo":
			return
		# l'ombre de contact : sous le corps, plus petite quand il se lève, couchée avec lui quand il tombe
		var rx: float = _sq["ombre"]
		var cx: float = float(_sq["ombre_x"]) * _pivot.scale.x + _recul.x
		var H := _H
		var leve := clampf(_leve / maxf(H, 1.0), 0.0, 1.5)
		var a := 1.0 - 0.45 * leve
		var w := rx * (1.0 - 0.3 * leve)
		if _mort >= 0.0:
			var t := clampf(_mort / CHUTE, 0.0, 1.0)
			var ctr: Vector2 = _pivot.transform * (_t_corps * Vector2(_sq["centre"]))
			cx = lerpf(cx, ctr.x, t)
			w = lerpf(w, rx * 0.8, t)
			a *= 1.0 - clampf((_mort - CHUTE - GISANT) / EFFACEMENT, 0.0, 1.0)
		var h := w * 0.24 + 0.6
		draw_texture_rect(_penombre(), Rect2(cx - w, 0.8 - h, 2.0 * w, 2.0 * h), false, Color(1.0, 1.0, 1.0, 0.34 * a))
		return
	_ellipse(Vector2(0, 1), largeur * 0.36, largeur * 0.09, Color(0, 0, 0, 0.25))
	# (pas de planche pour cette lignée : une silhouette simple, à sa taille et dans sa robe)
	var k := largeur
	var s := regard
	var b := -absf(sin(_t * 9.0)) * 1.5 if etat != "repos" else 0.0
	_ellipse(Vector2(0, -k * 0.3 + b), k * 0.4, k * 0.19, robe)
	draw_circle(Vector2(s * k * 0.42, -k * 0.42 + b), k * 0.13, robe.darkened(0.15))
	for x in [-0.25, -0.12, 0.15, 0.27]:
		draw_line(Vector2(x * k, -k * 0.18 + b), Vector2(x * k, 0), robe.darkened(0.35), maxf(1.5, k * 0.05))


func _process_sillage(delta: float) -> void:
	_sillage_t -= delta
	if _sillage_t <= 0.0:
		_sillage_t = 0.08
		_sillage.append(position)
		var n := 5 if _fin else 3
		while _sillage.size() > n:
			_sillage.remove_at(0)


# une pénombre ronde, d'encre, plus dense au milieu (une seule pour toutes les bêtes)
static func _penombre() -> ImageTexture:
	if _ombre_tex == null:
		var n := 48
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var r := Vector2((x + 0.5) / n * 2.0 - 1.0, (y + 0.5) / n * 2.0 - 1.0).length()
				var a := pow(clampf(1.0 - r, 0.0, 1.0), 1.4)
				img.set_pixel(x, y, Color(P.ENCRE, a))
		_ombre_tex = ImageTexture.create_from_image(img)
	return _ombre_tex


func _ellipse(c: Vector2, rx: float, ry: float, couleur: Color) -> void:
	if _cercle.is_empty():
		for i in 20:
			_cercle.append(Vector2.from_angle(TAU * i / 20.0))
	draw_set_transform(c, 0.0, Vector2(rx, ry))
	draw_colored_polygon(_cercle, couleur)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# --- son harnais (scripts/harnais.gd) : le licol et sa longe, les sacoches, la selle ; la tête au sol quand elle mange ---

const Harnais := preload("res://scripts/harnais.gd")
var _harnais_n: Harnais          # ce qui dessine son harnais (créé la première fois qu'elle en porte un)
var _au_sol := Vector3(-1.0, 0.0, 0.0)


# son harnais la suit, cette image (il se pose sur elle la première fois : une bête à pattes, qui a sa planche)
func _harnacher() -> void:
	if _harnais_n == null:
		if _pivot == null or sprite == null or _sans or _p_pts.is_empty() or role == "echo":
			return
		_harnais_n = Harnais.new()
		_harnais_n.monter(self)
	_harnais_n.suivre()


# la tête au sol, pour manger : (de combien elle tourne autour de la base du cou, de combien elle descend en plus, de
# combien les épaules s'abaissent). Le cou donne d'abord ce qu'il peut ; les épaules, puis la tête elle-même, le reste
func _tete_au_sol() -> Vector3:
	if _au_sol.x < 0.0:
		var rt: Rect2 = _sq["tete"]["rect"]
		var pv_t: Vector2 = _sq["tete"]["pivot"]
		var museau := Vector2(rt.end.x, rt.position.y + rt.size.y * 0.6) - pv_t
		var l := maxf(museau.length(), 1.0)
		var bas := -1.2 - pv_t.y
		var rot := clampf((asin(bas / l) if bas < l else PI * 0.5) - museau.angle(), 0.2, 1.2)
		var reste := maxf(0.0, bas - museau.rotated(rot).y)
		var bras := maxf(pv_t.x - _c.x, _H * 0.5)
		var epaules := clampf(reste * 0.6 / bras, _broute_penche * 0.6, 0.2)
		_au_sol = Vector3(rot, clampf(reste - epaules * bras, 0.0, _H * 0.4), epaules)
	return _au_sol
