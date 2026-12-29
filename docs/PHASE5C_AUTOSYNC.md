# Fase 5C: AutoSync de subtitulos externos (Roku)

- **Rama:** `JoshRob297/scorpionfish` (base `JoshRob297/nuvio-roku-integration` en `d4389009`).
- **Alcance:** AutoSync no-AI por actividad temporal contra pista de subtitulo embebida, adaptado a Roku low-end (JVC 32" 720p, 1.5 GB, OS 16). Todo el analisis corre en `AutoSyncTask`; nada de red ni parseo en Render Thread.
- **Sin TV fisica, sin push/PR, sin secretos.** No se implemento el render propio de subtitulos embebidos (5C-2).

---

## 1. Arquitectura

```
PlayerExtras (UI)
  |  Ex_SubSelect -> PlayerDataTask(mode=subs) -> SRT/VTT original en memoria
  |  Ex_OnSubsLoaded -> Ex_StartAutoSync(subUrl, cues)
  v
AutoSyncTask (Task, fuera del Render Thread)
  |  AsTmp_Open: Range 0..win-1 -> exige 206 + Content-Range (descubre total)
  |  Sub_Parse(src) (core puro)
  |    |-- Sub_Read() -> As_RangeRead() (roUrlTransfer + AsyncGetToFile temporal)
  |    |-- SubtitleContainer.brs: MKV/WebM + MP4/MOV -> cues {startMs,endMs,text}
  |  As_AutoSync(refCues, cues, {toleranceMs})
  |    |-- SubtitleAutoSync.brs: offset constante + afin (drift fps) + gate estricto
  |  As_RetimeCues(cues, offsetMs, scale) -> cues en segundos {s,e,t}
  v
Resultado -> Ex_OnAutoSync -> reemplaza m.cues si la pista sigue activa; panel muestra estado
```

Archivos nuevos:
- `components/core/SubtitleContainer.brs` — parsers puros de contenedores y validacion de rangos.
- `components/core/SubtitleAutoSync.brs` — motor puro y retiming.
- `components/tasks/AutoSyncTask.brs` / `.xml` — cliente HTTP Range y Task.
- `tests/test_subtitle_container.brs`, `tests/test_subtitle_autosync.brs` — suites `brs-node`.

Integracion:
- `components/views/PlayerExtras.brs` — lanza/cancela Task, aplica cues, estado discreto en panel.
- `components/Playback.brs` — `showPlayer.info` agrega `streamUrl`, `streamHeaders`, `autoSyncSubs`.
- `components/Store.brs` — default `autoSyncSubs: true`.
- `components/Settings.brs` — toggle en Subtitulos; `settings` lo persiste por perfil como el resto.
- `locale/*.json` (11) — 3 claves nuevas; `assets/i18n_partitions.json` — `AutoSyncTask` y clave de `PlayerScreen`.

---

## 2. Parsers de contenedor (`SubtitleContainer.brs`)

Todo el parser lee por una unica interfaz `Sub_Read(src, off, count)`:
- En tests: `src.mem = true` con bytes embebidos en el propio `.brs`.
- En runtime: `src.mem = false` y `As_RangeRead` de `AutoSyncTask`.

`Sub_CtxGet` agrega cache de ventanas de `src.win` bytes (64 KiB low, 128 KiB mid, 256 KiB high) con tope de 20 ventanas, y `Sub_Read` aplica los topes de peticiones/bytes del perfil antes de tocar red.

### 2.1 MKV/WebM
- EBML: `EBML` header, `Segment` (tamano conocido o desconocido), `SeekHead`, `Info` (`TimestampScale`), `Tracks` (`TrackEntry`: `TrackNumber`, `TrackType`, `CodecID`, `Language`/`LanguageIETF`, `Name`).
- Pistas texto aceptadas: `S_TEXT/UTF8`, `S_TEXT/ASS`, `S_TEXT/SSA`, `S_TEXT/WEBVTT`, `S_TEXT/USF`, `S_TEXT/TTML`.
- Rechazo bitmap: `S_HDMV/PGS`, `S_HDMV/TEXTST`, `S_VOBSUB`, `S_VOBSUB/ZLIB`, `S_DVBSUB`, `S_IMAGE/BMP` -> `bitmap_subtitle`.
- `Cues`: parsea `CuePoint`/`CueTrackPositions`; si indexa la pista de subtitulo arma la linea de tiempo directa desde `CueTime * TimestampScale` (no requiere leer clusters; barato). Duraciones estimadas con el siguiente cue acotadas `1..4000 ms` (ultimo cue `2000 ms`).
- Fallback acotado: si `Cues` solo indexa video (o no hay Cues), usa posiciones de cluster de `Cues` o escanea los primeros clusters, lee como maximo `maxClusters` (12 low / 16 mid / 20 high), `32 KiB` por cluster y parsea `Cluster.Timecode`, `SimpleBlock` y `BlockGroup` (`Block` + `BlockDuration`). Si las pistas de video van antes del bloque de subtitulo y el cluster es enorme, el rango truncado puede no incluir el bloque -> el parser devuelve `no_reference_cues` y se rechaza limpio.
- Texto barato: UTF8 plano; ASS reconoce `Dialogue: ...,start,end,...`; WebVTT reconoce `a --> b`. Si no hay timing embebido usa el tiempo del bloque.
- `SeekHead` se usa para localizar Tracks/Cues; si falta Cues se busca el ID en los ultimos 128 KiB (valida tamano y pertenencia al Segment).

### 2.2 MP4/MOV progresivo
- Recorre atomos top-level (`ftyp`/`mdat`/`moov`) saltando `mdat` por tamano; soporta `moov` al inicio o al final.
- `moov`: rechaza `mvex` o `moof` top-level como `fragmented_mp4`.
- `trak/mdia/hdlr`: acepta `sbtl`, `text`, `subt`. Lee `tkhd` (trackId), `mdhd` (timescale, idioma), `minf/stbl`.
- `stsd`: acepta `tx3g`, `wvtt`, `text`; otro codec -> `unsupported_codec`.
- `stts` construye `{startMs,endMs}` de muestras; `stsz/stsc/stco/co64` se leen para validar existencia/consistencia y numero de muestras. No se lee `mdat` en absoluto (texto de muestra vacio; el motor no usa texto).
- Limite de cues por parser: 3000.

### 2.3 Rechazos rapidos
- URL `.m3u8` -> `hls_unsupported`; `.mpd`/`.m4s` -> `dash_unsupported`; `.ts` -> `unsupported_stream` (antes de red).
- Sniff de cabecera: EBML `1A45DFA3` -> MKV; `ftyp`/`moov`/`mdat`... -> MP4; `#EXTM3U` -> HLS; XML/`<MPD` -> DASH; byte `0x47` -> MPEG-TS no soportado; resto `unrecognized_container`.
- HTTP: primera peticion `Range` exige `206` + `Content-Range` valido; `200` completo -> `no_range`; `403/401` -> `forbidden`; sin `Content-Range` -> `missing_content_range`; cuerpo incoherente -> `unexpected_body`; sin pista texto -> `no_text_track`; sin cues -> `no_reference_cues`.

---

## 3. Cliente HTTP Range (`AutoSyncTask.brs`)

- Peticiones con `roUrlTransfer.AsyncGetToFile(tmp:/autosync_<uuid>.bin)` (evita corrupcion UTF-8 de binarios en `GetString`), `Range: bytes=a-b`, timeout por perfil (8/10/12 s) con espera en tramos de 100 ms para atender `cancel`.
- **Sonda inicial endurecida** (`AsTmp_Open`): pide solo `probeBytes = min(win, 64 KiB)` (64 KiB en los tres perfiles) con timeout corto dedicado (`probeTimeoutMs`: 2500 ms low, 3000 ms mid/high). `AsTmp_WaitTransfer` monitorea el tamano del archivo tmp cada 100 ms via `roFileSystem.Stat`; si supera el cuerpo esperado de la peticion (`capBytes = endOff - start + 1`), llama `AsyncCancel`, borra el tmp y rechaza con `unexpected_body` (sin esperar al evento de fin). Al recibir el evento, si el codigo no es `206` se descarta el tmp **sin leerlo** (`200 -> no_range`, `403 -> forbidden`, etc.); si es `206`, se valida el tamano del tmp (`fsize > capBytes -> unexpected_body`) y el tamano leido antes de validar `Content-Range`.
- El parser acepta una ventana inicial parcial (`src.probeLen`): `Sub_CtxGet`/`Sub_CtxChunkAt` sirven la sonda de 64 KiB sin repetir peticion y luego piden bloques de `win` bytes desde el offset pendiente.
- Reutiliza headers del stream (`streamHeaders`, via `Stream_Heads(s, s.url)` en `Playback.showPlayer`: debrid/addon/Referer/Cookie/User-Agent).
- Rechaza `Range` si el usuario ya traia uno; agrega `Range` propio y UA por defecto si falta.
- Cachea el primer bloque (`firstBuf`) para no duplicar la peticion inicial; cachea el ultimo bloque pedido.
- Presupuestos (`Sub_BudgetFor`):
  - `low`: 16 peticiones, 1.5 MiB, ventana 64 KiB, sonda 64 KiB / 2500 ms, 12 clusters, timeout 8 s.
  - `mid`: 20 peticiones, 3 MiB, ventana 128 KiB, sonda 64 KiB / 3000 ms, 16 clusters, timeout 10 s.
  - `high`: 20 peticiones, 4 MiB, ventana 256 KiB, sonda 64 KiB / 3000 ms, 20 clusters, timeout 12 s.
- Presupuesto y cancelacion se verifican en `Sub_Read` (`budget_requests`, `budget_bytes`, `cancelled`).
- Cache de resultado: `As_CacheKey(baseVideoUrl, subUrl)` (hash djb2 de 31 bits, sin secretos, sin query del video para tolerar tokens) en `Store` (`St_Get`/`St_Set`, TTL 30 dias) con `{o: offsetMs, s: scale, t: now}`. Solo se guardan resultados aplicados.

---

## 4. Motor AutoSync (`SubtitleAutoSync.brs`)

Puerto del enfoque `NuvioTVSmart` (`subtitleAutoSyncEngine`):
- Normalizacion de referencia `{startMs,endMs}` y externos `{s,e,t}` a milisegundos ordenados; topes 3000 cues y 8 h de timeline (`timeline_too_long`).
- Bitmaps de actividad empaquetados en palabras de 32 bits (`roArray` de enteros) con tabla de popcount y prefijos por palabra (memoria acotada, sin `Uint32Array` grande). Bin coarse 500 ms y fine 100 ms.
- **Delay-only**: correlacion de actividad en offsets +-180 s (bins 500 ms), margen contra el mejor offset distinto (>=3 s), busqueda fina (100 ms) y validacion por 3 segmentos del video (2 para muestras <8 cues). Gate: `score >= 0.78`, margen >= 0.02 (estricto) y segmentos >= 0.68.
- **Afin (drift fps)**: candidatos de escala `[1, 25/23.976, 23.976/25, 25/24, 24/25, 24/23.976, 23.976/24]` + `spanRatio` si cae en `0.94..1.06`; correlacion coarse para cada escala, margen contra transformacion distinta (>=3 s en inicio/fin), busqueda fina y `startAgreement` para desempate.
- **Validacion de cobertura** (`As_ValidateCoverage`): empareja cada cue externo re-temporizado con el inicio de referencia mas cercano (+-1250 ms, costo de duracion); exige cobertura objetivo >=90%, cobertura de referencia >=25% (o >=45% si la referencia no es densa), costo medio <=1.1 (<=1.35 delay-only), >= min(20, N) cues emparejados, y >=2/3 segmentos >=72%.
- **Tolerancia** 0..500 ms (default 300, como Android): si `|offset| < tolerancia` y escala ~1 devuelve `ok:true, applied:false, reason:"within_tolerance", offsetMs:0`.
- Nunca aplica con duda: si falla el gate -> `{ok:false, applied:false, reason:"low_confidence"|"no_alignment"|...}`.
- Retiming `As_RetimeCues`: `t' = t * scale + offsetMs/1000`, clamp `>=0`, garantiza `e > s`, preserva texto. El delay manual del reproductor se suma encima porque `Ex_CueAt` resta `subDelayMs` al tiempo actual.
- `As_AutoSync` soporta `opts.cancel=true` (prueba de cancelacion) y `opts.toleranceMs`.
- Sin retimer por grupos (upstream `subtitleAutoSyncRetimer` incluye reescritura de ASS/SRT y limites por grupos): **diferido a 5C-2**; aqui basta reescribir cues en memoria (el render Roku usa cues ya parseadas).

---

## 5. Integracion en reproductor

- `Playback.showPlayer` agrega al `info`: `streamUrl`, `streamHeaders`, `autoSyncSubs`. `Loader_Begin` (sin stream aun) envia `streamUrl=""` y la UI no lanza AutoSync.
- `PlayerExtras`:
  - `Ex_SubSelect` sigue mostrando el SRT original via `PlayerDataTask` igual que antes; al cancelar/cambiar pista llama `Ex_StopAutoSync()`.
  - `Ex_OnSubsLoaded` (tras exitoso) llama `Ex_StartAutoSync(m.subUrl, cues)`; el Task corre en background sin retrasar playback ni la primera pintura.
  - `Ex_OnAutoSync` valida mismo nodo Task y misma URL activa (descarta resultados viejos), reemplaza `m.cues` solo si `applied`, reinicia `cueIndex`, refresca `Ex_Subs(settledPosition())` si el video sigue vivo y repinta el panel si esta abierto.
  - `Ex_Reset`, `Ex_SubOff` y `Ex_SubSelect` cancelan/descartan Task.
  - Panel de sincronizacion (`Ex_SubSyncPaint`): agrega `AutoSync ±X ms` (o `· x1.043` si hubo drift) o `AutoSync no disponible` a la nota base. El delay manual existente (±100/±500, sincronizar linea, restablecer) sigue operando y se suma.
  - Toggle `autoSyncSubs` en Ajustes > Subtitulos (default encendido porque el analisis es background; si el usuario lo apaga no se lanza Task). Default persistido en `St_PlayerDefaults` y por perfil.
- Logs (`Dbg_Log`): `sub autosync start ...`, `sub autosync apply offset=... scale=... ms=... req=... bytes=...`, `sub autosync ok ...`, `sub autosync cache hit ...`, `sub autosync hold reason=...`, `sub autosync reject reason=... ms=... req=... bytes=...`. No se loguean URLs completas (solo host de stream/sub).

---

## 6. Pruebas

Suites nuevas (fixtures binarios generados en BrightScript, sin red ni descargas):
- `tests/test_subtitle_container.brs` (87): MKV con Cues de subtitulo, MKV fallback a clusters (SimpleBlock + BlockGroup/BlockDuration + texto), rechazos PGS/VobSub/sin pista, MP4 `moov` inicio/final con `tx3g`/`wvtt`, rechazo fragmentado, HLS/DASH por extension/contenido, validacion 206/Content-Range/403/200/cuerpo incoherente, topes de presupuesto/cancelacion, defaults de perfil, sonda parcial (`probeLen` chico) en MKV y MP4, presupuestos de sonda/tiempos.
- `tests/test_subtitle_autosync.brs` (52): offset exacto (-3000 ms), tolerancia 0..500 y clamp, drift `23.976/25`, sin coincidencia, patron ambiguo/confianza baja, cues insuficientes/referencia corta, cancelacion, limite 8 h y 3000 cues, retiming (offset, clamp, escala, texto), clave de cache estable, popcount/mascaras/redondeo.
- `tests/test_subtitle_sync.brs` ampliada a 50: badge AutoSync aplicado/escala/no disponible/vacio + default Store.

Resultado final `npm run ci` (sin `NUVIO_CONFIG_FILE`):
- `bsc`: 0 errores.
- `bs1140`: 0 BS1140, 0 otros errores.
- `bslint`: 0 errores (solo warnings preexistentes; nuevos archivos sin warnings).
- Estaticos: locale 11 archivos/1345 claves; 53 componentes/444 usos XML, 0 colisiones; grafo scripts OK; fase 3A/3B OK; empaquetado **1,362,858 bytes (1.30 MiB)**, overlay dummy OK.
- `brs-node --no-sg`: **18 suites, 1,276 verificaciones**, 0 fallos.

---

## 7. Limites y riesgos asumidos

- **MKV sin Cues de subtitulo**: el fallback lee clusters acotados; en releases con clusters muy grandes (4K/HEVC) el bloque de subtitulo puede quedar fuera del rango leido y AutoSync se rechaza limpio (`no_reference_cues`) sin bloquear. Documentado para TV.
- **MKV Cues de subtitulo**: la linea de tiempo se deriva de `CueTime` (duracion estimada por siguiente cue, tope 4000 ms); si el release no cuea subtitulos o el `Cues` esta truncado (>256 KiB) la confianza puede caer y se rechaza.
- **MP4**: solo progresivo (`moov` + `stbl`); fragmentado (`moof/mvex`) se rechaza. No lee muestras de texto (el motor por actividad no lo necesita).
- **Servidores sin Range/206**: rechazo rapido `no_range`; la sonda inicial es de 64 KiB con timeout de 2500/3000 ms y tope de bytes monitorizado sobre el tmp (se aborta y borra en cuanto excede el cuerpo pedido). **Riesgo residual**: si `roFileSystem.Stat` no estuviera disponible o fallara durante la transferencia, solo queda el tope de tiempo de la sonda (2.5-3 s), por lo que un CDN muy rapido podria escribir temporalmente algunos MB extras en `tmp:/` antes de cancelar (nunca se leen en memoria ni se espera al video completo); si el primer byte tarda mas que el timeout corto, una fuente valida puede rechazarse con `timeout` (reintentar o desactivar AutoSync).
- **URLs con proxy local** (`127.0.0.1` de Pipe/HLSP) o extensiones HLS/DASH: el parser las rechaza por URL/contenido; solo aplica a fuentes HTTP directas seekables. Fuentes debrid con redireccion/headers pueden funcionar si el servidor final soporta Range con los headers pasados; no garantizado.
- **Rendimiento low-end**: la correlacion afin en peliculas de 2-3 h se ejecuta en Task; el motor tiene topes de 8 h/3000 cues, pero conviene validar tiempo real en TV (objetivo <10-15 s; si tarda mas, el SRT original ya se muestra y el resultado entra cuando termina o se cachea).
- **Cache**: clave por URL base del video + URL de subtitulo; si cambia la fuente pero el video es el mismo, no hay hit; TTL 30 dias. Escritura en `Store` desde Task (`St_Get`/`St_Set`).
- **Drift**: escala afin global; no retimer por grupos (5C-2). ASS/SSA externos siguen delegados a Roku (`Ex_UseCustom`), no pasan por aqui.
- **Subtitulos embebidos**: sin render propio (5C-2); se usan solo como referencia.

---

## 8. Pendiente de validacion en TV (JVC SI32RF 720p, Roku OS 16)

1. Reproducir MKV/MP4 con pista de subtitulo texto + SRT externo desfasado (~3 s); verificar `sub autosync start/ok/apply offset=-3000 scale=1 ...` y que al terminar el subtitulo salta a tiempo sin reiniciar video.
2. Confirmar que el SRT original aparece de inmediato (sin esperar AutoSync) y que el panel muestra `AutoSync -3000 ms`.
3. Probar cambio de pista/URL mientras corre AutoSync: sin crash, resultado viejo descartado.
4. Probar toggle `AutoSync de subtitulos externos` apagado en Ajustes: no aparecen logs `sub autosync start` y el panel no muestra badge.
5. Probar fuente HLS/DASH o MP4 con PGS: rechazo rapido con `sub autosync reject reason=...` en <~1 s y sin trabar UI.
6. Medir tiempo de CPU/memoria en pelicula de 2 h (low) y confirmar que no hay stutter; revisar `AutoSync` con drift conocido (23.976 vs 25) si hay release de prueba.
7. Revisar telnet `:8085`/Diagnostico: logs acotados, sin `ReadAsciiFile`/crash.
