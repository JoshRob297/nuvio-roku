# Integracion Fase 5A (`deepseek-deviceprofile-v2`)

Fecha: 2026-12-29
Rama de integracion: `JoshRob297/nuvio-roku-integration`
Rama integrada: `JoshRob297/nuvio-roku-ds-deviceprofile-v2` (commit `550e21fd`, base `978f91ed`)
Documento del worker: `docs/PHASE5_DEVICEPROFILE_V2.md`

---

## 1. Revision tecnica del diff (`550e21fd`)

### 1.1 Clasificacion de perfiles y override manual
- **Validado:** `DP_Classify` -> `Perf_ClassifySpec` conserva la compatibilidad con `Perf_Mode()` (`auto`/`light`/`normal`) y `App_Lite()`, mantiene `low` en `directfb`/`sd`/`hd`/`memLimitKb < 92160`/`low|critical`/`pct >= 92`/sin datos, exige `glish + memLimitKb >= 184320` para `high`, y separa `detected` vs `override` -> `profile`.
- **Validado:** `Perf_SetProfileOverride()` en `components/Store.brs` escribe en `nuviotv_perf.perfProfileOverride` via `St_QueueSectionReg` + `St_TaskSend()` (0 `Flush()` en Render Thread).
- **Ajuste de lead en `components/Settings.brs` (`onSettingsEvent`, `row = "perfMode"`):** el cambio de `Modo de rendimiento` ahora invalida `m.setDevice = invalid` y llama `Profile_Reapply()` para sincronizar de inmediato `m.perfProfile` y `m.budget` cuando el override esta en `auto`.
- **Ajuste de lead en `components/MainScene.brs` (`Profile_Reapply`):** al subir el override de `low` a `mid`/`high` en caliente, `m.gifsEnabled` exige `m.gifTimer <> invalid` y `m.expandEnabled` exige `m.global.hasField("expandShift")`, evitando abrir `ExpandedCard` sin `expandShift` (solapamiento visual) o intentar activar GIFs sin timers/campos creados en `init()`. Bajar de `mid`/`high` a `low` si los apaga de inmediato.
- **Ajuste de lead en `components/UtilPure.brs` (`Perf_MemoryLimitKb`):** si `maxForegroundMemory` existe pero esta vacio o es `0`, ahora cae a `maxRokuManagedHeapMemory`; ademas maneja `ifLongInt` (>2 GB en bytes) dividiendo entre `1024&` antes de convertir a entero.

### 1.2 Deteccion fail-closed de codecs y guarda HEVC 720p
- **Validado:** `Device_CanResult()`, `Device_CanVideo()`, `Device_CanH264/AV1/VP9/Hevc/4K`, `Device_CanDV/HDR10` y `Device_Audio()` usan claves en minusculas (`"codec"`, `"chcnt"`) y devuelven `false` ante `invalid`, excepcion o `result` no booleano (`IsBool` usa `GetInterface(..., "ifBoolean") <> invalid`).
- **Decision sobre la guarda `Device_HevcAllowed(raw, gfx, ui)`:** correcta y aprobada para esta fase. En TVs 720p (`ui="hd"`) como la JVC SI32RF y hardware `directfb`, garantiza `hevc=false` y `4k=false` (evitando el fallo `-5 unsupported video format H.265` y dejando streams compatibles arriba en `StreamsScreen` y failover). En Rokus 1080p/4K (`manifest` con `ui_resolutions=fhd` -> `ui="fhd"` y `gfx="opengl"`), `Device_HevcAllowed(true, "opengl", "fhd") = true`, sin bloquear casos legitimos; en un Roku 4K conectado a una TV 720p (`ui="hd"`), priorizar H.264 sigue siendo seguro y el usuario conserva seleccion manual.

### 1.3 Presupuestos adaptativos y presion proactiva de memoria
- **Validado:** `DP_Budget("low")` conserva exactamente los topes seguros ya probados en la JVC (`metaCache=80`, `logoCache=300`, `posterMap=160`, `posterSlots=2`, `posterPerRow=8`, `posterBefore=0`, `posterAfter=2`, `posterDiskFiles=120`, `posterDiskAge=7d`, `gifFrames=8`, `prefetchMax=2`, `w342/w780`, `Perf_Slots(n)=max(2, n/2)`). `mid` y `high` escalan caches, prefetch, discos y concurrencia (`StreamTask` ahora usa `Perf_Slots(6)` -> 3 en `low`, 6 en `mid`/`high`).
- **Hallazgo critico corregido en integracion (`components/core/DeviceProfile.brs`, `DP_MemTightSpec` / `DP_MemTightLive`):**
  - El codigo de `550e21fd` devolvia `DP_MemTightLive() = true` en cuanto `GetGeneralMemoryLevel() = "low"`. En la JVC SI32RF (512 MB), `GetGeneralMemoryLevel()` puede reportar `"low"` a nivel de sistema aun con el canal sano (`145 MB` libres / `14%` usado), lo que habria disparado `Profile_TrimMemory()` cada 15 s en `onHeroDelay()`, vaciando `metaCache`/`logoCache`/`posterMap` y bloqueando `Hero_Prefetch`/`Poster_Follow`.
  - Se extrajo `DP_MemTightSpec(memLevel, memPct, memAvailKb)`: `critical`, `memPct >= 88` o `memAvailKb < 16384` siempre disparan recorte; `memLevel = "low"` solo dispara recorte si faltan metricas de canal (`memPct < 0 and memAvailKb <= 0`, fail-closed) o si `memPct >= 70` o `memAvailKb < 32768`.

### 1.4 Diagnostico, locales y frontera paralela (Subtitulos)
- **Validado:** `Diag_Info()`, `Set_DeviceInfo()` y `Device_Summary()` exponen perfil detectado/override/activo, `limitKb`/`availKb`/`used`/`level`, codecs de video y audio.
- **Validado:** los 11 `locale/*.json` quedan consistentes con `1,342` claves (+3 claves nuevas usadas solo en `MainScene` -> `Settings.brs`, sin romper particiones i18n).
- **Frontera con el worker paralelo de subtitulos (`978f91ed`):** no se tocaron `Playback.brs`, `PlayerExtras.brs`, `PlayerScreen.brs` ni `SubtitleTask.brs` ni se modifico `Store.brs` adicionalmente en integracion. El unico punto de solapamiento esperado al integrar subtitulos es `components/Store.brs` cerca de las lineas `272-278` (donde Fase 5A agrego `Perf_SetProfileOverride` justo despues de `Perf_Learn()`).

---

## 2. Verificacion CI y paquete local

### CI sin secretos (`unset NUVIO_CONFIG_FILE && npm ci --ignore-scripts && npm run ci && npm run bs1140`)
- `bsc --project bsconfig.json`: PASS (`0` errores).
- `npm run bs1140`: PASS (`0` `BS1140`, `0` otros errores `bsc`).
- `bslint` (`npm run lint:style`): PASS (`0` errores; solo warnings `BSLINT1005`/`BSLINT1006` preexistentes).
- Validaciones estaticas: `locale` (11 archivos, `1,342` claves), `0` colisiones XML (`52` componentes, `444` usos), grafo de scripts OK, Fase 3A (`0 <Video>` XML, `0 uiAct`, `0 Flush()` fuera de `Store.brs`), Fase 3B (`MainScene.xml` 16 scripts `<= 16`, `0 storeFiles`/`storeIndexReady`, `0 St_UiFs`/`roFileSystem` en UI, i18n particionado), overlay `Config.brs` OK.
- Suites unitarias (`brs-node --no-sg`): **15 suites, 1,087 verificaciones** PASS (`test_device_profile.brs`: 113 verificaciones, incluyendo +9 checks de `DP_MemTightSpec` y fallback de `Perf_MemoryLimitKb`).
- `components/Config.brs` en git: intacto (478 bytes vacio, sin secretos).

### Paquete local (`package:local`, en espera de integracion de subtitulos antes de instalar en TV)
Comando: `NUVIO_CONFIG_FILE=/home/sistver/.config/nuvio-roku/Config.brs npm run package:local`
- Ruta: `/home/sistver/orca/workspaces/nuvio-roku/nuvio-roku-neon-lead/dist/nuvio-roku.zip`
- Config overlay: activo (`778` bytes en memoria dentro del zip, sin claves en logs ni en git).
