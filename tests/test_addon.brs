' Suite unitaria de components/Addon.brs con red y store simulados.
sub main()
    m.global = { i18n: {} }
    mockReset()

    ' ---- Addon_Name ----
    check("nombre presente", Addon_Name({ name: "  Mi Addon  " }, "base"), "Mi Addon")
    check("nombre ausente usa base", Addon_Name({}, "base"), "base")
    check("nombre vacio usa base", Addon_Name({ name: "   " }, "base"), "base")
    check("nombre no-string usa base", Addon_Name({ name: 123 }, "base"), "base")

    ' ---- Addon_RequiresExtra ----
    check("extraRequired con item", Addon_RequiresExtra({ extraRequired: ["genre"] }), true)
    check("extraRequired vacio", Addon_RequiresExtra({ extraRequired: [] }), false)
    check("extra con isRequired true", Addon_RequiresExtra({ extra: [{ name: "search", isRequired: true }] }), true)
    check("extra con isRequired false", Addon_RequiresExtra({ extra: [{ name: "genre", isRequired: false }] }), false)
    check("extra con isRequired string no cuenta", Addon_RequiresExtra({ extra: [{ name: "genre", isRequired: "true" }] }), false)
    check("sin extra", Addon_RequiresExtra({}), false)
    check("extra no-array", Addon_RequiresExtra({ extra: "x" }), false)

    ' ---- Addon_Supports ----
    man = { resources: ["stream"], types: ["movie"], idPrefixes: ["tt"] }
    check("soporta recurso simple", Addon_Supports(man, "stream", "movie", "tt12345"), true)
    check("rechaza prefijo distinto", Addon_Supports(man, "stream", "movie", "kitsu:99"), false)
    check("rechaza tipo distinto", Addon_Supports(man, "stream", "series", "tt12345"), false)
    check("rechaza recurso ausente", Addon_Supports(man, "catalog", "movie", "tt1"), false)
    check("manifest sin resources", Addon_Supports({ types: ["movie"] }, "stream", "movie", "tt1"), false)

    detailed = {
        resources: [
            "catalog",
            { name: "stream", types: ["movie", "series"], idPrefixes: ["tt", "kitsu:"] }
        ],
        types: ["movie"],
        idPrefixes: ["tt"]
    }
    check("recurso objeto tipo movie", Addon_Supports(detailed, "stream", "movie", "tt1"), true)
    check("recurso objeto tipo series", Addon_Supports(detailed, "stream", "series", "kitsu:2"), true)
    check("recurso objeto prefijo", Addon_Supports(detailed, "stream", "series", "tt9"), true)
    check("recurso objeto prefijo rechazado", Addon_Supports(detailed, "stream", "series", "imdb:9"), false)
    check("recurso cadena hereda manifest", Addon_Supports(detailed, "catalog", "movie", "tt1"), true)
    check("recurso cadena hereda rechazo tipo", Addon_Supports(detailed, "catalog", "series", "tt1"), false)

    openTypes = { resources: [{ name: "stream", types: [] }], types: ["movie"], idPrefixes: [] }
    check("types vacio no restringe", Addon_Supports(openTypes, "stream", "series", "cualquiera"), true)
    check("idPrefixes vacio no restringe", Addon_Supports({ resources: [{ name: "stream" }], types: ["movie"] }, "stream", "movie", "xyz"), true)
    check("types no-array usa manifest", Addon_Supports({ resources: [{ name: "stream", types: "movie" }], types: ["movie"], idPrefixes: ["tt"] }, "stream", "movie", "tt1"), true)
    check("prefijo exacto sin resto", Addon_Supports({ resources: ["stream"], idPrefixes: ["tt"] }, "stream", "movie", "tt"), true)
    check("prefijo no coincide a mitad", Addon_Supports({ resources: ["stream"], idPrefixes: ["tt"] }, "stream", "movie", "xtt"), false)

    ' ---- Addon_Url / ResourceUrl / ExtraUrl ----
    check("url base limpia barras", Addon_Url("https://a.com///", "/catalog/movie/top.json"), "https://a.com/catalog/movie/top.json")
    check("url base quita manifest", Addon_Url("https://a.com/manifest.json", "/stream/movie/tt1.json"), "https://a.com/stream/movie/tt1.json")
    check("url conserva query", Addon_Url("https://a.com/x?token=abc", "/stream/movie/tt1.json"), "https://a.com/x/stream/movie/tt1.json?token=abc")
    check("url manifest con query", Addon_Url("https://a.com/manifest.json?k=1", "/catalog/movie/x.json"), "https://a.com/catalog/movie/x.json?k=1")
    check("resource url encodea", Addon_ResourceUrl("https://a.com", "catalog", "movie", "tt 1/x"), "https://a.com/catalog/movie/tt%201%2Fx.json")
    check("extra url", Addon_ExtraUrl("https://a.com", "stream", "series", "tt2", "video"), "https://a.com/stream/series/tt2/video.json")
    check("extra vacio usa resource", Addon_ExtraUrl("https://a.com", "stream", "series", "tt2", ""), "https://a.com/stream/series/tt2.json")

    ' ---- Addon_SearchCatalogs ----
    search = Addon_SearchCatalogs({
        catalogs: [
            { id: "c1", type: "movie", name: "Films", extraSupported: ["search"] },
            { id: "c2", type: "series", name: "Shows", extra: [{ name: "search" }] },
            { id: "c3", type: "movie", name: "Blocked", extra: [{ name: "genre", isRequired: true }], extraSupported: ["search"] },
            { id: "c4", type: "movie", name: "Blocked2", extraSupported: ["search"], extraRequired: ["genre"] },
            { id: "c5", type: "movie", name: "NoSearch", extraRequired: ["search"] },
            "basura",
            { type: "movie", name: "SinId", extraSupported: ["search"] },
            { id: "c6", type: "movie", extraSupported: ["search"] }
        ]
    })
    check("catalogo buscable por extraSupported", search[0], { kind: "movie", id: "c1", name: "Films" })
    check("catalogo buscable por extra", search[1], { kind: "series", id: "c2", name: "Shows" })
    check("catalogo con nombre vacio", search[2], { kind: "movie", id: "c6", name: "" })
    check("cantidad catalogos buscables", search.Count(), 3)
    check("catalogs no-array", Addon_SearchCatalogs({ catalogs: "x" }), [])
    check("catalogs ausente", Addon_SearchCatalogs({}), [])

    ' ---- Col_ExtractUrls ----
    check("extrae lista simple", Col_ExtractUrls(["https://a/1", "https://b/2"]), ["https://a/1", "https://b/2"])
    check("extrae addons de objeto", Col_ExtractUrls({ addons: ["https://a/1"] }), ["https://a/1"])
    check("extrae collection", Col_ExtractUrls({ collection: [{ url: "https://a/x" }, { manifest: "https://a/m" }] }), ["https://a/x", "https://a/m"])
    check("prioridad transportUrl", Col_ExtractUrls([{ transportUrl: "https://t", manifestUrl: "https://m", url: "https://u" }]), ["https://t"])
    check("fallback manifestUrl", Col_ExtractUrls([{ manifestUrl: "https://m", url: "https://u" }]), ["https://m"])
    check("fallback manifest en item", Col_ExtractUrls([{ manifest: "https://man" }]), ["https://man"])
    check("objeto url directa", Col_ExtractUrls({ transportUrl: "https://t", url: "https://u" }), ["https://t"])
    check("objeto url fallback", Col_ExtractUrls({ url: "https://u" }), ["https://u"])
    check("ignora entradas invalidas", Col_ExtractUrls([123, "https://ok", { nada: "x" }, invalid]), ["https://ok"])
    check("datos invalidos", Col_ExtractUrls({}), [])
    check("extrae de items", Col_ExtractUrls({ items: ["https://i"] }), ["https://i"])

    ' ---- Col_Import ----
    mockReset()
    check("import vacio", Col_Import("   "), 0)
    check("import vacio no llama addon", m.addons.Count(), 0)

    mockReset()
    srcJson = FormatJson(["https://a.com/m.json", "https://b.com/m.json"])
    check("import json array", Col_Import(srcJson), 2)
    check("import json array agrega urls", m.addons, ["https://a.com/m.json", "https://b.com/m.json"])

    mockReset()
    check("import json objeto", Col_Import(FormatJson({ addons: [{ url: "https://c.com/x" }] })), 1)
    check("import json objeto agrega", m.addons, ["https://c.com/x"])

    mockReset()
    m.fetchResult = ["https://d.com/m.json"]
    check("import url sin esquema", Col_Import("d.com/list"), 1)
    check("import url prefija https", m.fetchCalls[0].url, "https://d.com/list")
    check("import url timeout", m.fetchCalls[0].timeout, 20000)
    check("import url agrega", m.addons, ["https://d.com/m.json"])

    mockReset()
    m.fetchResult = { collection: ["https://e.com/m.json"] }
    check("import url con esquema", Col_Import("http://e.com/list"), 1)
    check("import url respeta esquema", m.fetchCalls[0].url, "http://e.com/list")
    check("import collection remota", m.addons, ["https://e.com/m.json"])

    finish()
end sub
