// TL;DR : paquet volontairement vide, utilisé dans les "resolutions" de
// package.json pour remplacer `@parcel/watcher` et `fsevents`, afin que Yarn
// n'ajoute plus `node-gyp` (et ses ~40 dépendances, dont `tar`) à yarn.lock.
//
// Détail :
// Ces deux paquets contiennent un `binding.gyp` sans script `install`, donc
// Yarn Berry leur ajoute implicitement `node-gyp`. Or on n'en a pas besoin :
//   - `@parcel/watcher` est une dépendance optionnelle de `sass` (mode watch
//     uniquement ; Sass retombe sur `chokidar`, en pur JS).
//   - `fsevents` est une dépendance optionnelle de `playwright` (macOS only).
// Le code natif n'était jamais compilé : `node-gyp` n'était que dans le lockfile.
//
// Écartés : forcer `tar` 8 en gardant `node-gyp` (garde ~40 paquets inutiles),
// ou un paquet vide publié sur npm (dépendance externe de plus).
//
// À supprimer (avec les 2 "resolutions") si `sass` et `playwright` n'en
// dépendent plus. L'avertissement Yarn YN0072 (`--preserve-symlinks`) est
// sans conséquence ici.
module.exports = {};
