# Render, memoria y cache en `PosterItem` / `MainScene` / `PosterCacheTask`

- **Rama:** `JoshRob297/nuvio-roku-ds-render` (worktree `nuvio-roku-ds-render`)
- **Base:** `Esmequiinn/NuvioTVSmart-Roku` v0.2.2 (`a4f130e`)
- **Alcance:** tareas P4, P5, P6, P7 del informe Neon (`INFORME_NEON_FORK_VS_SCRATCH.md`, seccion 2.6). Sin features nuevas, sin branding.
- **Archivos tocados:** `components/MainScene.brs`, `components/views/PosterItem.brs`, `components/views/PosterItem.xml`, `components/tasks/PosterCacheTask.brs`. No se tocaron `Util.brs`, `Playback.brs`, `Streams.brs` ni `ServerTask.brs` (propiedad de `deepseek-perf`), ni archivos de CI/tests de `deepseek-ci`.
- **Nota de rigor:** no hubo Roku fisico. Los cambios son estaticos y verificados con `bsc`; los impactos en RAM/GPU/FPS son estimaciones a medir en TV (seccion 6).

## 1. Resumen de cambios

| ID | Area | Que se cambio | Ganancia esperada (estimada) |
|---|---|---|---|
| P7 | `onMemWarning()` | Libera caches en RAM, cancela `PosterCacheTask`, oculta y destruye nodos GIF, resetea `gifCard`/`gifUrl` globales. Throttle de 2 s para rafagas de eventos. | Evita OOM/crash en Express/TV economicas cuando Roku emite `LowGeneralMemory`; libera potencialmente cientos de KB a varios MB de AA + nodos + texturas. |
| P5 | `PosterItem` sin `MaskGroup` | `MaskGroup` reemplazado por `Group` plano con `Poster` (`art`, `shade`) y esquinas redondeadas mediante `Mask_Caps` (4 `Poster` 22x22 de `cap_*.png` con `blendColor` de fondo). | Elimina 1 pase offscreen/mask texture por tarjeta visible; +4 nodos pequenos por tarjeta. |
| P4 | `uiAct` | Helper `noteAct()` en `PosterItem`: no escribe si el valor no cambio; `onItemFocus` solo marca en transicion real de foco (`focused <> m.reported`), no en cada `focusPercent`. | Elimina escrituras redundantes de `m.global.uiAct` durante animacion de foco/scroll (antes ~60 Hz por tarjeta enfocada). |
| P6 | `Gif_Load()` | Max 8 frames en modo ligero / 12 normal (antes 30); carga con ventana de concurrencia 2/3 (antes 30 simultaneas); `Gif_Hide()` destruye nodos y limpia estado; `Gif_Pump()` secuencial; guardas contra eventos stale. | Reduce ~60-73% de nodos, texturas y descargas HTTP por GIF; elimina residuo permanente de nodos GIF. |
| P6 | `PosterCacheTask` + `m.posterMap` | `m.posterMap` FIFO capado a 160 entradas (`m.posterOrder`). Disco `cachefs:/p/` con indice `index.json`, cap de 120 `.img`, edad maxima 7 dias, gracia de 300 s y exclusion de archivos en uso inmediato (`live`). | Evita crecimiento infinito de RAM y de `cachefs:/p/` en sesiones largas. |

## 2. Detalle por tarea

### 2.1 `onMemWarning()` real (P7)

**Antes (`MainScene.brs:1347-1349`):** solo `Dbg_Log("memory warning" + Dbg_Mem())`.

**Ahora (`MainScene.brs:1359-1375`):**
- `m.memWarnClock`/`m.memWarnAt`: ignora repeticiones dentro de 2 s (el field `memWarning` tiene `alwaysNotify="true"` y `source/main.brs:33-57` lo activa con `roAppMemoryNotificationEvent` y `LowGeneralMemory`).
- `Poster_Stop()`: cancela `PosterCacheTask` activo (evita descargas y AA `result` pendientes).
- `Gif_Hide()`: detiene timers, oculta capa, desobserva `loadStatus`, limpia `uri`, destruye hijos de `gifArt` y resetea `m.gifPosters`, `m.gifState`, `m.gifLoading`, `m.gifLoadNext`, `m.gifUrl`, etc.
- Limpia `m.global.gifUrl=""` y `m.global.gifCard=invalid` (cierra cualquier re-registro pendiente; `PosterItem.Gif_Update` ahora comprueba que `global.gifCard` siga siendo el mismo nodo para no quedar "muerto").
- Vacia `m.metaCache = {}` + `m.metaCacheCount = 0` (usado tambien por `Playback.brs`, `Menus.brs`, `Settings.brs`, `Sheet.brs`, `VodUi.brs`; todos toleran AA vacio).
- Vacia `m.logoCache = {}` (usado en `MainScene.brs:1203,1235,1782,2033`).
- Vacia `m.posterMap = {}` y `m.posterOrder = []` (usados en `Poster_Localize`/`onPosterCache`).

**Verificacion de usos (grep):**
- `m.metaCache`: lecturas con `m.metaCache[...]`; al ser `{}` siempre es valido. `m.metaCacheCount` solo se usa en `cacheMeta()`.
- `m.logoCache`: todas las lecturas comprueban `<> invalid` o indexan sobre AA valido; `onLogoFound` lo recrea si `invalid`.
- `m.posterMap`: `Poster_Localize` retorna si `invalid`; `onPosterCache` lo recrea si `invalid`.
- `m.gifPosters`, `m.gifState`, `m.gifUrl`: se recrean en `Gif_Load()` al siguiente `Gif_Show`.
- No se limpian `m.manifests`, `m.catalogs`, `m.stack`, `m.ctx`, `m.searchRoot` ni `m.global.storeFiles` porque son estado activo de UI/navegacion, no caches. No se limpia `m.stCache`/`m.watchedCache` (Store) porque recargarlos implica lectura sincrona de JSON en el render thread en pleno aviso de memoria; el ahorro no compensa el stall.

### 2.2 `PosterItem`: sustitucion de `MaskGroup` (P5)

**Antes:** `PosterItem.xml:20-23` tenia `<MaskGroup id="mask" maskUri=...>` envolviendo `art` y `shade`; `PosterItem.brs` elegia `mask_poster/landscape/square.png`, llamaba `Mask_Apply(m.mask, w, h)` y `Mask_Caps(...)` solo como fallback para `directfb`/resolucion baja.

**Ahora:**
- `PosterItem.xml:20-23`: `<Group>` plano conteniendo `art` y `shade` (sin `maskUri`).
- `PosterItem.brs:252`: `Mask_Caps(m.capsHolder, w, h, 22, "0x0C0C0FFF", true)` siempre. `Mask_Caps` (`Mask.brs:36-60`) crea/reutiliza 4 `Poster` `cap_tl/tr/bl/br.png` de 22x22 en `capsHolder` (que ya existia en el XML) con `blendColor` igual al fondo `0x0C0C0FFF`, emulando las esquinas redondeadas sin pase offscreen. `Mask.brs` no se modifico: se reutiliza el parametro `force` ya existente.
- Se elimino `m.mask = findNode("mask")` y las ramas de `maskUri` en `onSize`.

**Tradeoff visual/riesgo:**
- El look de esquinas redondeadas se conserva mediante los caps (mismo mecanismo que ya usaba el modo `directfb`/HD de la app).
- Limitacion: los caps son opacos del color de fondo; si una tarjeta queda sobre un fondo no uniforme (p. ej. degradado/hero brillante detras), las 4 esquinas muestran el color `0x0C0C0FFF` en vez de transparencia real. En Home las filas estan sobre fondo oscuro; en Discover/Search/Library tambien. Debe verificarse visualmente en TV; si molesta, se puede ajustar el color o el radio.
- El ajuste `corners` (`off` = "Tapar esquinas") queda funcionalmente equivalente para posters (todos usan caps); el ajuste sigue afectando `Avatar`, `ExpandedCard`, `DetailsScreen`, `PlayerScreen`, etc. que conservan `MaskGroup`.
- Conteo estimado por tarjeta: **-1 `MaskGroup` (pase offscreen + mask texture 200x300/400x225/240x240)**, **+4 `Poster` 22x22** (solo la primera vez que se hace `onSize`; se reutilizan en cambios de tamano). El ahorro de VRAM puede ser ~240 KB por mask no compartido si Roku no cachea la mask por URI; a confirmar con `roAppMemoryMonitor` y perfilado GPU en TV.

### 2.3 `m.global.uiAct`: reducir tormenta (P4)

**Antes:** `PosterItem.brs` escribia `m.global.setField("uiAct", ...)` en `onArtStatus`, `applyShift`, `onContent`, `onSize`, `paintRing`, `onWatched` y `onItemFocus`. `onItemFocus` se dispara continuamente con `focusPercent` durante animaciones/scroll.

**Ahora:**
- Helper `noteAct(name)` (`PosterItem.brs:39-43`): valida `hasField("uiAct")`, retorna si `m.global.uiAct = name`, si no `setField`.
- Todas las llamadas usan `noteAct(...)`.
- En `onItemFocus` (`PosterItem.brs:321-335`): la marca se movio despues de `if focused = m.reported then return`, asi solo escribe en transicion real de foco, no en cada tick de `focusPercent`.

**Alcance de `uiAct`:** grep completo confirma que el unico consumidor es `onUiWatch` (`MainScene.brs:677`) para el log de stalls; no controla UI ni estado. Por tanto no se rompe comportamiento visual. Otros componentes (`Hero`, `DetailsScreen`, `PlayerScreen`, etc.) siguen escribiendo `uiAct`; quedan fuera de este cambio (tarea solo PosterItem) y se documentan como pendiente.

### 2.4 `Gif_Load()` acotado (P6)

**Antes:** `Gif_FrameCount()=30`; `Gif_Load()` mantenia hasta 30 `Poster` como hijos permanentes de `gifArt` y asignaba `uri` a los 30 a la vez (30 descargas HTTP simultaneas por tarjeta GIF), con `gifTick` cada 100 ms.

**Ahora (`MainScene.brs:2138-2240`):**
- `Gif_FrameCount()`: **8** en modo ligero (`Perf_Light()`, que incluye `App_Lite()`), **12** normal (antes 30).
- `Gif_Window()`: concurrencia maxima **2** light / **3** normal (antes 30).
- `Gif_MinFrames()`: umbral de arranque **4** light / **6** normal (antes 8); si hay fallos se usa `min(umbral, m.gifEnd)`.
- `Gif_Load()`: desobserva/limpia/elimina nodos previos de `gifArt`, crea exactamente `Gif_FrameCount()` posters, inicia timers y llama `Gif_Pump()`.
- `Gif_Pump()`: encola frames mientras `m.gifLoadNext < m.gifEnd` y `m.gifLoading < ventana`.
- `onGifFrame()`: ignora `loading`, valida que el nodo pertenezca a la generacion actual (`m.gifPosters[i].isSameNode(p)`), decrementa `m.gifLoading`, registra `ready`/`failed`, llama `Gif_Pump()`, y arranca con `Gif_MinFrames()` en vez de 8 fijo. Si falla el frame 0 mantiene `Gif_Next()` (fallback de stage); si falla `i>0` acota `m.gifEnd=i` y deja de pedir frames nuevos.
- `Gif_Hide()` (`MainScene.brs:2089-2110`): ahora limpia **siempre** (no solo si `m.gifUrl <> ""`), destruye hijos de `gifArt` con `removeChildrenIndex`, resetea `m.gifPosters=[]`, `m.gifState={}`, `m.gifUrl=""`, contadores y `gifShown`. Se llama al cambiar de fila/foco, al entrar a ambient, al abrir overlays y en `onMemWarning`.
- `init()` inicializa `m.gifState`, `m.gifLoading`, `m.gifLoadNext`, `m.gifEnd`, `m.gifShown`, `m.gifPlayed`.

**Riesgo:** el GIF resultante tiene menos frames (8/12 vs 30), por lo que el loop es mas corto y potencialmente menos fluido; `Perf_Light()` reduce aun mas. A validar en TV que el efecto visual siga siendo aceptable y que el fallback `Gif_Next`/stage 1 (`postimg.cc` via DuckDuckGo) siga funcionando. La ventana de concurrencia 2/3 puede tardar algo mas en arrancar con red lenta; el timer `gifWait` de 7 s sigue como respaldo.

### 2.5 Cache de posters con presupuesto (P6)

**RAM (`MainScene.brs:665-683`):**
- `onPosterCache`: mantiene `m.posterOrder` (array FIFO de claves) y `m.posterMap` (url -> ruta local). Cap **160 entradas**; al exceder, elimina la clave mas antigua de `m.posterOrder` y del map.
- `onMemWarning` resetea ambos.

**Disco (`PosterCacheTask.brs`):**
- `Pc_MaxFiles() = 120` (cuota aprox; cada `.img` de poster ~10-30 KB => ~2-4 MB max).
- `Pc_MaxAge() = 7 * 86400` s.
- `Pc_Grace() = 300` s: no borra archivos con menos de 5 min de antiguedad aunque se supere la cuota.
- Indice `cachefs:/p/index.json` (o `tmp:/p/` si `cachefs` falla) con `{ "<md5>.img": <epoch_seg> }`; al hacer hit en cache se actualiza el timestamp (LRU aproximado por acceso), al descargar con exito se registra.
- `Pc_Trim()` al finalizar (no en `cancel` para no hacer I/O extra):
  - Fusiona el indice en disco con el de esta tarea (minimiza carreras entre `PosterCacheTask` de MainScene y de Hero).
  - Descarta entradas cuyo `.img` ya no existe.
  - Adopta huerfanos con timestamp actual (evita borrar archivos de versiones previas de golpe).
  - Borra archivos con edad > 7 dias que no esten en `current` (los entregados en esta corrida), evitando archivos en uso inmediato.
  - Mientras `present.Count() > 120`, borra el mas antiguo fuera de `current` y con antiguedad >= 300 s.
  - Escribe `index.json`.
- El resultado `m.top.result` no cambia de contrato (`AA url -> path`).
- `slots` y timeout de 20 s se conservan; solo se agrego el indice y la poda. Si un archivo cacheado se borra, `PosterItem.onArtStatus` ya tiene fallback a `item.remote` si la imagen falla.

### 2.6 Revision de `m.global` (P1/2f)

Se revisaron los campos globales que agrega `MainScene` (`MainScene.brs:100-156`): `accent`, `focusCard`, `expandShift`, `expandIndex`, `syncDirty`, `corners`, `uiAct`, `iptvGen`, `storeIndexReady`, `passStar`, `storeFiles`, `activity`, `stVer`, `trackPush`, `stVerBig`, `gifUrl`, `gifCard`, `expandRow`. Todos tienen consumidores/escritores en otros componentes (`PosterItem`, `ExpandedCard`, `Hero`, `DetailsScreen`, `LiveScreen`, `Store`, `Ambient`, etc.) o son observados por la propia escena; moverlos a `m` romperia el contrato entre componentes y chocaria con otros cambios en curso. **Conclusion:** no se movio ningun campo global en esta tarea. Se deja como candidato a fase de shell/arquitectura de Neon (p. ej. reemplazar `uiAct` por un contador local en MainScene o un helper compartido).

## 3. Verificacion ejecutada

Sin Roku fisico. Se ejecuto BrighterScript 0.73.10 (`bsc`) con config temporal fuera del repo (`/tmp/opencode/bsconfig-dsrender.json`), apuntando al worktree:

```
/tmp/opencode/roku-clones/varanda/node_modules/.bin/bsc --project /tmp/opencode/bsconfig-dsrender.json
```

Resultado:
- **0 errores de sintaxis.**
- **98 errores `BS1140`**, identicos a la linea base documentada en `evidencia-fork-vs-scratch/08_bsc_nuvio_diagnostics.txt` (68 `Util.brs`, 13 `Debrid.brs`, 6 `Plex.brs`, 5 `Cloud.brs`, 3 `Servers.brs`, 2 `Vod.brs`, 1 `Account.brs`). Ningun error nuevo en `MainScene.brs`, `PosterItem.brs`, `PosterItem.xml` ni `PosterCacheTask.brs`.

Greps de integridad ejecutados:
- `uiAct`: unico lector `MainScene.brs:677`; todas las escrituras de PosterItem pasan por `noteAct`.
- `m.mask`: ya no se referencia en PosterItem; `MaskGroup` de PosterItem eliminado; `Mask.brs` intacto y reutilizado.
- `m.metaCache`, `m.logoCache`, `m.posterMap`, `m.gifPosters`, `m.gifState`: usos revisados (seccion 2.1).
- `PosterCacheTask`: contrato de fields (`urls`, `result`, `cancel`, `quick`, `slots`) sin cambios; `PosterCacheTask.xml` intacto.

## 4. Archivos y lineas clave

- `components/MainScene.brs`
  - `init()`: nuevos campos GIF (`~133-140`).
  - `onPosterCache()`: cap FIFO de `m.posterMap` (`665-683`).
  - `onMemWarning()`: liberacion real (`1359-1375`).
  - `Gif_Hide()`: limpieza total (`2089-2110`).
  - `Gif_FrameCount/Gif_Window/Gif_MinFrames` (`2138-2150`).
  - `Gif_Load()` / `Gif_Pump()` / `onGifFrame()` (`2161-2240`).
- `components/views/PosterItem.brs`
  - `noteAct()` (`39-43`), llamadas en handlers (`46,74,108,244,283,313,332`).
  - `onItemFocus()` marca solo en cambio de foco (`321-335`).
  - `onSize()` usa `Mask_Caps(..., true)` (`252`).
  - `Gif_Update()` re-registra si `global.gifCard` cambio (`290-309`).
- `components/views/PosterItem.xml`
  - `20-23`: `Group` plano en lugar de `MaskGroup`.
- `components/tasks/PosterCacheTask.brs`
  - Indice y carga (`19-125`), `Pc_Trim()` (`127-203`), cuotas (`5-15`).

## 5. Riesgos y limites conocidos

1. **Sin prueba en TV:** no se midio RAM, VRAM, FPS ni tiempo de arranque reales. Los caps de esquinas y la ausencia de `MaskGroup` deben validarse visualmente (esquinas sobre fondos claros, cambio de tamano en RowList, cards `folder`/`seeall`/`channelKey`, modo `corners=off`).
2. **GIF reducido:** menos frames y concurrencia limitada pueden hacer el GIF mas corto/lento en arrancar; verificar `giphy`, `postimg.cc` (stage 1) y fallo de red (no debe quedar `gifLayer` visible ni nodos huerfanos).
3. **Poda de disco:** el indice JSON se escribe desde `PosterCacheTask` (hilo Task, no render); tareas concurrentes de MainScene y Hero pueden pisar timestamps (se mitiga fusionando el indice al final). Si `index.json` se corrompe, los `.img` se adoptan como huerfanos con timestamp actual y no se borran de inmediato.
4. **`m.global.gifCard` en `onMemWarning`:** al invalidarlo, un GIF enfocado no se reanuda hasta el siguiente evento de foco/`onContent`; es intencional para liberar memoria. Verificar que al mover foco y volver el GIF se recupere.
5. **Otros `MaskGroup`:** `ExpandedCard`, `DetailsScreen`, `Avatar`, `PlayerScreen`/`PlayerExtras`, `NavRail`, `ProfilePicker` siguen usando `MaskGroup`; fuera del alcance de esta tarea (posible siguiente fase).
6. **Otros `uiAct`:** `Hero.onTween`, `ExpandedCard.onTween` y otros siguen escribiendo `uiAct` con frecuencia; solo se acoto PosterItem.

## 6. Que medir en Roku fisico (checklist)

- **Arranque:** tiempo hasta `AppLaunchComplete` (frio/caliente) antes vs despues; `Dbg_Mem()` al arrancar y tras abrir Home/Details/Player 5 veces.
- **RAM:** `roAppMemoryMonitor.GetChannelAvailableMemory()` y `GetMemoryLimitPercent()` tras scroll de 20+ filas, tras 10 GIFs distintos y tras forzar `onMemWarning` (bajar memoria / `scene.memWarning = true` en debug). Verificar que `m.metaCache/m.logoCache/m.posterMap` queden vacios y la UI siga navegable.
- **Stalls/FPS:** contador `stall >2000ms` de `onUiWatch` durante 5 min de scroll horizontal/vertical y en Discover; FPS percibido y suavidad de `focusPercent`.
- **GPU/memoria de texturas:** comparar visualmente bordes/esquinas de posters (fondo oscuro y claro), consumo de memoria con `MaskGroup` original vs caps; vigilar artifacts de `cap_*.png` en `directfb` y HD.
- **GIFs:** tiempo hasta primer frame, frames efectivamente descargados (contar requests a `wsrv.nl`), limpieza de `gifArt.getChildCount()` al cambiar de fila; probar fallo de red y stage 1 `postimg.cc`.
- **Cache disco/RAM:** inspeccionar `cachefs:/p/` (numero de `.img` <= 120, `index.json` valido), `m.posterMap` <= 160 entradas; probar cambio de perfil, cierre/reapertura del canal y que posters cacheados sigan cargando o caigan a `remote`.
- **Logs:** buscar `memory warning`, `memory released`, `stall ... | ...` en `/log` o `cachefs:/nuvio_debug.log`.

## 7. Pendientes sugeridos

- Validar en Roku Express/3900 y un Stick 4K; ajustar umbrales (`Gif_FrameCount/Gif_Window`, cap 120/160, gracia 300 s) con datos reales.
- Evaluar quitar `MaskGroup` tambien en `ExpandedCard` y `DetailsScreen` (con el mismo patron de caps) si la prueba en TV confirma buen look.
- Revisar si conviene exponer `cachefs:/p` en diagnostica/limpieza manual desde ajustes.
- Refactor de shell (lazy views, unificar `MainScene`/`MainSceneBase`, campos `m.global`) queda para la fase de Neon.
