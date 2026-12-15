# La démo de dix minutes

Une démo à faire essayer à **3 à 5 personnes**, pour savoir si le projet tient sa promesse avant d'aller plus loin :

> **un monde vivant où chaque créature est unique, crédible, et réagit à toi.**

Les créatures de la démo sont celles du monde test (`donnees/tireur.json`) : leur corps et leur robe viennent du tireur, leur
conduite du réseau de comportement de Stan, et les proies ont un cerveau (dépôt Fourretout). La démo dit si un joueur le voit,
et si cela change ce qu'il fait. Elle ne dit pas si le jeu est bon dans l'ensemble.

## Les liens

| lien | ce qu'il ouvre |
| --- | --- |
| https://stonevalleyoff-ai.github.io/Lisiere/?demo | la démo ; la variante est tirée au hasard, une fois par appareil |
| https://stonevalleyoff-ai.github.io/Lisiere/?demo=a | la variante a, imposée |
| https://stonevalleyoff-ai.github.io/Lisiere/?demo=b | la variante b, imposée |

Hors navigateur : `outils/godot.sh --path . -- --demo` (ou `--demo a`, `--demo b`).

L'export web a été essayé dans Chromium, sans erreur : accueil, partie, pause, « Quitter vers le titre » qui mène aux questions, réponses à la souris et au clavier, bouton « Copier mes réponses » qui remplit bien le presse-papiers. Il n'a pas encore été essayé sur un vrai téléphone.

## Ce que fait le joueur

1. **Une page d'accueil** : ce qu'on attend de lui (explorer, approcher les bêtes, rester immobile près de l'une pour
   l'observer, tenir la nuit près d'un feu) et les touches. Elle ne dit rien de la façon dont les bêtes sont faites.
2. **Dix minutes de jeu**, aujourd'hui, dans le monde test. La pause, les pages de l'atelier et l'écran de fin ne comptent pas.
   Deux rappels : à cinq minutes de la fin, puis à une minute. S'il tombe, l'écran de fin propose « Recommencer » (le temps
   continue) ou « Répondre aux questions ».
3. **Six questions**, une par page :

| | question | réponses |
| --- | --- | --- |
| 1 | Les bêtes que tu as croisées se conduisaient-elles différemment les unes des autres ? | Pas vraiment · Un peu · Beaucoup |
| 2 | Leurs réactions te semblaient-elles crédibles, comme celles de vraies bêtes ? | Non · Plutôt · Oui |
| 3 | Avais-tu l'impression que les bêtes réagissaient à ce que tu faisais ? | Non · Parfois · Souvent |
| 4 | As-tu eu envie d'en observer une de plus près, pour savoir comment elle vit ? | Non · Un peu · Oui |
| 5 | Lesquelles de ces bêtes as-tu croisées ? | quatre dessins : deux bêtes croisées, deux jamais vues, mêlées |
| 6 | Aurais-tu envie de rejouer, pour en découvrir d'autres ? | Non · Peut-être · Oui |

4. **Le texte des réponses**, à copier (« Copier mes réponses ») et à envoyer à qui a donné le lien. Il compte aussi ce que le
   joueur a fait : le temps, les parties, les chutes, les nuits, les lignées croisées, observées (6 s d'affût) et connues (18 s),
   les rencontres, les bêtes chassées. Deux lignes sont à compléter avec ses mots : une bête qui l'a marqué, et ce qui l'a gêné.

**Rien ne part tout seul** : le jeu n'envoie rien, ni à Orvane, ni au tableau des scores. Les réponses se gardent aussi sur
l'appareil (`user://demo-reponses.txt` ; hors navigateur, dans le dossier de Godot).

## Les deux variantes

| | les créatures | leur conduite |
| --- | --- | --- |
| **a** | celles du tireur | le profil de chaque lignée (refuge, quête, réaction acculée, vie sociale, domaine) et le cerveau des proies |
| **b** | les mêmes | celle du jeu seul, comme une lignée sans profil : la fuite en courant, ni refuge à elles, ni quête, ni réaction acculée à elles, ni groupe, ni domaine, ni cerveau |

Dans les deux, les bêtes ont la même robe, le même corps, les mêmes heures de sortie et la même distance de fuite (elles
passent par le plan de corps), et leurs traits évoluent de la même façon d'une aube à l'autre. Le joueur ne sait pas laquelle
il a. La comparaison dit si le comportement tiré par Stan se voit.

## Comment mener l'essai

1. **Écris la règle de décision avant de lire une seule réponse.** Celle que propose l'outil est plus bas ; change-la
   maintenant si elle ne te va pas, pas après.
2. **Envoie le lien sans rien expliquer de plus.** Ne dis pas que les bêtes sont générées, qu'elles viennent de données
   réelles, ni qu'il y a deux variantes.
3. **Partage les variantes** : `?demo=a` à la moitié des personnes, `?demo=b` à l'autre. Avec `?demo` seul, le hasard décide,
   et il peut tomber trois fois sur la même.
4. **Si tu peux, regarde-les jouer** (à côté, ou par partage d'écran), sans aider. Note les moments où elles s'arrêtent pour
   regarder une bête, ce qu'elles disent à voix haute, où elles se perdent. C'est souvent plus parlant que les réponses.
5. **Récupère les textes**, colle-les à la suite dans un fichier (`reponses.txt`), puis :

```
node outils/demo.js reponses.txt
```

L'outil compte chaque question par variante, la reconnaissance des dessins, ce que les joueurs ont fait, liste ce qui les a
marqués et gênés, et applique la règle. `node outils/demo.js --essai` vérifie qu'il sait lire.

## La règle proposée

- **La promesse tient** si au moins 60 % des joueurs (3 sur 5) nomment une bête qui les a marqués **et** ont eu envie d'en
  observer une (« Un peu » ou « Oui »).
- **Le comportement de Stan compte** si la variante a dépasse la b d'au moins un demi-point, en moyenne sur les questions 1, 2
  et 3. Il faut au moins deux joueurs de chaque côté.

## Ce qu'on en fera

- **La promesse tient, et a dépasse b** : les briques du comportement servent. On les fait entrer dans le jeu, et l'on
  continue dans ce sens.
- **La promesse tient, mais a ≈ b** : les bêtes plaisent pour leur corps et leur robe, pas pour leur conduite tirée. On met en
  pause le comportement et les cerveaux, et l'on soigne ce qui se voit.
- **La promesse ne tient pas** : personne ne remarque les bêtes. Le problème est ailleurs (lisibilité, rythme du jeu, la peur
  qui prend toute la place). Les briques invisibles (physiologie, climat, Orvane) attendent.

## Les limites

- **Avec 3 à 5 joueurs, a contre b n'est qu'une indication** : il faudrait une dizaine de joueurs par variante pour en être
  sûr. Les impressions écrites et ce qu'on voit en les regardant jouer comptent autant que les chiffres.
- **Des proches répondent gentiment.** L'épreuve des dessins et les chiffres du jeu (observées, connues, temps joué) sont
  moins sensibles à la politesse que les questions.
- **Les dix minutes sont courtes** : on y voit le premier soir et souvent une nuit, pas l'évolution des populations.
- **La variante b n'est pas une version « faite à la main »** : c'est la conduite générique du jeu. Elle dit si le profil et le
  cerveau se voient, pas s'ils font mieux qu'une conduite écrite avec soin.
- **Les réponses sont envoyées à la main** (copier-coller) : il peut en manquer.
