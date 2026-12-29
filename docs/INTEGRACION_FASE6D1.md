# Integracion Fase 6D-1: mapeo de episodios Trakt (MVP)

- **Rama:** `JoshRob297/feat-episode-map-trakt`
- **Base:** `JoshRob297/nuvio-roku-integration` en `e8c23e80` (5A-6E + Fase 7).
- **Diseno:** `docs/PHASE6D_EPISODE_MAPPING.md` y `docs/PHASE6D1_TRAKT_MAPPING.md`.
- **Alcance:** mapeo addon<->Trakt en scrobble, marcar visto/no visto, playback/historial remoto y
  NextUp; sin UI, sin i18n, sin cambios al contrato nube Nuvio, sin TV fisica, sin push/PR.

## 1. Archivos

**Nuevos**
- `components/core/EpisodeMap.brs` — nucleo puro (normalizacion, fechas, estructura, crosswalk,
  fingerprint, pack/unpack).
- `components/core/EpisodeMapCache.brs` — adaptador Store de `episodes_cache` y `epmap_cache`
  (TTL, topes, poda idempotente, fallback Cinemeta 1/8s).
- `components/TrackMap.brs` — resolver Trakt (fetch seasons, parseo, cache, presupuesto, logs).
- `tests/test_episode_map.brs` — 126 verificaciones puras.
- `tests/test_track_map.brs` — 120 verificaciones de cache/resolver con mocks.
- `docs/PHASE6D1_TRAKT_MAPPING.md`, `docs/INTEGRACION_FASE6D1.md`.

**Modificados**
- `components/tasks/MetaTask.brs` — guarda `episodes_cache` de series con videos validos.
- `components/Playback.brs` — scrobble incluye `metaId`, `videoId`, `episodeTitle`,
  `episodeLabel`.
- `components/Account.brs` — `Scrobble_Send` mapea solo Trakt (fail-closed); `NextUp_Fresh`
  prefiere `episodes_cache` antes de Cinemeta.
- `components/RatingsSync.brs` — `Watch_Push`/`Watch_Body` mapean body por target (solo Trakt);
  MDBList/Simkl intactos; devuelve `mapped`/`skipped`.
- `components/Track.brs` — `Track_PlaybackEntry` y `Track_History` resuelven Trakt->addon;
  `Track_Refresh` aplica presupuesto; `Trakt_Get` acepta timeout parametrizado.
- `components/tasks/AccountTask.xml` — agrega `EpisodeMap.brs`, `EpisodeMapCache.brs`,
  `TrackMap.brs`.
- `components/tasks/MetaTask.xml` — agrega `EpisodeMap.brs`, `EpisodeMapCache.brs`.
- `components/tasks/PartyTask.xml` y `components/tasks/ServerTask.xml` — incluyen `EpisodeMap.brs`,
  `EpisodeMapCache.brs`, `Track.brs` y `TrackMap.brs` para cerrar el scope de `Account.brs`
  compartido (sin BS1140).
- `tests/run.js` — registra las 2 suites nuevas.

`components/MainScene.xml` permanece con 16 scripts y no se agregaron claves i18n.

## 2. Comportamiento resultante

- Escrituras Trakt (scrobble y watch push/del): usan `EpMap_AddonToProvider`; solo envian
  `same`/`unchanged`/`mapped` con `conf` distinto de `index`. Si el mapeo es `unavailable` o
  `conf=index` no se envia a Trakt y se registra `epmap trakt skip reason=...` (maximo 12 lineas por
  task). Simkl y MDBList siguen recibiendo la numeracion add-on original.
- Lecturas Trakt (playback en curso e historial): usan `EpMap_ProviderToAddon`; si hay mapeo
  confirmado (`conf != index`) usan `s/e` y `videoId` add-on (`mapped.v`); si no, conservan la
  numeracion original del proveedor.
- `NextUp_Fresh` usa la lista compacta de `episodes_cache` (con nombre/poster/background de la
  serie guardados como campos opcionales) y solo cae al lote Cinemeta cuando falta cache.
- Presupuesto en `Track_Refresh`: 2 fetches nuevos en perfil `low`, 3 en `mid`/`high`; cache hit y
  cache negativa vigente no gastan cupo.
- Sin red: `unavailable` con cache negativa de 2 min; no bloquea playback ni otros targets.

## 3. Verificacion exacta

Comando ejecutado (sin `NUVIO_CONFIG_FILE`):

```
unset NUVIO_CONFIG_FILE; npm run ci
```

Resultado: **OK**.

| Etapa | Resultado |
|---|---|
| `bsc` (`npm run lint`) | 0 errores; 54 warnings BSLINT preexistentes (0 en archivos nuevos) |
| `npm run bs1140` | BS1140 actuales: 0 (baseline 0); otros errores bsc: 0; gate OK |
| `npm run lint:style` (`bslint`) | 0 errores (warnings preexistentes) |
| `npm test` estaticos | 6/6: locale 11 archivos / 1395 claves consistentes; ids XML 54 componentes / 445 usos / 0 colisiones; grafo scripts 54 XML sin BS1140; fase 3A 0 `<Video>` / 0 `uiAct` / 0 `Flush` fuera de Store; fase 3B `MainScene.xml` 16 scripts; empaquetado 1,435,169 bytes (1.37 MiB) < 4 MiB y overlay OK |
| `npm test` suites | 28 suites, 2243 verificaciones OK (nuevas: `test_episode_map.brs` 126, `test_track_map.brs` 120) |
| `npm run package` | `dist/nuvio-roku.zip`: 1435169 bytes (1.37 MiB), 381 archivos, overlay repo 478 bytes |

`npm run ci` termino con exit code 0.

## 4. Riesgos y limites conocidos

- **MDBList/TMDB no mapeado (6D-2):** scrobble, watch push, playback e historial MDBList siguen
  enviando/leyendo numeracion add-on; el diseno completo usa TMDB con atajo por conteos de
  temporada.
- **Calificaciones sin mapear (6D-2):** `Rate_Send`/`Rate_Load` siguen con numeracion directa para
  Trakt/MDBList.
- **Simkl sin mapear (6D-3):** sin cambios; queda pendiente investigar su fuente de episodios.
- **Cache de episodios es por dispositivo, no por perfil/idioma:** titulos normalizados pueden
  variar entre perfiles; el matcher usa fecha/estructura/`preferSameNumber` como respaldo y el
  `fp` invalida al cambiar la lista.
- **Listas > 1000 episodios:** se aborta el mapeo y Trakt no recibe escrituras de ese show hasta
  que la lista baje del tope.
- **Series sin cache al marcar visto:** el primer watch push puede resolver via Cinemeta fallback
  (1 req/8s) o fetch Trakt; si no hay id/lista/red, se omite Trakt (fail-closed) y se registra un
  skip acotado.
- **Refresh de episodio nuevo:** limitado a 1 intento/60s por clave; no reemplaza un mapeo positivo
  previo si el fetch falla.
- **Scopes Task:** `PartyTask.xml` y `ServerTask.xml` tambien cargan los scripts de mapeo porque
  incluyen `Account.brs`; no se agrego nada a `MainScene.xml`.
- **Sin prueba en TV fisica:** la validacion funcional de red/Trakt real, memoria y UI queda en el
  checklist de `docs/PHASE6D1_TRAKT_MAPPING.md`.
