# Integracion Fase Release 0.3.0: Nuviro docs, branding y updater (item 31)

- **Fecha:** 2026-12-29
- **Rama fuente:** `JoshRob297/docs-release-docs` (`61b1a2ca`, worktree `/home/sistver/orca/workspaces/nuvio-roku/wrasse`)
- **Rama de integracion:** `JoshRob297/nuvio-roku-integration` (worktree `/home/sistver/orca/workspaces/nuvio-roku/nuvio-roku-neon-lead`)
- **Base previa:** `4b688b6f` (Fases 0-7 + Fase 6D-1)
- **Merge commit:** `1b6b58f1` (`git merge --no-ff 61b1a2ca`, **0 conflictos**)
- **Fix de integracion:** `6fb5f709` (`fix(integration): confirm Nuviro name, make Config.brs paths portable and fix issue link`)
- **Commits fuente:**
  - `2e098169` `feat(release): brand Nuviro 0.3.0 and point updater to fork`
  - `61b1a2ca` `docs(release): Nuviro fork docs, changelog, key guide and 0.3.0 checklist`
- **Decisiones del owner:** nombre de producto **Nuviro** confirmado; el owner creara y entregara sus claves propias mas adelante. No se construye release final ni se ejecuta push, tag, release ni instalacion en TV.

## 1. Archivos integrados y revisados

**Codigo, manifest y metadatos de release**
- `manifest` — `title=Nuviro`, `major_version=0`, `minor_version=3`, `build_version=0` (sin romper `package:local` ni CI).
- `package.json` y `package-lock.json` — version `0.3.0` (en `package-lock.json` solo cambia `"version"` en raiz y `packages[""]`, sin diffs espurios).
- `components/tasks/UpdateTask.brs` — `Upd_Repo()` devuelve `"JoshRob297/nuvio-roku"`, `Upd_ReleasesUrl()` apunta a `https://api.github.com/repos/JoshRob297/nuvio-roku/releases?per_page=10`, `Upd_Raw()` lee `CHANGELOG*.md` desde el mismo repo (`tag` con fallback `main`), `Upd_ReleaseParts()`/`Upd_PickRelease()` y modo `store` sin regresiones.
- `tests/test_update.brs` — 26 verificaciones (+8 de fork: repo/URL, `v0.3.0` propio no anuncia, upstream `0.2.3` ignorado, `v0.3.1` anuncia con version/tag, respeto a `seenTag`).
- `components/Config.brs` — intacto, vacio (**478 bytes**), 0 secretos; sin archivos de overlay en git.

**Documentacion y configuracion**
- `README.md`, `README.es.md` — docs de fork no oficial bajo GPL-3.0, alcance fiel a Fases 0-7 + 6D-1, limitaciones honestas, guia de sideload y guia de claves propias verificada contra el codigo (`Config_TmdbKey()` sin uso, `Config_MdbClientId()` OAuth Device Code vs `mdbKey` manual, `Config_SimklClientId()` + `app-name=nuviotv-roku`, `Config_NuvioServer()`/`Config_NuvioWeb()` como URLs de servicio no secretas, overlay fuera de git).
- `CHANGELOG.md`, `CHANGELOG.es.md` — seccion `## [0.3.0] - 2026-12-29` agrupada y base `0.2.2` upstream intacta debajo.
- `docs/RELEASE_CONFIG.md`, `docs/RELEASE_0.3.0.md`, `docs/INTEGRACION_FASE_RELEASE.md`.
- `.github/ISSUE_TEMPLATE/config.yml`, `tools/package.mjs`.

## 2. Revision de integracion y correcciones (`6fb5f709`)

1. **Nombre confirmado Nuviro (`README.md`, `README.es.md`, `docs/RELEASE_0.3.0.md`, `docs/RELEASE_CONFIG.md`):** se retiraron las menciones de "nombre provisional / working product name / sujeto a confirmacion" y se actualizo el checklist de `docs/RELEASE_0.3.0.md` (incluyendo la referencia rota a "seccion 7" -> seccion 6, estado de merge `1b6b58f1` y estado de claves pendientes del owner).
2. **Rutas portables sin usuario local (`README.md`, `README.es.md`, `docs/RELEASE_CONFIG.md`, `docs/RELEASE_0.3.0.md`, `tools/package.mjs`):** se reemplazo el path especifico de maquina `/home/sistver/.config/nuvio-roku/Config.brs` por `~/.config/nuvio-roku/Config.brs` / `"$HOME/.config/nuvio-roku/Config.brs"` en documentacion publica y mensaje de ejemplo de `tools/package.mjs`.
3. **Enlace de plantilla de issues (`.github/ISSUE_TEMPLATE/config.yml`):** el enlace de "Install guide / Guia de instalacion" seguia apuntando al repo upstream (`Esmequiinn/NuvioTVSmart-Roku/blob/main/README.md#install`); se actualizo a `https://github.com/JoshRob297/nuvio-roku/blob/main/README.md#install-sideload`.

## 3. Verificacion CI exacta (sin overlay)

Comando ejecutado sobre `6fb5f709` (sin `NUVIO_CONFIG_FILE`):

```bash
unset NUVIO_CONFIG_FILE && npm run ci
```

Resultado: **OK** (exit code 0).

| Etapa | Resultado |
|---|---|
| `bsc` (`npm run lint`) | **0 errores**; 27 warnings BSLINT preexistentes (0 nuevos) |
| `npm run bs1140` | `BS1140 actuales: 0 (baseline/deuda inicial: 0)`; `Otros errores bsc: 0`; `Gate BS1140 OK (0 errores)` |
| `npm run lint:style` (`bslint`) | **0 errores**; 27 warnings BSLINT preexistentes (0 nuevos; 54 combinados en ambos pasos) |
| `npm test` estaticos (6/6) | `locale`: **11 archivos, 1,395 claves** consistentes con `en.json`; `ids XML`: **54 componentes, 445 usos, 0 colisiones**; `grafo scripts`: **54 XML**, `UtilPure` sin dependencias, `UtilApp` con `I18n+UtilPure`, sin BS1140 ignorado; `fase 3A`: **0 `<Video>` XML, 0 `uiAct`, 0 `Flush` fuera de `Store.brs`**; `fase 3B`: `MainScene.xml` **16 scripts (`<=16`)**, **0 `storeFiles`/`storeIndexReady`**, i18n particionado; `empaquetado`: **1,435,592 bytes (1.37 MiB)** < 4 MiB, overlay `Config.brs` OK |
| `npm test` suites (`brs-node --no-sg`) | **28 suites, 2,265 verificaciones, 0 fallos** (`test_update.brs`: **26**) |
| `npm run package` (CI, repo `Config.brs` 478 B) | `dist/nuvio-roku.zip`: **1,435,592 bytes (1.37 MiB)**, **381 archivos**, limite 4 MiB, `Config overlay: repo (components/Config.brs sin secretos, 478 bytes)`, SHA-256 `20b3d128aa47a4aa0f951e645ed1aaf687ba5ef7cf2f87d0b8871de779f6afb7` |

## 4. Pendiente para cerrar release 0.3.0

- **Claves propias de Nuviro del owner** (Trakt OAuth id/secret, Simkl client id y ajuste de `app-name` en `components/Account.brs` si aplica, MDBList Device Code client id, y `Config_NuvioServer()`/`Config_NuvioWeb()` propios si se habilita cuenta Nuvio) en overlay fuera de git (`chmod 600`).
- **Build final de release con overlay propio**: `NUVIO_CONFIG_FILE="$HOME/.config/nuvio-roku/Config.brs" npm run package:local -- --out dist/nuvio-roku.zip` y registro de bytes/SHA-256.
- **Push, PR/merge a `main`, tag anotado `v0.3.0` y GitHub Release** con el asset `dist/nuvio-roku.zip` y verificacion posterior del updater/changelog desde el tag.
