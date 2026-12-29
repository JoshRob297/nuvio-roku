# Release 0.3.0 - Nuviro (checklist)

Fecha objetivo: 2026-12-29
Repo: `JoshRob297/nuvio-roku`
Base de integracion: `JoshRob297/nuvio-roku-integration` en `4b688b6f`
Rama de documentacion/release: `JoshRob297/docs-release-docs`
Nombre de producto: **Nuviro** (confirmado por el owner)

Regla: integrado en `JoshRob297/nuvio-roku-integration` (merge `1b6b58f1`, 0 conflictos); no se hace build final de release, push, tag, release ni PR hasta que el owner entregue sus claves propias y autorice publicar. Las casillas sin marcar requieren accion del owner o del lead.

## 1. Estado de casillas

- [x] Nombre **Nuviro** confirmado por el owner y aplicado en `manifest` (`title=Nuviro`), `README.md`, `README.es.md`, `CHANGELOG.md`/`CHANGELOG.es.md`, `package.json` y docs de release (ver seccion 6 como referencia de puntos de branding).
- [x] Version `0.3.0` en `manifest` (`major_version=0`, `minor_version=3`, `build_version=0`), `package.json` (`0.3.0`) y `package-lock.json` (`0.3.0`).
- [x] Updater apuntando al repo del fork: `components/tasks/UpdateTask.brs` (`Upd_Repo() = "JoshRob297/nuvio-roku"`, `Upd_ReleasesUrl()`), con tests puros actualizados (`tests/test_update.brs`, 26 verificaciones en `test_update.brs`).
- [x] `CHANGELOG.md` y `CHANGELOG.es.md` con seccion `## [0.3.0] - 2026-12-29` agrupada (Fases 0-7 y 6D-1), y `0.2.2` upstream como base debajo.
- [x] `README.md` y `README.es.md` reescritos como docs de fork (alcance, limitaciones, sideload, claves propias, build/test, creditos GPL-3.0).
- [x] `docs/RELEASE_CONFIG.md` ampliado con guia de claves propias, obtencion, seguridad y politica de overlay propio del fork.
- [x] CI local sin overlay: `unset NUVIO_CONFIG_FILE; npm run ci` -> exit 0 (ver seccion 3).
- [x] `components/Config.brs` del repo sigue vacio (478 bytes) y sin secretos; overlay fuera de git.
- [ ] **Claves propias de Nuviro generadas por el owner** (BLOQUEANTE para release publica): el owner confirmo que creara las claves propias de Nuviro y las pasara despues (apps OAuth propias de Trakt, Simkl y MDBList, y `Config_NuvioServer()`/`Config_NuvioWeb()` propios si se habilita cuenta Nuvio). Hoy existe `~/.config/nuvio-roku/Config.brs` (778 bytes, 0600) pero **no esta certificado como credenciales propias del fork** (documentacion previa la describe como copia del upstream); no usarlo para el release publico. Ver `docs/RELEASE_CONFIG.md`.
- [ ] **Build local final con overlay propio**: ejecutar `npm run package:local` con el overlay certificado del owner y registrar bytes/SHA-256.
- [ ] **SHA-256 y bytes del zip de release** registrados en notas/reporte (pendiente del build con overlay propio).
- [ ] **Commit de docs/version/updater** en rama de integracion/main (mergeado en `JoshRob297/nuvio-roku-integration` en `1b6b58f1` con 0 conflictos; faltan push y merge/PR a `main` autorizados).
- [ ] **Tag anotado `v0.3.0`** creado y pusheado al repo del fork (pendiente, no ejecutado por worker).
- [ ] **Release de GitHub** `v0.3.0` con notas y asset `dist/nuvio-roku.zip` (pendiente, no ejecutado por worker).
- [ ] **Verificacion de updater/tag tras publicar** (pendiente): confirmar que la API de releases del fork devuelve `v0.3.0`, que `CHANGELOG.md` en el tag contiene `[0.3.0]` y que un build 0.3.0 no se autoanuncia el propio release.
- [ ] **Visibilidad/fuente GPL**: el codigo fuente esta en este repo con `LICENSE` GPL-3.0 y atribucion; confirmar al publicar que el repo del fork es accesible publicamente para cumplir GPL-3.0 (o entregar fuente correspondiente).

## 2. Detalle de cambios de release incluidos

- `manifest`: `title=Nuviro`, `major_version=0`, `minor_version=3`, `build_version=0`.
- `package.json` / `package-lock.json`: version `0.3.0`, descripcion de fork.
- `components/tasks/UpdateTask.brs`: `Upd_Repo()` devuelve `JoshRob297/nuvio-roku`; `Upd_ReleasesUrl()` centraliza la URL de la API de releases; `Upd_Raw` usa el mismo repo para `CHANGELOG.md`/`CHANGELOG.es.md`.
- `tests/test_update.brs`: +8 verificaciones (repo/URL del fork, `v0.3.0` propio no anuncia, releases upstream 0.2.3 ignorados, `v0.3.1` si anuncia con version/tag, respeto a `seenTag`). Total `test_update.brs`: 26.
- `README.md`, `README.es.md`, `CHANGELOG.md`, `CHANGELOG.es.md`, `docs/RELEASE_CONFIG.md`, `docs/RELEASE_0.3.0.md`.

Sin cambios en logica de producto fuera de manifest/branding/updater. `components/Config.brs` sin tocar (478 bytes). Sin cambios en `MainScene.xml` (sigue con 16 scripts). Sin secretos reales en git.

## 3. Evidencia CI local (sin overlay)

Comando exacto:

```bash
unset NUVIO_CONFIG_FILE && npm ci --ignore-scripts && npm run ci
```

Resultado en la rama de trabajo (exit 0):

- `npm run lint` (`bsc --project bsconfig.json`): **0 errores**, 27 warnings BSLINT preexistentes.
- `npm run bs1140`: `BS1140 actuales: 0 (baseline/deuda inicial: 0)`, `Otros errores bsc: 0`, `Gate BS1140 OK (0 errores)`.
- `npm run lint:style` (`bslint`): **0 errores**, 27 warnings preexistentes.
- `npm test` estaticos:
  - `locale`: 11 archivos, 1,395 claves consistentes con `en.json`.
  - `ids XML`: 54 componentes, 445 usos, 0 colisiones.
  - `grafo scripts`: 54 XML, `UtilPure` sin dependencias, `UtilApp` con I18n+UtilPure, sin BS1140 ignorado.
  - `fase 3A estatico`: 0 `<Video>` XML, 0 `uiAct`, 0 `Flush` fuera de `Store.brs`.
  - `fase 3B estatico`: `MainScene.xml` 16 scripts, 0 `storeFiles`/`storeIndexReady`, i18n particionado.
  - `empaquetado`: `1,435,592` bytes (1.37 MiB) < 4 MiB, overlay `Config.brs` OK.
- `npm test` suites `brs-node --no-sg`: **28 suites, 2,265 verificaciones, 0 fallos** (`test_update.brs`: 26).
- `npm run package`: `dist/nuvio-roku.zip`, **381 archivos**, **1,435,592 bytes (1.37 MiB)**, limite 4 MiB, `Config overlay: repo (components/Config.brs sin secretos, 478 bytes)`.

## 4. Comandos exactos para cerrar la release (cuando el owner apruebe)

### 4.1 Confirmar overlay propio y build

```bash
# 1. Revisar sin imprimir valores que el overlay es propio y tiene permisos 0600
stat -c '%a %s %n' "$HOME/.config/nuvio-roku/Config.brs"
git status --short   # components/Config.brs no debe aparecer modificado

# 2. Build local fail-closed con overlay propio
unset NUVIO_CONFIG_FILE
export NUVIO_CONFIG_FILE="$HOME/.config/nuvio-roku/Config.brs"
npm run package:local -- --out dist/nuvio-roku.zip

# 3. Registrar integridad y tamano del asset
sha256sum dist/nuvio-roku.zip | tee dist/nuvio-roku.zip.sha256
stat -c '%s bytes' dist/nuvio-roku.zip

# 4. Asegurar que el overlay no quedo en git ni en el repo
git status --short
git diff -- components/Config.brs   # debe estar vacio
```

El zip de release debe pesar menos de 4 MiB y contener `manifest`, `components/Config.brs` (sustituido por el overlay propio en memoria, sin imprimir claves), `web/`, `locale/`, `images/`, `assets/` y `source/`. No commitear `dist/` (esta en `.gitignore`).

### 4.2 Merge, push y tag (solo con autorizacion del owner)

```bash
# Desde la rama de integracion ya actualizada con este trabajo
git checkout JoshRob297/nuvio-roku-integration
git merge --no-ff JoshRob297/docs-release-docs -m "docs(release): Nuviro 0.3.0 docs, branding, updater and tests"
unset NUVIO_CONFIG_FILE && npm ci --ignore-scripts && npm run ci

git push origin JoshRob297/nuvio-roku-integration
# Abrir/mergear PR a main segun flujo del fork; luego en main:
git checkout main
git pull --ff-only origin main
git tag -a v0.3.0 -m "Nuviro 0.3.0"
git push origin v0.3.0
```

Si el repo del fork usa `main` como rama por defecto, el tag `v0.3.0` debe apuntar al commit que ya incluye `CHANGELOG.md` con `## [0.3.0] - 2026-12-29` y el `manifest` en `0.3.0`; el updater descarga `CHANGELOG.md` desde `raw.githubusercontent.com/JoshRob297/nuvio-roku/v0.3.0/CHANGELOG.md`.

### 4.3 Crear la release de GitHub

```bash
# Notas = seccion 0.3.0 del changelog (sin arrastrar 0.2.2) + integridad del asset
sed -n '/^## \[0.3.0\]/,/^## \[0.2.2\]/{/^## \[0.2.2\]/d;p}' CHANGELOG.md > /tmp/nuviro-0.3.0-notes.md
printf '\nBuild sideload con credenciales propias de Nuviro. GPL-3.0. Fork no oficial de Nuvio TV para Roku basado en Esmequiinn/NuvioTVSmart-Roku.\nAsset: nuvio-roku.zip (%s bytes)\nSHA-256: %s\n' \
  "$(stat -c '%s' dist/nuvio-roku.zip)" \
  "$(cut -d' ' -f1 dist/nuvio-roku.zip.sha256 | head -1)" >> /tmp/nuviro-0.3.0-notes.md

gh release create v0.3.0 dist/nuvio-roku.zip \
  --repo JoshRob297/nuvio-roku \
  --title "Nuviro 0.3.0" \
  --notes-file /tmp/nuviro-0.3.0-notes.md
```

### 4.4 Verificar updater y tag

```bash
# Release visible en la API que consume UpdateTask
gh api 'repos/JoshRob297/nuvio-roku/releases?per_page=10' \
  --jq '.[] | {tag_name, name, draft, prerelease, assets: [.assets[].name]}'

# Changelog accesible desde el tag (Upd_Raw usa esta ruta)
curl -fsSL https://raw.githubusercontent.com/JoshRob297/nuvio-roku/v0.3.0/CHANGELOG.md \
  | grep -n '^## \[0.3.0\]'

# Verificar que el zip descargado coincide con el build local
gh release download v0.3.0 --repo JoshRob297/nuvio-roku --pattern nuvio-roku.zip --dir /tmp/nuviro-release-check
sha256sum /tmp/nuviro-release-check/nuvio-roku.zip dist/nuvio-roku.zip
```

Criterios de aceptacion del updater:

- `tag_name` es `v0.3.0`; `name` contiene `0.3.0` (p. ej. `Nuviro 0.3.0`); `draft=false`.
- Un canal instalado 0.3.0 no muestra aviso (local 0.3.0 no es menor que 0.3.0).
- Un canal 0.3.0 solo muestra aviso cuando exista una release del fork con version mayor (p. ej. `v0.3.1`); releases del upstream (`Esmequiinn/NuvioTVSmart-Roku`) no se consultan ni se anuncian.
- El titulo del release debe ser semver-friendly o el `tag_name` debe ser semver (`v0.3.0`) para `Upd_ReleaseParts`/`Upd_SemverParts`.

### 4.5 Verificar que no se filtro el overlay

```bash
git log origin/main..HEAD --name-only   # no debe listar Config.brs ni dist/
git show v0.3.0:components/Config.brs | wc -c   # debe ser 478 bytes (version vacia del repo)
```

## 5. Riesgos y notas del updater

- `UpdateTask` consulta `https://api.github.com/repos/JoshRob297/nuvio-roku/releases?per_page=10` y lee `CHANGELOG.md`/`CHANGELOG.es.md` desde el tag o `main` de ese mismo repo. Si el repo se renombra, hay que actualizar `Upd_Repo()` y `tests/test_update.brs`.
- El updater ignora releases `draft`; respeta `seen` (tag ya visto) y solo avisa si la version es mayor que `roAppInfo.GetVersion()` (`0.3.0`).
- `Upd_Raw` hace fallback a `main`; si el tag no tuviera changelog, intenta `main`. Mantener `CHANGELOG.md` actualizado en `main`.
- El modo `store` (`m.top.store=true`) no aplica a Nuviro (sin edicion de tienda); no se cambio su logica.
- Los textos internos de la UI y locales aun dicen "Nuvio TV" en algunas cadenas (p. ej. aviso "Nuvio TV se actualizó"); se dejan por compatibilidad con upstream y no afectan la URL del updater.

## 6. Puntos de branding (referencia si se renombra en el futuro)

Puntos donde esta centralizado el nombre de producto:

1. `manifest` -> `title=` (nombre que muestra Roku).
2. `README.md` y `README.es.md` -> titulo y primera linea/descripcion.
3. `CHANGELOG.md` / `CHANGELOG.es.md` -> encabezado y seccion `[0.3.0]`.
4. `package.json` -> `description` (el `name` tecnico `nuvio-roku` y el repo se pueden mantener para no romper updater/CI).
5. `docs/RELEASE_CONFIG.md` y `docs/RELEASE_0.3.0.md` -> menciones de producto y comandos de release (titulo de release/tag `v0.3.0` no depende del nombre).
6. Updater: `Upd_Repo()` en `components/tasks/UpdateTask.brs` y el test de URL en `tests/test_update.brs` solo si cambia el nombre del repo de GitHub.

No hace falta renombrar archivos `*.brs`, ids de Store (`nuviotv`), `Config_*`, ni `nuvio-roku.zip`, para conservar compatibilidad de datos y CI. Una busqueda global de `Nuvio TV`/`Nuviro` permite localizar los textos de marca; no tocar la atribucion legal a Nuvio/upstream en README/CHANGELOG/LICENSE.
