# Fase 5A: DeviceProfile v2, capacidades fail-closed y presupuestos adaptativos

- **Proyecto:** `JoshRob297/nuvio-roku` (fork de `Esmequiinn/NuvioTVSmart-Roku`).
- **Rama de trabajo:** `JoshRob297/nuvio-roku-ds-deviceprofile-v2` (base `978f91ed`, `JoshRob297/nuvio-roku-integration`).
- **Fecha:** 29 de diciembre de 2026.
- **Alcance:** deteccion de capacidades + clasificacion `low/mid/high` + override manual + diagnostico visible + presupuestos adaptativos reales. Sin features ni branding nuevos y sin tocar `main` ni upstream.

---

## 1. Hallazgos de API y causa raiz del `limit=` vacio en la JVC

### 1.1 `roAppMemoryMonitor.GetChannelMemoryLimit()` devuelve un AA, no un entero

Documentacion oficial `ifAppMemoryMonitor` (Roku OS 13+): `GetChannelMemoryLimit()` devuelve un `roAssociativeArray` con `maxForegroundMemory`, `maxBackgroundMemory` y `maxRokuManagedHeapMemory`. El codigo anterior hacia `ToInt(lim, 0)` directamente sobre ese AA, por lo que `spec.memLimitKb` quedaba en `0` y `Log_Start()` imprimia `limit=` vacio (`Str_Any(AA)` = `""`).

- **Fix:** `Perf_MemoryLimitKb()` en `components/UtilPure.brs:982` acepta AA (prefiere `maxForegroundMemory`, fallback `maxRokuManagedHeapMemory`), enteros legados y strings; ignora `invalid`/vacio; convierte heuristica de bytes a KB si el valor supera `10485760` (10 GB en KB; un limite de app en bytes realista cae ahi, ej. `204800000` -> `200000 KB`). El log de arranque (`MainScene.brs:817`) ahora imprime `limitKb=`/`availKb=` parseados y `DP_Summary()` los expone.

### 1.2 `CanDecodeVideo` / `CanDecodeAudio` y fail-closed

Documentacion oficial `ifDeviceInfo`:
- `CanDecodeVideo(video_format as Object) as Object` / `CanDecodeAudio(audio_format as Object) as Object` devuelven un AA con flag booleano `result` (ej. `{"codec":[...],"result":false,"updated":"codec"}`).
- Las claves del AA de entrada son fully case-insensitive desde Roku OS 14.1; para versiones anteriores hay que usar claves en **minusculas** entre comillas. El codigo anterior usaba `{ Codec: ... }`, `{ ChCnt: 6 }`.
- Si la API falla, devuelve algo no-AA o sin `result` booleano, el resultado debe ser **false** (fail-closed). El codigo anterior hacia `if AA and result=false then return false; return true`, asumiendo `true` ante `invalid`, excepcion o forma inesperada.

**Fix en `components/UtilPure.brs`:**
- `Device_CanResult(r)` (`:234`): solo `true` si `type(r)="roAssociativeArray"`, existe `result`, `IsBool(result)` y `result=true`.
- `Device_CanVideo(codec)` (`:242`): usa `{ "codec": <minusculas> }` y devuelve `Device_CanResult`, con `try/catch` -> `false`.
- `Device_CanH264` (`"mpeg4 avc"` con fallback `"h264"`), `Device_CanAV1`, `Device_CanVP9`.
- `Device_CanHevc` (`:274`) aplica `Device_HevcAllowed(raw, gfx, ui)` (`:260`): ademas del `result` crudo exige `gfx` no vacio y distinto de `directfb`, y `ui` no vacio y distinto de `sd`/`hd`. Es una guarda conservadora fail-closed que garantiza que en la JVC 720p (`ui=hd`) el HEVC nunca se anuncie compatible aunque la API cruda devuelva un valor dudoso.
- `Device_Can4K` (`:291`): exige `GetVideoMode()` con prefijo `2160` y `Device_CanHevc()` segun la guarda anterior; cualquier excepcion/API invalida -> `false`.
- `Device_CanDV` / `Device_CanHDR10` (`:310`/`:315`): `GetDisplayProperties()` en `try/catch`, AA o `false`.
- `Device_Audio` (`:320`): claves minusculas `{ "codec": ... }`, `{ "codec": "aac", "chcnt": 6 }`; cada codec fail-closed con `Device_CanResult`; fallo global devuelve todos `false`. Mantiene cache `m.audioCaps` (limitacion documentada abajo).

**Evaluacion `rokuSafe` / `Stream_Unplayable`:** `Stream_Unplayable()` en `components/Streams.brs:330` no se edito por la frontera de archivos del task. Consume `Device_Can4K()`, `Device_CanHevc()` y `Device_CanDV()`; con los fixes anteriores en la JVC 720p devuelve `false` en HEVC y 4K, por lo que los streams `HEVC/x265/H.265/10bit/2160p/4k` quedan marcados `incompatible=true` y se ordenan al final / se saltan en autoplay y failover.

---

## 2. Snapshot de dispositivo y clasificacion

### 2.1 Campos capturados (`DP_Detect`, `DeviceProfile.brs:39`)

| Grupo | Campos del spec | Fuente / fallback |
|---|---|---|
| Identidad | `model`, `modelName`, `modelType` (`TV`/`STB`), `os`, `osBuild` | `roDeviceInfo.GetModel/GetModelDisplayName/GetModelType/GetOSVersion`; vacio si falla |
| Pantalla | `ui` (`sd/hd/fhd`), `videoMode`, `displayType`, `gfx` | `GetUIResolution().name`, `GetVideoMode`, `GetDisplayType`, `GetGraphicsPlatform` |
| Memoria | `memLimitKb`, `memAvailKb`, `memPct`, `memLevel` | `roAppMemoryMonitor.GetChannelMemoryLimit/GetChannelAvailableMemory/GetMemoryLimitPercent`, `GetGeneralMemoryLevel`; `invalid`/vacio -> `0`/`-1`/`""` sin romper |
| Video | `h264`, `hevc`, `av1`, `vp9`, `k4` | `CanDecodeVideo` fail-closed + guarda `Device_HevcAllowed` |
| HDR/DV | `hdr10`, `dv` | `GetDisplayProperties().Hdr10/Hdr10Plus/DolbyVision` |
| Audio | `ac3`, `eac3`, `dts`, `truehd`, `multi` (AAC 6ch) | `CanDecodeAudio` fail-closed |
| Politica | `perfMode`, `lite`, `override`, `detected`, `profile` | `Perf_Mode()`, `App_Lite()`, override persistido, clasificador |

### 2.2 Clasificador puro `DP_Classify` (`DeviceProfile.brs:22` -> `Perf_ClassifySpec` en `UtilPure.brs:995`)

Orden exacto:
1. Override manual (`spec.override`): `low/light/ligero` -> `low`; `mid/normal` -> `mid`; `high/alto` -> `high`. Cualquier otro valor -> `auto` (sin override).
2. `perfMode="light"` o `lite=true` -> `low`.
3. Senales de gama baja -> `low`: `gfx="directfb"`, `ui="sd"`/`"hd"`, `memLimitKb>0 and memLimitKb<92160`, `memLevel="low"|"critical"`, `memPct>=92`.
4. Si no hay ningun dato (`gfx=""`, `ui=""`, `mem<=0`) -> `low` (fail-closed).
5. `high` solo si `gfx` es OpenGL/GLES, `memLimitKb>=184320` (180 MB) y no hay senal de `low`. **Un dato de memoria ausente (`0`) nunca produce `high`**.
6. `mid` si `gfx` es OpenGL/GLES (sin memoria suficiente para `high`) o si `memLimitKb>=90000`.
7. Resto -> `low`.
8. Compatibilidad legada: `perfMode="normal"` promueve un `low` detectado a `mid` (se conserva el comportamiento previo de `Modo de rendimiento`; no cambia `Perf_Mode`/`Perf_Light`).
9. Override manual se aplica despues en `DP_ProfileWithOverride` (`DeviceProfile.brs:31`) sobre `detected` (sin override) para conservar trazabilidad `detected` + `override` -> `profile`.

### 2.3 Por que la JVC SI32RF (720p, Roku OS 16.0.4) queda `low`

- `GetUIResolution().name = "hd"` -> paso 3 la fuerza a `low` antes de evaluar memoria.
- Aunque `gfx` fuese `opengl`, `ui=hd` ya bloquea `mid/high`; si `gfx=directfb`, tambien.
- `Device_CanHevc()` -> `Device_HevcAllowed(raw, "opengl", "hd")` = `false`; `Device_Can4K()` = `false` por `GetVideoMode()` `720p`; `DV` segun `GetDisplayProperties`.
- Aunque `GetChannelMemoryLimit()` devuelva `invalid`/AA vacio, `memLimitKb=0` no sube el perfil (nunca `high`; `ui=hd` ya lo deja en `low`). Si el AA trae `maxForegroundMemory`, se muestra en diagnostico/log.
- Con override `Auto`, el resultado final es `profile=low`.

---

## 3. Override manual y diagnostico

### 3.1 Persistencia y aplicacion

- Valores canonicos: `auto / low / mid / high`; etiquetas UI: `Automático / Ligero / Normal / Alto`.
- Persistencia: seccion de registro `nuviotv_perf`, clave `perfProfileOverride`, escrita en cola asincrona por `Perf_SetProfileOverride()` (`Store.brs:273`) -> `St_QueueSectionReg` + `St_TaskSend()` (sin `Flush()` en Render Thread). `Perf_ProfileOverride()` (`UtilPure.brs:954`) lee primero el override en memoria (`m.perfProfileOverride`) y luego el registro. No modifica `Perf_Mode`/`Perf_Light` ni la clave legada `nuviotv_perf.mode`.
- Perfil efectivo publicado para Tasks: `Profile_Persist()` (`MainScene.brs:785`) encola `nuviotv_perf.profile` (raw string) en `init()` (`MainScene.brs:127`) y en cada reaplicacion; `PosterCacheTask` lo lee para sus topes de disco/edad (`Pc_Profile`, `PosterCacheTask.brs:5`). Las Tasks que usan `Perf_Slots()` calculan el perfil con `Perf_Profile()` (`UtilPure.brs:1066`, override + deteccion basica), sin depender de `DeviceProfile.brs`.
- Aplicacion en caliente: fila `Perfil de dispositivo` en Ajustes > Avanzado (`Settings.brs:543`, handler `Settings.brs:692`) cicla valores, llama `Perf_SetProfileOverride()` + `Profile_Reapply()` (`MainScene.brs:797`). `Profile_Reapply()` recalcula `DP_Apply`, `m.budget`, `m.gifsEnabled`, `m.expandEnabled`, detiene/inicia `uiWatch`, oculta GIF/expanded y persiste. Los presupuestos de cache/prefetch/concurrencia y el override se aplican **al instante**.
- **Reinicio requerido solo para capas opcionales si se parte de `low`:** la capa GIF y sus timers/campos `m.global.gif*` se crean en `init()` solo si el perfil inicial no es `low`. Pasar de `low` a `mid/high` en caliente no recrea esa capa ni los campos de `expandShift`; conviene reabrir el canal para habilitar GIF/expand visuales. Bajar de `mid/high` a `low` si apaga GIF/expand en caliente.

### 3.2 Diagnostico visible

- `Diag_Info()` (`Settings.brs:162`) ahora obtiene un snapshot fresco (`DP_Detect()`) y muestra en la pantalla **Diagnóstico**:
  - version/edicion/origen, `Roku` con `modelName (model) · TV|STB`, `Roku OS` con build;
  - `Perfil de dispositivo`: `detectado=<low|mid|high> · override=<auto|low|mid|high> · activo=<profile>`;
  - `Modo de video`: `videoMode · displayType · UI <ui> · gfx=<gfx>`;
  - `Memoria libre`: `availKb KB · <memPct>% · <memLevel> · max=<memLimitKb> KB` (si hay limite);
  - `Formatos compatibles`: `HEVC: Sí/No · 4K: Sí/No · HDR10: Sí/No · DV: Sí/No`;
  - `Video`: `H.264 / AV1 / VP9`; `Audio`: resumen `Device_AudioSummary()` (Estéreo + 5.1/DD/DD+/DTS/TrueHD).
- `Set_DeviceInfo()` (`Settings.brs:127`) incluye el perfil activo y los formatos; `Device_Summary()` (`UtilApp.brs:35`) agrega `profile=<perfil> (<override>)` sin claves i18n nuevas en componentes particionados.
- Claves i18n nuevas agregadas a los 11 `locale/*.json` (set consistente, `1,342` claves): `Perfil de dispositivo`, `Alto`, y la descripcion de la fila de override. No se agregaron literales `L()` nuevos en `UtilApp.brs` para no tocar particiones de Tasks/vistas.

---

## 4. Presupuestos adaptativos (`DP_Budget`, `DeviceProfile.brs:135`)

`low` conserva los topes seguros que ya tenia el build en la JVC (mismos valores que el modo ligero/actuales); `mid`/`high` amplian cache/concurrencia/prefetch/GIF. `Perf_Slots(n)` (`UtilPure.brs:1076`) usa el perfil: `low` -> `max(2, n/2)` con tope `<= n` (mismos slots que el modo ligero previo), `mid/high` -> `n`.

| Presupuesto | low (JVC) | mid | high | Donde se aplica |
|---|---:|---:|---:|---|
| `metaCache` (entradas, limpia al superar) | 80 | 120 | 160 | `MainScene.cacheMeta` (`:1986`) |
| `logoCache` (entradas) | 300 | 400 | 500 | `MainScene.onLogoFound` (`:2498`) |
| `posterMap` (URLs locales en RAM) | 160 | 300 | 450 | `MainScene.onPosterCache` (`:1263`) |
| `posterSlots` (descargas simultaneas) | 2 | 3 | 4 | `m.posterTask.slots` en `Poster_Cache` (`:1205`) |
| `posterPerRow` / `before` / `after` filas | 8 / 0 / 2 | 12 / 1 / 4 | 16 / 2 / 6 | `MainScene.Poster_Cache` |
| `posterDiskFiles` (`cachefs:/p/`) | 120 | 250 | 400 | `PosterCacheTask.Pc_MaxFiles` (`:15`) |
| `posterDiskAge` | 7 dias | 10 dias | 14 dias | `PosterCacheTask.Pc_MaxAge` (`:22`) |
| `gifFrames` / `gifWindow` / `gifMinFrames` | 8 / 2 / 4 | 12 / 3 / 6 | 16 / 4 / 8 | `MainScene.Gif_*` (`:2891`) |
| `prefetchMax` (items en cola Hero) | 2 | 4 | 5 | `MainScene.Hero_Prefetch` (`:1642`) |
| `logoSize` / `backgroundSize` (TMDB) | `w342` / `w780` | `w500` / `w1280` | `w500` / `w1280` | `DP_ImageSize` en `heroData`/`openExpanded`/`Ambient_Slide` (`MainScene`) |
| `Perf_Slots(n)` catalogo/streams | `max(2,n/2)` (ej. 10->5, 6->3) | `n` | `n` | `CatalogTask` (`Perf_Slots(10/8)`) y `StreamTask.brs:87` (`Perf_Slots(6)`) |
| `DP_MemTightLive` umbral proactivo | `memLevel low/critical`, `memPct>=88`, o `availKb>0 and <8192` | igual | igual | `MainScene.Profile_MemTight` (`:758`); `onHeroDelay`/`Hero_Prefetch`/`Poster_Cache` reducen prefetch (5 pistas, 1 fila after) o recortan caches con cooldown de 15 s (`Profile_TrimMemory`, `:771`) |

Notas:
- `PosterCacheTask` no incluye `DeviceProfile.brs` y su XML no se edito (frontera); lee `nuviotv_perf.profile` del registro con fallback `low`. La escritura de ese perfil es asincrona; en el primer arranque una tarea podria usar topes `low` hasta el primer flush (seguro, solo mas conservador).
- `Perf_Slots` en Tasks no usa `m.perfProfile` de MainScene (cada VM tiene su `m`): `Perf_Profile()` consulta override/registro + deteccion basica con `perfProfileOverride` persistido. Si el usuario cambia el override y lanza una fuente antes del flush del registro, la Task puede usar el valor previo durante esa ventana minima.

---

## 5. Cambios por archivo:linea

| Archivo | Cambio | Lineas clave |
|---|---|---|
| `components/UtilPure.brs` | `Device_CanResult/CanVideo/CanH264/AV1/VP9/HevcAllowed/CanHevc/Can4K/DisplayProps/CanDV/CanHDR10/Audio` fail-closed y claves minusculas; `Perf_NormalizeOverride/Profile/Override/SafeInt/MemoryLimitKb/ClassifySpec/DetectBasic/Profile/Slots` | `:232-346`, `:942-1088` |
| `components/core/DeviceProfile.brs` | Spec v2, `DP_Classify` puro, override, `DP_Detect/DP_Snapshot/DP_Summary/DP_Apply`, `DP_Budget`, `DP_ImageSize`, `DP_MemTightLive` | `:5-199` |
| `components/MainScene.brs` | `m.budget`, `Profile_Persist/Reapply/MemTight/TrimMemory`, `Log_Start` con snapshot, presupuestos en `Poster_Cache/onPosterCache/cacheMeta/onLogoFound/Hero_Prefetch/Gif_*`, sizes por perfil, `onMemWarning` actualiza budget/persistencia | `:57`, `:127`, `:758-830`, `:1205-1284`, `:1627-1660`, `:1918`, `:1986-2058`, `:2382`, `:2498-2508`, `:2770`, `:2891-2912` |
| `components/Settings.brs` | Fila `perfProfile` (ciclo Auto/Ligero/Normal/Alto), handler + `Profile_Reapply`, diagnostico ampliado, `Set_DeviceInfo` con perfil | `:127-140`, `:162-212`, `:543-548`, `:692-696` |
| `components/Store.brs` | `Perf_SetProfileOverride` con cola async (sin Flush UI) | `:272-278` |
| `components/tasks/PosterCacheTask.brs` | `Pc_Profile/Pc_MaxFiles/Pc_MaxAge` por perfil | `:5-31` |
| `components/tasks/StreamTask.brs` | Concurrencia de streams via `Perf_Slots(6)` | `:87` |
| `components/UtilApp.brs` | `Device_AudioSummary` tolerante a caps invalidos; `Device_Summary` con `profile=(override)` | `:22-45` |
| `locale/*.json` (11) | Nuevas claves consistentes: `Perfil de dispositivo`, `Alto`, descripcion de override | 1,342 claves en todos |
| `tests/test_device_profile.brs` | +53 checks: `DP_Classify` low/mid/high, JVC 720p, memoria vacia/AA/int/bytes, codecs fail-closed, override auto/light/ligero/normal/alto, budgets, sizes, `Perf_Slots` por perfil | `:16-97` |

No se tocaron `components/Streams.brs`, `components/Playback.brs`, `components/Config.brs`, `components/Http.brs`, `components/I18n.brs`, tareas de escritura ni tests/CI ajenos.

---

## 6. Verificacion ejecutada

- `npm ci --ignore-scripts && npm run ci`: **PASS**
  - `bsc`: `0` errores (`0` `BS1140`).
  - `bslint`: `0` errores; warnings preexistentes `BSLINT1005/1006` informativos.
  - Estaticos: `locale` 11 archivos / 1,342 claves, `ids XML` 52 componentes / 444 usos / 0 colisiones, grafo scripts OK, Fase 3A (`0 <Video>`, `0 uiAct`, `0 Flush` fuera de `Store.brs`), Fase 3B OK.
  - Suites `brs-node --no-sg`: **15 suites, 1,078 verificaciones PASS** (`test_device_profile.brs`: 104).
  - `npm run package`: 370 archivos, `1,335,593` bytes (`1.27 MiB`) < 4 MiB.
- `NUVIO_CONFIG_FILE=/home/sistver/.config/nuvio-roku/Config.brs npm run package:local`: **PASS**, overlay Config activo (`components/Config.brs` sustituido en memoria, 778 bytes; sin imprimir valores).
  - Artefacto: `dist/nuvio-roku.zip`, **370 archivos, 1,335,812 bytes (1.27 MiB)**.
  - SHA-256: `1bc56a4d9336bd8f558b66f199c24fb8053204471e41dae8440a6227862c365b`.
  - `components/Config.brs` del repo sigue intacto (478 bytes vacio en git).

---

## 7. Riesgos y limitaciones

1. **Guarda HEVC conservadora:** `Device_HevcAllowed` bloquea HEVC en cualquier dispositivo con `ui=hd`/`sd` o `gfx=directfb`, aunque el hardware pudiera decodificar HEVC 1080p. Es intencional (low-end first / fail-closed) y evita el fallo `player error -5 unsupported video format H.265` en la JVC; en TV 720p con HEVC real se vera prioridad a H.264 (funcional, menor resolucion de origen).
2. **`GetChannelMemoryLimit` unidades:** la doc oficial no explicita unidad para `maxForegroundMemory`; se asume KB con heuristica de bytes para valores >10M. Si en la JVC el valor real difiere, el log `limitKb=` lo revelara; no afecta la clasificacion `low` porque `ui=hd` ya la fuerza.
3. **Cache de `Device_Audio`:** se conserva `m.audioCaps` por rendimiento (llamadas repetidas en ordenamiento de fuentes); Roku recomienda reconsultar `CanDecodeAudio` antes de reproducir si cambia la salida de audio (HDMI/private listening). No se rompio el comportamiento previo; mejora futura: invalidar cache en `audioCodecCapabilityChanged` (requiere tocar `source/main.brs`, fuera de frontera).
4. **Tareas y override en caliente:** `PosterCacheTask` depende de `nuviotv_perf.profile` persistido asincronicamente; en el primer arranque o justo tras cambiar override puede usar temporalmente topes `low` (seguro). `Perf_Profile()` en Tasks re-detecta basicamente porque no comparten `m.perfProfile` con MainScene.
5. **GIF/expand al pasar de `low` a `mid/high`:** presupuestos y clasificacion se aplican en caliente; la capa GIF/timers y campos `expandShift` creados condicionalmente en `init()` requieren reabrir el canal si el arranque fue `low` (documentado en la descripcion de la fila).
6. **`Stream_Unplayable` en `Streams.brs`:** no se edito por frontera; su comportamiento depende 100% de `Device_Can*` corregidos. `components/Playback.brs` tampoco se edito; sus mensajes de error ya consultan `Device_Can4K/Device_CanHevc` y se benefician del fix.
7. **Proactive memory:** `DP_MemTightLive` usa umbrales (88%, 8 MB, `low/critical`) conservadores; si la TV reporta valores atipicos, el peor caso es recortar caches/prefetch (sin perdida funcional, solo recarga de posters).

---

## 8. Checklist de prueba en TV fisica (JVC SI32RF, 720p, Roku OS 16.0.4)

1. **Instalar** `dist/nuvio-roku.zip` con Config overlay y abrir telnet `:8085`.
2. **Log de arranque:** confirmar `start ... profile=low detected=low override=auto ... limitKb=<valor> availKb=<valor> used=<pct>% level=<low|normal|...> hevc=false 4k=false` y `0` errores `ReadAsciiFile`/`ParseJSON`/`roFilesystem`.
3. **Diagnostico:** Ajustes > Acerca de > Diagnóstico: verificar `Perfil de dispositivo` (`detectado=low`, `override=auto`, `activo=low`), modelo/TV, modo de video `720p`, UI `hd`, gfx, memoria `availKb/%/level/limitKb` y `Formatos compatibles` con `HEVC: No`, `4K: No`, `HDR10/DV` segun TV y `Audio` (Estereo + lo detectado).
4. **Override:** Ajustes > Avanzado > Perfil de dispositivo: ciclar `Automático -> Ligero -> Normal -> Alto -> Automático`. Confirmar log `profile <old> -> <new> override=<valor> detected=<...>`, que no reinicia ni crashea, que persiste tras cerrar/reabrir el canal, y que en `Diagnóstico` cambia `override`/`activo`. Volver a `Automático` (o `Ligero`) para la TV.
5. **HEVC/4K mal marcado:** abrir una fuente con streams 1080p HEVC/x265 y 4K; confirmar badge/orden `No compatible` al final, que autoplay/failover elige H.264 1080p/720p y que `Stream_Unplayable` no deja pasar HEVC como compatible en la JVC.
6. **Rendimiento y memoria:** navegar Home 5 filas (confirmar scroll fluido, posters cargan con `w342/w780`, cola prefetch reducida a 2), abrir/cerrar Detalles y Player 2-3 veces; revisar `:8085` por `memory trim proactive`/`memory warning`/`stall`; confirmar 0 crashes y margen de memoria estable.
7. **Cache disco:** tras navegar, verificar que `cachefs:/p/index.json` se mantiene acotado (~120 archivos en `low`) y que GIFs/expand siguen desactivados en `low`; si se prueba override `Alto` y se reabre, confirmar que no hay OOM en la JVC (volver a `Automático` si el hardware no lo soporta).
