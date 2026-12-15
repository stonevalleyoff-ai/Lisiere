// Lisière — LE COMPTE DES RÉPONSES DE LA DÉMO (outils/demo.js) : DEMO.md
// Les textes de réponses que les joueurs ont copiés à la fin de la démo (« LISIERE-DEMO 1 » : scripts/demo.gd, texte), collés à
// la suite dans un ou plusieurs fichiers (ou sur l'entrée standard), sont comptés par variante : a (le profil et le cerveau
// tirés par Stan) et b (les mêmes créatures, conduites par le jeu seul). Puis la règle fixée d'avance (DEMO.md) est appliquée.
//   node outils/demo.js reponses.txt [autres.txt…]
//   node outils/demo.js --essai              # vérifie la lecture sur deux réponses écrites ici
'use strict';
const fs = require('fs');

const CHOIX = {
  differentes: ['Pas vraiment', 'Un peu', 'Beaucoup'],
  credibles: ['Non', 'Plutôt', 'Oui'],
  reagir: ['Non', 'Parfois', 'Souvent'],
  connaitre: ['Non', 'Un peu', 'Oui'],
  rejouer: ['Non', 'Peut-être', 'Oui'],
};
const NOMBRES = ['temps', 'parties', 'chutes', 'nuits', 'lignees_croisees', 'observees', 'connues', 'rencontres', 'chassees'];
const LIBRES = [['marque', /^une bête qui m'a marqué\s*:\s*/i], ['gene', /^ce qui m'a gêné\s*:\s*/i]];

// un texte (plusieurs réponses collées à la suite) → [{variante, …}]
function lire(texte) {
  const blocs = texte.replace(/\r/g, '').split(/(?=LISIERE-DEMO \d+)/).filter(b => b.startsWith('LISIERE-DEMO'));
  return blocs.map(b => {
    const r = { version: parseInt(b.slice(13), 10), marque: '', gene: '' };
    let libre = null;
    for (const ligne of b.split('\n').slice(1)) {
      const l = ligne.trim();
      const lib = LIBRES.find(([, re]) => re.test(l));
      if (lib) { libre = lib[0]; r[libre] = l.replace(lib[1], '').trim(); continue; }
      const m = l.match(/^([a-z_]+)\s*:\s*(.*)$/);
      if (m && (m[1] in CHOIX || NOMBRES.includes(m[1]) || ['variante', 'fin', 'jeu', 'reconnaissance'].includes(m[1]))) {
        libre = null;
        const [, cle, v] = m;
        if (cle === 'variante') r.variante = v.trim().charAt(0);
        else if (cle === 'fin' || cle === 'jeu') r[cle] = v.trim();
        else if (cle === 'reconnaissance') {
          const s = v.match(/(\d+)\/4(?:.*?(\d+)\/(\d+).*?(\d+)\/(\d+))?/);
          if (s) Object.assign(r, { reco: +s[1], reco_vues: s[2] != null ? +s[2] : null, reco_vues_n: s[3] != null ? +s[3] : null,
            reco_fausses: s[4] != null ? +s[4] : null, reco_fausses_n: s[5] != null ? +s[5] : null });
        } else {
          const n = parseInt(v, 10);
          if (Number.isFinite(n)) r[cle] = n;
        }
        continue;
      }
      if (libre && l) r[libre] = (r[libre] ? r[libre] + ' ' : '') + l;
    }
    return r;
  }).filter(r => r.variante === 'a' || r.variante === 'b');
}

const moyenne = a => a.length ? a.reduce((s, x) => s + x, 0) / a.length : null;
const virgule = (x, d = 1) => x == null ? '—' : x.toFixed(d).replace('.', ',');

// la règle fixée d'avance (DEMO.md)
//   la promesse tient si au moins 3 joueurs sur 5 (60 %) nomment une bête qui les a marqués ET ont eu envie d'en observer une
//   (« Un peu » ou « Oui ») ;
//   le comportement de Stan compte si la variante a dépasse la b d'au moins un demi-point, en moyenne sur « différentes »,
//   « crédibles » et « réagir » (deux joueurs au moins de chaque côté ; avec moins de 10, ce n'est qu'une indication)
function regle(R) {
  const marques = R.filter(r => r.marque && (r.connaitre || 0) >= 2).length;
  const promesse = R.length ? marques / R.length >= 0.6 : null;
  const par = v => R.filter(r => r.variante === v);
  const score = rs => moyenne(rs.flatMap(r => ['differentes', 'credibles', 'reagir'].map(k => r[k]).filter(Number.isFinite)));
  const a = par('a'), b = par('b');
  const ecart = a.length >= 2 && b.length >= 2 ? score(a) - score(b) : null;
  return { marques, n: R.length, promesse, ecart, comportement: ecart == null ? null : ecart >= 0.5, petit: Math.min(a.length, b.length) < 10 };
}

function compter(R) {
  const l = [];
  const par = { a: R.filter(r => r.variante === 'a'), b: R.filter(r => r.variante === 'b') };
  l.push(`${R.length} réponse${R.length > 1 ? 's' : ''} : ${par.a.length} en variante a (profil et cerveau de Stan), ${par.b.length} en variante b (le jeu seul)`);
  l.push('');
  const col = (t, w) => String(t).padEnd(w);
  l.push(col('', 30) + col('a', 16) + 'b');
  const ligne = (nom, f, d = 1) => l.push(col(nom, 30) + ['a', 'b'].map(v => col(virgule(f(par[v]), d) + ` (n=${par[v].length})`, 16)).join(''));
  for (const k in CHOIX) ligne(`${k} (1 à 3)`, rs => moyenne(rs.map(r => r[k]).filter(Number.isFinite)));
  ligne('reconnaissance (sur 4)', rs => moyenne(rs.map(r => r.reco).filter(Number.isFinite)));
  ligne('  croisées reconnues', rs => moyenne(rs.map(r => r.reco_vues).filter(Number.isFinite)));
  ligne('  jamais vues prises', rs => moyenne(rs.map(r => r.reco_fausses).filter(Number.isFinite)));
  ligne('lignées croisées', rs => moyenne(rs.map(r => r.lignees_croisees).filter(Number.isFinite)));
  ligne('observées (6 s d\'affût)', rs => moyenne(rs.map(r => r.observees).filter(Number.isFinite)));
  ligne('connues (18 s)', rs => moyenne(rs.map(r => r.connues).filter(Number.isFinite)));
  ligne('chutes', rs => moyenne(rs.map(r => r.chutes).filter(Number.isFinite)));
  ligne('minutes jouées', rs => moyenne(rs.map(r => r.temps / 60).filter(Number.isFinite)));
  l.push('');
  for (const k in CHOIX) {
    const d = CHOIX[k].map((c, i) => `${c} ${R.filter(r => r[k] === i + 1).length}`).join(' · ');
    l.push(`${col(k, 13)}${d}`);
  }
  const quittees = R.filter(r => r.fin === 'quittee').length;
  if (quittees) l.push(`\n${quittees} joueur${quittees > 1 ? 's ont' : ' a'} quitté avant les dix minutes.`);
  for (const [cle, titre] of [['marque', 'Une bête qui les a marqués'], ['gene', 'Ce qui les a gênés']]) {
    const dits = R.filter(r => r[cle]);
    l.push(`\n${titre} (${dits.length} sur ${R.length}) :`);
    for (const r of dits) l.push(`  [${r.variante}] ${r[cle]}`);
  }
  const g = regle(R);
  l.push('\nLa règle fixée d\'avance (DEMO.md) :');
  l.push(`  la promesse : ${g.marques} joueur${g.marques > 1 ? 's' : ''} sur ${g.n} ${g.marques > 1 ? 'nomment une bête et ont' : 'nomme une bête et a'} eu envie d'en observer une → ${g.promesse == null ? 'aucune réponse' : g.promesse ? 'tenue (60 % au moins)' : 'pas tenue'}`);
  l.push(`  le comportement de Stan : ${g.ecart == null ? 'pas assez de joueurs dans chaque variante (2 au moins)' : `a − b = ${virgule(g.ecart, 2)} point → ${g.comportement ? 'il compte' : 'il ne se voit pas'}`}`);
  if (g.ecart != null && g.petit) l.push('  (moins de 10 joueurs par variante : une indication, pas une preuve)');
  return l.join('\n');
}

if (require.main === module) {
  const args = process.argv.slice(2);
  if (args.includes('--essai')) {
    const t = `bonjour, voilà :\nLISIERE-DEMO 1\nvariante: a (tirée)\ntemps: 600 s\nfin: temps\nparties: 2\nchutes: 1\nlignees_croisees: 7\nobservees: 3\nconnues: 1\n` +
      `differentes: 3 Beaucoup\ncredibles: 2 Plutôt\nreagir: 3 Souvent\nconnaitre: 3 Oui\nreconnaissance: 3/4 (croisées reconnues 2/2, jamais vues prises 1/2)\n` +
      `rejouer: 3 Oui\nune bête qui m'a marqué : la verte qui grimpe\naux arbres\nce qui m'a gêné : la nuit trop noire\n\n` +
      `LISIERE-DEMO 1\nvariante: b\ntemps: 412 s\nfin: quittee\ndifferentes: 1 Pas vraiment\ncredibles: 2 Plutôt\nreagir: 1 Non\nconnaitre: 1 Non\n` +
      `reconnaissance: 2/4 (croisées reconnues 1/2, jamais vues prises 1/2)\nrejouer: 2 Peut-être\nune bête qui m'a marqué :\nce qui m'a gêné :\n`;
    const R = lire(t);
    const ok = R.length === 2 && R[0].variante === 'a' && R[0].reco === 3 && R[0].reco_fausses === 1 && R[0].marque === 'la verte qui grimpe aux arbres'
      && R[0].gene === 'la nuit trop noire' && R[1].variante === 'b' && R[1].fin === 'quittee' && R[1].marque === '' && R[1].differentes === 1 && R[0].chutes === 1;
    console.log(compter(R));
    console.log(`\n${ok ? '✓' : '✗'} les deux réponses se relisent`);
    process.exit(ok ? 0 : 1);
  }
  const texte = args.length ? args.map(f => fs.readFileSync(f, 'utf8')).join('\n') : fs.readFileSync(0, 'utf8');
  const R = lire(texte);
  if (!R.length) { console.log('Aucune réponse « LISIERE-DEMO » dans ce texte.'); process.exit(1); }
  console.log(compter(R));
}

module.exports = { lire, compter, regle };
