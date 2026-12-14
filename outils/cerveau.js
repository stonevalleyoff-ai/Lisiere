#!/usr/bin/env node
// Lisière — le cerveau d'une lignée : apprendre à imiter, ranger les poids (scripts/cerveau.gd, scripts/arene_cerveau.gd)
//
//   node outils/cerveau.js imiter <relevé.json> <sortie.json> [époques]
//     Le relevé de l'arène (arene-cerveau relever) : à chaque décision, ce que la bête percevait et ce que le profil lui a fait
//     faire, en intentions. Le réseau (entrées → 32 tanh → une note par intention) apprend à faire de même : entropie croisée,
//     un peu lissée (que les intentions que le profil n'emploie jamais ne soient pas enterrées : l'évolution doit pouvoir les
//     trouver), Adam, par lots. Les décisions où elle change d'intention comptent CHANGE fois plus : elles sont rares (une ou
//     deux par épreuve), et un réseau qui se contente de recopier ce qu'elle faisait déjà a presque tout juste — sans jamais
//     partir quand il le faut. Un dixième du relevé, tiré une fois, est gardé pour juger. Toujours le même tirage : la même
//     sortie pour le même relevé.
//   node outils/cerveau.js ranger <lignée> <variante> <poids.json> [cerveaux.json]
//     Range des poids (ceux d'imiter ; ou le point d'une évolution : son « theta ») dans donnees/cerveaux.json, sous
//     lignees.<lignée>.<variante> (« imite », « herite », « evolue ») ; la lignée, c'est sa clé « lignée@il y a ».
//   outils/cerveaux.js s'en sert (require) pour les faire toutes.
'use strict';
const fs = require('fs');
const path = require('path');

const N_H = 32;
const CHANGE = 25;

function hasard(graine) {
  let s = graine >>> 0;
  return () => {
    s = (s + 0x6D2B79F5) >>> 0;
    let t = s;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function normale(r) {
  const u = Math.max(r(), 1e-12), v = r();
  return Math.sqrt(-2 * Math.log(u)) * Math.cos(2 * Math.PI * v);
}

// le réseau, dans l'ordre de scripts/cerveau.gd : W1 (n_h × n_in, par lignes), b1, W2 (n_out × n_h), b2
function propager(w, nIn, nH, nOut, x, h) {
  let k = 0;
  for (let i = 0; i < nH; i++) {
    let s = 0;
    for (let j = 0; j < nIn; j++) s += w[k + j] * x[j];
    h[i] = s;
    k += nIn;
  }
  for (let i = 0; i < nH; i++) h[i] = Math.tanh(h[i] + w[k + i]);
  k += nH;
  const kb = k + nOut * nH;
  const o = new Float64Array(nOut);
  for (let i = 0; i < nOut; i++) {
    let s = w[kb + i];
    for (let j = 0; j < nH; j++) s += w[k + j] * h[j];
    o[i] = s;
    k += nH;
  }
  return o;
}

function imiter(releve, sortie, epoques) {
  const d = JSON.parse(fs.readFileSync(releve, 'utf8'));
  const nIn = d.entrees.length, nOut = d.intentions.length;
  const lignes = d.lignes;
  const r = hasard(20261214);
  // (un dixième pour juger)
  const ordre = lignes.map((_, i) => i);
  for (let i = ordre.length - 1; i > 0; i--) { const j = Math.floor(r() * (i + 1)); [ordre[i], ordre[j]] = [ordre[j], ordre[i]]; }
  const nTest = Math.floor(ordre.length / 10);
  const test = ordre.slice(0, nTest), appr = ordre.slice(nTest);
  const nW = N_H * nIn + N_H + nOut * N_H + nOut;
  const w = new Float64Array(nW);
  let k = 0;
  for (let i = 0; i < N_H * nIn; i++) w[k++] = normale(r) * Math.sqrt(1 / nIn);
  k += N_H;
  for (let i = 0; i < nOut * N_H; i++) w[k++] = normale(r) * Math.sqrt(1 / N_H);
  const m = new Float64Array(nW), v = new Float64Array(nW);
  const LISSE = 0.05, PAS = 0.003, LOT = 256, DECLIN = 1e-4;
  const h = new Float64Array(N_H);
  const g = new Float64Array(nW);
  let t = 0;
  // (l'intention qu'elle avait : les entrées « vaquait » … « se_refugiait », à la suite à partir de « vaquait »)
  const kAvant = d.entrees.indexOf('vaquait');
  const avant = (l) => { let mx = 0; for (let c = 1; c < nOut; c++) if (l[kAvant + c] > l[kAvant + mx]) mx = c; return mx; };
  const change = (l) => avant(l) !== l[nIn];
  const juger = (ids) => {
    let ok = 0, perte = 0, nCh = 0, okCh = 0;
    const vus = new Array(nOut).fill(0), bons = new Array(nOut).fill(0);
    for (const i of ids) {
      const l = lignes[i], y = l[nIn];
      const o = propager(w, nIn, N_H, nOut, l, h);
      let mx = 0;
      for (let c = 1; c < nOut; c++) if (o[c] > o[mx]) mx = c;
      const lse = Math.log(o.reduce((s, z) => s + Math.exp(z - o[mx]), 0)) + o[mx];
      perte += lse - o[y];
      vus[y]++;
      if (mx === y) { ok++; bons[y]++; }
      if (change(l)) { nCh++; if (mx === y) okCh++; }
    }
    return { justes: ok / ids.length, perte: perte / ids.length, rappel: vus.map((n, c) => (n ? bons[c] / n : null)), changes: nCh ? okCh / nCh : null, nChanges: nCh };
  };
  for (let ep = 0; ep < epoques; ep++) {
    for (let i = appr.length - 1; i > 0; i--) { const j = Math.floor(r() * (i + 1)); [appr[i], appr[j]] = [appr[j], appr[i]]; }
    for (let a = 0; a < appr.length; a += LOT) {
      g.fill(0);
      const lot = appr.slice(a, a + LOT);
      let somme = 0;
      for (const i of lot) {
        const x = lignes[i], y = x[nIn];
        const poids = change(x) ? CHANGE : 1;
        somme += poids;
        const o = propager(w, nIn, N_H, nOut, x, h);
        let mx = -Infinity;
        for (let c = 0; c < nOut; c++) mx = Math.max(mx, o[c]);
        let z = 0;
        const p = new Float64Array(nOut);
        for (let c = 0; c < nOut; c++) { p[c] = Math.exp(o[c] - mx); z += p[c]; }
        // d(perte)/d(o) = p - cible (cible lissée)
        const dO = new Float64Array(nOut);
        for (let c = 0; c < nOut; c++) dO[c] = poids * (p[c] / z - ((c === y ? 1 - LISSE : 0) + LISSE / nOut));
        const k2 = N_H * nIn + N_H, kb2 = k2 + nOut * N_H;
        const dH = new Float64Array(N_H);
        for (let c = 0; c < nOut; c++) {
          g[kb2 + c] += dO[c];
          for (let j = 0; j < N_H; j++) { g[k2 + c * N_H + j] += dO[c] * h[j]; dH[j] += dO[c] * w[k2 + c * N_H + j]; }
        }
        for (let j = 0; j < N_H; j++) {
          const dz = dH[j] * (1 - h[j] * h[j]);
          g[N_H * nIn + j] += dz;
          for (let q = 0; q < nIn; q++) g[j * nIn + q] += dz * x[q];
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
    if (ep % 5 === 4 || ep === epoques - 1) {
      const j = juger(test);
      console.log(`époque ${ep + 1} : ${(100 * j.justes).toFixed(2)} % justes (gardées pour juger), dont ${(100 * j.changes).toFixed(1)} % des ${j.nChanges} changements d'intention`);
    }
  }
  const jt = juger(test), ja = juger(appr);
  const parts = new Array(nOut).fill(0);
  for (const l of lignes) parts[l[nIn]]++;
  console.log('intentions du profil :', d.intentions.map((s, c) => `${s} ${(100 * parts[c] / lignes.length).toFixed(1)} %`).join(', '));
  console.log('rappel, par intention (gardées pour juger) :', d.intentions.map((s, c) => `${s} ${jt.rappel[c] === null ? '—' : (100 * jt.rappel[c]).toFixed(1) + ' %'}`).join(', '));
  const sortieJ = {
    lignee: d.lignee, n_in: nIn, n_h: N_H, n_out: nOut, entrees: d.entrees, intentions: d.intentions,
    poids: Array.from(w, (z) => Math.round(z * 1e6) / 1e6),
    imitation: { decisions: lignes.length, justes_appris: +ja.justes.toFixed(4), justes_jugees: +jt.justes.toFixed(4), changements_justes: jt.changes === null ? null : +jt.changes.toFixed(4) },
  };
  fs.writeFileSync(sortie, JSON.stringify(sortieJ));
  console.log(`→ ${sortie}`);
}

function ranger(lignee, variante, fichier, cible, plus) {
  const x = typeof fichier === 'string' ? JSON.parse(fs.readFileSync(fichier, 'utf8')) : fichier;
  const poids = x.poids || x.theta;
  if (!Array.isArray(poids)) throw new Error('pas de poids dans ' + fichier);
  const nIn = x.n_in || 20, nH = x.n_h || N_H, nOut = x.n_out || 5;
  if (poids.length !== nH * nIn + nH + nOut * nH + nOut) throw new Error('taille des poids : ' + poids.length);
  const c = fs.existsSync(cible) ? JSON.parse(fs.readFileSync(cible, 'utf8')) : {};
  c.note = "Les cerveaux des lignées du monde test (scripts/cerveau.gd), par lignée et par époque (« lignée@il y a », en millions d'années) : « imite » imite la conduite du profil, « herite » est le cerveau de sa lignée ou de celle dont elle descend à l'époque d'avant, « evolue » descend de l'un ou de l'autre, trié par la survie dans l'arène (scripts/arene_cerveau.gd). Faits par outils/cerveaux.js.";
  c.lignees = c.lignees || {};
  c.lignees[lignee] = c.lignees[lignee] || {};
  const e = { n_in: nIn, n_h: nH, n_out: nOut, poids: poids.map((z) => Math.round(z * 1e6) / 1e6) };
  // (de quoi vérifier que le jeu calcule comme ici : une entrée fixe, et les notes qu'en tire ce réseau — scripts/essai.gd)
  const x0 = Array.from({ length: nIn }, (_, i) => Math.round((0.5 + 0.5 * Math.sin(1.7 * (i + 1))) * 1e4) / 1e4);
  e.controle = { x: x0, o: Array.from(propager(e.poids, nIn, nH, nOut, x0, new Float64Array(nH)), (z) => Math.round(z * 1e6) / 1e6) };
  if (x.imitation) e.imitation = x.imitation;
  if (x.gen !== undefined) e.generations = x.gen;
  Object.assign(e, plus || {});
  c.lignees[lignee][variante] = e;
  // (écrit à côté, puis renommé : un jeu qui le lit pendant ce temps lit l'ancien ou le nouveau, jamais un fichier à moitié écrit)
  fs.writeFileSync(cible + '.tmp', JSON.stringify(c, null, 1) + '\n');
  fs.renameSync(cible + '.tmp', cible);
  console.log(`${lignee} · ${variante} → ${cible}`);
}

module.exports = { imiter, ranger, propager, N_H };

if (require.main === module) {
  const [quoi, ...a] = process.argv.slice(2);
  if (quoi === 'imiter') imiter(a[0], a[1], parseInt(a[2] || '40', 10));
  else if (quoi === 'ranger') ranger(a[0], a[1], a[2], a[3] || path.join(__dirname, '..', 'donnees', 'cerveaux.json'));
  else {
    console.log('node outils/cerveau.js imiter <relevé.json> <sortie.json> [époques]');
    console.log('node outils/cerveau.js ranger <lignée> <variante> <poids.json> [cerveaux.json]');
    process.exit(1);
  }
}
