# Nuviro

[English](README.md) · **Español**

Nuviro es un **fork no oficial de Nuvio TV para Roku**, enfocado en rendimiento nativo desde Roku de gama baja hasta Roku potentes. Está basado en [Esmequiinn/NuvioTVSmart-Roku](https://github.com/Esmequiinn/NuvioTVSmart-Roku) y [Nuvio](https://github.com/NuvioMedia).

Versión actual: **0.3.0** (2026-12-29). Repositorio: [JoshRob297/nuvio-roku](https://github.com/JoshRob297/nuvio-roku). "Nuviro" es el nombre de producto provisional de este fork; el repositorio y el paquete siguen llamándose `nuvio-roku`.

> **Sin afiliación con Nuvio, NuvioMedia ni Roku.** Nuviro es un fork comunitario independiente. No está respaldado ni conectado con el equipo de Nuvio, NuvioMedia ni Roku. Los nombres y logos de Nuvio y Nuvio TV pertenecen a sus dueños. El canal no aloja, guarda ni distribuye contenido: todo viene de addons y servicios que tú configuras.
>
> **Licencia: GPL-3.0.** El código fuente correspondiente a los builds publicados es este repositorio (ver [LICENSE](LICENSE)). El copyright y la atribución del upstream pertenecen a los autores y colaboradores de NuvioTVSmart-Roku/Nuvio.
>
> **Solo edición sideload.** Nuviro se distribuye como zip de modo desarrollador de Roku; no existe una ficha de Nuviro en la tienda de canales de Roku. Si alguna vez se publica una edición de tienda, debe ser la edición normal sin funciones IPTV ni P2P; las ediciones IPTV son solo para sideload. El canal no incluye cliente P2P: los enlaces torrent/magnet solo se reproducen si ya están en caché en tu cuenta de TorBox o Premiumize.

Nuviro conserva la experiencia estilo Nuvio con addons (catálogos, metadatos, fuentes, subtítulos, biblioteca, Seguir viendo, perfiles, Trakt/Simkl/MDBList, página de configuración desde el celular y edición IPTV opcional por sideload) y agrega el trabajo de ingeniería descrito abajo.

## Qué agrega Nuviro sobre el upstream 0.2.2

### Rendimiento y arquitectura

- **Shell perezosa y 0 `<Video>` al arranque**: pantallas, overlays y reproductor se crean bajo demanda; `MainScene.xml` baja de 33 a 16 scripts y el `<Video>` del reproductor se crea al iniciar la reproducción. No quedan etiquetas `<Video>` en el XML de componentes.
- **Store y red asíncronos**: las escrituras calientes pasan por `StoreWriteTask` y el progreso por `ProgressSaveTask`, sin `Flush()` sincrónico en el hilo de render; HTTP unificado con cancelación y cachés SWR para manifests y catálogos del inicio; las fuentes y resultados debrid se emiten de forma incremental.
- **`DeviceProfile` low/mid/high**: detección de capacidades de códecs/pantalla fail-closed, override manual de rendimiento, tamaños de imagen adaptativos, presupuestos de red y degradación proactiva ante presión de memoria.
- **Sin tormenta `uiAct`**: el foco ya no escribe un campo global a frecuencia de animación; las tarjetas de póster evitan el pase de máscara por tarjeta y la carga de GIF queda acotada.
- **Snapshot IPTV del inicio**: las filas de canales IPTV en Home se leen de una caché compacta escrita por una Task, manteniendo `LiveScreen` perezosa.
- **i18n particionado**: los componentes secundarios reciben solo las claves que usan en lugar de una copia completa del diccionario.

### Memoria y texturas Hero (Fase 7)

- Las texturas de Hero, fondos y artes grandes se limitan con `limitSize`: 960x540 en `low`, 1280x720 en `mid` y hasta 1920x1080 en `high`.
- Se liberan artes ocultos, cachés, tareas y observadores al cerrar Detalles/Reproductor, cambiar de episodio, salir de páginas ocultas o recibir un `memory warning`; el Hero de Home se restaura al volver.
- Las tareas de scrobble stop pueden terminar después de descargar el reproductor en lugar de cortarse a mitad de la petición.

### Subtítulos

- **Delay por video y por URL de subtítulo**: el desfase manual queda ligado a la pista concreta, se reinicia al cambiar de pista e ignora desfases viejos de otra URL.
- **AutoSync de subtítulos externos**: el timing se estima por actividad temporal (sin usar texto ni idioma) contra la pista de texto embebida en MKV/WebM o MP4/MOV progresivo, con peticiones HTTP Range en una Task de fondo. Soporta offset constante y corrección de drift/fps, con gates estrictos de confianza, cancelación y caché de 30 días.
- **Render propio de subtítulos embebidos de texto (opt-in)**: pistas de texto MKV/WebM (`S_TEXT/UTF8`, ASS/SSA, WebVTT) y MP4 progresivo (`tx3g`, `wvtt`) se pueden dibujar con la capa propia de Nuviro, con fallback al render nativo de Roku. El toggle viene apagado por defecto (experimental).
- **Preferencias de audio y subtítulo por título**: cada perfil recuerda la última elección manual de audio y subtítulo (incluido subtítulos apagados) para hasta 300 títulos, la restaura al reabrir y ofrece "Olvidar preferencias de este título".
- **Fixes de sincronía 5B**: persistencia de offset por video+URL, limpieza de pista nativa obsoleta al cambiar de fuente, cancelación de tareas de subtítulos huérfanas y tick de 0.1 s solo mientras hay subtítulo externo activo.

### Capítulos y skip derivado

- Los capítulos del contenedor se parsean desde MKV/WebM (`Chapters`) y MP4/MOV (`chpl`) en una tarea ligera, se cachean por URL base y se muestran en un panel con el capítulo actual resaltado.
- Los intervalos de skip derivados (intro/resumen/créditos/outro) se clasifican y combinan con los segmentos de introdb/AniSkip respetando la prioridad del upstream.

### Paridad Nuvio y calidad de vida

- **Diagnóstico de red** en Ajustes: latencia y velocidad de descarga a internet, más TTFB/velocidad contra el último stream reproducido, con cancelación y presupuestos de bytes/tiempo por perfil.
- **Copiar ajustes a otro perfil**: clona las preferencias de un perfil a otro.
- **Siempre backdrop con logo en pósters horizontales**.
- **"¿Sigues viendo?"**: cuenta regresiva de 60 segundos que se reinicia al navegar con el control y cierra el reproductor de forma segura al agotarse.
- **Mejoras de "Seguir viendo" / Next up**: la fila de Seguir viendo se refresca de forma incremental y por perfil, y Next up usa la lista de episodios en caché antes de caer a Cinemeta.

### Mapeo de episodios Trakt (MVP Fase 6D-1)

- Núcleo puro de mapeo de episodios (`EpisodeMap`) con coincidencia por título, fecha de emisión, mismo número, ancla e índice, más cachés compactas por dispositivo (`episodes_cache`, `epmap_cache`).
- Las escrituras Trakt (scrobble, marcar visto/no visto) y lecturas (progreso de reproducción, historial, Next up) traducen entre numeración del addon y numeración de Trakt para anime partido/absoluto y temporadas reordenadas; las coincidencias dudosas solo por `index` se rechazan en escrituras (fail-closed) y solo se mapea Trakt.
- Presupuesto por refresco: 2 series nuevas en `low`, 3 en `mid`/`high`.

### Limitaciones conocidas

- **AutoSync** solo funciona con fuentes HTTP directas y seekables que respondan `206` + `Content-Range`. Se rechazan HLS/DASH, fuentes `.ts` por pipe, proxies localhost y subtítulos bitmap. Los MKV sin cues de referencia caen a un escaneo acotado de clusters y pueden informar no disponible. AutoSync depende de que la pista embebida de referencia sea suficientemente parecida al subtítulo externo.
- **Render propio de subtítulos embebidos** es experimental y opt-in. Las películas MKV/MP4 largas pueden agotar el presupuesto de peticiones/bytes del perfil `low` y caer al render nativo. No se soportan MP4 fragmentado (`moof`/`mvex`), PGS/VobSub ni otros formatos bitmap; el estilo ASS se reduce a texto plano con saltos de línea.
- **Mapeo de episodios** cubre solo Trakt por ahora. El mapeo MDBList/TMDB (incluidas calificaciones) y Simkl está planificado como Fase 6D-2/6D-3. Las series de más de 1,000 episodios se omiten; las coincidencias solo por `index` no se escriben en Trakt.
- **Aún no hay benchmark A/B publicado.** El CI valida lógica pura con mocks y gates estáticos, y algunas pruebas de memoria/logs se hicieron en un solo Roku TV 720p; el comportamiento SceneGraph, los servicios de red reales y la reproducción todavía requieren validación en dispositivos físicos.
- **El branding está en transición**: el título del manifest es Nuviro, pero algunos textos y traducciones dentro de la app siguen diciendo "Nuvio TV" por compatibilidad con el upstream.
- Siguen aplicando los límites del hardware Roku: solo se reproducen enlaces HTTP directos, los códecs dependen del modelo de Roku, HEVC/4K/HDR requieren hardware capaz y Roku no puede mostrar emojis.

## Instalación (sideload)

Nuviro se instala con el Modo Desarrollador de Roku. El zip de release se publica en la página de [Releases](https://github.com/JoshRob297/nuvio-roku/releases) del fork cuando se corta la release.

1. Descarga `nuvio-roku.zip` desde la página de Releases del fork. No lo descomprimas.
2. Con el control del Roku presiona `Inicio` x3, `Arriba` x2, `Derecha`, `Izquierda`, `Derecha`, `Izquierda`, `Derecha`. Acepta el acuerdo de desarrollador, define una contraseña y deja que el Roku se reinicie. Anota la IP del Roku.
3. En una computadora o celular conectado al mismo Wi-Fi, abre `http://IP_DE_TU_ROKU`, entra como `rokudev` con tu contraseña.
4. Elige **Upload**, selecciona el zip y pulsa **Install with zip** (o usa la app Roku Installer / `plugin_install` con el zip de modo desarrollador).
5. Para actualizar, repite los pasos 3 y 4 con el zip nuevo. Los perfiles y addons se conservan.

Solo se puede tener un canal de modo desarrollador instalado a la vez. El canal aparece en el inicio del Roku como **Nuviro**.

### Generar un zip local para sideload

El repositorio no incluye claves reales. `components/Config.brs` en git está vacío a propósito (478 bytes). La herramienta de empaquetado puede sustituirlo solo dentro del zip generado con un overlay local:

```bash
npm ci --ignore-scripts
NUVIO_CONFIG_FILE=/home/sistver/.config/nuvio-roku/Config.brs npm run package:local
```

La salida es `dist/nuvio-roku.zip` (ignorado por git). `package:local` falla de forma cerrada si `NUVIO_CONFIG_FILE` falta, está vacío o es inválido, y nunca imprime el contenido del overlay. Ver [docs/RELEASE_CONFIG.md](docs/RELEASE_CONFIG.md). Las ediciones IPTV siguen siendo solo sideload: agrega `edition=iptv` (y opcionalmente `lite=1`) a `manifest` antes de empaquetar; nunca las habilites para una edición de tienda.

## Claves propias (Config.brs)

Los builds públicos de Nuviro deben usar credenciales propias del fork/dueño, no las credenciales del upstream Nuvio. Las claves viven en un overlay local **fuera de git**, por ejemplo:

```text
/home/sistver/.config/nuvio-roku/Config.brs
```

Usa `chmod 600` en ese archivo y pásalo con `NUVIO_CONFIG_FILE` (o `--config`). Nunca lo commitees, nunca pegues valores de claves en logs o issues y mantén vacío `components/Config.brs` del repositorio.

El overlay debe definir estas funciones globales (todas devuelven string; vacío significa deshabilitado):

| Función | Para qué sirve | Cómo obtenerla |
| --- | --- | --- |
| `Config_NuvioServer()` | URL base del servicio backend de Nuvio usado por defecto para el inicio de sesión/sincronización de cuenta. No es una clave secreta. Nuviro descubre `backend_url` y `publishable_key` consultando `<url>/.well-known/nuvio`. | La URL de tu propio servidor/servicio compatible con Nuvio (o déjala vacía para configurar un servidor desde la página del celular). |
| `Config_NuvioWeb()` | URL base de la web de Nuvio usada para armar las rutas de redirección del login QR (`/link`, `/tv-login`). URL de servicio, no clave. | Tu propia URL web compatible con Nuvio. |
| `Config_TmdbKey()` | Existe por compatibilidad pero **el código actual no la usa**. La clave de TMDB se escribe en Ajustes > Integraciones, en la página del celular o se sincroniza desde la cuenta Nuvio a `integ.tmdbKey`. | Déjala vacía; obtén una clave gratuita de TMDB en [themoviedb.org](https://www.themoviedb.org) y escríbela en Ajustes si la necesitas. |
| `Config_TraktClientId()` | Client id OAuth de Trakt para el login por código de dispositivo (`api.trakt.tv/oauth/device/code`). | Crea una app en [trakt.tv/oauth/applications](https://trakt.tv/oauth/applications) con redirect URI `urn:ietf:wg:oauth:2.0:oob`. |
| `Config_TraktClientSecret()` | Client secret OAuth de Trakt usado al intercambiar el token. Se requieren ambos valores de Trakt para poder iniciar sesión. | La misma app de Trakt que `Config_TraktClientId()`. |
| `Config_SimklClientId()` | Client id del flujo OAuth PIN de Simkl. | Crea una app en [simkl.com/settings/developer/](https://simkl.com/settings/developer/). Ojo: `components/Account.brs` envía `app-name=nuviotv-roku`; cambia ese literal si registras tu propia app de Simkl. |
| `Config_MdbClientId()` | Client id OAuth de MDBList para el login Device Code (`/oauth/device-authorization/` + token con device_code). Necesario para login QR/dispositivo; una clave de API de MDBList se puede seguir escribiendo a mano en Ajustes. | Crea una app Device Code en [mdblist.com/developer/](https://mdblist.com/developer/). |

**Nota de seguridad:** un zip de canal Roku es código cliente. Cualquier valor de `Config.brs` (incluidos client secrets de Trakt/Simkl/MDBList) se puede extraer del zip u observar en el tráfico; es identificación de cliente, no cifrado. Nunca pongas secretos de servidor en el canal y rota las credenciales si un build las filtra.

## Compilar y probar

Requisitos: Node 22+ y npm 10+ (probado localmente con Node 26.1.0 / npm 11.13.0).

```bash
# Instalar dependencias fijadas sin ejecutar scripts de ciclo de vida
npm ci --ignore-scripts

# CI completo sin overlay ni secretos
unset NUVIO_CONFIG_FILE
npm run ci

# Zip local para sideload con tu overlay propio
NUVIO_CONFIG_FILE=/home/sistver/.config/nuvio-roku/Config.brs npm run package:local
```

`npm run ci` ejecuta `bsc` (0 errores), el gate `BS1140` (0 errores), `bslint` (0 errores, 27 avisos de estilo preexistentes), validaciones estáticas y todas las suites `brs-node`, y luego arma el zip con el `Config.brs` del repositorio.

Base actual para 0.3.0:

- **28 suites, 2,265 verificaciones, 0 fallos** (lógica pura con mocks, no requiere hardware Roku).
- Gates estáticos: 11 locales con 1,395 claves consistentes, 54 componentes XML con 0 colisiones de id, 0 etiquetas `<Video>` en XML, 0 referencias `uiAct`, 0 `Flush()` fuera de `Store.brs`, `MainScene.xml` con 16 scripts.
- Paquete: **1,435,592 bytes (1.37 MiB), 381 archivos**, límite 4 MiB, `Config.brs` del repo vacío (478 bytes). Un zip de release con overlay pesa un poco más porque embebe el `Config.brs` local.

Más detalles: [docs/CI_TESTING.md](docs/CI_TESTING.md), [docs/RELEASE_CONFIG.md](docs/RELEASE_CONFIG.md), [docs/RELEASE_0.3.0.md](docs/RELEASE_0.3.0.md).

## Créditos y licencia

- Canal Roku upstream: [Esmequiinn/NuvioTVSmart-Roku](https://github.com/Esmequiinn/NuvioTVSmart-Roku), basado en [Nuvio](https://github.com/NuvioMedia) y [NuvioMedia/NuvioTVSmart](https://github.com/NuvioMedia/NuvioTVSmart). Los nombres y logos de Nuvio pertenecen a sus dueños.
- Colaboradores del canal Roku upstream incluyen a [@BenedettiLucca](https://github.com/BenedettiLucca), [@JoshRob297](https://github.com/JoshRob297), [@Tvpstone](https://github.com/Tvpstone) y [@mackay508](https://github.com/mackay508).
- Agregados del fork Nuviro (Fases 0-7 y 6D-1): arquitectura perezosa/rendimiento, trabajo de memoria y texturas Hero, sincronía/render de subtítulos, capítulos, ítems de paridad Nuvio y mapeo de episodios Trakt.
- Con licencia [GNU General Public License v3.0](LICENSE). El código fuente de los builds publicados es este repositorio; la redistribución debe conservar la licencia y la atribución.
