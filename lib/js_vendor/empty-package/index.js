// TL;DR : paquet volontairement vide, utilisé dans les "resolutions" de
// package.json pour remplacer `@parcel/watcher`, afin que Yarn n'ajoute plus
// `node-gyp` (et ses dépendances) à cause de lui.
//
// Détail :
// `@parcel/watcher` contient un `binding.gyp` sans script `install`, donc Yarn
// Berry lui ajoute implicitement `node-gyp`. Or on n'en a pas besoin : c'est
// une dépendance optionnelle de `sass` (mode watch uniquement ; Sass retombe
// sur `chokidar`, en pur JS). Le code natif n'est jamais compilé.
//
// `fsevents` (optionnel, macOS, via `playwright`) tire aussi `node-gyp`, mais
// on ne le remplace PAS : Yarn applique toujours son patch de compatibilité à
// `fsevents`, et le checksum de ce patch sur un `link:` n'est pas
// reproductible (il change à chaque calcul), ce qui fait échouer
// `yarn install --immutable` en CI (YN0018). `node-gyp` reste donc dans
// yarn.lock via `fsevents`, mais n'est jamais installé hors macOS ; sa
// dépendance `tar` est forcée en version 8 via "resolutions".
//
// À supprimer (avec la "resolution") si `sass` ne dépend plus de
// `@parcel/watcher`. L'avertissement Yarn YN0072 (`--preserve-symlinks`) est
// sans conséquence ici.
module.exports = {};
