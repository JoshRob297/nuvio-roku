# Integracion Fase 7: memory warning y texturas Hero 853x1204 (item 28)

- **Fecha:** 2026-12-29
- **Rama fuente:** `JoshRob297/perf-hero-memory` (`5125fb17`, worktree `/home/sistver/orca/workspaces/nuvio-roku/medusa`)
- **Rama de integracion:** `JoshRob297/nuvio-roku-integration` (worktree `/home/sistver/orca/workspaces/nuvio-roku/nuvio-roku-neon-lead`)
- **Base previa:** `97a8922f`
- **Merge commit:** `3e9e82b8` (`git merge --no-ff 5125fb17`, **0 conflictos**)
- **Fix de integracion:** `6866188a` (`fix(integration): export Details_Reset, sync Hero clamp on profile change and reset hidden pages`)
- **Commits fuente (Fase 7):**
  - `73f1582a` `fix(hero): clamp texture load dims and avoid cachefs poster as hero backdrop (Phase 7)`
  - `938bed7b` `fix(memory): release hidden art, caches and tasks on close, warning and unmount (Phase 7)`
  - `c8afa5ff` `docs(phase7): document memory warning and Hero texture investigation and TV checklist`
  - `6e93545c` `fix(player): let scrobble stop task finish after player unload (Phase 7)`
  - `5125fb17` `docs(phase7): update final CI package size and commit list`
- **Documento detallado:** `docs/PHASE7_MEMORY_HERO.md`

## Resumen

- Causa raiz del `sg.scene.bitmap.big` 853x1204: `Poster_Localize` reemplaza `HDPosterUrl` por `cachefs:/p/<md5>.img` (poster vertical cacheado a resolucion nativa); `heroData` caia a ese `HDPosterUrl` como fondo del Hero, `Img_Sized` no toca rutas `cachefs:` y Hero usaba `scaleToZoom`/1280x720 sin limitar la textura decodificada, por lo que Roku la cargaba a 853x1204 en `Hero/Poster` (bgNext) y `Hero/Poster:backdrop`.
- Causa del `memory warning` con solo 1.4 MB liberados: los caches AA ya estaban acotados/limpiados; el consumo estaba en texturas/artes retenidos por `DetailsScreen` residente (`closeDetails` no lo reseteaba), Hero de Home, paginas/overlays ocultos (`StreamsScreen`, `ListScreen`, `search/discover/library`) y tareas/observers del Player no cancelados al cerrar/cambiar episodio.
- Cambios: helpers puros `Art_*` en `UtilPure.brs` (topes por perfil/UI y resolucion de fondo sin cachefs), clamp `limitSize` en Hero/backdrops/artes grandes, `Hero_Release`/`Details_Reset`/`StreamsScreen.Purge`/`Player_ArtPurge`, limpieza de tareas y observers en `closeDetails`, `Player_Unload`, `PlayerScreen.onUnmount`, `PlayerExtras.Ex_Reset`, y `onMemWarning`/`Memory_TrimHidden` con restauracion del Hero al volver a Home.

## Revision de integracion y correcciones (`6866188a`)

1. **`DetailsScreen.xml` / `DetailsScreen.brs` (critico):** faltaba exportar `<function name="Details_Reset" />` en `DetailsScreen.xml`, por lo que `m.details.callFunc("Details_Reset")` fallaba silenciosamente en `try/catch` al cerrar Details o en `Memory_TrimHidden()`. Se exporto en XML y se completo `Details_Reset()` limpiando `m.chips = invalid`, indices/zona y `m.page.translation = [0, 0]`.
2. **`Hero.brs` (perfil `mid`/`high` + simetria de observers):** `Hero.init()` corre al inflar `MainScene.xml` antes de `DP_Apply(m.global)` en `MainScene.init()`, dejando `backdrop`/`bgNext` clampeados a `low` (`960x540`) incluso en dispositivos `mid`/`high`. Ahora cachea `m.artUi` y re-aplica `Art_ClampNode` en `render()` cuando cambia `Art_ProfileOf(m.global)` (tambien cubre cambios en vivo y downgrade por warning). En `onUnmount()` se agrego `m.bgWait.unobserveField("fire")`.
3. **`MainScene.brs` (`Memory_TrimHidden`, `Hero_RestoreIfNeeded`, `heroData`):**
   - Al limpiar `m.discoverRows.content = invalid` fuera de Discover, ahora detiene `m.discTask`, oculta `m.discoverRows` y reinicia `m.disc.ready = false`, `items = []`, `skip = 0`, `loading = false` (evita volver a Discover en blanco por el guard `if m.disc.ready and sig = m.disc.sig`).
   - Al limpiar `m.searchRows` fuera de Search, detiene `m.searchTask`, oculta `m.searchRows` y limpia `m.lastQuery = ""`.
   - `Memory_TrimHidden()` y `Hero_RestoreIfNeeded()` reconocen tanto `home` como `folder` como paginas con Hero visible (evita borrar el Hero visible al navegar una carpeta y lo restaura al volver de Details/Player).
   - Se elimino la linea redundante `if item.background = "" and Str_Of(meta.background) <> ""` en `heroData()` ya cubierta por `Art_HeroBg`.
4. **`PlayerScreen.brs` (`Player_ArtPurge` y `onUnmount`):** `Player_ArtPurge()` purga todos los fondos/logos/paneles cuando `m.top.visible = false` (durante `Player_Unload`/`onUnmount`, incluso al salir desde pausa/carga/still-watching) y mantiene intactos los contenedores visibles cuando el Player esta abierto durante un `memory warning`. En `onUnmount()` se agrego `m.seekGuard.unobserveField("fire")`.

## Verificacion (post-integracion `6866188a`)

Comando: `unset NUVIO_CONFIG_FILE && npm run ci`

- `bsc --project bsconfig.json`: **0 errores**, **27 advertencias** BSLINT preexistentes (0 nuevas).
- `bs1140`: `BS1140 actuales: 0 (baseline/deuda inicial: 0)`, `Otros errores bsc: 0`, `Gate BS1140 OK (0 errores)`.
- `bslint --project bsconfig.json --lintConfig bslint.json`: **0 errores**, **27 advertencias** BSLINT preexistentes (0 nuevas).
- Estaticos:
  - `locale`: **11 archivos**, **1395 claves** consistentes con `en.json`.
  - `ids XML`: **54 componentes**, **445 usos**, **0 colisiones**.
  - `grafo scripts`: **54 XML**, `UtilPure` sin dependencias, `UtilApp` con `I18n+UtilPure`, sin BS1140 ignorado.
  - `fase 3A estatico`: **0** `<Video>` XML, **0** `uiAct`, **0** `Flush` fuera de `Store.brs`.
  - `fase 3B estatico`: `MainScene.xml` **16 scripts** (`<=16`), **0** `storeFiles`/`storeIndexReady`, i18n particionado.
  - `empaquetado CI (repo Config.brs 478 bytes)`: **378 archivos**, **1421381 bytes** (`1.36 MiB`) `< 4 MiB`.
- Suites `brs-node --no-sg`: **26 suites, 1997 verificaciones, 0 fallos** (`test_phase7.brs`: 50, `test_phase6e.brs`: 117, `test_device_profile.brs`: 113).

## Paquete local TV (NO instalado)

Comando: `NUVIO_CONFIG_FILE=/home/sistver/.config/nuvio-roku/Config.brs npm run package:local`

- **Ruta:** `/home/sistver/orca/workspaces/nuvio-roku/nuvio-roku-neon-lead/dist/nuvio-roku.zip`
- **Tamano:** `1421600` bytes (`1.36 MiB`, `378` archivos, overlay `Config.brs` activo `778` bytes)
- **SHA-256:** `f312654bb2b48af504cd0f052885770fd06cb2fda300577cc10de6aeec5e71a5`
- **Estado:** listo para instalacion en JVC SI32RF por APi (sin push, sin instalacion desde integracion).

## Pendiente en TV

Checklist completo en `docs/PHASE7_MEMORY_HERO.md` seccion 6: sesion larga de 10+ episodios/volver a Home, ausencia de `sg.scene.bitmap.big`, ausencia de `memory warning`, medicion de `Dbg_Mem` inicial vs final, revision visual de Hero/backdrops (incluyendo `folder`, `Discover` y `Search` tras trim/warning), y regresion 5A-6E.

## Riesgos residuales

Ver `docs/PHASE7_MEMORY_HERO.md` seccion 4: sin TV fisica; `limitSize` puede suavizar levemente fondos en `low`; fallback de poster vertical estirado en items no-`tt` sin background; purga de fondos ocultos durante warning; paginas ocultas (`Discover`/`Search`/`Library`) se recargan tras warning/trim; `Ex_OnSecond` no se modifico (cuerpo ya ligero); `reg_library_n3` es escritura async de Store fuera del Render Thread.
