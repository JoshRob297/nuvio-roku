# Fase 6D: diseno de mapeo de episodios entre proveedores

- **Rama:** `JoshRob297/feat-episode-mapping` (worktree Orca `menhaden`).
- **Base:** `JoshRob297/nuvio-roku-integration` en `c14e942c` (contiene `2cb25ead`, tip de integracion al abrir la tarea; incluye Fase 5C-2).
- **Referencia de lectura:** `/tmp/opencode/nvts` (NuvioTVSmart, clon shallow; la funcion se introdujo en 1.3.8 y sigue igual en 1.3.11).
- **Alcance de esta iteracion:** solo investigacion y diseno. Cero cambios de codigo de produccion, cero tests nuevos, sin TV fisica, sin push ni PR.
- **Documento anexo:** `docs/INTEGRACION_FASE6D.md`.

---

## 1. Que problema resuelve

Cada proveedor numera los episodios de una serie a su manera. El fork Roku usa la lista de episodios de
los add-ons/Cinemeta como fuente canonica para la ficha, el reproductor, "Seguir viendo" y el historial
local; pero envia y lee episodios de Trakt, MDBList y Simkl con ese mismo par `season/episode` sin
traducirlo. Cuando dos catalogos no coinciden, todo lo que cruza la frontera proveedor queda desalineado:

- **Scrobble**: se marca como visto/escuchado el episodio equivocado en el proveedor.
- **Marcar visto/no visto** (individual, temporada o anteriores): escribe en el episodio equivocado o
  crea un episodio inexistente.
- **Continuar viendo / siguiente episodio**: el progreso remoto o el historial remoto se interpreta con
  numeracion que no corresponde a la lista del add-on; el "siguiente" salta o repite capitulos.
- **Resume**: una entrada remota con `videoId` de proveedor no encuentra el episodio en la lista local.

### 1.1 Ejemplos concretos

1. **Anime con temporada partida (add-on vs Trakt/TMDB)**
   - Add-on: temporada 1 con 12 episodios y temporada 2 con 12 episodios.
   - Trakt/TMDB: una sola temporada de 24 episodios.
   - Add-on `S2E1` debe escribirse en Trakt/TMDB como `S1E13`; al leer, Trakt/TMDB `S1E13` debe
     mostrarse como add-on `S2E1`.
   - Caso de prueba que usa NuvioTVSmart: add-on `[20, 346, 50]` frente a Trakt `[366, 50]` para
     `tt0434665`; add-on `S2E1` se convierte en Trakt `S1E21`
     (`traktEpisodeMappingService.test.mjs:88-115`). El comentario de `episodeMapping.js:2-3` resume el
     caso TMDB `S1E35` = add-on `S2E11`.
2. **Numeracion absoluta vs por temporada**
   - Un add-on puede listar el episodio 25 de un anime como `S1E25`, mientras el proveedor lo tiene como
     `S2E1` (temporada 1 de 24 + temporada 2). Ordenar la serie completa y emparejar por titulo/fecha
     resuelve el caso; el fallback por indice lo resuelve solo si no falta ningun episodio.
3. **Especiales (`S0`) y videos (`S<0`)**
   - Los especiales suelen tener numeracion propia o no existir en el proveedor. NuvioTVSmart los
     excluye del mapeo (`episodeMapping.js:61-62`), por lo que no cuentan en el indice ni desplazan
     temporadas. El fork ya los separa como "Especiales"/"Videos" (`components/Playback.brs:795-825`).
4. **Peliculas**
   - No aplica mapeo de episodios; se envian y leen tal cual. El modulo debe ser no-op para peliculas
     y para `season <= 0` o `episode <= 0`.
5. **Orden de emision vs orden DVD/BD**
   - Si el add-on y el proveedor intercambian episodios dentro de la temporada (mismo conteo, distinto
     orden), el indice por posicion falla. La coincidencia por titulo normalizado o por fecha de
     emision es la que corrige el cruce; el fallback por indice es el ultimo recurso.
6. **Episodios diarios o fechas cercanas**
   - Con ventana de 60 h dos episodios diarios pueden caer como candidatos; la confirmacion por vecino
     y la regla de conservar el mismo numero cuando las temporadas coinciden evitan escoger uno al azar
     (`episodeAirDateMapping.test.mjs:101-121`).

---

## 2. Como lo hace NuvioTVSmart (1.3.8)

La implementacion se divide en un nucleo puro (sin red ni estado), servicios por proveedor con cache en
memoria, y un repositorio de listas de add-on compartido. En TV/web la UI consume el resultado; en el
fork Roku hay que adaptarlo a BrightScript y a extras persistentes de bajo consumo.

### 2.1 Nucleo puro: `js/core/tracking/episodeMapping.js`

| Funcion / constante | Lineas | Comportamiento |
|---|---|---|
| `normalizeEpisodeTitle` | `12-31` | Minusculas, reemplaza no alfanumerico por espacio, colapsa espacios; cache FIFO de 4000 titulos. |
| `isUsefulEpisodeTitle` | `34-37` | Rechaza titulos genericos que solo repiten numero: `episode N`, `ep N`, `e N`. |
| `parseEpisodeAiredAtMs` | `40-49` | Acepta instante ISO con `T` (`Date.parse`) o fecha `YYYY-MM-DD` como medianoche UTC. |
| `createEpisodeMappingEntry` | `51-71` | Valida temporada/episodio enteros positivos; ignora `season <= 0` y `episode <= 0`; guarda titulo, `videoId` y fecha en ms. |
| `episodeMappingEntries` | `74-94` | Convierte `meta.videos` a entradas, deduplica por `videoId` o `season:episode`, ordena por temporada y episodio. |
| `seasonCounts` / `hasSameSeasonStructure` / `hasSameSeasonNumbers` | `102-136` | Compara mapa temporada->conteo, estructura exacta, y solo claves de temporada respectivamente. |
| `remapEpisodeBetweenLists` | `142-203` | Algoritmo principal; detalle abajo. |
| `AIR_DATE_WINDOW_MS` / `AIR_DATE_ANCHOR_DISTANCE` | `208-209` | 60 horas de ventana y 30 episodios de distancia maxima para anclar. |
| `airedIndex` / `createAirDateMatcher` | `211-261` | Indice ordenado por fecha; `confirmed` exige que el vecino `index-1` o `index+1` tambien mapee al vecino correspondiente; `anchored` busca el confirmado mas cercano dentro de +/-30 y aplica el mismo desplazamiento. |
| `remapEpisodeByTitleOrIndex` / `reverseRemapEpisodeByTitleOrIndex` | `264-301` | Envoltorios add-on->proveedor y proveedor->add-on. |

**Orden de matching en `remapEpisodeBetweenLists` (`142-203`):**

1. Ordena ambas listas y localiza el episodio fuente por `videoId` o por `season/episode` (`160-166`).
   Si no existe en la fuente, devuelve `null`.
2. Normaliza el titulo pedido o el de la entrada fuente; si es util y coincide con **exactamente un**
   episodio destino, devuelve ese (`168-176`). Con 0 o 2+ coincidencias no decide por titulo.
3. Fecha de emision confirmada (`179-183`): coincidencia unica en ventana de 60 h en ambos sentidos y
   validada por vecino (`228-248`).
4. Si `preferSameNumberOverIndex` y el destino tiene el mismo `season/episode`, devuelve ese (`187-196`).
   Se usa para escrituras cuando las temporadas coinciden pero difiere algun conteo.
5. Ancla por fecha confirmada a +/-30 episodios y desplaza el indice (`198-201`).
6. Fallback final por posicion en la lista ordenada (`202`), solo si el indice esta en rango.

### 2.2 Servicio Trakt: `js/data/repository/traktEpisodeMappingService.js`

- **Caches:** `CACHE_LIMIT = 500`, `REMAP_CONCURRENCY = 6`, TTL de respuesta vacia/fallida 2 min
  (`17-19`). Cuatro mapas en memoria: addon->Trakt, Trakt->addon, episodios por show y peticiones en
  vuelo (`27-30`). Se vacian al cerrar sesion (`413`, `registerSessionTeardownHandler`).
- **IDs de show:** acepta IMDb `tt...`, `imdb:tt...`, Trakt numerico o `trakt:<id>`; un ID solo TMDB no
  se puede resolver contra Trakt (`66-93`).
- **Endpoint de episodios:** una sola peticion
  `GET https://api.trakt.tv/shows/{id}/seasons?extended=full,episodes` con token OAuth
  (`traktAuthServiceMethods-01-get-current-auth-state.js:443-454`). Convierte cada temporada/episodio a
  entrada con `first_aired` como fecha (`115-172`), ordena y deduplica por show; respuesta no vacia
  queda cacheada por sesion y vacia/fallida 2 min.
- **Estados:** `UNCHANGED`, `MAPPED`, `UNAVAILABLE` (`21-25`). `resolveTraktEpisode` (`230-284`):
  no autenticado o sin clave valida -> `UNCHANGED`; si `addonEpisodes` no existe o Trakt no devuelve
  lista -> `UNAVAILABLE`; si `hasSameSeasonStructure` -> `UNCHANGED`; si no, remapea con
  `preferSameNumberOverIndex = hasSameSeasonNumbers(addon, provider)`; sin resultado -> `UNAVAILABLE`.
- **Solo se remapea lo que el add-on no tiene:** `resolveTraktToAddon` (`296-351`) devuelve `null` si el
  add-on ya contiene exactamente ese `season/episode`, y solo entonces busca en Trakt y aplica el
  reverso. Asi las series ya alineadas no se tocan.
- **Lotes:** `remapItemsToAddon` (`354-366`) conserva el item si no hay mapeo; `remapItemsToTrakt`
  (`369-403`) procesa con concurrencia 6, reescribe `season/episode/videoId` y **descarta** items
  `UNAVAILABLE` (`392-397`).
- **Reescritura de `videoId`:** actualiza sufijos `:sNeM` o `:N:M` (`174-188`, `190-203`).

### 2.3 Servicio MDBList/TMDB: `js/data/repository/mdbListEpisodeMappingService.js`

MDBList lee y escribe episodios en numeracion TMDB (`12-14`).

- **Caches:** tope 200, concurrencia de temporadas 4, concurrencia de remapeo 6, TTL de fallo 2 min
  (`16-19`); cache/in-flight en `21-23`. Se invalida al cerrar sesion (`375`).
- **Clave de cache:** `contentId` o `tmdb:<id>` (`30-37`).
- **Resolver TMDB id:** usa `ids.tmdb`/`tmdbShowId`; si no, resuelve IMDb con
  `TmdbService.ensureTmdbId` (`60-79`). Ese servicio llama
  `GET https://api.themoviedb.org/3/find/{imdb}?external_source=imdb_id&api_key=...`
  (`tmdbService.js:188-225`).
- **Resolver conteos:** `GET https://api.themoviedb.org/3/tv/{id}?api_key=...&language=en-US`
  (`tmdbService.js:288-319`).
- **Atajo importante (`105-143`):** si `hasSameSeasonNumbers(countEntries, addon)` es verdadero,
  devuelve `{ remapped:false, tmdbId }` **sin descargar episodios por temporada**. Solo si los numeros
  de temporada difieren pide las temporadas TMDB (`tvSeasonEpisodes`, `81-103`, concurrencia 4).
  Si la estructura completa coincide, tambien `remapped:false`.
- **Endpoint por temporada:** `GET https://api.themoviedb.org/3/tv/{id}/season/{n}?api_key=...&language=en-US`
  (`tmdbService.js:322-345`); el servicio TMDB cachea `counts:` y `season:` 30 min con tope 100
  (`tmdbService.js:21-22`, `150-180`). Nota: en upstream el mapeo TMDB guarda solo `season`, `episode`,
  `title` (`tmdbService.js:340-345`), sin fecha de emision.
- **Uso:** `resolve` cachea el objeto de mapeo (`155-187`); `toAddon` (`190-208`) y `toTmdb`
  (`211-233`) aplican el remapeo con cache por `mapping`; `remapItemsToAddon` (`265-295`) y
  `remapItemsToMdbList` (`298-335`) procesan lotes; en escritura inyecta `tmdbId` resuelto si falta
  (`327-329`) y marca `episodeNumberMapped = true` (`359-373`).

### 2.4 Lista de episodios del add-on: `js/data/repository/addonEpisodeListRepository.js`

- Cache de 30 min y tope 200; resultados vacios/fallidos 2 min (`9-12`, `73-87`).
- Busca meta en todos los add-ons probando tipo `series` y `tv` e id con o sin prefijo
  `imdb:/tmdb:/trakt:/tvdb:` (`39-71`); acepta la primera meta que tenga `videos` con `season` y
  `episode` no nulos (`65`).
- Convierte con `episodeMappingEntries` (`106`), deduplica peticiones en vuelo (`99-123`) y expone
  `prefetch` con concurrencia 8 (`127-142`).

### 2.5 Estado visto en la ficha: `js/data/repository/detailWatchedEnrichmentService.js`

- Cache de 30 min y 100 entradas (`13-15`), con clave por perfil, contenido, `traktId` y revisiones de
  MDBList (`17-25`); invalida por contenido o todo (`357-369`).
- Construye mapas locales de vistos (`56-82`), de progreso con `fraction >= 1` extrayendo
  temporada/episodio de `videoId` (`88-128`) y de Trakt (`130-143`); prioridad local > progreso >
  Trakt (`175-194`).
- Remapea solo las claves de Trakt que el add-on no tiene (`215-250`) y solo las entradas MDBList
  (`source` empieza por `mdblist`, `episodeNumberMapped !== true`, `253-288`).
- La ficha llama `enrichSeriesWatchedState` / `enrichMovieWatchedState`
  (`metaDetailsScreenMethods-03-load-detail.js:345,355`).

### 2.6 Puntos de integracion en NuvioTVSmart

| Flujo | Archivo:linea | Uso |
|---|---|---|
| Scrobble Trakt | `traktScrobbleService.js:110-134` | `resolveAddonToTrakt` antes de `POST /scrobble/{action}`; si no hay mapeo envia el contexto original. |
| Scrobble MDBList | `mdbListTracking.js:543-570` | `resolveToTmdb` antes de construir la mutacion. |
| Historial visto Trakt | `watchedItemsRepository.js:193-208` | `remapItemsToTrakt`; descarta `UNAVAILABLE`. |
| Historial visto MDBList | `mdbListTracking.js:733-743` | `remapItemsToMdbList`. |
| Semillas Continuar viendo Trakt | `watchProgressRepository.js:959-971` | `remapItemsToAddon` de `watchedShows`, historial y playback. |
| Proyeccion MDBList | `mdbListTracking.js:845-857` | `remapItemsToAddon` de playback y semillas de vistos. |
| Calificaciones Trakt | `traktRatings.js:249-291` | `resolveTraktEpisode` antes de enviar; `mapped`/`unchanged`/`unavailable`. |
| Enriquecimiento de ficha | `detailWatchedEnrichmentService.js:291-315` | Mapa de vistos remoto en numeracion add-on. |

**Simkl:** el mapeo de 1.3.8 no toca los servicios Simkl; no hay referencia a `episodeMapping` en
`simklSyncService.js`/`simklScrobbleService.js`. Simkl ya maneja coordenadas TVDB de su propio payload
(`simklSyncService.js:984-987`). El diseño Roku no debe asumir paridad Simkl dentro de esta fase.

---

## 3. Estado actual del fork Roku

Investigacion sobre `components/` en la base `c14e942c`.

### 3.1 Lo que ya existe (numeracion local/add-on)

- **Episodios canonicos:** `MetaTask` consulta todos los add-ons instalados que soportan `meta` y
  agrega Cinemeta (`components/tasks/MetaTask.brs:32-45`). `Meta_Merge` toma `videos` del primer meta
  que los trae, sin mezclar listas (`MetaTask.brs:564-583`). Con TMDB activo, `Tmdb_Episodes` pide
  hasta 12 temporadas y **solo enriquece** nombre/sinopsis/miniatura de los videos existentes por
  `season/episode`; solo si el add-on no trajo videos usa la lista TMDB como fallback
  (`MetaTask.brs:426-480`). Por tanto la lista visible y reproducible es la del add-on/Cinemeta.
- **Agrupacion y reproductor:** `Playback` arma `m.ctx.seasons` desde `meta.videos`
  (`Playback.brs:288-290`, `795-825`); `nextEpisode` avanza por esa lista (`771-782`);
  `pickEpisodeVideo` fija `epSeason/epEpisode` con los valores del add-on (`758-769`).
- **Progreso local:** `Progress_Entry` guarda `videoId`, etiqueta y metadatos, sin temporada/episodio
  en el progreso normal (`Playback.brs:2216-2231`); "siguiente" guarda `season/ep` explicitos
  (`Playback.brs:2327-2343`). `St_SaveProgress` conserva maximo 12 entradas por perfil y marca
  `progress_<pid>` (`Store.brs:861-883`). `St_ProgressView` mezcla progreso local con cache remoto
  `tprogress_<pid>` (`Store.brs:1916-1944`).
- **Vistos locales:** `watched_<pid>` es un mapa `metaId:season:episode -> {k,t,at}`
  (`Store.brs:929-954`). `St_SetWatched` actualiza el mapa local, encola `watchops_<pid>` (para Nuvio) y
  `trackops_<pid>` (para Trakt/Simkl/MDBList) (`Store.brs:956-992`). La ficha consulta solo
  `St_Watched()` para el check de episodios (`Playback.brs:331-369`); no fusiona vistos remotos de
  Trakt/MDBList.
- **Scrobble:** `Playback.scrobble` envia `AccountTask` modo `scrobble` con `imdb`, `isShow`,
  `season`, `episode` del add-on y `progress` (`Playback.brs:2184-2195`). `Scrobble_Send` arma **un
  solo body** con `show.ids.imdb` y `episode.season/number` y lo manda igual a Trakt, Simkl y MDBList
  (`Account.brs:71-106`).
- **Marcar visto remoto:** `Watch_Push` lee `trackops_<pid>` y arma **un solo body** con
  `Watch_Body` usando los `season/episode` tal cual; lo envia a Trakt `/sync/history`, Simkl
  `/sync/history` y MDBList `/sync/watched` (`RatingsSync.brs:142-240`). Se dispara por
  `m.global.trackPush` con debounce de 3 s (`Store.brs:984`, `MainScene.brs:1757-1775`).
- **Leer remoto:** `Track.brs` consulta playback/historial:
  - Trakt `/sync/playback?extended=full,images` (`Track.brs:84`), historial
    `/sync/history/episodes?limit=100` (`133-145`).
  - Simkl `/sync/playback` (`86`) y `/sync/all-items/{shows,anime}/watching?episode_watched_at=yes`
    (`146-168`).
  - MDBList `/sync/playback` (`85`) y `/sync/watched?limit=100` (`169-205`).
  - `Track_PlaybackEntry` usa `ep.season/number` del proveedor sin traducir y arma
    `videoId = id + ":" + s + ":" + n` (`Track.brs:96-131`). `Track_History` marca claves con la
    temporada/episodio del proveedor (`133-214`).
  - `Track_Refresh` cachea hasta 20 entradas en `tprogress_<pid>` y el resultado de `NextUp_Fresh`
    (`Track.brs:395-439`). `NextUp_Fresh` busca hasta 6 series recientes en Cinemeta y compara
    `watched[St_WatchedKey(...)]` directamente contra los episodios de Cinemeta
    (`Account.brs:1849-1931`).
- **Calificaciones:** `Rate_Load` lee `/sync/ratings` con numeracion del proveedor y `Rate_Send`
  envia `Rate_Body` con `season/episode` del add-on sin traducir (`RatingsSync.brs:17-140`).
- **Nube Nuvio:** `Nuvio_PushProgress`/`Nuvio_PushWatched` suben `season/episode` locales; los RPC
  `sync_pull_watch_progress`, `sync_pull_watched_items`, `sync_push_watched_items`,
  `sync_delete_watched_items` solo manejan `content_id/content_type/video_id/season/episode`, sin
  campos de mapeo (`Account.brs:1250-1375`). `Nuvio_PullWatched` escribe `watched_<pid>` con esos
  valores (`1307-1334`). No conviene tocar el contrato cloud: Nuvio debe seguir guardando numeracion
  local/add-on y el mapeo se aplica solo al borde de Trakt/MDBList/Simkl.

### 3.2 Donde falta mapear (puntos de fallo)

| Flujo | Punto exacto | Falla con numeracion dividida |
|---|---|---|
| Scrobble a Trakt/MDBList | `Playback.brs:2192` -> `Account.brs:81-104` | Envia `S2E1` del add-on; Trakt/TMDB esperan `S1E13`/`S1E21`. |
| Marcar visto/no visto, temporada, anteriores | `St_SetWatched` (`Store.brs:956-992`) -> `Watch_Push` (`RatingsSync.brs:142-240`) | Envia el par del add-on a todos los proveedores; puede marcar episodio inexistente o distinto. |
| Playback remoto -> Continuar viendo/resume | `Track_PlaybackEntry` (`Track.brs:96-131`) -> `St_ProgressView` (`Store.brs:1916-1944`) -> `pickEpisodeById` (`Playback.brs:745-756`) | `videoId` del proveedor (`tt:s:e`) no coincide con el `id` del episodio del add-on; el click no encuentra episodio o cae a `setVideo(videoId, [])`. |
| Historial remoto -> proximo episodio | `Track_History` (`Track.brs:133-207`) -> `NextUp_Fresh` (`Account.brs:1849-1931`) | La clave vista del proveedor no coincide con el episodio de Cinemeta; el siguiente episodio calculado es incorrecto. |
| Ficha (barra de progreso/resume) | `Details_Extra` (`Playback.brs:331-369`) y `resumeEntry` (`Playback.brs:396-401`) | Hereda el `videoId` remoto sin mapear; no marca la barra ni abre el episodio correcto. |
| Ficha (vistos remotos) | `Details_Extra` solo lee `St_Watched()` (`Playback.brs:340,364`) | Hoy no muestra vistos de Trakt/MDBList; si se añade, requiere reverso. No es regresion actual. |
| Calificaciones de episodio | `Rate_Send` (`RatingsSync.brs:108-140`), `Rate_Load` (`17-89`) | Envia/lee `season/episode` sin traducir. Queda fuera del MVP. |
| Lista de episodios add-on en Task | `MetaTask` no persiste lista compacta para `AccountTask` | `AccountTask` no tiene `meta.videos` en memoria; hay que cachear o volver a pedir meta. |

---

## 4. Diseno propuesto para Roku low-end

### 4.1 Principios

1. **Numeracion local canonica:** todo lo local (`meta.videos`, `watched_<pid>`, `progress_<pid>`,
   `watchops_<pid>`, `trackops_<pid>`, Nuvio cloud) sigue en numeracion add-on/Cinemeta. Solo se traduce
   al construir una peticion a Trakt/MDBList y al interpretar su respuesta.
2. **Todo en Task:** resolucion de episodios, cache y HTTP viven en `AccountTask` (y la escritura de la
   lista compacta en `MetaTask`). El hilo de render no hace red, JSON grande ni regex.
3. **Sin regex ni descargas masivas:** normalizacion de titulo por recorrido de caracteres ASCII;
   fechas por parseo manual; sin `roRegex`; una sola peticion de temporadas Trakt por serie;
   TMDB solo pide conteos y, si hace falta, las temporadas necesarias (normalmente 1-2 en anime).
4. **Fail-closed en escrituras de baja confianza:** si el mapeo es ambiguo o solo cae al indice sin
   ninguna confirmacion, no se envia scrobble/marca vista a ese proveedor. Mejor no registrar que
   corromper el historial.
5. **Sin cambios de contrato ni UI en MVP:** no se agrega nada a `MainScene.xml` (limite de 16
   scripts verificado por `tests/run.js`); no se agregan campos al servidor Nuvio; sin claves i18n.

### 4.2 Modulos y archivos

#### A. `components/core/EpisodeMap.brs` (puro, testeable con `brs-node`)

Sin `L()`, `St_*`, `Http`, `roRegex` ni objetos de UI. Solo strings, enteros, arrays y AAs.

Estructura de entrada normalizada (claves cortas para cache JSON y memoria):

```
entry = {
    s: 2,                 ' temporada (entero > 0)
    e: 1,                 ' episodio (entero > 0)
    t: "episodio uno",    ' titulo normalizado o "" (recortado a 80)
    v: "tt...:2:1",       ' videoId del add-on o "" (solo addon; proveedor "")
    a: 1672531200         ' fecha de emision en segundos UTC, 0 si desconocida
}
```

API propuesta:

| Funcion | Uso |
|---|---|
| `Ep_NormTitle(raw)` | `LCase`, recorre caracteres con `Mid`/`Asc`: `a-z`/`0-9` se conservan, el resto colapsa a un espacio; recorta a 80. Cache local opcional de 256 entradas por mapa. |
| `Ep_TitleUseful(norm)` | Rechaza vacio y patrones equivalentes a `episode N`, `ep N`, `e N` sin regex (comparar tokens con `Split`). |
| `Ep_ParseAiredSec(text)` | Acepta `YYYY-MM-DD` (medianoche UTC) e ISO `YYYY-MM-DDTHH:MM:SS...` con zona `Z` o desplazamiento simple. Convierte fecha civil a dias desde 1970 con aritmetica entera y suma segundos; devuelve 0 si invalida. Usa segundos, no milisegundos, para no salir de enteros de 32 bits. |
| `Ep_EntriesFromVideos(videos)` | Crea entradas validas (`s > 0`, `e > 0`), usa `id` como `v`, `name` o `title` como titulo y `released` como fecha; deduplica por `v` o `s:e`; ordena por `s,e`. Ignora peliculas, especiales y videos. |
| `Ep_SeasonCounts(entries)` / `Ep_SameStructure(a,b)` / `Ep_SameSeasonNumbers(a,b)` | Mismas reglas que `episodeMapping.js:102-136`. |
| `Ep_BuildCrosswalk(addonEntries, providerEntries, preferSameNumber)` | Construye una vez el mapa bidireccional y devuelve `{ same, a2p, p2a, stats }`; evita recorrer listas en cada scrobble/marca. |
| `Ep_MapAddonToProvider(crosswalk, s, e, videoId, title)` | Devuelve `{ status, s, e, conf }` o `invalid`. |
| `Ep_MapProviderToAddon(crosswalk, s, e, title)` | Inverso; devuelve tambien `v` del episodio add-on si existe. |
| `Ep_Fingerprint(entries)` | Hash djb2 31-bit sobre `s,e` y cantidad; sirve para invalidar cache si cambia la lista. |
| `Ep_CacheKey(provider, showId, fpAddon)` | `provider + "|" + showId + "|" + fpAddon`. |
| `Ep_PackCrosswalk` / `Ep_UnpackCrosswalk` | Serializa solo las diferencias y datos minimos para JSON; construye `a2p`/`p2a` en memoria al cargar. |

**Estructura de `Ep_BuildCrosswalk` (optimizada para low-end):**

- Indices: `addonBySE["s:e"]`, `providerBySE["s:e"]`, `addonIdxByVideo` y `providerIdxBySE`.
- `same = Ep_SameStructure(addon, provider)`; si `same`, devuelve `{same:true}` sin tablas.
- Para cada episodio add-on se ejecuta la misma prioridad que upstream:
  1. `videoId` en fuente (solo aplica al reverso; en addon->provider la entrada fuente se busca por
     `s:e` o `v`).
  2. Titulo normalizado util: se cuenta coincidencias en un indice `title -> lista indices destino`;
     solo se acepta si hay exactamente una (`conf = "title"`).
  3. Fecha: se preordenan las entradas con fecha y se busca por ventana de 60 h con dos punteros
     (sin `filter` repetido); se exige unicidad en ambos sentidos y vecino confirmado
     (`conf = "airdate"`).
  4. `preferSameNumber` (cuando `Ep_SameSeasonNumbers`): si existe el mismo `s:e` en destino
     (`conf = "same"`).
  5. Ancla al confirmado mas cercano +/-30 (`conf = "anchor"`).
  6. Indice ordenado (`conf = "index"`, baja confianza).
- `stats`: `{ n, same, title, airdate, anchor, index, unmatched }` para diagnostico acotado.
- Reglas de exclusion: entradas con `s <= 0` o `e <= 0` no entran al crosswalk; los especiales se
  envian/leen sin mapear (mismo criterio upstream). Si la solicitud no es de serie o no tiene `s/e`,
  se devuelve `unchanged`.
- Limites: `Ep_MAX_ENTRIES = 1000` por lista; si se excede, se aborta el mapeo (`unavailable`) para no
  consumir memoria en un show anormal.

**Resultado de resolucion:**

| `status` | Significado | Escritura (scrobble/marca) | Lectura (playback/historial) |
|---|---|---|---|
| `same` / `unchanged` | Estructura identica o sin cambios | Enviar numeracion original | Usar numeracion original |
| `mapped` + `conf` en `title/airdate/same/anchor` | Mapeo confirmado | Enviar `s/e` mapeados | Convertir a `s/e` add-on |
| `mapped` + `conf = index` | Solo fallback por posicion | **No enviar** a ese proveedor (loguear contador) | No usar para UI; conservar original (o descartar, ver 4.6) |
| `unavailable` | Sin lista add-on, sin lookup id, fallo de red o sin match | No enviar a proveedor en MVP | Conservar numeracion proveedor original (sin regresion) |

Nota: para escrituras se elige fallar cerrado cuando no hay mapeo confiable; es una diferencia
deliberada con upstream, donde el scrobble cae al contexto original si el servicio no devuelve mapeo
(`traktScrobbleService.js:117-133`). El fallback sin traduccion sigue vigente solo para `same`,
`unchanged` y peliculas/especiales.

#### B. `components/core/EpisodeMapCache.brs` (adaptador Store, incluido solo en Tasks)

Se incluye en `AccountTask.xml` y `MetaTask.xml`; no en `MainScene.xml`. No tiene red ni logica de
matching: solo lee/escribe/poda los JSON de cache usando `St_ReadFile`/`St_WriteFile` y las funciones
puras de `EpisodeMap.brs`. Se separa para que `MetaTask.xml` no arrastre `Track.brs`/`Http.brs` solo
por guardar la lista de episodios.

**Cache de episodios add-on (`episodes_cache`):**

- La escribe `MetaTask` al construir el meta de una serie, con `meta.videos` ya resuelto:

  ```
  {
      v: 1,
      order: ["tt0434665", ...],
      items: {
          "tt0434665": {
              at: 1790000000,
              exp: 1790604800,
              fp: "c3f1a9",
              imdb: "tt0434665",
              tmdb: "30984",
              eps: [[2, 1, "titulo normalizado", "tt0434665:2:1", 1672531200], ...]
          }
      }
  }
  ```

  `eps` usa 5 campos `[s, e, t, v, a]`; `t` se recorta a 60 caracteres. Escritura condicional: solo
  si `fp` cambio o el item expiro; no reescribir el archivo en cada apertura de ficha. `MetaTask` ya
  corre en Task; `St_WriteFile` no bloquea render.
- TTL 7 dias, tope 16 series y ~200 KB totales (poda por expiracion y luego por `at` mas antiguo).
  Solo series con al menos 1 episodio valido.
- `fila`: `EpMapCache_AddonEntries(metaId, imdb, tmdb)` lee `episodes_cache` (busca por `metaId`, `imdb`
  o `tmdb:`). Si falta y `metaId` es `tt...`, opcionalmente pide Cinemeta
  (`https://v3-cinemeta.strem.io/meta/series/{tt}.json`, timeout 8000 ms, 1 peticion) y cachea como
  fallback. Si el add-on custom tiene numeracion distinta de Cinemeta, la cache de `MetaTask` manda
  porque se escribio desde la misma lista que ve la ficha.

#### C. `components/TrackMap.brs` (resolver de red, solo `AccountTask`)

Se incluye solo en `AccountTask.xml`; depende de `Store.brs`, `Http.brs`, `Track.brs`, `UtilPure.brs`,
`EpisodeMap.brs` y `EpisodeMapCache.brs`. Expone `EpMap_AddonToProvider`, `EpMap_ProviderToAddon` y
`EpMap_EnsureCrosswalk` con fetch Trakt/TMDB, escritura de `epmap_cache` y presupuesto de refresco.

**Cache de mapeo (`epmap_cache`):**

- Archivo JSON global (no por perfil): el mapeo de numeracion es propiedad del show/proveedor, no de la
  cuenta. Clave `provider|showId|fpAddon` (por ejemplo `trakt|tt0434665|c3f1a9`).
- Entrada:

  ```
  {
      v: 1, at: 1790000000, exp: 1790604800,
      provider: "trakt", show: "tt0434665", fp: "c3f1a9",
      fpProvider: "9ab2",
      same: false,
      a2p: { "2:1": [1,21,"a"], ... },   ' valor [s,e,confCode]; confCode: t/a/s/n/i
      p2a: { "1:21": [2,1,"a"], ... }
  }
  ```

  Solo se guardan episodios presentes en ambas listas; los demas son `unavailable` al consultar.
  Tamano tipico: 366 episodios ~8-12 KB. Tope 16 entradas y ~256 KB; eviccion por expiracion y luego
  `at` mas antiguo. TTL 14 dias; una entrada `same:true` pesa casi nada.
- **Negativos:** `exp = now + 120` para fallos de red/parseo/timeout; no se cachean negativos por 14
  dias. Si un episodio consultado no esta en `a2p`/`p2a` (episodio nuevo de serie en emision), se
  fuerza un refresh una vez, con limite de 1 refresh por clave cada 60 s guardado en `at`/`negAt`.
- Escritura desde `AccountTask` (Task) con `St_WriteFile` sincrono en hilo de tarea; tolerar
  concurrencia de dos Tasks (start/pause) haciendo que ambas escriban el mismo resultado idempotente y
  releyendo antes de podar. Nunca escribir en render thread.

**Tabla de peticiones HTTP y presupuesto:**

| Caso | Peticion | Cuando | Presupuesto |
|---|---|---|---|
| Trakt episodios | `GET https://api.trakt.tv/shows/{imdb}/seasons?extended=full,episodes` con `Trakt_Headers(integ,true)` | 1a vez por show/version de lista; cache hit = 0 | 1 peticion, timeout 10000 ms, tope 1000 episodios. Usar `Trakt_Get` existente para renovar 401 (`Track.brs:1-6`). |
| MDBList via TMDB: conteos | `GET https://api.themoviedb.org/3/tv/{tmdbId}?api_key=...&language=en-US` | 1a vez; si las temporadas coinciden no sigue | 1 peticion, timeout 8000 ms. |
| MDBList via TMDB: temporadas | `GET https://api.themoviedb.org/3/tv/{tmdbId}/season/{n}?api_key=...&language=en-US` | Solo si las temporadas difieren | 1 por temporada TMDB, maximo 12 (mismo tope que `MetaTask.brs:432`), en serie o `Http_FetchJsonAll` con tope; abortar si excede. |
| Resolver TMDB id | `GET https://api.themoviedb.org/3/find/{imdb}?external_source=imdb_id&api_key=...` | Solo si no hay `tmdbId` en cache/meta | 1 peticion, solo con `Key_Tmdb(integ)` no vacia. |
| Cinemeta fallback | `GET https://v3-cinemeta.strem.io/meta/series/{tt}.json` | Solo si falta `episodes_cache` | 1 peticion, timeout 8000 ms. |

- **Lectura de listas de proveedor:** reutilizar `Trakt_Get` (renueva token en 401) y `Http_FetchJson`
  para TMDB; MDBList no se usa para leer episodios (se usa TMDB, igual que upstream). TMDB admite
  `language=en-US` o `Tmdb_Lang()`; recomendacion: pedir `Tmdb_Lang()` para alinear titulos con la meta
  que muestra Roku y usar tambien `air_date` para el matcher (mejora respecto a upstream, que solo toma
  titulo).
- **Presupuesto de refresco de `Track_Refresh`:** limitar a **3 shows nuevos por refresco** (y 1
  peticion de temporadas por show; en MDBList el atajo de temporadas iguales corta en 1). Si se excede
  el cupo, dejar esos shows sin mapear en ese ciclo y reintentar en el siguiente. En `DeviceProfile`
  low se puede bajar a 2; mid/high 3-4. Cache hit no cuenta.
- **Simkl:** sin cambios en MVP; no se pide `seasons` ni se traduce. Documentar que escrobble a Simkl
  sigue con numeracion add-on como hoy.

### 4.3 Integracion exacta propuesta

| # | Archivo:linea | Cambio propuesto |
|---|---|---|
| 1 | `components/tasks/MetaTask.brs` (fin de `execute`, tras `Str_CleanDeep`/`merged`) | Llamar `EpMap_SaveAddonMeta(merged)` para series con `videos` validos; guardar `episodes_cache` compacto y `imdb/tmdbId`. |
| 2 | `components/Playback.brs:2184-2195` | Añadir al `task.params` de scrobble: `metaId: m.ctx.metaId`, `videoId: m.ctx.videoId`, `episodeTitle` (de `m.ctx.episodeMeta.name`) y `episodeLabel` opcional. Mantener `imdb/isShow/season/episode/progress`. |
| 3 | `components/Account.brs:71-106` (`Scrobble_Send`) | Separar body por proveedor. Trakt: resolver addon->Trakt y armar `body` con `mapped` solo si `mapped.conf != "index"`; si `unavailable` o baja confianza, no enviar a Trakt. MDBList: resolver addon->TMDB y armar `mdb` con `mapped`; no enviar si falla/ambigua. Simkl: conservar body actual sin tocar. Movies y `s <= 0`: ruta actual sin mapeo. |
| 4 | `components/Store.brs:956-992` | No cambiar numeracion local. Opcional: agregar `videoId`/`epTitle` a las ops de `trackops` si se quiere evitar depender de `episodes_cache`; con la cache por `metaId` no es obligatorio. `watchops` y Nuvio intactos. |
| 5 | `components/RatingsSync.brs:142-240` (`Watch_Push` / `Watch_Body`) | Para cada target construir body con mapeo propio: Trakt `addon->trakt`, MDBList `addon->tmdb`, Simkl actual. `Watch_Body` recibe `source` y resuelve por episodio; si `status=unavailable` o `conf=index` omite ese episodio para ese proveedor. Mantener agregacion por show/ids. `Watch_Push` conserva limpieza de `trackops` y devuelve `failed`/`mapped`/`skipped` en el resultado para diagnostico. |
| 6 | `components/Track.brs:82-131` (`Track_PlaybackEntry`) | Tras parsear fila, resolver proveedor->add-on con `EpMap_ProviderToAddon`. Si hay mapeo confirmado, usar `mapped.s/e`, `mapped.v` como `videoId` si existe, y etiqueta con numeracion del add-on; conservar `remoteId` de la fila. Si no, conservar comportamiento actual. |
| 7 | `components/Track.brs:133-207` (`Track_History`) | Resolver proveedor->add-on antes de `Track_MarkSeen`. Para mantener presupuesto, recolectar filas primero, agrupar por show y resolver solo los shows mas recientes relevantes (tope 3 nuevos por refresco; cache hit siempre); los demas se dejan con numeracion original o se omiten si el mapeo era requerido. Simkl sin cambios. |
| 8 | `components/Account.brs:1849-1931` (`NextUp_Fresh`) | Preferir `episodes_cache`/`EpMap_AddonEntries(sd.id)` para la lista de episodios del show y caer a Cinemeta solo si no existe. Elimina hasta 6 GET a Cinemeta por refresco y alinea la numeracion con la cache usada por el mapeo. Mantener el resto de logica (aireado, no visto, siguiente). |
| 9 | `components/Playback.brs:331-369` (`Details_Extra`) / `Store.brs:1916-1944` | Automatico por #6: `St_ProgressView` recibe `tprogress` ya en numeracion add-on, `resumeEntry`/barra/ficha coinciden. Sin cambios en MVP. Fase 2 opcional: enriquecer vistos remotos en ficha con reverso (requiere Task/cache y no escribir `watched_` local desde proveedor). |
| 10 | `components/RatingsSync.brs:17-140` | Fase 2: aplicar mismo resolver en `Rate_Send`/`Rate_Load` para episodios de Trakt/MDBList; peliculas y Simkl sin tocar. |
| 11 | `components/tasks/AccountTask.xml` y `components/tasks/MetaTask.xml` | Agregar `components/core/EpisodeMap.brs` y `components/core/EpisodeMapCache.brs` a ambos XML; agregar `components/TrackMap.brs` solo a `AccountTask.xml`. No tocar `MainScene.xml` (16 scripts). |
| 12 | `components/Store.brs:27-34` (`St_HotFile`) | Agregar prefijos `episodes_` y `epmap_` por consistencia si en el futuro UI los lee; las escrituras del MVP ocurren en Task. |
| 13 | i18n | MVP: cero claves nuevas, sin UI nueva. Fase 2: si se agrega toggle/diagnostico en Ajustes > Seguimiento, añadir claves a los 11 `locale/*.json` con placeholders consistentes; `assets/i18n_partitions.json` solo si el componente que usa `L()` no es `MainScene` (hoy `Settings` vive en `MainScene`, sin particion propia). |

**Detalles de compatibilidad:**

- `m.ctx.imdb` puede estar vacio para ids `tmdb:`; para Trakt se intenta `contentId`/`imdbId`
  (`tt...`) y si no hay lookup valido el mapeo queda `unchanged`/`unavailable` segun corresponda. Para
  MDBList se usa `tmdbId` de `meta`/cache o `metaId` `tmdb:<num>`.
- `Playback.pickEpisodeById` (`Playback.brs:745-756`) ya funciona si `videoId` mapeado coincide con
  `v.id` del add-on; si el addon usa ids no `tt:s:e` (p. ej. kitsu), `Ep_MapProviderToAddon` debe
  devolver el `v` guardado en `episodes_cache`, no reconstruir el string.
- `Track_PlaybackEntry` etiqueta `episode` y `Store.St_ProgressView` ordenan por `updated`; no cambia
  el contrato de `tprogress_<pid>` (solo el contenido pasa a numeracion add-on).
- `Nuvio_PushWatched`/`Nuvio_PullWatched` siguen con numeracion add-on: no se mapea el RPC de Nuvio.
- Fifo de `trackops`/`watchops` (400) no cambia; los ops no mapeados a un proveedor no se reencolan
  para no entrar en loop. Si se quiere reintento, fase 2 con cola por proveedor y tope.

### 4.4 Offline, errores y condiciones de borde

- **Sin red o timeout:** el resolver devuelve `unavailable`; nunca lanza error al hilo de UI. Para
  lecturas se conserva la numeracion original del proveedor (sin regresion); para escrituras no se
  envia a ese proveedor y se registra contador (`epmap skip reason=offline provider=trakt`), sin loguear
  tokens ni URLs con query.
- **HTTP 401 Trakt:** `Trakt_Get` renueva con `Trakt_Renew` y reintenta una vez (`Track.brs:1-6`); si
  falla, `unavailable`.
- **HTTP 429/5xx:** tratar como fallo transitorio, cache negativa 2 min; no bloquear playback ni otras
  escrituras (Simkl/Nuvio siguen su curso).
- **TMDB sin clave o desactivado:** el mapeo MDBList no puede resolver numeracion TMDB; se devuelve
  `unchanged` (preserva el comportamiento actual de MDBList) y no se hacen peticiones TMDB. Registrar
  una sola vez en diagnostico para no llenar logs.
- **JSON invalido / respuesta inesperada:** `Http_SafeJsonParse` ya devuelve `invalid`; validar tipos y
  devolver `unavailable`; `EpMap_CacheLoad` tolera archivo corrupto reiniciando `{items:{},order:[]}`.
- **Especiales/peliculas/videos:** passthrough sin consultar red; no entrar a cache.
- **Temporadas >12 en TMDB:** no truncar silenciosamente; abortar mapeo MDBList para esa serie
  (`unavailable`) y conservar comportamiento actual.
- **Listas grandes:** >1000 episodios por lado -> `unavailable`; evitar `FormatJson`/parse de MBs en
  low-end.
- **Concurrencia:** dos Tasks (scrobble start y pause) pueden resolver la misma clave; ambas escriben
  el mismo JSON idempotente. No se usa lock distribuido; el riesgo es una escritura pisada con el mismo
  contenido. Si se detecta corrupcion, un JSON invalido se descarta y se reconstruye en el siguiente
  ciclo.
- **Perfil/idioma:** `episodes_cache` y `epmap_cache` son por dispositivo, no por perfil; la cache de
  vistos/progreso (`watched_<pid>`, `progress_<pid>`, `tprogress_<pid>`) sigue siendo por perfil.
  Titulos normalizados en `episodes_cache` dependen del idioma de meta del perfil que abrio la ficha;
  por eso el matcher usa tambien `a` (fecha) y `preferSameNumber`, y el `fp` invalida si cambia la
  lista. Si dos perfiles usan idiomas distintos, la cache global se reemplaza al abrir ficha; no
  corrompe porque el titulo se usa solo como pista y la fecha/estructura siguen disponibles.

---

## 5. Fases de implementacion y pruebas

### 5.1 Fases

**Fase 6D-1 (MVP, aporta valor y bajo riesgo): Trakt + nucleo puro + cache**

- Nuevo `components/core/EpisodeMap.brs` con normalizacion, fechas, estructura, crosswalk y
  serializacion.
- Nuevo `components/core/EpisodeMapCache.brs` (adaptador Store de `episodes_cache`/`epmap_cache`, sin
  red) para compartir entre `MetaTask` y `AccountTask`.
- Nuevo `components/TrackMap.brs` (solo `AccountTask`) con fetch Trakt
  `shows/{id}/seasons?extended=full,episodes` (reutilizando `Trakt_Get`) y cache de mapeo.
- `MetaTask.brs` guarda `episodes_cache` compacto; `MetaTask.xml` y `AccountTask.xml` incluyen
  `EpisodeMap.brs` y `EpisodeMapCache.brs`; `TrackMap.brs` solo se agrega a `AccountTask.xml`.
- Trakt en `Scrobble_Send`, `Watch_Push`/`Watch_Body`, `Track_PlaybackEntry`, `Track_History`.
- `NextUp_Fresh` usa `episodes_cache` y solo cae a Cinemeta si falta (mejora de red ademas de
  alineacion).
- `Playback.scrobble` pasa `metaId/videoId/episodeTitle`.
- Tests `brs-node` puros + integracion con mocks. Sin UI, sin i18n, sin tocar Simkl/MDBList/ratings.

Estimacion MVP: ~800-1000 LOC de produccion (nuevos ~700-800 + cambios de cableado ~150-200) y ~300 LOC
de tests; 8 archivos de produccion tocados/nuevos + 2 XML + `tests/run.js`.

**Fase 6D-2 (completo): MDBList/TMDB + calificaciones + ficha enriquecida + diagnostico opcional**

- `TrackMap.brs`: resolve TMDB id/conteos/temporadas con atajo `Ep_SameSeasonNumbers`; fetch
  `language=Tmdb_Lang()` + `air_date`; cache y presupuesto TMDB.
- MDBList en `Scrobble_Send`, `Watch_Push`, `Track_PlaybackEntry` (reverso), `Track_History`.
- Ratings Trakt/MDBList (`Rate_Send`/`Rate_Load`) con reverso.
- Ficha: si se desea paridad con upstream, enriquecer vistos remotos de Trakt/MDBList en
  `Details_Extra` via un Task/cache con mapeo inverso, sin contaminar `watched_<pid>` local.
- Diagnostico opcional en Ajustes > Seguimiento: contador de episodios mapeados/omitidos y toggle
  `episodeMapping` (default activado). Si se agrega UI: 2-4 claves nuevas en los 11 locales; si las
  claves viven en `Settings`/`MainScene`, no hace falta particion nueva; validar con `tests/run.js`.
- Evaluar cache de `episodes_cache` en `MetaTask` para no reescribir si no cambio `fp`.

Estimacion 6D-2: +350-550 LOC de produccion y +120-180 LOC de tests; ~150-250 LOC si se incluye
enriquecimiento de ficha.

**Fase 6D-3 (opcional, no recomendada de inicio): Simkl/TVDB y otros proveedores**

- Investigar endpoint/fuente de episodios de Simkl y su numeracion TVDB/anime antes de tocar el
  scrobble/historial Simkl actual. No bloquea 6D-1/6D-2.

### 5.2 Pruebas `brs-node`

Nuevas suites:

1. `tests/test_episode_map.brs` (pura; se registra en `tests/run.js` con `corePure`, `EpisodeMap.brs`
   y `tests/support/assert.brs`):
   - Normalizacion: mayusculas/acentos/puntuacion, titulos genericos `Episodio 1`/`E 2` no utiles,
     titulo vacio.
   - Fechas: `YYYY-MM-DD`, ISO con `Z`, invalidas; conversion a segundos sin overflow.
   - Estructura: mismas temporadas/conteos, mismas temporadas distinto conteo (preferSameNumber),
     temporadas divididas (`[20,346,50]` vs `[366,50]` -> addon `S2E1` => Trakt `S1E21`,
     test upstream `traktEpisodeMappingService.test.mjs:88-115`), numeracion absoluta
     (`addon S1E25` vs `provider S2E1`), especiales `S0` ignorados, peliculas no-op.
   - Matching: titulo unico (conf `title`), titulo duplicado no decide y cae a fecha, fecha confirmada
     con diferencia <60 h y vecino (conf `airdate`), fecha aislada que no coincide con vecino
     ignorada, episodio sin fecha anclado al confirmado mas cercano, episodios diarios ambiguos que
     caen a `preferSameNumber`/indice, sin match -> `invalid`/`unavailable`, indice fuera de rango.
   - Confianza: fallback puro por indice devuelve `index`; escritura debe rechazarlo.
   - Crosswalk/cache: `Ep_BuildCrosswalk` produce `a2p`/`p2a` coherentes; `Ep_Pack`/`Unpack`
     preserva; fingerprint cambia al cambiar lista; tope de entradas.
2. `tests/test_episode_map_io.brs` (con mocks de `Http_Request`/`Http_FetchJson`/`Trakt_Get`/Store o
   las funciones que se inyecten; estilo `tests/test_addon.brs`/`tests/support/mocks.brs`):
   - Parser de `/shows/{id}/seasons?extended=full,episodes` (titulos, `first_aired`, temporadas,
     respuesta vacia/JSON invalido/timeout -> `unavailable` y cache negativa).
   - Parser TMDB counts + seasons; atajo de temporadas iguales no pide temporadas; tope 12; TMDB sin
     clave -> `unchanged` sin red.
   - Cache `epmap_cache`: hit 0 HTTP, TTL, eviccion por tope, `fpAddon` distinto invalida, archivo
     corrupto se reinicia.
   - Scrobble Trakt usa `S1E13` para addon `S2E1`; `index` no envia; `unavailable` no envia; Simkl
     recibe numeracion original; pelicula intacta.
   - Watch_Push: Trakt/MDBList mapeados por separado; item `unavailable` omitido solo en ese target;
     `watchops`/Nuvio no se alteran.
   - Track_Playback: fila Trakt `S1E21` -> `videoId` y `season/ep` del addon; sin mapeo conserva
     original; `remoteId` intacto.
   - Track_History/NextUp: historial Trakt dividido alimenta `NextUp_Fresh` con episodio correcto.
   - Presupuesto: >3 shows nuevos en un refresco -> solo 3 peticiones; resto `unavailable`.

Fixtures representativos obligatorios: anime split (`[20,346,50]` vs `[366,50]` y
`[12,12]` vs `[24]`), numeracion absoluta (`S1E25` vs `S2E1`), especiales (`S0`), pelicula, sin match,
ambigua (titulos repetidos o fechas diarias), confianza baja (`index`), lista vacia/timeout.

Comandos de verificacion tras implementar (en la iteracion de codigo, no ahora):
`node tests/run.js`, `npm run lint`, `npm run bs1140`, `npm run lint:style`, `npm run ci`.

### 5.3 Checklist de TV

- [ ] Con Trakt conectado y anime con temporada dividida: marcar visto add-on `S2E1`; comprobar en
      Trakt que quedo `S1E21` y no `S2E1`.
- [ ] Reproducir `S2E1` completo y verificar scrobble `start`/`pause`/`stop` en Trakt; no debe aparecer
      progreso en episodio equivocado.
- [ ] Poner progreso manual en Trakt en `S1E21`; refrescar `nuvioProgress` y ver en Continuar viendo /
      ficha la entrada add-on `S2E1` con resume al tiempo correcto.
- [ ] Terminar `S2E1` y comprobar que "Siguiente episodio" avanza al `S2E2` del add-on, no salta a
      `S2E1`/`S1E22`.
- [ ] Historial remoto Trakt con varios episodios divididos: NextUp de la serie elige el siguiente
      episodio real (no uno ya visto ni uno futuro).
- [ ] Modo avion/sin red: el reproductor no se bloquea; scrobble/marca no corrompen; al volver la red
      se resuelve y cachea (sin loops de reintento).
- [ ] TV low-end (perfil `low`): abrir ficha de serie de ~366 episodios, marcar visto y volver a abrir;
      sin freeze ni pico de memoria; segunda operacion usa cache (0 peticiones de episodios).
- [ ] Reiniciar el canal: `episodes_cache`/`epmap_cache` persisten y siguen siendo validos con TTL; no
      se duplican entradas ni crece sin tope.
- [ ] MDBList con TMDB configurado: mismo flujo que Trakt con anime de una temporada TMDB vs dos del
      add-on; sin clave TMDB no rompe MDBList (comportamiento actual).
- [ ] Simkl sigue funcionando como antes (sin mapeo); no hay regresion en progreso/historial.
- [ ] Peliculas y especiales: scrobble/marca se envian tal cual; no hay peticiones de mapeo.
- [ ] Logs acotados: sin tokens, sin URLs con query, contadores de omitidos no crecen sin control.
- [ ] `npm run ci` verde en la iteracion que implemente el codigo; `MainScene.xml` sigue con 16
      scripts; sin claves i18n huerfanas.

---

## 6. Riesgos y decision

### 6.1 Estimacion

| Fase | Produccion | Tests | Archivos |
|---|---|---|---|
| 6D-1 MVP Trakt | ~800-1000 LOC | ~300 LOC | `EpisodeMap.brs`, `EpisodeMapCache.brs`, `TrackMap.brs`, `MetaTask.brs/.xml`, `AccountTask.xml`, `Account.brs`, `RatingsSync.brs`, `Track.brs`, `Playback.brs`, `Store.brs` (prefijos), `tests/run.js`, 2 tests |
| 6D-2 completo | +350-550 LOC | +120-180 LOC | MDBList/TMDB en `TrackMap.brs`, `Account.brs`, `RatingsSync.brs`, `Track.brs`, `RatingsSync.brs`, opcional `Playback.brs`/UI/settings/locale 11 |
| 6D-3 Simkl | no estimado | investigacion | Postergado |

### 6.2 Riesgos y mitigacion

| Riesgo | Mitigacion |
|---|---|
| Mapeo a episodio incorrecto (titulos repetidos, relleno, fechas malas) | Prioridad titulo unico -> fecha confirmada por vecino -> same number -> ancla -> indice. Escrituras rechazan `conf=index` y `unavailable`; flag `same` solo cuando la estructura coincide. |
| Perder scrobble/marca por red o cache fria | Cache de mapeo y episodios en disco; cache negativa corta; lectura conserva numeracion original; escritura falla cerrado solo cuando no hay mapeo confiable; contador de omitidos para diagnostico (fase 2). |
| Coste de red/Memory en low-end | Todo en Task; 1 peticion Trakt por show; atajo TMDB por temporadas iguales; tope 3 shows nuevos por refresco, 12 temporadas TMDB, 1000 episodios; cache hit 0 HTTP; sin regex; eviccion por bytes/entradas. |
| Titulos localizados distintos entre add-on y proveedor | Matcher usa fecha/estructura ademas de titulo; TMDB con `Tmdb_Lang()` y `air_date`; `Ep_NormTitle` aproxima ASCII; si solo hay `index` no se escribe. |
| Cache corrupta o concurrente | Validar tipo/JSON al leer, reiniciar archivo si corrupto; escritura idempotente; TTL y tope; no cachear listas parciales. |
| Fuga de tokens/URLs en logs | Logs solo provider, show id, contador y motivo; nunca headers, tokens ni query strings. |
| Romper `MainScene.xml` (limite 16 scripts) | `EpisodeMap.brs`/`EpisodeMapCache.brs` en XML de Tasks (`AccountTask.xml`, `MetaTask.xml`); `TrackMap.brs` solo en `AccountTask.xml`; no tocar `MainScene`. |
| Cambios en Nuvio cloud | No se toca: sigue guardando numeracion local/add-on; solo se traduce al borde Trakt/MDBList. |
| Divergencia de cache add-on vs Cinemeta | `MetaTask` guarda la lista real que ve la ficha; `NextUp_Fresh` prefiere esa cache y solo usa Cinemeta como fallback; fingerprint invalida al cambiar lista. |
| Simkl o calificaciones siguen desalineados | Declarado fuera de MVP; fase 2 cubre ratings; Simkl queda en 6D-3 con investigacion previa. |
| Regresion de series ya alineadas | Si `Ep_SameStructure` es verdadero, no se altera nada; en reverso solo se mapea si el add-on no tiene ese `season/episode` exacto (regla upstream). |

### 6.3 Recomendacion

**Conviene portarlo, pero en dos pasos y despues de cerrar la validacion TV pendiente de 5C/6B.** No
conviene copiar/portar todo 1.3.8 de una vez: el nucleo puro y el mapeo Trakt son acotados, no tocan
UI ni contrato cloud y resuelven el caso mas visible (anime partido con Trakt en scrobble, marcar visto,
Continuar viendo y siguiente episodio). El MVP 6D-1 es una unidad de ~800-1000 LOC con pruebas
deterministas y riesgo controlado; MDBList/TMDB y calificaciones justifican una segunda iteracion
(6D-2) por las peticiones extra a TMDB y la clave opcional. Simkl debe quedar explicitamente fuera
hasta investigar su fuente de episodios.

Si el equipo decide no abrir una ventana de implementacion ahora, el diseno puede archivarse sin
impacto: el fork no tiene regresion nueva respecto a la base; el comportamiento actual convive con
numeracion sin mapear, pero cada release que agregue mas tracking (Simkl, ratings, remotos) aumenta la
deuda. Recomendacion operativa: ejecutar 6D-1 como siguiente tarea de tracking tras el smoke TV de
5C/6B, y solo entonces evaluar 6D-2.
