# Fase 5C-2: render propio de subtitulos embebidos de texto en Roku

- **Rama:** `JoshRob297/seahare` (worktree Orca), base `JoshRob297/nuvio-roku-integration` en `2cb25ead` (Fases 5A/5B/5C/6A/6B integradas).
- **Alcance:** extraer cues de texto de pistas integradas MKV/WebM y MP4/MOV progresivo por HTTP Range, ejecutarlos en `AutoSyncTask` (`mode="embedded"`) y dibujarlos en la capa propia `subLayer` para que acepten delay ±100/±500 ms, Sincronizar linea, Restablecer y estilo de la app. Si la pista es bitmap, el contenedor no es soportado, no hay Range o se excede el presupuesto -> fallback automatico al subtitulo nativo de Roku.
- **Sin cambios fuera de alcance:** no se toca TV fisica, no se instala, sin push/PR, sin `<Video>` nuevos, `MainScene.xml` conserva 16 scripts, sin `Flush()` fuera de `Store.brs`, sin `uiAct`.

---

## 1. Arquitectura

```
PlayerExtras (UI)
  |  Ex_SubSelect(track interno)
  |    Ex_EmbeddedMeta(track) -> {kind: text|bitmap|unknown, index, number, lang}
  |    Ex_EmbeddedPolicy(meta, embeddedOwnRender, streamUrl)
  |      - off / bitmap / URL sin Range -> nativo (Ex_CaptionMode("On") + subtitleTrack)
  |      - texto o metadata desconocida -> Task mode="embedded"
  |    Mientras carga: se mantiene el subtitulo nativo de Roku visible.
  v
AutoSyncTask (Task, fuera del Render Thread)
  |  executeEmbedded(t0)
  |    - Emb_CacheKey(url base, trackNumber, trackIndex, lang) -> cache JSON "embedsub_cache"
  |    - AsTmp_Open (sonda 64 KiB, exige 206 + Content-Range)
  |    - Emb_Extract(src) (components/core/EmbeddedSubs.brs)
  |        MKV/WebM: SeekHead/Tracks/Cues/clusters -> texto UTF8/ASS/SSA/WebVTT
  |        MP4/MOV: moov/trak/stbl (stsd/stts/stsz/stsc/stco|co64) -> tx3g/wvtt
  |    - Cachea {cues, t, info:{codec,language,track,kind}} max 20 entradas / TTL 30 dias
  v
Ex_OnEmbedded
  |  ok -> m.cues/m.cueIndex, m.subUrl=track clave de delay, embMode="own",
  |        captionMode="Off" + subtitleTrack="none" (sin doble render), Ex_Subs()
  |  fail -> embMode="native", cues=[], captionMode="On" + subtitleTrack=track
```

Archivos nuevos:
- `components/core/EmbeddedSubs.brs` — parsers puros de extraccion de cues de texto, seleccion de pista, rechazos, presupuestos y helpers de cache.
- `tests/test_embedded_subs.brs` — fixtures binarios MKV/MP4 generados en BrightScript.
- `tests/test_embedded_state.brs` — politica/meta/estado puro de `PlayerExtras`.
- `docs/PHASE5C2_EMBEDDED_SUBS.md` y `docs/INTEGRACION_FASE5C2.md`.

Integracion:
- `components/tasks/AutoSyncTask.brs/.xml`: campos `trackNumber`, `trackIndex`; modo `"embedded"`; cache `embedsub_cache`.
- `components/views/PlayerExtras.brs`: deteccion de pista integrada, lanzamiento/cancelacion de Task, cambio a render propio, fallback nativo, insignia/nota en panel, restauracion de nativo.
- `components/views/PlayerScreen.brs`: `onUnmount` detiene tambien la Task embebida.
- `components/Playback.brs`: `info.embeddedOwnRender` (preferencia por perfil).
- `components/Store.brs`: default `embeddedOwnRender: false` (opt-in experimental; ajustado en integracion).
- `components/Settings.brs`: toggle en Ajustes > Subtitulos ("Subtitulos integrados con ajuste (experimental)", default `false`).
- `locale/*.json` (11) y `assets/i18n_partitions.json`: 4 claves nuevas (2 en `PlayerScreen`, 2 de ajustes en `MainScene` que no tiene particion propia).

---

## 2. Codecs y contenedores soportados

### 2.1 MKV / WebM (`Emb_ExtractMkv`)
- Lee `EBML`, `Segment`, `SeekHead`, `Info` (`TimestampScale`), `Tracks` (`TrackNumber`, `TrackType`, `CodecID`, `Language`/`LanguageIETF`) y `Cues` por rangos, igual que `SubtitleContainer.brs`.
- Pistas de texto aceptadas:
  - `S_TEXT/UTF8`: payload plano decodificado como UTF-8 real via `roByteArray.ToAsciiString()` (con strip de BOM a nivel de bytes y saltos de linea preservados); si el payload trae bloque SRT con `-->` se respetan sus tiempos.
  - `S_TEXT/ASS`/`S_TEXT/SSA`: soporta tanto el formato nativo de bloques Matroska (`ReadOrder,Layer,Style,Name,MarginL,MarginR,MarginV,Effect,Text`, 9 campos con tiempos del bloque/BlockDuration) como `Dialogue: layer,start,end,style,name,marginL,marginR,marginV,effect,text` (10 campos con tiempos `H:MM:SS.cc`); se eliminan `{...}`, `\N`/`\n` -> salto de linea, `\h` -> espacio.
  - `S_TEXT/WEBVTT`: bloque `a --> b` + lineas de texto; se limpian tags `<...>` y entidades basicas.
  - `S_TEXT/USF`/`S_TEXT/TTML` se rechazan como `unsupported_codec` (no se renderizan parcialmente).
- Timestamps: `Cues` de la pista (con `CueRelativePosition` RFC 9559 relativo al inicio de datos del Cluster y lectura cacheada por ventana `Emb_ReadCached`; sin `CueRelativePosition` se lee el cluster acotado; si `Cues` excede 256 KiB se rechaza como `too_large` para no aplicar cues parciales) o fallback acotado a clusters/bloques (`SimpleBlock`, `BlockGroup` + `BlockDuration`). Duracion: `BlockDuration` si existe; si no, siguiente cue con tope 4000 ms (ultimo 2000 ms).
- Rechazos: `S_HDMV/PGS`, `S_HDMV/TEXTST`, `S_VOBSUB`, `S_VOBSUB/ZLIB`, `S_DVBSUB`, `S_IMAGE/BMP` -> `bitmap`; sin pistas de subtitulo -> `no_text_track`.

### 2.2 MP4 / MOV progresivo (`Emb_ExtractMp4`)
- Recorre atomos top-level saltando `mdat` por tamano; soporta `moov` al inicio o al final. `moof` top-level o `mvex` en `moov` -> `fragmented_mp4`.
- Pista de subtitulo (`hdlr` = `sbtl`/`text`/`subt`): `tkhd` (trackId), `mdhd` (timescale/idioma), `stsd` (`tx3g`, `wvtt`; `pgs ` se clasifica bitmap; otro -> `unsupported_codec`).
- Tablas: `stts` (inicio/fin de cada muestra), `stsz` (tamanos fijos/variables), `stsc` + `stco`/`co64` (offsets de chunks). No se escanea `mdat` completo: solo se leen las muestras de esa pista, agrupadas en rangos contiguos/cercanos (gap max 4 KiB, span max `win` del perfil) para no hacer una peticion por muestra.
- Texto:
  - `tx3g`: muestra = 2 bytes big-endian de longitud + texto UTF-8; se ignoran estilos/box final.
  - `wvtt`: `vttc` -> `payl` (se limpian tags/entidades).
- Si hay mas de 3000 muestras, las muestras no caben en peticiones/bytes restantes, o el gap/span excede el presupuesto -> `too_large` (fallback nativo). Si una lectura queda corta -> `incomplete_cues`.

### 2.3 Rechazos rapidos
- URLs `.m3u8` -> `hls_unsupported`; `.mpd`/`.m4s` -> `dash_unsupported`; `.ts` -> `unsupported_stream`; `127.0.0.1`/`localhost` -> rechazo previo en UI (`unsupported_stream`/`no_range`); esquemas no HTTP (`file:`, `pkg:`, `cachefs:`) -> `no_range` (sin tocar red).
- HTTP: `AsTmp_Open` exige `206` + `Content-Range`; `200` completo -> `no_range`; `403/401` -> `forbidden`; cuerpo incoherente -> `unexpected_body`.
- Bitmaps -> `bitmap`; sin pista de texto -> `no_text_track`; contenedor roto -> `invalid_ebml`/`invalid_atom`/`moov_not_found`; sin cues utiles -> `no_cues`.

---

## 3. Presupuestos y cache

`Emb_BudgetFor(perfil)` reutiliza `Sub_BudgetFor` y agrega topes de extraccion:
- `low`: 16 peticiones, 1.5 MiB, ventana 64 KiB, 12 clusters, hasta 3000 cues.
- `mid`: 20 peticiones, 3 MiB, ventana 128 KiB, 16 clusters, hasta 3000 cues.
- `high`: 20 peticiones, 4 MiB, ventana 256 KiB, 20 clusters, hasta 3000 cues.
- `Sub_Read` sigue siendo la unica puerta de red y aplica `maxReq`/`maxBytes`/cancelacion (`budget_requests`, `budget_bytes`, `cancelled`).
- En MP4 el prechequeo suma las peticiones y bytes de todos los grupos de muestras contra el presupuesto restante antes de leer; si no alcanza -> `too_large` sin descargar de mas.

Cache de extraccion:
- Archivo JSON `embedsub_cache` via `St_ReadFile`/`St_WriteFile` (fuera de `roRegistrySection`, sin `Flush()`).
- Clave `Emb_CacheKey(urlBaseVideo, trackNumber, trackIndex, lang)`: hash djb2/hex de la URL base (sin query/tokens) y de la firma de pista; no se guardan URLs completas ni tokens.
- Entrada `{ cues, t, info: {codec, language, track, kind} }`; TTL 30 dias (`2592000 s`); max 20 videos/entradas; eviccion de la mas antigua; se rechaza si cues vacio o >3000.
- El acierto se resuelve dentro de la Task y devuelve `source="cache"`; la UI aplica los cues al recibir el resultado.

---

## 4. Integracion en reproductor

### 4.1 Deteccion de pista integrada
- `Ex_EmbeddedMeta(track)`: busca la pista interna en `m.video.availableSubtitleTracks` (excluyendo URLs de subtitulos externos de `m.top.extraSubs`), calcula `index` (orden entre pistas integradas), `lang`, `number` (si Roku expone `Track` numerico) y clasifica `kind` por marcadores de metadata (`Description`/`Name`/`TrackName`/`Format`/`Codec`): bitmap (`PGS`, `VobSub`, `HDMV`, `DVB`, `bitmap`, imagen) / texto (`SRT`, `ASS`, `VTT`, `UTF8`, `tx3g`, `wvtt`, texto) / `unknown`.
- `Ex_EmbeddedPolicy(meta, ownRenderOn, streamUrl)`:
  - preferencia apagada -> `native` (`disabled`);
  - pista ausente o bitmap -> `native` (`unknown_track`/`bitmap_meta`);
  - URL sin Range/HLS/DASH/local -> `native` (`hls_unsupported`/`dash_unsupported`/`unsupported_stream`/`no_range`);
  - texto conocido -> `extract` (`text_meta`);
  - metadata desconocida -> `extract` (`probe_meta`): **Roku no siempre expone el codec de la pista integrada**; la Task lee primero `Tracks`/`stsd` del contenedor y si la pista es bitmap o no hay pista de texto devuelve `bitmap`/`no_text_track` antes de leer cues. Por eso nunca se lanza extraccion para una pista que la metadata identifique como PGS/VobSub.
- Pistas externas `.ass/.ssa` (URL http) siguen el camino nativo de siempre; no se intenta extraerlas del contenedor.

### 4.2 Flujo de seleccion y cambio de modo
- Mientras la Task corre: se muestra el subtitulo nativo (`globalCaptionMode="On"`, `subtitleTrack=track`), `m.cues=[]`, `subLayer` oculto.
- Exito: `m.cues` / `m.cueIndex` se llenan; `m.subUrl=track` (clave de delay `Sub_UrlKey(track)`); `m.embMode="own"`; se apaga el nativo (`globalCaptionMode="Off"` y `subtitleTrack="none"`); `Ex_NativeCaptionApply` queda bloqueado mientras `embMode="own"` para evitar que `onState("playing")` reencienda Roku; `Ex_Subs(settledPosition())` posiciona en el tiempo actual; `Ex_SubFineTick(true)` baja `notificationInterval` a 0.1 s.
- Fallo: `embMode="native"`, `embReason=reason`, `m.cues=[]`, `m.subUrl=""`, se restaura `globalCaptionMode="On"` + `subtitleTrack=track` + `Ex_NativeCaptionApply()`. Log `emb sub fallback reason=...`.
- Cancelacion/descarte: `Ex_StopEmbedded()` hace `unobserveField("result")`, `cancel=true`, `control="STOP"` y limpia `embForTrack`/`embForStream`; se llama en `Ex_Reset`, `Ex_SubOff`, `Ex_SubSelect`, `onUnmount`; `Ex_OnEmbedded` valida nodo Task, `embForTrack`, `embMode="loading"` y URL actual antes de aplicar.
- Salida del modo propio: `Ex_LeaveEmbeddedOwn(true)` limpia cues/capa y restaura nativo si la pista sigue seleccionada; `Ex_SetEmbeddedOwnRender(false)` sale en caliente de `own`/`loading` y vuelve a nativo. (El toggle de Ajustes se persiste por perfil; el reproductor lo lee en `info.embeddedOwnRender`.)
- El panel de sincronizacion ofrece ±100/±500, Sincronizar linea y Restablecer porque `Ex_SubActive()` devuelve `m.subUrl` y `m.cues` ya esta cargado. La nota muestra `Integrado (ajustable)` en modo propio o `Integrado (nativo)` en fallback/nativo; el badge de la fila de Subtitulos muestra `Integrado (ajustable) · <delay>` o `Integrado (nativo)`.
- Estilo: los cues propios usan `subStyle`/`Ex_StyleSubs` (tamano/color/fondo/borde/negrita/altura); al pasar al modo propio el subtitulo integrado deja el estilo nativo de Roku y toma el estilo de la app (documentado tambien en Ajustes > Estilo).
- Delay manual: se guarda con `{type:"subDelay", videoId, delayMs, subKey}` igual que externos; `Ex_DelayForTrack` reinicia a 0 si cambia la pista; Restablecer borra la entrada en `Store`.

### 4.3 Logs acotados (`Dbg_Log`)
- `emb sub start host=<host> profile=<p> track=<n> idx=<i> lang=<l>` (Task) y `emb sub start track=<clave> kind=<...> idx=<i> lang=<l>` (UI).
- `emb sub loaded cues=<n> ms=<ms> req=<n> bytes=<n> codec=<codec> source=network|cache`.
- `emb sub fallback reason=<reason> ms=<ms>` / `emb sub fallback track=<clave> reason=<reason> ms=<ms>`.
- `emb sub apply track=<clave> cues=<n> delayMs=<ms> posMs=<ms>`.
- `emb sub restore native track=<clave>`.
Sin URLs completas ni tokens (solo host/claves internas).

---

## 5. Riesgos y limites conocidos

- **Cobertura parcial/budget en MKV real**: un MKV de 2 h con cientos/miles de cues repartidos en clusters exige una peticion chica por cue (o leer clusters grandes). Con el presupuesto estricto (`low` 16 peticiones / 1.5 MiB) el parser devuelve `budget_requests`/`budget_bytes`/`too_large` y la UI cae a nativo. La funcion esta pensada para clips/archivos con conjuntos de cues acotados o cache; no garantiza render propio en peliculas largas con presupuesto low. No se renderiza parcialmente a proposito: si falta un bloque/cue o un cluster queda truncado se rechaza (`incomplete_cues`/`too_large`) para no ocultar lineas.
- **MKV sin `Cues` de subtitulo**: fallback a `Cues` de video o escaneo de clusters; si hay mas clusters que `maxClusters` o el cluster supera la lectura (`64 KiB`) se rechaza (`too_large`). En releases con clusters 4K/HEVC grandes suele caer a nativo.
- **MP4**: solo progresivo (`moov` + `stbl`); fragmentado (`moof`/`mvex`) se rechaza. `text` QuickTime antiguo no se soporta. Muestras muy separadas (intercaladas con video) generan varios grupos; si superan peticiones/bytes -> `too_large`. `moov` muy grande puede consumir presupuesto en tablas -> fallback.
- **Deteccion de pista**: la metadata de Roku puede no incluir codec; en ese caso se lanza una Task que valida `Tracks`/`stsd` antes de leer texto y rechaza bitmap. Si el orden de `availableSubtitleTracks` no coincide con el orden de pistas de subtitulo del contenedor, `trackIndex` puede apuntar a otra pista; se mitiga con `Track` numerico y `prefLang`, y cualquier bitmap se rechaza.
- **Cache**: la UI no lee el archivo de cache en Render Thread; el acierto se aplica cuando responde la Task (normalmente inmediato). Clave por URL base (sin query) + firma de pista/idioma; si cambia el release en la misma URL base o la metadata de idioma, puede no haber hit o reutilizar cues del mismo track. TTL 30 dias.
- **AutoSync sobre embebidos propios**: diferido. Como los cues propios ya viven en `m.cues`, el delay manual, Restablecer y Sincronizar linea funcionan; AutoSync externo contra la pista integrada sigue igual (usa `Sub_Parse`, no `Emb_Extract`). Correr AutoSync contra la misma pista propia daria offset 0; no se lanza.
- **Rendimiento low-end**: todo parseo/red en `AutoSyncTask`; el parser limita a 3000 cues y 20 ventanas de cache; los loops de finalizacion son O(n) sobre cues acotados. En MP4 el ordenamiento de muestras usa merge sort acotado.
- **Estilo**: al activar render propio se pierde el estilo nativo de accesibilidad de Roku para esa pista y se aplica `subStyle` de la app; si el usuario prefiere el estilo de Roku puede apagar el toggle.
- **`subtitleTrack="none"`**: se usa para apagar el render nativo sin depender de que Roku acepte cadena vacia; al volver a nativo se restaura el `TrackName` original.

---

## 6. Checklist de prueba en TV (JVC SI32RF 720p, Roku OS 16.0.4)

Con telnet `:8085` abierto para ver `emb sub ...` / `sub ...`. **Nota:** el toggle `Subtitulos integrados con ajuste (experimental)` viene **apagado por defecto (`false`)** tras integracion; activarlo primero en Ajustes > Subtitulos para los pasos 1–8 y 10 (y validar apagado en el paso 9):

1. **MKV con pista SRT/UTF8 corta** (clip o archivo con cues acotados): seleccionar pista integrada; verificar `emb sub start ...` -> `emb sub loaded cues=... source=network` -> `emb sub apply ...`; el subtitulo pasa a `subLayer` y el nativo desaparece (sin doble render).
2. **Ajuste manual**: con la pista integrada en modo propio abrir Subtitulos > Sincronizacion; confirmar nota `Integrado (ajustable)` y botones ±0.1/±0.5/Sincronizar linea/Restablecer; aplicar -0.5 s y +0.1 s, confirmar `sub delay ms=...` y que responde; salir y reabrir el mismo titulo y confirmar que se restaura el offset de la pista.
3. **Sincronizar linea** sobre pista integrada propia: elegir una linea; confirmar `sub sync line capturedMs=... cueStartMs=... delayMs=...` y que la linea coincide.
4. **Fallback bitmap (PGS/VobSub)**: seleccionar pista PGS; confirmar que no aparece `emb sub loaded`, que se muestra `Integrado (nativo)` y el subtitulo nativo funciona; log `emb sub fallback reason=bitmap...`.
5. **Fallback sin Range/HLS**: reproducir fuente HLS/DASH o URL local; seleccionar pista integrada; confirmar rechazo inmediato (`hls_unsupported`/`no_range`/`unsupported_stream`) sin trabar UI.
6. **Fallback por presupuesto**: pelicula MKV/MP4 larga con muchas muestras; confirmar `emb sub fallback reason=budget_requests|budget_bytes|too_large` y que el subtitulo nativo sigue visible.
7. **Cache**: reproducir dos veces el mismo clip/pista compatible; en la segunda confirmar `emb sub loaded ... source=cache` y que el cambio a `subLayer` es rapido; confirmar que `embedsub_cache` no crece sin limite (20 entradas).
8. **Cancelacion/cambio**: seleccionar pista integrada y antes de que termine cambiar a subtitulo externo, apagar subtitulos, cambiar de fuente o salir; confirmar que no hay crash ni subtitulo viejo aplicado.
9. **Timeout/toggle**: apagar `Subtitulos integrados con ajuste (experimental)` en Ajustes > Subtitulos; confirmar que las pistas integradas quedan siempre nativas (`Integrado (nativo)`), sin logs `emb sub start`.
10. **Estilo**: con pista integrada propia cambiar tamano/color/fondo/altura en Estilo de subtitulos y confirmar que los cues propios cambian; volver a nativo y confirmar que Roku vuelve a su estilo.
11. **Regresiones**: subtitulos externos SRT/VTT y AutoSync externo, TTFF, failover, progreso, cierre/reapertura; sin `ReadAsciiFile`/crash en consola.

---

## 7. Validacion local (CI)

Comando: `unset NUVIO_CONFIG_FILE; npm run ci`

- `bsc`: 0 errores.
- `bs1140`: 0 `BS1140`, 0 otros errores.
- `bslint`: 0 errores (solo warnings preexistentes; archivos nuevos sin warnings).
- Estaticos: locale 11 archivos, 1394 claves consistentes; XML 54 componentes, 445 usos, 0 colisiones; grafo de scripts OK; 0 `<Video>` XML, 0 `uiAct`, 0 `Flush()` fuera de `Store.brs`; `MainScene.xml` 16 scripts; empaquetado CI **1,409,186 bytes (1.34 MiB)**, 378 archivos, overlay OK.
- Suites `brs-node --no-sg`: **23 suites, 1678 verificaciones**, 0 fallos:
  - `test_embedded_subs.brs`: 101.
  - `test_embedded_state.brs`: 54.
  - suites previas sin regresiones.
