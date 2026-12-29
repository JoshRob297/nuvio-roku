' Suite Fase 6B: clasificacion de titulos de capitulos, duraciones, merge y cache.
sub main()
    m.global = invalid

    ' ---- normalizeChapters ----
    raw = [
        { startMs: 90000, title: "  Ending  " }
        { startMs: -1, title: "Bad" }
        { startMs: 0, title: "Opening" }
        { startMs: 0, title: "Dup" }
        { startMs: 30000, title: "" }
        { startMs: "45000", title: "Recap" }
        { title: "No start" }
    ]
    norm = Ch_NormalizeChapters(raw)
    check("normalize count", norm.Count(), 4)
    check("normalize sort start 0", norm[0].startMs, 0)
    check("normalize conserva primer dup", norm[0].title, "Opening")
    check("normalize start 30s", norm[1].startMs, 30000)
    check("normalize title vacio", norm[1].title, "")
    check("normalize string numerico", norm[2].startMs, 45000)
    check("normalize trim", norm[3].title, "Ending")
    check("normalize invalid", Ch_NormalizeChapters(invalid).Count(), 0)
    check("normalize string no numerico rechazado", Ch_NormalizeChapters([{ startMs: "abc", title: "Bad" }]).Count(), 0)

    ' ---- classifyTitle ----
    check("clasifica OP", Ch_ClassifyTitle("OP"), "opening")
    check("clasifica OP 2", Ch_ClassifyTitle("OP 2"), "opening")
    check("clasifica Opening 1: Song", Ch_ClassifyTitle("Opening 1: Bittersweet"), "opening")
    check("clasifica Opening Theme", Ch_ClassifyTitle("Opening Theme"), "opening")
    check("clasifica Opening Credits", Ch_ClassifyTitle("Opening Credits"), "opening")
    check("clasifica op minuscula", Ch_ClassifyTitle("op - tema"), "opening")
    check("no confunde Operation", Ch_ClassifyTitle("Operation"), "")
    check("clasifica ED", Ch_ClassifyTitle("ED"), "ending")
    check("clasifica Ending 1", Ch_ClassifyTitle("Ending 1"), "ending")
    check("clasifica ED Theme", Ch_ClassifyTitle("Ed Theme"), "ending")
    check("no confunde Education", Ch_ClassifyTitle("Education"), "")
    check("clasifica End Credits", Ch_ClassifyTitle("End Credits"), "credits")
    check("clasifica Credits", Ch_ClassifyTitle("Credits"), "credits")
    check("clasifica Closing Credits", Ch_ClassifyTitle("Closing Credits"), "credits")
    check("clasifica Recap", Ch_ClassifyTitle("Recap"), "recap")
    check("clasifica Previously", Ch_ClassifyTitle("Previously"), "recap")
    check("clasifica Previously on", Ch_ClassifyTitle("Previously on Nuvio"), "recap")
    check("clasifica Intro", Ch_ClassifyTitle("Intro"), "intro")
    check("clasifica Post-Credits", Ch_ClassifyTitle("Post-Credits Scene"), "post-credits")
    check("clasifica after credits", Ch_ClassifyTitle("After Credits"), "post-credits")
    check("clasifica vacio", Ch_ClassifyTitle("   "), "")

    ' ---- SkipIntervals: mapeo y duraciones ----
    chapters = [
        { startMs: 0, title: "Opening" }
        { startMs: 90000, title: "Episode" }
        { startMs: 1320000, title: "Ending" }
        { startMs: 1410000, title: "Post-Credits" }
    ]
    dur = 1500000
    segs = Ch_SkipIntervals(chapters, dur, false)
    check("tv skip count", segs.Count(), 2)
    check("tv opening type intro", segs[0].type, "intro")
    check("tv opening start", segs[0].start, 0)
    check("tv opening finish", segs[0].finish, 90)
    check("tv opening provider", segs[0].provider, "chapters")
    check("tv ending type outro", segs[1].type, "outro")
    check("tv ending start", segs[1].start, 1320)
    check("tv post-credits ignorado", segs[1].finish, 1410)

    movieSegs = Ch_SkipIntervals(chapters, dur, true)
    check("movie ending type credits", movieSegs[1].type, "credits")

    ' Regla intro generico: se descarta si hay Opening explicito.
    mix = [
        { startMs: 0, title: "Intro" }
        { startMs: 20000, title: "Opening" }
        { startMs: 90000, title: "Body" }
    ]
    mixSegs = Ch_SkipIntervals(mix, 300000, false)
    check("intro generico con opening explicito", mixSegs.Count(), 1)
    check("opening explicito gana", mixSegs[0].start, 20)

    onlyIntro = [
        { startMs: 0, title: "Intro" }
        { startMs: 15000, title: "Body" }
    ]
    introSegs = Ch_SkipIntervals(onlyIntro, 300000, false)
    check("intro generico sin opening", introSegs.Count(), 1)
    check("intro generico mapea a intro", introSegs[0].type, "intro")

    ' Duraciones: minimo 5 s y maximo 240 s (credits 900 s).
    shortCh = [
        { startMs: 0, title: "Recap" }
        { startMs: 4900, title: "Body" }
    ]
    check("duracion menor a 5s rechazada", Ch_SkipIntervals(shortCh, 300000, false).Count(), 0)
    edgeMin = [
        { startMs: 0, title: "Recap" }
        { startMs: 5000, title: "Body" }
    ]
    check("duracion exacta 5s aceptada", Ch_SkipIntervals(edgeMin, 300000, false).Count(), 1)
    longEd = [
        { startMs: 0, title: "Body" }
        { startMs: 10000, title: "Ending" }
        { startMs: 251000, title: "Tail" }
    ]
    check("ending mayor a 240s rechazado", Ch_SkipIntervals(longEd, 300000, false).Count(), 0)
    longCredits = [
        { startMs: 0, title: "Body" }
        { startMs: 10000, title: "Credits" }
        { startMs: 400000, title: "Tail" }
    ]
    credSegs = Ch_SkipIntervals(longCredits, 600000, true)
    check("credits hasta 900s aceptado", credSegs.Count(), 1)
    check("credits tipo en pelicula", credSegs[0].type, "credits")
    hugeCredits = [
        { startMs: 0, title: "Body" }
        { startMs: 10000, title: "Credits" }
        { startMs: 920000, title: "Tail" }
    ]
    check("credits mayor a 900s rechazado", Ch_SkipIntervals(hugeCredits, 1200000, true).Count(), 0)
    check("menos de 2 capitulos sin intervalos", Ch_SkipIntervals([{ startMs: 0, title: "Opening" }], 300000, false).Count(), 0)
    check("duracion invalida sin intervalos", Ch_SkipIntervals(chapters, 0, false).Count(), 0)
    overDur = [
        { startMs: 0, title: "Opening" }
        { startMs: 500000, title: "Bogus" }
    ]
    overSegs = Ch_SkipIntervals(overDur, 90000, false)
    check("endMs acotado a duracion", overSegs.Count(), 1)
    check("endMs acotado finish", overSegs[0].finish, 90)

    ' ---- Merge: capitulos ganan por categoria; API rellena huecos ----
    api = [
        { type: "intro", start: 1, finish: 89, provider: "introdb" }
        { type: "recap", start: 89, finish: 100, provider: "introdb" }
        { type: "postcredits", start: 1400, finish: 1450 }
    ]
    chSegs = [
        { type: "intro", start: 0, finish: 90, provider: "chapters" }
        { type: "outro", start: 1320, finish: 1410, provider: "chapters" }
    ]
    merged = Ch_MergeSkipIntervals(api, chSegs, false)
    check("merge count", merged.Count(), 4)
    check("merge chapters gana opening", merged[0].provider, "chapters")
    check("merge chapters gana opening start", merged[0].start, 0)
    check("merge chapters aporta outro", merged[1].type, "outro")
    check("merge api rellena recap", merged[2].provider, "introdb")
    check("merge api conserva postcredits", merged[3].type, "postcredits")

    ' En peliculas se conserva API si existe.
    movieMerged = Ch_MergeSkipIntervals(api, chSegs, true)
    check("merge pelicula conserva api", movieMerged.Count(), 3)
    check("merge pelicula api provider", movieMerged[0].provider, "introdb")
    ' Pelicula sin API usa capitulos.
    movieNoApi = Ch_MergeSkipIntervals([], chSegs, true)
    check("merge pelicula sin api usa capitulos", movieNoApi.Count(), 2)
    check("merge sin capitulos devuelve api", Ch_MergeSkipIntervals(api, [], false).Count(), 3)
    check("merge sin api devuelve capitulos", Ch_MergeSkipIntervals([], chSegs, false).Count(), 2)

    ' Categorias de tipos API/AniSkip.
    check("categoria intro", Ch_SegmentCategory("intro"), "opening")
    check("categoria mixed-op", Ch_SegmentCategory("mixed-op"), "opening")
    check("categoria ed", Ch_SegmentCategory("mixed-ed"), "ending")
    check("categoria credits", Ch_SegmentCategory("credits"), "ending")
    check("categoria recap", Ch_SegmentCategory("recap"), "recap")
    check("categoria postcredits", Ch_SegmentCategory("postcredits"), "")

    ' ---- Index de capitulo actual ----
    check("indice inicio", Ch_ChapterIndexAt(norm, 0), 0)
    check("indice mitad", Ch_ChapterIndexAt(norm, 31000), 1)
    check("indice final", Ch_ChapterIndexAt(norm, 999999), 3)
    check("indice negativa", Ch_ChapterIndexAt(norm, -5), 0)
    check("indice vacio", Ch_ChapterIndexAt([], 100), 0)

    ' ---- Cache por URL base ----
    k1 = Ch_CacheKey("https://cdn.example/path/video.mkv?token=abc&x=1")
    k2 = Ch_CacheKey("https://cdn.example/path/video.mkv?token=zzz")
    k3 = Ch_CacheKey("https://cdn.example/path/other.mkv?token=abc")
    check("cache key ignora query", k1, k2)
    check("cache key distinto path", k1 <> k3, true)
    check("cache key prefijo", Left(k1, 3), "ch_")
    check("url base sin query", Ch_UrlBase("https://x/a.mkv?t=1#frag"), "https://x/a.mkv")
    rec = { ch: [{ startMs: 0, title: "A" }, { startMs: 5000, title: "B" }], t: 1000 }
    check("cache valido", Ch_CacheValid(rec, 2000), true)
    check("cache expirado 30 dias", Ch_CacheValid(rec, 1000 + 2592001), false)
    check("cache sin capitulos", Ch_CacheValid({ ch: [], t: 1000 }, 2000), false)
    check("cache invalid", Ch_CacheValid(invalid, 2000), false)

    finish()
end sub
