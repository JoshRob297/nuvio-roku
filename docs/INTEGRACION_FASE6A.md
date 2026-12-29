# Integracion Fase 6A: Paridad ligera con Nuvio

Fecha: 2026-12-29
Rama: `JoshRob297/mantaray` (worktree asignado por Orca, base `JoshRob297/nuvio-roku-integration` `d4389009`)
Documento del worker: `docs/PHASE6A_PARIDAD_LIGERA.md`
Sin push, sin PR, sin tocar `main`, upstream ni TV fisica.

---

## 1. Resumen

Se implementaron tres mejoras ligeras sin dependencias nuevas ni scripts nuevos en `MainScene.xml` (sigue en 16):

1. **Diagnostico de red** en Ajustes > Avanzado:
   - `NetDiagTask` (Task con HTTP async, Range, tope de bytes por perfil, timeout, cancelacion por `cancel` y limpieza de archivo en `tmp:/`).
   - Dos filas: "Probar latencia y velocidad de internet" y "Probar velocidad del ultimo stream".
   - Hoja `ActionSheet` con estado, resultados (host, ms/TTFB, Mbps, bytes), `Cancelar`/`Probar de nuevo`/`Cerrar`; Back cancela y limpia la Task.
   - Hosts: latencia `www.google.com/generate_204` con fallback `www.cloudflare.com/cdn-cgi/trace`; descarga `speed.cloudflare.com/__down?bytes=N` con fallback `proof.ovh.net/files/10Mb.dat`; ultimo stream con `Range` cap.
   - Presupuesto `low`: 2 MB / timeouts cortos; normal: 5 MB internet / 4 MB stream / ~8-9 s.
   - Ultimo stream persistido por `Playback` en Store (`lastStreamUrl`, `lastStreamHeaders`), con headers saneados y escritura async (`lastStream` agregado a `St_HotFile`); nunca se loguea ni muestra la URL completa con query ni headers.
2. **Copiar ajustes a otro perfil**:
   - Entrada en el menu de cada perfil (`menuProfile`): "Copiar ajustes a este perfil...".
   - Seleccion de origen (sin el destino), confirmacion con resumen, toggle "Claves API: no copiar / copiar solo faltantes", aplicar/cancelar.
   - Logica pura en `Store.brs`: `Profile_CopyPrefs`, `Profile_CopyApiKeys`, `Profile_CopySettings`. Copia solo prefs de TV/reproduccion/diseno/interfaz (`St_PlayerDefaults()` + `accent`, `rowSize`, `continueWatching`, `captions`), preserva `order`/`hidden` del destino y no toca historial, progreso, biblioteca, addons, colecciones ni sesiones OAuth. La opcion de claves API rellena solo claves ausentes (`tmdbKey`, `mdbKey`, `torboxKey`, `premiumizeKey`, `realdebridKey`) y nunca sobrescribe ni copia tokens. Integraciones son por perfil (`integ_<pid>`); no se toca `~/.config/nuvio-roku/` ni `Config.brs`.
3. **Siempre backdrop con logo en posters horizontales**:
   - Preferencia por perfil `alwaysBackdropLogo` (default `false`) + toggle en Ajustes > Diseno.
   - `PosterItem` observa `m.global.alwaysBackdropLogo`; en posters horizontales de catalogo/coleccion usa `item.background` como imagen, oculta el titulo de texto si hay logo y muestra un unico `Poster` de logo creado de forma perezosa (reutilizado al reciclar). Si no hay logo, muestra el titulo. No aplica a verticales, cuadrados, folders, canales, hero ni Seguir viendo.
   - Sin XML de PosterItem modificado; sin imagenes extra; toggle apagado conserva el comportamiento previo.

i18n: 43 claves nuevas en los 11 locales (`cs`, `de`, `en`, `fr`, `hu`, `it`, `nl`, `pl`, `pt`, `ro`, `tr`), `locale/en.json` en 1,384 claves. `assets/i18n_partitions.json` no cambio porque no se agrego ningun XML con `I18n.brs` (las claves nuevas viven en el scope de `MainScene`, excluido de particiones; `NetDiagTask` no usa `L()`).

---

## 2. Archivos tocados

| Archivo | Cambio |
|---|---|
| `components/tasks/NetDiagTask.brs` (nuevo) | Task de diagnostico de red: latencia, descarga internet y medicion del ultimo stream con `Range`, tope, timeout y cancelacion. |
| `components/tasks/NetDiagTask.xml` (nuevo) | Componente Task (`mode`, `url`, `headers`, `profile`, `cancel`, `status`, `result`), scripts `Config`, `UtilPure`, `NetDiagTask`. |
| `components/UtilPure.brs` | Helpers puros `NetDiag_Host`, `NetDiag_Mbps`, `NetDiag_AvgMs`, `NetDiag_FmtMbps`, `NetDiag_FmtMs`, `NetDiag_FmtBytes`, `NetDiag_Range`, `NetDiag_Budget`, `NetDiag_HeaderSplit`, `Layout_BackdropEnabled`. |
| `components/Store.brs` | `alwaysBackdropLogo` en `St_PlayerDefaults`; `lastStream` en `St_HotFile`; `Profile_ValueCopy`, `Profile_CopyUiDefaults`, `Profile_CopyPrefs`, `Profile_CopyApiKeys`, `Profile_CopySettings`; `St_LastStreamCleanHeaders`, `St_LastStreamFrom`, `St_LastStream`, `St_RememberLastStream`. |
| `components/Playback.brs` | `Play_RememberLast` llamado desde `launchAttempt` para guardar URL/headers del ultimo stream real (sin proxy local). |
| `components/Settings.brs` | Filas `netDiagInternet`/`netDiagStream` en Avanzado; toggle `alwaysBackdropLogo` en Diseno; UI de diagnostico (`NetDiag_Open/Cancel/ShowRunning/ShowResult/ErrText/onNetDiagDone`) y de copia (`ProfileCopy_Open/Confirm/Apply`). |
| `components/Menus.brs` | Entrada y accion `copyProfile` en `menuProfile`; handlers de hojas `netDiag`, `profileCopySource`, `profileCopyConfirm`; `NetDiag_Cancel()` al cerrar/confirmar hoja de red. |
| `components/MainScene.brs` | Campo global `alwaysBackdropLogo` (init y `applyTheme`); `m.netDiagTask = invalid` en init. |
| `components/views/PosterItem.brs` | Observacion de `alwaysBackdropLogo`, modo backdrop en tarjetas horizontales, logo perezoso, fallback a poster si falla el backdrop. |
| `locale/*.json` (11) | 43 claves nuevas por idioma con placeholders consistentes. |
| `tests/test_phase6a.brs` (nuevo) | 90 verificaciones unitarias de red, copia de ajustes, claves API, layout/backdrop y saneamiento de ultimo stream. |
| `tests/run.js` | Registro de suite `test_phase6a.brs`. |
| `docs/PHASE6A_PARIDAD_LIGERA.md` (nuevo) | Arquitectura, hosts/fallbacks, presupuestos, seguridad, limites y checklist TV. |
| `docs/INTEGRACION_FASE6A.md` (nuevo) | Este documento. |

No modificados: `components/MainScene.xml` (16 scripts), `components/Config.brs`, `assets/i18n_partitions.json`, `bsconfig.json`, `package*.json`, `tools/**`.

---

## 3. Verificacion local (CI exacto)

Comando ejecutado:

```bash
unset NUVIO_CONFIG_FILE; npm ci --ignore-scripts && npm run ci
```

Resultado: **exit 0**

- `bsc --project bsconfig.json`: 0 errores (warnings preexistentes BSLINT1005/1006).
- `npm run bs1140`: `BS1140 actuales: 0 (baseline/deuda inicial: 0)`, `Otros errores bsc: 0`, `Gate BS1140 OK (0 errores)`.
- `npm run lint:style`: 0 errores (solo warnings preexistentes).
- `locale`: 11 archivos, 1,384 claves consistentes con `en.json`.
- `ids XML`: 53 componentes, 444 usos, 0 colisiones.
- `grafo scripts`: 53 XML, `UtilPure` sin dependencias, `UtilApp` con `I18n+UtilPure`, sin BS1140 ignorado.
- `fase 3A estatico`: 0 `<Video>` XML, 0 `uiAct`, 0 `Flush()` fuera de `Store.brs`.
- `fase 3B estatico`: `MainScene.xml` 16 scripts (<=16), 0 `storeFiles`/`storeIndexReady`, i18n particionado.
- `empaquetado`: 1,357,434 bytes (1.29 MiB) < 4 MiB, overlay `Config.brs` OK.
- Suites `brs-node --no-sg`: **17 suites, 1,220 verificaciones**, 0 fallos.
  - Nueva `test_phase6a.brs`: 90 verificaciones.
  - Resto de suites sin regresiones (valores identicos salvo el conteo de locale).

Paquete generado por el CI: `dist/nuvio-roku.zip` (372 archivos, 1,357,434 bytes).

---

## 4. Riesgos, limites y pendientes TV

- Pendiente validar en TV: hosts reales (`generate_204`, Cloudflare, OVH) desde la red del usuario, tiempo total percibido y cancelacion con Back; y que `roFileSystem.Stat` durante `AsyncGetToFile` reporte bytes progresivamente en Roku OS 16 (patron ya usado en `Iptv_FetchFile`, pero la prueba de red es nueva).
- El TTFB del stream se estima con el primer byte visible del archivo temporal (granularidad de sondeo 50 ms); si el runtime bufferiza la escritura completa, el TTFB se acercaria al total y la velocidad quedaria conservadora.
- El render del backdrop depende de que el addon entregue `background` y `logo`; si falta logo cae a titulo, si falta `background` conserva poster normal. No se crean nodos extra para tarjetas sin logo/toggle apagado.
- La copia de ajustes no copia `order`/`hidden`/`titles` (organizacion de catalogos del destino) ni datos de usuario; si se desea paridad total de catalogs, seria otra iteracion.
- No se ejecuto prueba en TV fisica ni empaquetado con overlay personalizado (`package:local`), fuera de alcance de este worker.

---

## 5. Integracion en `JoshRob297/nuvio-roku-integration` (Lead review)

- **Merge base Fase 6A**: `110e0ffe` (`Merge commit '6e9803ae' into JoshRob297/nuvio-roku-integration`, rango `d4389009..6e9803ae`, commits `3a9e823c` y `6e9803ae` sobre Fase 5C `ea11afff`; sin commits de Fase 6B).
- **Conflictos resueltos**:
  - `locale/*.json` (11 archivos): se conservaron las 3 claves de Fase 5C (AutoSync) y las 42 claves nuevas de Fase 6A (total real verificado: **1,387 claves** consistentes con `en.json` en los 11 idiomas; base `d4389009` tenia 1,342).
  - `tests/run.js`: se conservaron las suites de Fase 5C (`test_subtitle_container.brs`, `test_subtitle_autosync.brs`) y Fase 6A (`test_phase6a.brs`).
  - Auto-merges verificados en `components/Store.brs` (`alwaysBackdropLogo` + `autoSyncSubs` en `St_PlayerDefaults`, `lastStream` en `St_HotFile`), `components/Settings.brs` (AutoSync + Diagnostico de red + `alwaysBackdropLogo`) y `components/Playback.brs` (`showPlayer.info` 5C + `Play_RememberLast` 6A).
- **Correcciones de revision de integracion (`fix(integration)`)**:
  1. **Cuota de registro Roku en `lastStream` y migracion en `Profile_CopySettings` (`components/Store.brs`)**: `St_LastStream`/`St_RememberLastStream` migrados de `St_Set("lastStreamUrl"/"lastStreamHeaders")` (que escribia URL + hasta 24 headers en `roRegistrySection`, arriesgando la cuota de 16 KiB del registro) a archivo unico `St_ReadFile("lastStream")` / `St_WriteFile("lastStream", { url, headers })` en `St_HotFile` (100% async via `StoreWriteTask`, 0 bytes en registro). En `Profile_CopySettings`, cuando `copyApi = true`, se invoca `St_IntegMigrate()` antes de leer `integ_<srcId>` y se compara contra `{}` normalizado para evitar escrituras innecesarias cuando no hubo cambios.
  2. **Endurecimiento HTTP de `NetDiagTask` (`components/tasks/NetDiagTask.brs`)**: `SetCertificatesFile("common:/certs/ca-bundle.crt")` incondicional (soporta redirecciones `http->https`), `RetainBodyOnError(false)` y verificacion case-insensitive antes de agregar `User-Agent`/`Accept` por defecto para no duplicar cabeceras personalizadas del stream.
  3. **Saneamiento de host con `@` en usuario (`components/UtilPure.brs`)**: `NetDiag_Host` avanza hasta el ultimo `@` para evitar fuga de credenciales si el usuario contiene `@` (`user@domain:pass@host`).
  4. **RAM de textura y fallback de logo en `PosterItem` (`components/views/PosterItem.brs`)**: `layoutCard` fija `width`/`height`/`loadWidth`/`loadHeight` en `m.logoArt` antes de asignar `uri` (evita decodificar logos PNG a resolucion completa en GPU) y `Logo_Node` observa `loadStatus` (`onLogoStatus`) para caer al titulo de texto (`m.cardTitle`) si el logo falla (`failed`).
  5. **Regresiones (`tests/test_phase6a.brs`)**: +6 verificaciones (96 totales) cubriendo `@` en userinfo, coexistencia/copia de `autoSyncSubs` (5C), `St_HotFile("lastStream")` y `Profile_CopyApiKeys` vacio.

### Validacion CI post-integracion

Comando: `unset NUVIO_CONFIG_FILE; npm run ci` — **exit 0**

- `bsc --project bsconfig.json`: **0 errores** (solo warnings preexistentes BSLINT1005/1006).
- `npm run bs1140`: `BS1140 actuales: 0 (baseline/deuda inicial: 0)`, `Otros errores bsc: 0`, `Gate BS1140 OK (0 errores)`.
- `npm run lint:style` (`bslint`): **0 errores** (sin warnings nuevos).
- Estaticos:
  - `locale`: 11 archivos, **1,387 claves** consistentes con `en.json`.
  - `ids XML`: 54 componentes, 444 usos, 0 colisiones.
  - `grafo scripts`: 54 XML, `UtilPure` sin dependencias, `UtilApp` con `I18n+UtilPure`, sin BS1140 ignorado.
  - `fase 3A estatico`: 0 `<Video>` XML, 0 `uiAct`, 0 `Flush()` fuera de `Store.brs`.
  - `fase 3B estatico`: `MainScene.xml` 16 scripts (<=16), 0 `storeFiles`/`storeIndexReady`, i18n particionado.
  - `empaquetado` CI (Config.brs dummy repo 478 bytes): **1,383,920 bytes (1.32 MiB)**, 376 archivos (< 4 MiB), overlay OK.
- Suites `brs-node --no-sg`: **19 suites, 1,384 verificaciones**, 0 fallos (`test_phase6a.brs`: 96; `test_subtitle_container.brs`: 97; `test_subtitle_autosync.brs`: 52; `test_subtitle_sync.brs`: 52).

### Paquete local para TV (sin instalar)

Comando: `NUVIO_CONFIG_FILE=/home/sistver/.config/nuvio-roku/Config.brs npm run package:local`

- **Ruta**: `dist/nuvio-roku.zip` (`/home/sistver/orca/workspaces/nuvio-roku/nuvio-roku-neon-lead/dist/nuvio-roku.zip`)
- **Tamano**: **1,384,139 bytes (1.32 MiB)**, 376 archivos (overlay `Config.brs` activo, 778 bytes; `components/Config.brs` en git intacto)
- **SHA-256**: `dc5573aaccd862bb35566ca79f782232cd535cfb88c9c6e4944e48df0cf5209e`
- Sin push, sin instalacion en TV. Pendiente ejecutar el checklist de 8 puntos de `docs/PHASE6A_PARIDAD_LIGERA.md` en la TV fisica.
