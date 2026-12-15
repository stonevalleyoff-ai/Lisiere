#!/usr/bin/env node
// Lisière — LE CERVEAU COMMUN : l'essai rapide (CERVEAU-COMMUN.md)
// Un seul cerveau pour toutes les proies du monde test : ce qu'elle perçoit (les 20 entrées de scripts/cerveau.gd), plus la
// fiche de sa lignée (lue dans son plan, donnees/tireur.json). Il apprend à imiter ce que le jeu joue pour chaque lignée de
// quelques mondes, puis on le juge dans l'arène sur des mondes qu'il n'a jamais vus.
//
//   node outils/cerveau-commun.js relever <jeu> <dossier> [--epreuves 100] [--paralleles 4]
//       les proies du jeu <jeu> (une copie du jeu, avec ses donnees/tireur.json et donnees/cerveaux.json), époque par époque :
//       pour chacune, <epreuves> épreuves de l'arène conduites par ce que le jeu joue (son cerveau évolué s'il joue, sinon son
//       profil), et sa fiche ; dans <dossier> (on peut arrêter et relancer : un relevé fait est passé)
//   node outils/cerveau-commun.js apprendre <commun.json> <dossier>… [--examen 358,366] [--neurones 32] [--epoques 20]
//       le cerveau commun, appris sur les relevés des mondes qui ne sont pas d'examen ; compilé ensuite pour chaque lignée
//       (sa fiche s'ajoute au biais) en un cerveau ordinaire de 20 entrées
//   node outils/cerveau-commun.js ranger <commun.json> <cerveaux.json>
//       range les cerveaux compilés des lignées d'examen sous la variante « commun » (dans une copie du jeu : l'arène les
//       compare, le jeu ne s'en sert pas)
//   node outils/cerveau-commun.js examiner <jeu> <commun.json> <dossier> [--epreuves 200] [--paralleles 4]
//       chaque lignée d'examen dans l'arène (comparer) : le profil seul (P), ce que le jeu joue (J), le cerveau commun (C) ;
//       puis les critères écrits avant de mesurer (CERVEAU-COMMUN.md)
'use strict';
const fs = require('fs');
const path = require('path');
const { spawn } = require('child_process');

const argv = process.argv.slice(2);
const opt = (nom, def) => { const i = argv.indexOf('--' + nom); return i >= 0 && i + 1 < argv.length ? argv[i + 1] : def; };
const libres = () => { const o = []; for (let i = 1; i < argv.length; i++) { if (argv[i].startsWith('--')) { i++; continue; } o.push(argv[i]); } return o; };
const lire = (f) => JSON.parse(fs.readFileSync(f, 'utf8'));
const heure = () => new Date().toISOString().slice(11, 19);
const graineDe = (cle) => { const m = /^tireur-(\d+)-/.exec(cle); return m ? +m[1] : null; };
const nomF = (quoi, cle) => `${quoi}-${cle.replace('@', '_')}.json`;

// --- un jeu, sans écran : l'arène du cerveau (scripts/essai.gd, _l_arene_du_cerveau) ---
function godot(jeu, args, log) {
  return new Promise((ok) => {
    const out = fs.openSync(log, 'a');
    fs.writeSync(out, `\n$ arene-cerveau ${args.join(' ')}\n`);
    const p = spawn(path.join(jeu, 'outils', 'godot.sh'), ['--headless', '--path', jeu, '--', '--essai', '--seulement', 'arene-cerveau', ...args.map(String)], { stdio: ['ignore', out, out] });
    const garde = setTimeout(() => { fs.writeSync(out, '\n(arrêté après 45 minutes)\n'); p.kill('SIGKILL'); }, 45 * 60000);
    p.on('close', (code) => { clearTimeout(garde); fs.closeSync(out); ok(code === null ? 1 : code); });
  });
}

async function enParallele(taches, n, faire) {
  let i = 0;
  const un = async () => { while (i < taches.length) { const t = taches[i++]; await faire(t); } };
  await Promise.all(Array.from({ length: Math.min(n, taches.length) }, un));
}

// --- la fiche d'une lignée, telle que son plan la donne (donnees/tireur.json, à l'époque de la clé) ---
function plans(jeu) {
  const d = lire(path.join(jeu, 'donnees', 'tireur.json'));
  const par = new Map();
  const ranger_ = (taxons, a) => { for (const t of taxons || []) if (t.plan) par.set(`${t.id}@${a}`, t.plan); };
  ranger_(d.lieu.taxons, 0);
  for (const e of d.epoques || []) if (+e.il_y_a > 0) ranger_(e.taxons, +e.il_y_a);
  return par;
}

function ficheBrute(plan) {
  const c = plan.comportement || {}, corps = plan.corps || {};
  return {
    masse: +plan.masse_kg, vitesse: +plan.vitesse_rel, perception: +plan.perception, temperament: +plan.temperament,
    sociabilite: +plan.sociabilite, groupe: +(c.groupe || 1), fuite: +(c.fuite_m || 1),
    hiberne: c.hiberne ? 1 : 0, migre: c.migre ? 1 : 0, cache: c.cache ? 1 : 0,
    vole: (plan.locomotion || []).includes('vol') ? 1 : 0,
    heures: String(c.heures || ''), social: String(c.social || ''), refuge: String(c.refuge || ''), quete: String(c.quete || ''),
    face: String(c.face || ''), territoire: String(c.territoire || ''), forme: String(corps.forme || ''),
  };
}

// (les grandeurs : en logarithme celles qui s'étendent sur des ordres de grandeur ; ramenées ensuite à moyenne 0, écart 1)
const CONTINUES = { masse: Math.log, vitesse: Math.log, perception: (x) => x, temperament: (x) => x, sociabilite: (x) => x,
  groupe: (x) => Math.log(1 + x), fuite: Math.log };
const BINAIRES = ['hiberne', 'migre', 'cache', 'vole'];
const CATEGORIES = ['heures', 'social', 'refuge', 'quete', 'face', 'territoire', 'forme'];

function preparerFiche(brutes) {
  const moy = {}, ec = {};
  for (const [k, f] of Object.entries(CONTINUES)) {
    const v = brutes.map((b) => f(b[k]));
    moy[k] = v.reduce((s, x) => s + x, 0) / v.length;
    ec[k] = Math.sqrt(v.reduce((s, x) => s + (x - moy[k]) ** 2, 0) / v.length) || 1;
  }
  const vocab = {};
  for (const k of CATEGORIES) vocab[k] = [...new Set(brutes.map((b) => b[k]))].sort();
  const colonnes = [...Object.keys(CONTINUES), ...BINAIRES, ...CATEGORIES.flatMap((k) => vocab[k].map((v) => `${k}=${v}`))];
  return { moyennes: moy, ecarts: ec, vocabulaire: vocab, colonnes };
}

// (une catégorie que l'apprentissage n'a jamais vue — un refuge nouveau — ne s'allume nulle part : elle est rapportée)
function coder(F, b, inconnues) {
  const v = [];
  for (const [k, f] of Object.entries(CONTINUES)) v.push((f(b[k]) - F.moyennes[k]) / F.ecarts[k]);
  for (const k of BINAIRES) v.push(b[k]);
  for (const k of CATEGORIES) {
    if (!F.vocabulaire[k].includes(b[k]) && inconnues) inconnues.add(`${k}=${b[k]}`);
    for (const x of F.vocabulaire[k]) v.push(b[k] === x ? 1 : 0);
  }
  return v;
}

// --- le réseau (le même calcul que scripts/cerveau.gd, propager : W1, b1, W2, b2 à la suite) ---
function propager(w, nIn, nH, nOut, x, h) {
  let k = 0;
  for (let i = 0; i < nH; i++) { let s = 0; for (let j = 0; j < nIn; j++) s += w[k + j] * x[j]; h[i] = s; k += nIn; }
  for (let i = 0; i < nH; i++) h[i] = Math.tanh(h[i] + w[k + i]);
  k += nH;
  const o = new Float64Array(nOut), kb = k + nOut * nH;
  for (let i = 0; i < nOut; i++) { let s = w[kb + i]; for (let j = 0; j < nH; j++) s += w[k + j] * h[j]; o[i] = s; k += nH; }
  return o;
}

// le cerveau commun, pour une lignée : sa fiche est la même pour toutes ses bêtes, sa part du premier calcul va au biais
function compiler(w, nE, nF, nH, nOut, fiche) {
  const nIn = nE + nF;
  const c = [];
  for (let i = 0; i < nH; i++) for (let j = 0; j < nE; j++) c.push(w[i * nIn + j]);
  for (let i = 0; i < nH; i++) { let s = w[nH * nIn + i]; for (let j = 0; j < nF; j++) s += w[i * nIn + nE + j] * fiche[j]; c.push(s); }
  for (let q = nH * nIn + nH; q < w.length; q++) c.push(w[q]);
  return c;
}

function hasard(graine) {
  let s = graine >>> 0;
  return () => { s = (s + 0x6D2B79F5) >>> 0; let t = s; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
}
const normale = (r) => Math.sqrt(-2 * Math.log(r() + 1e-12)) * Math.cos(2 * Math.PI * r());

// ============================================================================================================================
async function relever() {
  const [jeuR, dossierR] = libres();
  const jeu = path.resolve(jeuR), dossier = path.resolve(dossierR);
  const N = parseInt(opt('epreuves', '100'), 10), P = parseInt(opt('paralleles', '4'), 10);
  fs.mkdirSync(dossier, { recursive: true });
  const liste = path.join(dossier, 'proies.json'), log = path.join(dossier, 'releves.log');
  if (!fs.existsSync(liste) && await godot(jeu, ['lister', liste], log) !== 0) throw new Error('lister');
  const proies = lire(liste);
  const P_ = plans(jeu);
  const fiches = {};
  for (const x of proies) {
    if (!P_.has(x.cle)) throw new Error(`pas de plan pour ${x.cle}`);
    fiches[x.cle] = ficheBrute(P_.get(x.cle));
  }
  fs.writeFileSync(path.join(dossier, 'fiches.json'), JSON.stringify(fiches, null, 1));
  const restent = proies.filter((x) => !fs.existsSync(path.join(dossier, nomF('releve', x.cle))));
  console.log(`${heure()} ${proies.length} proies, ${restent.length} à relever (${N} épreuves chacune, ${P} à la fois)`);
  let n = 0;
  await enParallele(restent, P, async (x) => {
    const f = path.join(dossier, nomF('releve', x.cle));
    const code = await godot(jeu, ['relever', x.cle, N, f + '.tmp', 'jeu'], path.join(dossier, x.cle.replace('@', '_') + '.log'));
    if (code !== 0 || !fs.existsSync(f + '.tmp')) { console.log(`${heure()} ✗ ${x.cle}`); return; }
    fs.renameSync(f + '.tmp', f);
    const d = lire(f);
    console.log(`${heure()} ${++n}/${restent.length} ${x.cle} · ${d.maitre} · ${d.lignes.length} décisions`);
  });
}

// ============================================================================================================================
function apprendre() {
  const [sortie, ...dossiers] = libres();
  const EXAMEN = new Set(opt('examen', '358,366').split(',').map(Number));
  const NH = parseInt(opt('neurones', '32'), 10), EPOQUES = parseInt(opt('epoques', '20'), 10);
  const CHANGE = 25, LISSE = 0.05, PAS = 0.003, LOT = 256, DECLIN = 1e-4;
  // les relevés et les fiches de tous les dossiers
  const lignees = [];
  let entrees = null, intentions = null;
  for (const d of dossiers) {
    const fiches = lire(path.join(d, 'fiches.json'));
    for (const f of fs.readdirSync(d).filter((z) => z.startsWith('releve-') && z.endsWith('.json'))) {
      const r = lire(path.join(d, f));
      if (entrees === null) { entrees = r.entrees; intentions = r.intentions; }
      if (r.entrees.join() !== entrees.join()) throw new Error(`${f} : d'autres entrées`);
      lignees.push({ cle: r.cle, graine: graineDe(r.cle), maitre: r.maitre, brute: fiches[r.cle], lignes: r.lignes });
    }
  }
  const nE = entrees.length, nOut = intentions.length;
  const appr = lignees.filter((l) => !EXAMEN.has(l.graine)), exam = lignees.filter((l) => EXAMEN.has(l.graine));
  const F = preparerFiche(appr.map((l) => l.brute));
  const nF = F.colonnes.length, nIn = nE + nF;
  const inconnues = new Set();
  for (const l of appr) l.fiche = coder(F, l.brute, null);
  for (const l of exam) l.fiche = coder(F, l.brute, inconnues);
  console.log(`${appr.length} lignées pour apprendre (mondes ${[...new Set(appr.map((l) => l.graine))].join(', ')}), ${exam.length} pour l'examen (mondes ${[...EXAMEN].join(', ')})`);
  console.log(`fiche : ${nF} nombres ; jamais vues à l'apprentissage : ${inconnues.size ? [...inconnues].join(', ') : 'rien'}`);
  // (l'intention qu'elle avait : les entrées « vaquait » … « se_refugiait »)
  const kAvant = entrees.indexOf('vaquait');
  const avant = (l) => { let mx = 0; for (let c = 1; c < nOut; c++) if (l[kAvant + c] > l[kAvant + mx]) mx = c; return mx; };
  // les exemples : [lignée, ligne] ; chaque lignée pèse autant (une lignée qui survit longtemps décide plus souvent)
  const r = hasard(20261215);
  const tous = [];
  for (const [li, l] of appr.entries()) for (let i = 0; i < l.lignes.length; i++) tous.push([li, i]);
  for (let i = tous.length - 1; i > 0; i--) { const j = Math.floor(r() * (i + 1)); [tous[i], tous[j]] = [tous[j], tous[i]]; }
  const nVal = Math.floor(tous.length / 10);
  const val = tous.slice(0, nVal), ex = tous.slice(nVal);
  const parLignee = appr.map((l) => l.lignes.length);
  const moyN = parLignee.reduce((s, x) => s + x, 0) / parLignee.length;
  const x = new Float64Array(nIn);
  const remplir = (l, ligne) => { for (let j = 0; j < nE; j++) x[j] = ligne[j]; for (let j = 0; j < nF; j++) x[nE + j] = l.fiche[j]; };
  const nW = NH * nIn + NH + nOut * NH + nOut;
  const w = new Float64Array(nW);
  let k = 0;
  for (let i = 0; i < NH * nIn; i++) w[k++] = normale(r) * Math.sqrt(1 / nIn);
  k += NH;
  for (let i = 0; i < nOut * NH; i++) w[k++] = normale(r) * Math.sqrt(1 / NH);
  const m = new Float64Array(nW), v = new Float64Array(nW), g = new Float64Array(nW), h = new Float64Array(NH);
  const juger = (paires, L) => {
    let ok = 0, nCh = 0, okCh = 0;
    for (const [li, i] of paires) {
      const l = L[li], ligne = l.lignes[i], y = ligne[nE];
      remplir(l, ligne);
      const o = propager(w, nIn, NH, nOut, x, h);
      let mx = 0;
      for (let c = 1; c < nOut; c++) if (o[c] > o[mx]) mx = c;
      if (mx === y) ok++;
      if (avant(ligne) !== y) { nCh++; if (mx === y) okCh++; }
    }
    return { justes: ok / paires.length, changements: nCh ? okCh / nCh : null, n: paires.length };
  };
  let t = 0;
  const t0 = Date.now();
  for (let ep = 0; ep < EPOQUES; ep++) {
    for (let i = ex.length - 1; i > 0; i--) { const j = Math.floor(r() * (i + 1)); [ex[i], ex[j]] = [ex[j], ex[i]]; }
    for (let a = 0; a < ex.length; a += LOT) {
      g.fill(0);
      let somme = 0;
      for (let q = a; q < Math.min(a + LOT, ex.length); q++) {
        const [li, i] = ex[q];
        const l = appr[li], ligne = l.lignes[i], y = ligne[nE];
        const poids = (avant(ligne) !== y ? CHANGE : 1) * moyN / parLignee[li];
        somme += poids;
        remplir(l, ligne);
        const o = propager(w, nIn, NH, nOut, x, h);
        let mx = -Infinity;
        for (let c = 0; c < nOut; c++) mx = Math.max(mx, o[c]);
        let z = 0;
        const p = new Float64Array(nOut);
        for (let c = 0; c < nOut; c++) { p[c] = Math.exp(o[c] - mx); z += p[c]; }
        const k2 = NH * nIn + NH, kb2 = k2 + nOut * NH;
        const dH = new Float64Array(NH);
        for (let c = 0; c < nOut; c++) {
          const dO = poids * (p[c] / z - ((c === y ? 1 - LISSE : 0) + LISSE / nOut));
          g[kb2 + c] += dO;
          for (let j = 0; j < NH; j++) { g[k2 + c * NH + j] += dO * h[j]; dH[j] += dO * w[k2 + c * NH + j]; }
        }
        for (let j = 0; j < NH; j++) {
          const dz = dH[j] * (1 - h[j] * h[j]);
          g[NH * nIn + j] += dz;
          const kj = j * nIn;
          for (let q2 = 0; q2 < nIn; q2++) g[kj + q2] += dz * x[q2];
        }
      }
      t++;
      for (let q = 0; q < nW; q++) {
        const gq = g[q] / somme + DECLIN * w[q];
        m[q] = 0.9 * m[q] + 0.1 * gq;
        v[q] = 0.999 * v[q] + 0.001 * gq * gq;
        w[q] -= PAS * (m[q] / (1 - 0.9 ** t)) / (Math.sqrt(v[q] / (1 - 0.999 ** t)) + 1e-8);
      }
    }
    if (ep % 5 === 4 || ep === EPOQUES - 1) {
      const j = juger(val, appr);
      console.log(`${heure()} époque ${ep + 1} : ${(100 * j.justes).toFixed(2)} % justes (gardées pour juger), ${(100 * j.changements).toFixed(1)} % des changements d'intention · ${((Date.now() - t0) / 1000).toFixed(0)} s`);
    }
  }
  // le bilan : les décisions gardées des mondes appris ; et, lignée par lignée, celles des mondes d'examen (leur maître)
  const jVal = juger(val, appr);
  const parExam = exam.map((l) => ({ cle: l.cle, maitre: l.maitre, ...juger(l.lignes.map((_, i) => [0, i]), [l]) }));
  const tousExam = [];
  for (const [li, l] of exam.entries()) for (let i = 0; i < l.lignes.length; i++) tousExam.push([li, i]);
  const jExam = juger(tousExam, exam);
  const moyLignees = parExam.reduce((s, e) => s + e.justes, 0) / Math.max(parExam.length, 1);
  console.log(`mondes appris (gardées) : ${(100 * jVal.justes).toFixed(2)} % justes · mondes d'examen : ${(100 * jExam.justes).toFixed(2)} % justes (${(100 * moyLignees).toFixed(2)} % en moyenne par lignée), ${(100 * jExam.changements).toFixed(1)} % des changements`);
  // compilé pour chaque lignée, et vérifié : le même calcul que le cerveau commun
  const compiles = {};
  const hc = new Float64Array(NH);
  for (const l of [...appr, ...exam]) {
    const c = compiler(w, nE, nF, NH, nOut, l.fiche);
    const ligne = l.lignes[Math.floor(l.lignes.length / 2)];
    remplir(l, ligne);
    const o1 = propager(w, nIn, NH, nOut, x, h), o2 = propager(c, nE, NH, nOut, ligne, hc);
    for (let q = 0; q < nOut; q++) if (Math.abs(o1[q] - o2[q]) > 1e-9) throw new Error(`compilation fausse : ${l.cle}`);
    compiles[l.cle] = { n_in: nE, n_h: NH, n_out: nOut, poids: c.map((z) => Math.round(z * 1e6) / 1e6) };
  }
  fs.writeFileSync(sortie, JSON.stringify({
    entrees, intentions, fiche: F, n_in: nIn, n_h: NH, n_out: nOut, poids: Array.from(w, (z) => Math.round(z * 1e6) / 1e6),
    examen: [...EXAMEN], cles_apprises: appr.map((l) => l.cle), cles_examen: exam.map((l) => l.cle), inconnues: [...inconnues],
    imitation: { gardees: { justes: +jVal.justes.toFixed(4), changements: +jVal.changements.toFixed(4), decisions: jVal.n },
      examen: { justes: +jExam.justes.toFixed(4), changements: +jExam.changements.toFixed(4), decisions: jExam.n, moyenne_par_lignee: +moyLignees.toFixed(4) },
      par_lignee_examen: parExam.map((e) => ({ cle: e.cle, maitre: e.maitre, justes: +e.justes.toFixed(4) })) },
    compiles,
  }));
  console.log(`→ ${sortie}`);
}

// ============================================================================================================================
function ranger() {
  const [communF, cible] = libres();
  const C = lire(communF), c = lire(cible);
  let n = 0;
  for (const k of C.cles_examen) {
    if (!c.lignees[k]) c.lignees[k] = {};
    c.lignees[k].commun = C.compiles[k];
    n++;
  }
  fs.writeFileSync(cible, JSON.stringify(c, null, 1) + '\n');
  console.log(`${n} cerveaux communs (variante « commun ») → ${cible}`);
}

// ============================================================================================================================
// (le même calcul que outils/cerveaux.js : bilan, joueVraiment)
function bilan(res) {
  let n = 0, note = 0, viv = 0, na = 0, al = 0;
  const parScenario = {};
  for (const [s, x] of Object.entries(res.veilleuses)) {
    if (s === 'charge') continue;
    n += x.n; note += x.note; viv += x.vivantes;
    if (s === 'approche' || s === 'poursuite') { na += x.n; al += (x.alertes || []).length; parScenario[s] = +(x.vivantes / x.n).toFixed(3); }
  }
  const ch = res.veilleuses.charge;
  if (ch) parScenario.charge = +(ch.vivantes / ch.n).toFixed(3);
  return { note: +(note / n).toFixed(2), vivantes: +(viv / n).toFixed(3), alertes: na ? +(al / na).toFixed(3) : null,
    vivantes_attaque: parScenario, charge: ch ? +(ch.note / ch.n).toFixed(2) : null };
}
const PERTE_SURVIE = 0.03, PERTE_SURVIE_ATTAQUE = 0.05, PART_ALERTES = 0.5;
function joueVraiment(ev, pr) {
  if (!(ev.note > pr.note) || ev.vivantes < pr.vivantes - PERTE_SURVIE) return false;
  for (const [s, v] of Object.entries(pr.vivantes_attaque || {})) if ((ev.vivantes_attaque || {})[s] < v - PERTE_SURVIE_ATTAQUE) return false;
  return ev.alertes === null || ev.alertes >= PART_ALERTES;
}

async function examiner() {
  const [jeuR, communF, dossierR] = libres();
  const jeu = path.resolve(jeuR), dossier = path.resolve(dossierR);
  const N = parseInt(opt('epreuves', '200'), 10), P = parseInt(opt('paralleles', '4'), 10);
  fs.mkdirSync(dossier, { recursive: true });
  const C = lire(communF);
  const cerv = lire(path.join(jeu, 'donnees', 'cerveaux.json')).lignees;
  const restent = C.cles_examen.filter((k) => !fs.existsSync(path.join(dossier, nomF('comparer', k))));
  console.log(`${heure()} ${C.cles_examen.length} lignées d'examen, ${restent.length} à comparer (${N} épreuves, ${P} à la fois)`);
  await enParallele(restent, P, async (k) => {
    const f = path.join(dossier, nomF('comparer', k));
    const code = await godot(jeu, ['comparer', k, N, f + '.tmp'], path.join(dossier, k.replace('@', '_') + '.log'));
    if (code !== 0 || !fs.existsSync(f + '.tmp')) { console.log(`${heure()} ✗ ${k}`); return; }
    fs.renameSync(f + '.tmp', f);
    console.log(`${heure()} ${k}`);
  });
  const lignes = [];
  for (const k of C.cles_examen) {
    const f = path.join(dossier, nomF('comparer', k));
    if (!fs.existsSync(f)) throw new Error(`pas de comparaison pour ${k}`);
    const res = lire(f).resultats;
    if (!res['cerveau commun']) throw new Error(`${k} : pas de cerveau commun dans la comparaison`);
    const ev = cerv[k] && cerv[k].evolue;
    const joue = !!(ev && ev.joue);
    const p = bilan(res['profil seul']), c = bilan(res['cerveau commun']);
    const j = joue ? bilan(res['cerveau évolué']) : p;
    lignes.push({ cle: k, joue, P: p, J: j, C: c, C_joue: joueVraiment(c, p) });
  }
  const moy = (f) => lignes.reduce((s, l) => s + f(l), 0) / lignes.length;
  const mP = moy((l) => l.P.note), mJ = moy((l) => l.J.note), mC = moy((l) => l.C.note);
  const vJ = moy((l) => l.J.vivantes), vC = moy((l) => l.C.vivantes), vP = moy((l) => l.P.vivantes);
  const gainJ = mJ - mP, gainC = mC - mP;
  const tranche = gainJ >= 1;
  const critereGain = tranche ? gainC >= 0.9 * gainJ : null;
  const criterePrudence = vC >= vJ - 0.03;
  const reussi = critereGain === true && criterePrudence;
  console.log('\nlignée                     joue   P note  J note  C note   P viv  J viv  C viv  C joue');
  for (const l of lignes) console.log(`${l.cle.padEnd(26)} ${l.joue ? 'oui' : 'non'}  ${l.P.note.toFixed(1).padStart(7)} ${l.J.note.toFixed(1).padStart(7)} ${l.C.note.toFixed(1).padStart(7)}   ${(100 * l.P.vivantes).toFixed(0).padStart(4)} %${(100 * l.J.vivantes).toFixed(0).padStart(4)} %${(100 * l.C.vivantes).toFixed(0).padStart(4)} %  ${l.C_joue ? 'oui' : 'non'}`);
  console.log(`\nmoyenne sur ${lignes.length} lignées : note P ${mP.toFixed(2)}, J ${mJ.toFixed(2)}, C ${mC.toFixed(2)} ; survivantes P ${(100 * vP).toFixed(1)} %, J ${(100 * vJ).toFixed(1)} %, C ${(100 * vC).toFixed(1)} %`);
  console.log(`le gain : J − P = ${gainJ.toFixed(2)}, C − P = ${gainC.toFixed(2)} → ${tranche ? (critereGain ? 'tenu' : 'non tenu') + ` (il faut ${(0.9 * gainJ).toFixed(2)})` : 'J − P sous 1 point : ne tranche pas'}`);
  console.log(`la prudence : survivantes C − J = ${(100 * (vC - vJ)).toFixed(1)} points → ${criterePrudence ? 'tenue' : 'non tenue'} (au plus 3 points de moins)`);
  console.log(`le cerveau commun bat le profil (règle du jeu) chez ${lignes.filter((l) => l.C_joue).length} lignées ; le cerveau évolué joue aujourd'hui chez ${lignes.filter((l) => l.joue).length}`);
  console.log(`→ l'essai est ${reussi ? 'RÉUSSI' : tranche ? 'RATÉ' : 'NON TRANCHÉ'}`);
  fs.writeFileSync(path.join(dossier, 'examen.json'), JSON.stringify({
    epreuves: N, lignees: lignes,
    moyennes: { P: +mP.toFixed(3), J: +mJ.toFixed(3), C: +mC.toFixed(3), vivantes_P: +vP.toFixed(4), vivantes_J: +vJ.toFixed(4), vivantes_C: +vC.toFixed(4) },
    criteres: { gain_J: +gainJ.toFixed(3), gain_C: +gainC.toFixed(3), tranche, gain: critereGain, prudence: criterePrudence, reussi },
    C_joue: lignes.filter((l) => l.C_joue).length, J_joue: lignes.filter((l) => l.joue).length,
  }, null, 1));
}

const quoi = argv[0];
const faire = { relever, apprendre, ranger, examiner }[quoi];
if (!faire) {
  console.log('node outils/cerveau-commun.js relever|apprendre|ranger|examiner … (voir en tête du fichier)');
  process.exit(1);
}
Promise.resolve(faire()).catch((e) => { console.error(e.stack || String(e)); process.exit(1); });
