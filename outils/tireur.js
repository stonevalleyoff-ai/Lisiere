#!/usr/bin/env node
// Lisière — le monde test du tireur (outils/tireur.js)
// Le tireur (dépôt Fourretout, dossier tireur/) tire des créatures imaginaires d'après des lois du réel : un plan de corps
// (des paires de membres : pattes, bras, ailes, nageoires), un squelette (la longueur de chaque os), une robe (la peau, ses
// couleurs, son dessin, ses ornements). Cet outil tire un ou plusieurs de ses mondes et en fait un lieu que Lisière sait jouer :
// donnees/tireur.json, qui porte tout ce qu'il faut (son index, ses bêtes au contrat d'Orvane, ses plantes). Rien d'Orvane
// n'est touché : ce lieu n'existe que dans le jeu, et une partie qu'on y joue n'envoie rien à Orvane.
//
//   node outils/tireur.js                         les trois mondes par défaut, dans donnees/tireur.json
//   node outils/tireur.js --graines 7             un seul monde du tireur
//   node outils/tireur.js --decor foret           le lieu de Lisière dont on prend les plantes, le sol et le temps (sinon : d'après le climat)
//   node outils/tireur.js --fourretout <dossier>  où est le dépôt Fourretout (sinon : à côté de celui-ci)
//
// Ce qu'une bête porte, dans plan.corps (scripts/bestiaire_tireur.gd la dessine) : forme « tireur », ses couleurs, et
// « tireur » : son squelette posé au repos, vu de côté (la ligne du corps du museau au bout de la queue avec son rayon, chaque
// membre avec ses articulations et ses largeurs, en mètres, x vers la tête, y vers le haut, le sol à y = 0), les os de chaque
// membre, et sa robe (tégument, couvert, couleurs, ombrage, motif, marques, tête, ornements, queue).
'use strict';
const fs = require('fs'), path = require('path'), { execFileSync } = require('child_process');
const JEU = path.resolve(__dirname, '..'), arg = (nom, defaut) => { const i = process.argv.indexOf(nom); return i >= 0 && process.argv[i + 1] ? process.argv[i + 1] : defaut; };
const FOURRETOUT = path.resolve(arg('--fourretout', path.join(JEU, '..', 'Fourretout')));
const GRAINES = arg('--graines', '95,22,59').split(',').map(Number).filter(Number.isFinite);
const SORTIE = path.resolve(JEU, arg('--sortie', 'donnees/tireur.json')), LIEU = 'tireur';
if (!fs.existsSync(path.join(FOURRETOUT, 'tireur/tireur.js'))) { console.error(`Le tireur ne se trouve pas dans ${FOURRETOUT} (--fourretout <dossier>).`); process.exit(1); }
const T = require(path.join(FOURRETOUT, 'tireur/tireur.js'));
require(path.join(FOURRETOUT, 'tireur/silhouette.js')); require(path.join(FOURRETOUT, 'tireur/apparence.js'));
const TC = T.TC, cl = (x, a, b) => x < a ? a : x > b ? b : x;
const lire = f => JSON.parse(fs.readFileSync(path.join(JEU, 'donnees', f), 'utf8'));
// (cinq chiffres : au dixième de millimètre pour une bête d'un mètre)
const n = x => +(+x).toPrecision(5), pt = p => [n(p[0]), n(p[1])], pts = l => l.map(pt), rvb = c => c ? c.map(x => Math.round(cl(x, 0, 255))) : null;

// --- ce que Lisière lit d'une lignée, traduit du tireur ---
const REGIME = { herbe: 'herbivore', feuilles: 'herbivore', graines: 'herbivore', fruits: 'herbivore', insectes: 'omnivore', omnivore: 'omnivore', viande: 'carnivore', poisson: 'carnivore' };
const DIETE = { herbe: 'herbe', feuilles: 'feuilles', graines: 'graines', fruits: 'fruits', insectes: 'insectes', viande: 'viande', poisson: 'poisson', omnivore: 'tout' };
const LOCO = { course: 'course', marche: 'marche', saut: 'saut', fouit: 'fouissage', grimpe: 'grimpe', rampe: 'reptation', vol: 'vol', plane: 'vol', nage: 'nage' };
const ACTIVITE = { jour: 'diurne', nuit: 'nocturne', 'crépuscule': 'crepusculaire' };
const ZONES = { tete: 0, cou: 1, tronc: 2, queue: 3 };

// la robe, sans ses longues explications (le tireur les garde : tireur/apparence.js, « raisons »)
function robeDe(r) {
  const couleurs = {}; for (const k of Object.keys(r.couleurs)) couleurs[k] = rvb(r.couleurs[k]);
  const t = r.tete, o = t.oeil;
  return {
    tegument: r.tegument, mode: r.mode, couvert: { ...r.couvert, longueur: n(r.couvert.longueur || 0), nu: n(r.couvert.nu || 0) }, couleurs,
    ombrage: { ventre: n(r.ombrage.ventre), limite: n(r.ombrage.limite), net: n(r.ombrage.net) },
    motif: { type: r.motif.type, echelle: n(r.motif.echelle), contraste: n(r.motif.contraste), inverse: !!r.motif.inverse, grain: r.motif.grain },
    marques: r.marques, tete: { bouche: t.bouche, truffe: !!t.truffe, tympan: !!t.tympan, crocs: t.crocs, moustaches: n(t.moustaches),
      oreille: t.oreille ? { forme: t.oreille.forme, taille: n(t.oreille.taille), bout: !!t.oreille.bout } : null,
      oeil: { taille: n(o.taille), pupille: o.pupille, place: o.place } },
    ornements: r.ornements.map(x => ({ type: x.type, taille: n(x.taille ?? 1), ...(x.forme ? { forme: x.forme } : {}), ...(x.vif ? { vif: true } : {}) })),
    queue: { type: r.queue.type, ...(r.queue.traine ? { traine: true } : {}), ...(r.queue.ocelles ? { ocelles: true } : {}) },
    alarme: !!r.alarme, vif: !!r.vif, fond: r.fond, blanchit: !!r.blanchit, aile: r.aile, texte: r.texte,
  };
}

// le squelette posé : ce que tireur/silhouette.js calcule, sans rien dessiner
function squeletteDe(f) {
  const s = T.silhouette(f), q = s.parties, membres = [];
  for (const fo of s.formes) {
    if (!['patte', 'bras', 'nageoire', 'os-aile', 'aile'].includes(fo.genre)) continue;
    const m = { genre: fo.genre, loin: fo.couche === 'loin', membre: fo.membre, pts: pts(fo.points) };
    if (fo.largeurs) m.larg = fo.largeurs.map(n);
    if (fo.genre === 'patte') Object.assign(m, { appui: !!fo.appui, avant: !!fo.avant, pied: fo.pied || 'digitigrade', posture: f.membres[fo.membre].posture || 'dressee' });
    if (fo.genre === 'aile') {
      Object.assign(m, { voilure: fo.voilure || 'plumes', repliee: !!fo.repliee, os: pts(fo.os || []), flanc: pt(fo.flanc) });
      if (fo.bouts) m.bouts = pts(fo.bouts);
      if (fo.pointe) Object.assign(m, { pointe: pt(fo.pointe), fuite: pt(fo.fuite), corde: n(fo.corde) });
    }
    membres.push(m);
  }
  return {
    boite: s.boite.map(n), milieu: s.milieu, L: n(q.L), d: n(q.d),
    ligne: q.ligne.map(o => [n(o.p[0]), n(o.p[1]), n(o.r), ZONES[o.z]]),
    reperes: { P: pt(q.P), S: pt(q.S), C0: pt(q.C0), museau: pt(q.museau), rTete: n(q.rTete), rCou: n(q.rCou), angTete: n(q.angTete), ang: n(q.ang),
      tete: n(q.tete), cou: n(q.cou), tronc: n(q.tronc), queue: n(q.queue), port: q.port, dresse: !!q.dresse, rampe: !!q.rampe, nage: !!q.nage, vol: !!q.enVol },
    oeil: [n(s.oeil.p[0]), n(s.oeil.p[1]), n(s.oeil.r)],
    membres,
    // (les os de chaque paire, de l'avant vers l'arrière : ce que le tireur a tiré, avant toute pose)
    os: f.membres.map(m => ({ type: m.type, place: n(m.place), appui: !!m.appui, ...(m.posture ? { posture: m.posture } : {}), ...(m.pied ? { pied: m.pied } : {}),
      ...(m.voilure ? { voilure: m.voilure } : {}), ...(m.envergure ? { envergure: n(m.envergure) } : {}),
      ...(m.os ? { haut: n(m.os.haut), milieu: n(m.os.milieu), bas: n(m.os.bas), doigts: n(m.os.doigts || 0) } : {}) })),
  };
}

// --- les mondes ---
const taxons = [], resume = [], climats = [];
for (const g of GRAINES) {
  let niches, source = 'monde';
  try { niches = T.nichesDuMonde(TC.creer(g)); } catch (e) { niches = T.nichesLibres(g); source = 'libre'; }
  const w = T.monde(g, niches);
  w.creatures.forEach((c, i) => {
    const f = c.fiche, robe = T.apparence({ fiche: f, niche: c.niche, souche: c.souche, genes: T.genesRobe(g, i), kit: T.kitRobe(g, c.souche), mode: c.genome.mode });
    const M = f.masse_kg, regime = REGIME[f.regime] || 'herbivore', chasseur = regime === 'carnivore' || (regime === 'omnivore' && M >= 15);
    const loc = [...new Set((f.locomotion || []).map(l => LOCO[l]).filter(Boolean))];
    // (au sol, une bête qui vole d'abord marche lentement ; les autres vont à la vitesse que le tireur leur calcule, en km/h)
    const kmh = T.vitesseCorps(f), vol = (f.locomotion || [])[0] === 'vol' || (f.locomotion || [])[0] === 'plane';
    const groupe = robe.cadre.groupe || 2, id = `tireur-${g}-${i}`;
    // (combien il y en a : les petites bêtes sont nombreuses, les chasseurs rares)
    const effectif = Math.round(cl(3000 * Math.pow(M, -0.6), 12, 60000) / (chasseur ? 25 : 1)) || 1;
    climats.push({ T: robe.cadre.T, P: robe.cadre.P });
    const c0 = robe.couleurs;
    taxons.push({
      id, nom: f.nom || c.niche.nom || id, eteint: null, statut: 'stable',
      plan: {
        famille: 'animale', regime, masse_kg: n(M), taille_m: n(f.corps.longueur), locomotion: loc, sociabilite: n(cl(groupe / 10, 0.05, 0.9)),
        temperament: n(chasseur ? 0.5 : cl(0.2 + 0.08 * Math.log10(Math.max(M, 0.01)), 0.08, 0.5)), activite: ACTIVITE[robe.cadre.act] || 'diurne',
        vitesse_rel: n(vol ? 3.5 : cl(2.5 + kmh / 9, 2.5, 9)), perception: n(chasseur ? 0.75 : 0.5), diete: { [DIETE[f.regime] || 'tout']: 1 },
        corps: {
          forme: 'tireur', motif: robe.motif.type,
          // (les quatre couleurs que tout le bestiaire lit : scripts/bestiaire.gd, tons)
          couleurs: { robe: rvb(c0.flanc), sombre: rvb(c0.dos), ventre: rvb(c0.ventre), oeil: rvb(c0.iris) },
          tireur: { graine: g, rang: i, role: c.niche.role, regime: f.regime, signature: T.signature(f), plan: T.decrire(f), mythe: T.mythe(f), ...squeletteDe(f), robe: robeDe(robe) },
        },
      },
      populations: [{ biome: LIEU, effectif, groupe: { forme: groupe >= 5 ? 'troupeau' : groupe >= 2 ? 'famille' : 'solitaire', nom: groupe >= 5 ? 'en troupeau' : groupe >= 2 ? 'en famille' : 'solitaire',
        sociabilite: n(cl(groupe / 10, 0.05, 0.9)), taille: { min: 1, typ: Math.max(1, Math.round(groupe)), max: Math.max(1, Math.round(1.6 * groupe)) } } }],
      phenotypes: [{ id: 'base', traits: [], frequence_par_biome: { [LIEU]: 1 } }],
    });
    resume.push(`  ${id.padEnd(13)} ${(f.nom || '').split(' ')[0].padEnd(11)} ${c.niche.role.padEnd(19)} ${c.genome.mode.padEnd(10)} ${(M >= 10 ? Math.round(M) + ' kg' : M >= 1 ? M.toFixed(1) + ' kg' : Math.round(1000 * M) + ' g').padStart(8)}  ${T.decrire(f)} ; ${robe.texte}`);
  });
  console.log(`graine ${g} : ${w.creatures.length} créatures (${source === 'monde' ? 'un monde des trois corps' : 'des niches libres'})`);
}

// --- le décor : un lieu de Lisière, d'après le climat moyen des niches (ou --decor) ---
const Tm = climats.reduce((a, c) => a + c.T, 0) / climats.length, Pm = climats.reduce((a, c) => a + c.P, 0) / climats.length;
const DECOR = arg('--decor', Tm < -2 ? 'banquise' : Tm < 4 ? 'taiga' : Pm < 350 ? 'desert' : Pm > 1100 ? 'foret' : Tm < 9 ? 'lande' : 'prairie');
const indexJeu = lire('index.json'), morceau = lire(`biomes/${DECOR}.json`), herbier = lire(`herbier/${DECOR}.json`);
const biome = { ...morceau.biome, id: LIEU, nom: 'Le monde test du tireur', milieu: 'terrestre', voisins: [], decor: DECOR };
let commit = ''; try { commit = execFileSync('git', ['-C', FOURRETOUT, 'rev-parse', '--short', 'HEAD'], { encoding: 'utf8' }).trim(); } catch (e) { /* pas un dépôt git : tant pis */ }
const monde = {
  tireur: { graines: GRAINES, decor: DECOR, climat: { T: n(Tm), P: Math.round(Pm) }, fourretout: commit, le: new Date().toISOString().slice(0, 10) },
  index: {
    orvane: indexJeu.orvane, monde: { ...indexJeu.monde, nom: 'Le monde test du tireur' }, cycle: indexJeu.cycle, biomes: [biome], catalogue: {}, evenements: [],
    taxons: taxons.map(t => ({ id: t.id, nom: t.nom, famille: 'animale', regime: t.plan.regime, masse_kg: t.plan.masse_kg, statut: 'stable', effectif: t.populations[0].effectif, biomes: [LIEU] })),
  },
  lieu: { orvane: indexJeu.orvane, monde: morceau.monde, cycle: morceau.cycle, biome, taxons },
  herbier: { ...herbier, biome: LIEU },
};
fs.writeFileSync(SORTIE, JSON.stringify(monde));
console.log(resume.join('\n'));
const jouables = taxons.filter(t => t.plan.masse_kg >= 0.2 && t.plan.locomotion.some(l => ['marche', 'course', 'saut', 'fouissage', 'grimpe', 'reptation'].includes(l)));
console.log(`${path.relative(JEU, SORTIE)} : ${taxons.length} créatures, dont ${jouables.length} que le jeu joue (au sol, 200 g au moins), ${jouables.filter(t => t.plan.regime === 'carnivore' || (t.plan.regime === 'omnivore' && t.plan.masse_kg >= 15)).length} chasseurs ; ` +
  `le décor : ${DECOR} (${Tm.toFixed(1)} °C, ${Math.round(Pm)} mm) ; ${(fs.statSync(SORTIE).size / 1024).toFixed(0)} Ko`);
