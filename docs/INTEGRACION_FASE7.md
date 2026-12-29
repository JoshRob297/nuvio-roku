# Integracion Fase 7: memory warning y texturas Hero 853x1204 (item 28)

- **Fecha:** 2026-12-29
- **Rama:** `JoshRob297/perf-hero-memory` (worktree `/home/sistver/orca/workspaces/nuvio-roku/medusa`)
- **Base:** `97a8922f` (`JoshRob297/nuvio-roku-integration`)
- **Commits de codigo/pruebas:**
  - `73f1582a` `fix(hero): clamp texture load dims and avoid cachefs poster as hero backdrop (Phase 7)`
  - `938bed7b` `fix(memory): release hidden art, caches and tasks on close, warning and unmount (Phase 7)`
  - `6e93545c` `fix(player): let scrobble stop task finish after player unload (Phase 7)`
- **Documento detallado:** `docs/PHASE7_MEMORY_HERO.md`

## Resumen

- Causa raiz del `sg.scene.bitmap.big` 853x1204: `Poster_Localize` reemplaza `HDPosterUrl` por `cachefs:/p/<md5>.img` (poster vertical cacheado a resolucion nativa); `heroData` caia a ese `HDPosterUrl` como fondo del Hero, `Img_Sized` no toca rutas `cachefs:` y Hero usaba `scaleToZoom`/1280x720 sin limitar la textura decodificada, por lo que Roku la cargaba a 853x1204 en `Hero/Poster` (bgNext) y `Hero/Poster:backdrop`.
- Causa del `memory warning` con solo 1.4 MB liberados: los caches AA ya estaban acotados/limpiados; el consumo estaba en texturas/artes retenidos por `DetailsScreen` residente (`closeDetails` no lo reseteaba), Hero de Home, paginas/overlays ocultos (`StreamsScreen`, `ListScreen`, `search/discover/library`) y tareas/observers del Player no cancelados al cerrar/cambiar episodio.
- Cambios: helpers puros `Art_*` en `UtilPure.brs` (topes por perfil/UI y resolucion de fondo sin cachefs), clamp `limitSize` en Hero/backdrops/artes grandes, `Hero_Release`/`Details_Reset`/`StreamsScreen.Purge`/`Player_ArtPurge`, limpieza de tareas y observers en `closeDetails`, `Player_Unload`, `PlayerScreen.onUnmount`, `PlayerExtras.Ex_Reset`, y `onMemWarning`/`Memory_TrimHidden` con restauracion del Hero al volver a Home.

## Verificacion

`unset NUVIO_CONFIG_FILE; npm run ci`:

- `bsc`: 0 errores, 27 advertencias preexistentes.
- `bs1140`: 0 errores (`Gate BS1140 OK`).
- `bslint`: 0 errores, 27 advertencias preexistentes.
- Estaticos: locale 11/1395, ids XML 54/445/0, grafo scripts 54 XML, fase 3A OK (0 Video XML, 0 uiAct, 0 Flush fuera de Store), fase 3B OK (`MainScene.xml` 16 scripts), empaquetado 1421088 bytes (1.36 MiB).
- Suites: 26 suites, 1997 verificaciones, 0 fallos (`test_phase7.brs`: 50).

## Pendiente en TV

Checklist completo en `docs/PHASE7_MEMORY_HERO.md` seccion 6: sesion larga de 10+ episodios/volver a Home, ausencia de `sg.scene.bitmap.big`, ausencia de `memory warning`, medicion de `Dbg_Mem` inicial vs final y revision visual de Hero/backdrops.

## Riesgos residuales

Ver `docs/PHASE7_MEMORY_HERO.md` seccion 4: sin TV fisica; `limitSize` puede suavizar levemente fondos en `low`; fallback de poster vertical estirado en items no-`tt` sin background; purga de fondos ocultos durante warning; paginas ocultas se recargan tras warning; `Ex_OnSecond` no se modifico (cuerpo ya ligero); `reg_library_n3` es escritura async de Store fuera del Render Thread.
