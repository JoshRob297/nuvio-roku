# Integracion Fase 6E: dialogo "¿Sigues viendo?" (60 s, reinicio por tecla y cierre seguro)

- **Fecha:** 2026-12-29
- **Rama:** `JoshRob297/nuvio-roku-integration` (worktree `/home/sistver/orca/workspaces/nuvio-roku/nuvio-roku-neon-lead`)
- **Base:** `8471929c`
- **Commits de codigo y pruebas:** `7c466603` (codigo), `2d2dedbe` (tests)

---

## 1. Causa raiz

En reproduccion larga (tras 3 episodios seguidos por `stillCount = 3`), el dialogo "¿Sigues viendo?" aparecia con una cuenta regresiva corta de **30 s** (`m.stillLeft = 30` en `PlayerExtras.Ex_OnStill_Run`), sin reiniciar el temporizador cuando el usuario navegaba entre los botones. Al llegar a 0, `PlayerExtras.Ex_OnSecond_Run` invocaba `Ex_StillChoose(false)` -> evento `stillNo` -> `Playback.closePlayer(true)`, cerrando el reproductor sin crash ni `AppExit`.

Ademas, el campo `PlayerScreen.stillWatching` (`alwaysNotify="true"`, `onChange="Ex_OnStill"`) no se limpiaba a `false` al elegir/cerrar/reiniciar, y `Ex_OnStill_Run` / `Next_Auto` no tenian guardia explicita contra re-disparos si `finished` llegaba inmediatamente despues de `nextAuto` con el prompt ya abierto.

---

## 2. Cambios realizados

| Archivo | Cambio |
|---|---|
| `components/UtilPure.brs` | Helpers puros `Still_CountdownSec` (60 s, paridad con NuvioTVSmart `stillWatchingPromptCountdownSec = 60`), `Still_IsResetKey`, `Still_NextLeft`, `Still_Tick`, `Still_ShouldShow` y `Still_KeyAction` (sin dependencias UI/IO). |
| `components/views/PlayerExtras.brs` | `Ex_OnStill_Run`: cuenta inicial en `60 s`, foco inicial confirmado en `"Sí"` (`m.stillIndex = 0`), texto `"Se detendrá en X s"`, cierre de `epPanel`, parada de `pauseTimer`, guardia `Still_ShouldShow` contra doble apertura y log `still prompt shown leftMs=60000`. `Ex_StillKey`: reinicia `m.stillLeft = 60` y repinta unicamente ante teclas de navegacion (`left`/`right`/`up`/`down`), `OK` o `back` (no ante teclas/eventos ajenos). `Ex_OnSecond_Run`: usa `Still_Tick` y dispara `Ex_StillChoose(false, "timeout")` al llegar a 0. `Ex_StillChoose` y `Ex_Reset`: guardia contra doble emision, limpieza de `m.stillOn`, `m.stillLeft` y `m.top.stillWatching = false`, y logs acotados (`still choice yes`, `still choice no reason=...`, `still timeout`). |
| `components/views/PlayerScreen.brs` | `onPauseTimer`: evita mostrar `pauseScreen` mientras `m.stillOn` esta activo durante los 60 s del dialogo. |
| `components/Playback.brs` | `Next_Auto`: guardia temprana si `m.player.stillWatching` ya es `true` (evita doble disparo o doble incremento de `m.autoCount` entre `nextAuto` y `finished`) y log `still prompt trigger count=... limit=...`. `stillYes`/`stillNo`: limpian `m.player.stillWatching = false` si sigue activo, registran `still event yes/no action=...` sin datos sensibles y en `stillYes` se alinea tambien el caso `m.ctx.cloud` con `Cloud_Next()`. |
| `tests/test_phase6e.brs`, `tests/run.js` | Suite nueva (117 verificaciones, sin red ni IO) cubriendo constante 60 s, decremento, reinicio solo por teclas validas, timeout a 0 -> `stillNo`, `OK` en Sí/No, `back`, no re-disparo y limpieza en `Ex_Reset`. |

### Nota sobre `stillWatching` y `alwaysNotify="true"`

- En `PlayerScreen.xml`, `stillWatching` conserva `alwaysNotify="true" onChange="Ex_OnStill"`.
- Al cerrar/elegir (`Ex_StillChoose`), reiniciar (`Ex_Reset`) o manejar `stillYes`/`stillNo` en `Playback.brs`, el campo se restablece a `false` solo si estaba `true`. Cuando `Ex_OnStill` se invoca con `false`, `Still_ShouldShow(false, ...)` retorna de inmediato sin efecto (sin bucle).
- Mientras el dialogo esta visible (`m.stillOn = true`), cualquier reasignacion accidental de `stillWatching = true` queda bloqueada tanto en `Playback.Next_Auto` como en `Ex_OnStill_Run`.

---

## 3. Validacion local (CI) y paquete TV

### CI completo (`unset NUVIO_CONFIG_FILE; npm run ci`)

- `bsc`: 0 errores, 27 advertencias BSLINT preexistentes (0 nuevas).
- `bs1140`: `Gate BS1140 OK (0 errores)`.
- `bslint`: 0 errores, 27 advertencias BSLINT preexistentes (54 sumando `bsc` + `bslint`; 0 nuevas).
- Estaticos:
  - `locale`: 11 archivos, 1,395 claves consistentes con `en.json`.
  - `ids XML`: 54 componentes, 445 usos (0 colisiones).
  - `grafo scripts`: 54 XML, `UtilPure` sin dependencias, `UtilApp` con `I18n+UtilPure`, sin `BS1140` ignorado.
  - `fase 3A`: 0 `<Video>` XML, 0 `uiAct`, 0 `Flush` fuera de `Store.brs`.
  - `fase 3B`: `MainScene.xml` 16 scripts (<=16), 0 `storeFiles`/`storeIndexReady`, i18n particionado.
  - `empaquetado` (repo sin secretos): `1417705` bytes (1.35 MiB) < 4 MiB, 378 archivos, overlay `Config.brs` OK (478 bytes).
- Suites unitarias `brs-node --no-sg`: **25 suites, 1,947 verificaciones**, 0 fallos (`test_phase6e.brs`: 117 verificaciones).

### Paquete local TV (`NUVIO_CONFIG_FILE=/home/sistver/.config/nuvio-roku/Config.brs npm run package:local`)

- **Ruta:** `dist/nuvio-roku.zip`
- **Archivos:** 378 (overlay `Config.brs` activo, 778 bytes)
- **Tamano:** `1417924` bytes (1.35 MiB)
- **SHA-256:** `bd73326d28ffac7e879f64eec46ecd4cfa769dec0fa8454fccb8323fdcba2c29`
- **TV fisica:** no instalada desde este worker (pendiente de instalacion por APi).

---

## 4. Riesgos residuales

- Sin validacion en TV fisica desde este worker; requiere verificar en dispositivo el ritmo real de `exTimer` (1.0 s) y el comportamiento del control remoto Roku (en especial botones no contemplados como `play`/`options`, que intencionalmente no reinician la cuenta).
- El dialogo usa pausa sobre `m.video` (`if m.video.state = "playing" then m.video.control = "pause"`); si un stream tarda en pausar y llega `finished` justo al limite, la nueva guardia en `Next_Auto` evita re-disparo, pero en streams con fin abrupto conviene confirmar visualmente que el reproductor permanece en el dialogo hasta decision o timeout.

---

## 5. Checklist de validacion en TV

1. Reproducir **3 episodios seguidos** sin tocar el control -> aparece `"¿Sigues viendo?"` con foco inicial en **"Sí"** y cuenta regresiva `"Se detendrá en 60 s"` (log `still prompt shown leftMs=60000`).
2. Dejar bajar unos segundos y pulsar **Izquierda / Derecha** (o Arriba / Abajo) -> cambia/mantiene foco y **reinicia la cuenta a 60 s** inmediatamente.
3. Esperar **60 s sin tocar el control** -> al llegar a 0 cierra el reproductor limpiamente (logs `still timeout` y `still event no action=close`), sin crash ni `AppExit`.
4. Repetir y confirmar **"Sí"** (OK con foco inicial) -> reproduce el siguiente episodio, reinicia `autoCount` y **no muestra doble prompt** (logs `still choice yes` y `still event yes action=next`).
5. Repetir y confirmar **"No"** (Derecha + OK) o pulsar **Back** -> cierra el reproductor limpiamente y **no re-dispara** el dialogo (logs `still choice no reason=ok`/`back` y `still event no action=close`).
