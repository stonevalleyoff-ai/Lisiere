// Lisière — LE BANC (outils/banc.js) : ce qui se vérifie sans Godot, à chaque PR (LISEZ-MOI.md)
//  1. le projet : chaque fichier qu'il nomme (res://…) existe ; la scène de départ, l'autoload du kit ;
//  2. le kit : la copie du jeu (addons/orvane/) est-elle celle du kit Godot d'Orvane (kits/godot/addons/orvane/) ? Le jeu choisit
//     quand il la reprend : une copie en retard est signalée (⚠), elle ne fait pas échouer le banc ;
//  3. le monde gardé dans le jeu (donnees/) : chaque lieu a son morceau et sa planche, le jeu le propose, chaque bête du jeu son dessin, et chaque
//     lieu son herbier (ses plantes dessinées) et de quoi jouer (des proies le jour, des chasseurs la nuit), selon les règles de scripts/donnees.gd ;
//  4. l'application qu'on installe : l'export web en fait une (export_presets.cfg), ses icônes sont là, à leur taille (application/).
// Ce que seul Godot vérifie (que le jeu tourne) : outils/godot.sh --headless --path . -- --essai
// Orvane se lit dans --orvane <dossier> (ou ORVANE, ou ../orvane) s'il y est, sinon en ligne (github.com/stonevalleyoff-ai/orvane).
//   node outils/banc.js [--orvane ../orvane]
'use strict';
const fs = require('fs'), path = require('path');
const JEU = path.join(__dirname, '..');
const arg = (k, d) => { const i = process.argv.indexOf(k); return i > 0 ? process.argv[i + 1] : d; };
const ORVANE = path.resolve(arg('--orvane', process.env.ORVANE || path.join(JEU, '..', 'orvane')));
const KIT_EN_LIGNE = 'https://raw.githubusercontent.com/stonevalleyoff-ai/orvane/main/kits/godot/addons/orvane/';
let ok = true; const verif = (c, m) => { ok = ok && !!c; console.log((c ? '  ✓ ' : '  ✗ ') + m); };
const signale = m => console.log('  ⚠ ' + m);

(async () => {
const lire = f => fs.readFileSync(path.join(JEU, f), 'utf8'), lireJ = f => JSON.parse(lire(f));
const fichiers = d => fs.readdirSync(path.join(JEU, d)).filter(f => !f.startsWith('.')).map(f => path.join(d, f));

console.log('1. Le projet');
const projet = lire('project.godot'), sources = ['project.godot', 'export_presets.cfg', ...fichiers('scenes'), ...fichiers('scripts'), ...fichiers('addons/orvane')];
const noms = new Set(sources.flatMap(f => [...lire(f).matchAll(/res:\/\/([A-Za-zÀ-ÿ0-9_\-./]+)/g)].map(m => m[1])));
const manquent = [...noms].filter(n => !fs.existsSync(path.join(JEU, n)));
verif(!manquent.length, `les ${noms.size} fichiers que nomme le projet existent` + (manquent.length ? ` ; manquent : ${manquent.join(', ')}` : ''));
verif(/run\/main_scene="res:\/\/scenes\/principal\.tscn"/.test(projet) && /Orvane="\*res:\/\/addons\/orvane\/orvane\.gd"/.test(projet) && /gl_compatibility/.test(projet),
  'la scène de départ, le kit en autoload, le rendu qui marche aussi dans un navigateur (Compatibility)');
const gd = fichiers('scripts').filter(f => f.endsWith('.gd'));
const espaces = gd.filter(f => lire(f).split('\n').some(l => /^ +\S/.test(l)));
verif(!espaces.length, `${gd.length} scripts, indentés aux tabulations, comme Godot le veut` + (espaces.length ? ` ; avec des espaces : ${espaces.join(', ')}` : ''));

console.log('2. Le kit');
const kitLocal = path.join(ORVANE, 'kits/godot/addons/orvane');
let kit = null, ou = '';
if (fs.existsSync(kitLocal)) { kit = Object.fromEntries(fs.readdirSync(kitLocal).map(f => [f, fs.readFileSync(path.join(kitLocal, f), 'utf8')])); ou = path.relative(JEU, kitLocal) || kitLocal; }
else {
  try { kit = {}; for (const f of fichiers('addons/orvane').map(f => path.basename(f))) { const r = await fetch(KIT_EN_LIGNE + f); if (!r.ok) throw new Error(`${f} : HTTP ${r.status}`); kit[f] = await r.text(); } ou = 'Orvane en ligne, main'; }
  catch (e) { kit = null; signale(`le kit d'Orvane ne se lit pas (${e.message}) : la comparaison attendra`); }
}
if (kit) {
  const diff = [...new Set([...Object.keys(kit), ...fichiers('addons/orvane').map(f => path.basename(f))])].filter(f => kit[f] !== (fs.existsSync(path.join(JEU, 'addons/orvane', f)) ? lire('addons/orvane/' + f) : undefined));
  if (diff.length) signale(`la copie du kit (addons/orvane/) n'est plus celle d'Orvane (${ou}) : ${diff.join(', ')} ; pour la reprendre, cp ../orvane/kits/godot/addons/orvane/* addons/orvane/, puis l'essai dans Godot`);
  else verif(true, `le jeu porte le kit Godot d'Orvane tel quel (addons/orvane/, comparé à ${ou})`);
}

console.log('3. Le monde gardé dans le jeu');
const index = lireJ('donnees/index.json'), lieux = index.secours?.lieux || [];
verif(lieux.length >= 3 && lieux.every(b => fs.existsSync(path.join(JEU, 'donnees/biomes', b + '.json')) && fs.existsSync(path.join(JEU, 'donnees/silhouettes', b + '.json'))),
  `${lieux.length} lieux gardés (${lieux.join(', ')}), au cycle ${index.cycle?.n}, chacun avec son morceau et sa planche`);
// les lieux que le jeu propose (scripts/donnees.gd, lieux), en JavaScript : sur la terre ferme ou à demi dans l'eau, une proie et un chasseur
const chasse = t => t.regime === 'carnivore' || (t.regime === 'omnivore' && t.masse_kg >= 15);
const proposes = new Set(index.biomes.filter(b => ['terrestre', 'amphibie'].includes(b.milieu || 'terrestre')).map(b => b.id).filter(id => {
  const ici = index.taxons.filter(t => (t.famille || 'animale') === 'animale' && t.statut !== 'eteint' && (t.biomes || []).includes(id) && t.masse_kg >= 0.2 && !['vegetal', 'synthetique'].includes(t.regime));
  return ici.some(t => !chasse(t)) && ici.some(t => chasse(t) && t.masse_kg >= 1); }));
// (une grotte, sous terre, ne se propose pas : on y entre par sa bouche, dans le monde ouvert ; on la garde pour l'y jouer hors ligne)
const souterrains = new Set(index.biomes.filter(b => b.milieu === 'souterrain').map(b => b.id));
const oublies = lieux.filter(b => !proposes.has(b) && !souterrains.has(b));
verif(!oublies.length, 'le jeu propose chaque lieu gardé à son écran-titre' + (oublies.length ? ` ; jamais proposés : ${oublies.join(', ')}` : ''));
// les règles de scripts/donnees.gd (faune), en JavaScript
const TERRE = new Set(['marche', 'course', 'saut', 'fouissage', 'grimpe', 'reptation']);
const faune = (M, b) => { const F = { proies_jour: [], chasseurs_nuit: [], chasseurs: [] };
  for (const t of M.taxons) { const p = t.plan; if (t.eteint != null || !p || ['vegetal', 'synthetique'].includes(p.regime) || p.famille === 'vegetale' || p.masse_kg < 0.2) continue;
    if (!(p.locomotion || []).some(l => TERRE.has(l))) continue;
    const e = t.populations.filter(x => x.biome === b).reduce((s, x) => s + x.effectif, 0); if (e < 1) continue;
    const ch = p.regime === 'carnivore' || (p.regime === 'omnivore' && p.masse_kg >= 15), act = p.activite || 'diurne';
    if (ch) { F.chasseurs.push(t); if (act !== 'diurne') F.chasseurs_nuit.push(t); } else if (act !== 'nocturne') F.proies_jour.push(t); }
  if (!F.chasseurs_nuit.length) F.chasseurs_nuit = F.chasseurs.filter(t => t.plan.masse_kg >= 1);
  return F; };
const bilan = [], sansDessin = [];
for (const b of lieux) {
  const M = lireJ(`donnees/biomes/${b}.json`), P = lireJ(`donnees/silhouettes/${b}.json`), F = faune(M, b);
  for (const t of [...F.proies_jour, ...F.chasseurs]) { const s = P.silhouettes[t.id]; if (!s || !s.svg.startsWith('<svg') || !s.yeux.length) sansDessin.push(`${b}/${t.id}`); }
  bilan.push({ b, proies: F.proies_jour.length, nuit: F.chasseurs_nuit.length });
}
verif(!sansDessin.length, 'chaque bête que le jeu fait venir a son dessin et ses yeux' + (sansDessin.length ? ` ; sans : ${sansDessin.slice(0, 6).join(', ')}` : ''));
verif(bilan.every(x => x.proies >= 3 && x.nuit >= 1), 'chaque lieu se joue : ' + bilan.map(x => `${x.b} ${x.proies} proies, ${x.nuit} chasseurs de nuit`).join(' ; '));
// (docs/49) l'herbier de chaque lieu : ses plantes dessinées, de quoi faire ses arbres, ses buissons et ses touffes
const PORTS = { arbre: ['arbre'], buisson: ['buisson'], touffe: ['herbe', 'roseau', 'succulente', 'lichen', 'champignon'] }, herbiers = lieux.map(b => { const f = path.join(JEU, 'donnees/herbier', b + '.json'); return [b, fs.existsSync(f) ? lireJ(`donnees/herbier/${b}.json`) : null]; });
const malDessinees = herbiers.flatMap(([b, H]) => H ? Object.entries(H.plantes).filter(([, p]) => !p.svg.startsWith('<svg') || !(p.hauteur_m > 0) || !p.port).map(([id]) => `${b}/${id}`) : [`${b} (pas d'herbier)`]);
verif(!malDessinees.length && herbiers.every(([, H]) => Object.values(H.plantes).some(p => PORTS.touffe.includes(p.port))), 'chaque lieu a son herbier : ' + herbiers.map(([b, H]) => `${b} ${H ? Object.keys(H.plantes).length : 0} plantes (${H ? [...new Set(Object.values(H.plantes).map(p => p.port))].join(', ') : ''})`).join(' ; ') + (malDessinees.length ? ` ; mal : ${malDessinees.slice(0, 5).join(', ')}` : ''));
const taille = ['index.json', ...lieux.flatMap(b => [`biomes/${b}.json`, `silhouettes/${b}.json`, `herbier/${b}.json`])].reduce((s, f) => s + fs.statSync(path.join(JEU, 'donnees', f)).size, 0);
verif(taille < 4e6, `le tout pèse ${Math.round(taille / 1024)} Ko (moins de 4 Mo)`);

// le monde test (donnees/tireur.json, outils/tireur.js) : des créatures tirées par le tireur, pas des lignées d'Orvane. S'il est
// là : chacune porte un plan de corps dans les mots de Lisière (une forme du jeu, ses réglages, ses organes, sa robe), ses
// proportions sont celles des bêtes d'Orvane (aucun réglage hors de ce que porte une lignée de la même forme), il se joue (des
// proies, des chasseurs de nuit) et l'export web l'emporte. Ses époques (l'histoire que le tireur a déroulée, à quelques
// moments) : chacune se joue, et ses bêtes sont aussi complètes que celles d'aujourd'hui ; une lignée née depuis l'époque d'avant
// y a un ancêtre
if (fs.existsSync(path.join(JEU, 'donnees/tireur.json'))) {
  const T = lireJ('donnees/tireur.json'), tx = T.lieu?.taxons || [], Ft = faune({ taxons: tx }, 'tireur');
  const FORMES_JEU = ['quadrupede', 'bipede', 'oiseau', 'serpent'], REGLAGES = ['long', 'haut', 'cou', 'tete', 'queue'], med = v => [...v].sort((x, y) => x - y)[Math.floor(v.length / 2)];
  const canon = {}, vus = new Set();
  for (const l of lieux) for (const t of lireJ(`donnees/biomes/${l}.json`).taxons || []) {
    const c = t.plan?.corps; if (!c?.forme || vus.has(t.id)) continue; vus.add(t.id);
    for (const k of REGLAGES) if (Number.isFinite(c[k])) ((canon[c.forme] = canon[c.forme] || {})[k] = canon[c.forme][k] || []).push(c[k]);
  }
  // (les époques, la plus ancienne d'abord ; aujourd'hui, ce sont les bêtes du lieu)
  const EP = (T.epoques || []).map(e => ({ a: e.il_y_a, nom: e.nom, tx: e.il_y_a ? e.taxons || [] : tx })), toutes = EP.filter(e => e.a).flatMap(e => e.tx).concat(tx);
  const incompletes = toutes.filter(t => { const c = t.plan?.corps; return !FORMES_JEU.includes(c?.forme) || REGLAGES.some(k => !Number.isFinite(c[k])) || !Array.isArray(c.organes) || !c.tegument
    || !['robe', 'sombre', 'ventre', 'oeil'].every(k => c.couleurs?.[k]?.length === 3) || !c.tireur?.plan || !Array.isArray(c.tireur?.os) || !c.tireur?.mesures; }).map(t => t.id);
  const hors = toutes.flatMap(t => { const c = t.plan.corps, o = canon[c.forme] || {}; return REGLAGES.filter(k => o[k] && (c[k] < Math.min(...o[k]) - 1e-6 || c[k] > Math.max(...o[k]) + 1e-6)).map(k => `${t.id} ${k} ${c[k]}`); });
  const formes = {}; for (const t of tx) formes[t.plan.corps.forme] = (formes[t.plan.corps.forme] || 0) + 1;
  verif(tx.length >= 12 && !incompletes.length && T.index?.biomes?.[0]?.id === 'tireur' && T.lieu?.biome?.id === 'tireur' && Object.keys(T.herbier?.plantes || {}).length > 0,
    `le monde test du tireur : ${tx.length} créatures (graines ${(T.tireur?.graines || []).join(', ')}), chacune traduite en plan de corps de Lisière (${Object.entries(formes).map(([f, k]) => `${k} ${f}`).join(', ')}), un décor (${T.tireur?.decor}) et son herbier`
    + (incompletes.length ? ` ; incomplètes : ${incompletes.slice(0, 6).join(', ')}` : ''));
  // (la tête, les pattes et le cou : là où le squelette du tireur s'écartait le plus du trait de Lisière)
  const Q = tx.filter(t => t.plan.corps.forme === 'quadrupede').map(t => t.plan.corps), ecarts = ['tete', 'haut', 'cou'].map(k => [k, med(Q.map(c => c[k])), med(canon.quadrupede?.[k] || [0])]);
  verif(!hors.length && Q.length >= 6 && ecarts.every(([, a, b]) => Math.abs(a - b) <= 0.2),
    `ses proportions sont celles des bêtes d'Orvane : aucun réglage hors de ce que porte une lignée de la même forme ; chez ses ${Q.length} quadrupèdes, la médiane ` +
    ecarts.map(([k, a, b]) => `${k} ${a.toFixed(2)} (Orvane ${b.toFixed(2)})`).join(', ') + (hors.length ? ` ; hors : ${hors.slice(0, 6).join(', ')}` : ''));
  verif(Ft.proies_jour.length >= 3 && Ft.chasseurs_nuit.length >= 1 && /donnees\/\*\.json/.test(lire('export_presets.cfg')) && fs.statSync(path.join(JEU, 'donnees/tireur.json')).size < 3e5,
    `il se joue (${Ft.proies_jour.length} proies de jour, ${Ft.chasseurs_nuit.length} chasseurs de nuit), l'export web l'emporte, il pèse ${Math.round(fs.statSync(path.join(JEU, 'donnees/tireur.json')).size / 1024)} Ko`);
  // (ses époques)
  const injouables = EP.filter(e => { const F = faune({ taxons: e.tx }, 'tireur'); return !F.proies_jour.length || !F.chasseurs_nuit.length; }).map(e => e.nom);
  // (le corps d'une bête : son plan de corps, sans ce que « tireur » garde pour mémoire, qui porte la date)
  const corps = t => JSON.stringify({ ...t.plan.corps, tireur: null, masse: t.plan.masse_kg });
  let orphelines = 0, nees = 0, changees = 0, restees = 0;
  for (let i = 1; i < EP.length; i++) {
    const avant = new Map(EP[i - 1].tx.map(t => [t.id, t]));
    for (const t of EP[i].tx) {
      const x = t.plan.corps.tireur, hier = avant.get(t.id);
      if (hier) { restees++; if (corps(hier) !== corps(t)) changees++; }
      else { nees++; if (!(x.ancetres || []).some(q => avant.has(q.id))) orphelines++; }
    }
  }
  const datees = EP.every(e => e.tx.every(t => t.plan.corps.tireur.il_y_a === e.a && Number.isFinite(t.plan.corps.tireur.lignee)));
  verif(EP.length >= 3 && EP[EP.length - 1].a === 0 && EP.every((e, i) => !i || e.a < EP[i - 1].a) && !injouables.length && datees && nees >= 3 && !orphelines && changees >= 0.5 * restees,
    `il se joue à ${EP.length} époques (${EP.map(e => `${e.nom} : ${e.tx.length} créatures`).join(' ; ')}) ; d'une époque à la suivante, ${changees} lignées sur ${restees} changent de corps, et les ${nees} qui naissent ont leur ancêtre parmi les bêtes d'avant` +
    (injouables.length ? ` ; injouables : ${injouables.join(', ')}` : '') + (orphelines ? ` ; ${orphelines} sans ancêtre` : ''));
  // (la conduite : le profil que le réseau de comportement de Stan tire pour chaque lignée — Fourretout, trois-corps/
  // reseau-comportement.js ; outils/tireur.js le porte dans plan.comportement, scripts/profil.gd le joue)
  const VOC = { heures: ['nuit', 'nuit et crépuscule', 'crépuscule', 'toute heure', 'jour et crépuscule', 'jour'], social: ['solitaire', 'couple', 'famille', 'harde', 'meute', 'colonie'],
    refuge: ['course', 'terrier', 'arbre', 'eau', 'immobile', 'défense', 'envol', 'groupe', 'couvert'], quete: ['broute', 'cueille', 'fouille', 'affût', 'approche', 'poursuite', 'chasse en vol', 'pêche', 'charogne', 'sonde', 'nectar', 'creuse'],
    territoire: ['aucun', 'domaine marqué', 'territoire défendu'], face: ['fuit', 'menace', 'attaque'] };
  const HEURES = { nuit: 'nocturne', 'nuit et crépuscule': 'nocturne', 'crépuscule': 'crepusculaire', 'toute heure': 'crepusculaire', 'jour et crépuscule': 'diurne', jour: 'diurne' };
  const sansProfil = toutes.filter(t => { const c = t.plan?.comportement; return !c || Object.entries(VOC).some(([k, v]) => !v.includes(c[k])) || !(c.fuite_m > 0) || !(Array.isArray(c.croise) && c.croise[0] >= 1 && c.croise[1] >= c.croise[0]); }).map(t => t.nom);
  // (un profil qui tient debout : l'heure du jeu est celle du profil ; pas d'envol sans ailes ; un brouteur ne chasse pas)
  const CHASSE = ['affût', 'approche', 'poursuite', 'chasse en vol', 'pêche'];
  const bancales = toutes.filter(t => { const c = t.plan?.comportement || {}, p = t.plan; return HEURES[c.heures] !== p.activite || (c.refuge === 'envol' && !(p.locomotion || []).includes('vol')) || (p.regime === 'herbivore' && CHASSE.includes(c.quete)); }).map(t => t.nom);
  let memes = 0, suivies = 0;
  for (let i = 1; i < EP.length; i++) { const avant = new Map(EP[i - 1].tx.map(t => [t.id, t]));
    for (const t of EP[i].tx) { const h = avant.get(t.id); if (!h) continue; suivies++; if (h.plan.comportement?.refuge === t.plan.comportement?.refuge && h.plan.comportement?.quete === t.plan.comportement?.quete) memes++; } }
  // (celles que le jeu joue, à toute heure)
  const Fh = faune({ taxons: tx.map(t => ({ ...t, plan: { ...t.plan, activite: 'crepusculaire' } })) }, 'tireur'), jouees = [...Fh.proies_jour, ...Fh.chasseurs], compte = k => { const m = {}; for (const t of jouees) m[t.plan.comportement?.[k]] = (m[t.plan.comportement?.[k]] || 0) + 1; return Object.entries(m).sort((x, y) => y[1] - x[1]).map(([q, v]) => `${v} ${q}`).join(', '); };
  verif(!sansProfil.length && !bancales.length && suivies > 0 && memes >= 0.7 * suivies && new Set(jouees.map(t => t.plan.comportement.refuge)).size >= 3,
    `chaque créature porte un profil de conduite (${toutes.length} sur ${toutes.length}), qui tient debout (l'heure du jeu est la sienne, pas d'envol sans ailes, un brouteur ne chasse pas) ; d'une époque à la suivante, ${memes} lignées sur ${suivies} gardent leur refuge et leur quête ; ` +
    `aujourd'hui, chez les ${jouees.length} que le jeu joue : ${compte('refuge')} ; ${compte('quete')} ; ${compte('face')} ; ${compte('social')}` + (sansProfil.length ? ` ; sans profil : ${sansProfil.slice(0, 5).join(', ')}` : '') + (bancales.length ? ` ; bancales : ${bancales.slice(0, 5).join(', ')}` : ''));
  // (les cerveaux des lignées : scripts/cerveau.gd, donnees/cerveaux.json, faits par outils/cerveaux.js) : un par proie (de jour ou
  // de nuit) et par époque, sous la clé « lignée@il y a » ; chacun avec son cerveau évolué, et sa note dans l'arène
  const ceF = path.join(JEU, 'donnees/cerveaux.json');
  if (fs.existsSync(ceF)) {
    const ce = JSON.parse(fs.readFileSync(ceF, 'utf8'));
    const proiesDe = (txs) => faune({ taxons: txs.map(t => ({ ...t, plan: { ...t.plan, activite: 'crepusculaire' } })) }, 'tireur').proies_jour;
    const attendues = new Map();
    for (const e of EP) for (const t of proiesDe(e.tx)) attendues.set(`${t.id}@${e.a}`, t);
    const gdC = lire('scripts/cerveau.gd'), compter = nom => ((gdC.match(new RegExp('const ' + nom + ' := \\[([^\\]]*)\\]')) || [])[1] || '').split(',').filter(z => z.trim()).length;
    const nIn = compter('ENTREES'), nOut = compter('INTENTIONS');
    const L = Object.entries(ce.lignees || {});
    const mauvais = L.filter(([k, v]) => !attendues.has(k) || !v.evolue || Object.entries(v).some(([q, w]) => !['imite', 'herite', 'evolue'].includes(q) || w.n_in !== nIn || w.n_out !== nOut
      || !Array.isArray(w.poids) || w.poids.length !== w.n_h * w.n_in + w.n_h + w.n_out * w.n_h + w.n_out || !w.poids.every(Number.isFinite) || !w.controle));
    const manquent = [...attendues.keys()].filter(k => !ce.lignees[k]);
    const jouent = L.filter(([, v]) => v.evolue && v.evolue.joue !== false).length;
    const herites = L.filter(([, v]) => v.herite).length;
    verif(L.length > 0 && nIn >= 10 && nOut >= 3 && !mauvais.length && !manquent.length,
      `chaque proie du monde test, à chaque époque, a son cerveau (donnees/cerveaux.json : ${L.length} sur ${attendues.size}, à la taille du réseau du jeu — ${nIn} entrées, ${nOut} intentions) ; ` +
      `${herites} partent du cerveau de leur lignée ou de leurs ancêtres à l'époque d'avant ; ${jouent} font mieux que le profil dans l'arène, et le jeu les leur donne` +
      (mauvais.length ? ` ; mauvais : ${mauvais.slice(0, 5).map(m => m[0]).join(', ')}` : '') + (manquent.length ? ` ; sans cerveau : ${manquent.slice(0, 5).join(', ')}${manquent.length > 5 ? '…' : ''}` : ''));
  }
}

console.log("4. L'application qu'on installe");
const presets = lire('export_presets.cfg');
verif(/progressive_web_app\/enabled=true/.test(presets) && /progressive_web_app\/orientation=1/.test(presets) && /progressive_web_app\/ensure_cross_origin_isolation_headers=false/.test(presets),
  "l'export web en fait une application qu'on installe (une PWA), à l'horizontale");
const horsLigne = (presets.match(/progressive_web_app\/offline_page="res:\/\/([^"]+)"/) || [])[1];
verif(horsLigne && fs.existsSync(path.join(JEU, horsLigne)), `sa page hors ligne existe (${horsLigne})`);
const dimensions = f => { const b = fs.readFileSync(path.join(JEU, f)); return b.toString('ascii', 1, 4) === 'PNG' ? [b.readUInt32BE(16), b.readUInt32BE(20)] : null; };
const ICONES = { 'lisiere-192.png': 192, 'lisiere-512.png': 512, 'lisiere-masquable-192.png': 192, 'lisiere-masquable-512.png': 512, 'lisiere-apple-180.png': 180 };
const mal = Object.entries(ICONES).filter(([f, t]) => !fs.existsSync(path.join(JEU, 'application', f)) || String(dimensions('application/' + f)) !== String([t, t]));
verif(!mal.length, `ses ${Object.keys(ICONES).length} icônes sont là, à leur taille (application/, outils/icone.gd)` + (mal.length ? ` ; mal : ${mal.map(m => m[0]).join(', ')}` : ''));
verif(['ecran-titre.jpg', 'ecran-nuit.jpg'].every(f => fs.existsSync(path.join(JEU, 'application', f))) && /viewBox="40 96 432 432"/.test(lire('icon.svg')) && /config\/icon="res:\/\/icon\.svg"/.test(projet),
  "ses images pour la fenêtre d'installation, et l'icône du projet (icon.svg, outils/icone.js)");

console.log(`\n${ok ? 'tout passe' : 'ÉCHEC'}`); process.exit(ok ? 0 : 1);
})().catch(e => { console.error('banc :', e); process.exit(1); });
