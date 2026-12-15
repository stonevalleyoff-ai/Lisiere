# Un cerveau commun pour toutes les lignées (plan)

Aujourd'hui, chaque proie du monde test a son propre cerveau (`scripts/cerveau.gd`) : un petit réseau de 837 poids, appris
lignée par lignée et époque par époque. Il imite d'abord le profil de la lignée, puis la survie le trie dans l'arène
(`scripts/arene_cerveau.gd`, `outils/cerveaux.js`). Pour trois mondes, cela demande environ deux heures de calcul. Une nouvelle
graine n'a donc pas de cerveaux tant qu'on n'a pas refait ce calcul.

L'idée de ce plan : **un seul cerveau pour toutes les lignées**, entraîné une fois, qui donne tout de suite un comportement à
une lignée qu'il n'a jamais vue.

## L'idée

Chaque bête utilise le même réseau. En plus de ce qu'elle perçoit, elle lui donne sa fiche. Comme la fiche change d'une
lignée à l'autre, et d'une bête à l'autre, le comportement change aussi.

- **Ce qu'elle perçoit** : les 20 entrées d'aujourd'hui, sans changement (la veilleuse, son refuge, sa santé, sa faim, sa
  méfiance, ce qu'elle faisait). Elles sont déjà relatives à la lignée : la distance à la veilleuse se compte en « distances
  de fuite » de la bête.
- **La fiche de la lignée**, lue dans son plan (`donnees/tireur.json`) : sa masse, sa vitesse, son flair, son tempérament,
  sa vie sociale et la taille de son groupe, ses heures d'activité, son refuge, sa façon de se nourrir, ce qu'elle fait quand
  on la coince, sa distance de fuite, sa forme de corps.
- **Les traits de la bête elle-même.** Chaque bête naît un peu différente des siennes (`scripts/evolution.gd`, `individu`) :
  son audace, sa taille, sa vitesse, son flair, son cuir, sa morsure, sa peur du feu, son calme. Son audace passe par le
  système d'Orvane (`addons/orvane/orvane.gd`, `individu`) : plus hardie, elle craint moins les joueurs et le feu, et ose
  plus. L'arène tire déjà ces traits à chaque épreuve, comme le jeu, et le cerveau d'aujourd'hui reçoit déjà la méfiance de
  la bête après son audace. Sa vitesse et son flair, en revanche, ne sont pas des entrées : le cerveau commun les recevra.

## Pourquoi pas un réseau qui fabrique les poids (« hyperréseau »)

Deux cerveaux qui se conduisent pareil peuvent avoir des poids sans aucun rapport : il suffit que leurs neurones soient rangés
dans un autre ordre. Les cerveaux d'aujourd'hui sont entraînés chacun de leur côté, donc un réseau qui apprendrait à
recopier leurs poids ne verrait que du bruit. L'hyperréseau ne vient qu'en dernier recours (étape 6).

## Les étapes

1. **L'essai rapide**, avec les cerveaux qui existent déjà (détaillé plus bas). Il dit si un cerveau commun peut remplacer les
   cerveaux des lignées sur des mondes qu'il n'a jamais vus. Il ne teste pas encore les traits de la bête au-delà de la
   méfiance, que les cerveaux d'aujourd'hui reçoivent déjà.
2. **Un vrai banc**, si l'essai est encourageant : une quarantaine de graines et leurs quatre époques, soit quelques centaines
   de proies. Une dizaine de graines restent réservées à l'examen, dont les trois de la démo.
3. **L'entraînement**, en deux temps, comme aujourd'hui :
   - il imite d'abord les profils de toutes les lignées ;
   - la survie le trie ensuite dans l'arène, sur un mélange de lignées à chaque génération.

   **Les traits de la bête** entrent dans la fiche (son écart d'audace, sa vitesse, son flair, son cuir, sa peur du feu).
   L'arène les tire à chaque épreuve, comme le jeu : le cerveau apprend ainsi qu'une bête hardie laisse approcher de plus près,
   qu'une bête rapide peut fuir plus tard.

   On le paie une seule fois. Il faut d'abord mesurer son coût sur un petit lot ; une nuit de calcul est une estimation. Le
   conteneur de Claude s'arrête quand personne ne travaille : une nuit entière tournerait sur un ordinateur à soi, ou en
   plusieurs séances.
4. **L'examen**, avec des critères fixés avant de mesurer. Sur les graines jamais vues, dans l'arène, on compare quatre
   conduites : le profil seul ; le cerveau commun ; le cerveau commun affiné quelques générations sur la lignée (quelques
   minutes) ; un cerveau propre, entraîné comme aujourd'hui. Seuils proposés :
   - le cerveau commun garde au moins 90 % de ce que les cerveaux propres gagnent sur le profil ;
   - affiné, il fait au moins aussi bien qu'eux ;
   - il bat le profil chez au moins autant de lignées ;
   - **à lignée égale, les bêtes hardies se conduisent vraiment plus hardiment** : elles laissent approcher la veilleuse de
     plus près que les craintives, et les rapides partent plus tard que les lentes.
5. **Dans le jeu**, si l'examen est réussi : l'export du tireur met la fiche dans chaque créature, `donnees/cerveaux.json` ne
   contient plus qu'un cerveau, et une nouvelle graine a ses cerveaux tout de suite.
6. **L'hyperréseau**, seulement si le cerveau commun échoue. Tous les cerveaux devraient alors descendre du cerveau commun,
   pour que leurs poids soient comparables.

## L'essai rapide (étape 1) : le protocole, écrit avant de mesurer

- **Les cerveaux.** 63 cerveaux des anciens mondes du tireur (graines 95, 22, 59 ; commit `ec8b134`) et 66 des mondes
  d'aujourd'hui (graines 67, 358, 366).
- **La découpe, par mondes.** Le cerveau commun apprend sur les mondes 95, 22, 59 et 67 ; il est examiné sur 358 et 366, qu'il
  n'a jamais vus, à leurs quatre époques. Les lignées d'un même monde descendent les unes des autres : on ne les sépare pas.
- **Le maître de chaque lignée** est ce que le jeu joue aujourd'hui : son cerveau évolué s'il « joue » (il bat le profil sans
  perdre en prudence), sinon son profil.
- **Les relevés.** Pour chaque lignée, 100 épreuves de l'arène conduites par son maître (les graines 1 à 100, parmi celles
  de l'imitation) : ce que la bête percevait à chaque décision, et l'intention que le maître a choisie. Les lignées des anciens
  mondes sont relevées dans le jeu d'aujourd'hui, avec les données d'avant (`donnees/tireur.json` d'avant le commit `5767c89`, et
  `donnees/cerveaux.json` du commit `ec8b134`) : depuis, seul leur dessin a changé.
- **Le cerveau commun** : les 20 entrées, plus la fiche de la lignée (environ 30 nombres) → 32 neurones → 5 intentions.
  Il apprend par imitation, comme `outils/cerveau.js` (les changements d'intention comptent 25 fois). Si l'imitation reste
  sous 90 % de décisions justes sur les mondes d'apprentissage, il passe à 64 neurones ; ce choix ne regarde que les mondes
  d'apprentissage.
- **La compilation.** La fiche est la même pour toutes les bêtes d'une lignée : sa part dans le premier calcul du réseau
  s'ajoute au biais. Le cerveau commun devient donc, pour chaque lignée, un cerveau ordinaire de 20 entrées, rangé dans une
  copie de `donnees/cerveaux.json` sous la variante « commun ». Le jeu et l'arène s'en servent sans autre changement.
- **L'examen.** Dans l'arène, sur les 200 épreuves jamais jouées (`GRAINE_TEST`, celles qui décident aujourd'hui si un cerveau
  joue), pour chaque lignée des mondes 358 et 366 : le profil seul (P), ce que le jeu joue (J) et le cerveau commun (C). La
  note et les survivantes sont comptées comme dans `outils/cerveaux.js` (`bilan`).
- **Les critères**, en moyenne sur les lignées examinées :
  1. **le gain** : C − P ≥ 0,9 × (J − P) ; si J − P est inférieur à 1 point, l'essai ne tranche pas sur ce critère ;
  2. **la prudence** : les survivantes de C ne sont pas inférieures de plus de 3 points à celles de J.

  L'essai est réussi si les deux tiennent. On rapporte aussi le nombre de lignées où C bat le profil selon la règle du jeu
  (`joueVraiment`), contre le nombre où le cerveau évolué joue aujourd'hui, et la part de décisions justes du cerveau commun
  sur les relevés des mondes examinés.
- **Sa portée.** Deux mondes d'examen, une quarantaine de lignées : une indication, pas une preuve.

## Les risques

- **Le cerveau commun peut tirer vers la bête moyenne**, comme les autres réseaux du projet. L'examen le verra, et l'affinage
  court sert à ça.
- **Une créature hors de ce qu'il a vu** (un refuge nouveau, une taille extrême) peut mal se conduire.
- **Seules les proies ont un cerveau** : les chasseurs gardent la conduite du jeu.
