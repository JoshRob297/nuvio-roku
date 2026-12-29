# Revision Tecnica e Integracion de Fases 2B y 2C (`JoshRob297/nuvio-roku-integration`)

- **Rama de integracion:** `JoshRob297/nuvio-roku-integration` (base `c03e3a10`).
- **Orden de integracion ejecutado:** `2B deepseek-store-net` (`2f2651e1`, fast-forward) -> `2C deepseek-shell` (`24b2dbe8` -> `b72905b9`, unico conflicto en `tests/run.js` resuelto) -> correcciones criticas de revision del lead (`1dfdcaaf`) -> este informe.
- **Lead tecnico:** Neon (`orca_session_id:eaeb65ec-2aa2-4ea0-aabd-6e87fd164012`).

---

## 1. Revision Tecnica por Subagente y Defectos Corregidos

### 1.1 `2B: deepseek-store-net` (`2f2651e1`)
- **Frontera de archivos:** Cumplida al 100%; no toco `MainScene.*`, `Util*.brs`, `views/**`, `I18n.brs` ni `PosterCacheTask.brs`.
- **Validacion positiva:**
  - `StoreWriteTask` saca el `roRegistrySection.Flush()` y las escrituras calientes de `Store.brs` del Render Thread (`Store.brs:196` solo hace `Flush()` cuando `St_IsTask()`).
  - `ProgressSaveTask` de Fase 1 sigue coexistiendo limpiamente porque corre en su propio hilo `Task`.
  - `Http_FetchHook` unifica `StreamTask` con `Http_SafeJsonParse`, timeout de `10 s` y soporte `cancelCheck`.
  - `CatalogTask` agrega SWR con `manifests_<pid>.json` (TTL `6 h`) y `home_<pid>.json` (TTL `15 min`), evitando esperar 15 s por manifests cuando hay cache valida.
  - `Playback.brs` reduce `subsWait` a `0.6 s` en runtime (`Play_SubsWaitSeconds()`) sin tocar `MainScene.xml`, agrega telemetria TTFF (`t0..t4` + `route` + `ttff-switch`) via `Dbg_Log` sin disco, y limpia `StreamTask`/`SubtitleTask` con `StopStreamTask`/`StopSubtitleTask`.
- **Defectos criticos encontrados y corregidos en `1dfdcaaf`:**
  1. **Corrupcion de indices en `components/tasks/StreamTask.brs`:** al mover `m.buckets.Unshift(added)` para `servers` y `vod` ANTES de `Http_FetchHook`, los indices de `m.buckets` se desplazaban `+1`/`+2` y `Stream_HttpHook(index, ...)` sobrescribia o mezclaba los buckets de LAN/VOD con los resultados del addon `index`. **Corregido** separando `m.earlyBuckets = []` para fuentes locales/VOD y dejando `m.buckets` 1:1 con `urls[index]`/`targets[index]`.
  2. **Overlay `m.stPending` permanente en `components/Store.brs`:** `m.stPending[name]` nunca se evictaba en la sesion; cualquier escritura posterior de un `Task` (`AccountTask` sync cloud, `ServerTask` web movil `:8888`, `ProgressSaveTask`) quedaba oculta tras el valor viejo de `m.stPending`. **Corregido** guardando `{ val, seq, ver }` solo para operaciones realmente asincronas (no para archivos criticos escritos sincronamente) y agregando `St_PendingSync()` que evicta entradas cuando `ack.applied >= seq` o cuando `St_Ver(field) > ver` (cubierto con prueba en `tests/test_http_swr.brs`).
  3. **Retorno incondicional en `components/tasks/CatalogTask.brs:40`:** `Home_ServeCache` devuelve `boolean` (`false` si no hay filas validas) pero no se evaluaba antes de `return`. **Corregido** a `if Home_ServeCache(cache, addons, prefs) then return`.

### 1.2 `2C: deepseek-shell` (`24b2dbe8` -> `b72905b9`)
- **Frontera de archivos:** Cumplida al 100%; no toco `Store.brs`, `Http.brs`, `Playback.brs` ni `tasks/*`.
- **Validacion positiva:**
  - Unificacion de `MainScene.xml` y eliminacion de `MainSceneBase.xml` + `source/main.brs` actualizado.
  - `components/core/DeviceProfile.brs` (clasificacion pura `low`/`mid`/`high` con 29 checks en `test_device_profile.brs`) y `components/ui/Router.brs`.
  - Reduccion de **7 nodos `<Video>` al arranque a 1 solo** (`PlayerScreen.xml:47`); `Hero`, `DetailsScreen`, `ExpandedCard`, `TrailerPlayer` y `LiveScreen` crean y destruyen su `<Video>` dinamicamente.
  - Retirado `I18n.brs` de tarjetas recicladas (`PosterItem`, `StreamCard`, `Hero`, `ExpandedCard`, `SettingsScreen`) y eliminado `m.global.focusCard`, condicionando `expand*` y `gif*` a perfiles no-`low`.
  - Corregidos `loadWidth`/`loadHeight` en `LiveScreen.xml` y reducido `images/glow.png` de `290,271` bytes a `36,931` bytes (paquete total baja de `1.74 MiB` a **`1.51 MiB`**).
- **Defectos criticos encontrados y corregidos en `1dfdcaaf`:**
  1. **15 XMLs sin `<function name="onUnmount" />` (y `TrackAuth.xml` sin `<function name="onMount" />`):** en Roku SceneGraph, `node.callFunc("onUnmount")` en `Router_Detach` falla silenciosamente (tragado por `try/catch`) si el XML no declara `<function name="onUnmount" />` en `<interface>`. Ninguna rutina `onUnmount()` habria corrido en TV real. **Corregido** declarando `<function name="onUnmount" />` en los 15 XMLs (`AmbientMode`, `AuthScreen`, `DetailsScreen`, `ExpandedCard`, `Hero`, `LiveScreen`, `PartyJoin`, `PartyPanel`, `ProfilePicker`, `ProfilePin`, `RatePanel`, `SettingsScreen`, `TrackAuth`, `TrailerPlayer`, `UpdatePrompt`), `<function name="onMount" />` en `TrackAuth.xml`, y agregando un gate estatico permanente en `tests/run.js`.
  2. **Observadores padre huerfanos y referencia colgante de `m.trackAuth` en `components/MainScene.brs`:** `Shell_CleanupHidden()` hacia `Router_Detach(m.trackAuth)` sin limpiar `m.trackAuth`, y los `*_Unload()` no llamaban `node.unobserveField(...)` sobre los campos observados desde `MainScene`. **Corregido** con `TrackAuth_Unload()`, `unobserveField` en los 12 `*_Unload()` y guarda `if m.keyboard <> invalid` en `onServerChanged`.
  3. **Null check faltante en `components/views/LiveScreen.brs:1227` (`onWatchdog`):** `m.video.content` sin verificar `m.video = invalid`. **Corregido**.

### 1.3 Decision de arquitectura sobre regresion IPTV Home Live
- En edicion `iptv` no-Lite, la fila "TV en vivo" del Home depende de `m.livePage.callFunc("Live_HomeData", invalid)`.
- **Decision:** **NO** volver a instanciar `LiveScreen` al arranque (romperia el ahorro de RAM/arranque en gama baja). Se acepta la carga diferida al abrir Live en Fase 2C y se programa en **Fase 3D** leer favoritos/recientes IPTV desde cache ligera sin instanciar `LiveScreen`.

---

## 2. Evidencia del Pipeline CI tras Integracion y Fixes (`1dfdcaaf`)

Comando ejecutado: `npm ci --ignore-scripts && npm run ci`.

| Gate | Resultado | Detalle |
|---|---|---|
| `npm run lint` (`bsc`) | **PASS** | `0` errores sin `ignoreErrorCodes` |
| `npm run bs1140` | **PASS** | `0` `BS1140`, `0` otros errores |
| `locale/*.json` | **PASS** | `11` archivos, `1,339` claves consistentes con `en.json` |
| `ids XML` | **PASS** | `52` componentes, `443` usos (`0` colisiones) |
| `grafo scripts` | **PASS** | `52` XML, todos los `onUnmount`/`onMount` declarados en `<interface>`, `UtilPure` 0 deps |
| Suites `brs-node --no-sg` | **PASS** | **9 suites, 844 verificaciones** |
| `npm run package` | **PASS** | `dist/nuvio-roku.zip`: **726 archivos, `1,584,503` bytes (`1.51 MiB`) < `4 MiB`**, incluye `web/index*.html` |
| `<Video>` en XML al arranque | **PASS** | **1** (`components/views/PlayerScreen.xml:47`, bajado desde 7) |

---

## 3. Plan Priorizado de Fase 3 (Siguiente Grupo DeepSeek)

Todos los workers de Fase 3 parten del HEAD de `JoshRob297/nuvio-roku-integration`, mantienen `npm run ci` en verde (`0` `BS1140`, `0` colisiones XML, `.zip <= 2.0 MiB`) y no hacen push a `upstream` ni PRs.

### Prioridad 1 — Worker 3A: `deepseek-player-zero-video` (0 `<Video>` al arranque + retirar `uiAct` + `UtilPure` sin `Flush`)
- **Por que P1:** Cierra los dos ultimos compromisos grandes de Render Thread / arranque antes de la prueba en la TV fisica del owner.
- **Alcance y archivos:**
  1. **`PlayerScreen` lazy (`0` `<Video>` al arranque):** proteger accesos a `m.player`/`m.playerVideo` en `components/Playback.brs` + `MainScene.brs` con `Player_Ensure()` / `Player_Unload()` (destruyendo `PlayerScreen` o su nodo `<Video>` al cerrar `closePlayer_Run`), logrando **0 `<Video>` instanciados al arrancar**.
  2. **Retirar las ultimas 3 llamadas `sec.Flush()` en UI (`components/UtilPure.brs:832, 858, 865`):** mover `Screen_Save`, `Perf_SetMode` y `Perf_Learn` para que usen la cola asincrona de `StoreWriteTask` (o un helper de registro sin `Flush()` en Render Thread), dejando **0 `Flush()` sincronos en hilo UI en todo el codigo**.
  3. **Retirar las 87 referencias restantes a `m.global.uiAct`:** limpiar `PlayerScreen.brs` (33), `PlayerExtras.brs` (11), `StreamsScreen.brs` (9), `ListScreen.brs` (6), `NavRail.brs` (5), `ReminderCard.brs` (3), `RecentSearches.brs` (3), `PosterItem.brs` (3), `LiveWatch.brs` (3), `DiscoverBar.brs` (3), `Toast.brs` (2), `SourcesPanel.brs` (2), `Avatar.brs` (2), `ActionSheet.brs` (2) y eliminar el campo `uiAct` de `MainScene.brs`.

### Prioridad 2 — Worker 3B: `deepseek-i18n-fanin` (`I18nService` / reduccion de copias i18n + reduccion de fan-in de `MainScene.xml`)
- **Por que P2:** Reduce el consumo de RAM por VM (copia profunda de `m.global.i18n` de ~100 KB en cada vista) y el tiempo de arranque por compilacion de 33 scripts en `MainScene.xml`.
- **Alcance y archivos:**
  1. **Reducir fan-in de `MainScene.xml` (de 33 scripts hacia `<= 16` en un primer paso seguro):** mover logica de `Settings`/`Auth`/`Party`/`CloudUi`/`RatingsUi`/`LiveUi`/`VodUi` que solo corre en sus pantallas o Tasks fuera del scope raiz de `MainScene.xml` (empezando por los modulos que solo dependen de `Http` y obligan a cargar `Http.brs`/`Debrid`/`Plex`/`Cloud`/`Servers` en `MainScene.xml`).
  2. **Eliminar deep-copy masivo de `m.global.i18n`:** implementar traduccion por demanda (`I18nService` singleton con `callFunc` o particion por pantalla) en las pantallas secundarias que aun leen `m.global.i18n`, conservando `L()` y los 11 `locale/*.json` intactos.
  3. **Limpiar `m.global.storeFiles`:** retirar el campo `storeFiles` de `m.global` si ya no es necesario tras `StoreWriteTask` + cache en `Store.brs`.

### Prioridad 3 — Worker 3C: `deepseek-polish-iptv-lint` (Paridad IPTV Home sin `LiveScreen` + `bslint` strictness + assets)
- **Por que P3:** Cierra la unica regresion funcional menor de 2C y endurece la calidad estatica antes de Fase 4 (TV fisica).
- **Alcance y archivos:**
  1. **Paridad IPTV Home Live sin instanciar `LiveScreen`:** leer favoritos/recientes IPTV desde `IptvPrefs.brs` / cache en disco en `LiveUi.brs` (`Live_HomeRows`) sin requerir `m.livePage`, recuperando la fila "TV en vivo" en el Home de edicion IPTV manteniendo `LiveScreen` 100% lazy.
  2. **Corregir los 2 `BSLINT1003` reales en `components/Iptv.brs:818`** (`start1`/`stop1` sin inicializar en todas las ramas) y activar `bslint` en `npm run ci` con reglas de strictness (desactivando solo ruido de estilo preexistente `BSLINT3014`/`3005`/`3007`/`3017`).
  3. **Ajuste de `manifest` y assets:** evaluar `splash_min_time=0` (o `300`) en `manifest:10` y auditar iconos duplicados no usados en `images/s/` (`281 KB`).

*Secuencia recomendada:* **3A primero** (toca `MainScene.brs`, `Playback.brs`, `UtilPure.brs` y `views/*.brs` de `uiAct`), en paralelo con **3C** en su alcance aislado (`components/Iptv.brs`, `components/LiveUi.brs`, `bslint` config, `manifest`/assets); lanzar **3B** justo despues de integrar 3A para refactorizar el fan-in de `MainScene.xml` e `I18n` sin conflictos. Tras Fase 3, pasar a **Fase 4 (benchmark A/B en la Roku TV fisica del owner)** comparando `v0.2.2` (`a4f130e6`) contra nuestra build optimizada.
