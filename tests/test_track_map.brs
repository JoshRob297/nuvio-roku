' Suite Fase 6D-1: cache de episodios/mapeo (EpisodeMapCache) y resolver Trakt (TrackMap).
' Sin red ni IO real: mocks locales de St_ReadFile/St_WriteFile/St_Integrations/Http_FetchJson/Trakt_Get.
sub main()
    m.global = invalid

    ' ================= Cache episodes_cache =================
    TM_Reset()
    metaA = { id: "tt0434665", imdb: "tt0434665", tmdbId: "30984", kind: "series", name: "Bleach", poster: "p.jpg", background: "b.jpg", videos: TM_Videos([2, 2], "tt0434665") }
    check("save meta escribe", EpMap_SaveAddonMeta(metaA, 1000000), true)
    check("save meta writes", m.fileWrites, 1)
    check("save meta idempotente", EpMap_SaveAddonMeta(metaA, 1000001), true)
    check("save meta no reescribe igual fp", m.fileWrites, 1)
    recMeta = EpMap_AddonRecord("tt0434665", "", "", false, 1000002)
    check("addon record por metaId", type(recMeta), "roAssociativeArray")
    check("addon record entries", recMeta.entries.Count(), 4)
    check("addon record nombre", recMeta.name, "Bleach")
    check("addon record poster", recMeta.poster, "p.jpg")
    check("addon record fps", recMeta.fp, Ep_Fingerprint(recMeta.entries))
    recImdb = EpMap_AddonRecord("", "tt0434665", "", false, 1000003)
    check("addon record por imdb", type(recImdb), "roAssociativeArray")
    recTmdb = EpMap_AddonRecord("tmdb:30984", "", "", false, 1000004)
    check("addon record por tmdb", type(recTmdb), "roAssociativeArray")
    check("addon record tmdb entries", recTmdb.entries.Count(), 4)
    recBase = EpMap_AddonRecord("tt0434665:2:1", "", "", false, 1000005)
    check("addon record base id con sufijo", type(recBase), "roAssociativeArray")
    check("addon record expirado", EpMap_AddonRecord("tt0434665", "", "", false, 1000000 + 7 * 86400 + 1), invalid)
    check("addon record borde ttl valido", type(EpMap_AddonRecord("tt0434665", "", "", false, 1000000 + 7 * 86400 - 1)), "roAssociativeArray")
    metaB = { id: "tt0434665", imdb: "tt0434665", kind: "series", videos: TM_Videos([2, 2, 1], "tt0434665") }
    check("save meta fp cambia escribe", EpMap_SaveAddonMeta(metaB, 1000010), true)
    check("save meta fp cambia writes", m.fileWrites, 2)
    recB = EpMap_AddonRecord("tt0434665", "", "", false, 1000011)
    check("addon record lista nueva", recB.entries.Count(), 5)
    check("addon record fp cambia", recB.fp <> recMeta.fp, true)

    ' TTL/expira y corrupto
    TM_Reset()
    check("corrupto episodes se reinicia", EpMap_AddonEntries("tt1", "", "", false), invalid)
    m.files["episodes_cache"] = "texto roto"
    check("archivo no-aa se ignora", EpMap_AddonEntries("tt1", "", "", false), invalid)
    check("save tras corrupto", EpMap_SaveAddonMeta({ id: "tt1", imdb: "tt1", kind: "series", videos: TM_Videos([1], "tt1") }, 500), true)
    check("cache reescrito", type(EpMap_AddonRecord("tt1", "", "", false, 501)), "roAssociativeArray")

    ' Poda por tope de 16 y por bytes
    TM_Reset()
    base = 1000
    for i = 1 to 17
        id = "tt" + i.ToStr()
        EpMap_SaveAddonMeta({ id: id, imdb: id, kind: "series", videos: TM_Videos([1], id) }, base + i)
    end for
    cache17 = m.files["episodes_cache"]
    check("poda tope 16", cache17.items.Count(), 16)
    check("poda expulsa mas antiguo", EpMap_AddonRecord("tt1", "", "", false, base + 100), invalid)
    check("poda conserva reciente", type(EpMap_AddonRecord("tt17", "", "", false, base + 100)), "roAssociativeArray")
    check("poda order sin duplicados", cache17.order.Count(), 16)

    TM_Reset()
    bigEps = []
    for i = 1 to 500
        bigEps.Push([1, i, "x", TM_LongText(600), 0])
    end for
    fakeCache = { v: 1, order: ["big", "small"], items: {} }
    fakeCache.items["big"] = { at: 100, exp: 999999999, fp: "a", eps: bigEps }
    fakeCache.items["small"] = { at: 200, exp: 999999999, fp: "b", eps: [[1, 1, "pilot", "", 0]] }
    check("poda bytes detecta cambio", EpMap_PruneEpisodes(fakeCache, 300), true)
    check("poda bytes elimina pesado antiguo", fakeCache.items.DoesExist("big"), false)
    check("poda bytes conserva pequeno", fakeCache.items.DoesExist("small"), true)

    ' Cinemeta fallback (1 req / 8s)
    TM_Reset()
    nowC = EpMap_Now()
    m.fetchReply = { meta: { name: "Anime Cine", poster: "cp", background: "cb", videos: [{ id: "tt9:1:1", season: 1, episode: 1, name: "Pilot", released: "2020-01-01" }] } }
    recCine = EpMap_AddonRecord("tt9", "", "", true, nowC)
    check("cinemeta fallback ok", type(recCine), "roAssociativeArray")
    check("cinemeta fallback entries", recCine.entries.Count(), 1)
    check("cinemeta fallback titulo", recCine.name, "Anime Cine")
    check("cinemeta 1 request", m.fetchCalls.Count(), 1)
    contains("cinemeta url", m.fetchCalls[0].url, "https://v3-cinemeta.strem.io/meta/series/tt9.json")
    check("cinemeta timeout", m.fetchCalls[0].timeout, 8000)
    m.files = {}
    recThrottle = EpMap_AddonRecord("tt10", "", "", true, nowC + 1)
    check("cinemeta throttle 8s", recThrottle, invalid)
    check("cinemeta throttle no request", m.fetchCalls.Count(), 1)
    m.fetchReply = { meta: { name: "Anime Cine 2", videos: [{ id: "tt10:1:1", season: 1, episode: 1, name: "Two", released: "" }] } }
    recAfter = EpMap_AddonRecord("tt10", "", "", true, nowC + 9)
    check("cinemeta tras 8s pide", type(recAfter), "roAssociativeArray")
    check("cinemeta tras 8s requests", m.fetchCalls.Count(), 2)
    m.fetchCalls = []
    EpMap_AddonRecord("tt11", "", "", false, nowC + 20)
    check("cinemeta allowFetch false sin red", m.fetchCalls.Count(), 0)

    ' ================= Parser Trakt =================
    traktJson = [
        { number: 1, episodes: [
            { season: 1, number: 1, title: "Pilot!", first_aired: "2020-01-01T00:00:00.000Z" }
            { season: 1, number: 2, title: "Episode 2", first_aired: "2020-01-08" }
        ] }
        { number: 0, episodes: [{ season: 0, number: 1, title: "Special", first_aired: "2020-01-02" }] }
        { number: 2, episodes: [] }
    ]
    parsed = EpMap_ParseTraktSeasons(traktJson)
    check("parse trakt ok", parsed.ok, true)
    check("parse trakt entries", parsed.entries.Count(), 2)
    check("parse trakt s1e1", parsed.entries[0].s.ToStr() + ":" + parsed.entries[0].e.ToStr(), "1:1")
    check("parse trakt titulo", parsed.entries[0].t, "pilot")
    check("parse trakt aired iso", parsed.entries[0].a, 1577836800)
    check("parse trakt aired date", parsed.entries[1].a, 1578441600)
    check("parse trakt generic titulo", parsed.entries[1].t, "episode 2")
    check("parse trakt no array", EpMap_ParseTraktSeasons({ x: 1 }).reason, "parse")
    check("parse trakt vacio", EpMap_ParseTraktSeasons([]).reason, "empty")
    check("parse trakt sin episodios", EpMap_ParseTraktSeasons([{ number: 1, episodes: [] }]).reason, "empty")
    manyEps = []
    for i = 1 to 1001
        manyEps.Push({ season: 1, number: i, title: "E" + i.ToStr(), first_aired: "" })
    end for
    parsedLimit = EpMap_ParseTraktSeasons([{ number: 1, episodes: manyEps }])
    check("parse trakt limite 1000", parsedLimit.ok, false)
    check("parse trakt limite reason", parsedLimit.reason, "limit")

    ' ================= Resolver Trakt =================
    TM_Reset()
    nowR = EpMap_Now()
    addonMeta = { id: "tt100", imdb: "tt100", kind: "series", name: "Split Show", videos: [
        { id: "tt100:1:1", season: 1, episode: 1, name: "Alpha", released: "" }
        { id: "tt100:1:2", season: 1, episode: 2, name: "Beta", released: "" }
        { id: "tt100:2:1", season: 2, episode: 1, name: "Gamma", released: "" }
        { id: "tt100:2:2", season: 2, episode: 2, name: "Delta", released: "" }
    ] }
    check("resolver save addon", EpMap_SaveAddonMeta(addonMeta, nowR), true)
    m.traktReply = { code: 200, json: [
        { number: 1, episodes: [
            { season: 1, number: 1, title: "Alpha", first_aired: "" }
            { season: 1, number: 2, title: "Beta", first_aired: "" }
            { season: 1, number: 3, title: "Gamma", first_aired: "" }
            { season: 1, number: 4, title: "Delta", first_aired: "" }
        ] }
    ] }
    resMap = EpMap_AddonToProvider("trakt", "tt100", "tt100", "", 2, 1, "", "")
    check("resolver addon->trakt status", resMap.status, "mapped")
    check("resolver addon->trakt s", resMap.s, 1)
    check("resolver addon->trakt e", resMap.e, 3)
    check("resolver addon->trakt conf", resMap.conf, "title")
    check("resolver trakt 1 llamada", m.traktCalls.Count(), 1)
    check("resolver trakt path", m.traktCalls[0].path, "/shows/tt100/seasons?extended=full,episodes")
    check("resolver trakt timeout 10000", m.traktCalls[0].timeout, 10000)
    resMap2 = EpMap_AddonToProvider("trakt", "tt100", "tt100", "", 2, 2, "", "")
    check("resolver cache hit mapea", resMap2.e, 4)
    check("resolver cache hit 0 http", m.traktCalls.Count(), 1)
    epMapCache = m.files["epmap_cache"]
    check("epmap cache existe", type(epMapCache), "roAssociativeArray")
    check("epmap cache items", epMapCache.items.Count(), 1)
    ck = Ep_CacheKey("trakt", "tt100", Ep_Fingerprint(EpMap_AddonEntries("tt100", "", "", false)))
    check("epmap cache key", epMapCache.items.DoesExist(ck), true)
    check("epmap cache exp 14d", ToInt(epMapCache.items[ck].exp, 0) > nowR + 14 * 86400 - 10, true)
    check("epmap cache fp provider", Str_Of(epMapCache.items[ck].fpProvider) <> "", true)
    resRev = EpMap_ProviderToAddon("trakt", "tt100", "tt100", "", 1, 3, "Gamma")
    check("resolver trakt->addon status", resRev.status, "mapped")
    check("resolver trakt->addon s", resRev.s, 2)
    check("resolver trakt->addon e", resRev.e, 1)
    check("resolver trakt->addon v", resRev.v, "tt100:2:1")
    check("resolver trakt->addon conf", resRev.conf, "title")
    check("resolver trakt->addon 0 http extra", m.traktCalls.Count(), 1)

    ' Estructura identica -> same cacheado casi vacio
    TM_Reset()
    nowS = EpMap_Now()
    EpMap_SaveAddonMeta({ id: "tt200", imdb: "tt200", kind: "series", videos: [{ id: "tt200:1:1", season: 1, episode: 1, name: "One", released: "" }, { id: "tt200:1:2", season: 1, episode: 2, name: "Two", released: "" }] }, nowS)
    m.traktReply = { code: 200, json: [{ number: 1, episodes: [{ season: 1, number: 1, title: "One" }, { season: 1, number: 2, title: "Two" }] }] }
    resSame = EpMap_AddonToProvider("trakt", "tt200", "tt200", "", 1, 1, "", "")
    check("resolver same status", resSame.status, "same")
    check("resolver same conf", resSame.conf, "same")
    check("resolver same 1 http", m.traktCalls.Count(), 1)
    resSame2 = EpMap_AddonToProvider("trakt", "tt200", "tt200", "", 1, 2, "", "")
    check("resolver same cache hit", resSame2.status, "same")
    check("resolver same cache 0 http", m.traktCalls.Count(), 1)
    cacheSameEntry = m.files["epmap_cache"].items[Ep_CacheKey("trakt", "tt200", Ep_Fingerprint(EpMap_AddonEntries("tt200", "", "", false)))]
    check("same cache casi vacio", cacheSameEntry.same, true)
    check("same cache a2p vacio", cacheSameEntry.a2p.Count(), 0)
    check("same cache p2a vacio", cacheSameEntry.p2a.Count(), 0)
    resMissing = EpMap_AddonToProvider("trakt", "tt200", "tt200", "", 1, 9, "", "")
    check("same episodio fuera de addon unavailable", resMissing.status, "unavailable")

    ' Fallo de red -> negative cache 2 min
    TM_Reset()
    nowN = EpMap_Now()
    EpMap_SaveAddonMeta({ id: "tt300", imdb: "tt300", kind: "series", videos: TM_Videos([1], "tt300") }, nowN)
    m.traktReply = { code: 0, json: invalid }
    resNeg = EpMap_AddonToProvider("trakt", "tt300", "tt300", "", 1, 1, "", "")
    check("resolver offline unavailable", resNeg.status, "unavailable")
    check("resolver offline reason", resNeg.reason, "offline")
    check("resolver offline 1 http", m.traktCalls.Count(), 1)
    resNeg2 = EpMap_AddonToProvider("trakt", "tt300", "tt300", "", 1, 1, "", "")
    check("resolver negative cache unavailable", resNeg2.status, "unavailable")
    check("resolver negative cache 0 http", m.traktCalls.Count(), 1)
    negEntry = m.files["epmap_cache"].items[Ep_CacheKey("trakt", "tt300", Ep_Fingerprint(EpMap_AddonEntries("tt300", "", "", false)))]
    check("negative cache flag", negEntry.neg, true)
    check("negative cache ttl 120", ToInt(negEntry.exp, 0) - ToInt(negEntry.at, 0), 120)
    negEntry.exp = EpMap_Now() - 1
    m.traktReply = { code: 200, json: [{ number: 1, episodes: [{ season: 1, number: 1, title: "" }] }] }
    resAfterNeg = EpMap_AddonToProvider("trakt", "tt300", "tt300", "", 1, 1, "", "")
    check("resolver reintenta tras negativo expirado", resAfterNeg.status, "same")
    check("resolver reintento 2 http", m.traktCalls.Count(), 2)

    ' Sin addon / sin id / provider no trakt -> no red
    TM_Reset()
    m.fetchCalls = []
    resNoAddon = EpMap_AddonToProvider("trakt", "tmdb:55", "", "", 1, 1, "", "")
    check("sin id valido unchanged", resNoAddon.status, "unchanged")
    check("sin id valido reason", resNoAddon.reason, "no_id")
    check("sin id 0 http", m.traktCalls.Count(), 0)
    resNoAddon2 = EpMap_AddonToProvider("trakt", "tt404", "tt404", "", 1, 1, "", "")
    check("sin lista addon unavailable", resNoAddon2.status, "unavailable")
    check("sin lista addon reason", resNoAddon2.reason, "no_addon")
    check("sin lista 0 http trakt", m.traktCalls.Count(), 0)
    check("provider no trakt unchanged", EpMap_AddonToProvider("mdblist", "tt100", "tt100", "", 1, 1, "", "").status, "unchanged")
    check("especial no-op sin red", EpMap_AddonToProvider("trakt", "tt100", "tt100", "", 0, 1, "", "").status, "unchanged")
    check("pelicula no-op sin red", EpMap_AddonToProvider("trakt", "tt100", "tt100", "", -1, -1, "", "").status, "unchanged")

    ' Refresh de episodio nuevo limitado a 1/60s
    TM_Reset()
    nowF = EpMap_Now()
    EpMap_SaveAddonMeta({ id: "tt400", imdb: "tt400", kind: "series", videos: [
        { id: "tt400:1:1", season: 1, episode: 1, name: "One", released: "" }
        { id: "tt400:1:2", season: 1, episode: 2, name: "Two", released: "" }
    ] }, nowF)
    m.traktReply = { code: 200, json: [{ number: 1, episodes: [{ season: 1, number: 1, title: "One" }, { season: 1, number: 2, title: "Two" }, { season: 1, number: 3, title: "Three" }] }] }
    resFirst = EpMap_AddonToProvider("trakt", "tt400", "tt400", "", 1, 1, "", "")
    check("refresh base mapea", resFirst.e, 1)
    check("refresh base 1 http", m.traktCalls.Count(), 1)
    ck400 = Ep_CacheKey("trakt", "tt400", Ep_Fingerprint(EpMap_AddonEntries("tt400", "", "", false)))
    m.files["epmap_cache"].items[ck400].at = nowF - 120
    resForced = EpMap_AddonToProvider("trakt", "tt400", "tt400", "", 1, 3, "", "")
    check("refresh forzado 2 http", m.traktCalls.Count(), 2)
    check("refresh episodio inexistente unavailable", resForced.status, "unavailable")
    resForced2 = EpMap_AddonToProvider("trakt", "tt400", "tt400", "", 1, 3, "", "")
    check("refresh throttled 60s 2 http", m.traktCalls.Count(), 2)
    check("refresh throttled unavailable", resForced2.status, "unavailable")

    ' Presupuesto: low=2, mid/high=3; cache hit no cuenta
    TM_Reset()
    m.perfProfile = "low"
    EpMap_BudgetStart()
    for i = 1 to 3
        id = "tt50" + i.ToStr()
        EpMap_SaveAddonMeta({ id: id, imdb: id, kind: "series", videos: TM_Videos([1], id) }, EpMap_Now())
    end for
    m.traktReply = { code: 200, json: [{ number: 1, episodes: [{ season: 1, number: 1, title: "" }] }] }
    r1 = EpMap_AddonToProvider("trakt", "tt501", "tt501", "", 1, 1, "", "")
    r2 = EpMap_AddonToProvider("trakt", "tt502", "tt502", "", 1, 1, "", "")
    r3 = EpMap_AddonToProvider("trakt", "tt503", "tt503", "", 1, 1, "", "")
    check("budget low 1 ok", r1.status, "same")
    check("budget low 2 ok", r2.status, "same")
    check("budget low 3 budget", r3.status, "unavailable")
    check("budget low reason", r3.reason, "budget")
    check("budget low http 2", m.traktCalls.Count(), 2)
    rCache = EpMap_AddonToProvider("trakt", "tt501", "tt501", "", 1, 1, "", "")
    check("budget cache hit no gasta", rCache.status, "same")
    check("budget cache hit 0 http", m.traktCalls.Count(), 2)
    EpMap_BudgetEnd()

    TM_Reset()
    m.perfProfile = "high"
    EpMap_BudgetStart()
    for i = 1 to 4
        id = "tt60" + i.ToStr()
        EpMap_SaveAddonMeta({ id: id, imdb: id, kind: "series", videos: TM_Videos([1], id) }, EpMap_Now())
    end for
    m.traktReply = { code: 200, json: [{ number: 1, episodes: [{ season: 1, number: 1, title: "" }] }] }
    m.fileWrites = 0
    h4 = invalid
    for i = 1 to 4
        id = "tt60" + i.ToStr()
        r = EpMap_AddonToProvider("trakt", id, id, "", 1, 1, "", "")
        if i = 4 then h4 = r
    end for
    check("budget high 3 http", m.traktCalls.Count(), 3)
    check("budget high 4 budget", h4.reason, "budget")
    EpMap_BudgetEnd()

    ' Log acotado de skip
    TM_Reset()
    m.dbgBuf = []
    for i = 1 to 20
        EpMap_SkipLog("trakt", "offline")
    end for
    check("skip contador", m.epmapSkipCount, 20)
    check("skip log acotado", m.dbgBuf.Count() <= 12, true)
    check("skip log formato", m.dbgBuf.Count() > 0, true)
    contains("skip log texto", m.dbgBuf[0], "epmap trakt skip reason=offline")

    ' Integracion: cache hit conserva v2se y revTitleIdx; force refresh fallido persiste at con alias m.stCache
    TM_Reset()
    nowI = EpMap_Now()
    EpMap_SaveAddonMeta({ id: "tt700", imdb: "tt700", kind: "series", videos: [
        { id: "kitsu:700:1", season: 1, episode: 1, name: "Dawn", released: "" }
        { id: "kitsu:700:2", season: 2, episode: 1, name: "Eclipse", released: "" }
    ] }, nowI)
    m.traktReply = { code: 200, json: [{ number: 1, episodes: [
        { season: 1, number: 1, title: "Dawn" }
        { season: 1, number: 2, title: "Eclipse" }
    ] }] }
    rCold = EpMap_AddonToProvider("trakt", "tt700", "tt700", "", 2, 1, "", "")
    check("integ cold mapea", rCold.e, 2)
    check("integ cold 1 http", m.traktCalls.Count(), 1)
    ' Cache hit con videoId (s/e desfasado resuelto por v2se) y reverso por titulo unico
    rHitVid = EpMap_AddonToProvider("trakt", "tt700", "tt700", "", 9, 9, "kitsu:700:2", "")
    check("integ cache hit v2se status", rHitVid.status, "mapped")
    check("integ cache hit v2se e", rHitVid.e, 2)
    check("integ cache hit v2se 0 http", m.traktCalls.Count(), 1)
    rHitRevTitle = EpMap_ProviderToAddon("trakt", "tt700", "tt700", "", 9, 9, "Eclipse")
    check("integ cache hit revTitle status", rHitRevTitle.status, "mapped")
    check("integ cache hit revTitle s", rHitRevTitle.s, 2)
    check("integ cache hit revTitle v", rHitRevTitle.v, "kitsu:700:2")
    check("integ cache hit revTitle 0 http", m.traktCalls.Count(), 1)
    ' Simula St_ReadFile con referencia compartida (como m.stCache en Store.brs)
    m.aliasRead = true
    ck700 = Ep_CacheKey("trakt", "tt700", Ep_Fingerprint(EpMap_AddonEntries("tt700", "", "", false)))
    m.files["epmap_cache"].items[ck700].at = nowI - 120
    m.epmapUnpack = invalid
    writesBefore = m.fileWrites
    m.traktReply = { code: 0, json: invalid }
    rFailForce = EpMap_AddonToProvider("trakt", "tt700", "tt700", "", 2, 9, "", "")
    check("integ force fallido unavailable", rFailForce.status, "unavailable")
    check("integ force fallido persiste at con alias", m.fileWrites > writesBefore, true)
    check("integ force fallido conserva positivo", Bool_Of(m.files["epmap_cache"].items[ck700].neg, false), false)
    check("integ force fallido actualiza at", ToInt(m.files["epmap_cache"].items[ck700].at, 0) >= nowI, true)
    m.aliasRead = false

    ' Integracion: poda con keepKey conserva el recien escrito aun con empate de timestamp
    TM_Reset()
    sameNow = 5000
    for i = 1 to 17
        id = "tt8" + i.ToStr()
        EpMap_SaveAddonMeta({ id: id, imdb: id, kind: "series", videos: TM_Videos([1], id) }, sameNow)
    end for
    check("poda empate conserva recien escrito", type(EpMap_AddonRecord("tt817", "", "", false, sameNow + 1)), "roAssociativeArray")

    finish()
end sub

sub TM_Reset()
    m.files = {}
    m.fileWrites = 0
    m.traktCalls = []
    m.traktReply = invalid
    m.fetchCalls = []
    m.fetchReply = invalid
    m.epCineAt = invalid
    m.epmapBudgetOn = false
    m.epmapBudgetUsed = 0
    m.epmapSkipCount = 0
    m.integ = { traktToken: "tok", traktRefresh: "ref" }
    m.perfProfile = "low"
    m.dbgBuf = []
    m.epNormCache = {}
    m.epmapUnpack = invalid
    m.aliasRead = false
end sub

function TM_LongText(n as integer) as string
    out = ""
    for i = 1 to n
        out = out + "a"
    end for
    return out
end function

function TM_Videos(counts as object, imdb as string) as object
    out = []
    for si = 0 to counts.Count() - 1
        s = si + 1
        for e = 1 to ToInt(counts[si], 0)
            out.Push({ id: imdb + ":" + s.ToStr() + ":" + e.ToStr(), season: s, episode: e, name: "Ep " + e.ToStr(), released: "" })
        end for
    end for
    return out
end function

function St_ReadFile(name as string) as dynamic
    if type(m.files) <> "roAssociativeArray" then m.files = {}
    if not m.files.DoesExist(name) then return invalid
    raw = m.files[name]
    if raw = invalid or IsStr(raw) then return raw
    if Bool_Of(m.aliasRead, false) then return raw
    return ParseJson(FormatJson(raw))
end function

sub St_WriteFile(name as string, value as dynamic)
    if type(m.files) <> "roAssociativeArray" then m.files = {}
    if value = invalid
        m.files[name] = invalid
    else if IsStr(value)
        m.files[name] = value
    else
        m.files[name] = ParseJson(FormatJson(value))
    end if
    m.fileWrites = ToInt(m.fileWrites, 0) + 1
end sub

function St_Integrations() as object
    if type(m.integ) <> "roAssociativeArray" then m.integ = {}
    return m.integ
end function

function Http_FetchJson(url as string, timeout as integer) as dynamic
    if type(m.fetchCalls) <> "roArray" then m.fetchCalls = []
    m.fetchCalls.Push({ url: url, timeout: timeout })
    return m.fetchReply
end function

function Trakt_Get(path as string, integ as object, timeoutMs = 20000 as integer) as object
    if type(m.traktCalls) <> "roArray" then m.traktCalls = []
    m.traktCalls.Push({ path: path, timeout: timeoutMs })
    if type(m.traktReply) = "roAssociativeArray" then return m.traktReply
    return { code: 0, body: "", json: invalid }
end function
