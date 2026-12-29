' Suite unitaria del cache/coalescing de Continue Watching (firma pura Cw_SigFrom).
sub main()
    prefs = { continueWatching: true, cwStyle: "landscape", cwThumbs: true, cwBlur: false, cwUnaired: true, cwSort: "default", customPoster: "", posterScreens: "home" }
    entry = { metaId: "tt1", videoId: "tt1:1:1", kind: "series", title: "Uno", poster: "p1", thumb: "t1", background: "b1", episode: "T1:E1", position: 120, duration: 3600, altIds: ["a", "b"], nextUp: false, released: "", season: 1, ep: 1, updated: 5 }
    list = [entry]
    watched = {}
    today = "2026-12-29"
    sig = Cw_SigFrom(list, prefs, today, watched)
    check("firma estable mismo estado", Cw_SigFrom(list, prefs, today, watched), sig)
    check("firma no vacia", Len(sig) > 0, true)

    moved = {}
    moved.Append(entry)
    moved.position = 121
    check("firma cambia posicion", Cw_SigFrom([moved], prefs, today, watched) <> sig, true)

    vid = {}
    vid.Append(entry)
    vid.videoId = "tt1:1:2"
    check("firma cambia videoId", Cw_SigFrom([vid], prefs, today, watched) <> sig, true)

    up = {}
    up.Append(entry)
    up.nextUp = true
    check("firma cambia nextUp", Cw_SigFrom([up], prefs, today, watched) <> sig, true)

    up2 = {}
    up2.Append(entry)
    up2.released = "2027-01-05"
    check("firma cambia released", Cw_SigFrom([up2], prefs, today, watched) <> sig, true)

    check("firma cambia watched", Cw_SigFrom(list, prefs, today, { tt1: true }) <> sig, true)
    check("firma ignora watched ajeno", Cw_SigFrom(list, prefs, today, { tt2: true }), sig)

    pStyle = {}
    pStyle.Append(prefs)
    pStyle.cwStyle = "poster"
    check("firma cambia estilo", Cw_SigFrom(list, pStyle, today, watched) <> sig, true)

    pSort = {}
    pSort.Append(prefs)
    pSort.cwSort = "split"
    check("firma cambia orden", Cw_SigFrom(list, pSort, today, watched) <> sig, true)

    pThumb = {}
    pThumb.Append(prefs)
    pThumb.cwThumbs = false
    check("firma cambia thumbs", Cw_SigFrom(list, pThumb, today, watched) <> sig, true)

    pPoster = {}
    pPoster.Append(prefs)
    pPoster.customPoster = "https://x/{imdb_id}"
    check("firma cambia poster custom", Cw_SigFrom(list, pPoster, today, watched) <> sig, true)

    check("firma cambia dia", Cw_SigFrom(list, prefs, "2026-12-30", watched) <> sig, true)

    off = {}
    off.Append(prefs)
    off.continueWatching = false
    check("firma apagada", Cw_SigFrom(list, off, today, watched), "off|")
    check("firma lista invalida", Cw_SigFrom(invalid, prefs, today, watched), "0|")
    check("firma lista vacia estable", Cw_SigFrom([], prefs, today, watched), Cw_SigFrom([], prefs, today, watched))
    check("firma cambia perfil", Cw_SigFrom(list, prefs, today, watched, "p1") <> Cw_SigFrom(list, prefs, today, watched, "p2"), true)

    cat = []
    cat.Push(entry)
    cat.Push(up2)
    check("firma cambia cantidad", Cw_SigFrom(cat, prefs, today, watched) <> sig, true)
    check("firma cambia orden", Cw_SigFrom([up2, entry], prefs, today, watched) <> Cw_SigFrom(cat, prefs, today, watched), true)

    finish()
end sub
