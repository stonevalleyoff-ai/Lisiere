#!/usr/bin/env node
// Lisière — le monde test du tireur (outils/tireur.js)
// Le tireur (dépôt Fourretout, dossier tireur/) tire des créatures imaginaires d'après des lois du réel : un plan de corps
// (des paires de membres : pattes, bras, ailes, nageoires), un squelette (la longueur de chaque os), une robe (la peau, ses
// couleurs, son dessin, ses ornements). Il raconte aussi l'histoire d'un monde (tireur/selection.js) : après une grande
// extinction, quelques petits survivants, puis 60 pas de descendance triée — des lignées qui changent de corps, se séparent,
// s'éteignent. Cet outil déroule l'histoire d'un ou plusieurs de ses mondes et en fait un lieu que Lisière sait jouer, à
// plusieurs époques : donnees/tireur.json, qui porte tout ce qu'il faut (son index, ses bêtes au contrat d'Orvane, époque par
// époque, ses plantes). Rien d'Orvane n'est touché : ce lieu n'existe que dans le jeu, et une partie qu'on y joue n'envoie
// rien à Orvane.
//
//   node outils/tireur.js                         les trois mondes par défaut, dans donnees/tireur.json
//   node outils/tireur.js --graines 7             un seul monde du tireur
//   node outils/tireur.js --epoques 54,36,18,0    les époques qu'on garde, en millions d'années avant aujourd'hui (un pas de
//                                                 l'histoire vaut un million d'années, par convention ; aujourd'hui y est toujours)
//   node outils/tireur.js --decor foret           le lieu de Lisière dont on prend les plantes, le sol et le temps (sinon : d'après le climat)
//   node outils/tireur.js --reference 100         sur combien de mondes du tireur on lit le rang d'une mesure (voir plus bas)
//   node outils/tireur.js --fourretout <dossier>  où est le dépôt Fourretout (sinon : à côté de celui-ci)
//   node outils/tireur.js --sans-comportement     sans le profil de conduite (voir plus bas)
//
// Ce qu'une bête porte, dans plan.corps : un plan de corps dans les mots de Lisière, comme une lignée d'Orvane (sa forme :
// quadrupede, bipede, oiseau, serpent ; long, haut, cou, tete, museau, oreilles, queue, posture ; ses organes ; son motif ; ses
// couleurs). Lisière la dessine donc comme toutes ses bêtes (scripts/bestiaire_*.gd), aux mêmes proportions, à la même encre.
// Ce plan est une traduction. Du squelette du tireur (la longueur du tronc, du cou, de la queue, des os de la patte, la tête,
// rapportés à l'épaisseur du corps), on ne garde que le rang de la créature parmi celles du tireur : elle reçoit le réglage de
// même rang chez les bêtes d'Orvane de sa forme (donnees/biomes). De sa robe (tireur/apparence.js) viennent ses couleurs, son
// motif et ses organes. Ce que les formes de Lisière ne savaient pas dire, elles l'ont appris pour lui : une troisième paire de
// pattes (paires), un tégument (tegument : poils, plumes, ecailles, peau), un bec (organe « bec »), une couleur vive
// (couleurs.accent). « tireur » garde ce qu'il a tiré, pour qu'on sache d'où vient la bête : sa graine, sa lignée, sa lignée
// mère, le pas où elle est née, ses ancêtres, son rôle, son plan, les os de chaque membre, ses mesures et leur rang, le texte de
// sa robe. Une lignée garde son nom et son identifiant d'une époque à l'autre : seul son corps change.
//
// Sa conduite, dans plan.comportement : le profil que tire pour elle le réseau de comportement de Stan (Fourretout,
// trois-corps/reseau-comportement.js, TC.profilComportement), d'après sa niche et son corps — ses heures, sa vie sociale, combien
// on en croise, son refuge, sa quête, son territoire, ce qu'elle fait acculée, sa distance de fuite. La graine du tirage est
// celle de son monde et de sa lignée, sans sa masse (la clé « cle ») : une lignée qui change de corps garde ses tirages. Le
// corps borne le tirage (PERMIS : grimper ou peser 8 kg au plus pour l'arbre, fouir ou peser 60 kg au plus pour le terrier).
// De ce profil viennent aussi l'heure d'activité, la sociabilité, l'effectif croisé et, pour une proie, la perception.
// scripts/profil.gd le joue. --sans-comportement : sans profil (la conduite du jeu, comme une bête d'Orvane).
'use strict';
const fs = require('fs'), path = require('path'), { execFileSync } = require('child_process');
const JEU = path.resolve(__dirname, '..'), arg = (nom, defaut) => { const i = process.argv.indexOf(nom); return i >= 0 && process.argv[i + 1] ? process.argv[i + 1] : defaut; };
const FOURRETOUT = path.resolve(arg('--fourretout', path.join(JEU, '..', 'Fourretout')));
const GRAINES = arg('--graines', '67,358,366').split(',').map(Number).filter(Number.isFinite);
const SORTIE = path.resolve(JEU, arg('--sortie', 'donnees/tireur.json')), LIEU = 'tireur';
if (!fs.existsSync(path.join(FOURRETOUT, 'tireur/tireur.js'))) { console.error(`Le tireur ne se trouve pas dans ${FOURRETOUT} (--fourretout <dossier>).`); process.exit(1); }
const T = require(path.join(FOURRETOUT, 'tireur/tireur.js'));
require(path.join(FOURRETOUT, 'tireur/silhouette.js')); require(path.join(FOURRETOUT, 'tireur/apparence.js')); require(path.join(FOURRETOUT, 'tireur/selection.js'));
const TC = T.TC, cl = (x, a, b) => x < a ? a : x > b ? b : x;
const lire = f => JSON.parse(fs.readFileSync(path.join(JEU, 'donnees', f), 'utf8'));
// (cinq chiffres : au dixième de millimètre pour une bête d'un mètre)
const n = x => +(+x).toPrecision(5), rvb = c => c ? c.map(x => Math.round(cl(x, 0, 255))) : null;

// --- ce que Lisière lit d'une lignée, traduit du tireur ---
const REGIME = { herbe: 'herbivore', feuilles: 'herbivore', graines: 'herbivore', fruits: 'herbivore', insectes: 'omnivore', omnivore: 'omnivore', viande: 'carnivore', poisson: 'carnivore' };
const DIETE = { herbe: 'herbe', feuilles: 'feuilles', graines: 'graines', fruits: 'fruits', insectes: 'insectes', viande: 'viande', poisson: 'poisson', omnivore: 'tout' };
const LOCO = { course: 'course', marche: 'marche', saut: 'saut', fouit: 'fouissage', grimpe: 'grimpe', rampe: 'reptation', vol: 'vol', plane: 'vol', nage: 'nage' };
const ACTIVITE = { jour: 'diurne', nuit: 'nocturne', 'crépuscule': 'crepusculaire' };

// --- le plan de corps, dans les mots de Lisière (scripts/bestiaire_quadrupede.gd, bestiaire_oiseau.gd, bestiaire_serpent.gd) ---
// Les mesures du tireur sont celles d'un vrai squelette : une petite tête, un long cou, de longues pattes fines. Lisière force
// le trait : une grosse tête, un corps ramassé, des pattes fortes (DIRECTION-ARTISTIQUE.md). On ne garde donc du tireur que le
// rang de chaque mesure parmi ses créatures, et on lui donne le réglage de même rang chez les bêtes d'Orvane de la même forme :
// la créature aux plus longues pattes du tireur a les pattes des plus hautes bêtes d'Orvane, la médiane celles de la médiane.
// Ce qu'une créature a de plus ou de moins que les autres se voit donc toujours, aux proportions des bêtes du jeu.
const CLES = ['long', 'haut', 'cou', 'tete', 'queue', 'museau', 'oreilles'];
const u01 = (x, a = 0, b = 1) => n(cl(x, a, b));
const MOTIFS = { rayures: 'rayures', barres: 'rayures', anneaux: 'rayures', taches: 'taches', rosettes: 'taches', mouchete: 'taches', pie: 'taches', marbre: 'taches',
  reticule: 'taches', losanges: 'taches', lignes: 'bandes', selle: 'bandes', uni: 'uni' };
const OREILLES = { longue: 1.6, grande: 1.3, feuille: 1.15, pointue: 1, ronde: 0.75 };
// un nombre entre 0 et 1, toujours le même pour une bête et un usage (ce que le tireur ne dit pas, on le tire d'elle)
function hasard(id, usage) { let h = 2166136261; for (const ch of id + '|' + usage) { h ^= ch.charCodeAt(0); h = Math.imul(h, 16777619); } return ((h >>> 0) % 10000) / 10000; }

// le canon de Lisière : les réglages des lignées d'Orvane que le jeu porte (donnees/biomes), forme par forme, triés
const CANON = {}, LIGNEES = {};
{
  const vus = new Set();
  for (const fichier of fs.readdirSync(path.join(JEU, 'donnees', 'biomes')).filter(x => x.endsWith('.json')).sort())
    for (const t of lire('biomes/' + fichier).taxons || []) {
      const c = t.plan && t.plan.corps;
      if (!c || !c.forme || vus.has(t.id)) continue;
      vus.add(t.id);
      const o = CANON[c.forme] = CANON[c.forme] || {};
      (LIGNEES[c.forme] = LIGNEES[c.forme] || []).push(c);
      for (const k of CLES) if (Number.isFinite(c[k]) && (k !== 'oreilles' || c[k] > 0.08)) (o[k] = o[k] || []).push(c[k]);
    }
  for (const f in CANON) for (const k in CANON[f]) CANON[f][k].sort((x, y) => x - y);
}
const quantile = (v, p) => { const x = cl(p, 0, 1) * (v.length - 1), i = Math.floor(x), j = Math.min(v.length - 1, i + 1); return v[i] + (v[j] - v[i]) * (x - i); };
const rang = (v, x) => { let dessous = 0, pareil = 0; for (const y of v) { if (y < x - 1e-9) dessous++; else if (y <= x + 1e-9) pareil++; } return v.length ? (dessous + 0.5 * pareil) / v.length : 0.5; };
// le réglage de Lisière pour un rang (de 0 à 1) : la valeur de même rang chez les bêtes d'Orvane de cette forme, sans leurs
// extrêmes (5 % à chaque bout). Une forme qu'Orvane a peu (moins de 12 lignées : ses bipèdes, ses oiseaux) n'a pas de
// distribution : on prend l'étendue de ses valeurs.
function canon(forme, cle, p) {
  const v = (CANON[forme] || {})[cle] || (CANON.quadrupede || {})[cle] || [0.5];
  return v.length >= 12 ? quantile(v, 0.05 + 0.9 * p) : v[0] + (v[v.length - 1] - v[0]) * cl(p, 0, 1);
}
// Chaque réglage prend son rang à part : un tronc très court peut tomber sous de très longues pattes, ce qu'aucune bête
// d'Orvane n'a. Le plafond d'un réglage, pour un corps de cette longueur : le plus grand que porte une lignée d'Orvane de
// longueur voisine (à 0,1 près). Sans assez de voisines (moins de 3), pas de plafond.
function plafond(forme, cle, long) {
  const v = (LIGNEES[forme] || []).filter(c => Number.isFinite(c[cle]) && Math.abs(c.long - long) <= 0.1).map(c => c[cle]);
  return v.length >= 3 ? Math.max(...v) : 1;
}

// ce que le tireur mesure d'une créature, en épaisseurs de tronc, et la forme de Lisière qui la dessine
function mesurer(f, q, robe) {
  const pattes = f.membres.filter(m => m.type === 'patte'), portent = pattes.filter(m => m.appui), aile = f.membres.find(m => m.type === 'aile');
  const nageoires = f.membres.filter(m => m.type === 'nageoire'), bec = /^bec/.test(robe.tete.bouche || '');
  const paires = portent.length || pattes.length;
  // (sans pattes ni nageoires : un serpent, ailé s'il vole ; sur deux pattes : un oiseau s'il a un bec et des ailes de plumes)
  let forme = 'quadrupede';
  if (!paires && !nageoires.length) forme = 'serpent';
  else if (paires === 1) forme = aile && aile.voilure !== 'membrane' && bec ? 'oiseau' : 'bipede';
  const th = Math.max(q.d, 1e-6), or = robe.tete.oreille;
  const jambe = m => (m.os.haut + m.os.milieu + m.os.bas) * ({ dressee: 1, semi: 0.85, etalee: 0.55 }[m.posture] || 0.9);
  return { forme, paires, aile, nageoires, bec,
    long: (forme === 'serpent' ? q.L : q.tronc) / th, haut: Math.max(0, ...(portent.length ? portent : pattes).map(jambe)) / th, cou: q.cou / th, queue: q.queue / th,
    tete: 2 * q.rTete / th, oreilles: or ? (OREILLES[or.forme] || 1) * or.taille : null };
}

// l'histoire d'un monde du tireur : ses niches (celles d'un monde des trois corps, ou des niches libres), ses lignées
function histoireDe(g) {
  let niches, source = 'monde';
  try { niches = T.nichesDuMonde(TC.creer(g)); } catch (e) { niches = T.nichesLibres(g); source = 'libre'; }
  return { h: T.histoire(g, niches), source };
}
// une lignée vit au pas p si elle est née et pas encore éteinte
const vit = (l, p) => l.naissance <= p && (l.fin == null || l.fin > p);
// une lignée à un pas de son histoire : son corps de ce moment-là (la dernière étape que l'histoire a notée), sa robe (ses
// gènes de robe, hérités de sa lignée mère, exprimés dans sa niche sous le climat du moment), sa silhouette, ses mesures
function creature(h, l, p) {
  const c = T.corpsA(h, l.id, p), f = c.fiche, souche = h.souches[l.souche], niche = h.niches[l.niche];
  const robe = T.apparence({ fiche: f, niche, souche, genes: T.genesLignee(h, l.id), kit: T.kitRobe(h.graine, souche), mode: c.etape.mode },
    Number.isFinite(niche.T) ? { T: niche.T + (h.climat[Math.min(p, h.fin)] || 0) } : {});
  const q = T.silhouette(f).parties;
  return { f, robe, q, m: mesurer(f, q, robe), niche, mode: c.etape.mode };
}

// les époques qu'on garde : en millions d'années avant aujourd'hui, la plus ancienne d'abord ; aujourd'hui y est toujours
const EPOQUES = [...new Set(arg('--epoques', '54,36,18,0').split(',').map(Number).filter(x => Number.isFinite(x) && x >= 0).map(Math.round).concat(0))].sort((a, b) => b - a);

// la population du tireur : les mesures de ses lignées sur beaucoup de mondes (--reference), à cinq moments de leur histoire,
// forme par forme. C'est dans cette population qu'on lit le rang d'une créature : un ancêtre et sa descendante, mesurés dans
// la même population, gardent donc entre eux ce que l'histoire a changé.
const REFERENCE = Math.max(20, +arg('--reference', 100) || 100), MOMENTS = [0.1, 0.25, 0.5, 0.75, 1], POP = {};
for (let g = 1; g <= REFERENCE; g++) {
  const { h } = histoireDe(g);
  for (const x of MOMENTS) { const p = Math.round(x * h.fin); for (const l of h.lignees) if (vit(l, p)) {
    const { m } = creature(h, l, p), o = POP[m.forme] = POP[m.forme] || {};
    for (const k of CLES) if (Number.isFinite(m[k])) (o[k] = o[k] || []).push(m[k]);
  } }
}
const rangDe = (m, cle) => rang((POP[m.forme] || {})[cle] || [], m[cle]);

function corpsDe(id, f, q, robe, m, M, regime, loc) {
  const { forme, paires, aile, nageoires, bec } = m, plumes = robe.tegument === 'plumes';
  const A = cle => u01(canon(forme, cle, rangDe(m, cle)));
  const c = { forme, pattes: forme === 'serpent' ? 0 : forme === 'quadrupede' ? 4 : 2, long: A('long'), haut: forme === 'serpent' ? 0 : A('haut'), cou: A('cou'), queue: A('queue'), tete: A('tete') };
  if (forme === 'quadrupede') {
    // (trois paires de pattes ne tiennent pas sous un tronc trop court ; une bête qui porte des bras devant, comme un
    // centaure, a le poitrail haut : Lisière ne dessine pas ses bras)
    if (paires >= 3) { c.paires = 3; c.long = Math.max(c.long, 0.55); }
    c.haut = Math.min(c.haut, n(plafond(forme, 'haut', c.long))); c.cou = Math.min(c.cou, n(plafond(forme, 'cou', c.long)));
    c.posture = q.dresse ? 0.4 : 0;
  } else if (forme === 'bipede') {
    // Un bipède de Lisière se tient debout quand sa queue est courte, ou qu'il se dresse et que sa queue n'est pas longue.
    // Seul celui que le tireur a tiré debout (port vertical) le reste ; celui qu'il a tiré à l'horizontale garde le dos
    // couché et la queue en balancier ; entre les deux (port oblique), c'est sa queue qui décide.
    const debout = q.port === 'vertical' || q.dresse;
    c.posture = debout || q.port === 'oblique' ? 1 : 0.7;
    c.queue = debout ? Math.min(c.queue, 0.44) : q.port === 'oblique' ? c.queue : Math.max(c.queue, 0.3);
  } else if (forme === 'oiseau') c.posture = q.dresse || q.port !== 'horizontal' ? 1 : 0.8;
  // le museau : le tireur n'en dit que la bouche (un bec, un museau) ; sa longueur est tirée de la bête, dans celles d'Orvane
  c.museau = u01(canon(forme, 'museau', 0.1 + 0.8 * hasard(id, 'museau')) * (bec ? 0.8 : 1));
  // les oreilles : seules les bêtes à poils en ont, chez le tireur ; leur taille prend son rang dans les oreilles d'Orvane
  c.oreilles = m.oreilles == null ? 0 : u01(canon('quadrupede', 'oreilles', rang(Object.values(POP).flatMap(o => o.oreilles || []), m.oreilles)));
  // --- ses organes ---
  const og = [], orn = t => robe.ornements.find(x => x.type === t), taille = (x, k = 1) => u01((x.taille ?? 1) * k, 0.15, 1);
  const pose = (type, x, plus = {}) => og.push({ type, taille: taille(x, plus.k || 0.6), ...(plus.place ? { place: plus.place } : {}), ...(plus.forme ? { forme: plus.forme } : {}), ...(plus.nombre ? { nombre: plus.nombre } : {}) });
  if (aile) og.push({ type: 'ailes', taille: u01(0.35 + 0.25 * (aile.envergure || 2 * q.L) / Math.max(q.L, 1e-6) / 2, 0.3, 1), forme: aile.voilure === 'membrane' ? 'membranes' : 'plumes' });
  if (nageoires.length) og.push({ type: 'nageoires', taille: 0.6, place: 'flancs', forme: 'courtes' });
  if (bec && forme !== 'oiseau') og.push({ type: 'bec', taille: 0.5, forme: robe.tete.bouche === 'bec crochu' ? 'crochu' : 'droit' });
  let x;
  if ((x = orn('cornes'))) pose('cornes', x, { forme: x.forme === 'droites' ? 'droites' : 'recourbees', nombre: 2 });
  if ((x = orn('bois'))) pose('cornes', x, { forme: 'ramifiees', nombre: 2, k: 0.8 });
  if ((x = orn('nasale'))) pose('cornes', x, { forme: 'droites', nombre: 1 });
  if ((x = orn('defenses'))) pose('defenses', x);
  if ((x = orn('collerette'))) pose('collerette', x, { forme: plumes ? 'frangee' : 'lisse' });
  // (une huppe : des plumes couchées vers l'arrière ; un casque : une bosse d'os lisse, comme celle du casoar)
  if ((x = orn('huppe'))) pose('crete', x, { place: 'tete', forme: 'huppe' });
  else if ((x = orn('casque'))) pose('crete', x, { place: 'tete', forme: 'casque', k: 0.7 });
  if ((x = orn('aigrettes'))) pose('antennes', x, { forme: 'plumeuses' });
  // (une crinière est du poil, sur la nuque et le garrot : dressée en brosse, ou tombante ; une crête, une rangée d'écailles)
  if ((x = orn('criniere'))) pose('criniere', x, { place: 'cou', forme: x.forme === 'tombante' ? 'tombante' : 'dressee', k: 0.7 });
  if ((x = orn('crete'))) pose('crete', x, { place: 'dos', forme: 'ecailleuse', k: 0.5 });
  else if ((x = orn('voile'))) pose('crete', x, { place: 'dos', forme: 'lisse', k: 0.8 });
  if ((x = orn('aileron'))) pose('nageoires', x, { place: 'dos', forme: 'voiles' });
  if ((x = orn('plaques'))) pose('plaques', x, { forme: 'triangles' });
  if ((x = orn('piquants'))) pose('epines', x, { place: 'dos', forme: 'piquants', nombre: 14 });
  if ((x = orn('cuirasse'))) pose('carapace', x, { forme: 'segmentee', k: 0.7 });
  const qt = robe.queue.type;
  // (un éventail se porte dressé : sur un quadrupède, Lisière dresse la queue quand elle est courte)
  if (qt === 'eventail') { og.push({ type: 'panache', taille: robe.queue.traine ? 0.9 : 0.55, forme: 'roue' }); if (forme === 'quadrupede') c.queue = Math.min(c.queue, 0.26); }
  else if (qt === 'panache' || qt === 'touffe') og.push({ type: 'panache', taille: qt === 'panache' ? 0.6 : 0.35, forme: 'touffe' });
  else if (qt === 'plumet') og.push({ type: 'panache', taille: 0.6, forme: 'plumet' });
  else if (qt === 'massue' || qt === 'pointes') og.push({ type: 'massue', taille: 0.5, forme: qt === 'pointes' ? 'cloutee' : 'ronde' });
  c.organes = og;
  // --- sa robe ---
  const motif = MOTIFS[robe.motif.type] || 'uni';
  c.motif = motif === 'uni' && robe.marques.some(mq => mq.type === 'masque') ? 'masque' : motif;
  c.tegument = robe.tegument;
  // (la texture de ce tégument, que le tireur tire du climat et du corps : un poil ras, long, laineux, dur ; des plumes lisses,
  // en duvet, en crin ; des écailles fines, carénées, en plaques ; une peau lisse, humide, plissée)
  if (robe.couvert && robe.couvert.type) c.pelage = robe.couvert.type;
  const c0 = robe.couleurs;
  // (« accent » : la couleur vive du tireur, quand il en a tiré une ; elle teinte les crêtes, les éventails, les collerettes)
  c.couleurs = { robe: rvb(c0.flanc), sombre: rvb(c0.dos), ventre: rvb(c0.ventre), oeil: rvb(c0.iris), ...(robe.vif && c0.accent ? { accent: rvb(c0.accent) } : {}) };
  // ses traits, comme ceux d'un phénotype d'Orvane (le dessin les lit)
  const traits = [];
  if ((robe.tete.crocs || 0) >= 2) traits.push('crocs-allonges');
  if ((robe.tete.moustaches || 0) >= 0.5) traits.push('vibrisses');
  if (loc.includes('grimpe') && q.queue > 1.2 * q.tronc) traits.push('queue-prehensile');
  return { corps: c, traits };
}

// --- les mondes, époque par époque ---
// (une bête de Lisière : une lignée du tireur, à un pas de son histoire)
const SOL = ['marche', 'course', 'saut', 'fouissage', 'grimpe', 'reptation'];
const idDe = (g, l) => `tireur-${g}-l${l}`, kg = M => M >= 10 ? Math.round(M) + ' kg' : M >= 1 ? M.toFixed(1) + ' kg' : Math.round(1000 * M) + ' g';
// --- le comportement d'une lignée : tiré par le réseau de comportement de Stan (Fourretout, trois-corps/reseau-comportement.js) ---
// Pour un corps dans sa niche (sa masse, son régime, le climat, si elle vole, grimpe ou nage), le réseau donne des
// probabilités : à quelles heures elle sort, sa vie sociale, où elle se réfugie, comment elle se nourrit, si elle tient un
// territoire, ce qu'elle fait acculée, de combien de mètres elle laisse approcher. On en tire UN profil par lignée. Le tirage
// ne dépend que du monde et de la lignée (cle) : d'une époque à l'autre, une lignée ne change de comportement que là où son
// corps a changé ses probabilités. --sans-comportement : l'export d'avant (les heures et le groupe de la robe du tireur).
const SANS_COMPORTEMENT = process.argv.includes('--sans-comportement');
const HEURES = { 'nuit': 'nocturne', 'nuit et crépuscule': 'nocturne', 'crépuscule': 'crepusculaire', 'toute heure': 'crepusculaire', 'jour et crépuscule': 'diurne', 'jour': 'diurne' };
// (ce que le corps ne permet pas, le réseau ne le sait pas toujours : monter à l'arbre, il faut grimper ou être léger ; un
// terrier, il faut y entrer. La réponse permise la plus probable prend alors la place de celle qui a été tirée)
const PERMIS = { arbre: (f, M) => (f.locomotion || []).includes('grimpe') || M <= 8, terrier: (f, M) => (f.locomotion || []).includes('fouit') || M <= 60 };
function profilDe(g, l, f, robe, mode) {
  if (SANS_COMPORTEMENT || typeof TC.profilComportement !== 'function') return null;
  const loc = f.locomotion || [], M = f.masse_kg;
  const e = { M, regime: f.regime, milieu: robe.cadre.milieu, T: robe.cadre.T, P: robe.cadre.P, mode,
    vole: loc[0] === 'vol' || loc[0] === 'plane', arboricole: loc.includes('grimpe'), aquatique: loc[0] === 'nage', cle: 1 };
  const pr = TC.profilComportement(e, g * 1009 + l.id);
  let refuge = pr.refuge, corrige = null;
  if (PERMIS[refuge] && !PERMIS[refuge](f, M)) {
    const d = TC.reseauComportement(e).refuge.p;
    const autres = Object.keys(d).filter(k => d[k] > 0 && !(PERMIS[k] && !PERMIS[k](f, M)) && !(k === 'groupe' && pr.groupe < 3)).sort((x, y) => d[y] - d[x]);
    corrige = refuge; refuge = autres[0] || 'course';
  }
  return { heures: pr.heures, social: pr.social, groupe: pr.groupe, croise: pr.groupeFourchette, refuge, quete: pr.quete, territoire: pr.territoire, face: pr.face,
    hiberne: pr.hiberne, migre: pr.migre, cache: pr.cache, fuite_m: pr.fuite, ...(corrige ? { refuge_tire: corrige } : {}), ...(pr.horsDomaine ? { hors_domaine: true } : {}) };
}
// (ce que le jeu lit d'une vie sociale : à combien on la croise, et le mot du contrat d'Orvane)
const SOCIAL = { solitaire: ['solitaire', 'solitaire', 0.1], couple: ['couple', 'en couple', 0.35], famille: ['famille', 'en famille', 0.5], harde: ['troupeau', 'en harde', 0.8],
  meute: ['meute', 'en meute', 0.75], colonie: ['colonie', 'en colonie', 0.9] };

function taxonDe(h, l, p) {
  const g = h.graine, { f, robe, q, m, niche, mode } = creature(h, l, p);
  const M = f.masse_kg, regime = REGIME[f.regime] || 'herbivore', chasseur = regime === 'carnivore' || (regime === 'omnivore' && M >= 15);
  const pc = profilDe(g, l, f, robe, mode);
  const loc = [...new Set((f.locomotion || []).map(x => LOCO[x]).filter(Boolean))];
  // (au sol, une bête qui vole d'abord marche lentement ; les autres vont à la vitesse que le tireur leur calcule, en km/h)
  const kmh = T.vitesseCorps(f), vol = (f.locomotion || [])[0] === 'vol' || (f.locomotion || [])[0] === 'plane';
  const groupe = pc ? pc.groupe : robe.cadre.groupe || 2, id = idDe(g, l.id);
  const soc = pc ? SOCIAL[pc.social] : [groupe >= 5 ? 'troupeau' : groupe >= 2 ? 'famille' : 'solitaire', groupe >= 5 ? 'en troupeau' : groupe >= 2 ? 'en famille' : 'solitaire', cl(groupe / 10, 0.05, 0.9)];
  // (de combien de mètres elle laisse approcher, sur l'échelle du jeu : 3 m → 0,1 ; 300 m → 1. Le flair d'une proie y est
  // sa distance de fuite, scripts/bete.gd ; un chasseur garde le sien)
  const perception = chasseur ? 0.75 : pc ? cl(0.1 + 0.45 * Math.log10(pc.fuite_m / 3), 0.1, 1) : 0.5;
  // (combien il y en a : les petites bêtes sont nombreuses, les chasseurs rares)
  const effectif = Math.round(cl(3000 * Math.pow(M, -0.6), 12, 60000) / (chasseur ? 25 : 1)) || 1;
  const { corps, traits } = corpsDe(id, f, q, robe, m, M, regime, loc);
  // (ce que le tireur a tiré, pour mémoire : Lisière ne dessine que d'après le plan de corps ci-dessus. « ancetres » : de la
  // survivante jusqu'à la lignée mère, avec le pas où chacune s'est séparée de la précédente)
  corps.tireur = { graine: g, lignee: l.id, pas: p, il_y_a: h.fin - p, naissance: l.naissance, ...(l.parent == null ? {} : { parent: idDe(g, l.parent) }),
    ancetres: T.ascendance(h, l.id).slice(0, -1).map(a => ({ id: idDe(g, a.id), nom: h.lignees[a.id].nom, de: a.de, a: a.a })),
    mode, role: niche.role, regime: f.regime, signature: T.signature(f), plan: T.decrire(f), mythe: T.mythe(f), robe: robe.texte,
    os: f.membres.map(x => ({ type: x.type, appui: !!x.appui, ...(x.os ? { haut: n(x.os.haut), milieu: n(x.os.milieu), bas: n(x.os.bas) } : {}), ...(x.envergure ? { envergure: n(x.envergure) } : {}) })),
    mesures: { tronc: n(q.tronc), epaisseur: n(q.d), tete: n(q.tete), cou: n(q.cou), queue: n(q.queue) },
    rangs: Object.fromEntries(['long', 'haut', 'cou', 'queue', 'tete'].map(k => [k, +rangDe(m, k).toFixed(2)])) };
  const dit = pc ? `\n${' '.repeat(18)}${pc.heures}, ${pc.social}${pc.groupe > 1 ? ` (${pc.groupe})` : ''} ; refuge : ${pc.refuge}${pc.refuge_tire ? ` (tiré : ${pc.refuge_tire})` : ''} ; quête : ${pc.quete} ; acculée : ${pc.face} ; ${pc.territoire} ; fuit à ${pc.fuite_m} m` +
    `${pc.hiberne ? ' ; hiberne' : ''}${pc.cache ? ' ; fait des réserves' : ''}${pc.migre ? ' ; migre' : ''}` : '';
  return { climat: { T: robe.cadre.T, P: robe.cadre.P }, ligne: `  ${id.padEnd(15)} ${(f.nom || '').split(' ')[0].padEnd(11)} ${niche.role.padEnd(19)} ${mode.padEnd(10)} ${kg(M).padStart(8)}  ${T.decrire(f)} ; ${robe.texte}${dit}`,
    taxon: {
      id, nom: f.nom || l.nom || id, eteint: null, statut: 'stable',
      plan: {
        famille: 'animale', regime, masse_kg: n(M), taille_m: n(f.corps.longueur), locomotion: loc, sociabilite: n(soc[2]),
        temperament: n(chasseur ? 0.5 : cl(0.2 + 0.08 * Math.log10(Math.max(M, 0.01)), 0.08, 0.5)), activite: (pc ? HEURES[pc.heures] : ACTIVITE[robe.cadre.act]) || 'diurne',
        vitesse_rel: n(vol ? 3.5 : cl(2.5 + kmh / 9, 2.5, 9)), perception: n(perception), diete: { [DIETE[f.regime] || 'tout']: 1 },
        ...(pc ? { comportement: pc } : {}),
        corps,
      },
      populations: [{ biome: LIEU, effectif, groupe: { forme: soc[0], nom: soc[1],
        sociabilite: n(soc[2]), taille: pc ? { min: pc.croise[0], typ: pc.groupe, max: pc.croise[1] } : { min: 1, typ: Math.max(1, Math.round(groupe)), max: Math.max(1, Math.round(1.6 * groupe)) } } }],
      phenotypes: [{ id: 'base', traits, frequence_par_biome: { [LIEU]: 1 } }],
    } };
}
// ce que Lisière joue d'une liste de bêtes (scripts/donnees.gd, faune) : au sol, 200 g au moins ; un lieu se joue s'il a une
// proie et un chasseur qui sort la nuit (à défaut, un chasseur d'un kilo au moins)
function jouees(taxons) {
  const j = taxons.filter(t => t.plan.masse_kg >= 0.2 && t.plan.locomotion.some(x => SOL.includes(x)));
  const ch = j.filter(t => t.plan.regime === 'carnivore' || (t.plan.regime === 'omnivore' && t.plan.masse_kg >= 15));
  const nuit = ch.filter(t => t.plan.activite !== 'diurne'), sortent = nuit.length ? nuit : ch.filter(t => t.plan.masse_kg >= 1);
  return { jouees: j.length, chasseurs: ch.length, proies: j.length - ch.length, se_joue: j.length > ch.length && sortent.length > 0 };
}
const NOMS = a => a === 0 ? 'aujourd\'hui' : `il y a ${a} million${a > 1 ? 's' : ''} d'années`;
const histoires = GRAINES.map(g => { const x = histoireDe(g); console.log(`graine ${g} : ${x.h.lignees.length} lignées en ${x.h.fin} pas, ${x.h.vivantes.length} vivantes aujourd'hui` +
  `${x.h.crises.length ? `, ${x.h.crises.length > 1 ? 'des crises' : 'une crise'} il y a ${x.h.crises.map(c => x.h.fin - c).join(' et ')} millions d'années` : ''} (${x.source === 'monde' ? 'un monde des trois corps' : 'des niches libres'})`); return x.h; });
const epoques = [], climats = [];
for (const a of EPOQUES) {
  const liste = [], lignes = [];
  for (const h of histoires) {
    const p = h.fin - a;
    if (p < 0) continue;
    for (const l of h.lignees) if (vit(l, p)) { const x = taxonDe(h, l, p); liste.push(x.taxon); lignes.push(x.ligne); if (a === 0) climats.push(x.climat); }
  }
  const j = jouees(liste);
  if (!j.se_joue) { console.log(`${NOMS(a)} : ${liste.length} créatures, mais rien à y jouer (${j.proies} proies, ${j.chasseurs} chasseurs) — époque laissée de côté`); if (a !== 0) continue; }
  epoques.push({ il_y_a: a, nom: NOMS(a), taxons: liste, lignes, ...j });
}
const taxons = epoques[epoques.length - 1].taxons, resume = [];
for (const e of epoques) resume.push(`— ${e.nom} : ${e.taxons.length} créatures, ${e.jouees} que le jeu joue (au sol, 200 g au moins), ${e.chasseurs} chasseurs`, ...e.lignes);

// --- le décor : un lieu de Lisière, d'après le climat moyen des niches (ou --decor) ---
const Tm = climats.reduce((a, c) => a + c.T, 0) / climats.length, Pm = climats.reduce((a, c) => a + c.P, 0) / climats.length;
const DECOR = arg('--decor', Tm < -2 ? 'banquise' : Tm < 4 ? 'taiga' : Pm < 350 ? 'desert' : Pm > 1100 ? 'foret' : Tm < 9 ? 'lande' : 'prairie');
const indexJeu = lire('index.json'), morceau = lire(`biomes/${DECOR}.json`), herbier = lire(`herbier/${DECOR}.json`);
const biome = { ...morceau.biome, id: LIEU, nom: 'Le monde test du tireur', milieu: 'terrestre', voisins: [], decor: DECOR };
let commit = ''; try { commit = execFileSync('git', ['-C', FOURRETOUT, 'rev-parse', '--short', 'HEAD'], { encoding: 'utf8' }).trim(); } catch (e) { /* pas un dépôt git : tant pis */ }
const monde = {
  tireur: { graines: GRAINES, epoques: epoques.map(e => e.il_y_a), decor: DECOR, climat: { T: n(Tm), P: Math.round(Pm) }, fourretout: commit, le: new Date().toISOString().slice(0, 10) },
  index: {
    orvane: indexJeu.orvane, monde: { ...indexJeu.monde, nom: 'Le monde test du tireur' }, cycle: indexJeu.cycle, biomes: [biome], catalogue: {}, evenements: [],
    taxons: taxons.map(t => ({ id: t.id, nom: t.nom, famille: 'animale', regime: t.plan.regime, masse_kg: t.plan.masse_kg, statut: 'stable', effectif: t.populations[0].effectif, biomes: [LIEU] })),
  },
  lieu: { orvane: indexJeu.orvane, monde: morceau.monde, cycle: morceau.cycle, biome, taxons },
  // les époques d'avant, la plus ancienne d'abord : les mêmes lignées (mêmes identifiants), avec leur corps de ce moment-là.
  // Aujourd'hui, c'est lieu.taxons : il n'est pas répété ici.
  epoques: epoques.map(e => ({ il_y_a: e.il_y_a, nom: e.nom, jouees: e.jouees, chasseurs: e.chasseurs, ...(e.il_y_a ? { taxons: e.taxons } : {}) })),
  herbier: { ...herbier, biome: LIEU },
};
fs.writeFileSync(SORTIE, JSON.stringify(monde));
console.log(resume.join('\n'));
// d'une époque à l'autre : qui était déjà là, qui est né, qui s'est éteint
for (let i = 1; i < epoques.length; i++) {
  const avant = new Set(epoques[i - 1].taxons.map(t => t.id)), apres = new Set(epoques[i].taxons.map(t => t.id));
  console.log(`de « ${epoques[i - 1].nom} » à « ${epoques[i].nom} » : ${[...apres].filter(x => avant.has(x)).length} lignées continuent, ${[...apres].filter(x => !avant.has(x)).length} sont nées, ${[...avant].filter(x => !apres.has(x)).length} se sont éteintes`);
}
const dernier = epoques[epoques.length - 1];
console.log(`${path.relative(JEU, SORTIE)} : ${epoques.length} époques (${epoques.map(e => e.il_y_a).join(', ')} millions d'années) ; aujourd'hui, ${taxons.length} créatures, dont ${dernier.jouees} que le jeu joue, ${dernier.chasseurs} chasseurs ; ` +
  `le décor : ${DECOR} (${Tm.toFixed(1)} °C, ${Math.round(Pm)} mm) ; ${(fs.statSync(SORTIE).size / 1024).toFixed(0)} Ko`);
