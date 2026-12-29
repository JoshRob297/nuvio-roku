# Integracion Fase 5C-2: subtitulos embebidos con render propio

Fecha: 2026-12-29
Rama fuente: `JoshRob297/feat-embedded-subs` (`e49ddcd5`, `a1fd9c40`, `10d582c8`)
Rama destino: `JoshRob297/nuvio-roku-integration` (base `2cb25ead`, Fases 5A/5B/5C/6A/6B integradas)
Merge commit: `c14e942c` (`git merge --no-ff 10d582c8`, 0 conflictos)
Documento tecnico: `docs/PHASE5C2_EMBEDDED_SUBS.md`

---

## 1. Resumen de entrega

- **Parser puro** (`components/core/EmbeddedSubs.brs`):
  - MKV/WebM: `S_TEXT/UTF8`, `S_TEXT/ASS`/`SSA`, `S_TEXT/WEBVTT`; `Cues` con `CueRelativePosition` o lectura de cluster; fallback `SimpleBlock`/`BlockGroup`/`BlockDuration`; limpieza ASS (`{...}`, `\N`/`\n`, `\h`), UTF-8 crudo y multilinea; topes 3000 cues; rechazos `bitmap`, `no_text_track`, `unsupported_codec`, `too_large`, `incomplete_cues`, `no_cues`.
  - MP4/MOV progresivo: `tx3g` (largo BE 2 bytes + texto UTF-8) y `wvtt` (`vttc`/`payl`); `stsd/stts/stsz/stsc/stco/co64`; muestras agrupadas por ventana (gap 4 KiB, span `win`) sin escanear `mdat`; rechazo `fragmented_mp4` (moof/mvex), `unsupported_codec`, `bitmap`, `too_large`.
  - Rechazos antes de red para HLS/DASH/TS/localhost/`file:`/`pkg:`; validacion `206`+`Content-Range` en `AsTmp_Open`.
  - Helpers puros de cache: `Emb_CacheKey`, `Emb_CacheEntryValid`, `Emb_CacheGetFromMap`.
- **Task** (`AutoSyncTask.brs/.xml`, `mode="embedded"`): campos nuevos `trackNumber`, `trackIndex`; cache JSON `embedsub_cache` en `St_ReadFile/St_WriteFile` con TTL 30 dias, max 20 entradas y max 3000 cues; presupuestos por `DeviceProfile`/`Sub_BudgetFor` via `Emb_BudgetFor`; cancelacion por `cancel` + `control="STOP"`; logs `emb sub start/loaded/fallback`.
- **UI** (`PlayerExtras.brs`): `Ex_EmbeddedMeta`, `Ex_EmbeddedPolicy`, `Ex_StopEmbedded`, `Ex_LeaveEmbeddedOwn`, `Ex_SetEmbeddedOwnRender`, `Ex_OnEmbedded`; seleccion de pista integrada con nativo mientras carga; cambio a cues propios en `m.cues`/`subLayer`; apagado de `globalCaptionMode`/`subtitleTrack` en modo propio para evitar doble render; restauracion nativa al fallar/desactivar; panel con `Integrado (ajustable)` / `Integrado (nativo)` y todos los botones de sincronizacion; delay manual persistido por video + pista via `subKey`.
- **Ajustes**: toggle `embeddedOwnRender` (default **`false`**, opt-in experimental tras revision de integracion) en Ajustes > Subtitulos; `Store.St_PlayerDefaults` y `Set_Toggles` actualizados; `Playback.showPlayer.info.embeddedOwnRender`.
- **Pruebas**: `tests/test_embedded_subs.brs` (101) y `tests/test_embedded_state.brs` (54), registradas en `tests/run.js`.

---

## 1.1 Hardening y decisiones de integracion (`fix(integration)`)

Durante la revision de integracion se aplicaron correcciones acotadas sin redisenar el parser:

1. **Decodificacion UTF-8 real en `Emb_DecodeText`** (`components/core/EmbeddedSubs.brs`): la implementacion original concatenaba `Chr(v)` byte a byte, produciendo mojibake en caracteres no-ASCII (`ñ` -> `Ã±`, acentos, `¿`/`¡`) porque `Chr()` recibe codepoints Unicode en Roku/brs-node; se reemplazo por `roByteArray.ToAsciiString()` con strip de BOM UTF-8 a nivel de bytes y normalizacion CR/CRLF.
2. **Formato nativo Matroska `S_TEXT/ASS` / `S_TEXT/SSA` en `Emb_ParseAssPayload`** (`components/core/EmbeddedSubs.brs`): los bloques Matroska reales (mkvmerge/ffmpeg) llevan `ReadOrder,Layer,Style,Name,MarginL,MarginR,MarginV,Effect,Text` (9 campos sin `Dialogue:`), no `Dialogue: ...`; antes se descartaban todos con `no_cues`. Ahora se soportan ambos formatos.
3. **MKV `CueRelativePosition` RFC 9559 + cache de ventana + guarda de `Cues` truncado** (`components/core/EmbeddedSubs.brs`):
   - `CueRelativePosition` es relativo al inicio de datos del Cluster (`segData + clusterPos + clusterHdrLen + relPos`), no al encabezado del Cluster; se resuelve y cachea `clusterHdrLen` por Cluster.
   - Las lecturas de cues por `CueRelativePosition` usan `Emb_ReadCached` (con recorte a EOF) en lugar de `Sub_Read` directo, reutilizando la ventana de 64 KiB para multiples cues del mismo Cluster.
   - Si el elemento `Cues` supera 256 KiB se marca `cuesTruncated = true` y se rechaza como `too_large`, evitando renderizar cues parciales de la primera mitad del video.
4. **Panel de sincronizacion y reseleccion en `PlayerExtras.brs`**:
   - `Ex_OnEmbedded` y `Ex_SetEmbeddedOwnRender` ahora llaman `Ex_SubSyncOpen()` (en lugar de solo `Ex_SubSyncPaint()`) cuando `m.subBarOn` esta abierto, reconstruyendo botones y nota si la extraccion termina o el toggle cambia con el panel visible.
   - `Ex_SubSelect` evita reiniciar y parpadear a nativo si se vuelve a seleccionar la misma pista integrada ya activa en `own` o `loading`.
5. **Default del toggle `embeddedOwnRender` ajustado a `false` (opt-in experimental)** (`Store.brs`, `Playback.brs`, `Settings.brs`, `PlayerExtras.brs`): en peliculas MKV/MP4 largas con presupuesto `low` (16 req / 1.5 MiB) la mayoria caen a nativo por `budget_*`/`too_large`; dejarlo apagado por defecto evita sondas Range fallidas en cada arranque de pelicula larga en Roku low-end y conserva el estilo nativo documentado hasta que el usuario active el toggle experimental en Ajustes > Subtitulos.

---

## 2. Revision de riesgos

| Riesgo | Mitigacion en 5C-2 |
|---|---|
| Render Thread bloqueado | Parseo/red/cache solo en `AutoSyncTask`; UI solo lanza/recibe nodo Task; `Ex_StopEmbedded` cancela al cambiar pista/fuente/salir |
| Doble render nativo + `subLayer` | Mientras carga se deja nativo; al aplicar cues propios se pone `globalCaptionMode="Off"` + `subtitleTrack="none"` antes de dibujar; `Ex_NativeCaptionApply` bloqueado si `embMode="own"` |
| Pista bitmap (PGS/VobSub) | Metadata con marcadores bitmap nunca lanza Task (`bitmap_meta`); si la metadata no trae codec, la Task clasifica `Tracks`/`stsd` y devuelve `bitmap`/`no_text_track` antes de leer cues |
| Descarga completa / servidor sin Range | Sonda inicial 64 KiB con timeout corto y `AsTmp_Open` de 5C; `200` -> `no_range`; presupuesto de peticiones/bytes en `Sub_Read` y prechequeo MP4 |
| Descargar `mdat` completo | MP4 solo lee muestras de la pista en rangos agrupados; si grupos/bytes exceden presupuesto -> `too_large`; MKV solo clusters/Cues acotados |
| Render parcial que oculte lineas | Rechazo `incomplete_cues`/`too_large` si falta algun bloque/cluster o se trunca una lectura; nunca se aplica una lista parcial |
| Resultado viejo tras cambio de pista/fuente/salida | Identidad de nodo Task + `embForTrack`/`embForStream`/`embMode`; `unobserveField` y STOP en `Ex_StopEmbedded` (incluido `onUnmount`) |
| Offset manual y Restablecer | Cues propios en `m.cues`; `Ex_SubActive()` devuelve la pista integrada; `subKey=Sub_UrlKey(track)`; `Ex_DelayForTrack` reinicia al cambiar pista; Restablecer borra entrada |
| Cache envenenada/tokens | Clave hash de URL base (sin query) + firma de pista/idioma; sin URLs completas ni tokens en logs; TTL 30 dias, 20 entradas, max 3000 cues |
| Fuga de scripts/XML | Sin `<Video>` nuevos; `MainScene.xml` sin cambios (16 scripts); `AutoSyncTask.xml` solo agrega `EmbeddedSubs.brs` y campos |
| i18n | 4 claves en los 11 locales; 2 en particion `PlayerScreen` (avisos) y las de ajustes en `MainScene` (sin particion, no exigida por el validador) |

---

## 3. Validacion ejecutada

### 3.1 CI completo

Comando: `unset NUVIO_CONFIG_FILE; npm run ci`

- `bsc --project bsconfig.json`: **0 errores**.
- `npm run bs1140`: **0** `BS1140`, **0** otros errores.
- `bslint`: **0 errores**; archivos nuevos/modificados sin warnings nuevos.
- Estaticos:
  - `locale`: 11 archivos, 1,394 claves consistentes con `en.json`.
  - XML: 54 componentes, 445 usos, 0 colisiones.
  - Grafo de scripts: OK (`UtilApp`/`I18n`/`UtilPure`, 54 XML, sin BS1140 ignorado).
  - Fase 3A: 0 `<Video>` en XML, 0 `uiAct`, 0 `Flush()` fuera de `Store.brs`.
  - Fase 3B: `MainScene.xml` 16 scripts (<=16), 0 `storeFiles`/`storeIndexReady`, particiones i18n completas.
  - Empaquetado CI (repo `components/Config.brs` sin secretos, 478 bytes): **1,409,186 bytes (1.34 MiB)**, 378 archivos, limite 4 MiB; `components/Config.brs` en git intacto.
- Suites `brs-node --no-sg`: **23 suites, 1,678 verificaciones**, 0 fallos:
  - `test_embedded_subs.brs`: 101.
  - `test_embedded_state.brs`: 54.
  - resto de suites previas sin regresiones.

### 3.2 Paquete local TV (SIN instalar)

Comando: `NUVIO_CONFIG_FILE=/home/sistver/.config/nuvio-roku/Config.brs npm run package:local`

- Ruta: `/home/sistver/orca/workspaces/nuvio-roku/nuvio-roku-neon-lead/dist/nuvio-roku.zip`
- Archivos: 378 | Config overlay: activo (`components/Config.brs` sustituido, 778 bytes; git intacto)
- Tamano: **1,409,405 bytes** (1.34 MiB)
- SHA256: `8328daaf21033fea9743466b08691fad75865eea5a563cef64e1bd93b85ab0f7`

---

## 4. Archivos modificados / nuevos

Nuevos:
- `components/core/EmbeddedSubs.brs`
- `tests/test_embedded_subs.brs`
- `tests/test_embedded_state.brs`
- `docs/PHASE5C2_EMBEDDED_SUBS.md`
- `docs/INTEGRACION_FASE5C2.md`

Modificados:
- `components/tasks/AutoSyncTask.brs`
- `components/tasks/AutoSyncTask.xml`
- `components/views/PlayerExtras.brs`
- `components/views/PlayerScreen.brs`
- `components/Playback.brs`
- `components/Store.brs`
- `components/Settings.brs`
- `locale/*.json` (11)
- `assets/i18n_partitions.json`
- `tests/run.js`

---

## 5. Pendientes

- **TV fisica**: validar el checklist de `docs/PHASE5C2_EMBEDDED_SUBS.md` (seccion 6) en JVC 32" (720p/1.5 GB/OS 16), **activando primero** el toggle `Subtitulos integrados con ajuste (experimental)` en Ajustes > Subtitulos (default `false`): clip MKV/MP4 con cues acotados, UTF-8/acentos, MKV ASS nativo, ajuste ±100/±500, Sincronizar linea, Restablecer, fallback PGS/HLS/presupuesto, cache hit, cancelacion al cambiar pista, toggle apagado y estilo.
- **Cobertura de peliculas largas**: con el presupuesto estricto actual (16 req/1.5 MiB low) la mayoria de MKV/MP4 largos caeran a nativo por `budget_*`/`too_large`; si se quiere cobertura completa en TV habria que evaluar en otra fase un presupuesto de extraccion mayor o extraccion por bloques solo de la ventana temporal necesaria, manteniendo siempre el fallback nativo.
- **AutoSync sobre pista embebida propia**: diferido (opcional en la fase); el delay manual, Sincronizar linea y Restablecer ya funcionan sobre los cues propios, y AutoSync de externos contra integrado sigue operativo.
- **MP4 fragmentado** (`moof`) y **MKV sin Cues** en clusters enormes siguen siendo rechazo limpio (`fragmented_mp4`/`too_large`), no cobertura completa.
