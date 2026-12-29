# Fase 6D-1: mapeo de episodios para Trakt (MVP)

- **Rama:** `JoshRob297/feat-episode-map-trakt` (worktree Orca `larvacean`).
- **Base:** `JoshRob297/nuvio-roku-integration` en `e8c23e80` (incluye Fase 5A-6E + Fase 7).
- **Diseno de referencia:** `docs/PHASE6D_EPISODE_MAPPING.md`.
- **Alcance:** solo Trakt. MDBList/TMDB, calificaciones (`Rate_Send`/`Rate_Load`) y Simkl quedan
  fuera y se documentan como 6D-2 / 6D-3.

## 1. Arquitectura

### 1.1 Nucleo puro: `components/core/EpisodeMap.brs`

Sin `L()`, IO/HTTP/UI, regex ni estado de red. Entradas normalizadas
`{s, e, t, v, a}` (temporada, episodio, titulo normalizado, videoId, aired segundos UTC).

| Funcion | Uso |
|---|---|
| `Ep_NormTitle(raw)` | Minusculas, solo `a-z`/`0-9`, colapsa espacios, recorta a 80; cache local de 512. |
| `Ep_TitleUseful(norm)` | Rechaza vacio y titulos genericos `episode N` / `ep N` / `e N` por tokens. |
| `Ep_ParseAiredSec(text)` | `YYYY-MM-DD` (medianoche UTC) o ISO con hora y zona `Z`/`+HH:MM`/`-HH:MM`; aritmetica civil a segundos; 0 si invalida. |
| `Ep_EntriesFromVideos(videos)` | Filtra `s>0, e>0`, normaliza titulo, parsea `released`, dedup por `videoId` o `s:e`, ordena por `s,e`, tope de lectura 1001 para detectar exceso. |
| `Ep_SeasonCounts`, `Ep_SameStructure`, `Ep_SameSeasonNumbers` | Mapa temporada->conteo, comparacion exacta y comparacion solo de claves de temporada. |
| `Ep_BuildCrosswalk(addon, provider, preferSameNumber)` | Construye una vez `{same, a2p, p2a, stats}`. |
| `Ep_MapAddonToProvider(cw, s, e, videoId, title)` | Add-on -> proveedor; `{status, s, e, conf, v}`. |
| `Ep_MapProviderToAddon(cw, s, e, title)` | Proveedor -> add-on con `v` del add-on si existe. |
| `Ep_Fingerprint(entries)` | djb2 31-bit en hex (8 chars) sobre cantidad y pares `s,e`. |
| `Ep_CacheKey(provider, showId, fpAddon)` | `provider + "|" + showId + "|" + fpAddon`. |
| `Ep_PackCrosswalk` / `Ep_UnpackCrosswalk` | Serializa/valida solo tablas minimas `a2p`/`p2a` (conf codes `t/a/s/n/i`). |
| `Ep_MAX_ENTRIES()` | 1000 entradas por lista; si se excede el mapeo devuelve `unavailable`. |

**Orden de matching (`Ep_BuildCrosswalk`)** identico al diseno/upstream:

1. Titulo normalizado util que coincide con **exactamente un** episodio destino (`conf=title`).
2. Fecha confirmada: coincidencia unica en ventana de 60 h en ambos sentidos y con vecino
   `index-1`/`index+1` correspondiente (`conf=airdate`).
3. `preferSameNumber` (solo si `Ep_SameSeasonNumbers`): mismo `s:e` existe en destino (`conf=same`).
4. Ancla al confirmado mas cercano en +/-30 y desplaza indice (`conf=anchor`).
5. Fallback por indice ordenado (`conf=index`, baja confianza).

**Reverso:** `p2a` conserva identidad cuando el add-on ya tiene ese `s:e` exacto (regla upstream:
`resolveTraktToAddon` no toca series alineadas) y usa el inverso del cruce para el resto.

**Resultados:** `{status, s, e, conf, v}` con `status` en `same` / `unchanged` / `mapped` /
`unavailable`. `unchanged` cubre peliculas y `season <= 0` o `episode <= 0` (sin red ni cache).
`mapped` con `conf=index` es solo baja confianza: escrituras lo rechazan, lecturas conservan el
numero original del proveedor.

### 1.2 Cache Store: `components/core/EpisodeMapCache.brs`

Solo Tasks. Usa `St_ReadFile`/`St_WriteFile`; no usa `St_HotFile`, Registry ni `Flush`.

**`episodes_cache`** (lista del add-on, escrito por `MetaTask` al construir el meta de serie con
videos validos): TTL 7 dias, tope 16 series y ~200 KB, escritura condicional solo si cambia el
`fp` o expira. Formato compacto:

```
{ v: 1, order: ["tt0434665"], items: { "tt0434665": {
    at, exp, fp, imdb, tmdb,
    n, p, b,                       // nombre/poster/background opcionales para NextUp
    eps: [[s, e, t, v, a], ...]    // t <= 60 chars, v <= 120 chars
} } }
```

Busqueda por `metaId`, `imdb` o `tmdb:`/`tmdbId`; fallback Cinemeta
`GET https://v3-cinemeta.strem.io/meta/series/{tt}.json` (timeout 8000 ms) solo si falta la
cache, limitado a 1 peticion cada 8 s por task; lo descargado se guarda igual en `episodes_cache`.

**`epmap_cache`** (mapeo por `provider|showId|fpAddon`): TTL 14 dias, tope 16 entradas y ~256 KB,
negativos 2 min (`exp = now + 120`). Entrada positiva guarda `{v, at, exp, provider, show, fp,
fpProvider, same, a2p, p2a}`; `same:true` pesa casi nada (mapas vacios). Escritura idempotente y
poda por expiracion y `at` mas antiguo. Archivo corrupto se reinicia a `{items:{}, order:[]}`.

### 1.3 Resolver Trakt: `components/TrackMap.brs`

Solo `AccountTask` (y tasks que comparten `Account.brs`, ver seccion 5).

- `EpMap_EnsureCrosswalk(provider, metaId, imdb, tmdb, force)` resuelve/crea la entrada de
  `epmap_cache`.
- `EpMap_AddonToProvider(...)` / `EpMap_ProviderToAddon(...)` envuelven el nucleo puro y aplican
  cache, presupuesto y refresh.
- `EpMap_ParseTraktSeasons(json)` parsea `seasons[].episodes[]` (`number`, `season`, `title`,
  `first_aired`) con tope 1000; temporada 0/especiales se ignoran.
- `EpMap_FetchTrakt(integ, showId)` usa `Trakt_Get(path, integ, 10000)` (renueva 401 via
  `Trakt_Renew`) contra:
  `GET https://api.trakt.tv/shows/{id}/seasons?extended=full,episodes`.
- Show id acepta IMDb `tt...`/`imdb:tt...` o Trakt numerico `trakt:<id>`.
- `Ep_SameStructure` verdadero -> guarda entrada `same:true` (mapas vacios) y devuelve `same`.
- Si no, `Ep_BuildCrosswalk(addon, provider, Ep_SameSeasonNumbers(addon, provider))`.
- Si un episodio consultado no esta en `a2p`/`p2a`, se permite un refresh forzado como maximo una
  vez cada 60 s por clave (`at`); un fallo de refresh conserva la entrada positiva previa (no la
  reemplaza por negativo).
- Sin id valido -> `unchanged` (`reason=no_id`); sin lista add-on -> `unavailable` (`no_addon`);
  fallo de red/HTTP/JSON/vacio/limite -> `unavailable` y negativo 2 min.
- Logs acotados (maximo 12 por task): `epmap trakt skip reason=<motivo>`; nunca imprime tokens ni
  URLs con query.

### 1.4 Presupuesto de red

`EpMap_BudgetStart`/`EpMap_BudgetEnd` se ejecutan en `Track_Refresh`. El limite sale de
`Perf_Profile()`: **2 shows nuevos por refresco en `low`**, **3 en `mid`/`high`**. Un cache hit
(positivo o negativo vigente) no consume presupuesto ni hace red; un fetch consumido agota cupo y
los shows restantes quedan sin mapear en ese ciclo (`reason=budget`, sin cache negativa, se
reintentan en el siguiente refresco). Fuera de `Track_Refresh` (scrobble/watch push) el mapeo se
resuelve para el show unico de la operacion con la misma cache y throttles.

## 2. Integracion

1. **`MetaTask.brs`** guarda `episodes_cache` al final de `execute`, tras `Str_CleanDeep`, solo
   para series con `videos` validos; deriva `tmdbId` de `origId` si TMDB no lo puso. No bloquea el
   hilo de UI (corre en Task).
2. **`Playback.brs` (`scrobble`)** agrega `metaId`, `videoId`, `episodeTitle` y `episodeLabel` a
   `task.params` sin quitar las claves existentes.
3. **`Account.brs` (`Scrobble_Send`)** separa body por proveedor:
   - Trakt: `EpMap_AddonToProvider("trakt", ...)`; envia solo `same`/`unchanged`/`mapped` con
     `conf != index`; si `unavailable` o `index` no envia y registra skip. Peliculas y
     `season <= 0` pasan sin mapeo.
   - Simkl y MDBList: mismo body y numeracion original que antes.
4. **`RatingsSync.brs` (`Watch_Push`/`Watch_Body`)** construye body por target. Para Trakt mapea
   cada episodio; si es `unavailable` o `conf=index` omite ese episodio solo para Trakt (si el body
   queda vacio no hay POST). MDBList/Simkl siguen recibiendo los `trackops` sin cambios; `trackops`
   se limpia igual y el resultado agrega contadores `mapped`/`skipped`.
5. **`Track.brs`**
   - `Track_PlaybackEntry`: para filas Trakt resuelve Trakt->add-on antes de `videoId`/etiqueta;
     usa `mapped.v` del cache add-on si existe y conserva `remoteId`; si no hay mapeo confirmado
     deja la numeracion original.
   - `Track_History`: recolecta filas Trakt, las ordena por `watched_at` descendente (para que el
     presupuesto priorice lo reciente) y resuelve Trakt->add-on antes de `Track_MarkSeen`; sin
     mapeo confirmado conserva la numeracion original.
   - `Track_Refresh`: envuelve el refresco con `EpMap_BudgetStart()`/`EpMap_BudgetEnd()`.
   - `Trakt_Get` acepta `timeoutMs` opcional (default 20000); TrackMap pide 10000.
6. **`Account.brs` (`NextUp_Fresh`)**: usa `EpMap_AddonRecord(sd.id, sd.id, "", false)` (solo
   cache, sin red) para la lista de episodios y metadata de la serie; si no hay cache cae al lote
   Cinemeta existente. Elimina hasta 6 GET a Cinemeta por refresco cuando la serie ya fue abierta.
7. **XML**: `AccountTask.xml` y `MetaTask.xml` agregan `EpisodeMap.brs` y `EpisodeMapCache.brs`;
   `AccountTask.xml` agrega `TrackMap.brs` (MetaTask no lo incluye). `MainScene.xml` sigue con
   **16 scripts** y sin claves i18n nuevas. El contrato Nuvio cloud (`Account.brs` RPC sync,
   `watchops`) no cambia: sigue en numeracion local/add-on.

## 3. Fail-closed y limites

| Caso | Escritura Trakt | Lectura UI |
|---|---|---|
| `same` / `unchanged` | Envia numeracion original | Numeracion original |
| `mapped` + `title/airdate/same/anchor` | Envia `s/e` mapeados | Usa `s/e` y `v` add-on |
| `mapped` + `index` | **No envia** (`skip reason=index`) | Conserva original del proveedor |
| `unavailable` (sin addon/red/vacio/limite/budget) | **No envia** con motivo acotado | Conserva original |
| Pelicula / `s<=0` / `e<=0` | Passthrough sin red | Passthrough |

- Sin red/timeout/429/5xx: negativo 2 min, sin bloquear playback ni otros proveedores.
- Listas > 1000 episodios o JSON invalido: `unavailable`, no se guarda lista parcial.
- Cache corrupta: se descarta y reconstruye; no hay locks, dos Tasks escriben el mismo JSON
  idempotente.
- `Videos`/especiales `S0` se excluyen del mapeo y no desplazan temporadas.
- **Fuera de alcance 6D-1 (pendiente 6D-2/6D-3):** MDBList via TMDB (conteos/temporadas, mapeo
  addon<->TMDB), calificaciones Trakt/MDBList (`Rate_Send`/`Rate_Load`), enriquecimiento de vistos
  remotos en ficha y Simkl/TVDB. MDBList/Simkl conservan su comportamiento actual sin traduccion.

## 4. Pruebas

- `tests/test_episode_map.brs` (126 verificaciones): normalizacion, titulos genericos, fechas
  ISO/fecha/offset/invalidas, `Ep_EntriesFromVideos`, estructura, fixture anime upstream
  `tt0434665` addon `[20,346,50]` vs Trakt `[366,50]` (addon `S2E1` -> Trakt `S1E21`, reverso con
  `v`), titulo unico/ambiguo/pedido, fecha confirmada con vecino, fecha aislada, ancla, diarios con
  `preferSameNumber`/indice, conteos distintos, `same`, especiales/peliculas no-op, indice fuera de
  rango, limite 1000, fingerprint/cache key/pack-unpack.
- `tests/test_track_map.brs` (120 verificaciones): cache `episodes_cache` (busqueda por
  metaId/imdb/tmdb/, TTL, idempotencia, corrupto, poda 16 y bytes, fallback Cinemeta 1/8s), parser
  Trakt (vacio/invalido/limite), resolver addon<->Trakt con cache hit 0 HTTP, `same` casi vacio,
  negativo 2 min y reintento, sin id/sin addon, refresh de episodio nuevo 1/60s, presupuesto
  low=2/high=3 y log acotado.
- Sin red ni IO real (mocks de `St_ReadFile`/`St_WriteFile`/`St_Integrations`/`Http_FetchJson`/
  `Trakt_Get`).

## 5. Nota de scopes Task

`Account.brs` tambien se incluye en `PartyTask.xml` y `ServerTask.xml` (comparten funciones Nuvio).
Para mantener el cierre de scope sin BS1140 y sin tocar el contrato, esos dos XML de Task incluyen
ademas `EpisodeMap.brs`, `EpisodeMapCache.brs`, `Track.brs` y `TrackMap.brs`. `MetaTask.xml` solo
incluye `EpisodeMap.brs` + `EpisodeMapCache.brs`; `MainScene.xml` no cambia (16 scripts).

## 6. Checklist de TV (manual, pendiente)

- [ ] Con Trakt conectado y anime de temporada dividida: marcar visto add-on `S2E1`; comprobar en
      Trakt que quedo como el episodio Trakt correspondiente (`S1E21` en el fixture) y no `S2E1`.
- [ ] Reproducir `S2E1` completo y verificar scrobble `start`/`pause`/`stop` en Trakt sin progreso
      en episodio equivocado.
- [ ] Poner progreso manual en Trakt en `S1E21`; refrescar `nuvioProgress` y ver en Continuar
      viendo / ficha la entrada add-on `S2E1` con resume al tiempo correcto.
- [ ] Terminar `S2E1` y comprobar que "Siguiente episodio" avanza al `S2E2` del add-on.
- [ ] Historial remoto Trakt con varios episodios divididos: NextUp elige el siguiente episodio
      real (no uno visto ni uno futuro).
- [ ] Modo avion/sin red: el reproductor no se bloquea; scrobble/marca no corrompen; al volver la
      red se resuelve y cachea sin loops de reintento.
- [ ] TV low-end (perfil `low`): abrir ficha de serie de ~366 episodios, marcar visto y reabrir;
      sin freeze ni pico de memoria; segunda operacion usa cache (0 peticiones de episodios).
- [ ] Reiniciar el canal: `episodes_cache`/`epmap_cache` persisten y siguen validos con TTL; no se
      duplican entradas ni crecen sin tope.
- [ ] Series ya alineadas (`same`): no se altera numeracion ni se piden peticiones extra tras la
      primera resolucion.
- [ ] MDBList y Simkl siguen funcionando como antes (sin mapeo); peliculas y especiales pasan tal
      cual; logs sin tokens ni URLs con query.
