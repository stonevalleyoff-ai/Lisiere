#!/usr/bin/env node
// Lisière — TOUS LES CERVEAUX DU MONDE TEST : chaque proie, à chaque époque, la plus ancienne d'abord
// (scripts/cerveau.gd, scripts/arene_cerveau.gd, outils/cerveau.js)
//
//   node outils/cerveaux.js <dossier de travail> [--paralleles 4] [--racine 60] [--heritiere 25] [--releve 300]
//                                                [--epreuves 200] [--seulement <clé>,<clé>…]
//                                                [--rejuger]
//
// Le jeu dit quelles sont les proies du monde test, époque par époque, et de qui chacune descend (arene-cerveau lister). Il y a
// 54 millions d'années, chaque lignée part de zéro : son cerveau imite d'abord la conduite de son profil (--releve épreuves
// relevées), puis l'arène le trie (--racine générations). Aux époques suivantes, une lignée part du cerveau qu'elle avait à
// l'époque d'avant ; une lignée née entre-temps, de celui de la lignée dont elle descend (la plus proche qui en a un) ; et
// l'arène le trie de nouveau, moins longtemps (--heritiere générations) : le cerveau suit la lignée, comme son corps. Une lignée
// dont aucun ancêtre n'a de cerveau (il chassait, ou n'était pas dans le lieu) repart de l'imitation.
// Si, sur d'autres épreuves (--epreuves), le cerveau de départ fait mieux que l'évolué, c'est lui qu'on garde.
// Chaque cerveau est ensuite comparé (--epreuves épreuves jamais vues) au profil seul et à son cerveau de départ ; le résultat
// est rangé avec lui (« arene »), et « joue » dit s'il fait mieux que le profil sans y perdre en prudence (joueVraiment) : sinon,
// le jeu laisse le profil conduire cette lignée (scripts/cerveau.gd, pour).
// Plusieurs jeux à la fois (--paralleles), sur les lignées d'une même époque. Le travail (relevés, points d'évolution,
// comparaisons, journaux) va dans le dossier de travail ; on peut arrêter et relancer : une lignée faite est passée, une
// évolution reprend à sa dernière génération.
'use strict';
const fs = require('fs');
const path = require('path');
const { spawn } = require('child_process');
const C = require('./cerveau.js');

const JEU = path.join(__dirname, '..');
const CIBLE = path.join(JEU, 'donnees', 'cerveaux.json');
const GODOT = path.join(JEU, 'outils', 'godot.sh');

const argv = process.argv.slice(2);
if (!argv.length || argv[0].startsWith('--')) {
  console.log('node outils/cerveaux.js <dossier de travail> [--paralleles 4] [--racine 60] [--heritiere 25] [--releve 300] [--epreuves 200] [--seulement <clé>,…] [--rejuger]');
  process.exit(1);
}
const TRAVAIL = path.resolve(argv[0]);
const opt = (nom, def) => { const i = argv.indexOf('--' + nom); return i >= 0 && i + 1 < argv.length ? argv[i + 1] : def; };
const PARALLELES = parseInt(opt('paralleles', '4'), 10);
const G_RACINE = parseInt(opt('racine', '60'), 10);
const G_HERITIERE = parseInt(opt('heritiere', '25'), 10);
const N_RELEVE = parseInt(opt('releve', '300'), 10);
const N_EPREUVES = parseInt(opt('epreuves', '200'), 10);
const SEULEMENT = opt('seulement', '') ? new Set(opt('seulement', '').split(',')) : null;
// (--rejuger : ne rien entraîner ; relire les comparaisons du dossier de travail et redécider, pour chaque lignée, si son cerveau joue)
const REJUGER = argv.includes('--rejuger');
fs.mkdirSync(TRAVAIL, { recursive: true });

const fichier = (quoi, cle) => path.join(TRAVAIL, `${quoi}-${cle.replace('@', '_')}.json`);
const journal = (cle) => path.join(TRAVAIL, `${cle.replace('@', '_')}.log`);
const lire = (f) => JSON.parse(fs.readFileSync(f, 'utf8'));
const cerveaux = () => (fs.existsSync(CIBLE) ? lire(CIBLE) : { lignees: {} });
const heure = () => new Date().toISOString().slice(11, 19);

// un jeu, sans écran : l'arène du cerveau (scripts/essai.gd, _l_arene_du_cerveau) ; sa sortie va au journal
const DELAI_MIN = 45;

function godot(args, log) {
  return new Promise((ok) => {
    const out = fs.openSync(log, 'a');
    fs.writeSync(out, `\n$ arene-cerveau ${args.join(' ')}\n`);
    const p = spawn(GODOT, ['--headless', '--path', JEU, '--', '--essai', '--seulement', 'arene-cerveau', ...args.map(String)], { stdio: ['ignore', out, out] });
    // (un script qui ne se compile pas laisse le jeu ouvert, sans rien faire : passé ce délai, on l'arrête et l'étape est ratée)
    const garde = setTimeout(() => { fs.writeSync(out, `\n(arrêté après ${DELAI_MIN} minutes)\n`); p.kill('SIGKILL'); }, DELAI_MIN * 60000);
    p.on('close', (code) => { clearTimeout(garde); fs.closeSync(out); ok(code === null ? 1 : code); });
  });
}

function node(args, log) {
  return new Promise((ok) => {
    const out = fs.openSync(log, 'a');
    const p = spawn(process.execPath, args.map(String), { stdio: ['ignore', out, out] });
    p.on('close', (code) => { fs.closeSync(out); ok(code); });
  });
}

// (une retouche de donnees/cerveaux.json : lue, changée, écrite à côté puis renommée — d'un seul tenant, entre deux jeux qui le lisent)
function retoucher(f) {
  const c = cerveaux();
  f(c);
  fs.writeFileSync(CIBLE + '.tmp', JSON.stringify(c, null, 1) + '\n');
  fs.renameSync(CIBLE + '.tmp', CIBLE);
}

// d'où part le cerveau d'une lignée : le sien à l'époque d'avant, sinon celui de son plus proche ancêtre qui en a un (null : de zéro)
// (le refuge de chaque lignée à chaque époque, d'après la liste des proies : un cerveau hérité d'un autre refuge — une bête de
// couvert dont la descendante s'envole — sait mal la conduire, et 25 générations ne suffisent pas à le reprendre ; elle repart
// alors de l'imitation de son propre profil)
const REFUGES = new Map();

function depart(x, epoques) {
  const avant = epoques.filter((a) => a > x.il_y_a).sort((a, b) => a - b);
  const L = cerveaux().lignees || {};
  for (const id of [x.id, ...x.ancetres.slice().reverse()]) {
    for (const a of avant) {
      const k = `${id}@${a}`;
      // (et seulement d'un cerveau qui joue : un cerveau écarté — il ignorait le danger — ne se reprend pas en 25 générations)
      if (L[k] && L[k].evolue && L[k].evolue.joue === true && (!REFUGES.has(k) || REFUGES.get(k) === x.refuge)) return k;
    }
  }
  return null;
}

// la note moyenne et la part des vivantes, d'après une comparaison (la veilleuse qui charge, jamais vue, à part)
function bilan(res) {
  let n = 0, note = 0, viv = 0, na = 0, al = 0;
  const parScenario = {};
  for (const [s, x] of Object.entries(res.veilleuses)) {
    if (s === 'charge') continue;
    n += x.n; note += x.note; viv += x.vivantes;
    // (les épreuves où la veilleuse vient frapper : y survit-elle, et y réagit-elle ?)
    if (s === 'approche' || s === 'poursuite') {
      na += x.n; al += (x.alertes || []).length;
      parScenario[s] = +(x.vivantes / x.n).toFixed(3);
    }
  }
  const ch = res.veilleuses.charge;
  // (la veilleuse qui lui court dessus dès le départ : jamais montrée pendant l'évolution, mais un cerveau qui y meurt plus
  // que son profil n'est pas gardé — il a appris à laisser approcher, et foncer sur une bête est un geste ordinaire du jeu)
  if (ch) parScenario.charge = +(ch.vivantes / ch.n).toFixed(3);
  return { note: +(note / n).toFixed(2), vivantes: +(viv / n).toFixed(3), alertes: na ? +(al / na).toFixed(3) : null,
    vivantes_attaque: parScenario, charge: ch ? +(ch.note / ch.n).toFixed(2) : null };
}

// (le cerveau évolué ne conduit la lignée que s'il fait mieux que son profil sans y perdre en prudence :
//  - pas plus de 3 points de survivantes en moins en tout, ni plus de 5 sur l'une des trois attaques (approche, poursuite, et
//    la charge, que l'évolution ne voit jamais) ;
//  - il réagit (fuit, gagne son refuge) dans au moins la moitié des attaques.
// La note seule peut récompenser une bête qui ignore le danger. Réagir moins n'est pas imprudent là où rien ne la sauve
// — une bête de couvert poursuivie meurt de toute façon —, d'où une part fixe et non celle de son profil.)
const PERTE_SURVIE = 0.03, PERTE_SURVIE_ATTAQUE = 0.05, PART_ALERTES = 0.5;
function joueVraiment(ev, pr) {
  if (!(ev.note > pr.note) || ev.vivantes < pr.vivantes - PERTE_SURVIE) return false;
  for (const [s, v] of Object.entries(pr.vivantes_attaque || {})) if ((ev.vivantes_attaque || {})[s] < v - PERTE_SURVIE_ATTAQUE) return false;
  return ev.alertes === null || ev.alertes >= PART_ALERTES;
}

async function faire(x, epoques) {
  const cle = x.cle, log = journal(cle), t0 = Date.now();
  const source = depart(x, epoques);
  let departF, departNom;
  if (source === null) {
    departNom = 'imite';
    departF = fichier('imite', cle);
    if (!fs.existsSync(departF)) {
      const rel = fichier('releve', cle);
      if (!fs.existsSync(rel) && await godot(['relever', cle, N_RELEVE, rel], log) !== 0) throw new Error('relever');
      if (await node([path.join(__dirname, 'cerveau.js'), 'imiter', rel, departF], log) !== 0) throw new Error('imiter');
    }
    C.ranger(cle, 'imite', departF, CIBLE);
  } else {
    departNom = 'herite';
    departF = fichier('herite', cle);
    const s = cerveaux().lignees[source].evolue;
    fs.writeFileSync(departF, JSON.stringify({ n_in: s.n_in, n_h: s.n_h, n_out: s.n_out, poids: s.poids }));
    C.ranger(cle, 'herite', departF, CIBLE, { de: source });
  }
  const G = source === null ? G_RACINE : G_HERITIERE;
  const point = fichier('point', cle);
  const deja = fs.existsSync(point) ? lire(point).gen : 0;
  if (G - deja > 0 && await godot(['evoluer', cle, departF, point, G - deja], log) !== 0) throw new Error('evoluer');
  if (!fs.existsSync(point) || lire(point).gen < G) throw new Error('évolution inachevée');
  C.ranger(cle, 'evolue', point, CIBLE, { depart: departNom, de: source || cle });
  // (le départ ou l'évolué : on garde le meilleur, sur d'autres épreuves que celles qui jugent ensuite — l'évolution, brève et
  // bruitée, peut défaire ce qu'un cerveau hérité savait)
  const choixF = fichier('choix', cle);
  if (!fs.existsSync(choixF) && (await godot(['comparer', cle, N_EPREUVES, choixF, 1300000], log) !== 0 || !fs.existsSync(choixF))) throw new Error('choisir');
  const ch = lire(choixF).resultats;
  const chD = bilan(ch[departNom === 'imite' ? 'cerveau imité' : 'cerveau hérité']), chE = bilan(ch['cerveau évolué']);
  const garde = chD.note > chE.note ? 'depart' : 'evolue';
  if (garde === 'depart') C.ranger(cle, 'evolue', departF, CIBLE, { depart: departNom, de: source || cle, generations: 0 });
  retoucher((c) => { Object.assign(c.lignees[cle].evolue, { choix: { depart: chD.note, evolue: chE.note, garde } }); });
  const cmp = fichier('comparer', cle);
  if (await godot(['comparer', cle, N_EPREUVES, cmp], log) !== 0 || !fs.existsSync(cmp)) throw new Error('comparer');
  const r = lire(cmp).resultats;
  const pr = bilan(r['profil seul']), dp = bilan(r[departNom === 'imite' ? 'cerveau imité' : 'cerveau hérité']), ev = bilan(r['cerveau évolué']);
  const joue = joueVraiment(ev, pr);
  retoucher((c) => { Object.assign(c.lignees[cle].evolue, { arene: { epreuves: N_EPREUVES, profil: pr, depart: dp, evolue: ev }, joue }); });
  const min = ((Date.now() - t0) / 60000).toFixed(1);
  console.log(`${heure()}  ${cle.padEnd(18)} ${x.nom.padEnd(10)} ${x.refuge.padEnd(8)} ${source === null ? 'de zéro'.padEnd(24) : ('← ' + source).padEnd(24)}`
    + ` profil ${pr.note.toFixed(1).padStart(5)} · départ ${dp.note.toFixed(1).padStart(5)} · évolué ${ev.note.toFixed(1).padStart(5)} (vivantes ${Math.round(100 * pr.vivantes)} → ${Math.round(100 * ev.vivantes)} %)`
    + `${garde === 'depart' ? ' — l\'évolution n\'a pas aidé : le départ reste' : ''}${joue ? '' : ' — le profil reste'}  ${min} min`);
  return { cle, nom: x.nom, refuge: x.refuge, il_y_a: x.il_y_a, depart: source, profil: pr, depart_note: dp, evolue: ev, garde, joue, minutes: +min };
}

function rejuger(L) {
  let n = 0, oui = 0;
  retoucher((c) => {
    for (const x of L) {
      const e = (c.lignees[x.cle] || {}).evolue, cmp = fichier('comparer', x.cle);
      if (!e || !fs.existsSync(cmp)) continue;
      const r = lire(cmp).resultats;
      const pr = bilan(r['profil seul']), dp = bilan(r[e.depart === 'herite' ? 'cerveau hérité' : 'cerveau imité']), ev = bilan(r['cerveau évolué']);
      e.arene = { epreuves: N_EPREUVES, profil: pr, depart: dp, evolue: ev };
      e.joue = joueVraiment(ev, pr);
      n += 1; oui += e.joue ? 1 : 0;
      console.log(`${x.cle.padEnd(18)} ${x.nom.padEnd(10)} ${x.refuge.padEnd(8)} profil ${pr.note.toFixed(1).padStart(6)} · évolué ${ev.note.toFixed(1).padStart(6)}`
        + ` · survie ${Math.round(100 * pr.vivantes)} → ${Math.round(100 * ev.vivantes)} % · réagit ${Math.round(100 * (ev.alertes || 0))} % : ${e.joue ? 'joue' : 'le profil reste'}`);
    }
  });
  console.log(`${n} lignées rejugées, ${oui} cerveaux jouent`);
}

async function main() {
  const liste = path.join(TRAVAIL, 'proies.json');
  if (!fs.existsSync(liste) && await godot(['lister', liste], path.join(TRAVAIL, 'lister.log')) !== 0) throw new Error('lister');
  const L = lire(liste);
  for (const x of L) REFUGES.set(x.cle, x.refuge);
  if (REJUGER) return rejuger(L);
  const epoques = [...new Set(L.map((x) => x.il_y_a))].sort((a, b) => b - a);
  // (les cerveaux d'avant les époques — une clé sans « @ » — s'en vont)
  retoucher((c) => { c.lignees = c.lignees || {}; for (const k of Object.keys(c.lignees)) if (!k.includes('@')) delete c.lignees[k]; });
  console.log(`${heure()}  ${L.length} proies sur ${epoques.length} époques (${epoques.join(', ')} millions d'années) ; ${PARALLELES} à la fois ;`
    + ` ${G_RACINE} générations de zéro, ${G_HERITIERE} d'un cerveau hérité ; travail : ${TRAVAIL}`);
  const faites = [];
  const ratees = [];
  for (const a of epoques) {
    const fait = (x) => { const e = (cerveaux().lignees[x.cle] || {}).evolue; return e && e.arene && fs.existsSync(fichier('comparer', x.cle)); };
    const tache = L.filter((x) => x.il_y_a === a && (!SEULEMENT || SEULEMENT.has(x.cle)));
    for (const x of tache.filter(fait)) console.log(`${heure()}  ${x.cle} : déjà fait`);
    const file = tache.filter((x) => !fait(x));
    console.log(`${heure()}  — il y a ${a} millions d'années : ${file.length} lignées à faire`);
    await Promise.all(Array.from({ length: Math.min(PARALLELES, file.length) }, async () => {
      while (file.length) {
        const x = file.shift();
        try { faites.push(await faire(x, epoques)); } catch (e) { ratees.push(x.cle); console.log(`${heure()}  ✗ ${x.cle} : ${e.message} (journal : ${journal(x.cle)})`); }
      }
    }));
  }
  fs.writeFileSync(path.join(TRAVAIL, 'bilan.json'), JSON.stringify({ faites, ratees }, null, 1));
  const n = faites.length, mieux = faites.filter((f) => f.joue).length;
  const moy = (k) => (faites.reduce((s, f) => s + f[k].note, 0) / Math.max(1, n)).toFixed(1);
  console.log(`${heure()}  fini : ${n} cerveaux (${mieux} font mieux que le profil), ${ratees.length} ratés ; note moyenne : profil ${moy('profil')}, départ ${moy('depart_note')}, évolué ${moy('evolue')}`);
}

main().catch((e) => { console.error(e); process.exit(1); });
