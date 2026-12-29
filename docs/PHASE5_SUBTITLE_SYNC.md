# Fase 5B: Sintonia de subtitulos (auditoria, fixes, diagnostico y AutoSync)

- **Rama:** `JoshRob297/nuvio-roku-ds-subtitle-sync` (base `JoshRob297/nuvio-roku-integration` HEAD `978f91ed`).
- **Alcance ejecutado:** auditoria del pipeline completo de subtitulos, fixes acotados de timing/estado, logs de diagnostico, mejoras seguras de UI y diseno de viabilidad AutoSync no-AI.
- **Sin push, sin PR, sin tocar `main` ni upstream.** Archivos fuera de frontera (`PlayerDataTask.brs`, `Http.brs`, `UtilPure/UtilApp`, `locale/*.json`, `assets/i18n_partitions.json`) no se modificaron.

---

## 1. Auditoria del pipeline de subtitulos

### 1.1 Flujo de datos

1. **`SubtitleTask.brs`** consulta manifests/OpenSubtitles (con `extra` = `videoHash/videoSize/filename` cuando existe), normaliza con `Sub_NormalizeTrack`, deduplica por `Sub_UrlKey`, ordena por idioma/forzado/SDH y limita a 160. Emite `subs` y un log resumen.
2. **`Playback.brs`**
   - `fetchStreams()` crea una `SubtitleTask` base (sin extra) y la deja correr en paralelo con `StreamTask`.
   - `playStream()` llama `Subs_ForStream(s)` antes de `showPlayer()`: si el stream trae `videoHash/videoSize/filename`, crea otra `SubtitleTask` con `extra`.
   - `Play_Begin()` espera hasta `Play_SubsWaitSeconds()` (0.6 s) por la tarea de subtitulos vigente antes de `launchAttempt()`; `onSubsLoaded()`/`onSubsWait()` despiertan el arranque.
   - `onSubsLoaded()` actualiza `m.ctx.subs`, reconstruye `currentExternalSubs()` y empuja `m.player.extraSubs`; si el reproductor ya esta abierto el subtitulo se adjunta tarde sin reiniciar el video.
   - `showPlayer()` pasa `info.subDelayMs`, `info.subDelayKey`, `info.videoId`, etc. y `launchAttempt()` arma `content.SubtitleTracks` con `subtitleTracks()` (solo para el selector nativo/ASS).
3. **`PlayerScreen.brs`**
   - `applySubtitlePreference_Run()` elige pista segun `subLang/subLang2/forcedSubs` o `pinnedSubUrl`; `onExtraSubs()` refresca el panel abierto o re-aplica preferencia si el usuario no eligio pista y la primaria no estaba resuelta.
   - `openSubsLang()` distingue `internal` (Roku) de externos (`reload:` o `Ex_SubSelect`); `openSyncLinePicker()` y `choosePanel("subSyncCue")` aplican `Ex_CalcSyncDelay`.
4. **`PlayerExtras.brs`**
   - `Ex_SubSelect(track)`: si `Ex_UseCustom(track)` (http, no `.ass/.ssa`, `customSubs=true`) crea `PlayerDataTask(mode="subs")` y dibuja en `subLayer`; si no, delega a Roku (`globalCaptionMode="On"`, `subtitleTrack`).
   - `Ex_OnSubsLoaded()` recibe cues ya parseadas por `PlayerDataTask.Subs_Parse` y llama `Ex_Subs(settledPosition())`.
   - `Ex_Tick()` se ejecuta desde `PlayerScreen.onPosition_Run()` por cada notificacion de `video.position`; `Ex_CueAt()` busca la cue activa con `effectiveAt = at0 - delayMs/1000`; signo positivo = subtitulo mas tarde.
   - `Ex_SetSubDelay()` emite `event.type="subDelay"`; `Playback.Player_Event()` persiste via `St_SaveSubDelay`.
   - Panel de sincronizacion: `Ex_SubSyncOpen/Ex_SubSyncKey/Ex_SubSyncPaint` (±100/±500, Sincronizar linea, Restablecer, Cerrar).
5. **`Store.brs`**: `St_SubDelay(videoId)` lee `subdelay_<profileId>` (`{ d: ms, t: seg }`); `St_SaveSubDelay` escribe via cola asincrona de Store.

### 1.2 Hallazgos (Observado)

| Hallazgo | Evidencia antes del fix | Veredicto |
|---|---|---|
| **H1. Desfase guardado por `videoId` se aplicaba a cualquier subtitulo nuevo del mismo video** | `Playback.showPlayer` pasaba `St_SubDelay(videoId)`; `PlayerExtras.Ex_SubSelect` no reseteaba `m.subDelayMs` al cambiar de URL; `Store.St_SaveSubDelay` guardaba solo `{d,t}` | **Bug real de estado**: un offset calibrado para el release A se aplicaba al release B (o al primer dialogo de otra fuente) al cambiar de subtitulo. Corregido con clave de URL (`u`) y reset automatico. |
| **H2. Subtitulo externo podia heredar `nativeTrack` obsoleto en cambio de fuente/episodio** | `Ex_Reset()` no limpiaba `m.nativeTrack` ni `m.captionApplied`; `onInfo` no reiniciaba `captionApplied`; `onState("playing")` podia ejecutar `Ex_NativeCaptionApply()` con la pista nativa del video anterior | **Bug real de estado**: riesgo de reactivar/forzar una pista embebida vieja al cambiar de fuente. Corregido en `Ex_Reset` + `onInfo`. |
| **H3. Carrera de tareas de subtitulos al cambiar de fuente** | `Subs_ForStream()` reemplazaba `m.subtitleTask` sin detener la tarea anterior; la tarea base podia terminar despues y competir por `m.ctx.subs` | **Bug real de orden**: tareas huerfanas y posible parpadeo de lista. Corregido llamando `StopSubtitleTask()` antes de crear la tarea con `extra`. |
| **H4. Latencia de dibujo por notificaciones de posicion a 4 Hz** | `PlayerExtras.Ex_Init`: `notificationInterval = 0.25`; `Ex_Tick` solo corre en `onPosition_Run` | **Causa real de retraso variable 0-250 ms** (media ~125 ms): el subtitulo externo se dibuja en la siguiente notificacion, no en el instante del cue. Mitigado bajando a `0.1 s` solo mientras hay subtitulo externo activo (`Ex_SubFineTick`), y volviendo a `0.25 s` al desactivar/cerrar para no cargar el hilo UI del Roku low-end. |
| **H5. Embebido/ASS sin aviso claro en el panel de sincronizacion** | `Ex_SubSyncOpen` mostraba solo "Solo disponible para subtitulos externos..." y boton "Restablecer" ambiguo | **Mejora UX**: se antepone `Integrado ·` al aviso y se rotula `Restablecer (0.0 s)`. No se ofrecen botones de sync cuando el activo es Roku. |
| **H6. `Restablecer` ya existia** | `Ex_SubSyncOpen` def `id:"reset"` -> `Ex_SetSubDelay(0, true)` -> `St_SaveSubDelay` borra la entrada | Verificado y conservado; se mejoro etiqueta. Persistencia de 0 confirmada (borra, no deja `{d:0}`). |
| **H7. Calibracion `-300 ms` en `Ex_CalcSyncDelay`** | `PlayerExtras.Ex_CalcSyncDelay`: `capturedMs - cueStartMs - 300` | **Intencional, no bug**: compensa la latencia humana media entre oir la linea y pulsar OK en el control Roku. Documentado en codigo. Si el usuario elige una linea equivocada el error resultante es del uso, no del calculo. |
| **H8. Parsing SRT/VTT** | `PlayerDataTask.Subs_Parse/Subs_Time/Subs_CleanLines` (fuera de frontera, solo auditado) | **Sin bug de timing detectado**: soporta coma/punto, BOM UTF-8, `HH:MM:SS` y `MM:SS`, elimina tags/ASS overrides, ordena si hace falta, fusiona duplicados <50 ms, descarta `e<=s`. `.ass/.ssa` se delega a Roku por diseno (`Ex_UseCustom`). No se edito por frontera. |
| **H9. Llegada tardia tras `subsWait=0.6s`** | `Play_Begin` espera 0.6 s; `onSubsLoaded` sigue actualizando `m.ctx.subs` y `m.player.extraSubs` con el player abierto | **Correcto**: no reinicia playback ni queda desincronizado; `Ex_OnSubsLoaded` usa `settledPosition()` actual y `m.cueIndex=0`. Se agrego log `late=si` para confirmarlo en TV. |
| **H10. Cambio de fuente y `Subs_FromPool`** | `Subs_ForStream` usa `extra` del stream; si `extra=""` o ya cargado no relanza | **Correcto**; en cambio de fuente se recrea la tarea solo si el extra difiere. Al resetear preferencia en `onInfo`, el delay ahora se revalida contra la URL elegida. |

### 1.3 Causas mas probables del reporte del owner ("pequeno problema de sincronizacion")

1. **Offset constante del release del subtitulo** (mismo titulo/fps distinto): el archivo viene de otro release; el panel ±100/±500 o "Sincronizar linea" lo corrigen, pero antes H1 hacia que el offset se arrastrara al cambiar de subtitulo/fuente. Ahora se resetea al cambiar URL.
2. **Latencia de hasta 250 ms por `notificationInterval=0.25`** (H4): hacia que los subtitulos externos se vieran sistematicamente un poco tarde, aunque el archivo fuera correcto. Reducido a 100 ms con subtitulo externo activo.
3. **Subtitulos embebidos (Roku)**: si el owner reporto embebidos (issue #40), Roku los dibuja y la app no puede moverlos; la unica salida es usar un subtitulo externo SRT/VTT o el menu de accesibilidad de Roku. Ahora el panel lo muestra explicitamente.
4. **Drift creciente (FPS 23.976 vs 25)**: no es corregible con offset fijo; corresponde a AutoSync/FPS (seccion 5). El sintoma debe documentarse en TV: si el desfase crece linealmente, es el archivo/fps, no un bug de reproduccion.

---

## 2. Cambios aplicados (archivo:linea)

| Archivo | Lineas | Cambio |
|---|---|---|
| `components/Store.brs` | 1719-1766 | `St_SubDelayValue`/`St_SubDelayEntryKey` puros; `St_SubDelayKey(videoId)`; `St_SaveSubDelay(videoId, ms, subKey="")` persiste `{d,t,u}` (compatible con entradas legadas `{d,t}`). Reset a 0 sigue borrando la entrada. |
| `components/Playback.brs` | 1020-1044 | `onSubsLoaded`: guard `held` antes de log/avance, log `subs list kind=... extra=... count=... late=...`. |
| `components/Playback.brs` | 1432-1433 | `Subs_ForStream`: `StopSubtitleTask()` antes de crear la tarea con extra y log `subs reload extra=si host=...`. |
| `components/Playback.brs` | 1486, 1900 | `showPlayer.info.subDelayKey`; `subDelay` event pasa `subKey` a `St_SaveSubDelay`. |
| `components/tasks/SubtitleTask.brs` | 6, 137 | `roTimespan` al inicio y log final con `total=<n>` y `ms=<elapsed>` (sin cambiar formato `subs <kind> datos del archivo=si/no ...`). |
| `components/views/PlayerExtras.brs` | 106-118, 141-143 | `Ex_Reset`: limpia `subDelayKey/subLoadStarted/subPendingSource/nativeTrack/captionApplied` y restaura `notificationInterval=0.25`. `Ex_OnInfo` carga `subDelayKey`. |
| `components/views/PlayerExtras.brs` | 815-848 | Nuevos helpers: `Ex_DelayForTrack`, `Ex_SubFineTick`, `Ex_SubSource` (clasifica `embedded`/`servidor`/`addon` segun `extraSubs`). |
| `components/views/PlayerExtras.brs` | 872-892 | `Ex_SetSubDelay`: actualiza `m.subDelayKey` con la URL activa, emite `subKey`, log `sub delay ms=... prev=...`. |
| `components/views/PlayerExtras.brs` | 931-970 | Panel sync: aviso `Integrado · Solo disponible...`; boton `Restablecer (0.0 s)`. |
| `components/views/PlayerExtras.brs` | 1097-1148 | `Ex_SubSelect`: log `sub select source=... started=si/no posMs=... delayMs=...`; reset de delay si cambia la clave URL (`Ex_DelayForTrack`), evento de migracion/reset; `Ex_SubFineTick(true)`; log de embebido `sync=no`. |
| `components/views/PlayerExtras.brs` | 1167-1214 | `Ex_SubOff`/`Ex_OnSubsLoaded`: logs `sub loaded source=... cues=... ms=... started=... posMs=... delayMs=...` y `sub load fail ...`; en fallback nativo fija `m.nativeTrack=url`. |
| `components/views/PlayerExtras.brs` | 1242-1248 | Comentario de calibracion 300 ms en `Ex_CalcSyncDelay`. |
| `components/views/PlayerScreen.brs` | 1494-1497 | Log `sub sync line capturedMs=... cueStartMs=... delayMs=...`. |
| `components/views/PlayerScreen.brs` | 199-201 | `m.captionApplied = false` en `onInfo`. |
| `tests/test_subtitle_sync.brs` | nuevo | 43 verificaciones: `Ex_CueAt` (avance/retroceso/bordes/signo delay), `Ex_CalcSyncDelay` (calibracion, redondeo, clamp), `Ex_SyncLineWindow`, `Ex_DelayForTrack`, helpers Store de delay/clave. |
| `tests/run.js` | 518 | Registro de `test_subtitle_sync.brs` con `core + Store.brs + PlayerExtras.brs`. |

Decision de producto sobre el desfase: **se conserva por video, pero ligado a la URL del subtitulo externo (`u=Sub_UrlKey(url)`)**. Si el usuario cambia a otro subtitulo externo se pone 0 para esa pista (se borra la entrada previa al persistir 0); si vuelve a elegir el mismo release y no hubo otro guardado, el offset se puede recalibrar. Las entradas legadas sin `u` se migran solas al seleccionar la primera pista (se conserva el offset una vez y se le asigna la clave). Los subtitulos embebidos nunca aplican `subDelayMs`.

---

## 3. Como diagnosticar con logs (telnet `:8085`)

Los logs usan `Dbg_Log`: `print` en UI/tareas (visible en consola telnet) y buffer ligero; sin I/O a disco en Render Thread. Solo se emiten en carga/cambio/sync (no por frame ni por cue).

Secuencia tipica de un subtitulo externo:

```
subs reload extra=si host=addon.example.com
subs movie datos del archivo=si Addon=12, OpenSubtitles=8 total=20 ms=1840
subs list movie extra=si count=20 late=no
sub select source=addon started=si posMs=152340 delayMs=0
sub loaded source=addon cues=842 ms=610 started=si posMs=152340 delayMs=0
sub delay ms=-500 prev=0
sub sync line capturedMs=42150 cueStartMs=41600 delayMs=250
sub delay ms=250 prev=0
sub delay reset key-change ms=0
sub loaded source=addon cues=790 ms=540 started=si posMs=153000 delayMs=0
sub select source=embedded started=si posMs=160000 sync=no
```

Lectura:
- `late=no` con `subs list ... late=...`: si la lista llega antes o despues de arrancar playback (despues de los 0.6 s de `subsWait` aparece `late=si`; el subtitulo se adjunta sin reiniciar).
- `sub loaded ... cues=<n> ms=<carga+parseo> started=si/no posMs=...`: confirma cuantos cues tiene el archivo, tiempo de carga y si se aplico con playback ya iniciado.
- `source=addon|servidor|embedded`: origen real de la pista.
- `delayMs` en `sub loaded`: offset vigente al cargar (si no es 0 en una pista nueva es que se reutilizo offset del video).
- `sub sync line capturedMs=... cueStartMs=... delayMs=...`: audita `Ex_CalcSyncDelay` (incluye los 300 ms de calibracion).
- `delay reset key-change`: confirma que se limpio el offset al cambiar de URL.

Para aislar si el problema es del archivo: reproducir el mismo tramo con el mismo SRT en otro reproductor/PC y comparar; en TV anotar si el desfase es constante (offset -> panel ±100/500) o creciente (FPS/version -> AutoSync, no bug de player).

---

## 4. Limitaciones conocidas

- **Subtitulos embebidos (MKV/MP4) y ASS/SSA**: los dibuja Roku; `Ex_SubSelect` usa `globalCaptionMode`/`subtitleTrack` y no pasan por `subLayer`, por lo que no aceptan `subDelayMs` ni "Sincronizar linea". El panel muestra aviso `Integrado · Solo disponible para subtitulos externos (SRT/VTT) en Roku.` y solo ofrece Subtitulos/Cerrar.
- **SRT/VTT con DRM o headers especiales**: `PlayerDataTask.Subs_Fetch` usa `Http_Request` sin headers del stream; si el servidor exige auth el fallback intenta Roku nativo y puede fallar. Fuera de alcance (PlayerDataTask no editable en esta fase).
- **FPS drift**: un offset fijo no corrige 23.976 vs 25; el usuario vera desfase creciente. Ver seccion 5.
- **Precision maxima**: con `notificationInterval=0.1` mientras hay externo activo, el error de muestreo es <=100 ms (media ~50 ms); los botones ±100 ms permiten afinarlo. No se baja mas para no multiplicar eventos en Roku low-end.
- **Idioma distinto**: AutoSync futuro solo puede alinear contra pistas embebidas del mismo idioma/texto o por distribucion temporal; no cruza idiomas.
- **Dependencias fuera de frontera**: no se tocaron `locale`, `i18n_partitions`, `UtilPure/UtilApp`, `PlayerDataTask`, `Http`, `ProbeTask`, `StreamTask`. Cualquier mejora de parser o headers debe pasar por esas fronteras.

---

## 5. Diseno y viabilidad de AutoSync no-AI (issue #56)

### 5.1 Enfoque evaluado

Portar el concepto de NuvioTVSmart/NuvioDesktop (issue `Esmequiinn/NuvioTVSmart-Roku#56`, upstream `NuvioMedia/NuvioTVSmart#1058` / `NuvioDesktop#980`):

1. **Extraccion de referencia embebida via HTTP Range** (sin decodificar video/audio):
   - **MKV/WebM**: leer EBML Header/Segment -> `SeekHead`/`Tracks` para localizar track de subtitulo texto (`S_TEXT/UTF8`, `S_TEXT/ASS`, `S_TEXT/WEBVTT`) y `Cues`/`Cluster` offsets. Si `Cues` incluye `CueTrack` del subtitulo, leer los `BlockGroup/SimpleBlock` de esa pista en rangos acotados para reconstruir timestamps exactos (relative a `Cluster.Timecode`). Si `Cues` solo indexa video (habitual en MKV de ffmpeg/MakeMKV), hay que ubicar clusters por `SeekHead`/Cues de video y escanear bloques del track de subtitulo: coste alto y servidores con Range irregular pueden devolver 200 completo; imprescindible abortar si no hay `Accept-Ranges: bytes` o si el primer rango devuelve `Content-Length` completo.
   - **MP4/MOV**: parsear `moov` (`trak/mdia/hdlr` = `sbtl`/`text`, `stsd` `tx3g`/`wvtt`, `stts/stsc/stsz/stco` o `co64`). `moov` suele estar al inicio en faststart o al final en archivos grabados; descargar solo atomos necesarios por rangos; `mdat` no se toca. Fragmented MP4 (`moof/traf/tfdt/trun`) es otra variante.
   - **Rechazo rapido**: streams HLS/DASH (segmentos), ISO con PGS/VobSub (`hdmv_pgs_subtitle`, `dvd_subtitle`: bitmap, no texto), archivos sin pistas de texto -> fallback inmediato sin bloquear playback.
2. **Alineacion texto-a-texto**:
   - Normalizar texto (minusculas, sin tags/HTML, sin puntuacion, colapsar espacios) de los cues embebidos y de los cues del SRT/VTT externo ya parseado (`PlayerDataTask.Subs_Parse`).
   - Emparejar cues por similitud textual (Jaccard/Levenshtein acotado o prefijo de tokens) con tolerancia temporal amplia (p.ej. ±30 s) y tomar como ancla los pares con similitud >0.8 y unicos.
   - Con pares `(t_ext, t_ref)`: estimar primero **offset constante** = mediana de `t_ref - t_ext` (robusta a outliers). Luego, si hay >=8 anclas repartidas y el residuo tras offset muestra tendencia, estimar **drift** por regresion lineal (pendiente `k` ~ `23.976/25` u otro) con RANSAC simple/eliminacion de outliers.
   - **Gate de confianza**: aplicar solo si (a) >=6 anclas con texto coincidente, (b) >=40% de los cues externos con match o >=5 anclas fuertes repartidas en >=25% de la duracion, (c) residuo mediano <120 ms y (d) mejora clara frente a no tocar. Si falla, dejar el subtitulo original sin avisar de error (o toast discreto) y nunca bloquear la reproduccion. Devolver `{ok:true, offsetMs, scale, confidence}`.
   - **Reescritura**: transformar cada cue `t' = (t - t0) * scale + t0 + offset` (o solo offset si no hay drift), reordenar/validar `e > s`; opcionalmente mostrar en el panel "AutoSync ±X ms (confianza)" y fijar delay manual a 0. Como el render externo ya usa cues en memoria (`m.cues`), se puede aplicar en memoria sin re-subir archivo; persistir por `videoId|url` junto al delay.
3. **Integracion futura (fuera de esta fase)**:
   - `SubtitleTask`/`PlayerDataTask` (Tarea) haria la extraccion de rangos porque ya tiene hilo de red; `Http.brs` necesitaria helper Range (`Range: bytes=a-b`) con limite de bytes y timeout; `Playback` pasaria URL del stream y headers; `PlayerExtras` recibiria cues ya alineadas o `syncInfo`.
   - No toca el `<Video>` ni el failover; si AutoSync tarda, se aplica el SRT original primero y la mejora entra cuando termine (o se precalcula durante `subsWait` solo si el cache ya existe).

### 5.2 Riesgos y coste

| Riesgo | Mitigacion |
|---|---|
| MKV `Cues` sin track de subtitulo o `SeekHead` incompleto | fallback a escaneo acotado (max N MB/peticiones) y abortar con exito=false; nunca descargar archivo completo en low-end |
| Servidores sin `Accept-Ranges` o que devuelven 200 completo | detectar `Content-Range`/codigo 206; si 200 con tamano grande, abortar antes de acumular bytes |
| Fragmentacion MP4/HEVC remux | cubrir primero MP4 progresivo `moov`+`stco`; fragmented como fase 2 |
| Alineacion falsa (texto repetitivo, multi-idioma, canciones) | gate de confianza estricto (anclas unicas, mediana, dispersion) y fallback silencioso; jamas aplicar si confianza baja |
| Memoria/CPU Roku low-end | limitar a ~3000 cues/2 MB por pista, parseo incremental por rangos, sin regex costosas, ejecutar en Task y cachear resultado por `videoHash|url` |
| Idiomas distintos embebido/externo | intentar primero track mismo `lang`; si no hay, no autoalinear por texto (o alinear solo por distribucion si coincide, marcado como baja confianza y no aplicar) |
| Subtitulos ASS embebidos | parseo de bloques de dialogo es posible pero el render Roku ya los maneja; priorizar `S_TEXT/UTF8` y `tx3g` |

**Estimacion:** diseño + parsers puros (EBML/MKV y MP4 atomos) testeables en `brs-node` con fixtures binarios pequenos (~400-700 LOC + tests), alineador de cues (~200 LOC + tests), integracion Task/UI (~250 LOC) = 1.5-3 dias de iteracion con riesgo medio. **Recomendacion:** si, implementarlo en una iteracion siguiente como prototipo aislado primero (parsers + alineador puros en `tests/`, sin tocar reproductor), y solo despues cablear a `SubtitleTask`/`PlayerDataTask`. Para esta fase se entrega solo el diseño; el beneficio real solo aparece en releases con drift/fps distinto o cuando el usuario no quiere tocar ±100/500.

---

## 6. Verificacion local

### 6.1 CI completo (`unset NUVIO_CONFIG_FILE; npm ci --ignore-scripts && npm run ci`)

- `bsc` (`bsconfig.json`): **0 errores**.
- `bs1140`: **0** errores `BS1140`, 0 otros errores `bsc`.
- `bslint` (`lint:style`): **0 errores** (warnings preexistentes `BSLINT1005/1006`).
- Estaticos: locale 11 archivos/1339 claves, 0 colisiones XML (52 componentes/444 usos), grafo scripts OK, 0 `<Video>` XML, 0 `uiAct`, 0 `Flush()` fuera de `Store.brs`, fase 3B OK, empaquetado < 4 MiB con overlay dummy.
- Suites `brs-node --no-sg`: **16 suites, 1056 verificaciones**, 0 fallos (nueva `test_subtitle_sync.brs`: 43).

### 6.2 Paquete local para TV

Comando:
```bash
NUVIO_CONFIG_FILE=/home/sistver/.config/nuvio-roku/Config.brs npm run package:local
```
Resultado Fase 5B:
- Ruta: `/home/sistver/orca/workspaces/nuvio-roku/nuvio-roku-ds-subtitle-sync/dist/nuvio-roku.zip`
- Tamano: `1,329,971` bytes (`1.27 MiB`), 370 archivos.
- SHA-256: `4a9684b3939d7edc025e5cd4cc7c35e78a3fa21fb46cf57074148f73250c9537`.
- `components/Config.brs` en git intacto (478 bytes vacio); overlay inyectado solo en memoria al empaquetar (778 bytes en zip).

---

## 7. Checklist de prueba en TV (JVC SI32RF 720p, Roku OS 16.0.4)

Con telnet `:8085` abierto para capturar `sub select`/`sub loaded`/`subs list`/`sub delay`.

1. **Subtitulo externo con desfase fijo**: reproducir titulo con SRT de otro release; confirmar en log `sub select source=addon` -> `sub loaded cues=... delayMs=0`; abrir Subtitulos -> Sincronizacion; aplicar -0.5 s o -0.1 s; confirmar `sub delay ms=-500 prev=0` y que se adelanta; salir y reabrir el mismo titulo: `info.subDelayKey`/`delayMs` deben restaurar el offset en la misma URL.
2. **Cambio de subtitulo**: con offset != 0 cambiar a otro SRT externo del mismo video; confirmar `sub delay reset key-change ms=0` y que el nuevo subtitulo arranca en 0; volver a calibrar no debe aplicar el offset anterior.
3. **Reset explicito**: pulsar `Restablecer (0.0 s)`; confirmar `sub delay ms=0 prev=<n>` y que tras reabrir el titulo `delayMs=0`.
4. **Sincronizar linea**: oir una linea clara, abrir Sincronizar linea, elegir esa linea; confirmar `sub sync line capturedMs=... cueStartMs=... delayMs=...` y que la linea coincide; repetir para reajustar ±100 si hace falta.
5. **Desfase creciente (archivo/fps)**: reproducir 10 min y confirmar si el desfase crece; si crece, es archivo (no bug); anotar para AutoSync.
6. **Subtitulo embebido**: seleccionar pista Integrado del MKV/MP4; abrir Sincronizacion y verificar aviso `Integrado · Solo disponible para subtitulos externos (SRT/VTT) en Roku.` con solo botones Subtitulos/Cerrar (sin ±). Confirmar que el log de seleccion dice `source=embedded ... sync=no`.
7. **Cambio de fuente**: reproducir fuente A con subtitulo externo, cambiar a fuente B; confirmar nueva tarea (`subs reload extra=si`), que no queda pista nativa vieja forzada y que el subtitulo se re-adjunta (o llega `late=si` si tarda >0.6 s) sin desincronizar.
8. **Subtitulo que llega tarde**: usar red lenta o addon lento; confirmar `late=si` en `subs list` y que el subtitulo se dibuja en el tiempo actual al cargar (no desde 0) y que el video no se reinicia ni se cuelga.
9. **Sin regresiones**: TTFF, failover HEVC/4K, guardado de progreso, cierre/reapertura de player, y ausencia de errores `ReadAsciiFile`/crash en consola.
