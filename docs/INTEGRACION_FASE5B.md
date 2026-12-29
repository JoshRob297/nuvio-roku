# Integracion Fase 5B (`deepseek-subtitle-sync`) sobre Fase 5A

Fecha: 2026-12-29
Rama de integracion: `JoshRob297/nuvio-roku-integration`
Base previa (Fase 5A integrada): `949bc7b1` (sobre `550e21fd`)
Rama integrada (Fase 5B): `JoshRob297/nuvio-roku-ds-subtitle-sync` (commit `e5d1d31c`, base `978f91ed`)
Documento del worker: `docs/PHASE5_SUBTITLE_SYNC.md`
Documento complementario Fase 5A: `docs/INTEGRACION_FASE5A.md`

---

## 1. Revision tecnica del diff (`e5d1d31c`)

### 1.1 API de `St_SubDelay` / `St_SaveSubDelay` y consumidores
- **Validado:** `St_SubDelay(videoId)` conserva firma y retorno; `St_SubDelayKey(videoId)` agrega lectura de la clave URL (`u`); `St_SaveSubDelay(videoId, ms, subKey = "")` mantiene compatibilidad hacia atras con parametro opcional.
- **Validado:** todos los consumidores del repo fueron auditados (`Playback.brs`, `PlayerExtras.brs`, `PlayerScreen.brs`, `tests/test_store.brs`, `tests/test_subtitle_sync.brs`). Las entradas legadas `{ d, t }` sin campo `u` se migran limpiamente al seleccionar la primera pista externa sin perder el ajuste previo.
- **Validado:** `git merge e5d1d31c` sobre `949bc7b1` se resolvio con **0 conflictos** (auto-merge limpio en `components/Store.brs`, sin solapamiento con `Perf_SetProfileOverride`).

### 1.2 Pipeline de subtitulos, timing y `Playback.brs`
- **Validado:** `Playback.brs` conserva intactos failover HEVC/4K (`Play_IsUnsupportedFormat`, `sourceFailover`), guardado de progreso (`ProgressSaveTask` / `saveProgress_Run`), `subsWait = 0.6s`, `closePlayer` diferido y `Player_Ensure`/`Player_Unload`.
- **Validado:** `Subs_ForStream()` detiene la `SubtitleTask` previa con `StopSubtitleTask()` antes de crear una nueva con `extra`, evitando tareas huerfanas/carreras.
- **Validado:** `Ex_Reset()` y `PlayerScreen.onInfo()` limpian `nativeTrack`, `captionApplied`, `subDelayKey` y restauran `notificationInterval = 0.25`. `Ex_SubFineTick(true)` baja el intervalo a `0.1 s` solo mientras hay subtitulo externo activo, y `Ex_SubOff()` / `Ex_Reset()` / fallo de carga lo devuelven a `0.25 s`.
- **Validado:** aviso `"Integrado  ·  Solo disponible para subtítulos externos (SRT/VTT) en Roku."` reutiliza claves ya existentes en los 11 locales y en la particion i18n de `PlayerScreen`; `Restablecer (0.0 s)` borra la entrada en `Store`.
- **Ajustes de lead en `components/views/PlayerExtras.brs`:**
  - Agregados guards `if m.video <> invalid` y `if m.subLayer <> invalid` en `Ex_OnSubsLoaded` y `Ex_CaptionMode` para evitar cualquier error de operador punto si `PlayerDataTask` completa justo durante el desmontaje lazy de `PlayerScreen` (`Video` destruido).
  - Diferenciado en `Ex_SubSelect` el log de migracion de entrada legada (`sub delay bind key ms=...`) frente al reset real por cambio de pista (`sub delay reset key-change ms=0`).

---

## 2. Verificacion combinada Fase 5A + 5B (`npm ci --ignore-scripts && npm run ci && npm run bs1140`)
- `bsc --project bsconfig.json`: PASS (`0` errores).
- `npm run bs1140`: PASS (`0` `BS1140`, `0` otros errores `bsc`).
- `bslint` (`npm run lint:style`): PASS (`0` errores; solo warnings `BSLINT1005`/`BSLINT1006` preexistentes).
- Estaticos: `locale` (11 archivos, `1,342` claves), `0` colisiones XML (`52` componentes, `444` usos), grafo de scripts OK, Fase 3A (`0 <Video>` XML, `0 uiAct`, `0 Flush()` fuera de `Store.brs`), Fase 3B (`MainScene.xml` 16 scripts `<= 16`, `0 storeFiles`/`storeIndexReady`, `0 St_UiFs`/`roFileSystem` en UI, particiones i18n completas), overlay `Config.brs` OK.
- Suites unitarias (`brs-node --no-sg`): **16 suites, 1,130 verificaciones** PASS (`1,087` de Fase 5A + `43` de `test_subtitle_sync.brs`).
- `components/Config.brs` en git: intacto (478 bytes vacio, sin secretos).

---

## 3. Paquete final combinado Fase 5A + 5B para TV (`package:local`)
Comando: `NUVIO_CONFIG_FILE=/home/sistver/.config/nuvio-roku/Config.brs npm run package:local`
- Ruta: `/home/sistver/orca/workspaces/nuvio-roku/nuvio-roku-neon-lead/dist/nuvio-roku.zip`
- Listo para instalar en la JVC SI32RF y validar DeviceProfile v2 + subtitulos + A/B.
