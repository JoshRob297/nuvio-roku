' Suite unitaria de components/Store.brs: funciones puras (sin registro ni disco).
sub main()
    ' Store consulta m.global con hasField(); con m.global invalid evita el node real.
    m.global = invalid

    ' ---- Normalizacion de URLs de addons ----
    check("normalize stremio manifest query", St_NormalizeUrl("stremio://a.com/x/manifest.json?k=1"), "https://a.com/x?k=1")
    check("normalize quita manifest", St_NormalizeUrl("https://example.com/manifest.json"), "https://example.com")
    check("normalize agrega esquema y quita slash", St_NormalizeUrl("example.com/addon/"), "https://example.com/addon")
    check("normalize limpia espacios y barras", St_NormalizeUrl("  http://localhost:7000///  "), "http://localhost:7000")
    check("normalize conserva query", St_NormalizeUrl("https://a.com/x?k=1&j=2"), "https://a.com/x?k=1&j=2")
    check("normalize esquema con query", St_NormalizeUrl("http://a.com?k=1"), "http://a.com?k=1")
    check("normalize sin esquema con query", St_NormalizeUrl("a.com/x?k=1"), "https://a.com/x?k=1")
    check("normalize quita manifest mayusculas", St_NormalizeUrl("https://a.com/MANIFEST.JSON"), "https://a.com")
    check("normalize vacio", St_NormalizeUrl("   "), "")
    check("normalize invalido", St_NormalizeUrl(123), "")
    check("normalize null", St_NormalizeUrl(invalid), "")

    ' ---- Claves grandes / colores / constantes ----
    check("big library", St_Big("library_abc"), true)
    check("big progress", St_Big("progress_abc"), true)
    check("big libops", St_Big("libops_abc"), true)
    check("big normal", St_Big("settings"), false)
    check("big prefijo incompleto", St_Big("library"), false)
    check("big vacio", St_Big(""), false)

    check("hex color corto", St_HexColor("#abc"), "AABBCC")
    check("hex color sin numeral", St_HexColor("a1b2c3"), "A1B2C3")
    check("hex color con espacios", St_HexColor("  #ff00aa  "), "FF00AA")
    check("hex color largo invalido", St_HexColor("#1234567"), "")
    check("hex color corto invalido", St_HexColor("#12345"), "")
    check("hex color basura", St_HexColor("xyz"), "")
    check("hex color vacio", St_HexColor(""), "")

    check("row sizes", St_RowSizes(), [20, 40, 60, 100])
    colors = St_ProfileColors()
    check("profile colors cantidad", colors.Count(), 8)
    check("profile colors primero", colors[0], "7C4DFF")
    check("profile colors ultimo", colors[7], "F2C94C")
    custom = St_CustomColors()
    check("custom colors cantidad", custom.Count(), 18)
    check("custom colors primero", custom[0], "B75AFF")
    check("custom colors ultimo", custom[17], "F5F5F5")
    uiColors = St_Colors()
    check("ui colors cantidad", uiColors.Count(), 7)
    check("ui colors primero", uiColors[0], { name: "Morado", hex: "7C5CFF" })
    check("ui colors segundo", uiColors[1], { name: "Azul", hex: "3D8BFF" })
    check("ui color name conocido", St_ColorName("7c5cff"), "Morado")
    check("ui color name desconocido", St_ColorName("123456"), "Personalizado  #123456")

    ' ---- Copia / perfiles / integraciones ----
    orig = [{ a: 1 }, { b: 2 }]
    copy = St_CopyList(orig)
    check("copy list igualdad inicial", copy, [{ a: 1 }, { b: 2 }])
    copy[0].a = 9
    copy.Push({ c: 3 })
    check("copy list original intacto", orig, [{ a: 1 }, { b: 2 }])
    check("copy list copia modificada", copy, [{ a: 9 }, { b: 2 }, { c: 3 }])
    check("copy list vacio", St_CopyList([]), [])
    profiles = [{ id: "p1", name: "Uno" }, { id: "p2", name: "Dos" }]
    check("profile index primero", St_ProfileIndex(profiles, "p1"), 0)
    check("profile index segundo", St_ProfileIndex(profiles, "p2"), 1)
    check("profile index ausente", St_ProfileIndex(profiles, "p9"), -1)
    check("profile index vacio", St_ProfileIndex([], "p1"), -1)

    copyKeys = St_IntegCopyKeys()
    check("integ copy keys cantidad", copyKeys.Count(), 11)
    check("integ copy keys primero", copyKeys[0], "tmdbKey")
    check("integ copy keys ultimo", copyKeys[10], "debridPick")
    profileKeys = St_IntegProfileKeys()
    check("integ profile keys incluye copia", profileKeys.Count() > 20, true)
    check("integ profile keys primero", profileKeys[0], "mdbKey")
    check("integ es profile torbox", St_IntegIsProfile("torboxKey"), true)
    check("integ es profile case-insensitive", St_IntegIsProfile("TORBOXKEY"), true)
    check("integ es profile mdb", St_IntegIsProfile("mdbKey"), true)
    check("integ es profile desconocido", St_IntegIsProfile("noExiste"), false)

    ' ---- Defaults / clamps / paths ----
    defaults = St_PlayerDefaults()
    check("defaults tipo AA", type(defaults), "roAssociativeArray")
    check("defaults audioSafe", defaults.audioSafe, true)
    check("defaults stereoOnly", defaults.stereoOnly, false)
    check("defaults autoplayMode", defaults.autoplayMode, "manual")
    check("defaults autoplayTimeout", defaults.autoplayTimeout, 3)
    check("defaults autoplayAddons array", defaults.autoplayAddons, [])
    check("defaults homeLayout", defaults.homeLayout, "modern")
    check("defaults nextPct", defaults.nextPct, 99)
    check("defaults subSize", defaults.subSize, "normal")
    check("defaults failoverCount", defaults.failoverCount, 2)
    check("defaults clock24", defaults.clock24, false)

    check("subdelay clamp normal", St_SubDelayClamp(5000), 5000)
    check("subdelay clamp max", St_SubDelayClamp(200000), 180000)
    check("subdelay clamp min", St_SubDelayClamp(-200000), -180000)
    check("subdelay clamp dentro", St_SubDelayClamp(-5), -5)
    check("file paths", St_FilePaths("prefs_p1"), ["cachefs:/prefs_p1.json", "tmp:/prefs_p1.json"])
    check("index ready false sin global", St_IndexReady(), false)
    check("file indexed vacio sin global", St_FileIndexed("reg_settings"), "")

    ' ---- Indice de archivos: merge puro de acks de tareas ----
    base = { progress_p1: "tmp:/progress_p1.json", watched_p1: "cachefs:/watched_p1.json" }
    added = St_IndexMerge(base, { progress_p1: "cachefs:/progress_p1.json", progdel_p1: "cachefs:/progdel_p1.json" })
    check("index merge changed true", added.changed, true)
    check("index merge actualiza ruta", added.files["progress_p1"], "cachefs:/progress_p1.json")
    check("index merge agrega nueva", added.files["progdel_p1"], "cachefs:/progdel_p1.json")
    check("index merge conserva existente", added.files["watched_p1"], "cachefs:/watched_p1.json")
    check("index merge no muta origen", base["progress_p1"], "tmp:/progress_p1.json")
    removed = St_IndexMerge(added.files, { progdel_p1: "" })
    check("index merge borra ruta", removed.files.DoesExist("progdel_p1"), false)
    check("index merge borra changed", removed.changed, true)
    same = St_IndexMerge(base, { progress_p1: "tmp:/progress_p1.json" })
    check("index merge sin cambios", same.changed, false)
    missing = St_IndexMerge(base, { ausente: "" })
    check("index merge borrar ausente no cambia", missing.changed, false)
    dirty = St_IdxTake()
    check("index dirty take inicial", dirty, {})

    finish()
end sub
