' Suite unitaria de components/UtilPure.brs (sin I18n, Config ni UtilApp).
' Si esta suite compila y pasa en brs-node, UtilPure no depende de funciones de aplicacion.
sub main()
    m.langNormCache = invalid
    m.langVarRe = invalid

    ' ---- Tipos / conversion ----
    check("pure isStr", IsStr("ok"), true)
    check("pure isStr invalid", IsStr(invalid), false)
    check("pure isBool", IsBool(false), true)
    check("pure toInt", ToInt("42", 0), 42)
    check("pure toInt fallback", ToInt(invalid, 7), 7)
    check("pure strOf", Str_Of("abc"), "abc")
    check("pure strAny int", Str_Any(42), "42")
    check("pure boolOf fallback", Bool_Of(invalid, true), true)

    ' ---- Rating / imagenes / URLs ----
    check("pure rating", Rating_Text("8.4"), "8.4")
    check("pure img sized", Img_Sized("https://image.tmdb.org/t/p/original/a.jpg", "w342"), "https://image.tmdb.org/t/p/w342/a.jpg")
    check("pure img fixed", Img_Fix("https://github.com/u/r/blob/main/x.png"), "https://raw.githubusercontent.com/u/r/main/x.png")
    check("pure img logo", Img_Logo("tt123"), "https://images.metahub.space/logo/medium/tt123/img")
    check("pure img background", Img_Background("tt123"), "https://images.metahub.space/background/medium/tt123/img")
    check("pure qr uri", Net_QrUri("a b"), "https://api.qrserver.com/v1/create-qr-code/?size=420x420&margin=14&data=a%20b")
    url = Net_ServerUrl()
    if url = "" then url = "http://:8888"
    check("pure server url formato", Right(url, 5), ":8888")

    ' ---- Numeros / JSON ----
    check("pure num whole", Num_Whole(1234.0), "1234")
    check("pure num exact exp", Num_Exact("1.23e5"), "123000")
    check("pure json fix ids", Json_FixIds("{""ListId"":123.0}"), "{""ListId"":""123""}")
    check("pure json parse", Json_Parse("{""a"":1}").a, 1)

    ' ---- Texto / Unicode ----
    check("pure one line", Str_OneLine("a" + Chr(10) + "b"), "a  ·  b")
    check("pure first line", Str_FirstLine("a" + Chr(13) + Chr(10) + "b"), "a")
    check("pure plain ascii", Str_Plain("Hello"), true)
    check("pure plain unicode", Str_Plain("A" + Chr(9731)), false)
    check("pure glyphs", Str_Glyphs("A " + Chr(9731) + " B"), "A B")
    check("pure foreign", Str_HasForeign("A " + Chr(12000)), true)
    check("pure clean deep", Str_CleanDeep("Hola " + Chr(9731)), "Hola")

    ' ---- Formatos / addon ----
    check("pure fmt time", Fmt_Time(3661), "1:01:01")
    check("pure stream fmt", Stream_Format("https://x/a.m3u8?t=1"), "hls")
    attempts = Stream_Attempts("https://x/video.unknown", "")
    check("pure stream attempts unknown", attempts.Count(), 3)
    check("pure imdb id", Addon_ImdbId({ id: "x", behaviorHints: { defaultVideoId: "tt44" } }), "tt44")
    check("pure unique ids", Addon_UniqueIds(["a", "a", "b"]), ["a", "b"])
    check("pure flag langs", Flag_Langs().MX, "Latino")

    ' ---- Lang puro ----
    check("pure lang norm alias", Lang_Norm("POB"), "pt-br")
    check("pure lang base", Lang_Base("pt-BR"), "pt")
    check("pure lang variant", Lang_Variant("es", "Latino"), "es-419")
    check("pure lang iso3", Lang_Iso3("es-419"), "spa")
    check("pure lang resolve", Lang_Resolve("original", "en-US"), "en")
    check("pure lang match score", Lang_MatchScore("es-419", "es"), 2)
    check("pure lang matches", Lang_Matches("pt-br", "pt-BR"), true)
    check("pure lang rank", Lang_Rank("en"), 1)

    ' ---- Subtitulos puro ----
    check("pure sub fmt srt", Sub_DetectFormat("", "https://x/a.srt?z=1"), "SRT")
    check("pure sub sdh", Sub_DetectSdh("[SDH] subtitle"), true)
    check("pure sub forced", Sub_DetectForced("[Forced]"), true)
    check("pure sub url key", Sub_UrlKey("https://x/a.srt#frag"), "https://x/a.srt")

    ' ---- Pantalla / regex ----
    check("pure screen rect", Screen_Rect("fit", true), { x: 0, y: 0, w: 1920, h: 1079 })
    m.reCache = invalid
    r1 = Re_Get("^pure_[0-9]+$", "")
    r2 = Re_Get("^pure_[0-9]+$", "")
    check("pure regex match", r1.IsMatch("pure_12"), true)
    check("pure regex reuse", m.reCache.Count(), 1)
    for i = 1 to 70
        Re_Get("pure_pat_" + i.ToStr(), "")
    end for
    check("pure regex cache cap", m.reCache.Count(), 64)

    finish()
end sub
