# Configuracion de Release Local (`components/Config.brs`)

## Por que `components/Config.brs` esta vacio en git

En el repositorio fuente (`JoshRob297/nuvio-roku` y el repo upstream `Esmequiinn/NuvioTVSmart-Roku`), `components/Config.brs` contiene todas las funciones (`Config_NuvioServer`, `Config_NuvioWeb`, `Config_TmdbKey`, `Config_TraktClientId`, `Config_TraktClientSecret`, `Config_SimklClientId`, `Config_MdbClientId`) devolviendo `""`.

Esto permite ejecutar CI, `bsc`, `bslint` y pruebas unitarias sin secretos ni credenciales en el historial de git. **Nunca se debe commitear un `components/Config.brs` poblado con claves o endpoints privados al repositorio ni al upstream.**

Para desarrollo local y pruebas en una Roku TV fisica (por ejemplo, inicio de sesion por QR de Nuvio, metadatos TMDB e integraciones), la fuente publica de esa configuracion es el `components/Config.brs` incluido dentro del zip oficial de release upstream (p. ej. `v0.2.2`), guardado fuera del repositorio con permisos restrictivos (`chmod 600`):

```text
/home/sistver/.config/nuvio-roku/Config.brs
```

---

## Como generar un zip sideload funcional (con overlay local)

`tools/package.mjs` soporta sustituir `components/Config.brs` **unicamente dentro del zip generado**, sin modificar el archivo del worktree:

```bash
NUVIO_CONFIG_FILE=/home/sistver/.config/nuvio-roku/Config.brs npm run package:local
```

Opciones equivalentes:

```bash
# Salida personalizada:
NUVIO_CONFIG_FILE=/home/sistver/.config/nuvio-roku/Config.brs npm run package:local -- --out dist/nuvio-roku-tv.zip

# Tambien funciona con npm run package (opcional cuando NUVIO_CONFIG_FILE esta definida):
NUVIO_CONFIG_FILE=/home/sistver/.config/nuvio-roku/Config.brs npm run package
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
