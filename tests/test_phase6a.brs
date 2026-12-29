' Suite unitaria Fase 6A: diagnostico de red, copia de ajustes y merge de layout.
sub main()
    m.global = invalid

    ' ---- NetDiag puro: host sin credenciales ni query ----
    check("host normal", NetDiag_Host("https://cdn.example.com/a/b.ts?token=secret"), "cdn.example.com")
    check("host con credenciales y puerto", NetDiag_Host("https://user:pass@Example.com:8443/path?x=1#frag"), "example.com")
    check("host con arroba en usuario", NetDiag_Host("https://u@mail.com:p@cdn.Example.com:8443/v.mkv?t=1"), "cdn.example.com")
    check("host http", NetDiag_Host("http://127.0.0.1:8888/hlsp/p"), "127.0.0.1")
    check("host vacio", NetDiag_Host(""), "")
    check("host sin esquema", NetDiag_Host("example.com/x"), "example.com")

    ' ---- NetDiag puro: calculo y formato Mbps / ms / bytes ----
    check("mbps 1 Mbps exacto", NetDiag_Mbps(125000&, 1000&), 1.0)
    check("mbps 0 bytes", NetDiag_Mbps(0&, 1000&), 0.0)
    check("mbps 0 ms", NetDiag_Mbps(125000&, 0&), 0.0)
    check("mbps 5MB en 2s", NetDiag_Mbps(5242880&, 2000&), 20.97152)
    check("promedio ms", NetDiag_AvgMs(300, 3), 100)
    check("promedio ms redondea", NetDiag_AvgMs(100, 3), 33)
    check("promedio ms sin muestras", NetDiag_AvgMs(100, 0), 0)
    check("fmt Mbps un decimal", NetDiag_FmtMbps(12.34), "12.3 Mbps")
    check("fmt Mbps redondea", NetDiag_FmtMbps(5.55), "5.6 Mbps")
    check("fmt Mbps cero", NetDiag_FmtMbps(0.0), "0.0 Mbps")
    check("fmt Mbps negativo", NetDiag_FmtMbps(-4.0), "0.0 Mbps")
    check("fmt ms normal", NetDiag_FmtMs(1234), "1234 ms")
    check("fmt ms negativo", NetDiag_FmtMs(-5), "0 ms")
    check("fmt bytes cero", NetDiag_FmtBytes(0&), "0 KB")
    check("fmt bytes KB", NetDiag_FmtBytes(512&), "1 KB")
    check("fmt bytes MB", NetDiag_FmtBytes(1048576&), "1.0 MB")
    check("fmt bytes MB decimal", NetDiag_FmtBytes(2621440&), "2.5 MB")
    check("range 2MB", NetDiag_Range(2097152&), "bytes=0-2097151")
    check("range minimo", NetDiag_Range(0&), "bytes=0-0")

    ' ---- Presupuesto por perfil ----
    low = NetDiag_Budget("low")
    check("budget low internet", low.internetBytes, 2097152&)
    check("budget low stream", low.streamBytes, 2097152&)
    check("budget low rondas", low.latencyRounds, 2)
    normal = NetDiag_Budget("high")
    check("budget normal internet", normal.internetBytes, 5242880&)
    check("budget normal stream", normal.streamBytes, 4194304&)
    check("budget normal rondas", normal.latencyRounds, 3)
    check("budget perfil desconocido usa normal", NetDiag_Budget("").internetBytes, 5242880&)

    ' ---- Cabeceras ----
    hdr = NetDiag_HeaderSplit("Authorization: Bearer abc")
    check("header split nombre", hdr.name, "Authorization")
    check("header split valor", hdr.value, "Bearer abc")
    check("header split invalido", NetDiag_HeaderSplit("sin dos puntos"), invalid)
    check("header split vacio", NetDiag_HeaderSplit(""), invalid)

    ' ---- Layout: toggle siempre backdrop con logo ----
    defaults = St_PlayerDefaults()
    check("default backdrop logo false", defaults.alwaysBackdropLogo, false)
    check("default autoSyncSubs true (5C)", defaults.autoSyncSubs, true)
    check("layout backdrop apagado", Layout_BackdropEnabled({ alwaysBackdropLogo: false }), false)
    check("layout backdrop encendido", Layout_BackdropEnabled({ alwaysBackdropLogo: true }), true)
    check("layout backdrop por defecto", Layout_BackdropEnabled({}), false)
    check("layout backdrop invalido", Layout_BackdropEnabled(invalid), false)

    ' ---- Copia de ajustes: merge de layout y preservacion de datos ajenos ----
    src = {
        homeLayout: "classic"
        posterLabels: true
        alwaysBackdropLogo: true
        accent: "FF5CA8"
        rowSize: 60
        continueWatching: false
        captions: true
        order: ["src-order"]
        hidden: { srcCol: true }
        titles: { x: "y" }
        progress: [{ metaId: "tt1" }]
        watched: { tt1: true }
    }
    dst = {
        order: ["dst-order"]
        hidden: { dstCol: true }
        autoplayMode: "regex"
        customPoster: "https://old/{imdb_id}"
        progress: [{ metaId: "tt2" }]
    }
    merged = Profile_CopyPrefs(src, dst, defaults)
    check("copy homeLayout", merged.homeLayout, "classic")
    check("copy posterLabels", merged.posterLabels, true)
    check("copy alwaysBackdropLogo layout", merged.alwaysBackdropLogo, true)
    check("copy accent", merged.accent, "FF5CA8")
    check("copy rowSize", merged.rowSize, 60)
    check("copy continueWatching", merged.continueWatching, false)
    check("copy captions", merged.captions, true)
    check("copy defaults ausentes", merged.cwStyle, "landscape")
    check("copy defaults subLang", merged.subLang, "system")
    check("copy defaults autoSyncSubs (5C)", merged.autoSyncSubs, true)
    check("copy explicit autoSyncSubs false", Profile_CopyPrefs({ autoSyncSubs: false }, {}, defaults).autoSyncSubs, false)
    check("copy defaults playerStats", merged.playerStats, false)
    check("copy reemplaza autoplayMode", merged.autoplayMode, "manual")
    check("copy reemplaza customPoster", merged.customPoster, "")
    check("copy preserva order destino", merged.order, ["dst-order"])
    check("copy preserva hidden destino", merged.hidden, { dstCol: true })
    check("copy no copia order origen", merged.order[0], "dst-order")
    check("copy no copia progreso origen", merged.progress.Count(), 1)
    check("copy no copia watched origen", merged.DoesExist("watched"), false)
    check("copy no copia extra origen", merged.DoesExist("extra"), false)
    check("copy no agrega mdbKey a destino", dst.DoesExist("mdbKey"), false)
    merged.order[0] = "mutado"
    check("copy profunda destino intacto", dst.order[0], "dst-order")

    ' Si el origen nunca toca el toggle, se copia su valor efectivo (default false)
    srcNoToggle = { homeLayout: "grid" }
    dstWithToggle = { alwaysBackdropLogo: true, hidden: { a: true } }
    mergedDefault = Profile_CopyPrefs(srcNoToggle, dstWithToggle, defaults)
    check("copy sin toggle usa default", mergedDefault.alwaysBackdropLogo, false)
    check("copy conserva hidden destino", mergedDefault.hidden, { a: true })
    mergedMissing = Profile_CopyPrefs(invalid, { alwaysBackdropLogo: true }, defaults)
    check("copy origen invalido usa default", mergedMissing.alwaysBackdropLogo, false)
    check("copy defaults homeLayout", mergedMissing.homeLayout, "modern")

    ' ---- Claves API: solo faltantes, sin tokens ni sobrescritura ----
    srcInteg = {
        tmdbKey: "tmdb-src"
        mdbKey: "mdb-src"
        torboxKey: "tb-src"
        premiumizeKey: ""
        realdebridKey: "rd-src"
        mdbAccess: "mdb-access-src"
        mdbRefresh: "mdb-refresh-src"
        traktToken: "trakt-src"
        simklToken: "simkl-src"
        mdbShow: { imdb: true }
    }
    dstInteg = {
        tmdbKey: "tmdb-dst"
        mdbKey: ""
        torboxKey: "  "
        traktToken: "trakt-dst"
        mdbShow: { imdb: false }
    }
    apiMerged = Profile_CopyApiKeys(srcInteg, dstInteg)
    check("api existente no se sobrescribe", apiMerged.tmdbKey, "tmdb-dst")
    check("api faltante se copia", apiMerged.mdbKey, "mdb-src")
    check("api faltante con espacios se copia", apiMerged.torboxKey, "tb-src")
    check("api realdebrid faltante se copia", apiMerged.realdebridKey, "rd-src")
    check("api premiumize vacio no se copia", apiMerged.DoesExist("premiumizeKey"), false)
    check("api no copia mdbAccess", apiMerged.DoesExist("mdbAccess"), false)
    check("api no copia mdbRefresh", apiMerged.DoesExist("mdbRefresh"), false)
    check("api no copia traktToken destino intacto", apiMerged.traktToken, "trakt-dst")
    check("api no copia simklToken", apiMerged.DoesExist("simklToken"), false)
    check("api conserva mdbShow destino", apiMerged.mdbShow, { imdb: false })
    check("api no muta destino", dstInteg.mdbKey, "")
    apiFromNone = Profile_CopyApiKeys(srcInteg, invalid)
    check("api destino vacio copia faltantes", apiFromNone.tmdbKey, "tmdb-src")
    check("api destino vacio sin tokens", apiFromNone.DoesExist("traktToken"), false)
    apiMissing = Profile_CopyApiKeys(invalid, dstInteg)
    check("api origen invalido conserva destino", apiMissing.tmdbKey, "tmdb-dst")

    ' ---- Ultimo stream: saneamiento de headers y URL ----
    headers = St_LastStreamCleanHeaders(["X-Test: 1", "Authorization: Bearer x", "sin-dos-puntos", "", 123, "Bad" + Chr(10) + "Header: y"])
    check("headers validos", headers.Count(), 3)
    check("headers primero", headers[0], "X-Test: 1")
    check("headers segundo", headers[1], "Authorization: Bearer x")
    check("headers limpia salto de linea", headers[2], "Bad Header: y")
    many = []
    for i = 1 to 30
        many.Push("X-H" + i.ToStr() + ": v")
    end for
    check("headers maximo 24", St_LastStreamCleanHeaders(many).Count(), 24)
    check("headers no array", St_LastStreamCleanHeaders("x").Count(), 0)
    last = St_LastStreamFrom("https://cdn.example.com/video.m3u8?token=secret", ["X-Test: 1"])
    check("last stream host seguro", last.host, "cdn.example.com")
    check("last stream conserva url para prueba", Left(last.url, 8), "https://")
    check("last stream headers", last.headers, ["X-Test: 1"])
    check("last stream invalido ftp", St_LastStreamFrom("ftp://x/y", []), invalid)
    check("last stream invalido vacio", St_LastStreamFrom("", []), invalid)
    check("last stream invalido sin host", St_LastStreamFrom("https:///path", []), invalid)
    check("lastStream es St_HotFile async", St_HotFile("lastStream"), true)
    check("api vacio sin cambios no agrega claves", Profile_CopyApiKeys({}, invalid).Count(), 0)

    finish()
end sub
