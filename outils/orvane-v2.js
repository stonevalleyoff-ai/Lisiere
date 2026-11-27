// Lisière — LE MONDE DE LA GRAINE 1, COPIÉ D'ORVANE V2 (outils/orvane-v2.js)
// Copie dans donnees/orvane-v2/ l'instantané d'un monde d'Orvane V2 (le prototype, dans le dépôt Fourretout : orvane-v2/), mis au
// contrat orvane-v2/1.0 et validé contre son schéma (orvane-v2/contrat.js). Le jeu le traduit lui-même (scripts/orvane_v2.gd).
//   node outils/orvane-v2.js                                   la graine 1, depuis ../Fourretout/orvane-v2
//   node outils/orvane-v2.js --depuis <dossier orvane-v2> --graine 1 --serie resultats/lot-e
//   node outils/orvane-v2.js --serie resultats/lot-g --graine 1 --nom continent-1     le continent du lot G (contrat 1.1)
'use strict';
const fs = require('fs'), path = require('path');
const a = process.argv.slice(2), arg = (k, d) => { const i = a.indexOf(k); return i >= 0 && a[i + 1] != null ? a[i + 1] : d; };
const depuis = path.resolve(arg('--depuis', path.join(__dirname, '..', '..', 'Fourretout', 'orvane-v2')));
const graine = +arg('--graine', 1), serie = arg('--serie', 'resultats/lot-e'), nomFichier = arg('--nom', `graine-${graine}`);
const contrat = path.join(depuis, 'contrat.js'), fichier = path.join(depuis, serie, `graine-${graine}.json`);
for (const f of [contrat, fichier]) if (!fs.existsSync(f)) { console.error(`introuvable : ${f} (--depuis <le dossier orvane-v2 du dépôt Fourretout>)`); process.exit(1); }
const Ct = require(contrat);
const R = JSON.parse(fs.readFileSync(fichier, 'utf8')), I = Ct.migrer(R.instantane || R), v = Ct.valider(I);
if (!v.ok) { console.error(`l'instantané ne suit pas le contrat ${Ct.VERSION} :\n` + v.erreurs.slice(0, 10).join('\n')); process.exit(1); }
const sortie = path.join(__dirname, '..', 'donnees', 'orvane-v2', `${nomFichier}.json`);
fs.mkdirSync(path.dirname(sortie), { recursive: true });
// (ce que le monde dit de lui-même, pour l'écran-titre et la carte du carnet : la série d'où il vient, son empreinte)
I.source = { serie: `${serie}/graine-${graine}.json`, empreinte: R.meta ? R.meta.empreinte : null, contrat_lu: (R.instantane || R).contrat };
fs.writeFileSync(sortie, JSON.stringify(I));
console.log(`${path.relative(process.cwd(), sortie)} : la graine ${graine}, cycle ${I.cycle}, ${I.lignees.length} lignées, ${I.carte.zones.length} zones (${Ct.VERSION}, ${Math.round(fs.statSync(sortie).size / 1024)} Ko)`);
