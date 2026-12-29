# Configuracion de Release Local (`components/Config.brs`)

## Por que `components/Config.brs` esta vacio en git

En el repositorio fuente (`JoshRob297/nuvio-roku` y el repo upstream `Esmequiinn/NuvioTVSmart-Roku`), `components/Config.brs` contiene todas las funciones (`Config_NuvioServer`, `Config_NuvioWeb`, `Config_TmdbKey`, `Config_TraktClientId`, `Config_TraktClientSecret`, `Config_SimklClientId`, `Config_MdbClientId`) devolviendo `""` (478 bytes en el repo).

Esto permite ejecutar CI, `bsc`, `bslint` y pruebas unitarias sin secretos ni credenciales en el historial de git. **Nunca se debe commitear un `components/Config.brs` poblado con claves o endpoints privados al repositorio ni al upstream.**

---

## Politica para releases de Nuviro (fork)

- **El release publico del fork debe usar un overlay propio de Nuviro**, generado con credenciales propias del fork/dueño (apps OAuth propias de Trakt/Simkl/MDBList y servidor/web propios si aplican). No se deben reutilizar las claves extraidas de un zip upstream `Esmequiinn/NuvioTVSmart-Roku` en un build publico de Nuviro.
- El overlay vive **fuera de git**, con permisos restrictivos (`chmod 600`). No se commitea, no se sube a GitHub y no se imprime su contenido en logs, issues ni reportes.
- `components/Config.brs` del repo permanece vacio (478 bytes) despues de cualquier build local.
- Un zip de canal Roku es codigo cliente: cualquier clave embebida (incluidos `client_secret` de Trakt/Simkl/MDBList) es extraible del zip o visible en trafico. No es cifrado. Nunca se deben poner secretos de servidor en el canal.
- Para pruebas locales en TV se puede usar un overlay temporal, pero el zip resultante no debe publicarse como release oficial si contiene credenciales que no sean propias del fork.

---

## Ubicacion del overlay local

Ruta recomendada fuera del repositorio (la misma usada por la documentacion y los comandos de build):

```text
~/.config/nuvio-roku/Config.brs
```

Buenas practicas:

```bash
chmod 600 "$HOME/.config/nuvio-roku/Config.brs"
```

El archivo del repo (`components/Config.brs`, vacio) no se modifica: `tools/package.mjs` sustituye su contenido **solo dentro del zip** cuando se indica `NUVIO_CONFIG_FILE` o `--config`.

---

## Funciones del overlay y como obtener cada clave

Todas las funciones devuelven `string`; vacio deshabilita la integracion. El overlay debe declarar las siete funciones (aunque sea devolviendo `""` en las que no se usen); el empaquetador valida que exista `function Config_NuvioServer(`.

| Funcion | Para que sirve en el codigo | Como obtenerla / notas |
| --- | --- | --- |
| `Config_NuvioServer()` | URL base del backend de Nuvio usada como servidor por defecto (`St_IntegDefaults` asigna `integ.nuvioUrl = Config_NuvioServer()`; `ServerTask` la usa para "servidor oficial"). Al iniciar sesion, `Nuvio_Ensure`/`Nuvio_Discover` consulta `<url>/.well-known/nuvio` y descubre `backend_url` y `publishable_key`. **No es una clave secreta**, es una URL de servicio. Sin ella no hay login/sync de cuenta Nuvio por defecto (tambien se puede configurar servidor desde la pagina del celular). | URL de tu propio servicio/backend Nuvio (por ejemplo el servidor self-host o tu despliegue). Debe exponer `/.well-known/nuvio` con `service: "nuvio"`, `backend_url` y `publishable_key`. |
| `Config_NuvioWeb()` | URL base de la web de Nuvio usada para armar `p_redirect_base_url` del login QR (`+ "/link"` o `+ "/tv-login"` en `Account.brs`). **URL de servicio, no clave.** | URL de tu propia web compatible con Nuvio. |
| `Config_TmdbKey()` | Funcion presente por compatibilidad, **sin uso en el codigo actual** (no se consume en `components/`). La clave TMDB real se guarda en `integ.tmdbKey`: se escribe en Ajustes > Integraciones, en la pagina del celular (Cuenta) o llega desde la cuenta Nuvio (`tmdb_settings`). | Dejala en `""`. Si quieres TMDB, crea una API key gratis en [themoviedb.org](https://www.themoviedb.org) y escribela en Ajustes; no la pongas en `Config_TmdbKey` esperando que se aplique. |
| `Config_TraktClientId()` | Client id de la app OAuth de Trakt usada por `Trakt_Code`/`Trakt_Poll` (device flow: `api.trakt.tv/oauth/device/code` y `/oauth/device/token`). | Crea una aplicacion en [trakt.tv/oauth/applications](https://trakt.tv/oauth/applications) con redirect URI `urn:ietf:wg:oauth:2.0:oob`. |
| `Config_TraktClientSecret()` | Client secret de la misma app de Trakt, usado en el intercambio de token. `Trakt_Code` exige ambos (id y secret) no vacios. | Misma app de Trakt que `Config_TraktClientId()`. |
| `Config_SimklClientId()` | Client id de la app de Simkl para el flujo OAuth PIN (`Simkl_Pin`/`Simkl_Poll`). | Crea una app en [simkl.com/settings/developer/](https://simkl.com/settings/developer/). **Ojo:** `components/Account.brs` (`Simkl_Url`) envia `app-name=nuviotv-roku&app-version=2.1`; si registras una app propia con otro nombre, hay que cambiar ese literal en el codigo fuente o Simkl puede rechazar la app. |
| `Config_MdbClientId()` | Client id de la app MDBList usada por el login Device Code (`Mdb_Code` -> `/oauth/device-authorization/` y `Mdb_Poll` -> `/oauth/token/` con grant `device_code`). Sin el, el login QR/dispositivo de MDBList queda deshabilitado; la clave API manual (`integ.mdbKey`) sigue funcionando en Ajustes/pagina del celular. | Crea una app de tipo **Device Code** en [mdblist.com/developer/](https://mdblist.com/developer/). |

### Esqueleto del overlay (sin valores reales)

Rellena cada valor con tus propias credenciales en un archivo fuera de git:

```brightscript
function Config_NuvioServer() as string
    return ""
end function

function Config_NuvioWeb() as string
    return ""
end function

function Config_TmdbKey() as string
    return ""
end function

function Config_TraktClientId() as string
    return ""
end function

function Config_TraktClientSecret() as string
    return ""
end function

function Config_SimklClientId() as string
    return ""
end function

function Config_MdbClientId() as string
    return ""
end function
```

Checklist antes de dar el overlay por bueno para una release publica:

1. Cada credencial fue creada en una cuenta/app propia de Nuviro/fork (no extraida del zip upstream).
2. `Config_NuvioServer()`/`Config_NuvioWeb()` apuntan al servicio propio y `/.well-known/nuvio` responde con `service: "nuvio"`.
3. Trakt tiene redirect URI `urn:ietf:wg:oauth:2.0:oob`; Simkl usa el `client_id` acorde al `app-name` configurado; MDBList es una app Device Code.
4. El archivo esta fuera del repo, con `chmod 600`, y `git status` no muestra `components/Config.brs` modificado.
5. No se pegaron valores reales en `docs/`, `CHANGELOG.md`, issues, commits ni reportes.

---

## Como generar un zip sideload funcional (con overlay local)

`tools/package.mjs` soporta sustituir `components/Config.brs` **unicamente dentro del zip generado**, sin modificar el archivo del worktree:

```bash
NUVIO_CONFIG_FILE="$HOME/.config/nuvio-roku/Config.brs" npm run package:local
```

Opciones equivalentes:

```bash
# Salida personalizada:
NUVIO_CONFIG_FILE="$HOME/.config/nuvio-roku/Config.brs" npm run package:local -- --out dist/nuvio-roku.zip

# Tambien funciona con npm run package (opcional cuando NUVIO_CONFIG_FILE esta definida):
NUVIO_CONFIG_FILE="$HOME/.config/nuvio-roku/Config.brs" npm run package

# Alternativa sin variable de entorno:
node tools/package.mjs --config "$HOME/.config/nuvio-roku/Config.brs" --require-config
```

### Comportamiento y validaciones de seguridad

1. **Con `NUVIO_CONFIG_FILE` definida** (o `--config <ruta>`):
   - Valida que el archivo exista, sea un archivo regular legible, no este vacio y contenga `function Config_NuvioServer(`.
   - Si falta o no es valido, aborta con error (fail-closed) en lugar de generar silenciosamente un zip sin configuracion.
   - Sustituye `components/Config.brs` solo en memoria al armar el zip; el archivo `components/Config.brs` del repo permanece limpio y sin cambios en `git status`.
   - Relee `components/Config.brs` desde el zip generado para confirmar coincidencia exacta byte a byte.
   - **Nunca imprime contenido ni claves** en stdout/stderr; solo reporta `Config overlay: activo (components/Config.brs sustituido, <N> bytes)`.
2. **Sin `NUVIO_CONFIG_FILE`**:
   - `npm run package` y `npm run ci` usan el `components/Config.brs` vacio del repo (comportamiento determinista para CI y tests).
   - `npm run package:local` (`--require-config`) falla explicitamente para evitar sideloadear por error un zip sin configuracion de QR/servicios.

---

## Verificacion automatizada

`tests/run.js` (`checkPackage`) verifica en cada corrida de `npm test` / `npm run ci`:
- Sin `NUVIO_CONFIG_FILE`, `components/Config.brs` dentro del zip coincide byte a byte con el del repositorio.
- Con `NUVIO_CONFIG_FILE` apuntando a un fixture temporal dummy (sin claves reales), `components/Config.brs` dentro del zip coincide con el fixture y ningun token aparece en logs.
- Con `NUVIO_CONFIG_FILE` apuntando a una ruta inexistente, `tools/package.mjs` falla con codigo de salida distinto de cero.

## Notas para la release 0.3.0

- Ver `docs/RELEASE_0.3.0.md` para el checklist completo y comandos de tag/release.
- El nombre **Nuviro** esta confirmado por el owner; el build local de release queda pendiente hasta que el owner cree y entregue el overlay propio de Nuviro (el `Config.brs` local actual no esta certificado como credenciales propias del fork).
- Tras el build final, registrar `sha256sum dist/nuvio-roku.zip` y `stat -c%s dist/nuvio-roku.zip` en las notas/reporte de release, sin publicar el overlay.
