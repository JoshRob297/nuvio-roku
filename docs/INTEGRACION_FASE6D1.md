# Integracion Fase 6D-1: mapeo de episodios Trakt (MVP, item 29)

- **Fecha:** 2026-12-29
- **Rama fuente:** `JoshRob297/feat-episode-map-trakt` (`2d41ef38`, worktree `/home/sistver/orca/workspaces/nuvio-roku/larvacean`)
- **Rama de integracion:** `JoshRob297/nuvio-roku-integration` (worktree `/home/sistver/orca/workspaces/nuvio-roku/nuvio-roku-neon-lead`)
- **Base previa:** `e8c23e80` (Fase 5A-6E + Fase 7)
- **Merge commit:** `4b19b8c4` (`git merge --no-ff 2d41ef38`, **0 conflictos**)
- **Fix de integracion:** `71b5586a` (`fix(integration): preserve cached crosswalk indexes, throttle persistence and prune keepKey (Phase 6D-1)`)
- **Commits fuente (Fase 6D-1):**
  - `65d4c84c` `feat(core): add pure episode mapping core and compact cache`
  - `9f0b4feb` `feat(track): map Trakt episodes for scrobble, history and continue watching`
  - `600c2b32` `test(episode-map): cover mapping core, cache and Trakt resolver`
  - `2d41ef38` `docs(episode-map): document Phase 6D-1 Trakt mapping and integration`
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
- `tests/test_track_map.brs` — 134 verificaciones de cache/resolver con mocks (120 base + 14 de integracion).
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

## 2.5 Revision de integracion y correcciones (`71b5586a`)

1. **`TrackMap.brs` (critico, aliasing `m.stCache` en `Store.brs`):** en `EpMap_EnsureCrosswalk`, tras fallar un refresh forzado se mutaba `cached.at = now` en sitio antes de llamar `EpMap_CachePut(key, cached, now)`. En el `Store.brs` real de Roku, `St_ReadFile("epmap_cache")` devuelve la misma referencia de `m.stCache` dentro de la ventana de 1500 ms en Task, por lo que `FormatJson(old) = FormatJson(entry)` daba siempre verdadero y nunca persistia el nuevo `at` a disco (rompiendo el throttle de 60 s entre Tasks). Ahora clona `cached` en un AA nuevo (`kept`) antes de actualizar `at` y conserva tambien entradas positivas `same: true` si falla el refresh.
2. **`EpisodeMap.brs` + `TrackMap.brs` (paridad cache hit vs miss + memo low-end):** `Ep_UnpackCrosswalk` omitia `se`, `v2se` y `revTitleIdx`, haciendo que la resolucion por `videoId` y por titulo reverso funcionara solo en cache miss. Se extrajo `Ep_AttachAddonIndex(cw, addon)` (puro, sin engordar JSON) para adjuntarlos al desempaquetar usando `rec.entries` ya cargado, y se agrego memo por Task `m.epmapUnpack` (tope 8, invalidado en `EpMap_CachePut` y `EpMap_BudgetStart`/`End`) para evitar desempaquetar mapas de ~416 episodios repetidamente por cada episodio de la misma serie en `Track_History`/`Watch_Body`.
3. **`TrackMap.brs` (`EpMap_AddonToProvider` en refresh `same`):** se alineo la rama `rst = "same"` tras refresh forzado para validar `refreshed.addonKeys.DoesExist(s:e)` igual que en la ruta normal.
4. **`EpisodeMapCache.brs` (`keepKey` en poda):** `EpMap_PruneEpisodes` y `EpMap_PruneMaps` ahora reciben `keepKey` opcional y lo pasan a `EpMap_OldestKey(items, keepKey)` para no expulsar la entrada recien escrita en empates de timestamp.
5. **`Track.brs` (`Track_PlaybackEntry` y `Track_History`):** ahora pasan `Str_Any(show.ids.tmdb)` como 4o parametro (`tmdb`) a `EpMap_ProviderToAddon` para encontrar series guardadas en `episodes_cache` con clave TMDB.
6. **`tests/test_track_map.brs`:** +14 verificaciones nuevas cubriendo cache hit con `v2se`/`revTitleIdx`, persistencia de `at` en refresh fallido simulando `St_ReadFile` con referencia compartida (`m.stCache`) y poda con empate de timestamp.

## 3. Verificacion exacta (post-integracion `71b5586a`)

Comando ejecutado (sin `NUVIO_CONFIG_FILE`):

```
unset NUVIO_CONFIG_FILE && npm run ci
```

Resultado: **OK** (exit code 0).

| Etapa | Resultado |
|---|---|
| `bsc` (`npm run lint`) | **0 errores**; 27 warnings BSLINT preexistentes (0 nuevos) |
| `npm run bs1140` | `BS1140 actuales: 0 (baseline/deuda inicial: 0)`; `Otros errores bsc: 0`; `Gate BS1140 OK (0 errores)` |
| `npm run lint:style` (`bslint`) | **0 errores**; 27 warnings BSLINT preexistentes (0 nuevos; 54 combinados en ambos pasos) |
| `npm test` estaticos | 6/6: `locale` 11 archivos / 1395 claves consistentes con `en.json`; `ids XML` 54 componentes / 445 usos / 0 colisiones; `grafo scripts` 54 XML sin BS1140 ignorado; `fase 3A` 0 `<Video>` / 0 `uiAct` / 0 `Flush` fuera de `Store.brs`; `fase 3B` `MainScene.xml` 16 scripts (`<=16`), 0 `storeFiles`/`storeIndexReady`, i18n particionado; `empaquetado` 1,435,596 bytes (1.37 MiB) < 4 MiB y overlay `Config.brs` OK |
| `npm test` suites (`brs-node --no-sg`) | **28 suites, 2257 verificaciones, 0 fallos** (`test_episode_map.brs`: 126, `test_track_map.brs`: 134) |
| `npm run package` (CI, repo `Config.brs` 478 B) | `dist/nuvio-roku.zip`: **1435596 bytes** (`1.37 MiB`), **381 archivos**, limite 4 MiB |

## 3.5 Paquete local TV (NO instalado)

Comando: `NUVIO_CONFIG_FILE=/home/sistver/.config/nuvio-roku/Config.brs npm run package:local`

- **Ruta:** `/home/sistver/orca/workspaces/nuvio-roku/nuvio-roku-neon-lead/dist/nuvio-roku.zip`
- **Tamano:** `1435815` bytes (`1.37 MiB`, `381` archivos, overlay `Config.brs` activo `778` bytes)
- **SHA-256:** `01cf9c4b1a3e2f12c7a8e90a7881e515572b3d60bb2dc007cc9f8bb8706c36c0`
- **Estado:** listo para prueba en JVC SI32RF (sin push, sin instalacion en TV desde integracion).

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
- **Titulos en `NextUp_Fresh` desde `episodes_cache`:** `episodes_cache` guarda titulos normalizados (`a-z/0-9`, minusculas, sin signos/acentos) y omite miniatura por episodio; cuando `NextUp_Fresh` sirve desde cache, la etiqueta del proximo episodio muestra ese titulo normalizado y sin thumbnail de episodio (compromiso compacto del MVP; al caer a Cinemeta conserva titulo/thumbnail originales).
- **Sin prueba en TV fisica:** la validacion funcional de red/Trakt real, memoria y UI queda en el
  checklist de `docs/PHASE6D1_TRAKT_MAPPING.md` seccion 6.
