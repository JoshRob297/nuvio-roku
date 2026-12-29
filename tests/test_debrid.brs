' Suite unitaria de components/Debrid.brs (red simulada con mocks).
sub main()
    m.global = { i18n: {} }
    mockReset()

    ' ---- Proveedores / credenciales ----
    provs = Deb_Providers()
    check("providers cantidad", provs.Count(), 2)
    check("provider torbox", provs[0], { id: "torbox", name: "TorBox", short: "TB" })
    check("provider premiumize", provs[1], { id: "premiumize", name: "Premiumize", short: "PM" })
    check("deb key torbox trim", Deb_Key({ torboxKey: "  tb-key  " }, "torbox"), "tb-key")
    check("deb key premiumize", Deb_Key({ premiumizeKey: "pm" }, "premiumize"), "pm")
    check("deb key realdebrid", Deb_Key({ realdebridKey: "rd" }, "realdebrid"), "rd")
    check("deb key desconocido", Deb_Key({ torboxKey: "tb" }, "otro"), "")
    check("deb key ausente", Deb_Key({}, "torbox"), "")
    check("deb name torbox", Deb_Name("torbox"), "TorBox")
    check("deb name premiumize", Deb_Name("premiumize"), "Premiumize")
    check("deb name realdebrid", Deb_Name("realdebrid"), "Real-Debrid")
    check("deb name desconocido", Deb_Name("otro"), "otro")

    check("connected vacio", Deb_Connected({}), [])
    check("connected torbox", Deb_Connected({ torboxKey: " tb ", premiumizeKey: "" }), [{ id: "torbox", name: "TorBox", short: "TB", key: "tb" }])
    check("connected ambos", Deb_Connected({ torboxKey: "tb", premiumizeKey: "pm", realdebridKey: "rd" }).Count(), 2)
    check("active debridOff", Deb_Active({ debridOn: false, torboxKey: "tb" }), invalid)
    check("active sin claves", Deb_Active({ debridOn: true }), invalid)
    check("active elige pick", Deb_Active({ debridOn: true, torboxKey: "tb", premiumizeKey: "pm", debridPick: "premiumize" }).id, "premiumize")
    check("active pick invalido usa primero", Deb_Active({ debridOn: true, torboxKey: "tb", premiumizeKey: "pm", debridPick: "nope" }).id, "torbox")
    check("active string debridOn no", Deb_Active({ debridOn: "true", torboxKey: "tb" }), invalid)

    ' ---- Helpers de request ----
    check("deb auth", Deb_Auth({ key: "abc" }), { Authorization: "Bearer abc" })
    check("deb pm url", Deb_PmUrl({ key: "a b" }, "/api/x"), "https://www.premiumize.me/api/x?apikey=a%20b")
    check("deb form", Deb_Form([["a", "x y"], ["b", "2"], ["c", "p&q"]]), "a=x%20y&b=2&c=p%26q")
    check("deb form vacio", Deb_Form([]), "")
    magnet = Deb_Magnet("ABC123", ["tracker:udp://tracker.example:80/announce", "dht:abc", "  ", "udp://direct/ann", "tracker:"], "nombre.mkv")
    check("deb magnet", magnet, "magnet:?xt=urn:btih:ABC123&tr=udp%3A%2F%2Ftracker.example%3A80%2Fannounce&tr=udp%3A%2F%2Fdirect%2Fann")
    check("deb magnet sin sources", Deb_Magnet("XYZ", invalid, ""), "magnet:?xt=urn:btih:XYZ")

    ' ---- Map cached / pick files ----
    mapped = Deb_TorBoxMapCached(["ABC", "DEF"], { abc: { name: "A.mkv", size: 100 }, def: true, xyz: { name: "X.mkv", size: 9 } })
    check("map cached cantidad", mapped.Count(), 2)
    check("map cached objeto", mapped["abc"], { name: "A.mkv", size: 100 })
    check("map cached bool", mapped["def"], { name: "", size: 0 })
    check("map cached array", Deb_TorBoxMapCached(["abc"], [{ hash: "AbC", name: "A", size: 5 }, { hash: "zzz", name: "Z", size: 7 }]), { abc: { name: "A", size: 5 } })
    check("map cached fallback unico", Deb_TorBoxMapCached(["abc"], { other: { name: "O", size: 5 } }), { abc: { name: "O", size: 5 } })
    check("map cached vacio", Deb_TorBoxMapCached([], { abc: { name: "A" } }), {})
    check("map cached data invalida", Deb_TorBoxMapCached(["abc"], invalid), {})

    check("is video mp4", Deb_IsVideo("Movie.MP4"), true)
    check("is video mkv", Deb_IsVideo("movie.mkv"), true)
    check("is video ts", Deb_IsVideo("stream.ts"), true)
    check("is video m2ts", Deb_IsVideo("stream.m2ts"), true)
    check("is video txt", Deb_IsVideo("readme.txt"), false)
    check("is video sin extension", Deb_IsVideo("mp4"), false)
    check("is video vacio", Deb_IsVideo(""), false)
    check("deb base backslash", Deb_Base("C:\\videos\\Movie.mkv"), "Movie.mkv")
    check("deb base slash", Deb_Base("/a/b/Movie.mkv"), "Movie.mkv")
    check("deb base sin slash", Deb_Base("Movie.mkv"), "Movie.mkv")

    files = [
        { id: "a", path: "/x/Show.S01E02.1080p.mkv", size: 100, video: true },
        { id: "b", path: "/x/Show.S01E02.720p.mkv", size: 50, video: true },
        { id: "c", path: "/x/readme.txt", size: 999, video: false }
    ]
    check("pick por archivo exacto", Deb_Pick(files, { file: "show.s01e02.720p.mkv" }).id, "b")
    check("pick por episodio elige mayor", Deb_Pick(files, { s: 1, e: 2 }).id, "a")
    check("pick por idx", Deb_Pick(files, { idx: 1 }).id, "b")
    check("pick idx no video cae a mayor", Deb_Pick(files, { idx: 2 }).id, "a")
    check("pick fallback mayor video", Deb_Pick(files, {}).id, "a")
    check("pick sin video", Deb_Pick([{ id: "c", path: "a.txt", size: 1, video: false }], {}), invalid)
    check("pick episodio no encontrado con archivo", Deb_Pick(files, { s: 9, e: 9, file: "nope.mkv" }), invalid)
    check("pick lista vacia", Deb_Pick([], {}), invalid)

    check("deb num string", Deb_Num("123"), 123.0)
    check("deb num decimal", Deb_Num(" 3.5 "), 3.5)
    check("deb num int", Deb_Num(5), 5.0)
    check("deb num invalid", Deb_Num(invalid), 0.0)

    ' ---- Resolve sin cuenta ----
    noAcc = Deb_Resolve({ debridOn: true }, { hash: "ABC" })
    check("resolve sin cuenta falla", noAcc.ok, false)
    contains("resolve sin cuenta mensaje", noAcc.error, "Conecta tu cuenta")

    ' ---- CheckCached con HTTP simulado ----
    mockReset()
    accTb = { id: "torbox", key: "tb-key" }
    check("checkcached vacio", Deb_CheckCached(accTb, []), {})
    check("checkcached vacio no llama http", m.httpCalls.Count(), 0)
    m.httpResponses = [{ code: 200, body: "", json: { data: { abc: { name: "a.mkv", size: 10 }, def: { name: "d.mkv", size: 20 } } } }]
    found = Deb_CheckCached(accTb, ["ABC", "abc", " DEF ", ""])
    check("checkcached torbox llamadas", m.httpCalls.Count(), 1)
    check("checkcached torbox metodo", m.httpCalls[0].method, "POST")
    contains("checkcached torbox url", m.httpCalls[0].url, "/v1/api/torrents/checkcached")
    check("checkcached torbox auth", m.httpCalls[0].headers.Authorization, "Bearer tb-key")
    contains("checkcached torbox body abc", m.httpCalls[0].body, "abc")
    contains("checkcached torbox body def", m.httpCalls[0].body, "def")
    check("checkcached torbox resultado abc", found["abc"], { name: "a.mkv", size: 10 })
    check("checkcached torbox resultado def", found["def"], { name: "d.mkv", size: 20 })

    mockReset()
    m.httpResponses = [
        { code: 200, body: "", json: { data: { abc: { name: "a.mkv", size: 10 }, zzz: { name: "z.mkv", size: 5 } } } },
        { code: 200, body: "", json: { data: { def: { name: "d.mkv", size: 20 } } } }
    ]
    probed = Deb_CheckCached(accTb, ["abc", "def"])
    check("checkcached probe llamadas", m.httpCalls.Count(), 2)
    check("checkcached probe metodo", m.httpCalls[1].method, "GET")
    contains("checkcached probe hash", m.httpCalls[1].url, "hash=def")
    check("checkcached probe resultado", probed["def"], { name: "d.mkv", size: 20 })

    mockReset()
    m.httpResponses = [{ code: 500, body: "", json: invalid }]
    check("checkcached torbox error", Deb_CheckCached(accTb, ["abc"]), invalid)

    mockReset()
    accPm = { id: "premiumize", key: "pm key" }
    m.httpResponses = [{ code: 200, body: "", json: { status: "success", response: [true, false], filename: ["A.mkv", "B.mkv"], filesize: [123, 456] } }]
    pmFound = Deb_CheckCached(accPm, ["ABC", "DEF"])
    check("checkcached pm llamadas", m.httpCalls.Count(), 1)
    check("checkcached pm metodo", m.httpCalls[0].method, "POST")
    contains("checkcached pm url apikey", m.httpCalls[0].url, "apikey=pm%20key")
    check("checkcached pm content-type", m.httpCalls[0].headers["Content-Type"], "application/x-www-form-urlencoded")
    contains("checkcached pm body magnet", m.httpCalls[0].body, "magnet%3A%3Fxt%3Durn%3Abtih%3Aabc")
    check("checkcached pm resultado abc", pmFound["abc"], { name: "A.mkv", size: 123 })
    check("checkcached pm resultado def ausente", pmFound.DoesExist("def"), false)

    mockReset()
    m.httpResponses = [{ code: 200, body: "", json: { status: "error", response: [true] } }]
    check("checkcached pm status error", Deb_CheckCached(accPm, ["abc"]), invalid)

    ' ---- Resolve paths con HTTP simulado ----
    mockReset()
    m.httpResponses = [{ code: 200, body: "", json: { data: { device_code: "dev1", code: "USER1", verification_url: "https://verify", friendly_verification_url: "https://friendly", interval: 3 } } }]
    start = Deb_TorboxStart()
    check("torbox start ok", start.ok, true)
    check("torbox start deviceCode", start.deviceCode, "dev1")
    check("torbox start userCode", start.userCode, "USER1")
    check("torbox start url", start.url, "https://verify")
    check("torbox start qr", start.qr, "https://friendly")
    check("torbox start interval", start.interval, 3)
    check("torbox start expires", start.expires, 600)
    check("torbox start llamada", m.httpCalls[0].method, "GET")
    contains("torbox start url endpoint", m.httpCalls[0].url, "/user/auth/device/start")

    mockReset()
    m.httpResponses = [{ code: 500, body: "", json: invalid }]
    startFail = Deb_TorboxStart()
    check("torbox start error ok", startFail.ok, false)
    contains("torbox start error mensaje", startFail.error, "TorBox respondió con error 500.")

    mockReset()
    m.httpResponses = [{ code: 200, body: "", json: { error: "authorization_pending" } }]
    pollPending = Deb_TorboxPoll("dev1")
    check("torbox poll pendiente ok", pollPending.ok, true)
    check("torbox poll pendiente status", pollPending.status, "pending")
    mockReset()
    m.httpResponses = [{ code: 200, body: "", json: { error: "expired" } }]
    pollExpired = Deb_TorboxPoll("dev1")
    check("torbox poll expirado ok", pollExpired.ok, false)
    check("torbox poll expirado status", pollExpired.status, "failed")
    mockReset()
    m.httpResponses = [{ code: 200, body: "", json: { data: { access_token: "tok123" } } }]
    pollOk = Deb_TorboxPoll("dev1")
    check("torbox poll aprobado ok", pollOk.ok, true)
    check("torbox poll aprobado status", pollOk.status, "approved")
    check("torbox poll aprueba guarda clave", m.integrations.torboxKey, "tok123")
    check("torbox poll aprueba debridOn", m.integrations.debridOn, true)
    check("torbox poll aprueba guarda integrations", m.savedIntegrations, 1)

    mockReset()
    m.httpDefault = { code: 200, body: "", json: { status: "success" } }
    check("validate torbox ok", Deb_Validate("torbox", "k"), true)
    contains("validate torbox url", m.httpCalls[0].url, "/v1/api/user/me")
    check("validate realdebrid ok", Deb_Validate("realdebrid", "k"), true)
    contains("validate realdebrid url", m.httpCalls[1].url, "/rest/1.0/user")
    check("validate premiumize ok", Deb_Validate("premiumize", "k"), true)
    contains("validate premiumize url", m.httpCalls[2].url, "/api/account/info")
    m.httpDefault = { code: 200, body: "", json: { status: "error" } }
    check("validate premiumize status error", Deb_Validate("premiumize", "k"), false)
    m.httpDefault = { code: 401, body: "", json: invalid }
    check("validate torbox 401", Deb_Validate("torbox", "k"), false)

    ' ---- Parsers TorBox / errores ----
    check("torbox id string", Deb_TorboxId("123"), "123")
    check("torbox id float string", Deb_TorboxId("123.0"), "123")
    check("torbox id espacios", Deb_TorboxId(" 456 "), "456")
    check("torbox id int", Deb_TorboxId(789), "789")
    check("torbox id invalido", Deb_TorboxId("abc"), "")
    check("torbox id invalid", Deb_TorboxId(invalid), "")

    j = { data: [{ id: 1, hash: "abc" }, { id: 2, hash: "def" }] }
    check("torbox find por id", Deb_TorboxFind(j, "2", "").hash, "def")
    check("torbox find por hash", Deb_TorboxFind(j, "", "abc").id, 1)
    check("torbox find por hash con tid vacio", Deb_TorboxFind(j, "", "def").id, 2)
    check("torbox find ausente", Deb_TorboxFind(j, "9", ""), invalid)
    check("torbox find j invalido", Deb_TorboxFind({}, "", "abc"), invalid)
    check("torbox find data no-array", Deb_TorboxFind({ data: "x" }, "1", ""), invalid)

    check("raw invalid", Deb_Raw(invalid), "invalid")
    check("raw string", Deb_Raw("abc"), "abc")
    check("raw int", Deb_Raw(42), "42")
    check("raw id simple", Deb_RawId("{""torrent_id"": 123}", "torrent_id"), "123")
    check("raw id string", Deb_RawId("{""torrent_id"":""456""}", "torrent_id"), "456")
    check("raw id ausente", Deb_RawId("{}", "torrent_id"), "")
    nearBody = "{""a"":1,""id"": 77, ""data"": ""xx"", ""hash"": ""abc""}"
    check("raw id near", Deb_RawIdNear(nearBody, "abc"), "77")
    check("raw id near ausente", Deb_RawIdNear(nearBody, "zzz"), "")

    fail1 = Deb_TorboxFail({ code: 500, json: { detail: "boom" } }, 2, "")
    check("torbox fail ok", fail1.ok, false)
    contains("torbox fail mensaje", fail1.error, "TorBox: boom")
    contains("torbox fail paso", fail1.error, "(paso 2 · 500)")
    fail2 = Deb_TorboxFail({ code: 403, json: invalid }, 1, "texto propio")
    check("torbox fail texto propio", fail2.error, "texto propio" + Chr(10) + "(paso 1 · 403)")

    mockReset()
    accPmObj = { id: "premiumize", key: "pm" }
    m.httpDefault = { code: 200, body: "", json: { status: "success", content: [{ link: "https://dl/file.mkv", path: "/video/file.mkv", size: "123" }, { link: "https://dl/readme.txt", path: "/video/readme.txt", size: "1" }] } }
    pmRes = Deb_PmResolve(accPmObj, "magnet:?xt=urn:btih:ABC", {})
    check("pm resolve ok", pmRes.ok, true)
    check("pm resolve url", pmRes.url, "https://dl/file.mkv")
    check("pm resolve file", pmRes.file, "file.mkv")
    contains("pm resolve body", m.httpCalls[0].body, "src=")
    m.httpDefault = { code: 200, body: "", json: { status: "error" } }
    pmErr = Deb_PmResolve(accPmObj, "magnet:?xt=urn:btih:ABC", {})
    check("pm resolve status error", pmErr.ok, false)
    contains("pm resolve status error mensaje", pmErr.error, "Premiumize")
    m.httpDefault = { code: 500, body: "", json: invalid }
    pmBad = Deb_PmResolve(accPmObj, "magnet:?xt=urn:btih:ABC", {})
    check("pm resolve json invalido", pmBad.ok, false)

    finish()
end sub
