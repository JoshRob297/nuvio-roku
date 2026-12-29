# Integracion Fase 5C (`deepseek-autosync`) sobre Fase 5A/5B

Fecha: 2026-12-29
Rama: `JoshRob297/scorpionfish`
Base: `JoshRob297/nuvio-roku-integration` en `d4389009`
Documento tecnico: `docs/PHASE5C_AUTOSYNC.md`

---

## 1. Resumen de entrega

- **Parsers puros** (`components/core/SubtitleContainer.brs`): MKV/WebM (EBML, SeekHead, Tracks, Cues, Cluster, SimpleBlock, BlockGroup/BlockDuration) y MP4/MOV progresivo (`moov`, `trak/mdia/hdlr`, `stsd`, `stts`, `stsz`, `stsc`, `stco/co64`) con rechazo rapido de HLS/DASH, bitmap (PGS/VobSub), fragmentado y servidores sin `206`/`Content-Range`.
- **Motor AutoSync puro** (`components/core/SubtitleAutoSync.brs`): correlacion de actividad temporal (no usa texto ni idioma), delay-only + afin por drift fps, gate estricto de score/margen/cobertura/segmentos, tolerancia 0..500 ms (default 300), retiming en memoria `t' = t*scale + offset`, topes 3000 cues / 8 h, cancelacion.
- **Cliente HTTP Range + Task** (`components/tasks/AutoSyncTask.brs/.xml`): `Range: bytes=a-b`, validacion `206` + `Content-Range`, timeout/cancel, presupuestos por `DeviceProfile` via `Perf_Profile()`/`Sub_BudgetFor`, headers del stream reutilizados, cache por `hash(videoURL base)|subURL` en `Store`. Sonda inicial endurecida: 64 KiB con timeout corto (2500 ms low / 3000 ms mid-high), monitoreo de tamano del tmp via `roFileSystem.Stat` con `AsyncCancel` al exceder el cuerpo pedido y descarte del tmp sin leerlo si el codigo no es `206`.
- **Integracion reproductor**: `Playback.showPlayer.info` expone `streamUrl/streamHeaders/autoSyncSubs`; `PlayerExtras` lanza Task tras cargar el SRT original, cancela/descarta en cambios de pista/reset y muestra `AutoSync ±X ms` / `AutoSync no disponible` en el panel de sincronizacion; toggle en Ajustes y default en `Store`.
- **Pruebas**: `tests/test_subtitle_container.brs` (87), `tests/test_subtitle_autosync.brs` (52), ampliacion de `tests/test_subtitle_sync.brs` (50).

---

## 2. Revision de riesgos

| Riesgo | Mitigacion en 5C-1 |
|---|---|
| Bloqueo UI/red en Render Thread | Todo en `AutoSyncTask`; UI solo lanza/recibe nodo Task; timeout y cancel por campo `cancel` + `control="STOP"` |
| Descarga completa por servidor sin Range | Sonda inicial 64 KiB con timeout 2500/3000 ms, monitoreo de bytes del tmp con `AsyncCancel`, descarte sin `ReadFile` si no es `206`; `200` -> `no_range`; topes de bytes/peticiones en `Sub_Read` |
| MKV sin Cues de subtitulo | Fallback acotado por clusters/bloques (12-20 clusters, 32 KiB/cluster); si no alcanza -> `no_reference_cues` sin bloquear |
| Subtitulo equivocado/periodico | Gate estricto upstream (score/margen/cobertura/costo/segmentos) + prueba de patron ambiguo en suite |
| Resultado viejo tras cambio de pista/salida | `Ex_StopAutoSync` + comparacion por nodo Task y URL activa en `Ex_OnAutoSync` |
| Offset manual vs AutoSync | AutoSync reescribe cues; el delay manual sigue aplicandose encima en `Ex_CueAt`; `Restablecer` solo limpia delay manual |
| Cache envenenada o URLs con tokens | Clave usa URL base del video sin query + URL de sub; TTL 30 dias; solo se cachean resultados aplicados |
| Spawn de scripts en MainScene | No se agrego ningun script a `MainScene.xml` (sigue 16); `AutoSyncTask.xml` incluye I18n/Store y su particion en `i18n_partitions.json` |
| i18n | 3 claves nuevas en los 11 locales; clave usada por `PlayerExtras` agregada a la particion `PlayerScreen` |

---

## 3. Validacion ejecutada (post-integracion)

Comando CI: `unset NUVIO_CONFIG_FILE; npm run ci`

- `bsc --project bsconfig.json`: **0 errores**.
- `npm run bs1140`: **0** `BS1140`, **0** otros errores.
- `bslint`: **0 errores**; nuevos archivos sin warnings.
- Estaticos:
  - `locale`: 11 archivos, 1,345 claves consistentes con `en.json`.
  - XML: 53 componentes, 444 usos, 0 colisiones.
  - Grafo de scripts: OK (`UtilApp`/`I18n`/`UtilPure`, 53 XML).
  - Fase 3A: 0 `<Video>` en XML, 0 `uiAct`, 0 `Flush()` fuera de `Store.brs`.
  - Fase 3B: `MainScene.xml` 16 scripts (<=16), particiones i18n completas.
  - Empaquetado CI (repo dummy `Config.brs` 478 bytes): **1,363,387 bytes (1.30 MiB)**, 374 archivos, limite 4 MiB; `components/Config.brs` en git intacto.
- Suites `brs-node --no-sg`: **18 suites, 1,288 verificaciones**, 0 fallos:
  - `test_subtitle_container.brs`: 97 (+10 regresiones de integracion)
  - `test_subtitle_autosync.brs`: 52
  - `test_subtitle_sync.brs`: 52 (+2 regresiones de integracion)
  - resto de suites previas sin regresiones.

### Integracion en `JoshRob297/nuvio-roku-integration`

- **Merge base Fase 5C**: `b37886e1` (`Merge commit '0715d7d5' into JoshRob297/nuvio-roku-integration`, rango `d4389009..0715d7d5`, commits `ac476763`, `0c100788`, `0715d7d5`; sin commits de Fase 6B).
- **Correcciones de integracion (`fix(integration)`)**:
  1. **Overflow 32-bit en `Sub_CtxGet` (`components/core/SubtitleContainer.brs`)**: `ToInt(size - p0, 0)` desbordaba a negativo en archivos >=2 GiB (p.ej. MKV 1080p/4K de 2-4 GiB), fallando la primera lectura con `range_read_failed`. Corregido comparando `size - p0 < clen * 1&` en `LongInteger`; endurecidos topes `el.size` en `Sub_ParseMkv`/`Sub_MkvReadClusterBlocks` y acotado `stts` a `endOff - dataOff` (<=256 KiB) en `Sub_Mp4ParseTrak`.
  2. **MKV `CuePoint` con multiples `CueTrackPositions` (`components/core/SubtitleContainer.brs`)**: `Sub_MkvCuePoints` sobrescribia `cp.track` con el ultimo `0xB7` de un mismo `0xBB` (comun en `mkvmerge`). Ahora emite una entrada por cada `CueTrackPositions`.
  3. **Rechazo rapido de proxies locales (`components/core/SubtitleContainer.brs`)**: `Sub_UrlRejectReason` rechaza `127.0.0.1`/`localhost` (`hls_unsupported` para `/hlsp/`, `unsupported_stream` para el resto) sin tocar red.
  4. **Cache en archivo acotado sin inflar `roRegistrySection` (`components/tasks/AutoSyncTask.brs`)**: migrado de `St_Get`/`St_Set` por clave unica (que consumia la cuota de 16 KiB del registro de Roku y ejecutaba `Flush()`) a archivo JSON unico `autosync_cache` via `St_ReadFile`/`St_WriteFile`, acotado a 120 entradas con poda TTL 30 dias y eviccion del mas antiguo. Coercion segura `Cdbl`/`As_Round` tras `ParseJson`, `scale` real en log de cache hit, limpieza de credenciales `user:pass@` en `AsTmp_Host`, `SetCertificatesFile` incondicional para redirecciones `http->https`, `RetainBodyOnError(false)` y respeto a `m.top.cancel` previo al inicio de `execute()`.
  5. **Cancelacion viva en correlacion (`components/core/SubtitleAutoSync.brs`)**: `As_Abort()` revisa tambien `m.top.cancel` para cortar CPU al cambiar de pista o salir del reproductor.
  6. **URL resuelta Debrid/redirecciones y UX de estado (`components/views/PlayerExtras.brs`)**: `Ex_StartAutoSync` prioriza `m.video.content.url` y `HttpHeaders` (necesario para fuentes Debrid resueltas por `ProbeTask` tras `showPlayer`, con fallback a `Ex_Info`), `Ex_OnAutoSync` marca `within_tolerance` como `aligned` en lugar de `unavailable`, y `Ex_AutoSyncText` redondea `scale` a 4 decimales (`x1.0427`).
- **Paquete local para TV** (`NUVIO_CONFIG_FILE=/home/sistver/.config/nuvio-roku/Config.brs npm run package:local`, sin instalar):
  - Ruta: `dist/nuvio-roku.zip`
  - Tamano: **1,363,606 bytes (1.30 MiB)**, 374 archivos (overlay `Config.brs` 778 bytes)
  - SHA-256: `c405be7c81a0e7e8011ec99fe140baef0d73fb903c7e744efd94f02f931130fe`

---

## 4. Archivos modificados / nuevos

Nuevos:
- `components/core/SubtitleContainer.brs`
- `components/core/SubtitleAutoSync.brs`
- `components/tasks/AutoSyncTask.brs`
- `components/tasks/AutoSyncTask.xml`
- `tests/test_subtitle_container.brs`
- `tests/test_subtitle_autosync.brs`
- `docs/PHASE5C_AUTOSYNC.md`
- `docs/INTEGRACION_FASE5C.md`

Modificados:
- `components/Playback.brs`
- `components/views/PlayerExtras.brs`
- `components/Store.brs`
- `components/Settings.brs`
- `locale/*.json` (11)
- `assets/i18n_partitions.json`
- `tests/run.js`
- `tests/test_subtitle_sync.brs`

---

## 5. Pendiente (TV y 5C-2)

- **TV fisica**: validar en JVC 32" (720p/1.5GB/OS 16) los 7 puntos del checklist de `docs/PHASE5C_AUTOSYNC.md`: tiempo de analisis en pelicula de 2 h, ausencia de stutter, rechazo rapido HLS/PGS, cambio de pista durante el Task, toggle apagado, drift real y logs `sub autosync`.
- **5C-2**: render propio de subtitulos embebidos (extraer texto de muestras MP4 / bloques MKV ya disponible parcialmente) y retimer por grupos / reescritura ASS-SSA si se requiere; AutoSync actual no toca `.ass/.ssa` externos (siguen delegados a Roku).
- **MP4 fragmentado** (`moof/traf/tfdt/trun`) y **MKV sin Cues** en releases con clusters enormes quedan documentados como rechazo limpio, no cobertura completa.
- No se toco TV fisica, no se instalo nada, sin push/PR.
