' Suite unitaria de components/IptvPrefs.brs: fila TV en vivo del Home sin LiveScreen.
sub main()
    chans = {
        "l1:1": { k: "l1:1", n: "Uno", g: "Noticias", l: "http://logo/1.png", e: "Canal1" }
        "l1:2": { k: "l1:2", n: "Dos", g: "Deportes", l: "http://logo/2.png", e: "" }
        "l1:3": { k: "l1:3", n: "Tres", g: "Peliculas", l: "http://logo/3.png", e: "Canal3" }
    }
    favs = ["l1:1", "l1:2", "l1:1", "l1:9"]
    recent = ["l1:3", "l1:1", "l1:3"]
    hidden = { "l1:2": true }
    names = { "l1:1": "Uno Renombrado" }
    guide = {
        canal1: [
            { a: 900, b: 1500, t: "Noticiero", d: "Titulares", i: "", c: "", e: "" }
            { a: 1500, b: 1800, t: "Siguiente", d: "", i: "", c: "", e: "" }
        ]
    }

    data = Iptv_HomeDataFromChans(chans, favs, recent, hidden, names, guide, 1000)
    check("home favs count", data.favs.Count(), 1)
    check("home favs key", data.favs[0].k, "l1:1")
    check("home favs rename", data.favs[0].n, "Uno Renombrado")
    check("home favs logo", data.favs[0].l, "http://logo/1.png")
    check("home favs group", data.favs[0].g, "Noticias")
    check("home favs now", data.favs[0].now, "Noticiero")
    check("home favs desc", data.favs[0].d, "Titulares")
    check("home favs pct", data.favs[0].pct, 16)
    check("home favs left", data.favs[0].left, "Quedan 9 min")
    contains("home favs next", data.favs[0].next, "Siguiente")

    check("home recent count", data.recent.Count(), 2)
    check("home recent primero", data.recent[0].k, "l1:3")
    check("home recent sin duplicar", data.recent[1].k, "l1:1")
    check("home recent sin guia now vacio", data.recent[0].now, "")
    check("home recent sin guia pct", data.recent[0].pct, -1)

    empty = Iptv_HomeDataFromChans(chans, [], [], {}, {}, {}, 1000)
    check("home sin favoritos ni recientes", empty.favs.Count() + empty.recent.Count(), 0)
    bad = Iptv_HomeDataFromChans(invalid, favs, recent, hidden, names, guide, 1000)
    check("home chans invalido", bad.favs.Count() + bad.recent.Count(), 0)

    pack = {
        count: 3
        keys: "l1:1" + chr(10) + "l1:2" + chr(10) + "l1:3"
        rows: "l1:1" + chr(9) + "Uno" + chr(9) + "Noticias" + chr(9) + "http://logo/1.png" + chr(9) + "http://u/1" + chr(9) + "Canal1" + chr(9) + "" + chr(10) + "l1:2" + chr(9) + "Dos" + chr(9) + "Deportes" + chr(9) + "" + chr(9) + "http://u/2" + chr(9) + "" + chr(9) + "" + chr(10) + "l1:3" + chr(9) + "Tres" + chr(9) + "Peliculas" + chr(9) + "" + chr(9) + "http://u/3" + chr(9) + "Canal3" + chr(9) + ""
    }
    picked = Iptv_HomeChansFromPack(pack, ["l1:1", "l1:9"], ["l1:3"])
    check("pack chans solo pedidos", picked.Count(), 2)
    check("pack chans fav", picked["l1:1"].n, "Uno")
    check("pack chans campo e", picked["l1:1"].e, "Canal1")
    check("pack chans reciente", picked["l1:3"].g, "Peliculas")
    check("pack invalido", Iptv_HomeChansFromPack(invalid, favs, recent).Count(), 0)

    finish()
end sub
