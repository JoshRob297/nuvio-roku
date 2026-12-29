# Arquitectura Objetivo para Roku de Gama Baja y Plan de Refactor Incremental (`nuvio-roku`)

- **Proyecto:** `JoshRob297/nuvio-roku` (fork GPL-3.0 de `Esmequiinn/NuvioTVSmart-Roku` v0.2.2, commit base `a4f130e6`).
- **Autor:** Lead tecnico (Neon).
- **Fecha:** 28 de diciembre de 2026.
- **Estado:** Arquitectura base aprobada para ejecucion incremental; sin mediciones en hardware fisico todavia (las metricas reales se calibraran en la Roku TV fisica del owner).
- **Convencion de rigor:** Todo hallazgo de codigo cita `archivo:linea` verificado sobre `a4f130e6`. Se distingue expresamente entre **Observado** (codigo fuente, `bsc 0.73.10`, `brs-node 2.7.3`) y **Objetivo / Estimado** (diseno propuesto y presupuestos pendientes de validacion en TV real).

---

## 1. Resumen Ejecutivo y Principios de Diseno

### 1.1 Veredicto arquitectonico

No se reescribe el cliente desde cero. Se ejecuta un **refactor arquitectonico incremental sobre el fork** manteniendo paridad funcional completa con Nuvio (cuenta cloud, perfiles/PIN, addons Stremio, Debrid, servidores Jellyfin/Emby/Plex, Trakt/Simkl/MDBList, Watch Party, IPTV opcional, subtitulos y 12 idiomas), pero **re-disenando la shell SceneGraph, el modelo de estado, el hilo de renderizado, la gestion de memoria y el pipeline de red/reproduccion** bajo una regla rectora:

> **Low-End First, Progressive Enhancement:** el canal debe arrancar rapido, navegar con fluidez y reproducir sin OOM en el modelo mas basico de Roku (Roku TV integrada de gama baja con RAM/VRAM limitada, CPU modesta y posible compositor `directfb` / 720p), escalando automaticamente funciones visuales y concurrencia solo cuando el hardware lo permite.

### 1.2 Principios rectores de ingenieria

1. **Cero I/O sincrono en el Render Thread:** ninguna escritura a `cachefs:/`, `tmp:/` ni `roRegistrySection.Flush()` puede ejecutarse en el hilo de UI durante navegacion o reproduccion.
2. **Arbol SceneGraph minimo y ciclo de vida explicito:** solo viven en memoria la shell activa y la pantalla visible (mas un cache acotado de la pantalla anterior si cabe en presupuesto). Ningun nodo `<Video>` existe antes de abrir un flujo de video.
3. **Look nativo y compositor barato:** prioridad a componentes nativos (`RowList`, `MarkupGrid`, `Label` con fuentes del sistema, `Rectangle`, 9-patch planos). Cero `<MaskGroup>` en listas recicladas y cero animaciones continuas en reposo en gama baja.
4. **Fronteras estrictas de VM y datos entre hilos:** en Roku SceneGraph cada `<component>` instancia su propia VM BrightScript y **cada lectura de un `roAssociativeArray` o `roArray` desde `m.global` o un campo de nodo realiza una copia profunda (deep copy)**. Por tanto, `m.global` nunca debe almacenar diccionarios grandes ni mutar a alta frecuencia.
5. **Reproductor nativo primero:** `Video` nativo con `HLS`/`MP4`/`MKV`/`DASH` directo es la ruta primaria. El proxy HLS local (`/hlsp/`) y el remuxer `TsPipeTask` son fallbacks estrictamente bajo demanda.
6. **Presupuesto de paquete y calidad continua:** el paquete `.zip` debe mantenerse muy por debajo del limite de **4 MB** (objetivo operativo `<= 2.5 MB`), `bsc` debe converger a **0 errores (`BS1140` = 0)** y toda logica pura debe estar cubierta por pruebas en `brs-node`.
7. **Medir antes y despues en hardware real:** ninguna optimizacion estructural se considera cerrada hasta verificar su impacto en la Roku TV fisica del owner (RAM disponible, `AppLaunchComplete`, stalls, TTFF y estabilidad de playback).

---

## 2. Estado Actual Relevante y Cuellos de Botella Verificados

Base auditada: `a4f130e6` (`39,284` LOC `.brs` en 95 archivos, `1,751` LOC `.xml` en 51 archivos, peso sin comprimir `3.94 MB`, `.zip` release `1.78 MB`, `98` errores `BS1140` en `bsc 0.73.10`, `0` tests/CI).

| ID | Problema verificado (Observado) | Evidencia exacta (`archivo:linea`) | Impacto en Roku TV gama baja (Estimado) |
|---|---|---|---|
| **A1** | **Instanciacion eager de ~22 pantallas y 7 nodos `<Video>` simultaneos al arranque** | `components/MainScene.xml:154-184`; `components/MainScene.brs:161-165`; `<Video>` en `Hero.xml:22`, `DetailsScreen.xml:22,24` (doble: `trailerVideo` + `Hero.video`), `ExpandedCard.xml:22`, `LiveScreen.xml:49`, `PlayerScreen.xml:46`, `TrailerPlayer.xml:13` | Muy Alto en tiempo de arranque (`AppLaunchComplete`), consumo de RAM base y recursos del plano de video nativo. |
| **A2** | **Fan-in extremo de `<script>` y duplicacion de escena** | `components/MainScene.xml:9-37` y `MainSceneBase.xml:9-37` cargan **29 scripts (`15,919` LOC)** en una sola VM; `Util.brs` se incluye 33 veces y `Store.brs` 21 veces; `AccountTask.xml` carga 17 scripts (`8,131` LOC); `ServerTask.xml` 15 scripts (`9,026` LOC). | Alto en tiempo de compilacion/arranque y memoria de bytecode duplicada por componente. |
| **A3** | **I/O sincrono bloqueante en Render Thread** | `Dbg_Log()` en `components/Util.brs:1010-1027` (`AppendFile` + reescritura de 256 KB con `Rnd(50) = 1` o cada 200 writes); `onPlayerPosition()` -> `St_SaveProgress()` cada 10 s en `components/Playback.brs:1925-1968`; `St_Set()` -> `sec.Flush()` en `components/Store.brs:44-57`; `Screen_Save()` y `Perf_Learn()` en `components/Util.brs:1050-1090`. | Alto: micro-congelamientos del control remoto y tirones durante reproduccion y navegacion. |
| **A4** | **Sobrecarga GPU/compositor y tormenta de `m.global` en listas** | `<MaskGroup>` en cada `PosterItem` (`components/views/PosterItem.xml:20`, `Mask.brs:24-60` creando 4 `Poster` de esquinas en `directfb`/HD); `m.global.setField("uiAct", ...)` en `PosterItem.brs:41,67,102,232,278,314,323` y `Hero.brs:46` (disparado en cada frame de `focusPercent`). | Alto en FPS de scroll, latencia de foco y memoria de texturas offscreen. |
| **A5** | **Sin mitigacion real de memoria baja** | `onMemWarning()` en `components/MainScene.brs:1347-1349` solo escribe `Dbg_Log(...)` sin liberar `m.metaCache`, `m.logoCache`, `m.posterMap`, `m.gifPosters` ni pantallas ocultas. | Critico: cierres OOM silenciosos tras navegar varias pantallas o sesiones largas. |
| **A6** | **Explosiones de red/texturas en GIFs y cache de posters sin cuota** | `Gif_Load()` en `components/MainScene.brs:2112-2142` crea **30 `Poster`** y dispara **30 HTTP simultaneos** a `wsrv.nl` con `Timer` de 100 ms (`MainScene.brs:130-133`); `PosterCacheTask.brs:26-36` guarda hasta 500 archivos en `cachefs:/p/` sin limite de bytes ni LRU; `m.posterMap` (`MainScene.brs:666-670`) crece sin cota. | Alto en picos de RAM/VRAM, desgaste de `cachefs:/` y congestion de red en TVs Wi-Fi 2.4 GHz. |
| **A7** | **Copia profunda masiva de `m.global.i18n` y `m.global.storeFiles`** | `source/main.brs:6-12` guarda la tabla JSON (~92-117 KB) en `m.global.i18n`; `components/I18n.brs:1-11` copia `m.global.i18n` en cada componente que llama `L()`; `Store.brs:1179-1185` lee `m.global.storeFiles` en cada acceso. | Medio-Alto: decenas de copias en RAM de un diccionario de ~1,300 claves al instanciar vistas y tarjetas. |
| **A8** | **CPU desperdiciada y bloqueos de red/inicio de video** | 98 `CreateObject("roRegex", ...)` en tiempo de ejecucion (`Streams.brs:89-162` compila ~26 regex por fuente); `Playback.brs:907-908` duplica `sourceCards()`; `ServerTask.brs:48-51` copia sockets byte a byte; `CatalogTask.brs:26-143` espera todos los manifests (15 s) antes de pedir catalogos; `StreamTask.brs:49-147` bloquea LAN/VOD/Debrid hasta que terminen todos los addons (25 s); `Playback.brs:1203-1208` frena inicio de video hasta 4 s (`subsWait`). | Medio-Alto en tiempo de apertura de fuentes y Time-To-First-Frame (TTFF). |
| **A9** | **Acoplamiento de simbolos (`98` `BS1140`) y fugas de observadores** | `bsc 0.73.10` reporta `98` `BS1140` (`Util.brs` 68, `Debrid.brs` 13, `Plex.brs` 6, `Cloud.brs` 5, `Servers.brs` 3, `Vod.brs` 2, `Account.brs` 1). Ratio `201 observeField` vs `27 unobserveField` (`7.4:1`). | Alto riesgo de crashes en rutas secundarias y fugas de memoria al montar/desmontar pantallas. |
| **A10** | **Activos pesados y configuracion FHD fija** | `images/glow.png` pesa `290 KB` (~32% de todos los PNG); `images/s/` contiene 557 iconos pre-escalados (`281 KB`); `manifest:11` fija `ui_resolutions=fhd` y `manifest:10` impone `splash_min_time=1200`. | Medio en RAM de texturas y tiempo de arranque percibido. |

---

## 3. Arquitectura Objetivo por Capas

### 3.1 Perfiles de hardware y adaptacion progresiva (`DeviceProfile`)

Al iniciar (`source/main.brs` + modulo `Core_Device.brs`), el canal evalua una sola vez el dispositivo y deriva un perfil inmutable de capacidades (en lugar de depender de la lista fija de 11 modelos de `source/main.brs:15`):

| Capacidad / Politica | Perfil `low` (Roku TV economica, `directfb`, RAM disponible < 90 MB, modelos antiguos) | Perfil `mid` (Express 4K, Stick, Roku TV HD/4K estandar, RAM 90-180 MB) | Perfil `high` (Ultra, Roku TV 4K gama alta, RAM > 180 MB) |
|---|---|---|---|
| **Deteccion automatica** | `GetGraphicsPlatform() = "directfb"` o `GetChannelMemoryLimit()` bajo o UI 720p o `Perf_Mode() = "light"` o >= 2 alertas `LowGeneralMemory` | OpenGL ES + RAM media (default seguro) | OpenGL ES + RAM alta + resolucion 4K/FHD sin alertas |
| **Pantallas residentes** | Solo pantalla activa (descarga inmediata al salir) | Pantalla activa + Home residente | Pantalla activa + Home residente |
| **PosterItem visual** | Rectangulo nativo + borde de foco (0 `MaskGroup`, 0 `Mask_Caps`, 0 GIFs, 0 `ExpandedCard`) | Borde de foco nativo / 9-patch sin `MaskGroup` en scroll; GIFs desactivados por defecto | Opcional: bordes redondeados solo en tarjetas enfocadas/Hero; GIFs acotados (max 8 frames bajo demanda) |
| **Hero / Backdrop** | Imagen estatica (`loadWidth=960, loadHeight=540`), sin `<Video>` de trailer embebido ni `bgNext` permanente | Imagen estatica (`1280x720`), trailer solo bajo demanda en `TrailerPlayer` | Imagen `1280x720`, pre-carga ligera, trailer opcional tras foco estable |
| **Concurrencia HTTP (`Task`)** | Max **3** conexiones simultaneas; `PosterCacheTask` max **2** slots | Max **6** conexiones; `PosterCacheTask` max **3** slots | Max **8** conexiones; `PosterCacheTask` max **4** slots |
| **Presupuesto cache RAM** | `metaCache <= 20`, `logoCache <= 40`, `posterMap <= 120` | `metaCache <= 50`, `logoCache <= 120`, `posterMap <= 300` | `metaCache <= 80`, `logoCache <= 200`, `posterMap <= 400` |
| **Presupuesto cache disco (`cachefs:/p/`)** | Max **60** posters / ~6 MB LRU | Max **150** posters / ~15 MB LRU | Max **250** posters / ~25 MB LRU |
| **Animaciones** | Solo foco nativo y transiciones <= 150 ms (sin `skeletonPulse`, sin `AmbientMode` en movimiento) | Transiciones <= 200 ms, sin pulsos infinitos | Transiciones <= 250 ms |

El usuario mantiene en Ajustes un selector manual `Auto / Ligero / Normal` que sobreescribe el perfil detectado.

### 3.2 Shell SceneGraph ligera y navegacion con pantallas lazy/unload

```mermaid
flowchart TD
    Main["source/main.brs\n(roSGScreen, roInput, roAppMemoryMonitor, roDeviceInfo)"]
    Shell["AppShell (MainScene unificada)\n- Fondo plano Rectangle\n- NavRail compacto\n- ScreenHost (Group)\n- OverlayHost (Group)\n- Toast / Busy minimo"]
    Router["Router / Navigation Stack\n(push, pop, replace, clearOffscreen)"]
    Home["HomeScreen (lazy/residente segun perfil)\nRowList nativo + Hero liviano"]
    Search["SearchScreen (lazy)\nMiniKeyboard + RowList"]
    Discover["DiscoverScreen (lazy)\nDiscoverBar + MarkupGrid/RowList"]
    Library["LibraryScreen (lazy)\nRowList nativo"]
    Details["DetailsScreen (lazy, unload al cerrar)"]
    Streams["StreamsScreen (lazy, unload al cerrar)"]
    Player["PlayerScreen (lazy, unico Video activo)"]
    Live["LiveScreen (lazy, unload al cerrar)"]
    Settings["SettingsScreen (lazy, unload al cerrar)"]
    Overlays["Overlays bajo demanda:\nActionSheet, Auth, Profiles, Pin, Party, Update"]

    Main --> Shell
    Shell --> Router
    Router --> Home
    Router --> Search
    Router --> Discover
    Router --> Library
    Router --> Details
    Router --> Streams
    Router --> Player
    Router --> Live
    Router --> Settings
    Shell --> Overlays
```

Reglas concretas de la shell:
1. **Unificar `MainScene.xml` y `MainSceneBase.xml`:** eliminar la duplicacion de 189 lineas; si se habilitan GIFs en perfil `high`, `gifLayer` se crea dinamicamente al primer uso.
2. **Arbol raiz minimo en `MainScene.xml`:** el XML raiz solo declara `<Rectangle>` de fondo, `<NavRail id="nav">`, `<Group id="screenHost">`, `<Group id="overlayHost">`, `<Toast id="toast">`, un overlay `loading` ligero y los timers strictly-needed (sin timers perpetuos de 0.5 s salvo modo diagnostico explicito).
3. **Ciclo de vida estandar de pantallas (`IScreen`):** toda pantalla implementa 4 puntos de entrada:
   - `onMount(params)`: inicializa bindings y arranca sus `Task`.
   - `onPause()`: cancela `Task` transitorias, detiene timers y guarda estado minimo de foco (`rowIndex`, `itemIndex`).
   - `onResume()`: restaura foco y refresca solo si el estado subyacente cambio (`revision`).
   - `onUnmount()`: ejecuta `unobserveField` / `unobserveFieldScoped` de todos los observadores, limpia `uri = ""` de `Poster` pesados, detiene `Video` (`control = "stop"`, `content = invalid`) y desacopla referencias antes de `removeChild`.
4. **Regla de `<Video>` unico:** se elimina el `<Video>` embebido de `Hero.xml:22`, `DetailsScreen.xml:22` y `ExpandedCard.xml:22`. Solo existen `<Video>` en `PlayerScreen` (creado al reproducir), `TrailerPlayer` (creado solo al reproducir trailer) y `LiveScreen` (creado solo al entrar a TV en vivo), garantizando **<= 1 nodo `<Video>` instanciado a la vez**.
5. **Listas y foco nativo Roku:**
   - Usar `RowList` y `MarkupGrid` nativos con reciclado estandar de celdas.
   - `PosterItem` sin `<MaskGroup>`, sin `Mask_Caps` (4 `Poster` extra por tarjeta) y sin escribir a `m.global`. Usar borde de foco nativo (`drawFocusFeedback="true"` con 9-patch ligero o `Poster` de anillo unico en el item enfocado) y `loadWidth`/`loadHeight` exactos al tamano de celda (`200x300` o `320x180`).
   - Eliminar `m.global.focusCard`, `m.global.expandShift`, `m.global.expandIndex`, `m.global.expandRow` en perfil `low`/`mid`; cuando exista foco de fila, usar exclusivamente el evento nativo `rowItemFocused` de `RowList`.
   - Usar fuentes del sistema (`font:SmallSystemFont`, `font:MediumBoldSystemFont`, `font:LargeBoldSystemFont`) ya empleadas, sin fuentes TTF custom.
   - Reducir `splash_min_time` de `1200` ms (`manifest:10`) a `0` o `300` ms (Roku mantiene el splash automaticamente hasta `AppLaunchComplete`, evitando esperas artificiales).
   - Evaluar `ui_resolutions=hd,fhd` en `manifest:11` (solo cuando el layout soporte coordenadas HD o tras validar en TV 720p; mientras el layout este en coordenadas `1920x1080`, mantener `fhd` pero reduciendo `loadWidth`/`loadHeight` de backdrops y eliminando texturas de 1920x1080 innecesarias como `glow.png`).

### 3.3 Estado, fronteras de modulos y salida de `m.global`

Se reemplaza el monolito de 29 scripts acoplados en `MainScene` por **8 dominios con dependencias unidireccionales** (sin ciclos y con `0` errores `BS1140`):

```
[1. core/]      UtilPure, DeviceProfile, Result/Errors, RegexCache, LogRing
                   ^
[2. i18n/]      I18n (sin deep-copy masivo en m.global)
                   ^
[3. store/]     StoreSchema, StoreCache (RAM), StoreWriteTask (async disk/registry)
                   ^
[4. net/]       HttpClient (pool, timeouts, cancel, dedupe), CacheSWR, LocalServer (ServerTask)
                   ^
[5. protocol/]  Addon, Streams, Debrid, Meta, Catalog, Subtitles (100% testeable en brs-node)
                   ^
[6. services/]  AccountSync, Track (Trakt/Simkl/MDBList), Servers (Jellyfin/Emby/Plex), Party, Iptv
                   ^
[7. player/]    PlaybackController, SourceFailover, HlsProxyFallback, TsPipeFallback, SubtitleEngine
                   ^
[8. ui/]        AppShell (MainScene), Router, Views (lazy), Components (PosterItem, Hero, NavRail)
```

**Como salir de `m.global` como bus mutable:**
- **Permitido en `m.global` (solo escalares pequenos o de baja frecuencia):** `uiLang` (string), `accent` (string), `clock24` (boolean), `perfProfile` (string: `low`/`mid`/`high`), `sessionRev` (integer), `progressRev` (integer), `libraryRev` (integer).
- **Eliminado de `m.global`:**
  - `uiAct` (tormenta de escrituras en `PosterItem.brs` y `Hero.brs`): eliminar por completo; la deteccion de stalls (`onUiWatch`) vive solo detras de un flag de diagnostico y usa un contador local en `MainScene`.
  - `focusCard`, `gifCard`, `gifUrl`, `expandShift`, `expandIndex`, `expandRow`: reemplazar por eventos de salida (`output` fields) del `RowList` hacia el controlador de pantalla.
  - `storeFiles`: mover exclusivamente al servicio `Store` / `StoreWriteTask`; la UI consulta cache en RAM del controlador o recibe snapshots minimos por pantalla.
  - `i18n` (~100 KB AA): ver seccion 3.5 (mitigacion de deep copy de traducciones).

### 3.4 Hilos, concurrencia e I/O

En Roku OS existen tres tipos de hilo: **Main Thread** (`source/main.brs`), **Render Thread** (SceneGraph UI) y **Task Threads** (`Task` nodes).

Reglas obligatorias:
1. **Cero I/O sincrono en Render Thread:**
   - **Logging (`Dbg_Log`):** el Render Thread solo escribe en un buffer circular en memoria (`m.logRing`, max 200 lineas) o `print` a consola telnet `8085` (coste despreciable). El volcado a `cachefs:/nuvio_debug.log` (si el usuario activa diagnostico o solicita `/log` desde `ServerTask`) se hace de forma asincrona mediante `LogFlushTask` o enviando el lote a `ServerTask`.
   - **Persistencia (`StoreWriteTask`):** crear una `Task` dedicada de escritura serializada con cola FIFO y coalesce (si llegan 3 actualizaciones de `progress_<pid>` en 5 segundos, solo escribe la ultima). `St_SaveProgress` actualiza la cache en RAM al instante y encola la escritura a disco con debounce (cada **30 s** durante reproduccion, y flush inmediato al pausar, hacer seek grande o cerrar el reproductor). `roRegistrySection.Flush()` solo se ejecuta desde `StoreWriteTask`, nunca desde el Render Thread.
   - **Lectura inicial de Store:** `StoreIndexTask` carga en paralelo al arranque los metadatos clave de configuracion/perfil para evitar lecturas sincronas multiples en `init()`.
2. **Cancelacion y ciclo de vida de `Task`:**
   - Toda `Task` expone un campo `cancel` (boolean) observado en su `roMessagePort` o revisado en cada iteracion de bucle (`wait(200, port)`).
   - Al navegar fuera de una pantalla o cambiar de busqueda/titulo, el controlador ejecuta `Task_Cancel(task)`: `unobserveField` de todos los campos de salida, `task.cancel = true`, `task.control = "STOP"` (si procede) y `task = invalid`.
   - Toda `Task` debe devolver payloads recortados (nunca copiar arrays de 500 items ni objetos crudos de red entre hilos).
3. **Debounce, backpressure y concurrencia acotada:**
   - Busqueda (`searchTimer`): debounce `450-600 ms` (hoy `1.0 s` en `MainScene.xml:187`), cancelando la `SearchTask` previa antes de lanzar la nueva.
   - Hero / carga de meta en foco (`heroTimer`): debounce `300 ms` (perfil `low`: `450 ms`), sin disparar `MetaTask` ni `LogoTask` mientras el usuario hace scroll continuo.
   - Concurrencia global acotada por `DeviceProfile` (`low: 3`, `mid: 6`, `high: 8` transfers HTTP activos simultaneos por `Task`).
   - Timeouts explicitos por tipo de operacion: manifest `6 s`, catalogos `10 s`, streams por addon `8-10 s` (con emision incremental por batch, sin bloquear fuentes rapidas), probe `6 s`, subtitulos `5 s`.

### 3.5 Memoria, cache e i18n

1. **Respuesta real a `roAppMemoryNotificationEvent` y `LowGeneralMemory` (`onMemWarning()`):**
   En `source/main.brs:32-52` ya se escuchan ambos eventos y se dispara `scene.memWarning = true`. `onMemWarning()` (`MainScene.brs:1347-1349`) debe ejecutar una escalera de liberacion en 3 niveles:
   - **Nivel 1 (inmediato, sin afectar pantalla visible):** vaciar `m.metaCache`, `m.logoCache`, `m.posterMap`, `Hero.m.local`, detener `PosterCacheTask`, destruir `m.gifPosters` y limpiar `uri = ""` de posters de filas lejanas.
   - **Nivel 2 (pantallas en segundo plano):** desmontar toda pantalla no visible en `screenHost` y `overlayHost` (por ejemplo `LiveScreen`, `SearchScreen`, `DiscoverScreen`, `SettingsScreen`, `DetailsScreen` si el usuario esta en `PlayerScreen`), forzando `m.top.findNode(...)` cleanup y `removeChild`.
   - **Nivel 3 (degradacion persistente):** activar perfil `low` en sesion (`Perf_Learn()` en memoria + encolar persistencia asincrona), desactivar precarga de posters/GIFs y emitir evento de diagnostico con memoria recuperada (`GetChannelAvailableMemory()`).
2. **Cache LRU en RAM y disco:**
   - **RAM:** encapsular `metaCache`, `logoCache` y `posterMap` en un helper `LruCache` ligero (orden por acceso + tope segun `DeviceProfile`), evitando el borrado brusco (`if m.metaCacheCount > 80 then m.metaCache = {}` en `MainScene.brs:1305`) y el crecimiento infinito (`m.posterMap` en `MainScene.brs:666`).
   - **Disco (`cachefs:/p/`):** `PosterCacheTask` debe mantener un indice liviano (`index.json` o `roFileSystem.Stat` / orden de acceso) con cuota estricta por perfil (`low: 60 archivos / 6 MB`, `mid: 150 / 15 MB`, `high: 250 / 25 MB`). Al superar cuota, elimina los archivos mas antiguos antes de descargar nuevos. Ademas, solo precarga la ventana visible +/- 1 fila en `low` (max 16-24 URLs por lote, no 500).
   - **Posters al tamano real:** verificar en todos los XML que `loadWidth` y `loadHeight` coincidan con el tamano renderizado (por ejemplo `PosterItem`: `200x300` o `320x180`, nunca cargar `1000x1500` ni `1920x1080` sin `loadWidth`/`loadHeight`). Corregir `LiveScreen.xml:30-31,54` donde se pide el doble de resolucion (`width=160` con `loadWidth=320`; `width=192` con `loadWidth=384`).
   - **Limpieza de assets pesados del paquete:** comprimir/reemplazar `images/glow.png` (`290 KB`) por un recurso minimo o `Rectangle`/gradiente pequeno, y auditar los 557 iconos duplicados en multiples tamanos de `images/s/` (`281 KB`) para liberar margen en RAM y `.zip`.
3. **Solucion al deep-copy de i18n (`m.global.i18n`):**
   - `source/main.brs:6-12` ya carga solo el idioma activo (`es` es inline = `{}`; otros idiomas leen 1 solo `locale/<lang>.json` de ~92-117 KB).
   - **Problema actual:** `I18n.brs:1-11` hace `table = m.global.i18n` en cada componente hijo; en SceneGraph eso clona todo el diccionario de ~1,300 entradas en cada VM de cada `PosterItem`, `Hero`, `DetailsScreen`, etc.
   - **Solucion objetivo (en 2 pasos incrementales):**
     - *Paso inmediato:* las tarjetas de lista (`PosterItem`, `StreamCard`, `EpisodeCard`) no deben leer `m.global.i18n`; reciben textos ya traducidos en su `ContentNode` o usan un set minimo de 5-10 strings pasados una vez.
     - *Paso estructural:* particionar `locale/<lang>.json` por namespace o exponer traduccion puntual via `callFunc` en un nodo `I18nService` singleton para vistas secundarias (evitando copiar la tabla entera de 117 KB en cada componente), manteniendo los archivos `locale/*.json` compatibles para validacion en CI.
4. **Higiene de observadores:** regla de revision obligatoria: todo `observeField` en componentes con ciclo de vida dinamico usa `observeFieldScoped` (o se empareja con `unobserveField` en `onUnmount()`).

### 3.6 Red, cache SWR y deduplicacion

1. **Cliente HTTP unificado (`net/HttpClient.brs`):**
   - Consolidar `Http.brs` y el bucle duplicado de `StreamTask.brs:49-90` en un unico motor asincrono con `try/catch` en `Json_Parse`, cancelacion limpia (`AsyncCancel`), soporte de headers y limites de tamano de respuesta.
   - **Nota sobre `roHttpAgent` / reutilizacion en Roku:** en Roku SceneGraph, `roHttpAgent` configura cookies/certificados/headers compartidos en nodos SceneGraph (`Scene.getHttpAgent()`, `Poster`, `Video`), mientras que en `Task` con `roUrlTransfer` la reutilizacion de conexiones TCP/TLS se logra reusando instancias de `roUrlTransfer` o permitiendo keep-alive (`EnableFreshConnection(false)`) y configurando `SetCertificatesFile("common:/certs/ca-bundle.crt")` una sola vez por transfer. Se habilita soporte de validacion condicional (`If-None-Match` / `ETag` y `304 Not Modified`) en manifests y catalogos cuando el servidor lo soporte.
2. **Stale-While-Revalidate (SWR) para manifests y catalogos:**
   - **Manifests:** si existe cache valida en `cachefs:/manifests_<pid>.json` (TTL 6 h), `CatalogTask` la usa **de inmediato** para disparar las peticiones de catalogos sin esperar 15 s a addons caidos, refrescando manifests en segundo plano y actualizando el cache solo si cambiaron.
   - **Catalogos (Home):** mostrar `cachefs:/home_<pid>.json` al instante (ya existe en `CatalogTask.brs:14-24`), revalidar en segundo plano solo filas visibles primero (prioridad de filas 0..3) y evitar refrescar catalogos si la cache tiene menos de `N` minutos (p. ej. 15 min) salvo pull-to-refresh explicito.
3. **Deduplicacion y no-bloqueo en `StreamTask`:**
   - Invertir el orden bloqueante de `StreamTask.brs:91-147`: emitir primero fuentes locales rapidas (`Srv_Streams` LAN y `Vod_Streams`) en paralelo o antes de esperar timeouts de addons externos, emitir cada addon conforme responde (`batch`) con timeout maximo de `10 s` por addon (en vez de `25 s`), y ejecutar `Deb_CheckCached` por lotes tan pronto llegan hashes sin esperar al addon mas lento.
   - Deduplicar peticiones en vuelo por `(method, url)` dentro de la misma tarea y cancelar toda tarea pendiente si el usuario pulsa `Back` o cambia de titulo.
4. **Optimizar `ServerTask.brs`:** reemplazar el bucle byte a byte (`ServerTask.brs:48-51`) por recorte/copia por bloque de `roByteArray` (ej. `chunk` con `SetResize(n, false)` + `client.data.Append(chunk)`), y limitar el buffer maximo por cliente HTTP para evitar abuso de memoria en el puerto `8888`.

### 3.7 Reproductor: nativo primero y fallbacks medidos

```mermaid
flowchart LR
    Pick["playStream(index)"] --> Direct{"URL directa soportada\npor Video nativo?\n(HLS / MP4 / MKV / DASH)"}
    Direct -- Si --> Native["Video nativo directo\n(HttpHeaders + PlayStart)\nCero overhead local"]
    Direct -- No / Sin extension --> Probe["ProbeTask (timeout <= 6s)\nHEAD/Range + Debrid resolve"]
    Probe --> Native2{"Formato nativo\nsin proxy?"}
    Native2 -- Si --> Native
    Native2 -- HLS disfrazado --> Hlsp["Fallback 1: Proxy /hlsp/\n(ServerTask :8888)\nReescritura m3u8 + sync 0x47"]
    Native2 -- TS con Range > 1MB --> TsPipe["Fallback 2: TsPipeTask\n(:8890-8899) remux/seek\n(solo si RAM libre suficiente)"]
    Hlsp --> VideoNode["Video nativo"]
    TsPipe --> VideoNode
    Native --> VideoNode
```

Decisiones tecnicas del reproductor:
1. **Ruta primaria 100% nativa:** cuando la URL ya declara formato directo (`mp4`, `mkv`, `m3u8`, `mpd`) y no requiere resolucion Debrid ni desofuscacion HLS, arrancar `Video` inmediatamente con `HttpHeaders` y `PlayStart`, **sin pasar por `ServerTask` ni `TsPipeTask`**.
2. **Eliminar la espera ciega de 4 s por subtitulos (`subsWait`):** hoy `Playback.brs:1203-1208` detiene `launchAttempt()` hasta 4 s esperando `SubtitleTask`. Objetivo: arrancar la reproduccion de inmediato (o con una espera maxima de `<= 600 ms` solo si el usuario tiene subtitulos nativos obligatorios) y adjuntar los subtitulos externos en el motor de subtitulos custom (`extraSubs`) en cuanto responda `SubtitleTask`, reduciendo TTFF hasta en 3-4 segundos.
3. **Papel acotado de `/hlsp/` y `TsPipeTask`:**
   - `/hlsp/` (`Hlsp.brs` + `ServerTask.brs`): mantenerlo exclusivamente para streams HLS con segmentos disfrazados (`Hlsp_Disguised`) o cabeceras que `Video` no propaga en sub-playlists. Limitar archivos temporales `tmp:/hlsp_*.bin` (`Hlsp.brs:51`) con limpieza garantizada tras cada envio y tope de concurrencia.
   - `TsPipeTask` (`components/tasks/TsPipeTask.brs`): mantenerlo como fallback para MPEG-TS crudo con `Range`. En perfil `low` o tras `memWarning`, degradar a reproduccion directa o HLS virtual sin buffers grandes en sockets BrightScript para evitar OOM. Garantizar cierre limpio del socket (`Pipe_Stop()`) al cambiar fuente o salir.
4. **Telemetria de TTFF y cambio de fuente (sin I/O sincrono):**
   Instrumentar 5 marcas con `roTimespan` en `m.ctx.metrics` (registradas en `LogRing` en RAM):
   - `t0`: usuario pulsa reproducir (`playStream`).
   - `t1`: fin de `ProbeTask` / resolucion Debrid (`onProbeResult`).
   - `t2`: `video.control = "play"` (`launchAttempt`).
   - `t3`: `video.state = "buffering"`.
   - `t4`: `video.state = "playing"` (primer frame; `TTFF = t4 - t0`, `playerInit = t4 - t2`).
   - Para cambio de fuente: medir `t_switch_start` -> `t_switch_playing` y registrar ruta usada (`native`, `hlsp`, `tspipe`) y numero de intentos de failover.

---

## 4. Cambios Concretos por Modulo

| Modulo / Ruta actual | Cambio arquitectonico objetivo | Fase |
|---|---|---|
| `package.json`, `bsconfig.json`, `tests/`, `tools/`, `.github/workflows/` | Fundacion de ingenieria: `bsc`, `bslint`, `brs-node`, tests de logica pura, validacion de `locale/*.json`, colisiones XML y limite `.zip <= 4 MB`. | Fase 0 (`deepseek-ci`) |
| `components/Util.brs` | Quitar I/O sincrono de `Dbg_Log` (`:1010-1027`); cachear `roRegex` (`:963-965` y resto); dividir en `UtilPure.brs` (0 dependencias externas) y `UtilApp.brs` para eliminar `68` errores `BS1140`. | Fase 1 (`deepseek-perf`) y Fase 2 |
| `components/Playback.brs` | Eliminar doble `sourceCards()` (`:907-908`); sacar `St_SaveProgress` del Render Thread con debounce/async (`:1925-1968`); reducir/eliminar bloqueo `subsWait` (`:1203-1208`); telemetria TTFF; separar en `PlaybackController` + `PlaybackFailover` + `PlaybackSubs`. | Fase 1 (`deepseek-perf`) y Fase 3 |
| `components/Streams.brs` | Cachear los 26 `roRegex` de `Stream_Chips`/`Stream_Size` (`:89-162`) en `m.reCache`. | Fase 1 (`deepseek-perf`) |
| `components/tasks/ServerTask.brs` | Reemplazar copia byte a byte (`:48-51`) por `Append` de `roByteArray` + limite de tamano de request; soportar endpoint `/log` leyendo buffer de memoria cuando diagnostico este activo. | Fase 1 (`deepseek-perf`) y Fase 2 |
| `components/MainScene.brs`, `MainScene.xml`, `MainSceneBase.xml` | `onMemWarning()` real (`:1347-1349`); acotar `Gif_Load` (`:2112-2142`) y `m.posterMap` (`:666-670`); unificar `MainSceneBase.xml` en `MainScene.xml`; extraer `Router` y convertir las ~22 vistas hijas a carga lazy/unload; reducir fan-in de 29 scripts. | Fase 1 (`deepseek-render`) y Fase 2-3 |
| `components/views/PosterItem.xml`, `PosterItem.brs`, `components/Mask.brs` | Quitar `<MaskGroup>` en scroll de listas (`PosterItem.xml:20`) y `Mask_Caps` en modo `low`/`mid`; eliminar toda escritura `m.global.setField("uiAct", ...)` (`PosterItem.brs:41,67,102,232,278,314,323`); quitar deep-copy de `m.global.i18n` en tarjetas. | Fase 1 (`deepseek-render`) y Fase 2 |
| `components/tasks/PosterCacheTask.brs` | Implementar cuota maxima de archivos y bytes con eviccion LRU en `cachefs:/p/`, reduciendo lote por defecto (no 500 de golpe) y respetando `cancel`. | Fase 1 (`deepseek-render`) |
| `components/Store.brs`, `components/tasks/StoreWriteTask.*` (nuevo) | Mover escrituras a disco y `roRegistrySection.Flush()` a `StoreWriteTask` asincrono con coalesce; eliminar `m.global.storeFiles`. | Fase 2 |
| `components/Http.brs`, `components/tasks/CatalogTask.brs`, `StreamTask.brs` | Unificar motor HTTP con `Json_Parse` seguro y cancelacion; SWR en manifests/catalogos; no bloquear LAN/VOD/Debrid por addons lentos en `StreamTask.brs:49-147`. | Fase 2 |
| `components/views/Hero.*`, `DetailsScreen.*`, `ExpandedCard.*`, `LiveScreen.*` | Eliminar `<Video>` redundantes en `Hero`, `DetailsScreen` y `ExpandedCard`; corregir `loadWidth`/`loadHeight` sobredimensionados en `LiveScreen.xml:30-31,54`; desmontar al salir. | Fase 3 |
| `components/I18n.brs`, `source/main.brs`, `manifest`, `images/` | Evitar copias repetidas de `m.global.i18n`; `DeviceProfile` automatico; `splash_min_time`; optimizacion de `images/glow.png` y assets pesados. | Fase 3 |

---

## 5. Estrategia de Refactor Incremental y Plan por Fases

### 5.1 Convivencia segura y feature flags

Para no romper features existentes ni crear merges imposibles durante el refactor:
- **Regla de no-big-bang:** ninguna fase reescribe mas de un subsistema critico sin pasar antes por `bsc` + `brs-node` + smoke test.
- **Feature flags internos (en `Core_FeatureFlags.brs`, resolubles desde `DeviceProfile` + override en Ajustes avanzados):**
  - `ff_lazy_screens`: activa carga lazy/unload en `Router` pantalla por pantalla (empezando por `LiveScreen`, `SettingsScreen`, `PlayerScreen`, `DetailsScreen`).
  - `ff_async_store`: activa `StoreWriteTask` para escrituras no bloqueantes de progreso y ajustes.
  - `ff_lowend_cards`: desactiva `<MaskGroup>`, `Mask_Caps`, `Gif_Load` y `ExpandedCard` en listas (activo por defecto en perfil `low`/`mid`).
  - `ff_swr_catalog`: activa SWR de manifests y prioridad de filas visibles en `CatalogTask`.
  - `ff_fast_play`: elimina el freno de 4 s de `subsWait` y prioriza `Video` nativo.

### 5.2 Fases, entregables y criterios de aceptacion medibles

| Fase | Objetivo y alcance | Archivos / Rutas clave | Criterios de aceptacion (Done) |
|---|---|---|---|
| **Fase 0: Cimiento CI y Pruebas** *(en curso: `deepseek-ci`)* | Configurar `bsc`, `bslint`, `brs-node`, workflow CI, validador de `locale/*.json`, validador XML y empaquetador `.zip <= 4 MB`. | `package.json`, `bsconfig.json`, `tests/*`, `tools/*`, `.github/workflows/ci.yml` | `npm test`, `npm run lint` y `npm run package` pasan en local y CI; `.zip <= 4,194,304` bytes; baseline de errores `BS1140` registrada con ratchet (solo puede bajar). |
| **Fase 1: Quick Wins Render Thread, GPU y Memoria** *(en curso: `deepseek-perf` y `deepseek-render`)* | Eliminar I/O sincrono de `Dbg_Log` y `St_SaveProgress`; cache `roRegex`; quitar doble `sourceCards()`; `ServerTask` `Append`; `onMemWarning()` real; `PosterItem` sin `MaskGroup` ni tormenta `uiAct`; acotar `Gif_Load`; LRU en `PosterCacheTask`. | `components/Util.brs`, `Playback.brs`, `Streams.brs`, `tasks/ServerTask.brs`, `MainScene.brs`, `views/PosterItem.*`, `tasks/PosterCacheTask.brs`, `Mask.brs` | 0 escrituras de disco en `Dbg_Log` desde UI; 0 escrituras cada 10 s en `onPlayerPosition` en Render Thread; `onMemWarning()` libera caches verificable en test; 0 escrituras `m.global.uiAct` en `PosterItem`; cuota LRU en `PosterCacheTask`; tests en `brs-node` en verde. |
| **Fase 2: Higiene de Modulos, Red SWR y Store Asincrono** | Cerrar los `98` `BS1140` dividiendo `UtilPure.brs` y limpiando includes XML; crear `StoreWriteTask` con coalesce (0 `Flush()` en UI); unificar `HttpClient` en `StreamTask` y `Http.brs`; SWR de manifests en `CatalogTask`; `StreamTask` no bloqueante para LAN/VOD/Debrid. | `components/core/UtilPure.brs`, `components/tasks/StoreWriteTask.*`, `components/Store.brs`, `components/Http.brs`, `components/tasks/CatalogTask.brs`, `components/tasks/StreamTask.brs`, `bsconfig.json` | **`bsc` = 0 errores sin `ignoreErrorCodes`**; 0 `roRegistrySection.Flush()` en Render Thread; tests unitarios para `HttpClient`, `StreamTask` failover y `LruCache`; tiempo de respuesta de fuentes LAN/VOD independiente de addons caidos. |
| **Fase 3: Shell Ligera, Lazy-Loading y `<Video>` Unico** | Unificar `MainScene.xml`/`MainSceneBase.xml`; crear `DeviceProfile` + `Router`; migrar pantallas pesadas (`LiveScreen`, `PlayerScreen`, `DetailsScreen`, `SettingsScreen`, `StreamsScreen`, `MiniKeyboard`, overlays) a carga lazy + `onUnmount()` limpio; eliminar `<Video>` redundantes en `Hero`/`Details`/`ExpandedCard`; resolver deep-copy de `m.global.i18n`; optimizar `glow.png` y `subsWait`. | `source/main.brs`, `components/MainScene.xml`, `components/MainScene.brs`, `components/core/DeviceProfile.brs`, `components/ui/Router.brs`, `components/views/Hero.*`, `DetailsScreen.*`, `LiveScreen.*`, `PlayerScreen.*`, `I18n.brs`, `manifest`, `images/glow.png` | Al arrancar solo existe Home + NavRail (**0 `<Video>` instanciados**); `<script>` en `MainScene.xml` reducido de 29 a <= 12; ratio `unobserveField` verificado en `onUnmount` de toda pantalla lazy; `bslint`/`bsc`/`brs-node` en verde; `.zip <= 2.2 MB`. |
| **Fase 4: Validacion en TV Fisica y Ajuste Fino** | Ejecutar bateria de benchmarks en la Roku TV fisica del owner (comparando `v0.2.2` vs rama integrada), calibrar umbrales de `DeviceProfile`, validar audio/subtitulos reales (Issues #40/#55) y estabilidad de 2 h de sesion continua. | Scripts de analisis de logs `tools/bench_parse.*` y ajustes de constantes en `DeviceProfile.brs` | Cumplimiento de todos los presupuestos de la Seccion 6 en la Roku TV fisica del owner con 0 OOM kills y 0 regresiones funcionales. |

---

## 6. Presupuestos de Rendimiento y Certificacion Roku

### 6.1 Tabla de presupuestos (gama baja vs certificacion Roku)

Los umbrales de certificacion corresponden a la referencia oficial de Roku (`3810X` Stick+ / `3921X` Premiere+). Los objetivos de `nuvio-roku` son mas estrictos para garantizar margen real en una Roku TV integrada de gama baja.

| Metrica | Limite Certificacion Roku | Objetivo `nuvio-roku` (Roku TV gama baja) | Medible sin TV (CI / local) | Requiere TV fisica |
|---|---|---|---|---|
| **Tamano del paquete `.zip`** | `<= 4.0 MB` (Criterio 3.7) | `<= 2.5 MB` (actual `1.78 MB`) | Si (`tools/package` en CI) | No |
| **Errores estaticos `bsc` / colisiones XML / i18n** | 0 errores en Static Analysis | `0` `BS1140`, `0` colisiones XML, `0` claves i18n faltantes | Si (`bsc` + `tests/run`) | No |
| **Arranque en frio (`AppLaunchComplete`)** | `<= 15 s` (ideal `<= 8 s`) | `<= 5.0 s` con cache; `<= 8.0 s` primera vez | No (solo proxy: conteo de nodos/scripts) | Si (beacons + consola `8085`) |
| **Transicion entre pantallas (Home -> Details / Settings)** | `<= 3.0 s` | `<= 400 ms` render inicial (`<= 1.2 s` con meta remoto) | No | Si |
| **Respuesta de control remoto / scroll en `RowList`** | `<= 250 ms` | `<= 100 ms` por pulsacion; `0` stalls `> 500 ms` | Parcial (ausencia de I/O y `uiAct` por analisis) | Si |
| **Inicio de reproduccion (TTFF, fuente directa)** | `<= 8.0 s` | `<= 3.5 s` en fuente directa; `<= 6.0 s` con Debrid/probe | No | Si (`m.ctx.metrics` TTFF) |
| **Cambio de fuente dentro del reproductor** | N/A | `<= 3.0 s` a primer frame | No | Si |
| **Memoria disponible en navegacion y playback** | Sin OOM / sin `LowGeneralMemory` sostenido | Margen libre `>= 25%` del limite tras 10 ciclos Home->Details->Player->Home | Parcial (conteo de nodos `<Video>` / caches acotados) | Si (`roAppMemoryMonitor` + telnet `8085`) |
| **Politicas Store (Criterios 2.4 y 4.15)** | Sin P2P local, sin browser/salidas externas, sin listas IPTV preinstaladas | 100% cumplimiento por diseno (QR/movil para URLs externas, edicion Store sin IPTV) | Parcial (checks estaticos de manifiesto/URLs) | Si (Channel Behavior Analysis) |

### 6.2 Que se verifica hoy sin TV vs protocolo cuando llegue la TV del owner

- **Verificable hoy sin TV:** compilacion `bsc`, reglas `bslint`, pruebas unitarias `brs-node --no-sg` (protocolo Stremio, `Streams`, `Debrid`, `Addon`, `Store` con mocks, `LruCache`, `Hlsp`, `UtilPure`), pruebas de arbol SceneGraph basicas con `brs-node --root`, auditoria automatica de 0 `AppendFile`/`WriteAsciiFile`/`Flush` en rutas del Render Thread, conteo de `<Video>`/`<MaskGroup>` en XML, integridad de `locale/*.json` y tamano del `.zip`.
- **Protocolo de validacion en la TV fisica del owner (Fase 4):**
  1. Instalar `v0.2.2` sin cambios (linea base) y medir via telnet `:8085` + `:8888/log`: modelo exacto (`GetModel`), OS, `GetGraphicsPlatform()`, `GetChannelMemoryLimit()`, `AppLaunchComplete`, RAM libre al arranque y tras 5 ciclos Home->Details->Player->Home, stalls y TTFF de 3 fuentes (MP4 directo, HLS, Debrid).
  2. Instalar nuestra build optimizada en la misma TV, con la misma cuenta y red Wi-Fi, y repetir exactamente las 5 pruebas.
  3. Ejecutar prueba de estres de 30-60 minutos (scroll rapido, entrada/salida de `LiveScreen`, cambio de 5 fuentes consecutivas, simulacion de presion de memoria) verificando 0 crashes y recuperacion efectiva en `onMemWarning()`.

---

## 7. Estrategia Fork vs Upstream

**Politica actual:** **NO** enviar nada a `upstream` ni abrir PRs publicos todavia. Todo el trabajo se consolida, prueba y mide primero en ramas del fork `JoshRob297/nuvio-roku`.

| Categoria | Que permanece solo en el fork (`JoshRob297/nuvio-roku`) | Candidatos futuros a PR pequeno a `upstream` (solo tras autorizacion y prueba en TV) |
|---|---|---|
| **Infraestructura y calidad** | `package.json`, `bsconfig.json`, `tests/`, `tools/`, `.github/workflows/ci.yml` (upstream rechazo tests/CI en PR #33). | Ninguno. |
| **Arquitectura profunda** | Shell unificada, `Router` lazy/unload, `DeviceProfile`, `StoreWriteTask`, eliminacion masiva de `98` `BS1140`, redisenio de `PosterItem` sin `MaskGroup`, eliminacion de `m.global` como bus mutable, refactor de `i18n`. | Ninguno (demasiado grandes para el flujo de integracion manual de upstream). |
| **Fixes puntuales y autocontenidos** | Integrados primero en el fork y validados en CI + TV fisica. | 1) Fix doble `sourceCards()` (`Playback.brs:907-908`); 2) `onMemWarning()` liberando caches (`MainScene.brs:1347-1349`); 3) Cache de `roRegex` en `Streams.brs`; 4) Fix `ServerTask.brs:48-51` (`Append`); 5) Evidencia real en dispositivo para PRs abiertos `#45` y `#47`. |

---

## 8. Riesgos Tecnicos, Decisiones Arquitectonicas (ADRs) y Criterios de Done

### 8.1 Decisiones arquitectonicas registradas

- **ADR-01 (Fork + Refactor incremental vs Scratch):** aprobado refactor incremental sobre `a4f130e6` para conservar paridad funcional de ~30 subsistemas mientras se corrigen los cuellos estructurales.
- **ADR-02 (Eliminar `<MaskGroup>` en listas recicladas):** en Roku de gama baja, cada `<MaskGroup>` implica un pase offscreen costoso y `Mask_Caps` agrega 4 `Poster` por celda. Se adopta renderizado plano/rectangular con foco nativo en listas (`low`/`mid`).
- **ADR-03 (Unico `<Video>` activo bajo demanda):** ningun componente de portada (`Hero`, `DetailsScreen`, `ExpandedCard`) instanciara `<Video>` al arranque; la reproduccion de video/trailers/live crea su pantalla bajo demanda y libera el nodo al cerrar.
- **ADR-04 (Cero I/O sincrono en Render Thread):** logging a buffer en RAM/consola y persistencia en `StoreWriteTask` asincrono con debounce/coalesce.
- **ADR-05 (Mantener compatibilidad de archivos `Store` y `locale/*.json`):** durante Fases 0-3 no se cambian formatos de archivo en `cachefs:/` ni claves de `roRegistrySection` para poder comparar `v0.2.2` vs fork en la misma TV sin perder sesiones ni perfiles.

### 8.2 Riesgos tecnicos y mitigaciones

| Riesgo | Severidad | Mitigacion |
|---|---|---|
| **Foco roto al migrar pantallas a lazy-load** | Alta | Mantener `Router` con pila explicita de foco (`lastFocusNode`, `rowItemFocused`) y probar navegacion con `brs-node --root` + QA manual en TV. |
| **Perdida de progreso de reproduccion al hacer `St_SaveProgress` asincrono** | Media | Actualizar la cache en RAM sincronamente en el momento del evento y hacer flush forzado en `pause`, `closePlayer` y fin de reproduccion (`>95%`). |
| **Colisiones de cambios entre ramas paralelas (perf vs render vs ci)** | Media | Matriz estricta de propiedad de archivos en `docs/COORDINACION_DEEPSEEK.md` y orden de integracion serializado (CI -> Perf -> Render). |
| **Optimizacion prematura sin datos reales de TV** | Media-Alta | En Fases 0-2 atacar solo defectos objetivamente perjudiciales en cualquier Roku (I/O en UI, `MaskGroup`, `roRegex`, `onMemWarning`, `BS1140`, LRU). Ajustes finos de umbrales y `ui_resolutions` esperan la TV fisica en Fase 4. |
| **Regresiones en rutas no cubiertas por `brs-node` (sockets, `Video`, codecs)** | Alta | No reescribir `TsPipeTask` ni `Hlsp` en Fases 1-2; solo tocar fronteras seguras y probar en TV fisica antes de optimizar internos de streaming. |

### 8.3 Criterios globales de Done (por entrega y por fase)

Una entrega tecnica se considera **Done** solo cuando cumple todos estos puntos:
1. Compila en `bsc` sin incrementar errores (y con `0` errores a partir de Fase 2).
2. Pasa `bslint`, todas las suites de `brs-node` y validaciones de XML/i18n/tamano `.zip <= 4 MB`.
3. Respeta las fronteras de archivos de su rama y no introduce I/O sincrono en el Render Thread ni nuevas dependencias en `m.global`.
4. Incluye notas breves de pruebas ejecutadas y riesgos residuales; en cambios de Fase 3-4, incluye checklist de verificacion en la TV fisica del owner.
5. No modifica `upstream`, no toca `main` directamente sin revision del lead y no abre PRs publicos sin autorizacion.
