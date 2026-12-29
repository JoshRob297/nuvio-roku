# Integracion Fase 6D: diseno de mapeo de episodios

Fecha: 2026-12-29
Rama: `JoshRob297/feat-episode-mapping` (worktree `menhaden`, base `JoshRob297/nuvio-roku-integration` `c14e942c`, contiene `2cb25ead`)
Documento tecnico: `docs/PHASE6D_EPISODE_MAPPING.md`
Alcance: investigacion y diseno; sin codigo de produccion, sin tests, sin TV fisica, sin push/PR.

---

## Resumen de entrega

- **Diseno completo** en `docs/PHASE6D_EPISODE_MAPPING.md`:
  - problema y ejemplos (anime split, numeracion absoluta, especiales, peliculas, emision vs DVD,
    ambiguedad diaria);
  - algoritmo y puntos de integracion exactos de NuvioTVSmart 1.3.8 (nucleo puro, servicios Trakt y
    MDBList/TMDB, cache/TTL, repositorio de episodios add-on, enriquecimiento de ficha);
  - estado actual verificado del fork Roku con archivo:linea;
  - diseno propuesto `components/core/EpisodeMap.brs` + `EpisodeMapCache.brs` + `TrackMap.brs` (solo
    Tasks), cache JSON con TTL/tope, presupuesto HTTP, manejo offline y puntos de integracion;
  - fases 6D-1 (MVP Trakt), 6D-2 (MDBList/TMDB, ratings, ficha, diagnostico) y 6D-3 opcional Simkl;
  - pruebas `brs-node`, checklist de TV, riesgos y recomendacion.
- **Hallazgos clave:**
  - NuvioTVSmart tiene el mapeo desde 1.3.8: `episodeMapping.js`, `traktEpisodeMappingService.js`,
    `mdbListEpisodeMappingService.js`, `addonEpisodeListRepository.js` y
    `detailWatchedEnrichmentService.js`. Usa titulo normalizado -> fecha con ventana 60 h y vecino ->
    mismo numero -> ancla +/-30 -> indice.
  - El fork Roku no tiene ningun mapeo (`episodeMapping`/`remap` inexistentes en `components/`):
    scrobble (`Account.brs:71-106`), marcar visto (`RatingsSync.brs:142-240`), playback/historial
    remoto (`Track.brs:82-214`) y calificaciones (`RatingsSync.brs:17-140`) usan `season/episode` del
    add-on sin traducir.
  - La nube Nuvio del fork no devuelve datos de mapeo; sus RPC solo manejan
    `content_id/content_type/video_id/season/episode` (`Account.brs:1250-1375`). El mapeo debe ser
    local y aplicarse solo en el borde Trakt/MDBList; Nuvio conserva numeracion local/add-on.
  - Simkl no esta cubierto por el mapeo de 1.3.8; queda fuera del MVP y se propone investigacion 6D-3.
- **Recomendacion:** portar en dos pasos. 6D-1 (Trakt + nucleo puro + cache, ~800-1000 LOC de
  produccion) es acotado, sin UI ni cambios cloud, y resuelve scrobble/marcar visto/resume/NextUp de
  anime partido con Trakt; ejecutarlo como siguiente tarea de tracking despues del smoke TV de 5C/6B.
  No portar todo 1.3.8 de una vez; 6D-2 cubre MDBList/TMDB, calificaciones y ficha enriquecida.

## Verificacion

Solo se agregaron estos dos documentos. No se modifico codigo, tests, locales ni XML; por ser un
cambio exclusivamente de documentacion no se ejecuto `npm run ci` en esta iteracion.
