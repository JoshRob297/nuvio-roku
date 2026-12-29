# Fase 3C — Paridad IPTV Home sin `LiveScreen`, `bslint` y ajuste de `manifest`/assets

- **Rama:** `JoshRob297/nuvio-roku-ds-polish-iptv-lint` (worktree de `JoshRob297/nuvio-roku-integration`, base `e3b56e9a`).
- **Worker:** `deepseek-polish-iptv-lint` (prioridad 3, Fase 3C).
- **Alcance:** recuperar la fila "TV en vivo" del Home IPTV sin instanciar `LiveScreen`, corregir los 2 `BSLINT1003`, activar `bslint` en CI, evaluar `splash_min_time` y auditar `images/s/`.
- **Frontera respetada:** no se tocaron `Playback.brs`, `Store.brs`, `UtilPure.brs`, `MainScene.*`, `PlayerScreen.*`, `PlayerExtras.brs`, `StreamsScreen.brs`, `ListScreen.brs`, `NavRail.brs`, `ReminderCard.brs`, `RecentSearches.brs`, `PosterItem.brs`, `LiveWatch.brs`, `DiscoverBar.brs`, `Toast.brs`, `SourcesPanel.brs`, `Avatar.brs`, `ActionSheet.brs`, `I18n.brs`, `Http.brs`, `CatalogTask.*`, `StreamTask.*`, `docs/PHASE3_ZERO_VIDEO_UIACT.md` ni archivos de 3A. Unico archivo compartido tocado: `components/views/LiveScreen.brs` (2 lineas de evento `channels` para refrescar la cache del Home, ver seccion 1.4).

---

## 1. Paridad IPTV Home Live sin instanciar `LiveScreen`

### 1.1 Problema de partida
En Fase 2C `LiveScreen` paso a ser lazy (`m.livePage = invalid` hasta abrir TV en vivo). `Live_HomeRows()` (`components/LiveUi.brs:718`) retornaba `[]` cuando `m.livePage = invalid`, por lo que en edicion IPTV no-Lite el Home perdia las filas "Canales favoritos" / "Canales recientes". `MainScene.brs` solo llamaba `Live_HomeInsert(content)` y `Live_HomeOnly()`; ambos dependian de `m.livePage`.

### 1.2 Solucion: snapshot ligero en `cachefs:/iptv_home_<pid>.json`
Se agrego un cache compacto (solo favoritos + recientes, no los miles de canales) generado en hilo `Task` y leido por `LiveUi` sin crear `LiveScreen`:

- **`components/IptvPrefs.brs:70-250`** (nuevo bloque de funciones):
  - `Iptv_HomeFavOrder()` (`:70`) lee `iptvFavs_<pid>` de `Store` (mismo contrato que `Live_FavLoad`/`Live_FavToggle`), deduplicado.
  - `Iptv_HomeRecentKeys()` (`:86`) lee `iptvRecent_<pid>`.
  - `Iptv_HomeCachePath()` (`:98`) -> `cachefs:/iptv_home_<pid>.json`.
  - `Iptv_HomeSig()` (`:102`) firma de listas IPTV visibles para el perfil activo (mismo criterio de visibilidad propio/compartido que `Iptv_Lists`). Se implemento local para que `IptvPrefs.brs` siga siendo autocontenido en los scopes de `LiveScreen.xml`, `ServerTask.xml` y `MainScene.xml` (sin depender de `IptvLists.brs`).
  - `Iptv_HomeClock` / `Iptv_HomeLeft` / `Iptv_HomeItemOf` (`:127-176`): formateo de programa actual/siguiente, porcentaje y "Quedan ..." equivalente a `Live_HomeItem`.
  - `Iptv_HomeDataFromChans()` (`:178`): **funcion pura** que filtra canales ocultos, aplica renombres (`Names`), valida que la clave exista en el indice de canales y arma `{ favs: [], recent: [] }` en el formato que consume `Live_HomeRowOf` (`k`, `n`, `l`, `g`, `now`, `d`, `pct`, `left`, `next`).
  - `Iptv_HomeChansFromPack()` (`:207`): extrae del `pack` de `Iptv_Load` (`keys`/`rows` TSV) solo los registros de claves favoritas/recientes, sin cargar el listado completo en RAM de Render Thread.
  - `Iptv_HomeCacheRead()` (`:237`): valida `fmt=1`, `pid` y `sig`; devuelve `invalid` si la cache no corresponde al perfil/listas actuales.
- **`components/tasks/IptvTask.brs:81-108`** nuevo modo `mode = "home"`:
  - Ejecuta `Iptv_Load(false)` en el hilo `Task` (aprovecha `cachefs:/iptv_rows_*.txt`/`iptv_channels_*.json` cuando existen; si no, carga inicial como antes hacia `LiveScreen`).
  - Toma favoritos/recientes/`Hidden`/`Names` de `Store`, pide guia solo para esos canales via `Iptv_Guide(ids, epgShift*60)` y escribe `FormatJson(data)` en `cachefs:/iptv_home_<pid>.json` atomico por archivo (`WriteAsciiFile` en hilo Task, no Render Thread).
  - En `App_Lite()` no hace trabajo y escribe cache vacia.
- **`components/LiveUi.brs`**:
  - `Live_HomeRows()` (`:776-795`): si `m.livePage` existe usa `Live_HomeData` como antes; si no, lee `Iptv_HomeCacheRead()` (cache RAM `m.liveHomeData` por `pid`) y lanza `Live_HomeKick(false)`.
  - `Live_HomeKick(force)` (`:741-756`) crea `IptvTask` modo `home` una vez por `pid|sig`; `onLiveHomeDone()` (`:758-774`) recarga la cache y llama `Live_HomeRefresh()`.
  - `Live_HomeInsert()` (`:826`), `Live_HomeOnly()` (`:858`) y `Live_HomeRefresh_Run()` (`:873`) ya no exigen `m.livePage`; la fila aparece tambien en el estado vacio (`showEmptyState` -> `Live_HomeOnly`).
  - `Live_HomeFavToggle()` (`:729`) permite marcar/quitar favorito desde la hoja del Home cuando `LiveScreen` aun no existe.
  - `Live_Select()` (`:894`) hace `Live_Ensure()` bajo demanda si se elige "Ver el canal ahora" desde la hoja del Home.
  - Eventos `channels`/`epg` (`:54-63`) fuerzan `Live_HomeKick(true)` para refrescar la cache tras cargar Live, cambiar favoritos, renombrar, ocultar o actualizar EPG.
  - `liveHome` -> `unrecent` (`:206-223`) invalida `m.liveHomeData` y refresca la cache.
- **`components/views/LiveScreen.brs:1403,1411`**: al ocultar/mostrar todos (`hide`/`unhideAll`) emite `m.top.event = { action: "channels" }` para que la copia en disco del Home refleje el cambio. `LiveScreen` sigue siendo 100% lazy (solo se instancia al abrir TV en vivo o elegir un canal desde el Home).

### 1.3 Pruebas
- **`tests/test_iptv_home.brs`** (nuevo, 22 verificaciones en `brs-node --no-sg`): cubre `Iptv_HomeDataFromChans` (favoritos/recientes, deduplicado, ocultos, renombres, guia actual/siguiente, pct/left, sin guia, entradas invalidas) e `Iptv_HomeChansFromPack` (parseo TSV selectivo).
- Registro de 1 linea en **`tests/run.js:260`**.

### 1.4 Limitaciones conocidas de la cache Home
- El item de cache incluye EPG actual/siguiente si la guia ya existe o el `IptvTask` la lee; no incluye arte TMDB (`art`/`backdrop`) que `Live_HomeItem` resuelve via `Live_ArtFor`/`Iptv_Art` (requiere red y cache de arte). El logo del canal (`c.l`) si se conserva.
- La primera vez que se abre el Home IPTV sin cache previa, la fila aparece cuando termina `IptvTask` (~red de listas/EPG) y `Live_HomeRefresh` reinserta la fila.
- `Live_HomeKick` corre `Iptv_Load(false)` y `Iptv_Guide` en un hilo `Task`; la lectura de cache en Render Thread es un JSON pequeno (solo favoritos + recientes, tope 20 recientes), no el listado completo.

---

## 2. `bslint` y correccion de `BSLINT1003`

### 2.1 Hallazgos iniciales con `@rokucommunity/bslint 0.8.50` (config defaults)
Al activar el plugin sobre la base `e3b56e9a` aparecieron `565` diagnosticos (el CLI reportaba errores de strictness + estilo):

| Regla | Cantidad | Tipo | Tratamiento |
|---|---:|---|---|
| `BSLINT3014` (`aa-comma-style`) | 523 | estilo | desactivada (ruido preexistente en todo el repo) |
| `BSLINT1005` (`unused-variable`) | 20 | warning strictness | **activa como `warn`** (se conserva visibilidad) |
| `BSLINT1006` (`unused-parameter`) | 9 | warning strictness | **activa como `warn`** |
| `BSLINT3005` (`block-if-style`) | 7 | estilo | desactivada (archivos preexistentes fuera de alcance) |
| `BSLINT3007` (`condition-style`) | 2 | estilo | desactivada |
| `BSLINT1003` (`assign-all-paths`) | 2 | error real | **corregidos en `components/Iptv.brs`** |
| `BSLINT3017` (`eol-last`) | 1 | estilo | desactivada |
| `BSLINT3008` (`named-function-style`) | 1 | estilo | desactivada (esta en `MainScene.brs`, prohibido para 3C) |

### 2.2 Correccion `BSLINT1003`
- **`components/Iptv.brs:784-790`**: en `Iptv_EpgParse` se inicializan `start1 = 0` y `stop1 = 0` antes de la rama `if ch <> ""`. Sin cambio de comportamiento: `keep` sigue siendo `false` salvo que `ch <> ""`, `stop1 > fromT` y `start1 < toT and stop1 > start1`; solo desaparece el uso de variable sin asignar en todas las rutas.

### 2.3 Activacion en CI
- **`bslint.json`** (nuevo): config del plugin.
  - Strictness activa: `assign-all-paths: error`, `unsafe-path-loop: error`, `unsafe-iterators: error`, `consistent-return: error`, `unreachable-code: warn`, `case-sensitivity: warn`, `unused-variable: warn`, `unused-parameter: warn`, `no-regex-duplicates: warn`.
  - Estilo desactivado (solo ruido preexistente justificado arriba): `aa-comma-style`, `block-if-style`, `condition-style`, `named-function-style`, `anon-function-style` se deja `auto`, `eol-last`; `inline-if-style: then` se mantiene activa (0 hallazgos); `no-print`/`no-todo`/`sorted-imports`/`color-*`/`type-annotations` quedan `off` como en defaults.
- **`bsconfig.json:21-24`**: carga del plugin `@rokucommunity/bslint` y `lintConfig: "bslint.json"` (para que `bsc` y `bslint` usen la misma config).
- **`package.json:15-16`**: nuevo script `lint:style` (`bslint --project bsconfig.json --lintConfig bslint.json`) incluido en `npm run ci` entre `bs1140` y `test`.
- **`.github/workflows/ci.yml:24-25`**: paso nuevo `Lint de estilo y strictness (bslint)` -> `npm run lint:style`.

Resultado final: `bslint` termina con **0 errores** (exit 0) y conserva `27` warnings informativos `BSLINT1005/1006` de codigo preexistente fuera del alcance de 3C; los 2 `BSLINT1003` ya no aparecen.

---

## 3. `manifest`: `splash_min_time`

- **`manifest:10`**: `splash_min_time=1200` -> `splash_min_time=0`.
- **Justificacion:** Roku mantiene el splash screen hasta que la escena esta lista para pintar (`AppLaunchComplete`); `splash_min_time` solo agrega una espera artificial minima. En gama baja el objetivo es reducir arranque percibido y no penalizar 1.2 s adicionales cuando la app ya esta lista. `0` es valor valido de manifiesto Roku (milisegundos) y no afecta certificacion (los assets `splash_screen_hd/fhd`, `splash_color`, iconos `mm_icon_focus_*` permanecen intactos). Si en TV fisica se observara un flash de fondo antes de cargar Home, se puede subir a `300` sin tocar nada mas.

---

## 4. Auditoria de `images/s/` y reduccion de assets

### 4.1 Inventario real del worktree
- Antes: **412 archivos PNG, 280,891 bytes** (el plan citaba 557; el worktree integrado `e3b56e9a` ya venia con 412).
- Referencias: se rastrearon todas las apariciones literales `images/s/<archivo>` en `components/` y `source/`, mas las referencias dinamicas:
  - `*.Replace("/images/", "/images/s/").Replace(".png", "_36.png")`: botones de `DetailsScreen`, `PlayerScreen`, `PlayerExtras` (familias `ic_play`, `ic_pause`, `ic_subs`, `ic_audio`, `ic_sources`, `ic_aspect`, `ic_switch`, `ic_next`, `ic_episodes`, `ic_party`, `ic_info`, `ic_unwatched`, `ic_watched`, `ic_check`, `ic_star`, `ic_add`, `ic_trailer`, `ic_shuffle`, `ic_replay`, `chevron`).
  - `_34.png`: `StreamsScreen` (`ic_replay`).
  - `_40.png`: `NavRail` (`ic_home`, `ic_live`, `ic_search`, `ic_discover`, `ic_library`, `ic_settings`), `SettingsScreen` (`set_account`..`set_about`, 15 familias) y `PartyPanel` (`ic_add_r`, `ic_logout`, `ic_stop`).
  - `_44.png`: `ActionSheet` (`ic_check_s_44`).
  - `pkg:/images/s/mdb_` + clave (`MetaTask`: imdb, trakt, tmdb, tomatoes, audience, letterboxd, metacritic) + `mdb_*_stale/rotten`.
  - Referencias literales directas: `chevron_36`, `ic_backspace_36`, `ic_backspace_44`, `ic_check_s_24`, `ic_check_s_26`, `ic_close_26`, `ic_discover_36`, `ic_history_32`, `ic_lock_32`, `ic_next_32`, `ic_pause_36`, `ic_play_24`, `ic_play_32`, `ic_play_36`.
- **Eliminados de forma segura: 346 archivos, 222,627 bytes** (variantes de tamano no usadas y familias sin ninguna referencia en codigo/XML/manifest).
- **Conservados: 66 archivos, 58,264 bytes**:
  `chevron_36.png ic_add_36.png ic_add_r_40.png ic_aspect_36.png ic_audio_36.png ic_backspace_36.png ic_backspace_44.png ic_check_36.png ic_check_s_24.png ic_check_s_26.png ic_check_s_44.png ic_close_26.png ic_discover_36.png ic_discover_40.png ic_episodes_36.png ic_history_32.png ic_home_40.png ic_info_36.png ic_library_40.png ic_live_40.png ic_lock_32.png ic_logout_40.png ic_next_32.png ic_next_36.png ic_party_36.png ic_pause_36.png ic_play_24.png ic_play_32.png ic_play_36.png ic_replay_34.png ic_replay_36.png ic_search_40.png ic_settings_40.png ic_shuffle_36.png ic_sources_36.png ic_star_36.png ic_stop_40.png ic_subs_36.png ic_switch_36.png ic_trailer_36.png ic_unwatched_36.png ic_watched_36.png mdb_audience.png mdb_audience_stale.png mdb_imdb.png mdb_letterboxd.png mdb_metacritic.png mdb_tmdb.png mdb_tomatoes.png mdb_tomatoes_rotten.png mdb_trakt.png set_about_40.png set_account_40.png set_advanced_40.png set_appearance_40.png set_content_40.png set_debrid_40.png set_fusion_40.png set_integration_40.png set_layout_40.png set_live_40.png set_party_40.png set_playback_40.png set_profiles_40.png set_servers_40.png set_tracking_40.png`
- Verificacion estatica posterior: 0 referencias literales `pkg:/images/...` rotas en `components/`/`source/`.

### 4.2 Ahorro en paquete
| Metrica | Antes | Despues | Delta |
|---|---:|---:|---:|
| `images/s/` archivos | 412 | 66 | -346 |
| `images/s/` bytes | 280,891 | 58,264 | -222,627 (-79.3%) |
| `dist/nuvio-roku.zip` archivos | 726 | 380 | -346 |
| `dist/nuvio-roku.zip` bytes | 1,584,503 (1.51 MiB) | 1,320,252 (1.26 MiB) | -264,251 (-16.7%) |

`web/index.html` y `web/index-en.html` siguen incluidos y validados por `tests/run.js`.

---

## 5. Verificacion ejecutada

Comando: `npm ci --ignore-scripts && npm run ci` en el worktree final.

| Gate | Resultado | Detalle |
|---|---|---|
| `npm run lint` (`bsc`) | **PASS** | 0 errores; plugin `bslint` cargado con `bslint.json` (solo warnings 1005/1006) |
| `npm run bs1140` | **PASS** | 0 `BS1140`, 0 otros errores bsc |
| `npm run lint:style` (`bslint`) | **PASS** | exit 0, 0 errores; 2 `BSLINT1003` corregidos; 27 warnings informativos |
| `locale/*.json` | **PASS** | 11 archivos, 1,339 claves consistentes |
| `ids XML` | **PASS** | 52 componentes, 443 usos, 0 colisiones |
| `grafo scripts` | **PASS** | 52 XML, `UtilPure` sin dependencias, sin `1140` ignorado |
| Suites `brs-node --no-sg` | **PASS** | **10 suites, 866 verificaciones** (844 previas + 22 de `test_iptv_home.brs`) |
| `npm run package` | **PASS** | `dist/nuvio-roku.zip`: 380 archivos, **1,320,252 bytes (1.26 MiB)** < 4 MiB, incluye `web/index*.html` |

---

## 6. Riesgos y humo pendiente en TV fisica (Fase 4)

1. **Home IPTV en TV real:** confirmar que al entrar en edicion IPTV no-Lite (sin abrir "En vivo") aparecen las filas "Canales favoritos"/"Canales recientes" tras el primer `IptvTask` y que al marcar/quitar favorito u ocultar canal se refrescan en segundos. Verificar que `LiveScreen` no se instancia al arranque (0 `<Video>` y sin `LiveScreen` en host hasta pulsar "En vivo").
2. **Cache Home:** validar que `cachefs:/iptv_home_<pid>.json` se escribe en `Task` (no en Render Thread) y que al cambiar de perfil no se muestran favoritos del perfil anterior (`pid`/`sig` en cache). En `App_Lite()` la fila Home sigue deshabilitada como antes.
3. **Guia/arte en fila Home:** el item cacheado no incluye poster de arte TMDB; si se requiere paridad visual completa se puede extender `IptvTask` modo `home` para llamar `Iptv_Art` en hilo Task (pendiente fuera de este alcance).
4. **`splash_min_time=0`:** confirmar en TV que no hay flash negro visible al abrir; si ocurre, ajustar a `300`.
5. **Iconos `images/s`:** el conjunto se calculo estaticamente sobre referencias literales y dinamicas del codigo actual; en humo revisar pantallas que usan iconos (NavRail, Settings, Player, Details, Streams, ActionSheet, PartyJoin/Panel, ProfilePin/Picker, RecentSearches) para confirmar que no hay iconos en blanco por variante faltante. Si aparece alguno, restaurar la variante concreta (no se perdio ninguna referencia detectada por analisis).
6. **`bslint` warnings:** quedan `27` warnings `BSLINT1005/1006` preexistentes en archivos fuera de la frontera de 3C; no bloquean CI. No se desactivo `unused-variable`/`unused-parameter` para no ocultar deuda real.
